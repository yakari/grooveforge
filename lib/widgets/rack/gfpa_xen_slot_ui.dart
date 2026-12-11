import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../models/autotune_pitch.dart';
import 'gfpa_label.dart';
import '../../models/gfpa_plugin_instance.dart';
import '../../models/plugin_instance.dart';
import '../../plugins/gf_xen_plugin.dart';
import '../../services/audio_engine.dart';
import '../../services/custom_scale_library.dart';
import '../../services/rack_state.dart';
import 'slot_cc_bindings.dart';
import 'xen_scale_editor_dialog.dart';

// ─── Design tokens ───────────────────────────────────────────────────────────
//
// The cards, pads and menus are the ones every module shares. Three colours
// stay the Xen's own: the amber display, as on every GrooveForge LCD, and the
// purple and teal of the `scaleOut` and `tuningOut` jacks, worn by the two
// switches that drive them so the same signal has the same colour on both
// faces of the module.

/// Amber LCD, as on every other GrooveForge panel.
const _kLcdAmber = Color(0xFFFFAD2A);
const _kLcdBg = Color(0xFF0A0A0E);

/// Scale-lock accent — matches the purple `scaleOut` jack.
const _kLockColor = Color(0xFFAA44FF);

/// Retuning accent — matches the teal `tuningOut` jack.
const _kTuneColor = Color(0xFF00E5C0);

/// The panels' accent: the selected scale and the tonic.
const _kAccent = Colors.orange;

/// A held note, on the keyboard and in the hint.
const _kHeld = Color(0xFF34D399);

/// Caption text, as under every pad of the shared panels.
const _kCaption = Color(0xFF9D9DB0);

// ─── Root widget ─────────────────────────────────────────────────────────────

/// Rack slot body for a Xen module, on the cards every module shares.
///
/// The front holds what a player reaches for mid-piece:
///
///   1. **Scale** — the amber display, the family menu and the scales as
///      pads, with the line that explains the hold-and-tap gesture;
///   2. **Tonic** — one octave of keys, the held note lit, and a pad that
///      latches it.
///
/// Fine tuning holds **Modules**: the two stages (lock to the scale,
/// retune) and the modules they drive. On a phone each card is a tab and the
/// display stays above the tabs, so the scale shows while the tonic changes.
///
/// The module's on/off switch is the slot header's, as on every module.
///
/// Stateful only for the selected family, which is pure view state and has
/// no business being persisted in the project file.
class GFpaXenSlotUI extends StatefulWidget {
  const GFpaXenSlotUI({super.key, required this.plugin});

  final GFpaPluginInstance plugin;

  @override
  State<GFpaXenSlotUI> createState() => _GFpaXenSlotUIState();
}

class _GFpaXenSlotUIState extends State<GFpaXenSlotUI> {
  GFScaleFamily _family = GFScaleFamily.western;

  /// Narrowest width of the scale card's block: four pads of a row.
  static const _scaleBlockWidth = 500.0;

  /// Narrowest width of a block of sentences and pads.
  static const _textBlockWidth = 260.0;

  @override
  void initState() {
    super.initState();
    // Open on the family of whatever scale is already loaded, so reopening a
    // project puts the player back where they left off rather than on the
    // Western family.
    final rack = context.read<RackState>();
    final xen = rack.xenPluginFor(widget.plugin.id);
    if (xen != null) _family = xen.scale.family;
  }

