import 'dart:math' show min;

import 'package:flutter/material.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart'
    show GFPanelZone;
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';
import 'package:provider/provider.dart';

import '../../constants/soundfont_sentinels.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/scale_names.dart';
import '../../models/autotune_pitch.dart';
import '../../models/chord_detector.dart';
import '../../models/gfpa_plugin_instance.dart';
import '../../models/grooveforge_keyboard_plugin.dart';
import '../../models/plugin_instance.dart';
import '../../plugins/gf_jam_mode_plugin.dart';
import '../../services/audio_engine.dart';
import '../../services/rack_state.dart';
import '../song_form_link.dart';
import 'gfpa_label.dart';
import 'slot_cc_bindings.dart';

// ─── Design tokens ───────────────────────────────────────────────────────────

const _kPanelBg = Color(0xFF141414);
const _kPanelBorder = Color(0xFF2C2C2C);

// LED status colour of the pinned bar's ON/OFF switch.
const _kLedOn = Color(0xFF00E56A);

// Amber "LCD" display.
const _kLcdAmber = Color(0xFFFFAD2A);
const _kLcdBg = Color(0xFF080808);

// Channel badge of a module that follows the scale.
const _kTargetColor = Color(0xFF25B8D8);

// Accents of the display pads.
const _kBordersColor = Color(0xFF6090D0);
const _kDimColor = Color(0xFFEF4444);

// ─── Root widget ─────────────────────────────────────────────────────────────

/// Rack slot body for a GFPA Jam Mode plugin, on the cards every module
/// shares ([GFModulePanel]), read left to right as the signal flows:
///
/// - **Scale** (front): the live scale on an amber display, what it follows
///   (a keyboard's chords, the song's chord grid, nothing) and its type.
/// - **Modules** (front): the modules that play in that scale.
/// - **Listening** (fine): chord or bass note, and when the scale changes.
/// - **Display** (fine): framed scale keys, dimmed wrong notes, the pinned
///   bar.
/// - **MIDI controller** (fine): the CC bindings of the module.
///
/// The module is switched on and off by its slot header's power button; a
/// phone keeps the display above its tabs.
class GFpaJamModeSlotUI extends StatelessWidget {
  const GFpaJamModeSlotUI({super.key, required this.plugin});

  final GFpaPluginInstance plugin;

  // ── State helpers ─────────────────────────────────────────────────────────

  bool get _enabled => plugin.state['enabled'] != false;

  JamDetectionMode get _detectionMode {
    final s = plugin.state['detectionMode'] as String?;
    return s == JamDetectionMode.bassNote.name
        ? JamDetectionMode.bassNote
        : JamDetectionMode.chord;
  }

  int get _bpmLockBeats =>
      (plugin.state['bpmLockBeats'] as num?)?.toInt().clamp(0, 4) ?? 0;

  ScaleType get _scaleType {
    final s = plugin.state['scaleType'] as String?;
    if (s == null) return ScaleType.standard;
    return ScaleType.values.firstWhere(
      (v) => v.name == s,
      orElse: () => ScaleType.standard,
    );
  }

