import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../models/autotune_pitch.dart';
import '../../models/harmonizer_voicing.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart'
    show GFEffectPlugin, GFMidiDescriptorPlugin, GFPluginRegistry;
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/audio_looper_plugin_instance.dart';
import '../../models/audio_port_id.dart';
import '../../models/bass_generator_plugin_instance.dart';
import '../../models/drum_generator_plugin_instance.dart';
import '../../models/gfpa_plugin_instance.dart';
import '../../models/grooveforge_keyboard_plugin.dart';
import '../../models/live_input_source_plugin_instance.dart';
import '../../models/looper_plugin_instance.dart';
import '../../models/plugin_instance.dart';
import '../../models/vst3_plugin_instance.dart'; // Vst3PluginInstance, Vst3PluginType
import '../../services/audio_graph.dart';
import '../../services/rack_state.dart';
import '../../services/patch_drag_controller.dart';
import '../patch_cable_overlay.dart';
import '../patch_harmony_links.dart';
import 'gfpa_label.dart';
import 'looper_back_panel.dart';
import 'rack_reorder.dart';
import 'rack_slot_chrome.dart';
import 'rack_slot_family.dart';
import 'rack_slot_icon.dart';

/// The "back panel" view of a rack slot shown when the patch view is active.
///
/// Inputs on the left half, outputs on the right, each grouped by signal
/// family (MIDI / Audio / Data), like the back of a hardware rack. Folded
/// (one fold per module, shared with the front panel) it keeps every jack,
/// smaller and with short labels, on one line or two.
///
/// Each jack's [GlobalKey] points to the circle widget (24×24, 18×18 folded) so that
/// [PatchCableOverlay] can compute exact jack-centre positions for bezier
/// cable routing, and [_handleDragEnd] uses the same region as the drop zone.
class SlotBackPanelWidget extends StatelessWidget {
  final PluginInstance plugin;

  /// Jack GlobalKeys keyed by "$slotId:${portId.name}".
  /// Each key is attached to the 24×24 circle [SizedBox] so cable endpoints
  /// land precisely on the jack hole.
  final Map<String, GlobalKey> jackKeys;

  final VoidCallback onFlipToFront;

  const SlotBackPanelWidget({
    super.key,
    required this.plugin,
    required this.jackKeys,
    required this.onFlipToFront,
    this.focused = false,
    this.onNameTap,
    this.forceFolded = false,
  });

  /// Shows the panel folded whatever its own fold: the whole rack folds
  /// while a module is moved, when the preference asks for it.
  final bool forceFolded;

  /// Whether this module's cables are in focus (the others fade).
  final bool focused;

  /// Called on a tap on the module's name: focuses its cables.
  final VoidCallback? onNameTap;

  // ── Port layout per plugin type ──────────────────────────────────────────

