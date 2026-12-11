import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/gfpa_plugin_instance.dart';
import '../../models/plugin_instance.dart';
import '../../models/vocoder_settings.dart';
import '../../services/audio_graph.dart';
import '../../services/rack_state.dart';
import '../../services/vst_host_service.dart';
import 'slot_cc_bindings.dart';

/// Colours of the mic and output levels.
const _kMicColor = Color(0xFF4C9BF0);
const _kOutColor = Color(0xFF34D399);

/// Rack-slot panel of the Vocoder, on the cards every module shares.
///
/// - **Sound** (front): the carrier mode with a sentence on each, then
///   Sharpness, Response and Breath, hidden in Harmony, which does not use
///   them.
/// - **Input** (front): what to cable when nothing feeds it, the input and
///   output levels, Sensitivity and Gate. On a phone the levels stay above
///   the tabs.
/// - **MIDI controller** (fine tuning).
///
/// The Vocoder is an effect: its voice arrives by an audio cable (a Live
/// Input for the mic) and its notes by a MIDI cable from a keyboard. Each
/// slot keeps its own settings in its state; [RackState.setVocoderSetting]
/// stores them and pushes them to the slot's native engine.
class GFpaVocoderSlotUI extends StatelessWidget {
  const GFpaVocoderSlotUI({super.key, required this.plugin});