  void _update(RackState rack, Map<String, dynamic> delta) {
    rack.setGfpaPluginState(plugin.id, {...plugin.state, ...delta});
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final rack = context.read<RackState>();
    final engine = context.read<AudioEngine>();
    final l10n = AppLocalizations.of(context)!;

    return ListenableBuilder(
      listenable: engine.gfpaJamEntries,
      builder: (context, _) {
        // What can be followed or follow: the modules with a MIDI channel.
        final allSlots = rack.plugins
            .where((p) => p.midiChannel > 0 && p.id != plugin.id)
            .toList();
        final lcd = _JamLcd(
          plugin: plugin,
          engine: engine,
          allSlots: allSlots,
          scaleType: _scaleType,
          enabled: _enabled,
        );
        return Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 10),
          child: GFModulePanel(
            memoryKey: plugin,
            fineTuningLabel: l10n.gfpaPanelFineTuning,
            narrowHeader: (_) => lcd,
            cards: [
              _scaleCard(rack, allSlots, lcd, l10n),
              _modulesCard(rack, allSlots, l10n),
              _listenCard(rack, l10n),
              _displayCard(rack, engine, l10n),
              _ccCard(l10n),
            ],
          ),
        );
      },
    );
  }

  // ── Cards ─────────────────────────────────────────────────────────────────

  /// Scale: the display (on a wide screen; a phone keeps it above the tabs),
  /// what the scale follows and its type, the song form when it is followed.
  GFPanelCard _scaleCard(
    RackState rack,
    List<PluginInstance> allSlots,
    Widget lcd,
    AppLocalizations l10n,
  ) {
    return GFPanelCard(
      id: 'scale',
      // Named after what is picked first here, so "No source" on the
      // display points straight at this card (a phone's first tab).
      title: l10n.jamSourceCard,
      blocks: (m, _) => [
        GFPanelBlock(
          minWidth: 320,
          builder: (context, width) => _parts(m, [
            if (m.wide) lcd,
            _ScaleMenus(
              plugin: plugin,
              rack: rack,
              allSlots: allSlots,
              scaleType: _scaleType,
              metrics: m,
              onScaleType: (t) => _update(rack, {'scaleType': t.name}),
            ),
          ]),
        ),
      ],
      footer: plugin.masterSlotId == kJamSongMaster
          ? (_) => const SongFormLink()
          : null,
    );
  }

  /// Modules: those that play in the scale, and a menu to add one.
  GFPanelCard _modulesCard(
    RackState rack,
    List<PluginInstance> allSlots,
    AppLocalizations l10n,
  ) {
    return GFPanelCard(
      id: 'modules',
      title: l10n.xenTargets,
      blocks: (m, _) => [
        GFPanelBlock(
          minWidth: 260,
          builder: (context, width) => _parts(m, [
            _caption(m, l10n.jamModulesCaption),
            _TargetList(plugin: plugin, rack: rack, allSlots: allSlots, metrics: m),
          ]),
        ),
      ],
    );
  }

  /// Listening: what the scale is read from, and when it changes.
  GFPanelCard _listenCard(RackState rack, AppLocalizations l10n) {
    const syncBeats = [0, 1, 2, 4];
    final syncIndex = syncBeats.indexOf(_bpmLockBeats).clamp(0, 3);
    return GFPanelCard(
      id: 'listen',
      title: l10n.jamListenCard,
      zone: GFPanelZone.fine,
      blocks: (m, _) => [
        GFPanelBlock(
          minWidth: 330,
          builder: (context, width) => _parts(m, [
            GFSegmentedChoice(
              label: l10n.jamDetectLabel,
              options: [l10n.jamDetectChord, l10n.jamDetectBass],
              selectedIndex:
                  _detectionMode == JamDetectionMode.chord ? 0 : 1,
              segmentHeight: m.segmentHeight,
              onChanged: (i) => _update(rack, {
                'detectionMode': (i == 0
                        ? JamDetectionMode.chord
                        : JamDetectionMode.bassNote)
                    .name,
              }),
            ),
            _caption(
              m,
              _detectionMode == JamDetectionMode.chord
                  ? l10n.jamDetectChordCaption
                  : l10n.jamDetectBassCaption,
            ),
            GFSegmentedChoice(
              label: l10n.jamSyncLabel,
              options: [
                l10n.jamSyncNow,
                l10n.jamSyncBeat,
                l10n.jamSyncHalfBar,
                l10n.jamSyncBar,
              ],
              selectedIndex: syncIndex,
              segmentHeight: m.segmentHeight,
              onChanged: (i) => _update(rack, {'bpmLockBeats': syncBeats[i]}),
            ),
            _caption(
              m,
              syncIndex == 0
                  ? l10n.jamSyncNowCaption
                  : l10n.jamSyncLaterCaption,
            ),
          ]),
        ),
      ],
    );
  }

  /// Display: how the keyboards show the scale, and the pinned bar.
  GFPanelCard _displayCard(
    RackState rack,
    AudioEngine engine,
    AppLocalizations l10n,
  ) {
    return GFPanelCard(
      id: 'display',
      title: l10n.jamDisplayCard,
      zone: GFPanelZone.fine,
      blocks: (m, _) => [
        GFPanelBlock(
          minWidth: 260,
          builder: (context, width) => ListenableBuilder(
            // App-wide keyboard settings, not saved with this module.
            listenable: Listenable.merge([
              engine.showJamModeBorders,
              engine.highlightWrongNotes,
            ]),
            builder: (context, _) => _parts(m, [
              GFPadToggle(
                value: engine.showJamModeBorders.value,
                label: l10n.jamBorders,
                caption: l10n.jamBordersCaption,
                minHeight: m.padHeight,
                accent: _kBordersColor,
                onChanged: (v) {
                  engine.showJamModeBorders.value = v;
                  engine.stateNotifier.value++;
                },
              ),
              GFPadToggle(
                value: engine.highlightWrongNotes.value,
                label: l10n.jamDim,
                caption: l10n.jamDimCaption,
                minHeight: m.padHeight,
                accent: _kDimColor,
                onChanged: (v) {
                  engine.highlightWrongNotes.value = v;
                  engine.stateNotifier.value++;
                },
              ),
              GFPadToggle(
                value: plugin.pinned,
                label: l10n.jamModePinBelow,
                caption: l10n.jamPinCaption,
                minHeight: m.padHeight,
                onChanged: (_) => rack.toggleJamModePinned(plugin.id),
              ),
            ]),
          ),
        ),
      ],
    );
  }

  /// MIDI controller: the CC bindings of this module, learnt in place.
  GFPanelCard _ccCard(AppLocalizations l10n) {
    return GFPanelCard(
      id: 'cc',
      title: l10n.jamCcCard,
      zone: GFPanelZone.fine,
      // Compact mode: the slot header's CC button opens the list instead.
      blocks: (m, _) => m.compact ? const [] : [
        GFPanelBlock(
          minWidth: 280,
          builder: (context, width) => SlotCcBindings(
            slotId: plugin.id,
            registryId: plugin.pluginId,
            slotName: plugin.shownName,
            caption: l10n.jamCcCaption,
            metrics: m,
          ),
        ),
      ],
    );
  }

  /// A block's parts, one under the other with the panel's gap.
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
  static Widget _caption(GFPanelMetrics m, String text) =>
      GFHelpText(text, fontSize: m.labelFont);
}