  /// The jacks on the back of [plugin], inputs and outputs, as the patch
  /// view draws them. Also lists where a cable's end can be moved to.
  static List<AudioPortId> portsFor(PluginInstance plugin) {
    if (plugin is AudioLooperPluginInstance) {
      // The audio looper accepts stereo audio IN (from cabled instruments).
      // No audio OUT — playback goes directly to the master mix in C++.
      return [AudioPortId.audioIn];
    }

    if (plugin is LiveInputSourcePluginInstance) {
      // Pure source node: stereo audio OUT only, cable into any effect.
      return [AudioPortId.audioOut];
    }

    if (plugin is BassGeneratorPluginInstance) {
      // A MIDI OUT only: the bass plays on the instruments it is cabled
      // into (the "Plays on" menu on its front lays that cable).
      return const [AudioPortId.midiOut];
    }

    if (plugin is DrumGeneratorPluginInstance) {
      // MIDI OUT into instruments (a Chip's drum kit) plays the hits there;
      // cabled nowhere, they play the slot's own soundfont, on AUDIO OUT.
      return const [AudioPortId.midiOut, AudioPortId.audioOut];
    }

    if (plugin is LooperPluginInstance) {
      // No jacks: the looper listens to every instrument by itself and
      // replays each track on its own instrument. Its back shows a
      // diagnostic panel instead ([LooperBackPanel]).
      return const [];
    }

    if (plugin is GrooveForgeKeyboardPlugin) {
      // MIDI IN also takes Jam Mode's or Xen's scale; MIDI OUT also gives
      // them this keyboard's chords (see patch_harmony_links.dart).
      return [
        AudioPortId.midiIn,
        AudioPortId.midiOut,
        AudioPortId.audioOut,
      ];
    }

    if (plugin is GFpaPluginInstance) {
      if (plugin.pluginId == 'com.grooveforge.vocoder') {
        // The voice comes in on the audio inputs, the notes from a
        // keyboard on MIDI IN; the keyboard also brings its tuning.
        return [
          AudioPortId.midiIn,
          AudioPortId.audioIn,
          AudioPortId.audioOut,
        ];
      }
      // Jam Mode and Xen: a keyboard's chords come in on MIDI IN (Xen
      // takes its tonic from them), the scale goes out on MIDI OUT (Xen
      // also retunes; its panel says which targets get which half).
      if (plugin.pluginId == 'com.grooveforge.jammode' ||
          plugin.pluginId == 'com.grooveforge.xen') {
        return [AudioPortId.midiIn, AudioPortId.midiOut];
      }
      // Theremin and Stylophone expose a MIDI OUT jack so they can drive
      // connected instruments (GFK, VST3, etc.) as expressive MIDI controllers.
      if (plugin.pluginId == 'com.grooveforge.stylophone' ||
          plugin.pluginId == 'com.grooveforge.theremin') {
        return [
          AudioPortId.midiIn,
          AudioPortId.midiOut,
          AudioPortId.audioOut,
        ];
      }
      // Riff and Chip are descriptor-backed instruments: they play MIDI
      // into audio, so they get an instrument's jacks despite their
      // effect-style descriptors. Their MIDI IN also takes Xen's tuning.
      if (isPoolInstrumentId(plugin.pluginId)) {
        return [
          AudioPortId.midiIn,
          AudioPortId.audioOut,
        ];
      }
      // Look up the plugin type from the registry. Descriptor-based effect
      // plugins (GFEffectPlugin) process audio: they need stereo IN + OUT and
      // no MIDI jack. Unknown or unregistered plugins fall back to instrument
      // layout (MIDI IN + audio OUT) to match the pre-existing behaviour.
      final registered = GFPluginRegistry.instance.findById(plugin.pluginId);
      if (registered is GFEffectPlugin) {
        final ports = [
          AudioPortId.audioIn,
          AudioPortId.audioOut,
        ];
        // The Audio Harmonizer's Scale Lock and the Autotune need to be told
        // which scale to follow, and an audio effect has no MIDI channel to
        // infer one from. A MIDI IN makes the answer a cable: patch the Xen
        // module you mean. The Audio Harmonizer also takes a keyboard there,
        // to voice its parts on its chords.
        if (kScaleFollowingAudioEffects.contains(plugin.pluginId) ||
            kChordFollowingHarmonizers.contains(plugin.pluginId)) {
          ports.insert(0, AudioPortId.midiIn);
        }
        return ports;
      }

      // A MIDI FX makes no sound, so it has no audio jack: its output can
      // go on down a cable, into the next FX of a chain or onto another
      // instrument; left free, it goes back to the instrument that played
      // the notes. The MIDI Harmonizer's MIDI IN takes the notes to
      // harmonize; the keyboard whose chords set its voices, when another
      // one, is picked in its panel: a second MIDI cable would read as
      // more notes to play.
      if (registered is GFMidiDescriptorPlugin) {
        return [AudioPortId.midiIn, AudioPortId.midiOut];
      }

      // Anything else is taken for an instrument.
      return [AudioPortId.midiIn, AudioPortId.audioOut];
    }

    if (plugin is Vst3PluginInstance) {
      // Effect and analyzer plugins process audio — no MIDI IN/OUT jack.
      // Instruments receive MIDI note streams — expose MIDI IN.
      if (plugin.pluginType == Vst3PluginType.effect ||
          plugin.pluginType == Vst3PluginType.analyzer) {
        return [
          AudioPortId.audioIn,
          AudioPortId.audioOut,
        ];
      }
      return [
        AudioPortId.midiIn,
        AudioPortId.audioIn,
        AudioPortId.audioOut,
      ];
    }

    return [AudioPortId.midiIn, AudioPortId.audioOut];
  }

  /// Below this width a folded panel takes two lines (its header, then its
  /// jacks); from it up, one.
  static const double foldedOneLineWidth = 600;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final ports = portsFor(plugin);
    // One fold per module, shared with its front panel.
    final ownFold = context.select<RackState, bool>(
      (r) => r.isCollapsed(plugin.id),
    );
    final folded = forceFolded || ownFold;
    // Rebuild on a rename.
    context.select<RackState, String?>((_) => plugin.customName);