  final GFpaPluginInstance plugin;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // Rebuilds on a setting change, and on a cable change for the hints.
    final rack = context.watch<RackState>();
    context.watch<AudioGraph>();
    final mode = _setting(kVocoderMode).round();
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 10),
      child: GFModulePanel(
        memoryKey: plugin,
        fineTuningLabel: l10n.gfpaPanelFineTuning,
        narrowHeader: (_) => VocoderLevelDisplay(slotId: plugin.id, mode: mode),
        cards: [
          _soundCard(rack, l10n, mode),
          _inputCard(rack, l10n, mode),
          if (_ccCard(l10n) case final cc?) cc,
        ],
      ),
    );
  }

  // ── Cards ─────────────────────────────────────────────────────────────────

  /// Sound: the mode, then the robot's three settings when they apply.
  GFPanelCard _soundCard(RackState rack, AppLocalizations l10n, int mode) {
    return GFPanelCard(
      id: 'sound',
      title: l10n.vocoderSoundCard,
      blocks: (m, _) => [
        GFPanelBlock(
          index: 0,
          minWidth: 360,
          builder: (context, _) => _parts(m, [
            ..._modeParts(rack, l10n, m, mode),
            // A phone keeps the knobs in the same block, without the
            // divider a second block would draw.
            if (!m.wide && mode != kVocoderHarmonyMode)
              ..._robotParts(rack, l10n, m),
          ]),
        ),
        // What does not apply is hidden: Harmony bypasses the filter bank
        // these three shape.
        if (m.wide && mode != kVocoderHarmonyMode)
          GFPanelBlock(
            index: 1,
            minWidth: 3 * m.knobCellWidth,
            builder: (context, _) => _parts(m, _robotParts(rack, l10n, m)),
          ),
      ],
    );
  }

  /// The mode and the sentence saying what it sounds like.
  List<Widget> _modeParts(
    RackState rack,
    AppLocalizations l10n,
    GFPanelMetrics m,
    int mode,
  ) =>
      [
            GFSegmentedChoice(
              label: l10n.vocoderModeLabel,
              options: [
                l10n.vocoderWaveSaw,
                l10n.vocoderWaveSquare,
                l10n.vocoderWaveChoral,
                l10n.vocoderWaveHarmony,
              ],
              selectedIndex: mode,
              segmentHeight: m.segmentHeight,
              onChanged: (i) => _set(rack, kVocoderMode, i.toDouble()),
            ),
            _caption(m, _modeCaption(l10n, mode)),
      ];

  /// The robot's three knobs (filter sharpness, response, breath) and the
  /// sentence saying what each does.
  List<Widget> _robotParts(
    RackState rack,
    AppLocalizations l10n,
    GFPanelMetrics m,
  ) =>
      [
        _knobRow(m, [
          _percentKnob(rack, m, l10n.vocoderSharpness, kVocoderSharpness),
          _percentKnob(rack, m, l10n.vocoderResponse, kVocoderResponse),
          _percentKnob(rack, m, l10n.vocoderBreath, kVocoderBreath),
        ]),
        _caption(m, l10n.vocoderSoundCaption),
      ];

  /// Input: what is missing, the levels (a phone keeps them above the
  /// tabs), then the gain and the gate.
  GFPanelCard _inputCard(RackState rack, AppLocalizations l10n, int mode) {
    final sensitivity = _setting(kVocoderSensitivity);
    final gate = _setting(kVocoderGate);
    return GFPanelCard(
      id: 'mic',
      title: l10n.vocoderMicCard,
      blocks: (m, _) => [
        GFPanelBlock(
          minWidth: 300,
          builder: (context, _) => _parts(m, [
            if (!rack.hasAudioInput(plugin.id))
              _hint(m, l10n.vocoderNoAudioInput),
            if (rack.vocoderKeyboard(plugin.id) == null)
              _hint(m, l10n.vocoderNoKeyboard),
            if (m.wide) VocoderLevelDisplay(slotId: plugin.id, mode: mode),
            _knobRow(m, [
              _knob(
                m,
                label: l10n.vocoderSensitivity,
                value: sensitivity,
                min: 0,
                max: 20,
                readout: _decibels(l10n, sensitivity),
                onChanged: (v) => _set(rack, kVocoderSensitivity, v),
              ),
              _knob(
                m,
                label: l10n.vocoderGate,
                value: gate,
                min: 0,
                max: 0.1,
                readout: _decibels(l10n, gate),
                onChanged: (v) => _set(rack, kVocoderGate, v),
              ),
            ]),
            _caption(m, l10n.vocoderMicCaption),
          ]),
        ),
      ],
    );
  }

  /// MIDI controller: the vocoder's CCs, named as the panel names them.
  GFPanelCard? _ccCard(AppLocalizations l10n) => slotCcCard(
        slotId: plugin.id,
        registryId: plugin.pluginId,
        slotName: plugin.shownName,
        title: l10n.ccCardTitle,
        caption: l10n.ccCardCaption,
        labels: {
          'waveform': l10n.vocoderNextMode,
          'noise_mix': l10n.vocoderBreath,
          'env_release': l10n.vocoderResponse,
          'bandwidth': l10n.vocoderSharpness,
          'gate_threshold': l10n.vocoderGate,
          'input_gain': l10n.vocoderSensitivity,
        },
      );

  // ── Values ────────────────────────────────────────────────────────────────

  /// The slot's value for the setting [key], or its default.
  double _setting(String key) => vocoderSetting(plugin.state, key);

  /// Stores [value] for [key] in the slot and sends it to its engine.
  void _set(RackState rack, String key, double value) =>
      rack.setVocoderSetting(plugin.id, key, value);

  /// The sentence under the mode: what it sounds like.
  static String _modeCaption(AppLocalizations l10n, int mode) =>
      switch (mode) {
        1 => l10n.vocoderModeSquareCaption,
        2 => l10n.vocoderModeChoralCaption,
        kVocoderHarmonyMode => l10n.vocoderModeHarmonyCaption,
        _ => l10n.vocoderModeSawCaption,
      };

  /// A linear amplitude or gain read in decibels ("+6 dB", "-40 dB"), or
  /// Off at zero: the gate is then open, the mic silent at zero gain.
  static String _decibels(AppLocalizations l10n, double linear) {
    if (linear <= 0.0005) return l10n.vocoderOff;
    final db = (20 * math.log(linear) / math.ln10).round();
    return db > 0 ? '+$db dB' : '$db dB';
  }

  // ── Building blocks ───────────────────────────────────────────────────────

  /// A 0–1 setting as a knob reading a percentage.
  Widget _percentKnob(
    RackState rack,
    GFPanelMetrics m,
    String label,
    String key,
  ) {
    final value = _setting(key);
    return _knob(
      m,
      label: label,
      value: value,
      min: 0,
      max: 1,
      readout: '${(value * 100).round()} %',
      onChanged: (v) => _set(rack, key, v),
    );
  }

  /// A knob at the panel's size, its value printed under it.
  static Widget _knob(
    GFPanelMetrics m, {
    required String label,
    required double value,
    required double min,
    required double max,
    required String readout,
    required ValueChanged<double> onChanged,
  }) {
    return RotaryKnob(
      value: value.clamp(min, max),
      min: min,
      max: max,
      label: label,
      valueLabel: readout,
      size: m.knob,
      labelFontSize: m.labelFont,
      valueFontSize: m.valueFont,
      zoomOnDrag: false,
      onChanged: onChanged,
    );
  }

  /// Knobs on one row: in their own columns on a wide screen, sharing the
  /// row on a phone.
  static Widget _knobRow(GFPanelMetrics m, List<Widget> knobs) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final knob in knobs)
          m.wide
              ? SizedBox(width: m.knobCellWidth, child: Center(child: knob))
              : Expanded(child: Center(child: knob)),
      ],
    );
  }

  /// A warning naming a cable the Vocoder still needs.
  static Widget _hint(GFPanelMetrics m, String text) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.cable, size: m.labelFont + 2, color: Colors.amberAccent),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: Colors.amberAccent,
                fontSize: m.labelFont,
                height: 1.45,
              ),
            ),
          ),
        ],
      );

  /// A sentence explaining the controls above it.
  static Widget _caption(GFPanelMetrics m, String text) => Text(
        text,
        style: TextStyle(
          color: const Color(0xFF9D9DB0),
          fontSize: m.labelFont,
          height: 1.45,
        ),
      );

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
}