  @override
  Widget build(BuildContext context) {
    final rack = context.watch<RackState>();
    final engine = context.read<AudioEngine>();
    final l10n = AppLocalizations.of(context)!;
    final xen = rack.xenPluginFor(widget.plugin.id);

    // The live plugin is created by RackState one frame after the slot is
    // added; render the empty shell rather than crashing in between.
    if (xen == null) {
      return const SizedBox(height: 8);
    }

    // Asked of RackState rather than read off the state map: the header's
    // switch and a CC-mapped bypass can both turn the module off, and the
    // display must show the answer the engine acts on.
    final enabled = rack.isXenActive(widget.plugin.id);
    final held = _heldNoteSources(rack, engine);

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 10),
      child: GFModulePanel(
        memoryKey: widget.plugin,
        fineTuningLabel: l10n.gfpaPanelFineTuning,
        narrowHeader: (_) => _ScaleLcd(xen: xen, enabled: enabled, l10n: l10n),
        cards: [
          _scaleCard(rack, xen, enabled, held, l10n),
          _tonicCard(rack, xen, held, l10n),
          _modulesCard(rack, xen, l10n),
          if (_ccCard(l10n) case final cc?) cc,
        ],
      ),
    );
  }

  // ── Cards ─────────────────────────────────────────────────────────────────

  /// Scale: the display (on a wide screen; a phone keeps it above the tabs),
  /// the family menu, the scales and the gesture hint.
  GFPanelCard _scaleCard(
    RackState rack,
    GFXenPlugin xen,
    bool enabled,
    List<ValueListenable<Set<int>>> held,
    AppLocalizations l10n,
  ) {
    return GFPanelCard(
      id: 'scale',
      title: l10n.xenScale,
      blocks: (m, _) => [
        GFPanelBlock(
          minWidth: _scaleBlockWidth,
          builder: (context, width) => _parts(m, [
            if (m.wide) _ScaleLcd(xen: xen, enabled: enabled, l10n: l10n),
            _FamilyMenu(
              family: _family,
              onFamily: (f) => setState(() => _family = f),
              l10n: l10n,
            ),
            _ScaleGrid(
              xen: xen,
              family: _family,
              metrics: m,
              width: width,
              onSelect: (id) => rack.selectXenScale(widget.plugin.id, id),
              onEditScale: (scale) => _openEditor(context, rack, scale),
              l10n: l10n,
            ),
            // Scoped to the hint so a passing chord does not rebuild every
            // scale pad on each note-on.
            ListenableBuilder(
              listenable: Listenable.merge(held),
              builder: (context, _) =>
                  _GestureHint(heldNotes: _held(held), l10n: l10n),
            ),
          ]),
        ),
      ],
    );
  }

  /// Tonic: one octave of keys and the latch pad.
  GFPanelCard _tonicCard(
    RackState rack,
    GFXenPlugin xen,
    List<ValueListenable<Set<int>>> held,
    AppLocalizations l10n,
  ) {
    return GFPanelCard(
      id: 'tonic',
      title: l10n.xenRoot,
      blocks: (m, _) => [
        GFPanelBlock(
          minWidth: 7 * _TonicKeyboard.keyWidth(m) + 2,
          builder: (context, width) => _parts(m, [
            ListenableBuilder(
              listenable: Listenable.merge(held),
              builder: (context, _) => _TonicKeyboard(
                rootPc: xen.rootPc,
                heldPcs: {for (final n in _held(held)) n % 12},
                metrics: m,
                width: width,
                onRoot: (pc) => rack.setXenRoot(widget.plugin.id, pc),
              ),
            ),
            _LatchButton(
              metrics: m,
              label: l10n.xenLatch,
              onTap: () => rack.latchXenRoot(widget.plugin.id),
            ),
            _caption(l10n.xenRootCaption),
          ]),
        ),
      ],
    );
  }

  /// MIDI controller: the scale pads, the stages and the latch bound to
  /// CCs.
  GFPanelCard? _ccCard(AppLocalizations l10n) => slotCcCard(
        slotId: widget.plugin.id,
        registryId: widget.plugin.pluginId,
        slotName: widget.plugin.shownName,
        title: l10n.ccCardTitle,
        caption: l10n.ccCardCaption,
      );

  /// Modules: the two stages, then the modules they drive.
  GFPanelCard _modulesCard(
    RackState rack,
    GFXenPlugin xen,
    AppLocalizations l10n,
  ) {
    final id = widget.plugin.id;
    return GFPanelCard(
      id: 'modules',
      title: l10n.xenTargets,
      zone: GFPanelZone.fine,
      blocks: (m, _) => [
        GFPanelBlock(
          minWidth: _textBlockWidth,
          builder: (context, _) => _parts(m, [
            GFPadToggle(
              label: l10n.xenSnap,
              caption: l10n.xenSnapCaption,
              accent: _kLockColor,
              value: xen.snapEnabled,
              onChanged: (on) => rack.setXenSnapEnabled(id, enabled: on),
            ),
            GFPadToggle(
              label: l10n.xenTune,
              caption: l10n.xenTuneCaption,
              accent: _kTuneColor,
              value: xen.tuneEnabled,
              onChanged: (on) => rack.setXenTuneEnabled(id, enabled: on),
            ),
            _TargetList(
              targetIds: widget.plugin.targetSlotIds,
              allSlots: _targetCandidates(rack),
              metrics: m,
              onAdd: (target) => rack.addXenTarget(id, target),
              onRemove: (target) => rack.removeXenTarget(id, target),
              l10n: l10n,
            ),
          ]),
        ),
      ],
    );
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  /// Modules with a channel to lock, and the audio effects that follow a
  /// scale (the Autotune), which have none.
  List<PluginInstance> _targetCandidates(RackState rack) {
    return rack.plugins
        .where(
          (p) =>
              p.id != widget.plugin.id &&
              (p.midiChannel > 0 ||
                  (p is GFpaPluginInstance &&
                      followsScaleAsEffect(p.pluginId))),
        )
        .toList();
  }

  /// [children] one above the other, spaced like the parts of every
  /// panel's blocks.
  static Widget _parts(GFPanelMetrics m, List<Widget> children) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) SizedBox(height: m.partGap),
          children[i],
        ],
      ],
    );
  }

  /// A sentence explaining the control above it.
  static Widget _caption(String text) {
    return Text(
      text,
      style: const TextStyle(color: _kCaption, fontSize: 12, height: 1.5),
    );
  }

  /// Every note held on the [sources] right now.
  static Set<int> _held(List<ValueListenable<Set<int>>> sources) =>
      {for (final n in sources) ...n.value};

  /// Opens the scale editor, and selects whatever comes back.
  ///
  /// Passing null starts a new scale; passing an existing custom scale edits
  /// it in place, keeping its id so any CC pad already bound to it still
  /// points at the right thing.
  Future<void> _openEditor(
    BuildContext context,
    RackState rack,
    GFScale? scale,
  ) async {
    final library = context.read<CustomScaleLibrary>();
    final saved = await showDialog<GFScale>(
      context: context,
      builder: (_) => XenScaleEditorDialog(library: library, initial: scale),
    );
    if (saved == null || !mounted) return;
    rack.selectXenScale(widget.plugin.id, saved.id);
    // Jump to the family the new scale lives in, so it is visible straight
    // away rather than filed away behind a menu the player has to go open.
    setState(() => _family = saved.family);
  }

  /// The engine notifiers carrying the notes this module would latch from.
  ///
  /// Returned as live notifiers rather than a snapshot so the hint and the
  /// keyboard track the player's hands: they name the note that is about to
  /// become the tonic *before* the scale pad is tapped, which is what makes
  /// the gesture learnable instead of something to discover afterwards.
  List<ValueListenable<Set<int>>> _heldNoteSources(
    RackState rack,
    AudioEngine engine,
  ) {
    final sources =
        widget.plugin.masterSlotId != null
            ? [widget.plugin.masterSlotId!]
            : widget.plugin.targetSlotIds;
    final notifiers = <ValueListenable<Set<int>>>[];
    for (final id in sources) {
      final slot = rack.plugins.where((p) => p.id == id).firstOrNull;
      if (slot == null) continue;
      final ch = slot.midiChannel - 1;
      if (ch < 0 || ch >= 16) continue;
      notifiers.add(engine.channels[ch].activeNotes);
    }
    return notifiers;
  }
}