// ─── Display ──────────────────────────────────────────────────────────────────

/// The amber display: the scale in play, in full, and what it follows. It
/// dims while the module is off, and follows the source's chords live.
class _JamLcd extends StatelessWidget {
  const _JamLcd({
    required this.plugin,
    required this.engine,
    required this.allSlots,
    required this.scaleType,
    required this.enabled,
  });

  final GFpaPluginInstance plugin;
  final AudioEngine engine;
  final List<PluginInstance> allSlots;
  final ScaleType scaleType;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final type = scaleTypeLabel(l10n, scaleType);
    if (plugin.masterSlotId == kJamSongMaster) {
      return ListenableBuilder(
        listenable: engine.songChord,
        builder: (context, _) => _box(
          context,
          _songScaleName(l10n, engine, plugin, scaleType),
          l10n.jamFollowsSong(type),
        ),
      );
    }
    final master =
        allSlots.where((s) => s.id == plugin.masterSlotId).firstOrNull;
    if (master == null) {
      return _box(context, l10n.jamNoSource, l10n.jamFollowsNothing);
    }
    final masterCh = master.midiChannel.clamp(1, 16) - 1;
    final source = l10n.jamFollowsChords(
      type,
      _slotLabel(context, master, separator: ' · '),
    );
    return ListenableBuilder(
      listenable: Listenable.merge([
        engine.gfpaJamEntries,
        engine.channels[masterCh].lastChord,
        engine.channels[masterCh].activeNotes,
      ]),
      builder: (context, _) => _box(
        context,
        _playedScaleName(l10n, engine, masterCh) ?? '— — —',
        source,
      ),
    );
  }

  /// The display itself: [name] large, [source] under it.
  Widget _box(BuildContext context, String name, String source) {
    final colour = enabled ? _kLcdAmber : _kLcdAmber.withValues(alpha: 0.3);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
      decoration: BoxDecoration(
        color: _kLcdBg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: enabled
              ? _kLcdAmber.withValues(alpha: 0.35)
              : const Color(0xFF2A2A36),
        ),
        boxShadow: enabled
            ? [
                BoxShadow(
                  color: _kLcdAmber.withValues(alpha: 0.06),
                  blurRadius: 14,
                ),
              ]
            : const [],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: colour,
              fontSize: 21,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            source,
            style: TextStyle(
              color: colour.withValues(alpha: enabled ? 0.6 : 0.25),
              fontSize: 12,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  /// The scale of what is played on the source channel [masterCh] —
  /// "A Aeolian" — or null before the module's engine entry exists.
  String? _playedScaleName(
    AppLocalizations l10n,
    AudioEngine engine,
    int masterCh,
  ) {
    final entry = engine.gfpaJamEntries.value
        .where((e) => e.masterCh == masterCh)
        .firstOrNull;
    if (entry == null) return null;
    if (entry.bassNoteMode) {
      // Bass-note mode builds the scale on the lowest note held.
      final active = engine.channels[masterCh].activeNotes.value;
      if (active.isEmpty) {
        return descriptiveScaleName(l10n, engine, null, entry.scaleType);
      }
      final rootPc = active.reduce(min) % 12;
      final synth = ChordMatch(_noteNameFromPc(rootPc), const {}, rootPc, false);
      return '${_noteNameFromPc(rootPc)} '
          '${descriptiveScaleName(l10n, engine, synth, entry.scaleType)}';
    }
    final chord = engine.channels[masterCh].lastChord.value;
    final name = descriptiveScaleName(l10n, engine, chord, entry.scaleType);
    return chord == null ? name : '${_noteNameFromPc(chord.rootPc)} $name';
  }
}

// ─── Scale menus ──────────────────────────────────────────────────────────────

/// "Follow [source]" and "Scale [type]", their labels right-aligned on the
/// left so the two menus line up, as in every module.
class _ScaleMenus extends StatelessWidget {
  const _ScaleMenus({
    required this.plugin,
    required this.rack,
    required this.allSlots,
    required this.scaleType,
    required this.metrics,
    required this.onScaleType,
  });

  final GFpaPluginInstance plugin;
  final RackState rack;
  final List<PluginInstance> allSlots;
  final ScaleType scaleType;
  final GFPanelMetrics metrics;
  final ValueChanged<ScaleType> onScaleType;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // Nothing, the song's chord grid, then each module with a channel.
    final sources = <String?>[null, kJamSongMaster, ...allSlots.map((s) => s.id)];
    final selected = sources.indexOf(plugin.masterSlotId).clamp(0, sources.length - 1);
    return Table(
      columnWidths: const {0: IntrinsicColumnWidth(), 1: FlexColumnWidth()},
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        _row(
          l10n.jamFollowLabel,
          GFDropdownSelector(
            label: '',
            options: [
              l10n.jamFollowNone,
              l10n.jamModeSongMaster,
              for (final s in allSlots) _slotLabel(context, s, separator: ' · '),
            ],
            selectedIndex: selected,
            onChanged: (i) => rack.setJamModeMaster(plugin.id, sources[i]),
          ),
        ),
        _row(
          l10n.xenScale,
          GFDropdownSelector(
            label: '',
            options: [for (final t in ScaleType.values) scaleTypeLabel(l10n, t)],
            selectedIndex: scaleType.index,
            onChanged: (i) => onScaleType(ScaleType.values[i]),
          ),
        ),
      ],
    );
  }

  /// One line of the table: the label, then its menu.
  TableRow _row(String label, Widget menu) {
    return TableRow(
      children: [
        Padding(
          padding: const EdgeInsets.only(right: 10, top: 4, bottom: 4),
          child: Text(
            label,
            textAlign: TextAlign.right,
            style: TextStyle(
              color: const Color(0xFFB9B9C8),
              fontSize: metrics.labelFont,
            ),
          ),
        ),
        Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: menu),
      ],
    );
  }
}

