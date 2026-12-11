import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart' show GFPanelZone;
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/audio_graph_connection.dart';
import '../../models/audio_looper_plugin_instance.dart';
import '../../models/audio_port_id.dart';
import '../../models/drum_generator_plugin_instance.dart';
import '../../models/gfpa_plugin_instance.dart';
import '../../models/grooveforge_keyboard_plugin.dart';
import '../../models/plugin_instance.dart';
import '../../models/vst3_plugin_instance.dart';
import '../../services/audio_graph.dart';
import '../../services/audio_looper_engine.dart';
import '../../services/rack_state.dart';
import '../../services/vst_host_service.dart';
import 'slot_cc_bindings.dart';

// ── Design tokens ─────────────────────────────────────────────────────────────

const _kBorder = Color(0xFF2A2A3F);
const _kRecColor = Color(0xFFE53935);
const _kPlayColor = Color(0xFF43A047);
const _kOdColor = Color(0xFFFF6F00);
const _kArmedColor = Color(0xFFFFB300);
const _kWaveColor = Color(0xFF42A5F5);
const _kWaveBg = Color(0xFF0D1117);
const _kHeadColor = Color(0xFFFFFFFF);

// ── Main widget ───────────────────────────────────────────────────────────────

/// Front-panel UI body for an [AudioLooperPluginInstance] rack slot.
class AudioLooperSlotUI extends StatefulWidget {
  final AudioLooperPluginInstance plugin;
  const AudioLooperSlotUI({super.key, required this.plugin});

  @override
  State<AudioLooperSlotUI> createState() => _AudioLooperSlotUIState();
}