// ─── Display ─────────────────────────────────────────────────────────────────

/// Explains what the module does, reached by tapping the display.
void _showAbout(BuildContext context, AppLocalizations l10n) {
  showDialog<void>(
    context: context,
    builder:
        (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF1A1A1A),
          title: Text(
            l10n.rackAddXen,
            style: const TextStyle(
              color: _kLcdAmber,
              fontWeight: FontWeight.w800,
            ),
          ),
          content: SingleChildScrollView(
            child: Text(
              l10n.xenAbout,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 13,
                height: 1.4,
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(l10n.closeButton),
            ),
          ],
        ),
  );
}

/// Amber display naming the tonic and the scale, marking a scale that
/// retunes, and saying where its tuning comes from. Dimmed while the module
/// is off. A tap explains the module.
class _ScaleLcd extends StatelessWidget {
  const _ScaleLcd({
    required this.xen,
    required this.enabled,
    required this.l10n,
  });

  final GFXenPlugin xen;
  final bool enabled;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final scale = xen.scale;
    final amber = enabled ? _kLcdAmber : Colors.white38;

    return GestureDetector(
      onTap: () => _showAbout(context, l10n),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: _kLcdBg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: enabled
                ? _kLcdAmber.withValues(alpha: 0.35)
                : Colors.white.withValues(alpha: 0.08),
          ),
          boxShadow: enabled
              ? [
                  BoxShadow(
                    color: _kLcdAmber.withValues(alpha: 0.06),
                    blurRadius: 14,
                  ),
                ]
              : [],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Flexible(
                  child: Text(
                    '${xenRootName(xen.rootPc)} ${xenScaleLabel(l10n, scale)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: amber,
                    ),
                  ),
                ),
                if (scale.isMicrotonal) ...[
                  const SizedBox(width: 8),
                  _CentsBadge(enabled: enabled, l10n: l10n),
                ],
              ],
            ),
            const SizedBox(height: 1),
            // The provenance line is the module's teaching surface: it says
            // where these numbers come from, and admits when a tradition has
            // no single authoritative tuning.
            Text(
              xenProvenanceLabel(l10n, scale),
              style: TextStyle(
                fontSize: 12,
                height: 1.4,
                color: enabled ? amber.withValues(alpha: 0.6) : Colors.white24,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The "¢" badge marking a scale that actually retunes keys.
///
/// Worth its own affordance because the distinction is easy to get wrong:
/// maqam Hijaz and maqam Rast sit side by side and only one of them is
/// microtonal.
class _CentsBadge extends StatelessWidget {
  const _CentsBadge({required this.enabled, required this.l10n});

  final bool enabled;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: l10n.xenMicrotonalTooltip,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
        decoration: BoxDecoration(
          color: _kTuneColor.withValues(alpha: enabled ? 0.12 : 0.05),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: _kTuneColor.withValues(alpha: enabled ? 0.6 : 0.2),
          ),
        ),
        child: Text(
          '¢',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: enabled ? _kTuneColor : Colors.white24,
          ),
        ),
      ),
    );
  }
}