// ─── Modules that follow the scale ───────────────────────────────────────────

/// The modules that play in the scale, one row each (channel, whole name,
/// a button to remove it), then a menu to add another.
class _TargetList extends StatelessWidget {
  const _TargetList({
    required this.plugin,
    required this.rack,
    required this.allSlots,
    required this.metrics,
  });

  final GFpaPluginInstance plugin;
  final RackState rack;
  final List<PluginInstance> allSlots;
  final GFPanelMetrics metrics;

  /// What can follow this module's scale: the modules with a channel, and
  /// the audio effects that follow a scale (the Autotune), which have none.
  List<PluginInstance> get _candidates => [
        ...allSlots,
        for (final p in rack.plugins)
          if (p.midiChannel <= 0 &&
              p is GFpaPluginInstance &&
              followsScaleAsEffect(p.pluginId)) p,
      ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final candidates = _candidates;
    final targets = [
      for (final id in plugin.targetSlotIds)
        ...candidates.where((s) => s.id == id).take(1),
    ];
    final available = candidates
        .where((s) =>
            s.id != plugin.masterSlotId && !plugin.targetSlotIds.contains(s.id))
        .toList();
    final rowHeight = metrics.wide ? 40.0 : 48.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (targets.isEmpty)
          Text(
            l10n.jamNoTargets,
            style: TextStyle(
              color: const Color(0xFF8E8EA2),
              fontSize: metrics.labelFont,
              height: 1.45,
            ),
          ),
        for (final t in targets) ...[
          _targetRow(context, t, rowHeight, l10n),
          const SizedBox(height: 6),
        ],
        if (available.isNotEmpty) ...[
          const SizedBox(height: 4),
          _addButton(context, available, rowHeight, l10n),
        ],
      ],
    );
  }

  /// One module: its channel badge (none for an audio effect), its name,
  /// and the button that stops it following the scale.
  /// A driven module's name, then the patch it plays in a muted tone when
  /// the row has room for it.
  Widget _targetName(BuildContext context, PluginInstance target) {
    final patch = _patchName(context, target);
    return Row(
      children: [
        Flexible(
          child: Text(
            _shortName(context, target),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Color(0xFFECECF3), fontSize: 13),
          ),
        ),
        if (patch != null) ...[
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              patch,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Color(0xFF8E8EA2), fontSize: 12),
            ),
          ),
        ],
      ],
    );
  }

  Widget _targetRow(
    BuildContext context,
    PluginInstance target,
    double height,
    AppLocalizations l10n,
  ) {
    return Container(
      constraints: BoxConstraints(minHeight: height),
      padding: const EdgeInsets.only(left: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A22),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF2E2E3A)),
      ),
      child: Row(
        children: [
          if (target.midiChannel > 0) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: _kTargetColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                l10n.rackChannelShort(target.midiChannel),
                style: const TextStyle(
                  color: _kTargetColor,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(child: _targetName(context, target)),
          IconButton(
            tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
            onPressed: () => rack.removeJamModeTarget(plugin.id, target.id),
            icon: const Icon(Icons.close, size: 18, color: Color(0xFF9D9DB0)),
          ),
        ],
      ),
    );
  }

  /// "Add a module", opening the list of those that could follow.
  Widget _addButton(
    BuildContext context,
    List<PluginInstance> available,
    double height,
    AppLocalizations l10n,
  ) {
    return PopupMenuButton<String>(
      tooltip: l10n.xenAddTarget,
      onSelected: (id) => rack.addJamModeTarget(plugin.id, id),
      itemBuilder: (menuContext) => [
        for (final s in available)
          PopupMenuItem(
            value: s.id,
            child: Text(_slotLabel(menuContext, s, separator: ' · ')),
          ),
      ],
      child: Container(
        height: height,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: _kLcdAmber.withValues(alpha: 0.5)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.add, size: 18, color: _kLcdAmber),
            const SizedBox(width: 8),
            Text(
              l10n.xenAddTarget,
              style: const TextStyle(
                color: _kLcdAmber,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The amber frame of the pinned bar's display.
class _LcdContainer extends StatelessWidget {
  const _LcdContainer({required this.enabled, required this.child});

  final bool enabled;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: _kLcdBg,
        borderRadius: BorderRadius.circular(3),
        border: Border.all(
          color: enabled
              ? _kLcdAmber.withValues(alpha: 0.35)
              : Colors.white.withValues(alpha: 0.06),
        ),
        boxShadow: enabled
            ? [
                BoxShadow(
                  color: _kLcdAmber.withValues(alpha: 0.07),
                  blurRadius: 10,
                  spreadRadius: 2,
                ),
              ]
            : [],
      ),
      child: child,
    );
  }
}

// ─── Pinned jam mode bar ──────────────────────────────────────────────────────

/// Compact one-liner control strip rendered just below the transport bar for
/// every Jam Mode [GFpaPluginInstance] that has `pinned == true`.
///
/// Shows: slot name · LED (ON/OFF) · scale LCD.
///
/// Place this widget between [TransportBar] and the rack list in the screen
/// scaffold.
class PinnedJamModeBar extends StatelessWidget {
  const PinnedJamModeBar({super.key});

  @override
  Widget build(BuildContext context) {
    final rack = context.watch<RackState>();
    final engine = context.watch<AudioEngine>();

    final pinned = rack.plugins
        .whereType<GFpaPluginInstance>()
        .where((p) =>
            p.pluginId == 'com.grooveforge.jammode' && p.pinned)
        .toList();

    if (pinned.isEmpty) return const SizedBox.shrink();

    return Container(
      color: _kPanelBg,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(height: 1, color: _kPanelBorder),
          for (final plugin in pinned)
            _PinnedJamModeRow(plugin: plugin, engine: engine),
        ],
      ),
    );
  }
}