class _AudioLooperSlotUIState extends State<AudioLooperSlotUI> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final engine = context.read<AudioLooperEngine>();

      // If there's pending metadata from a project load (native clips couldn't
      // be created earlier because the JACK host wasn't ready), finalize now.
      if (engine.hasPendingLoad) {
        await engine.finalizeLoad();
      }

      // Ensure a native clip exists for this slot (covers the "freshly added"
      // case where there's no pending load).
      if (!engine.clips.containsKey(widget.plugin.id)) {
        engine.createClip(widget.plugin.id);
      }

      // Trigger a routing rebuild so syncAudioRouting wires the render sources
      // for any cables already connected to this looper (persisted project).
      //
      // `keyboardSfIds` must be passed explicitly — on Android the audio
      // looper's cabled-input routing depends on this map to resolve
      // upstream keyboard slots to their Oboe bus IDs. Omitting it records
      // silence from any keyboard cabled to this slot.
      if (!mounted) return;
      final rackState = context.read<RackState>();
      final graph = context.read<AudioGraph>();
      VstHostService.instance.syncAudioRouting(
        graph,
        rackState.plugins,
        keyboardSfIds: rackState.buildKeyboardSfIds(),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final engine = context.watch<AudioLooperEngine>();
    final clip = engine.clips[widget.plugin.id];
    final slotId = widget.plugin.id;
    final l10n = AppLocalizations.of(context)!;

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 10),
      child: GFModulePanel(
        memoryKey: widget.plugin,
        fineTuningLabel: l10n.gfpaPanelFineTuning,
        narrowHeader: (_) =>
            _AudioLoopDeck(clip: clip, slotId: slotId, wide: false),
        cards: [
          // Loop: the waveform and the pedal. A phone keeps them above the
          // settings instead, so this card is for a wide screen only.
          GFPanelCard(
            id: 'loop',
            title: l10n.looperLoopCard,
            blocks: (m, _) => [
              if (m.wide)
                GFPanelBlock(
                  minWidth: 420,
                  builder: (context, width) =>
                      _AudioLoopDeck(clip: clip, slotId: slotId, wide: true),
                ),
            ],
          ),
          // Settings: where the sound comes from and how the loop plays.
          GFPanelCard(
            id: 'settings',
            title: l10n.audioLooperSettingsCard,
            blocks: (m, _) => [
              GFPanelBlock(
                minWidth: 300,
                builder: (context, width) => _AudioLooperSettings(
                  clip: clip,
                  slotId: slotId,
                  metrics: m,
                  // A phone puts Volume beside Reverse rather than on a
                  // row of its own.
                  volume: m.wide && !m.compact
                      ? null
                      : _VolumeKnob(clip: clip, slotId: slotId, metrics: m),
                ),
              ),
              if (m.wide && !m.compact)
                GFPanelBlock(
                  index: 1,
                  minWidth: m.knobCellWidth + 20,
                  builder: (context, width) =>
                      _VolumeKnob(clip: clip, slotId: slotId, metrics: m),
                ),
            ],
          ),
          // MIDI pedal: the controller buttons bound to the looper.
          GFPanelCard(
            id: 'pedal',
            title: l10n.looperPedalCard,
            zone: GFPanelZone.fine,
            // Compact mode reaches these bindings from the header's CC
            // button.
            blocks: (m, _) => m.compact ? const [] : [
              GFPanelBlock(
                minWidth: 280,
                builder: (context, width) => SlotCcBindings(
                  slotId: slotId,
                  registryId: '_audio_looper',
                  slotName: widget.plugin.shownName,
                  labels: {
                    'loop_button': l10n.looperActionLoop,
                    'stop': l10n.looperActionStop,
                  },
                  legacyActions: const {'loop_button': 1015, 'stop': 1016},
                  caption: l10n.looperPedalCaption,
                  metrics: m,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Loop deck: waveform + pedal ───────────────────────────────────────────────

/// The waveform and the pedal, together: the Loop card on a wide screen,
/// the header above the settings on a phone.
class _AudioLoopDeck extends StatelessWidget {
  final AudioLooperClip? clip;
  final String slotId;
  final bool wide;

  const _AudioLoopDeck({
    required this.clip,
    required this.slotId,
    required this.wide,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _WaveformDisplay(
          clip: clip,
          height: GFCompact.of(context) ? 52 : (wide ? 96 : 76),
        ),
        SizedBox(height: GFCompact.of(context) ? 6 : (wide ? 10 : 8)),
        _AudioPedalRow(clip: clip, slotId: slotId, wide: wide),
      ],
    );
  }
}

// ── Waveform display ──────────────────────────────────────────────────────────

class _WaveformDisplay extends StatefulWidget {
  final AudioLooperClip? clip;

  /// Height of the display: lower on a phone, where it sits above the
  /// settings.
  final double height;

  const _WaveformDisplay({required this.clip, this.height = 96});

  @override
  State<_WaveformDisplay> createState() => _WaveformDisplayState();
}

class _WaveformDisplayState extends State<_WaveformDisplay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseCtrl;

  @override
  void initState() {
    super.initState();
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _syncPulse();
  }

  @override
  void didUpdateWidget(_WaveformDisplay oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncPulse();
  }

  /// Pulses while a take is under way, and only then: an idle looper has
  /// nothing to animate.
  void _syncPulse() {
    if (_isRecording && !_pulseCtrl.isAnimating) {
      _pulseCtrl.repeat(reverse: true);
    } else if (!_isRecording && _pulseCtrl.isAnimating) {
      _pulseCtrl.stop();
      _pulseCtrl.value = 0;
    }
  }

  @override
  void dispose() {
    _pulseCtrl.dispose();
    super.dispose();
  }

  bool get _isRecording {
    final st = widget.clip?.state;
    return st == AudioLooperState.recording ||
           st == AudioLooperState.armed ||
           st == AudioLooperState.stopping;
  }

  @override
  Widget build(BuildContext context) {
    final clip = widget.clip;
    final hasWaveform = clip != null && clip.waveformRms.isNotEmpty;
    final noSource = clip != null &&
        clip.lengthFrames == 0 &&
        clip.state == AudioLooperState.idle;
    final l10n = AppLocalizations.of(context)!;
    final placeholder = _isRecording
        ? l10n.audioLooperWaveformRecording
        : noSource
            ? l10n.audioLooperWaveformCableInstrument
            : l10n.audioLooperWaveformEmpty;

    return AnimatedBuilder(
      animation: _pulseCtrl,
      builder: (context, child) {
        final recAlpha = _isRecording ? 0.08 + _pulseCtrl.value * 0.12 : 0.0;
        return Container(
          height: widget.height,
          decoration: BoxDecoration(
            color: Color.lerp(_kWaveBg, _kRecColor, recAlpha)!,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color: _isRecording
                  ? _kRecColor.withValues(alpha: 0.4 + _pulseCtrl.value * 0.3)
                  : _kBorder,
              width: _isRecording ? 1.0 : 0.5,
            ),
          ),
          child: Stack(
            children: [
              // The waveform under a band for the state word and the length,
              // which would hide its peaks if drawn over it.
              Positioned.fill(
                top: 26,
                bottom: 4,
                child: _waveOrPlaceholder(hasWaveform, placeholder),
              ),
              Positioned(
                left: 10,
                top: 6,
                child: _StateWord(state: clip?.state ?? AudioLooperState.idle),
              ),
              if ((clip?.durationSeconds ?? 0) > 0)
                Positioned(
                  right: 10,
                  top: 6,
                  child: Text(
                    '${clip!.durationSeconds.toStringAsFixed(1)} s',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  /// The recorded waveform, or a sentence saying what to do to get one.
  Widget _waveOrPlaceholder(bool hasWaveform, String placeholder) {
    final clip = widget.clip;
    return hasWaveform
              ? CustomPaint(
                  painter: _WaveformPainter(clip: clip!),
                  size: Size.infinite,
                )
              : Center(
                  child: Text(
                    placeholder,
                    style: TextStyle(
                      color: _isRecording ? _kRecColor : Colors.grey,
                      fontSize: 11,
                      fontWeight: _isRecording ? FontWeight.w600 : FontWeight.normal,
                    ),
                  ),
                );
  }
}

/// Draws an RMS waveform from native PCM data with playback head overlay.
class _WaveformPainter extends CustomPainter {
  final AudioLooperClip clip;
  _WaveformPainter({required this.clip});

  @override
  void paint(Canvas canvas, Size size) {
    final length = clip.lengthFrames;

    // ── Waveform (from pre-computed RMS cache — no FFI access) ─────────
    if (clip.waveformRms.isNotEmpty) {
      _paintWaveform(canvas, size, clip.waveformRms);
    }

    // ── Playback head ──────────────────────────────────────────────────
    if (length > 0 &&
        (clip.state == AudioLooperState.playing ||
         clip.state == AudioLooperState.overdubbing)) {
      final headX = clip.progress * size.width;
      canvas.drawLine(
        Offset(headX, 0), Offset(headX, size.height),
        Paint()..color = _kHeadColor..strokeWidth = 1.5,
      );
    }

    // ── Recording progress ─────────────────────────────────────────────
    if ((clip.state == AudioLooperState.recording ||
         clip.state == AudioLooperState.stopping) &&
        clip.capacityFrames > 0) {
      final recX = clip.lengthFrames / clip.capacityFrames * size.width;
      canvas.drawLine(
        Offset(recX, 0), Offset(recX, size.height),
        Paint()..color = _kRecColor.withValues(alpha: 0.5)..strokeWidth = 2,
      );
    }
  }

  /// Draws the waveform from the pre-computed RMS cache (no FFI access).
  void _paintWaveform(Canvas canvas, Size size, List<double> rms) {
    final bins = rms.length;
    if (bins == 0) return;
    final wavePaint = Paint()
      ..color = _kWaveColor
      ..style = PaintingStyle.fill;
    final midY = size.height / 2;
    final binWidth = size.width / bins;

    for (int b = 0; b < bins; b++) {
      final h = (rms[b].clamp(0.0, 1.0) * midY).toDouble();
      final x = b * binWidth;
      final w = math.max(binWidth - 0.5, 1.0);
      canvas.drawRect(
        Rect.fromCenter(center: Offset(x + w / 2, midY), width: w, height: h * 2),
        wavePaint,
      );
    }
  }

  @override
  bool shouldRepaint(_WaveformPainter old) => true;
}

// ── State word ────────────────────────────────────────────────────────────────

/// The clip's state as a word in its colour, over the waveform.
class _StateWord extends StatelessWidget {
  final AudioLooperState state;
  const _StateWord({required this.state});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final (label, color) = switch (state) {
      AudioLooperState.idle => (l10n.audioLooperStatusIdle, Colors.white54),
      AudioLooperState.armed => (l10n.audioLooperStatusArmed, _kArmedColor),
      AudioLooperState.recording =>
        (l10n.audioLooperStatusRecording, _kRecColor),
      AudioLooperState.playing => (l10n.audioLooperStatusPlaying, _kPlayColor),
      AudioLooperState.overdubbing =>
        (l10n.audioLooperStatusOverdubbing, _kOdColor),
      AudioLooperState.stopping =>
        (l10n.audioLooperStatusStopping, _kArmedColor),
    };
    return Text(
      label,
      style: TextStyle(
        color: color,
        fontSize: 13,
        fontWeight: FontWeight.bold,
        letterSpacing: 1.4,
        fontFamily: 'monospace',
      ),
    );
  }
}

// ── Pedal ─────────────────────────────────────────────────────────────────────

/// What pressing the main button does next, as (icon, colour, label): the
/// button names its action rather than the state.
(IconData, Color, String) _pedalAction(
  AudioLooperState state,
  bool hasAudio,
  AppLocalizations l10n,
) =>
    switch (state) {
      AudioLooperState.idle when !hasAudio =>
        (Icons.fiber_manual_record, _kRecColor, l10n.looperRecord),
      AudioLooperState.idle =>
        (Icons.play_arrow_rounded, _kPlayColor, l10n.looperPedalPlay),
      AudioLooperState.armed =>
        (Icons.close_rounded, _kArmedColor, l10n.looperPedalCancel),
      AudioLooperState.recording =>
        (Icons.play_arrow_rounded, _kRecColor, l10n.looperPedalPlayLoop),
      AudioLooperState.stopping =>
        (Icons.hourglass_top, _kArmedColor, l10n.audioLooperPedalPadding),
      AudioLooperState.playing =>
        (Icons.layers, _kOdColor, l10n.looperPedalOverdub),
      AudioLooperState.overdubbing =>
        (Icons.stop_rounded, _kOdColor, l10n.looperPedalEndLayer),
    };

/// The pedal: the main button, Stop, and Clear — which asks once more
/// before erasing the take.
class _AudioPedalRow extends StatefulWidget {
  final AudioLooperClip? clip;
  final String slotId;
  final bool wide;

  const _AudioPedalRow({
    required this.clip,
    required this.slotId,
    required this.wide,
  });

  @override
  State<_AudioPedalRow> createState() => _AudioPedalRowState();
}

class _AudioPedalRowState extends State<_AudioPedalRow> {
  /// Whether Clear waits for a second tap; it gives up after a moment.
  bool _confirming = false;
  Timer? _confirmTimer;

  @override
  void dispose() {
    _confirmTimer?.cancel();
    super.dispose();
  }

  /// First tap: ask. Second tap within the delay: erase the take.
  void _onClear(AudioLooperEngine engine) {
    if (_confirming) {
      _confirmTimer?.cancel();
      setState(() => _confirming = false);
      engine.clear(widget.slotId);
      return;
    }
    setState(() => _confirming = true);
    _confirmTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _confirming = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final engine = context.read<AudioLooperEngine>();
    final l10n = AppLocalizations.of(context)!;
    final state = widget.clip?.state ?? AudioLooperState.idle;
    final hasAudio = (widget.clip?.lengthFrames ?? 0) > 0;
    final (icon, color, label) = _pedalAction(state, hasAudio, l10n);
    final dense = GFCompact.of(context);
    final height = dense ? 32.0 : (widget.wide ? 52.0 : 46.0);
    return Row(
      children: [
        Expanded(
          child: _PedalButton(
            icon: icon,
            label: label,
            color: color,
            height: height,
            emphasis: true,
            onTap: () => engine.looperButtonPress(widget.slotId),
          ),
        ),
        const SizedBox(width: 8),
        _PedalButton(
          icon: Icons.stop_rounded,
          label: l10n.audioLooperTooltipStop,
          color: Colors.white70,
          height: height,
          iconOnly: !widget.wide || dense,
          onTap: state == AudioLooperState.idle
              ? null
              : () => engine.stop(widget.slotId),
        ),
        const SizedBox(width: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 190),
          child: _PedalButton(
            icon: Icons.delete_outline,
            label: _confirming
                ? l10n.audioLooperClearConfirm
                : l10n.audioLooperTooltipClear,
            color: _confirming ? _kRecColor : Colors.white54,
            height: height,
            warning: _confirming,
            iconOnly: (!widget.wide || dense) && !_confirming,
            onTap: hasAudio ? () => _onClear(engine) : null,
          ),
        ),
      ],
    );
  }
}

/// One button of the pedal: an icon and its action's name. The main one
/// ([emphasis]) glows in the colour of what it does next.
class _PedalButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final double height;
  final bool emphasis;
  final bool warning;

  /// Whether the button shows its icon alone, its label as a tooltip.
  final bool iconOnly;

  final VoidCallback? onTap;

  const _PedalButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.height,
    required this.onTap,
    this.emphasis = false,
    this.warning = false,
    this.iconOnly = false,
  });

  @override
  Widget build(BuildContext context) {
    final lit = emphasis || warning;
    final button = Opacity(
      opacity: onTap != null ? 1 : 0.4,
      child: Material(
        color: lit ? color.withValues(alpha: 0.16) : const Color(0xFF20202A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(
            color: lit ? color : const Color(0xFF363644),
            width: emphasis ? 1.5 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Container(
            height: height,
            constraints: BoxConstraints(minWidth: iconOnly ? height : 0),
            padding: EdgeInsets.symmetric(
              horizontal: iconOnly ? 0 : (emphasis ? 20 : 14),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: emphasis ? 22 : 20, color: color),
                if (!iconOnly) ...[
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: emphasis
                            ? Colors.white
                            : (warning
                                ? const Color(0xFFFECACA)
                                : const Color(0xFFD6D6E0)),
                        fontSize: emphasis ? 15 : 13,
                        fontWeight:
                            emphasis ? FontWeight.bold : FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
    return iconOnly ? Tooltip(message: label, child: button) : button;
  }
}

// ── Settings ──────────────────────────────────────────────────────────────────

/// Where the sound comes from, whether the take snaps to the bar, and
/// whether the loop plays backwards.
class _AudioLooperSettings extends StatelessWidget {
  final AudioLooperClip? clip;
  final String slotId;
  final GFPanelMetrics metrics;

  /// The volume knob, beside Reverse on a phone; null on a wide screen,
  /// where it is a block of its own.
  final Widget? volume;

  const _AudioLooperSettings({
    required this.clip,
    required this.slotId,
    required this.metrics,
    this.volume,
  });

  @override
  Widget build(BuildContext context) {
    final engine = context.read<AudioLooperEngine>();
    final l10n = AppLocalizations.of(context)!;
    final m = metrics;
    final hasAudio = (clip?.lengthFrames ?? 0) > 0;
    final reverse = GFPadToggle(
      value: clip?.reversed ?? false,
      label: l10n.audioLooperTooltipReverse,
      minHeight: m.padHeight,
      accent: const Color(0xFFC084FC),
      enabled: hasAudio,
      onChanged: (_) => engine.toggleReversed(slotId),
    );
    final barSync = GFPadToggle(
      value: clip?.barSyncEnabled ?? true,
      label: l10n.audioLooperBarSync,
      caption: l10n.audioLooperBarSyncCaption,
      minHeight: m.padHeight,
      onChanged: (_) => engine.toggleBarSync(slotId),
    );
    // Compact mode: the source, the two pads and the volume flow on as few
    // lines as fit, the pads at their own width.
    if (m.compact) {
      return Wrap(
        spacing: 12,
        runSpacing: m.partGap,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _SourceSelector(looperSlotId: slotId, metrics: m),
          barSync,
          reverse,
          if (volume case final knob?) knob,
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _SourceSelector(looperSlotId: slotId, metrics: m),
        SizedBox(height: m.partGap),
        barSync,
        SizedBox(height: m.partGap),
        if (volume case final knob?)
          Row(
            children: [
              Expanded(child: reverse),
              const SizedBox(width: 12),
              knob,
            ],
          )
        else
          reverse,
      ],
    );
  }
}

/// The loop's volume, with the take's length and the memory it holds under
/// it — tinted as the looper's memory pool fills up.
class _VolumeKnob extends StatelessWidget {
  final AudioLooperClip? clip;
  final String slotId;
  final GFPanelMetrics metrics;

  const _VolumeKnob({
    required this.clip,
    required this.slotId,
    required this.metrics,
  });

  @override
  Widget build(BuildContext context) {
    // Watch (not read) — total pool memory changes when clips are
    // created/destroyed, and the label tint depends on a ratio over the
    // whole engine, not just this clip.
    final engine = context.watch<AudioLooperEngine>();
    final l10n = AppLocalizations.of(context)!;
    final vol = clip?.volume ?? 1.0;
    final duration = clip?.durationSeconds ?? 0.0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        RotaryKnob(
          value: vol,
          label: l10n.audioLooperVolume,
          valueLabel: '${(vol * 100).round()} %',
          size: metrics.knob,
          labelFontSize: metrics.labelFont,
          valueFontSize: metrics.valueFont,
          onChanged: (v) => engine.setVolume(slotId, v),
        ),
        if (duration > 0) ...[
          const SizedBox(height: 8),
          Text(
            l10n.audioLooperLength(
              duration.toStringAsFixed(1),
              _memoryLabel(clip),
            ),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: _memoryLabelColor(engine.memoryUsedRatio),
              fontSize: 11,
              fontWeight: engine.memoryUsedRatio >= 0.9
                  ? FontWeight.w600
                  : FontWeight.normal,
            ),
          ),
        ],
      ],
    );
  }

  /// The take's size in memory: stereo 32-bit float frames.
  String _memoryLabel(AudioLooperClip? clip) {
    if (clip == null) return '';
    final bytes = clip.lengthFrames * 2 * 4;
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(0)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  /// Picks a colour for the per-clip memory label based on the total pool
  /// usage ratio. Warning tinting kicks in well before the hard cap so the
  /// user has time to react:
  ///   - < 0.75 → grey (normal)
  ///   - 0.75 – 0.9 → amber (approaching cap)
  ///   - ≥ 0.9 → red (at/over cap)
  Color _memoryLabelColor(double ratio) {
    if (ratio >= 0.9) return Colors.redAccent;
    if (ratio >= 0.75) return _kArmedColor;
    return Colors.grey;
  }
}

// ── Source selector ──────────────────────────────────────────────────────────

/// Compact "Source" row shown above the waveform.
///
/// Gives users a quick way to pick which instrument gets recorded into this
/// audio looper slot — a front-end affordance for what would otherwise
/// require flipping to the back panel and drawing a cable manually.
///
/// The selector does NOT maintain its own state: the current source is
/// derived from the [AudioGraph] every rebuild. If the user has hand-wired
/// multiple cables to this looper from the back panel, the label shows
/// "Multiple (N)" so the state is never misleading.
///
/// Picking an item rewrites the cables:
///   - **None** → disconnect every audio cable terminating at this looper.
///   - **Slot** → disconnect every audio cable terminating at this looper,
///     then connect `<slot>.audioOutL → looper.audioInL` and
///     `<slot>.audioOutR → looper.audioInR`.
///
/// **Master mix** capture is deferred to a future milestone — it requires a
/// new native routing kind (the audio looper clip would need to read the
/// final master mix buffer instead of a per-slot dry buffer), which is not
/// yet implemented on any of the three backends.
class _SourceSelector extends StatelessWidget {
  final String looperSlotId;
  final GFPanelMetrics metrics;
  const _SourceSelector({required this.looperSlotId, required this.metrics});

  @override
  Widget build(BuildContext context) {
    // Watch both: the graph for cable topology, the rack for slot identity.
    final graph = context.watch<AudioGraph>();
    final rack = context.watch<RackState>();
    final l10n = AppLocalizations.of(context)!;

    final audioSources = _collectAudioSources(rack.plugins);
    final currentCables = _currentAudioInputCables(graph);
    final sourceIds = currentCables.map((c) => c.fromSlotId).toSet();
    final options = [
      l10n.audioLooperSourceNone,
      for (final source in audioSources) _labelFor(source, rack.plugins),
    ];
    // One source among the list: its entry. Several, or one the list does
    // not know: an extra entry naming that, so the menu never misleads.
    var selected = 0;
    if (sourceIds.length == 1) {
      selected = audioSources.indexWhere((p) => p.id == sourceIds.first) + 1;
    }
    if (sourceIds.isNotEmpty && selected == 0) {
      options.add(_currentLabel(currentCables, audioSources, l10n));
      selected = options.length - 1;
    }

    return Tooltip(
      message: l10n.audioLooperSourceTooltip,
      child: GFDropdownSelector(
        label: l10n.audioLooperSourceLabel,
        options: options,
        selectedIndex: selected,
        onChanged: (i) {
          if (i > audioSources.length) return; // the "several" entry
          _applySelection(graph, rack, i == 0 ? null : audioSources[i - 1].id);
        },
      ),
    );
  }

  /// Enumerates every plugin in the rack that produces stereo audio output
  /// and therefore makes sense as an audio looper source — keyboards, drum
  /// generators, theremin/stylophone/vocoder, GFPA audio effects, and VST3
  /// slots. The looper itself is excluded to prevent self-cabling (the
  /// graph cycle check would reject it anyway, but filtering up front keeps
  /// the dropdown uncluttered).
  List<PluginInstance> _collectAudioSources(List<PluginInstance> plugins) {
    final result = <PluginInstance>[];
    for (final p in plugins) {
      if (p.id == looperSlotId) continue;
      if (p is AudioLooperPluginInstance) continue;
      if (_producesAudio(p)) result.add(p);
    }
    return result;
  }

  /// Returns true if [plugin] exposes an `audioOutL` port on its back panel
  /// — matching the logic in [slot_back_panel_widget.dart]. Kept in sync
  /// manually; a mismatch just means a slot type is missing from the
  /// dropdown, not a crash.
  bool _producesAudio(PluginInstance plugin) {
    if (plugin is GrooveForgeKeyboardPlugin) return true;
    if (plugin is DrumGeneratorPluginInstance) return true;
    if (plugin is Vst3PluginInstance) return true;
    if (plugin is GFpaPluginInstance) {
      // Jam Mode and bare MIDI FX plugins don't produce audio.
      const audioPluginIds = {
        'com.grooveforge.vocoder',
        'com.grooveforge.theremin',
        'com.grooveforge.stylophone',
        kRiffPluginId,
      };
      if (audioPluginIds.contains(plugin.pluginId)) return true;
      // Any GFPA audio-effect descriptor (reverb, delay, EQ, …) also has
      // stereo audio out. We can't easily tell from Dart-side whether a
      // given pluginId is an effect vs MIDI FX without touching the
      // registry, so we fall back to a conservative heuristic: anything
      // that is NOT a known MIDI-FX plugin is assumed to pass audio.
      const midiFxPluginIds = {
        'com.grooveforge.jammode',
        'com.grooveforge.arpeggiator',
        'com.grooveforge.chord',
        'com.grooveforge.transposer',
        'com.grooveforge.velocity_curve',
        'com.grooveforge.gate',
        'com.grooveforge.harmonizer',
      };
      return !midiFxPluginIds.contains(plugin.pluginId);
    }
    return false;
  }

  /// Lists every audio cable terminating at this looper's audioInL or
  /// audioInR. Used both for the current-source label and for the
  /// disconnect-everything pass during selection.
  List<AudioGraphConnection> _currentAudioInputCables(AudioGraph graph) {
    return graph.connections
        .where((c) =>
            c.toSlotId == looperSlotId &&
            (c.toPort == AudioPortId.audioInL ||
                c.toPort == AudioPortId.audioInR))
        .toList();
  }

  /// Derives the label shown inside the dropdown button from the current
  /// cable state:
  ///   - 0 audio cables → "None"
  ///   - ≥1 distinct source slots → the single source's display name, OR
  ///     "Multiple (N)" if there are two or more distinct upstream slots.
  ///     Two cables from the same slot (L + R stereo pair) count as one
  ///     source and show the slot's name.
  String _currentLabel(
    List<AudioGraphConnection> cables,
    List<PluginInstance> sources,
    AppLocalizations l10n,
  ) {
    if (cables.isEmpty) return l10n.audioLooperSourceNone;
    final distinctSourceIds = cables.map((c) => c.fromSlotId).toSet();
    if (distinctSourceIds.length == 1) {
      final sourceId = distinctSourceIds.first;
      final source = sources.where((p) => p.id == sourceId).firstOrNull;
      if (source != null) return _labelFor(source, sources);
      // Source exists in the graph but not in our "audio producers" list —
      // probably a slot that was removed or a type we don't recognise.
      // Fall through to a generic label.
      return l10n.audioLooperSourceUnknown;
    }
    return l10n.audioLooperSourceMultiple(distinctSourceIds.length);
  }

  /// Builds a human-readable label for a source slot, disambiguating
  /// duplicate plugin types by appending a numeric index (1-based) counted
  /// over slots of the same class in display order.
  String _labelFor(PluginInstance source, List<PluginInstance> allPlugins) {
    // If multiple slots share the same displayName, append an index so the
    // dropdown can distinguish "GrooveForge Keyboard" #1 from #2.
    final siblings = allPlugins
        .where((p) => p.shownName == source.shownName)
        .toList();
    if (siblings.length <= 1) return source.shownName;
    final idx = siblings.indexOf(source) + 1;
    return '${source.shownName} $idx';
  }

  /// Applies a selection from the dropdown: disconnect every existing
  /// audio cable targeting this looper, then (for a non-null target)
  /// connect the selected source's stereo outputs to the looper's stereo
  /// inputs.  The routing sync is fired implicitly by `AudioGraph`'s
  /// `notifyListeners` call, which `RackState._onAudioGraphChanged` hooks.
  void _applySelection(
    AudioGraph graph,
    RackState rack,
    String? selectedSlotId,
  ) {
    // Disconnect everything first so picking the same slot twice is a no-op
    // on the second call (and so switching between slots produces exactly
    // one effective source).
    for (final cable in _currentAudioInputCables(graph)) {
      graph.disconnect(cable.id);
    }
    if (selectedSlotId == null) return;

    // Validate the chosen slot still exists — the list could be stale if a
    // rebuild fired between `itemBuilder` and `onSelected`.
    final source =
        rack.plugins.where((p) => p.id == selectedSlotId).firstOrNull;
    if (source == null) return;

    try {
      graph.connect(
        source.id,
        AudioPortId.audioOutL,
        looperSlotId,
        AudioPortId.audioInL,
      );
      graph.connect(
        source.id,
        AudioPortId.audioOutR,
        looperSlotId,
        AudioPortId.audioInR,
      );
    } on ArgumentError catch (e) {
      // Cycle rejection or duplicate edge — AudioGraph.connect throws. The
      // dropdown filter should prevent this (we exclude the looper itself),
      // but a race between rack mutations and menu selection could still
      // produce one. Swallow rather than crash the UI.
      debugPrint('_SourceSelector: connect failed — $e');
    }
  }
}