/// A Vocoder's levels: what reaches its input and what comes out, with a
/// sentence saying what is happening (nothing heard yet, the voice shaping
/// the synth, or shifted onto the notes in Harmony).
class VocoderLevelDisplay extends StatefulWidget {
  const VocoderLevelDisplay({
    super.key,
    required this.slotId,
    required this.mode,
  });

  /// The Vocoder slot whose levels are read.
  final String slotId;

  /// The slot's current mode, for the sentence.
  final int mode;

  /// Replaces the native level readings in tests, which have no audio
  /// library: returns (input, out) peaks.
  @visibleForTesting
  static (double, double) Function()? debugLevels;

  @override
  State<VocoderLevelDisplay> createState() => _VocoderLevelDisplayState();
}

class _VocoderLevelDisplayState extends State<VocoderLevelDisplay> {
  /// How often the levels are read: 20 times a second is smooth to the eye
  /// and cheap.
  static const _refresh = Duration(milliseconds: 50);

  /// A mic peak above this counts as someone singing, for the sentence.
  static const _voiceThreshold = 0.02;

  /// The mic's raw peak reads low next to the output's; scaled up so a
  /// normal voice fills most of its bar (as the old meters did).
  static const _micScale = 4.0;

  Timer? _timer;
  double _mic = 0;
  double _out = 0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(_refresh, (_) => _read());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// Reads the current peaks and redraws.
  void _read() {
    if (!mounted) return;
    final (mic, out) = VocoderLevelDisplay.debugLevels?.call() ??
        VstHostService.instance.vocoderTakePeaks(widget.slotId);
    setState(() {
      _mic = (mic * _micScale).clamp(0.0, 1.0);
      _out = out.clamp(0.0, 1.0);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final singing = _mic > _voiceThreshold;
    final harmony = widget.mode == kVocoderHarmonyMode;
    final sentence = !singing
        ? l10n.vocoderLevelIdle
        : harmony
            ? l10n.vocoderLevelHarmony
            : l10n.vocoderLevelShaping;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 9, 14, 9),
      decoration: BoxDecoration(
        color: const Color(0xFF0A0A0E),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFF2A2A36)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _meter(l10n.vocoderLevelMic, _mic, _kMicColor),
          const SizedBox(height: 6),
          _meter(l10n.vocoderLevelOut, _out, _kOutColor),
          const SizedBox(height: 6),
          Text(
            sentence,
            style: const TextStyle(
              color: Color(0xFF8E8EA2),
              fontSize: 12,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  /// One level: its name, then a bar filled to [level] (0–1).
  Widget _meter(String label, double level, Color color) {
    return Row(
      children: [
        SizedBox(
          width: 56,
          child: Text(
            label,
            style: const TextStyle(
              color: Color(0xFFB9B9C8),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Expanded(
          child: Container(
            height: 10,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: Colors.black,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: const Color(0xFF2A2A36)),
            ),
            child: FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: level,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(5),
                  boxShadow: [
                    BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 6),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