/// One compact row inside [PinnedJamModeBar] for a single Jam Mode slot.
///
/// Shows: slot name · LED toggle · scale LCD (live scale name).
class _PinnedJamModeRow extends StatelessWidget {
  const _PinnedJamModeRow({
    required this.plugin,
    required this.engine,
  });

  final GFpaPluginInstance plugin;
  final AudioEngine engine;

  bool get _enabled => plugin.state['enabled'] != false;

  @override
  Widget build(BuildContext context) {
    final rack = context.read<RackState>();
    final enabled = _enabled;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      child: Row(
        children: [
          // Slot name.
          Text(
            plugin.shownName,
            style: const TextStyle(
              color: _kLcdAmber,
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(width: 10),
          Container(width: 1, height: 20, color: _kPanelBorder),
          const SizedBox(width: 10),

          // Compact LED toggle — ON / OFF.
          GestureDetector(
            onTap: () =>
                rack.setJamModeEnabled(plugin.id, enabled: !enabled),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: enabled
                    ? _kLedOn.withValues(alpha: 0.12)
                    : Colors.white.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(4),
                border: Border.all(
                  color: enabled ? _kLedOn : Colors.white24,
                ),
                boxShadow: enabled
                    ? [
                        BoxShadow(
                          color: _kLedOn.withValues(alpha: 0.3),
                          blurRadius: 6,
                        )
                      ]
                    : [],
              ),
              child: Text(
                enabled
                    ? AppLocalizations.of(context)!.jamModeOn
                    : AppLocalizations.of(context)!.jamModeOff,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  color: enabled ? _kLedOn : Colors.white60,
                  letterSpacing: 0.8,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),

          // Live scale LCD.
          Expanded(
            child: _PinnedScaleLcd(
              plugin: plugin,
              engine: engine,
              enabled: enabled,
            ),
          ),
        ],
      ),
    );
  }
}

/// Live scale-name LCD used inside [_PinnedJamModeRow].
///
/// Reacts to chord / active-note changes on the master channel so the pinned
/// bar always shows the current scale without polling.
class _PinnedScaleLcd extends StatelessWidget {
  const _PinnedScaleLcd({
    required this.plugin,
    required this.engine,
    required this.enabled,
  });