    final family = rackSlotFamilyFor(plugin).color;
    final header = _BackPanelHeader(
      focused: focused,
      onNameTap: onNameTap,
      slotId: plugin.id,
      folded: folded,
      onFold:
          () => context.read<RackState>().setCollapsed(
            plugin.id,
            collapsed: !ownFold,
          ),
      icon: rackSlotIconFor(plugin),
      family: family,
      movable: plugin is! LooperPluginInstance,
      displayName: gfpaSlotHeaderName(l10n, plugin),
      onFlipToFront: onFlipToFront,
    );

    // The same frame as the module's front: card colour, the family's
    // header band and the stripe down the left edge, and the same gap to
    // the next module, so a module reads as one unit on both faces.
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Stack(
        children: [
          switch ((folded, _hasNoJacks)) {
            // A folded looper has no jacks to keep: its name is enough.
            (true, true) => _band(header, family),
            (true, false) => _buildFolded(header, family, ports, l10n),
            (false, _) => _buildFull(header, family, ports, l10n),
          },
          RackFamilyStripe(color: family),
        ],
      ),
    );
  }

  /// [child] in the family's header band, padded like the front header.
  static Widget _band(Widget child, Color family) => Container(
    padding: const EdgeInsets.fromLTRB(6, 3, 8, 3),
    decoration: rackHeaderBand(family),
    child: child,
  );

  /// Whether this module has no jacks at all (the looper, the bass): folded,
  /// its name is enough.
  bool get _hasNoJacks =>
      plugin is LooperPluginInstance || plugin is BassGeneratorPluginInstance;

  /// The unfolded panel: the header, then the jacks with their full labels,
  /// grouped by family.
  Widget _buildFull(
    Widget header,
    Color family,
    List<AudioPortId> ports,
    AppLocalizations l10n,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _band(header, family),
        // ── Jacks: inputs on the left, outputs on the right ──────────────
        // (the looper has none: it shows what it listens to instead)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
          child: _fullBody(ports, l10n),
        ),
      ],
    );
  }

  /// What the unfolded back shows under its header: the jacks, or for the
  /// looper and the bass, which have none, what they listen to.
  Widget _fullBody(List<AudioPortId> ports, AppLocalizations l10n) {
    if (plugin is LooperPluginInstance) {
      return LooperBackPanel(slotId: plugin.id);
    }
    if (plugin is BassGeneratorPluginInstance) {
      return Text(
        l10n.bassBackPanelHint,
        style: const TextStyle(fontSize: 12, color: Colors.white54),
      );
    }
    return _buildSides(ports, plugin, l10n);
  }

  /// The folded panel: every jack still there, so every cable still works,
  /// but small, with short labels and no family titles (the colours tell
  /// the families apart). One line on a wide screen, the header then the
  /// jacks on a phone.
  Widget _buildFolded(
    _BackPanelHeader header,
    Color family,
    List<AudioPortId> ports,
    AppLocalizations l10n,
  ) {
    final jacks = _buildFoldedSides(ports, l10n);
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < foldedOneLineWidth) {
          // The header band, then the jacks under it.
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _band(header, family),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                child: jacks,
              ),
            ],
          );
        }
        // One line, all in the band: the header's name keeps at most a
        // third of the width, the jacks take the rest, and the flip and ×
        // buttons stay at the end of the line, as on an unfolded module.
        return _band(
          Row(
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: constraints.maxWidth / 3,
                ),
                child: header.withoutActions(),
              ),
              const SizedBox(width: 12),
              Expanded(child: jacks),
              ...header.actions(),
            ],
          ),
          family,
        );
      },
    );
  }

  /// The folded panel's jacks: inputs on the left, outputs on the right, as
  /// unfolded, in the same order, so the cables keep their diagonals.
  Widget _buildFoldedSides(List<AudioPortId> ports, AppLocalizations l10n) {
    Widget side(bool inputs) => Align(
      alignment: Alignment.centerLeft,
      child: Wrap(
        children: [
          for (final port in _familyOrder(ports))
            if (port.isInput == inputs)
              _JackWidget(
                key: ValueKey('jack_${plugin.id}_${port.name}'),
                slotId: plugin.id,
                port: port,
                jackKey: _JackSection._circleKey(plugin.id, port, jackKeys),
                l10n: l10n,
                compact: true,
              ),
        ],
      ),
    );
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: side(true)),
          _sectionDivider(),
          Expanded(child: side(false)),
        ],
      ),
    );
  }

  /// [ports] in family order: MIDI, then AUDIO.
  static List<AudioPortId> _familyOrder(List<AudioPortId> ports) => [
    ...ports.where((p) => p.isMidi),
    ...ports.where((p) => !p.isMidi),
  ];

  /// Lays the jacks out in two halves: every input on the left, every
  /// output on the right, each half in the same family order (MIDI, then
  /// AUDIO).
  ///
  /// The rack mostly runs downwards (a keyboard above the effects it
  /// feeds), so a cable leaves the right half of one panel and lands in
  /// the left half of a panel below: it hangs as a long diagonal instead of
  /// a vertical line, and with the same order on both sides the cables
  /// between two modules run side by side without crossing. Each half
  /// wraps its families onto more lines when the panel is narrow, so the
  /// rule holds on a phone as on a desktop.
  Widget _buildSides(
    List<AudioPortId> ports,
    PluginInstance plugin,
    AppLocalizations l10n,
  ) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _buildSide(
              ports.where((p) => p.isInput).toList(),
              plugin,
              l10n,
            ),
          ),
          _sectionDivider(),
          Expanded(
            child: _buildSide(
              ports.where((p) => p.isOutput).toList(),
              plugin,
              l10n,
            ),
          ),
        ],
      ),
    );
  }

  /// One half of the panel: [ports] grouped by family, families side by
  /// side, wrapping onto a new line when they do not fit.
  Widget _buildSide(
    List<AudioPortId> ports,
    PluginInstance plugin,
    AppLocalizations l10n,
  ) {
    final families = [
      ('MIDI', ports.where((p) => p.isMidi).toList()),
      ('AUDIO', ports.where((p) => !p.isMidi).toList()),
    ];
    return Align(
      alignment: Alignment.topLeft,
      child: Wrap(
        spacing: 12,
        runSpacing: 10,
        children: [
          for (final (label, familyPorts) in families)
            if (familyPorts.isNotEmpty)
              _JackSection(
                label: label,
                ports: familyPorts,
                plugin: plugin,
                jackKeys: jackKeys,
                l10n: l10n,
              ),
        ],
      ),
    );
  }

  /// A thin vertical separator between the inputs and the outputs.
  Widget _sectionDivider() => Container(
    width: 1,
    margin: const EdgeInsets.symmetric(horizontal: 12),
    color: const Color(0xFF2A2A44),
  );
}

