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
import 'gfpa_label.dart';
import 'looper_back_panel.dart';
import 'rack_reorder.dart';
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
      return [AudioPortId.audioInL, AudioPortId.audioInR];
    }

    if (plugin is LiveInputSourcePluginInstance) {
      // Pure source node: stereo audio OUT only, cable into any effect.
      return [AudioPortId.audioOutL, AudioPortId.audioOutR];
    }

    if (plugin is BassGeneratorPluginInstance) {
      // No jacks: the bass plays on the instrument picked on its front.
      return const [];
    }

    if (plugin is LooperPluginInstance) {
      // No jacks: the looper listens to every instrument by itself and
      // replays each track on its own instrument. Its back shows a
      // diagnostic panel instead ([LooperBackPanel]).
      return const [];
    }

    if (plugin is GrooveForgeKeyboardPlugin) {
      return [
        AudioPortId.midiIn,
        AudioPortId
            .midiOut, // MIDI notes flow out to Jam Mode for scale locking
        AudioPortId.audioOutL,
        AudioPortId.audioOutR,
        AudioPortId.sendOut,
        AudioPortId.chordOut, // chord data → Jam Mode chordIn
        AudioPortId.scaleIn, // scale data ← Jam Mode / Xen scaleOut
        AudioPortId.tuningIn, // tuning table ← Xen tuningOut
      ];
    }

    if (plugin is GFpaPluginInstance) {
      if (plugin.pluginId == 'com.grooveforge.vocoder') {
        return [
          AudioPortId.midiIn,
          AudioPortId.midiOut, // MIDI notes flow out to MIDI FX plugins
          AudioPortId.audioInL,
          AudioPortId.audioInR,
          AudioPortId.audioOutL,
          AudioPortId.audioOutR,
          AudioPortId.scaleIn, // scale data ← Jam Mode / Xen scaleOut
          AudioPortId.tuningIn, // tuning table ← Xen tuningOut
        ];
      }
      if (plugin.pluginId == 'com.grooveforge.jammode') {
        return [
          AudioPortId.midiIn,
          AudioPortId.midiOut,
          AudioPortId.chordIn,
          AudioPortId.scaleOut,
        ];
      }
      if (plugin.pluginId == 'com.grooveforge.xen') {
        return [
          AudioPortId.midiIn,
          AudioPortId.midiOut,
          // Optional: take the tonic from another slot's harmony instead of
          // from the held-note gesture.
          AudioPortId.chordIn,
          // The two halves of the module, deliberately on separate jacks so a
          // patch shows at a glance whether a keyboard is being locked to the
          // scale, retuned to it, or both.
          AudioPortId.scaleOut,
          AudioPortId.tuningOut,
        ];
      }
      // Theremin and Stylophone expose a MIDI OUT jack so they can drive
      // connected instruments (GFK, VST3, etc.) as expressive MIDI controllers.
      if (plugin.pluginId == 'com.grooveforge.stylophone' ||
          plugin.pluginId == 'com.grooveforge.theremin') {
        return [
          AudioPortId.midiIn,
          AudioPortId.midiOut,
          AudioPortId.audioOutL,
          AudioPortId.audioOutR,
        ];
      }
      // Riff is a descriptor-backed instrument: it plays MIDI into audio,
      // so it gets an instrument's jacks despite its effect-style descriptor.
      if (plugin.pluginId == kRiffPluginId) {
        return [
          AudioPortId.midiIn,
          AudioPortId.audioOutL,
          AudioPortId.audioOutR,
          AudioPortId.tuningIn, // tuning table ← Xen tuningOut
        ];
      }
      // Look up the plugin type from the registry. Descriptor-based effect
      // plugins (GFEffectPlugin) process audio: they need stereo IN + OUT and
      // no MIDI jack. Unknown or unregistered plugins fall back to instrument
      // layout (MIDI IN + audio OUT) to match the pre-existing behaviour.
      final registered = GFPluginRegistry.instance.findById(plugin.pluginId);
      if (registered is GFEffectPlugin) {
        final ports = [
          AudioPortId.audioInL,
          AudioPortId.audioInR,
          AudioPortId.audioOutL,
          AudioPortId.audioOutR,
        ];
        // The Audio Harmonizer's Scale Lock and the Autotune need to be told
        // which scale to follow, and an audio effect has no MIDI channel to
        // infer one from. Giving them the same SCALE IN jack the keyboard
        // and vocoder have makes the answer a cable: patch the Xen module
        // you mean, and with several of them in the rack there is no
        // ambiguity about which one applies.
        if (kScaleFollowingAudioEffects.contains(plugin.pluginId)) {
          ports.add(AudioPortId.scaleIn);
        }
        if (kChordFollowingHarmonizers.contains(plugin.pluginId)) {
          ports.add(AudioPortId.chordIn);
        }
        return ports;
      }

      // Everything else: MIDI FX and instruments.
      final ports = [
        AudioPortId.midiIn,
        // A MIDI FX's output can go on down a cable: into the next FX of a
        // chain, or onto another instrument. Left free, it goes back to the
        // instrument that played the notes.
        if (registered is GFMidiDescriptorPlugin) AudioPortId.midiOut,
        AudioPortId.audioOutL,
        AudioPortId.audioOutR,
      ];
      // A harmonizer takes a chord however it is otherwise built. What it
      // needs from a keyboard is neither MIDI nor audio — it is the notes
      // being held, which give the voice count and the intervals — so the
      // MIDI FX gets the same CHORD IN jack as the audio effect rather than
      // being patched through MIDI IN, which would route the keyboard's notes
      // into it and play them on the harmonizer's own channel.
      if (kChordFollowingHarmonizers.contains(plugin.pluginId)) {
        ports.add(AudioPortId.chordIn);
      }
      return ports;
    }

    if (plugin is Vst3PluginInstance) {
      // Effect and analyzer plugins process audio — no MIDI IN/OUT jack.
      // Instruments receive MIDI note streams — expose MIDI IN.
      if (plugin.pluginType == Vst3PluginType.effect ||
          plugin.pluginType == Vst3PluginType.analyzer) {
        return [
          AudioPortId.audioInL,
          AudioPortId.audioInR,
          AudioPortId.audioOutL,
          AudioPortId.audioOutR,
          AudioPortId.sendOut,
          AudioPortId.returnIn,
        ];
      }
      return [
        AudioPortId.midiIn,
        AudioPortId.audioInL,
        AudioPortId.audioInR,
        AudioPortId.audioOutL,
        AudioPortId.audioOutR,
        AudioPortId.sendOut,
      ];
    }

    return [AudioPortId.midiIn, AudioPortId.audioOutL, AudioPortId.audioOutR];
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
      movable: plugin is! LooperPluginInstance,
      displayName: gfpaSlotHeaderName(l10n, plugin),
      onFlipToFront: onFlipToFront,
      l10n: l10n,
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 2),
      decoration: BoxDecoration(
        color: const Color(0xFF12121E),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF333355), width: 1),
      ),
      child: Padding(
        padding:
            folded
                ? const EdgeInsets.fromLTRB(16, 4, 16, 4)
                : const EdgeInsets.fromLTRB(16, 10, 16, 14),
        child: switch ((folded, _hasNoJacks)) {
          // A folded looper has no jacks to keep: its name is enough.
          (true, true) => header,
          (true, false) => _buildFolded(header, ports, l10n),
          (false, _) => _buildFull(header, ports, l10n),
        },
      ),
    );
  }

  /// Whether this module has no jacks at all (the looper, the bass): folded,
  /// its name is enough.
  bool get _hasNoJacks =>
      plugin is LooperPluginInstance || plugin is BassGeneratorPluginInstance;

  /// The unfolded panel: the header, then the jacks with their full labels,
  /// grouped by family.
  Widget _buildFull(
    Widget header,
    List<AudioPortId> ports,
    AppLocalizations l10n,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        const SizedBox(height: 2),
        const Divider(height: 1, color: Color(0xFF2A2A44)),
        const SizedBox(height: 10),
        // ── Jacks: inputs on the left, outputs on the right ──────────────
        // (the looper has none: it shows what it listens to instead)
        if (plugin is LooperPluginInstance)
          LooperBackPanel(slotId: plugin.id)
        else if (plugin is BassGeneratorPluginInstance)
          Text(
            l10n.bassBackPanelHint,
            style: const TextStyle(fontSize: 12, color: Colors.white54),
          )
        else
          _buildSides(ports, plugin, l10n),
      ],
    );
  }

  /// The folded panel: every jack still there, so every cable still works,
  /// but small, with short labels and no family titles (the colours tell
  /// the families apart). One line on a wide screen, the header then the
  /// jacks on a phone.
  Widget _buildFolded(
    Widget header,
    List<AudioPortId> ports,
    AppLocalizations l10n,
  ) {
    final jacks = _buildFoldedSides(ports, l10n);
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < foldedOneLineWidth) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [header, const SizedBox(height: 2), jacks],
          );
        }
        // One line: the header's name keeps at most a third of the width.
        return Row(
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: constraints.maxWidth / 3),
              child: header,
            ),
            const SizedBox(width: 12),
            Expanded(child: jacks),
          ],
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

  /// [ports] in family order: MIDI, then AUDIO, then DATA.
  static List<AudioPortId> _familyOrder(List<AudioPortId> ports) => [
    ...ports.where(_isMidiPort),
    ...ports.where(_isAudioPort),
    ...ports.where((p) => p.isDataPort),
  ];

  /// Lays the jacks out in two halves: every input on the left, every
  /// output on the right, each half in the same family order (MIDI, AUDIO,
  /// DATA).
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
      ('MIDI', ports.where(_isMidiPort).toList()),
      ('AUDIO', ports.where(_isAudioPort).toList()),
      ('DATA', ports.where((p) => p.isDataPort).toList()),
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

  static bool _isMidiPort(AudioPortId p) =>
      p == AudioPortId.midiIn || p == AudioPortId.midiOut;

  static bool _isAudioPort(AudioPortId p) =>
      p == AudioPortId.audioInL ||
      p == AudioPortId.audioInR ||
      p == AudioPortId.audioOutL ||
      p == AudioPortId.audioOutR ||
      p == AudioPortId.sendOut ||
      p == AudioPortId.returnIn;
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

  /// False for the MIDI Looper, which stays at the top of the rack.
  final bool movable;

  final String displayName;
  final VoidCallback onFlipToFront;
  final AppLocalizations l10n;

  const _BackPanelHeader({
    this.focused = false,
    this.onNameTap,
    this.folded = false,
    this.onFold,
    this.movable = true,
    required this.slotId,
    required this.icon,
    required this.displayName,
    required this.onFlipToFront,
    required this.l10n,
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
        Icon(icon, size: 16, color: Colors.deepPurpleAccent),
        const SizedBox(width: 8),
        // A tap on the name puts this module's cables in focus.
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onNameTap,
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    displayName.toUpperCase(),
                    style: TextStyle(
                      color:
                          focused
                              ? Colors.deepPurpleAccent.shade100
                              : const Color(0xFFAABBDD),
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 2.0,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (focused) ...[
                  const SizedBox(width: 6),
                  Icon(
                    Icons.visibility,
                    size: 14,
                    color: Colors.deepPurpleAccent.shade100,
                  ),
                ],
              ],
            ),
          ),
        ),
        TextButton(
          onPressed: onFlipToFront,
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Text(
            '[${l10n.patchViewFrontButton}]',
            style: const TextStyle(
              color: Color(0xFF8899BB),
              fontSize: 10,
              letterSpacing: 1.2,
            ),
          ),
        ),
      ],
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

    final isConnected = _isConnected(graph);
    final isDragActive = dragCtrl.isDragging;

    final isCompatible = isDragActive && dragCtrl.accepts(widget.port);

    // Start/stop the pulse animation for compatible input jacks during drag.
    if (isCompatible && !_pulseCtrl.isAnimating) {
      _pulseCtrl.repeat(reverse: true);
    } else if (!isCompatible && _pulseCtrl.isAnimating) {
      _pulseCtrl.stop();
      _pulseCtrl.value = 0;
    }

    // Jacks of the kind the free end could go to fade when it cannot;
    // those of the anchor's own kind are left alone.
    final onTargetSide =
        isDragActive && widget.port.isOutput != dragCtrl.anchorPort!.isOutput;
    final isDimmed = onTargetSide && !isCompatible;

    final compact = widget.compact;
    final circle = compact ? 18.0 : 24.0;
    return GestureDetector(
      // The whole padded area answers, not just the circle: a folded jack
      // is small to look at but not to touch.
      behavior: HitTestBehavior.opaque,
      // A hold on a jack with a cable unplugs it and hands its free end to
      // the finger; on a free jack it pulls out a new cable. On a cabled
      // jack, a hold on its "+" side (or with Shift held) pulls out one more.
      onLongPressStart: (details) => _hold(context, details.globalPosition),
      child: Opacity(
        opacity: isDimmed ? 0.3 : 1.0,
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
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Positioned.fill(
                        child: AnimatedBuilder(
                          animation: _pulseAnim,
                          builder:
                              (context, child) => _JackCircle(
                                color: widget.port.color,
                                isConnected: isConnected,
                                pulseScale:
                                    isCompatible ? _pulseAnim.value : 1.0,
                              ),
                        ),
                      ),
                      // The "+" on a cabled jack: a hold on this side
                      // pulls out one more cable instead of unplugging.
                      // Hidden during a drag, where it would only clutter
                      // the jacks lighting up.
                      if (isConnected && !isDragActive)
                        Positioned(
                          right: -_plusBadgeOffset(compact),
                          top: -_plusBadgeOffset(compact),
                          child: _PlusBadge(
                            color: widget.port.color,
                            size: compact ? 10 : 12,
                          ),
                        ),
                    ],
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
              ],
            ),
          ),
        ),
      ),
    );
  }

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

  /// How far the "+" badge pokes out of the jack circle's top-right corner.
  static double _plusBadgeOffset(bool compact) => compact ? 4 : 5;

  /// A hold on this jack: unplugs its last cable if it has one, or pulls a
  /// new cable out of it.
  ///
  /// A jack takes several cables (one keyboard feeding two instruments, two
  /// controllers into one MIDI IN), so a cabled jack also needs a way to
  /// pull out one more without unplugging the last. That is a hold on its
  /// "+" side, right of the circle's centre, or a hold with Shift down on a
  /// computer. A wrong guess costs little either way: an unplugged cable
  /// dropped back on its jack goes back in, and a new cable dropped
  /// anywhere else is gone.
  void _hold(BuildContext context, Offset globalPosition) {
    if (!_wantsNewCable(globalPosition) && _unplug(context, globalPosition)) {
      return;
    }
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

  /// Whether a hold starting at [globalPosition] asks for one more cable
  /// rather than for the last one to come out: Shift is down, or the hold
  /// starts on the "+" side of the jack.
  bool _wantsNewCable(Offset globalPosition) {
    if (HardwareKeyboard.instance.isShiftPressed) return true;
    final box = widget.jackKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return false;
    final local = box.globalToLocal(globalPosition);
    // The "+" sits on the circle's top-right corner. A finger is wider
    // than the badge, so the circle's right quarter counts, and the
    // padding beside it.
    return local.dx > box.size.width * 0.75;
  }

  /// Whether [cable] is plugged into this very jack.
  bool _plugsHere(PatchCable cable) =>
      widget.port.isInput
          ? cable.toSlotId == widget.slotId && cable.toPort == widget.port
          : cable.fromSlotId == widget.slotId && cable.fromPort == widget.port;
}

// ── "+" badge ─────────────────────────────────────────────────────────────────

/// The small "+" on a cabled jack's corner: a hold there pulls out one more
/// cable instead of unplugging the last one. Drawn only; the jack's own
/// gesture detector decides from where the hold starts.
class _PlusBadge extends StatelessWidget {
  final Color color;
  final double size;

  const _PlusBadge({required this.color, required this.size});

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: const Color(0xFF12121E),
          border: Border.all(color: color, width: 1),
        ),
        child: Icon(Icons.add, size: size - 3, color: color),
      ),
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