  final GFpaPluginInstance plugin;
  final AudioEngine engine;
  final bool enabled;

  /// Reads the current scale type directly from [plugin.state] so that every
  /// build — whether triggered by a parent rebuild or by the live listenables
  /// inside this widget — always sees the latest value rather than a snapshot
  /// that was fixed at construction time.
  ScaleType get _scaleType {
    final s = plugin.state['scaleType'] as String?;
    if (s == null) return ScaleType.standard;
    return ScaleType.values.firstWhere(
      (v) => v.name == s,
      orElse: () => ScaleType.standard,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final rack = context.read<RackState>();

    // No master slot — show a non-interactive placeholder.
    if (plugin.masterSlotId == null) {
      return _popupWrapper(context, rack, _lcdBox(l10n.jamModeNoMaster));
    }

    // The song's chord grid as master: follow the chord it gives.
    if (plugin.masterSlotId == kJamSongMaster) {
      return ListenableBuilder(
        listenable: engine.songChord,
        builder: (context, _) => _popupWrapper(
          context,
          rack,
          _lcdBox(_songScaleLabel(l10n, engine, plugin, _scaleType)),
        ),
      );
    }

    // Resolve master slot → 0-based channel index used by the engine.
    final masterSlot = rack.plugins
        .cast<PluginInstance?>()
        .firstWhere((p) => p?.id == plugin.masterSlotId, orElse: () => null);
    if (masterSlot == null) {
      return _popupWrapper(context, rack, _lcdBox('— — —'));
    }
    final masterCh = (masterSlot.midiChannel.clamp(1, 16)) - 1;

    return ListenableBuilder(
      listenable: Listenable.merge([
        engine.gfpaJamEntries,
        engine.channels[masterCh].lastChord,
        engine.channels[masterCh].activeNotes,
      ]),
      builder: (context, _) {
        final entry = engine.gfpaJamEntries.value
            .where((e) => e.masterCh == masterCh)
            .firstOrNull;

        if (entry == null) {
          return _popupWrapper(context, rack, _lcdBox('— — —'));
        }

        const taggedTypes = {
          ScaleType.standard,
          ScaleType.jazz,
          ScaleType.classical,
          ScaleType.asiatic,
          ScaleType.oriental,
        };
        final rawTag = scaleTypeLabel(l10n, entry.scaleType);
        final typeTag =
            taggedTypes.contains(entry.scaleType) ? ' [$rawTag]' : '';

        String label;
        if (entry.bassNoteMode) {
          final active = engine.channels[masterCh].activeNotes.value;
          if (active.isNotEmpty) {
            final rootPc = active.reduce(min) % 12;
            final synth =
                ChordMatch(_noteNameFromPc(rootPc), const {}, rootPc, false);
            label =
                '${_noteNameFromPc(rootPc)} ${descriptiveScaleName(l10n, engine, synth, entry.scaleType)}$typeTag';
          } else {
            label =
                '${descriptiveScaleName(l10n, engine, null, entry.scaleType)}$typeTag';
          }
        } else {
          final chord = engine.channels[masterCh].lastChord.value;
          final scalePart = chord != null
              ? '${_noteNameFromPc(chord.rootPc)} ${descriptiveScaleName(l10n, engine, chord, entry.scaleType)}'
              : descriptiveScaleName(l10n, engine, null, entry.scaleType);
          label = '$scalePart$typeTag';
        }

        return _popupWrapper(context, rack, _lcdBox(label));
      },
    );
  }

  /// Wraps [child] in a [PopupMenuButton] that lets the user pick a new scale
  /// type — identical behaviour to the full-rack [_ScaleLcdSelector].
  Widget _popupWrapper(BuildContext context, RackState rack, Widget child) {
    final l10n = AppLocalizations.of(context)!;
    return Tooltip(
      message: l10n.jamModeScaleTypeTooltip(scaleTypeLabel(l10n, _scaleType)),
      child: PopupMenuButton<ScaleType>(
        color: const Color(0xFF1C1C1C),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        onSelected: (s) => rack.setGfpaPluginState(
          plugin.id,
          {...plugin.state, 'scaleType': s.name},
        ),
        itemBuilder: (_) => [
          for (final s in ScaleType.values)
            PopupMenuItem(
              value: s,
              height: 32,
              child: Row(
                children: [
                  if (s == _scaleType)
                    const Icon(Icons.check, size: 11, color: _kLcdAmber)
                  else
                    const SizedBox(width: 11),
                  const SizedBox(width: 6),
                  Text(
                    scaleTypeLabel(l10n, s),
                    style: TextStyle(
                      fontSize: 12,
                      color: s == _scaleType ? _kLcdAmber : Colors.white70,
                    ),
                  ),
                ],
              ),
            ),
        ],
        child: child,
      ),
    );
  }

  Widget _lcdBox(String text) {
    return _LcdContainer(
      enabled: enabled,
      child: Row(
        children: [
          Flexible(
            child: Text(
              text.toUpperCase(),
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w800,
                color: enabled ? _kLcdAmber : _kLcdAmber.withValues(alpha: 0.25),
                letterSpacing: 1.2,
              ),
            ),
          ),
          const SizedBox(width: 4),
          // Edit chevron hints that the LCD is tappable.
          Icon(
            Icons.edit,
            size: 9,
            color: enabled ? _kLcdAmber.withValues(alpha: 0.5) : Colors.white12,
          ),
        ],
      ),
    );
  }
}

// ─── Helpers ──────────────────────────────────────────────────────────────────

/// The LCD text of a Jam Mode slot whose master is the song's chord grid:
/// the scale of the chord written at the transport position, as for a
/// played chord, or the scale type alone when no chord is sounding.
String _songScaleLabel(
  AppLocalizations l10n,
  AudioEngine engine,
  GFpaPluginInstance plugin,
  ScaleType scaleType,
) {
  if (plugin.targetSlotIds.isEmpty) return '— — —';
  const taggedTypes = {
    ScaleType.standard,
    ScaleType.jazz,
    ScaleType.classical,
    ScaleType.asiatic,
    ScaleType.oriental,
  };
  final rawTag = scaleTypeLabel(l10n, scaleType);
  final typeTag = taggedTypes.contains(scaleType) ? ' [$rawTag]' : '';
  final chord = engine.songChord.value;
  if (chord == null) {
    return '${descriptiveScaleName(l10n, engine, null, scaleType)}$typeTag';
  }
  // Bass-note mode builds the scale on the chord's root alone.
  final bassNote = plugin.state['detectionMode'] == 'bassNote';
  final named = bassNote
      ? ChordMatch(_noteNameFromPc(chord.rootPc), const {}, chord.rootPc, false)
      : chord;
  final name = descriptiveScaleName(l10n, engine, named, scaleType);
  return '${_noteNameFromPc(chord.rootPc)} $name$typeTag';
}

/// The scale of the chord the song's grid gives at the transport position,
/// in full ("A Aeolian"), or the scale type alone when no chord sounds —
/// the display's large line, which says the type on its own line.
String _songScaleName(
  AppLocalizations l10n,
  AudioEngine engine,
  GFpaPluginInstance plugin,
  ScaleType scaleType,
) {
  final chord = engine.songChord.value;
  if (chord == null) return descriptiveScaleName(l10n, engine, null, scaleType);
  // Bass-note mode builds the scale on the chord's root alone.
  final bassNote = plugin.state['detectionMode'] == 'bassNote';
  final named = bassNote
      ? ChordMatch(_noteNameFromPc(chord.rootPc), const {}, chord.rootPc, false)
      : chord;
  return '${_noteNameFromPc(chord.rootPc)} '
      '${descriptiveScaleName(l10n, engine, named, scaleType)}';
}

/// The note name of pitch class [pc] (0 = C), with flats for the black keys.
String _noteNameFromPc(int pc) {
  const names = ['C', 'C#', 'D', 'Eb', 'E', 'F', 'F#', 'G', 'Ab', 'A', 'Bb', 'B'];
  return names[pc % 12];
}

/// Label of a rack slot in the MASTER / TARGETS pickers: its MIDI channel
/// ("CH 2") followed by [separator] and its short name.
String _slotLabel(BuildContext context, PluginInstance s,
    {required String separator}) {
  // An audio effect (the Autotune) has no channel to show.
  if (s.midiChannel <= 0) return _shortName(context, s);
  final channel = AppLocalizations.of(context)!.rackChannelShort(s.midiChannel);
  return '$channel$separator${_shortName(context, s)}';
}

/// Display name of a rack slot: the name on its rack header (the one the
/// user chose, else the module's own), so the Jam names a module the way
/// the rack does.
String _shortName(BuildContext context, PluginInstance s) =>
    gfpaSlotHeaderName(AppLocalizations.of(context)!, s);

/// The patch a keyboard [s] plays ("Piano 1"), read from its soundfont's
/// presets; null for another module, a MIDI-only keyboard or a soundfont
/// whose presets are not loaded yet.
String? _patchName(BuildContext context, PluginInstance s) {
  if (s is! GrooveForgeKeyboardPlugin || s.midiChannel <= 0) return null;
  final engine = context.read<AudioEngine>();
  final index = s.midiChannel - 1;
  if (index >= engine.channels.length) return null;
  final state = engine.channels[index];
  final path = state.soundfontPath;
  if (path == null || path == kMidiControllerOnlySoundfont) return null;
  return engine.sf2Presets[path]?[state.bank]?[state.program];
}