// ─── Scale card ──────────────────────────────────────────────────────────────

/// The family menu, each family followed by how many scales it holds:
/// families range from one scale to seventeen, and that count is what a
/// player wants before opening one.
class _FamilyMenu extends StatelessWidget {
  const _FamilyMenu({
    required this.family,
    required this.onFamily,
    required this.l10n,
  });

  final GFScaleFamily family;
  final ValueChanged<GFScaleFamily> onFamily;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    const families = GFScaleFamily.values;
    return Align(
      alignment: Alignment.centerLeft,
      child: GFDropdownSelector(
        label: l10n.xenFamily,
        options: [
          for (final f in families)
            '${xenFamilyLabel(l10n, f)} · ${GFScaleLibrary.byFamily(f).length}',
        ],
        selectedIndex: families.indexOf(family),
        onChanged: (i) => onFamily(families[i]),
      ),
    );
  }
}

/// The family's scales as pads of one size, in as many columns as fit (two
/// on a phone). A teal rule under the name marks a scale that retunes keys.
class _ScaleGrid extends StatelessWidget {
  const _ScaleGrid({
    required this.xen,
    required this.family,
    required this.metrics,
    required this.width,
    required this.onSelect,
    required this.onEditScale,
    required this.l10n,
  });

  final GFXenPlugin xen;
  final GFScaleFamily family;
  final GFPanelMetrics metrics;

  /// The block's width, which the pads share. Given rather than measured:
  /// a card row sizes its cards to their intrinsic height, which a
  /// LayoutBuilder cannot report.
  final double width;

  final ValueChanged<String> onSelect;

  /// Opens the editor. Null means "start a new scale".
  final ValueChanged<GFScale?> onEditScale;

  final AppLocalizations l10n;

  /// Gap between two pads, across and down.
  static const _gap = 6.0;

  /// Narrowest pad on a wide screen: "Mineure harmonique" fits whole.
  static const _minPadWidth = 122.0;

  @override
  Widget build(BuildContext context) {
    final custom = family == GFScaleFamily.custom;
    final pads = <Widget>[
      for (final scale in GFScaleLibrary.byFamily(family))
        _ScalePad(
          label: xenScaleLabel(l10n, scale),
          microtonal: scale.isMicrotonal,
          selected: scale.id == xen.scale.id,
          height: metrics.padHeight,
          onTap: () => onSelect(scale.id),
          // A custom scale is the player's own, so it is editable in place
          // — long-press, the gesture that edits elsewhere in the rack.
          onLongPress: custom ? () => onEditScale(scale) : null,
        ),
      // "New scale" lives with the player's scales, where its result appears.
      if (custom)
        _NewScalePad(
          label: l10n.xenNewScale,
          height: metrics.padHeight,
          onTap: () => onEditScale(null),
        ),
    ];
    final columns = metrics.wide
        ? ((width + _gap) / (_minPadWidth + _gap)).floor().clamp(1, 12)
        : 2;
    final padWidth = (width - _gap * (columns - 1)) / columns;
    return Wrap(
      spacing: _gap,
      runSpacing: _gap,
      children: [
        for (final pad in pads) SizedBox(width: padWidth, child: pad),
      ],
    );
  }
}

/// One scale: its name, and a teal rule when it retunes keys.
class _ScalePad extends StatelessWidget {
  const _ScalePad({
    required this.label,
    required this.microtonal,
    required this.selected,
    required this.height,
    required this.onTap,
    this.onLongPress,
  });

  final String label;
  final bool microtonal;
  final bool selected;
  final double height;
  final VoidCallback onTap;

  /// Opens the editor for a player-made scale; null for built-ins.
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected
            ? _kAccent.withValues(alpha: 0.14)
            : const Color(0xFF20202A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(
            color: selected ? _kAccent : const Color(0xFF2E2E3A),
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          onLongPress: onLongPress,
          child: Container(
            constraints: BoxConstraints(minHeight: height),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            alignment: Alignment.center,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                    color: selected
                        ? const Color(0xFFFFE2B8)
                        : const Color(0xFFC9C9D6),
                  ),
                ),
                const SizedBox(height: 4),
                // A 2 px rule rather than a badge: it tells the microtonal
                // scales apart at a glance without cluttering every pad.
                Container(
                  width: 18,
                  height: 2,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(1),
                    color: microtonal
                        ? _kTuneColor.withValues(alpha: selected ? 0.95 : 0.55)
                        : Colors.transparent,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The pad that opens an empty scale editor, among the player's scales.
class _NewScalePad extends StatelessWidget {
  const _NewScalePad({
    required this.label,
    required this.height,
    required this.onTap,
  });

  final String label;
  final double height;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: _kAccent.withValues(alpha: 0.5)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          constraints: BoxConstraints(minHeight: height),
          alignment: Alignment.center,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.add, size: 16, color: _kLcdAmber),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: _kLcdAmber,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The sentence under the scales that explains — and previews — the
/// gesture: with a note held, it names the tonic the next tap will set.
class _GestureHint extends StatelessWidget {
  const _GestureHint({required this.heldNotes, required this.l10n});

  final Set<int> heldNotes;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final holding = heldNotes.isNotEmpty;
    // The lowest held note becomes the tonic, as the latch reads it.
    final text = holding
        ? l10n.xenHolding(xenRootName(heldNotes.reduce((a, b) => a < b ? a : b)))
        : l10n.xenHint;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: holding ? _kHeld : const Color(0xFF4A4A58),
              boxShadow: holding
                  ? const [BoxShadow(color: _kHeld, blurRadius: 6)]
                  : null,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 12,
              height: 1.5,
              color: holding ? const Color(0xFF86EFAC) : _kCaption,
            ),
          ),
        ),
      ],
    );
  }
}

