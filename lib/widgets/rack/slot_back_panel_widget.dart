import 'package:flutter/material.dart';
import '../../models/autotune_pitch.dart';
import '../../models/harmonizer_voicing.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart'
    show GFEffectPlugin, GFPluginRegistry;
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/audio_looper_plugin_instance.dart';
import '../../models/audio_port_id.dart';
import '../../models/gfpa_plugin_instance.dart';
import '../../models/grooveforge_keyboard_plugin.dart';
import '../../models/live_input_source_plugin_instance.dart';
import '../../models/looper_plugin_instance.dart';
import '../../models/plugin_instance.dart';
import '../../models/vst3_plugin_instance.dart'; // Vst3PluginInstance, Vst3PluginType
import '../../services/audio_graph.dart';
import '../../services/patch_drag_controller.dart';
import 'gfpa_label.dart';
import 'rack_reorder.dart';
import 'rack_slot_icon.dart';

/// The "back panel" view of a rack slot shown when the patch view is active.
///
/// Lays jacks out horizontally across the full panel width, grouped by signal
/// family (MIDI / Audio / Data) in side-by-side sections. This mirrors the
/// aesthetic of a real hardware rack (e.g. Reason/Rack Extension style).
///
/// Each jack's [GlobalKey] points to the 24×24 circle widget so that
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
  });

  // ── Port layout per plugin type ──────────────────────────────────────────

  List<AudioPortId> _portsFor(PluginInstance plugin) {
    if (plugin is AudioLooperPluginInstance) {
      // The audio looper accepts stereo audio IN (from cabled instruments).
      // No audio OUT — playback goes directly to the master mix in C++.
      return [
        AudioPortId.audioInL,
        AudioPortId.audioInR,
      ];
    }

    if (plugin is LiveInputSourcePluginInstance) {
      // Pure source node: stereo audio OUT only, cable into any effect.
      return [
        AudioPortId.audioOutL,
        AudioPortId.audioOutR,
      ];
    }

    if (plugin is LooperPluginInstance) {
      // The looper accepts MIDI IN (to record) and emits MIDI OUT (to replay
      // recorded events to connected instrument / Jam Mode slots).
      return [
        AudioPortId.midiIn,   // records MIDI from connected source
        AudioPortId.midiOut,  // replays recorded MIDI to connected targets
      ];
    }

    if (plugin is GrooveForgeKeyboardPlugin) {
      return [
        AudioPortId.midiIn,
        AudioPortId.midiOut,   // MIDI notes flow out to Jam Mode for scale locking
        AudioPortId.audioOutL,
        AudioPortId.audioOutR,
        AudioPortId.sendOut,
        AudioPortId.chordOut,  // chord data → Jam Mode chordIn
        AudioPortId.scaleIn,   // scale data ← Jam Mode / Xen scaleOut
        AudioPortId.tuningIn,  // tuning table ← Xen tuningOut
      ];
    }

    if (plugin is GFpaPluginInstance) {
      if (plugin.pluginId == 'com.grooveforge.vocoder') {
        return [
          AudioPortId.midiIn,
          AudioPortId.midiOut,   // MIDI notes flow out to MIDI FX plugins
          AudioPortId.audioInL,
          AudioPortId.audioInR,
          AudioPortId.audioOutL,
          AudioPortId.audioOutR,
          AudioPortId.scaleIn,   // scale data ← Jam Mode / Xen scaleOut
          AudioPortId.tuningIn,  // tuning table ← Xen tuningOut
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final ports = _portsFor(plugin);

    final midiPorts = ports.where(_isMidiPort).toList();
    final audioPorts = ports.where(_isAudioPort).toList();
    final dataPorts = ports.where((p) => p.isDataPort).toList();

    return Container(
      margin: const EdgeInsets.only(bottom: 2),
      decoration: BoxDecoration(
        color: const Color(0xFF12121E),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF333355), width: 1),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Header: slot name + [FACE] button ──────────────────────────
            _BackPanelHeader(
              slotId: plugin.id,
              icon: rackSlotIconFor(plugin),
              displayName: gfpaSlotHeaderName(l10n, plugin),
              onFlipToFront: onFlipToFront,
              l10n: l10n,
            ),
            const SizedBox(height: 2),
            const Divider(height: 1, color: Color(0xFF2A2A44)),
            const SizedBox(height: 10),

            // ── Jack sections laid out horizontally like a hardware rack ───
            // On narrow phones (< 480 dp) sections stack vertically to avoid
            // overflow; on wider screens the classic side-by-side row is used.
            LayoutBuilder(
              builder: (context, constraints) {
                final narrow = constraints.maxWidth < 480;
                return narrow
                    ? _buildNarrowSections(
                        midiPorts, audioPorts, dataPorts, plugin, l10n)
                    : _buildWideSections(
                        midiPorts, audioPorts, dataPorts, plugin, l10n);
              },
            ),
          ],
        ),
      ),
    );
  }

  /// Wide layout (≥ 480 dp): MIDI | AUDIO (expanded) | DATA in a single row,
  /// mirroring the aesthetic of a real hardware rack.
  Widget _buildWideSections(
    List<AudioPortId> midiPorts,
    List<AudioPortId> audioPorts,
    List<AudioPortId> dataPorts,
    PluginInstance plugin,
    AppLocalizations l10n,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (midiPorts.isNotEmpty) ...[
          _JackSection(
            label: 'MIDI',
            ports: midiPorts,
            plugin: plugin,
            jackKeys: jackKeys,
            l10n: l10n,
          ),
          if (audioPorts.isNotEmpty || dataPorts.isNotEmpty)
            _sectionDivider(),
        ],
        if (audioPorts.isNotEmpty) ...[
          Expanded(
            child: _JackSection(
              label: 'AUDIO',
              ports: audioPorts,
              plugin: plugin,
              jackKeys: jackKeys,
              l10n: l10n,
              spreadEvenly: true,
            ),
          ),
          if (dataPorts.isNotEmpty) _sectionDivider(),
        ],
        if (dataPorts.isNotEmpty)
          _JackSection(
            label: 'DATA',
            ports: dataPorts,
            plugin: plugin,
            jackKeys: jackKeys,
            l10n: l10n,
          ),
      ],
    );
  }

  /// Narrow layout (< 480 dp): sections stacked vertically so that no section
  /// is clipped or overflows on small phone screens.
  Widget _buildNarrowSections(
    List<AudioPortId> midiPorts,
    List<AudioPortId> audioPorts,
    List<AudioPortId> dataPorts,
    PluginInstance plugin,
    AppLocalizations l10n,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (midiPorts.isNotEmpty) ...[
          _JackSection(
            label: 'MIDI',
            ports: midiPorts,
            plugin: plugin,
            jackKeys: jackKeys,
            l10n: l10n,
          ),
          if (audioPorts.isNotEmpty || dataPorts.isNotEmpty)
            const SizedBox(height: 10),
        ],
        if (audioPorts.isNotEmpty) ...[
          _JackSection(
            label: 'AUDIO',
            ports: audioPorts,
            plugin: plugin,
            jackKeys: jackKeys,
            l10n: l10n,
          ),
          if (dataPorts.isNotEmpty) const SizedBox(height: 10),
        ],
        if (dataPorts.isNotEmpty)
          _JackSection(
            label: 'DATA',
            ports: dataPorts,
            plugin: plugin,
            jackKeys: jackKeys,
            l10n: l10n,
          ),
      ],
    );
  }

  /// A thin vertical separator between jack family sections (wide layout only).
  Widget _sectionDivider() => Container(
        width: 1,
        height: 64,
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

  /// The module's icon, the same as on its front panel.
  final IconData icon;
  final String displayName;
  final VoidCallback onFlipToFront;
  final AppLocalizations l10n;

  const _BackPanelHeader({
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
        // A hold moves the module, as on the front. There is no tap: a back
        // panel never folds, its jacks must stay on screen for the cables.
        RackReorderHandle(slotId: slotId),
        const SizedBox(width: 2),
        Icon(icon, size: 16, color: Colors.deepPurpleAccent),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            displayName.toUpperCase(),
            style: const TextStyle(
              color: Color(0xFFAABBDD),
              fontSize: 12,
              fontWeight: FontWeight.bold,
              letterSpacing: 2.0,
            ),
            overflow: TextOverflow.ellipsis,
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
  final bool spreadEvenly;

  const _JackSection({
    required this.label,
    required this.ports,
    required this.plugin,
    required this.jackKeys,
    required this.l10n,
    this.spreadEvenly = false,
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
        Row(
          mainAxisAlignment: spreadEvenly
              ? MainAxisAlignment.spaceAround
              : MainAxisAlignment.start,
          mainAxisSize: spreadEvenly ? MainAxisSize.max : MainAxisSize.min,
          children: ports
              .map((port) => _JackWidget(
                    key: ValueKey('jack_${plugin.id}_${port.name}'),
                    slotId: plugin.id,
                    port: port,
                    jackKey: _circleKey(plugin.id, port, jackKeys),
                    l10n: l10n,
                  ))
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

  const _JackWidget({
    super.key,
    required this.slotId,
    required this.port,
    required this.jackKey,
    required this.l10n,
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
    _pulseAnim = Tween<double>(begin: 0.6, end: 1.0).animate(
      CurvedAnimation(parent: _pulseCtrl, curve: Curves.easeInOut),
    );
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

    final isCompatible = isDragActive &&
        widget.port.isInput &&
        dragCtrl.fromPort!.compatibleWith(widget.port);

    // Start/stop the pulse animation for compatible input jacks during drag.
    if (isCompatible && !_pulseCtrl.isAnimating) {
      _pulseCtrl.repeat(reverse: true);
    } else if (!isCompatible && _pulseCtrl.isAnimating) {
      _pulseCtrl.stop();
      _pulseCtrl.value = 0;
    }

    final isDimmed = isDragActive && !isCompatible && !widget.port.isOutput;

    return GestureDetector(
      onLongPressStart: widget.port.isOutput
          ? (details) => _startDrag(context, details.globalPosition)
          : null,
      child: Opacity(
        opacity: isDimmed ? 0.3 : 1.0,
        child: Padding(
          // Horizontal padding so adjacent jacks don't touch.
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // ── Jack circle (24×24) — keyed so the cable overlay and drag
              // detection target the exact hole position.
              SizedBox(
                key: widget.jackKey,
                width: 24,
                height: 24,
                child: AnimatedBuilder(
                  animation: _pulseAnim,
                  builder: (context, child) => _JackCircle(
                    color: widget.port.color,
                    isConnected: isConnected,
                    pulseScale: isCompatible ? _pulseAnim.value : 1.0,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              // ── Port label beneath the circle.
              Text(
                widget.port.localizedLabel(widget.l10n),
                style: TextStyle(
                  color: widget.port.color.withValues(alpha: 0.90),
                  fontSize: 10,
                  letterSpacing: 0.4,
                ),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Returns true if this jack already has a cable in the audio graph.
  bool _isConnected(AudioGraph graph) {
    if (widget.port.isOutput) {
      return graph.connectionsFrom(widget.slotId)
          .any((c) => c.fromPort == widget.port);
    }
    return graph.connectionsTo(widget.slotId)
        .any((c) => c.toPort == widget.port);
  }

  void _startDrag(BuildContext context, Offset globalPosition) {
    context.read<PatchDragController>()
        .startDrag(widget.slotId, widget.port, globalPosition);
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
        decoration: isConnected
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