// ── Header ────────────────────────────────────────────────────────────────────

class _BackPanelHeader extends StatelessWidget {
  /// The module this panel belongs to, moved by the handle.
  final String slotId;

  /// Whether the module's cables are in focus: the name lights up.
  final bool focused;

  /// Focuses (or releases) the module's cables.
  final VoidCallback? onNameTap;

  /// Whether the module is folded, here and on its front panel.
  final bool folded;

  /// Folds or unfolds the module.
  final VoidCallback? onFold;

  /// The module's icon, the same as on its front panel.
  final IconData icon;

  /// The module family's colour, for the icon and the focused name.
  final Color family;

  /// False for the MIDI Looper, which stays at the top of the rack.
  final bool movable;

  /// The module's name, as on its front header.
  final String displayName;

  /// Turns the rack around to its front.
  final VoidCallback onFlipToFront;

  /// False when the flip and × buttons are drawn elsewhere: at the end of
  /// a folded module's one-line band, after its jacks.
  final bool showActions;

  const _BackPanelHeader({
    this.showActions = true,
    this.focused = false,
    this.onNameTap,
    this.folded = false,
    this.onFold,
    this.movable = true,
    required this.slotId,
    required this.icon,
    required this.family,
    required this.displayName,
    required this.onFlipToFront,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        // As on the front: a tap folds the module, a hold moves it. A folded
        // back panel keeps every jack, smaller, so its cables stay plugged.
        RackReorderHandle(
          slotId: slotId,
          onTap: onFold,
          folded: folded,
          movable: movable,
        ),
        const SizedBox(width: 2),
        // Padded like the front's activity icon, so both faces line up.
        Padding(
          padding: const EdgeInsets.all(4),
          child: Icon(icon, size: 18, color: family),
        ),
        const SizedBox(width: 8),
        Expanded(child: _name()),
        if (showActions) ...actions(),
      ],
    );
  }

  /// The buttons at the end of the header: back to the front, and remove.
  List<Widget> actions() => [
    RackFaceFlipButton(toBack: false, onPressed: onFlipToFront),
    RackRemoveButton(slotId: slotId),
  ];

  /// The same header without its buttons, for a line that puts them last.
  _BackPanelHeader withoutActions() => _BackPanelHeader(
    showActions: false,
    focused: focused,
    onNameTap: onNameTap,
    folded: folded,
    onFold: onFold,
    movable: movable,
    slotId: slotId,
    icon: icon,
    family: family,
    displayName: displayName,
    onFlipToFront: onFlipToFront,
  );

  /// The module's name, as on the front. A tap puts this module's cables
  /// in focus: the name takes the family colour and an eye shows.
  Widget _name() {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onNameTap,
      child: Row(
        children: [
          Flexible(
            child: Text(
              displayName,
              style: TextStyle(
                color: focused ? family : Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.bold,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (focused) ...[
            const SizedBox(width: 6),
            Icon(Icons.visibility, size: 14, color: family),
          ],
        ],
      ),
    );
  }
}

// ── Jack section ──────────────────────────────────────────────────────────────

/// A labelled group of jacks belonging to one signal family (MIDI / Audio / Data).
///
/// When [spreadEvenly] is true (used for the Audio section) jacks are
/// distributed across the available width with [MainAxisAlignment.spaceAround].
/// Otherwise they are laid out compactly from the left.
class _JackSection extends StatelessWidget {
  final String label;
  final List<AudioPortId> ports;
  final PluginInstance plugin;
  final Map<String, GlobalKey> jackKeys;
  final AppLocalizations l10n;

  const _JackSection({
    required this.label,
    required this.ports,
    required this.plugin,
    required this.jackKeys,
    required this.l10n,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Family label.
        Text(
          label,
          style: const TextStyle(
            color: Color(0xFF8899BB),
            fontSize: 10,
            letterSpacing: 1.2,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        // Jack row — spread or compact.
        // A Wrap rather than a Row: when the half panel is too narrow for
        // every jack, the last ones go to a second line instead of
        // overflowing.
        Wrap(
          runSpacing: 8,
          children:
              ports
                  .map(
                    (port) => _JackWidget(
                      key: ValueKey('jack_${plugin.id}_${port.name}'),
                      slotId: plugin.id,
                      port: port,
                      jackKey: _circleKey(plugin.id, port, jackKeys),
                      l10n: l10n,
                    ),
                  )
                  .toList(),
        ),
      ],
    );
  }

  /// Returns (or creates) the [GlobalKey] for the jack circle of [slotId]/[port].
  ///
  /// This key is placed on the 24×24 [SizedBox] that wraps the visible circle,
  /// so both cable endpoints and drop-zone detection use the exact jack position.
  static GlobalKey _circleKey(
    String slotId,
    AudioPortId port,
    Map<String, GlobalKey> jackKeys,
  ) {
    return jackKeys.putIfAbsent('$slotId:${port.name}', GlobalKey.new);
  }
}

// ── Jack widget ───────────────────────────────────────────────────────────────

/// A single virtual jack: coloured circle + label beneath.
///
/// The [jackKey] is assigned to the 24×24 [SizedBox] wrapping the circle,
/// NOT to the whole widget. This ensures [PatchCableOverlay] resolves cable
/// endpoints to the visual centre of the jack hole rather than the widget's
/// centre (which includes the label text below the circle).
class _JackWidget extends StatefulWidget {
  final String slotId;
  final AudioPortId port;

  /// Key placed on the 24×24 circle SizedBox — used by the cable overlay for
  /// precise jack-centre position lookups.
  final GlobalKey jackKey;

  final AppLocalizations l10n;

  /// The folded panel's jack: a smaller circle and a short label, with a
  /// touch area still a finger wide.
  final bool compact;

  const _JackWidget({
    super.key,
    required this.slotId,
    required this.port,
    required this.jackKey,
    required this.l10n,
    this.compact = false,
  });

  @override
  State<_JackWidget> createState() => _JackWidgetState();
}

class _JackWidgetState extends State<_JackWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseCtrl;
  late final Animation<double> _pulseAnim;

  /// When and where the press now on this jack went down.
  Duration? _downAt;
  Offset? _downPos;

  /// When and where the last tap on this jack (a short, still press) was
  /// released: a press right after it is the second half of a double tap.
  Duration? _lastTapUpAt;
  Offset? _lastTapUpPos;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _pulseAnim = Tween<double>(
      begin: 0.6,
      end: 1.0,
    ).animate(CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final graph = context.watch<AudioGraph>();
    final dragCtrl = context.watch<PatchDragController>();

    // Harmony links live in the modules, not the graph: watched apart.
    final hasHarmonyLink = context.select<RackState, bool>(
      (rack) => deriveHarmonyCables(rack.plugins).any(_harmonyLinkPlugsHere),
    );
    final isConnected = hasHarmonyLink || _isConnected(graph);
    final isDragActive = dragCtrl.isDragging;

    final isCompatible =
        isDragActive &&
        dragCtrl.accepts(widget.port) &&
        _carriesSomethingUseful(context, dragCtrl);

    // Start/stop the pulse animation for compatible input jacks during drag.
    if (isCompatible && !_pulseCtrl.isAnimating) {
      _pulseCtrl.repeat(reverse: true);
    } else if (!isCompatible && _pulseCtrl.isAnimating) {
      _pulseCtrl.stop();
      _pulseCtrl.value = 0;
    }

    // During a drag every jack the free end cannot go into fades: those of
    // the anchor's own side too (an input never takes an input), and those
    // of another family. Only the anchor itself, which holds the cable,
    // stays lit.
    final isAnchor =
        isDragActive &&
        dragCtrl.anchorSlotId == widget.slotId &&
        dragCtrl.anchorPort == widget.port;
    final isDimmed = isDragActive && !isCompatible && !isAnchor;

    final compact = widget.compact;
    final circle = compact ? 18.0 : 24.0;
    final jack = GestureDetector(
      // The whole padded area answers, not just the circle: a folded jack
      // is small to look at but not to touch.
      behavior: HitTestBehavior.opaque,
      // A hold on a jack with a cable unplugs it and hands its free end to
      // the finger; on a free jack it pulls out a new cable ([_hold]).
      onLongPressStart: (details) => _hold(context, details.globalPosition),
      child: _withQuickNewCable(
        context,
        child: Padding(
          // Horizontal padding so adjacent jacks don't touch.
          padding:
              compact
                  ? const EdgeInsets.symmetric(horizontal: 5, vertical: 3)
                  : const EdgeInsets.symmetric(horizontal: 6),
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: compact ? 26 : 0),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // ── Jack circle (24×24) — keyed so the cable overlay and drag
                // detection target the exact hole position.
                SizedBox(
                  key: widget.jackKey,
                  width: circle,
                  height: circle,
                  child: AnimatedBuilder(
                    animation: _pulseAnim,
                    builder:
                        (context, child) => _JackCircle(
                          color: widget.port.color,
                          isConnected: isConnected,
                          pulseScale: isCompatible ? _pulseAnim.value : 1.0,
                        ),
                  ),
                ),
                SizedBox(height: compact ? 2 : 4),
                // ── Port label beneath the circle. Folded, the side of the
                // panel already says in or out, so the label drops it.
                Text(
                  compact
                      ? widget.port.localizedShortLabel(widget.l10n)
                      : widget.port.localizedLabel(widget.l10n),
                  style: TextStyle(
                    color: widget.port.color.withValues(alpha: 0.90),
                    fontSize: compact ? 8 : 10,
                    letterSpacing: 0.4,
                  ),
                  textAlign: TextAlign.center,
                ),
                // ── The "+" under a cabled jack pulls out one more cable.
                // Under the label rather than beside the jack: a phone's half
                // panel has no width to spare, but the unfolded panel has
                // height. Its room is kept on a free jack too, so plugging
                // the first cable moves nothing. A folded panel stays one
                // line and has none: unfold it, or Shift + hold on a computer.
                if (!compact)
                  _PlusButton(
                    key: ValueKey('plus_${widget.slotId}_${widget.port.name}'),
                    color: widget.port.color,
                    // Hidden during a drag, where it would only clutter the
                    // jacks lighting up.
                    onHold:
                        isConnected && !isDragActive
                            ? (position) => _pullNewCable(context, position)
                            : null,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    return Opacity(opacity: isDimmed ? 0.3 : 1.0, child: jack);
  }

  /// Wraps [child] in the two quick ways to pull one more cable out of a
  /// jack, without the hold and without aiming at the "+": Shift + click
  /// on a computer, and a double tap whose second press stays down (also on
  /// a folded panel, which has no "+").
  ///
  /// Both start the cable on the press itself, and claim the gesture at
  /// once so the rack does not scroll under the finger as it moves off.
  Widget _withQuickNewCable(BuildContext context, {required Widget child}) {
    return Listener(
      onPointerDown: (e) {
        _downAt = e.timeStamp;
        _downPos = e.position;
      },
      onPointerUp: _rememberTap,
      child: RawGestureDetector(
        behavior: HitTestBehavior.opaque,
        gestures: {
          _QuickCableRecognizer:
              GestureRecognizerFactoryWithHandlers<_QuickCableRecognizer>(
                () => _QuickCableRecognizer(debugOwner: this),
                (recognizer) {
                  recognizer
                    ..shouldStart = _startsCableAtOnce
                    ..onStart = (position) {
                      _lastTapUpAt = null;
                      HapticFeedback.mediumImpact();
                      _pullNewCable(context, position);
                    };
                },
              ),
        },
        child: child,
      ),
    );
  }

  /// Notes a press released quickly and in place: the first half of a
  /// double tap.
  void _rememberTap(PointerUpEvent e) {
    final downAt = _downAt;
    final downPos = _downPos;
    _downAt = null;
    _downPos = null;
    if (downAt == null || downPos == null) return;
    final quick = e.timeStamp - downAt < kLongPressTimeout;
    final still = (e.position - downPos).distance <= kTouchSlop;
    if (!quick || !still) return;
    _lastTapUpAt = e.timeStamp;
    _lastTapUpPos = e.position;
  }

  /// Whether the press [e] pulls a new cable out at once: Shift is down, or
  /// it follows a tap on this jack closely enough to make a double tap.
  bool _startsCableAtOnce(PointerDownEvent e) {
    if (HardwareKeyboard.instance.isShiftPressed) return true;
    final upAt = _lastTapUpAt;
    final upPos = _lastTapUpPos;
    if (upAt == null || upPos == null) return false;
    return e.timeStamp - upAt <= kDoubleTapTimeout &&
        (e.position - upPos).distance <= kDoubleTapSlop;
  }

  /// Whether the cable in hand, dropped here, would carry something the
  /// receiving module can use. MIDI jacks all look alike, but Xen into Riff
  /// or a theremin into Jam Mode does nothing: those jacks stay dim.
  bool _carriesSomethingUseful(
    BuildContext context,
    PatchDragController dragCtrl,
  ) {
    if (!widget.port.isMidi) return true;
    final ends = dragCtrl.endsWith(widget.slotId, widget.port);
    final kind = midiCableKindIn(
      context.read<RackState>(),
      ends.fromSlotId,
      ends.toSlotId,
    );
    return kind != MidiCableKind.none;
  }

  /// Whether the harmony link [cable] plugs into this very jack.
  bool _harmonyLinkPlugsHere(PatchHarmonyCable cable) =>
      widget.port.isOutput
          ? cable.fromSlotId == widget.slotId && cable.fromPort == widget.port
          : cable.toSlotId == widget.slotId && cable.toPort == widget.port;

  /// Returns true if this jack already has a cable in the audio graph.
  bool _isConnected(AudioGraph graph) {
    if (widget.port.isOutput) {
      return graph
          .connectionsFrom(widget.slotId)
          .any((c) => c.fromPort == widget.port);
    }
    return graph
        .connectionsTo(widget.slotId)
        .any((c) => c.toPort == widget.port);
  }

  /// A hold on this jack: unplugs its last cable if it has one, or pulls a
  /// new cable out of it.
  ///
  /// A jack takes several cables (one keyboard into two instruments, one Xen
  /// into three keyboards), so a cabled jack also has ways to pull out one
  /// more: the "+" under it ([_PlusButton]), a double tap held on its second
  /// press, or Shift + click ([_withQuickNewCable]).
  void _hold(BuildContext context, Offset globalPosition) {
    if (_unplug(context, globalPosition)) return;
    _pullNewCable(context, globalPosition);
  }

  /// Pulls a new cable out of this jack, leaving the ones in it plugged.
  void _pullNewCable(BuildContext context, Offset globalPosition) {
    context.read<PatchDragController>().startDrag(
      widget.slotId,
      widget.port,
      globalPosition,
    );
  }

  /// Pulls the cable out of this jack, as on a hardware rack: the cable is
  /// removed and its free end follows the finger, still hanging from the
  /// jack at its other end. Dropped on a compatible jack it plugs in there
  /// (the same one puts it back); dropped anywhere else it is gone.
  ///
  /// With several cables in one jack, the last one patched comes out first.
  /// Returns false when the jack has no cable.
  bool _unplug(BuildContext context, Offset globalPosition) {
    final graph = context.read<AudioGraph>();
    final rack = context.read<RackState>();
    final cable =
        allPatchCables(graph, rack.plugins).where(_plugsHere).lastOrNull;
    if (cable == null) return false;
    HapticFeedback.mediumImpact();
    disconnectPatchCable(graph, rack, cable.id);
    // The cable now hangs from its other end.
    final fromOutput = widget.port.isInput;
    context.read<PatchDragController>().startDrag(
      fromOutput ? cable.fromSlotId : cable.toSlotId,
      fromOutput ? cable.fromPort : cable.toPort,
      globalPosition,
    );
    return true;
  }

  /// Whether [cable] is plugged into this very jack.
  bool _plugsHere(PatchCable cable) =>
      widget.port.isInput
          ? cable.toSlotId == widget.slotId && cable.toPort == widget.port
          : cable.fromSlotId == widget.slotId && cable.fromPort == widget.port;
}

// ── Quick new cable ───────────────────────────────────────────────────────────

/// Starts a new cable on the press itself when [shouldStart] says so (Shift
/// is down, or the press is the second half of a double tap), and wins the
/// gesture there and then.
///
/// Winning at once matters: the cable's end then follows the finger, and
/// the rack's scroll view, which also wants a finger moving up or down,
/// loses the gesture instead of scrolling under it. Any other press is
/// left alone, for the hold on the jack and the scroll.
class _QuickCableRecognizer extends OneSequenceGestureRecognizer {
  _QuickCableRecognizer({super.debugOwner});

  /// Whether the press should start a cable at once.
  bool Function(PointerDownEvent event) shouldStart = (_) => false;

  /// Starts the cable at the global position of the press.
  void Function(Offset position) onStart = (_) {};

  @override
  void addAllowedPointer(PointerDownEvent event) {
    if (!shouldStart(event)) return;
    super.addAllowedPointer(event);
    resolve(GestureDisposition.accepted);
    onStart(event.position);
  }

  @override
  void handleEvent(PointerEvent event) {
    // The rack screen follows the pointer and drops the cable; this only
    // holds the gesture until the finger lifts.
    if (event is PointerUpEvent || event is PointerCancelEvent) {
      stopTrackingPointer(event.pointer);
    }
  }

  @override
  void didStopTrackingLastPointer(int pointer) {}

  @override
  String get debugDescription => 'quick new cable';
}

// ── "+" button ────────────────────────────────────────────────────────────────

/// The "+" under a cabled jack: a hold on it pulls out one more cable,
/// where a hold on the jack itself unplugs the last one.
///
/// A button of its own under the jack, not a badge on the circle's corner:
/// a badge small enough not to hide the jack was too small to aim at, with
/// a finger as with a mouse. The touch area is wider and taller than the
/// "+" drawn in it, and the jack's own hold area stops above it.
///
/// With [onHold] null (a free jack, or a drag under way) it draws nothing
/// but keeps its room, so the jacks never shift when a cable goes in.
class _PlusButton extends StatelessWidget {
  final Color color;

  /// Called with the global position where the hold started.
  final void Function(Offset position)? onHold;

  const _PlusButton({super.key, required this.color, required this.onHold});

  /// Width and height of the touch area.
  static const double _width = 44;
  static const double _height = 30;

  /// Diameter of the drawn "+".
  static const double _size = 20;

  @override
  Widget build(BuildContext context) {
    final hold = onHold;
    final area = SizedBox(
      width: _width,
      height: _height,
      child: hold == null ? null : Center(child: _plus()),
    );
    if (hold == null) return area;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onLongPressStart: (details) => hold(details.globalPosition),
      child: area,
    );
  }

  /// The drawn "+": a ring in the jack's colour.
  Widget _plus() {
    return Container(
      width: _size,
      height: _size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: const Color(0xFF12121E),
        border: Border.all(color: color, width: 1.5),
      ),
      child: Icon(Icons.add, size: _size - 6, color: color),
    );
  }
}

// ── Jack circle painter ───────────────────────────────────────────────────────

/// Filled circle = connected, outlined ring = free.
class _JackCircle extends StatelessWidget {
  final Color color;
  final bool isConnected;
  final double pulseScale;

  const _JackCircle({
    required this.color,
    required this.isConnected,
    this.pulseScale = 1.0,
  });

  @override
  Widget build(BuildContext context) {
    return Transform.scale(
      scale: pulseScale,
      child: Container(
        decoration:
            isConnected
                ? BoxDecoration(
                  shape: BoxShape.circle,
                  color: color,
                  boxShadow: [
                    BoxShadow(
                      color: color.withValues(alpha: 0.6),
                      blurRadius: 8,
                      spreadRadius: 2,
                    ),
                  ],
                )
                : BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: color, width: 2),
                  color: color.withValues(alpha: 0.08),
                ),
      ),
    );
  }
}