// ─── Tonic card ──────────────────────────────────────────────────────────────

/// One octave of keys for setting the tonic without playing it: the tonic
/// in orange, a held note marked with a green dot.
///
/// A keyboard rather than twelve equal buttons, so the strip reads the way
/// the player's hands know it, and each key is a finger wide.
class _TonicKeyboard extends StatelessWidget {
  const _TonicKeyboard({
    required this.rootPc,
    required this.heldPcs,
    required this.metrics,
    required this.width,
    required this.onRoot,
  });

  final int rootPc;
  final Set<int> heldPcs;
  final GFPanelMetrics metrics;

  /// The block's width (see [_ScaleGrid.width]).
  final double width;
  final ValueChanged<int> onRoot;

  /// Width of a white key: a fingertip on a phone.
  static double keyWidth(GFPanelMetrics m) => m.wide ? 40 : 44;

  /// The white keys' pitch classes, and each black key's with the white
  /// key it sits after.
  static const _whites = [0, 2, 4, 5, 7, 9, 11];
  static const _blacks = [(1, 0), (3, 1), (6, 3), (8, 4), (10, 5)];

  @override
  Widget build(BuildContext context) {
    // As wide as the block allows up to a comfortable key, and never wider
    // than the block (a phone narrower than seven fingertips).
    final white = (width / 7).clamp(0.0, 56.0);
    final height = metrics.wide ? 112.0 : 128.0;
    final black = white * 0.62;
    return Align(
      alignment: Alignment.centerLeft,
      child: SizedBox(
        width: white * 7,
        height: height,
        child: Stack(
          children: [
            Row(
              children: [
                for (final pc in _whites)
                  _key(pc, black: false, width: white, height: height),
              ],
            ),
            for (final (pc, after) in _blacks)
              Positioned(
                left: (after + 1) * white - black / 2,
                top: 0,
                child: _key(pc, black: true, width: black, height: height * 0.6),
              ),
          ],
        ),
      ),
    );
  }

  Widget _key(
    int pc, {
    required bool black,
    required double width,
    required double height,
  }) {
    return _TonicKey(
      label: xenRootName(pc),
      black: black,
      tonic: pc == rootPc,
      held: heldPcs.contains(pc),
      width: width,
      height: height,
      onTap: () => onRoot(pc),
    );
  }
}

/// One key of the tonic keyboard.
class _TonicKey extends StatelessWidget {
  const _TonicKey({
    required this.label,
    required this.black,
    required this.tonic,
    required this.held,
    required this.width,
    required this.height,
    required this.onTap,
  });

  final String label;
  final bool black;
  final bool tonic;
  final bool held;
  final double width;
  final double height;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Color fill;
    final Color text;
    if (tonic) {
      fill = black ? _kAccent : const Color(0xFFFFB54D);
      text = const Color(0xFF1C1204);
    } else {
      fill = black ? const Color(0xFF0E0E13) : const Color(0xFFE9E9EF);
      text = black ? const Color(0xFF8E8EA2) : const Color(0xFF33333F);
    }
    final radius = BorderRadius.vertical(
      bottom: Radius.circular(black ? 6 : 8),
    );
    return Semantics(
      button: true,
      selected: tonic,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: width,
          height: height,
          padding: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: radius,
            border: Border.all(
              color: tonic
                  ? _kAccent
                  : black
                  ? const Color(0xFF33333F)
                  : const Color(0xFF9D9DB0),
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: held ? _kHeld : Colors.transparent,
                  boxShadow: held
                      ? const [BoxShadow(color: _kHeld, blurRadius: 6)]
                      : null,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: black ? 11 : 13,
                  fontWeight: FontWeight.w600,
                  color: text,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The pad that makes the lowest held note the tonic, without changing the
/// scale. As wide as its name on a wide screen, the row on a phone.
class _LatchButton extends StatelessWidget {
  const _LatchButton({
    required this.metrics,
    required this.label,
    required this.onTap,
  });

  final GFPanelMetrics metrics;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final button = OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: _kLcdAmber,
        minimumSize: Size(0, metrics.padHeight),
        side: BorderSide(color: _kAccent.withValues(alpha: 0.5)),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      icon: const Icon(Icons.push_pin_outlined, size: 16),
      label: Text(label, overflow: TextOverflow.ellipsis),
      onPressed: onTap,
    );
    return metrics.wide
        ? Align(alignment: Alignment.centerLeft, child: button)
        : button;
  }
}

// ─── Modules card ────────────────────────────────────────────────────────────

/// The driven modules, one row each (channel and whole name, a button to
/// remove it), then the button that adds one.
class _TargetList extends StatelessWidget {
  const _TargetList({
    required this.targetIds,
    required this.allSlots,
    required this.metrics,
    required this.onAdd,
    required this.onRemove,
    required this.l10n,
  });

  final List<String> targetIds;
  final List<PluginInstance> allSlots;
  final GFPanelMetrics metrics;
  final ValueChanged<String> onAdd;
  final ValueChanged<String> onRemove;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final available = allSlots.where((s) => !targetIds.contains(s.id)).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final id in targetIds) ...[
          _row(context, id),
          const SizedBox(height: 6),
        ],
        if (targetIds.isEmpty) ...[
          Text(
            l10n.xenNoTargets,
            style: const TextStyle(color: _kCaption, fontSize: 12, height: 1.5),
          ),
          const SizedBox(height: 6),
        ],
        if (available.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: _AddTargetButton(
              available: available,
              height: metrics.padHeight,
              label: l10n.xenAddTarget,
              onAdd: onAdd,
            ),
          ),
      ],
    );
  }

  /// One driven module: its channel badge (none for an audio effect), its
  /// name, and a button that stops driving it.
  Widget _row(BuildContext context, String id) {
    final slot = allSlots.where((s) => s.id == id).firstOrNull;
    final name = slot == null ? '?' : gfpaSlotHeaderName(l10n, slot);
    final channel = slot?.midiChannel ?? 0;
    return Container(
      constraints: BoxConstraints(minHeight: metrics.padHeight),
      padding: const EdgeInsets.only(left: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A22),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF2E2E3A)),
      ),
      child: Row(
        children: [
          if (channel > 0) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: _kTuneColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                l10n.rackChannelShort(channel),
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: _kTuneColor,
                ),
              ),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, color: Color(0xFFECECF3)),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 16, color: _kCaption),
            tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
            onPressed: () => onRemove(id),
          ),
        ],
      ),
    );
  }
}

/// The button listing the rack modules that can follow the scale, which
/// adds the one picked.
class _AddTargetButton extends StatelessWidget {
  const _AddTargetButton({
    required this.available,
    required this.height,
    required this.label,
    required this.onAdd,
  });

  final List<PluginInstance> available;
  final double height;
  final String label;
  final ValueChanged<String> onAdd;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      color: const Color(0xFF1C1C1C),
      tooltip: '',
      itemBuilder:
          (context) => [
            for (final slot in available)
              PopupMenuItem(
                value: slot.id,
                height: 40,
                child: Text(
                  _menuLabel(AppLocalizations.of(context)!, slot),
                  style: const TextStyle(fontSize: 13, color: Colors.white70),
                ),
              ),
          ],
      onSelected: onAdd,
      child: Container(
        constraints: BoxConstraints(minHeight: height),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: _kAccent.withValues(alpha: 0.5)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.add, size: 16, color: _kLcdAmber),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: _kLcdAmber,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A target's line in the add menu: its channel and name, or its name
/// alone for an audio effect, which has no channel.
String _menuLabel(AppLocalizations l10n, PluginInstance slot) {
  final name = gfpaSlotHeaderName(l10n, slot);
  if (slot.midiChannel <= 0) return name;
  return '${l10n.rackChannelShort(slot.midiChannel)} · $name';
}

// ─── Naming helpers ──────────────────────────────────────────────────────────

/// Localised label for [scale].
///
/// Only the generic Western names and the temperaments are translated. The
/// rest — Rast, Bhairav, Hirajoshi — are proper nouns of their traditions and
/// stay in their usual transliteration, which is also how a musician looking
/// them up will find them.
String xenScaleLabel(AppLocalizations l10n, GFScale scale) {
  switch (scale.id) {
    case 'major':
      return l10n.xenScaleMajor;
    case 'naturalMinor':
      return l10n.xenScaleNaturalMinor;
    case 'harmonicMinor':
      return l10n.xenScaleHarmonicMinor;
    case 'melodicMinor':
      return l10n.xenScaleMelodicMinor;
    case 'majorPentatonic':
      return l10n.xenScaleMajorPentatonic;
    case 'minorPentatonic':
      return l10n.xenScaleMinorPentatonic;
    case 'blues':
      return l10n.xenScaleBlues;
    case 'rock':
      return l10n.xenScaleRock;
    case 'dorian':
      return l10n.xenScaleDorian;
    case 'phrygian':
      return l10n.xenScalePhrygian;
    case 'lydian':
      return l10n.xenScaleLydian;
    case 'mixolydian':
      return l10n.xenScaleMixolydian;
    case 'locrian':
      return l10n.xenScaleLocrian;
    case 'phrygianDominant':
      return l10n.xenScalePhrygianDominant;
    case 'wholeTone':
      return l10n.xenScaleWholeTone;
    case 'diminished':
      return l10n.xenScaleDiminished;
    case 'justIntonation':
      return l10n.xenScaleJustIntonation;
    case 'pythagorean':
      return l10n.xenScalePythagorean;
    case 'meantone':
      return l10n.xenScaleMeantone;
    case 'werckmeisterIII':
      return l10n.xenScaleWerckmeisterIII;
    case 'makamRastTurkish':
      return l10n.xenScaleRastTurkish;
    case 'makamUssak':
      return l10n.xenScaleUssakTurkish;
    case 'makamHuseyni':
      return l10n.xenScaleHuseyniTurkish;
    case 'highlandPipe':
      return l10n.xenScaleHighlandPipe;
    case 'byzantineSoftChromatic':
      return l10n.xenScaleByzantineSoftChromatic;
    case 'byzantineHardChromatic':
      return l10n.xenScaleByzantineHardChromatic;
    case 'thai7Equal':
      return l10n.xenScaleThai7Equal;
    case 'amadinda':
      return l10n.xenScaleAmadinda;
    case 'edo24':
      return l10n.xenScaleEdo24;
    case 'harmonicSeries':
      return l10n.xenScaleHarmonicSeries;
    case 'quarterToneCluster':
      return l10n.xenScaleQuarterToneCluster;
    case 'subharmonicSeries':
      return l10n.xenScaleSubharmonicSeries;
    default:
      return scale.name;
  }
}

/// Provenance written into custom scales made in the scale editor.
///
/// Stored in English, like [GFScalaFile.importedProvenance], so saved and
/// exported scales stay language-neutral; [xenProvenanceLabel] translates it.
const String xenEditorProvenance = 'Made in GrooveForge';

/// Localised provenance line for [scale]: where its numbers come from.
///
/// Built-in scales are matched on their stable id. A custom scale keeps the
/// text the player gave it, except for the two provenances the app writes
/// itself (scale editor, Scala import), which are recognised and translated.
String xenProvenanceLabel(AppLocalizations l10n, GFScale scale) {
  return switch (scale.id) {
    'major' ||
    'naturalMinor' ||
    'harmonicMinor' ||
    'melodicMinor' ||
    'majorPentatonic' ||
    'minorPentatonic' ||
    'blues' ||
    'rock' ||
    'dorian' ||
    'phrygian' ||
    'lydian' ||
    'mixolydian' ||
    'locrian' ||
    'phrygianDominant' ||
    'wholeTone' ||
    'diminished' =>
      l10n.xenProvenance12Tet,
    'maqamRast' ||
    'maqamBayati' ||
    'maqamSaba' ||
    'maqamSikah' ||
    'maqamHuzam' ||
    'maqamSuznak' =>
      l10n.xenProvenanceArabicQuarterTones,
    'maqamHijaz' ||
    'maqamNahawand' ||
    'maqamKurd' ||
    'maqamAjam' ||
    'maqamHijazkar' ||
    'maqamNikriz' =>
      l10n.xenProvenanceEqualTemperedMaqam,
    'makamRastTurkish' =>
      l10n.xenProvenanceTurkishRast,
    'makamUssak' =>
      l10n.xenProvenanceTurkishUssak,
    'makamHuseyni' =>
      l10n.xenProvenanceTurkishHuseyni,
    'dastgahShur' ||
    'dastgahChahargah' ||
    'dastgahSegah' ||
    'dastgahHomayun' =>
      l10n.xenProvenancePersian,
    'ragaBhairav' ||
    'ragaYaman' ||
    'ragaBhairavi' ||
    'ragaTodi' ||
    'ragaMarwa' ||
    'ragaKafi' ||
    'ragaMalkauns' ||
    'ragaBhimpalasi' =>
      l10n.xenProvenanceShruti,
    'ragaDarbari' =>
      l10n.xenProvenanceDarbari,
    'ragaMayamalavagowla' =>
      l10n.xenProvenanceMelakarta15,
    'gongPentatonic' ||
    'shangPentatonic' ||
    'juePentatonic' ||
    'zhiPentatonic' ||
    'yuPentatonic' =>
      l10n.xenProvenanceSanfen,
    'hirajoshi' =>
      l10n.xenProvenanceKoto,
    'inSen' =>
      l10n.xenProvenanceInSen,
    'yo' =>
      l10n.xenProvenanceYo,
    'pyeongjo' ||
    'gyemyeonjo' =>
      l10n.xenProvenanceJeongak,
    'ryo' ||
    'ritsu' =>
      l10n.xenProvenanceGagaku,
    'thai7Equal' =>
      l10n.xenProvenanceThai,
    'tizita' ||
    'bati' ||
    'ambassel' =>
      l10n.xenProvenanceQenet,
    'anchihoye' =>
      l10n.xenProvenanceQenetNeutral,
    'amadinda' =>
      l10n.xenProvenanceAmadinda,
    'highlandPipe' =>
      l10n.xenProvenanceHighlandPipe,
    'hardingfele' =>
      l10n.xenProvenanceHardingfele,
    'byzantineSoftChromatic' =>
      l10n.xenProvenanceByzantineSoft,
    'byzantineHardChromatic' =>
      l10n.xenProvenanceByzantineHard,
    'slendro' =>
      l10n.xenProvenanceSlendro,
    'pelog' =>
      l10n.xenProvenancePelog,
    'pelogBarang' =>
      l10n.xenProvenancePelogBarang,
    'pelogSelisir' =>
      l10n.xenProvenanceSelisir,
    'justIntonation' =>
      l10n.xenProvenanceJustIntonation,
    'pythagorean' =>
      l10n.xenProvenancePythagorean,
    'meantone' =>
      l10n.xenProvenanceMeantone,
    'werckmeisterIII' =>
      l10n.xenProvenanceWerckmeister,
    'edo24' =>
      l10n.xenProvenanceEdo24,
    'edo19' =>
      l10n.xenProvenanceEdo19,
    'edo31' =>
      l10n.xenProvenanceEdo31,
    'bohlenPierce' =>
      l10n.xenProvenanceBohlenPierce,
    'harmonicSeries' =>
      l10n.xenProvenanceHarmonicSeries,
    'quarterToneCluster' =>
      l10n.xenProvenanceQuarterToneCluster,
    'edo17' =>
      l10n.xenProvenanceEdo17,
    'edo22' =>
      l10n.xenProvenanceEdo22,
    'edo15' =>
      l10n.xenProvenanceEdo15,
    'edo13' =>
      l10n.xenProvenanceEdo13,
    'edo16' =>
      l10n.xenProvenanceEdo16,
    'blackwoodDecatonic' =>
      l10n.xenProvenanceBlackwood,
    'carlosAlpha' =>
      l10n.xenProvenanceCarlosAlpha,
    'carlosBeta' =>
      l10n.xenProvenanceCarlosBeta,
    'carlosGamma' =>
      l10n.xenProvenanceCarlosGamma,
    'bohlenPierceLambda' =>
      l10n.xenProvenanceBohlenPierceLambda,
    'subharmonicSeries' =>
      l10n.xenProvenanceSubharmonicSeries,
    _ => _customProvenanceLabel(l10n, scale.provenance),
  };
}

/// Translates the provenances the app stamps on custom scales; any other text
/// was written by a person and is shown as is.
String _customProvenanceLabel(AppLocalizations l10n, String provenance) {
  return switch (provenance) {
    GFScalaFile.importedProvenance => l10n.xenProvenanceImportedScala,
    xenEditorProvenance => l10n.xenProvenanceMadeInGrooveForge,
    _ => provenance,
  };
}

/// Localised tab label for a scale family.
String xenFamilyLabel(AppLocalizations l10n, GFScaleFamily family) {
  switch (family) {
    case GFScaleFamily.western:
      return l10n.xenFamilyWestern;
    case GFScaleFamily.maqam:
      return l10n.xenFamilyMaqam;
    case GFScaleFamily.persian:
      return l10n.xenFamilyPersian;
    case GFScaleFamily.raga:
      return l10n.xenFamilyRaga;
    case GFScaleFamily.farEast:
      return l10n.xenFamilyFarEast;
    case GFScaleFamily.southeastAsia:
      return l10n.xenFamilySoutheastAsia;
    case GFScaleFamily.gamelan:
      return l10n.xenFamilyGamelan;
    case GFScaleFamily.africa:
      return l10n.xenFamilyAfrica;
    case GFScaleFamily.europe:
      return l10n.xenFamilyEurope;
    case GFScaleFamily.temperament:
      return l10n.xenFamilyTemperament;
    case GFScaleFamily.experimental:
      return l10n.xenFamilyExperimental;
    case GFScaleFamily.custom:
      return l10n.xenFamilyCustom;
  }
}

/// Note names for the twelve pitch classes.
///
/// Sharps throughout rather than context-sensitive spelling: a module whose
/// scales come from a dozen notational traditions has no single correct
/// enharmonic choice, and a stable strip is easier to aim at than one whose
/// labels change under the finger.
const List<String> _kPitchClassNames = [
  'C',
  'C#',
  'D',
  'D#',
  'E',
  'F',
  'F#',
  'G',
  'G#',
  'A',
  'A#',
  'B',
];

/// Name of a pitch class, 0 = C … 11 = B. Not localised — note letters are
/// the same in every language GrooveForge ships.
String xenRootName(int pitchClass) => _kPitchClassNames[pitchClass % 12];

/// Name of a MIDI note including its octave, e.g. 60 → "C4".
String xenNoteName(int midiNote) =>
    '${xenRootName(midiNote)}${(midiNote ~/ 12) - 1}';
