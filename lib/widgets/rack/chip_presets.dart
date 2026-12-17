import 'dart:math' as math;

import '../../l10n/app_localizations.dart';
import '../../models/chip_model.dart';

/// The Chip panel's data: its presets, the shapes the drawn wave
/// and envelope start from, the kit's pads, and the translated names of
/// chips, channels and chords.

/// Slot-state key of the last preset applied (an index into
/// [chipPresets]). Double underscore: slot data outside the descriptor's
/// parameters, kept by RackState when the parameters are saved.
const String kChipPresetKey = '__chipPreset';

/// What a preset plays: a melody, a bass, the drums, or an FM voice.
/// Picks the channel it goes on.
enum ChipRole { tone, bass, kit, fm }

/// One FM operator of a preset, in the units of the panel: [ratio] is the
/// multiple of the note's pitch (0 = half), the others run from 0 to 1;
/// [detune] is -3..3, [keys] (key tracking) 0-3. Every preset sets all of
/// them, so picking one clears what the last one left.
class ChipFmOp {
  const ChipFmOp(
    this.ratio,
    this.level,
    this.attack,
    this.decay,
    this.sustain,
    this.release, {
    this.detune = 0,
    this.fade = 0,
    this.keys = 0,
    this.trem = false,
  });

  final int ratio;
  final double level;
  final double attack;
  final double decay;
  final double sustain;
  final double release;

  /// A hair off the note (YM2612): pulled apart, two operators chorus.
  final int detune;

  /// Extinction: how fast a held note keeps fading; 0 holds it.
  final double fade;

  /// Key tracking: how much faster higher notes run their envelope.
  final int keys;

  /// Whether the chip's LFO rocks this operator's level.
  final bool trem;

  /// This operator's parameters as operator [n] (1-4) of chip.gfpd.
  Map<String, double> values(int n) => {
        'op${n}_ratio': ratio.toDouble(),
        'op${n}_level': level * 100,
        'op${n}_attack': attack * 100,
        'op${n}_decay': decay * 100,
        'op${n}_sustain': sustain * 100,
        'op${n}_release': release * 100,
        'op${n}_detune': detune.toDouble(),
        'op${n}_fade': fade * 100,
        'op${n}_keys': keys.toDouble(),
        'op${n}_trem': trem ? 1 : 0,
      };
}

/// The FM half of a preset: the YM2612's algorithm, the YM3812's link
/// (0 = FM, 1 = additive), the two macros and four operators. A
/// two-operator chip takes the first modulator and the last carrier.
class ChipFmPatch {
  const ChipFmPatch({
    required this.alg,
    required this.link,
    required this.bright,
    required this.bite,
    required this.ops,
    this.lfo = 3,
    this.trem = 0.4,
  });

  final int alg;
  final int link;
  final double bright;
  final double bite;
  final List<ChipFmOp> ops;

  /// The chip's LFO speed, 0-7 (YM2612: 3.98 to 72.2 Hz).
  final int lfo;

  /// The tremolo's depth, 0-1, on the operators that take it.
  final double trem;

  /// The parameters this patch sets on [model].
  Map<String, double> values(ChipModel model) {
    final two = model.operators == 2;
    final used = two ? [ops[0], ops[3]] : ops;
    return {
      'fm_alg': (two ? link : alg).toDouble(),
      'fm_bright': bright * 100,
      'fm_bite': bite * 100,
      'fm_lfo': lfo.toDouble(),
      'fm_trem': trem * 100,
      for (final (i, op) in used.indexed) ...op.values(i + 1),
    };
  }
}

/// A preset: a channel for its role and the playing settings that
/// go with it, applied in one go from the screen.
class ChipPreset {
  const ChipPreset({
    required this.name,
    required this.role,
    this.duty = 1,
    this.envelope = 1,
    this.vibrato = 0,
    this.glide = 0,
    this.sweep = 0,
    this.arp = false,
    this.fm,
  });

  /// Shown on the screen.
  final String name;

  /// The part it plays.
  final ChipRole role;

  /// Duty step, 0-3, for a pulse.
  final int duty;

  /// Index of its envelope in [chipEnvShape].
  final int envelope;

  /// Vibrato, glide and sweep in the parameters' units (percent).
  final double vibrato;
  final double glide;
  final double sweep;

  /// Whether the fast arpeggio is on.
  final bool arp;

  /// The FM voice, for an FM preset.
  final ChipFmPatch? fm;

  /// The channel [model] plays this sound on: the first of the role's
  /// channels the chip has.
  ChipChannel channelFor(ChipModel model) {
    final wanted = switch (role) {
      ChipRole.kit => const [ChipChannel.kit],
      ChipRole.bass => const [
          ChipChannel.triangle,
          ChipChannel.wave,
          ChipChannel.square,
        ],
      ChipRole.tone => const [ChipChannel.pulse, ChipChannel.square],
      ChipRole.fm => const [ChipChannel.fm],
    };
    for (final c in wanted) {
      if (model.has(c)) return c;
    }
    return model.channels.first;
  }

  /// The parameters this sound sets on [channel] of [model], by chip.gfpd
  /// id. A bass on the Wave channel gets a sawtooth, which growls where a
  /// sine would only hum; the drums play several at once, since a groove
  /// sounds its ride, hat and kick together; an FM voice sets its patch and
  /// leaves the arpeggio and sweep off.
  Map<String, double> values(ChipChannel channel, ChipModel model) {
    if (role == ChipRole.kit) return const {'voices': 1};
    if (fm case final patch?) {
      return {
        ...patch.values(model),
        'vibrato': vibrato,
        'glide': glide,
        'sweep': 0,
        'arp': 0,
      };
    }
    return {
      'duty': duty.toDouble(),
      'vibrato': vibrato,
      'glide': glide,
      'sweep': sweep,
      'arp': arp ? 1 : 0,
      for (final (i, v) in chipEnvShape(envelope).indexed) 'env_$i': v.toDouble(),
      if (role == ChipRole.bass && channel == ChipChannel.wave)
        for (final (i, v) in chipWaveShape(1).indexed) 'wave_$i': v.toDouble(),
    };
  }
}

/// The presets of [model], in the order the screen menu lists them: the
/// FM chips have their own, the square-wave chips share theirs.
List<ChipPreset> chipPresets(AppLocalizations l10n, ChipModel model) =>
    model.isFm ? _fmPresets(l10n) : _psgPresets(l10n);

/// The square-wave chips' presets.
List<ChipPreset> _psgPresets(AppLocalizations l10n) => [
      ChipPreset(name: l10n.chipPresetLead, role: ChipRole.tone, vibrato: 30),
      ChipPreset(
        name: l10n.chipPresetBass,
        role: ChipRole.bass,
        duty: 2,
        envelope: 0,
        glide: 20,
      ),
      ChipPreset(
        name: l10n.chipPresetChord,
        role: ChipRole.tone,
        duty: 0,
        arp: true,
      ),
      ChipPreset(
        name: l10n.chipPresetEcho,
        role: ChipRole.tone,
        duty: 2,
        envelope: 2,
        vibrato: 15,
      ),
      ChipPreset(
        name: l10n.chipPresetLaser,
        role: ChipRole.tone,
        duty: 0,
        sweep: -80,
      ),
      ChipPreset(name: l10n.chipPresetDrums, role: ChipRole.kit),
    ];

/// The FM chips' presets. Operators: ratio, level, attack, decay, sustain,
/// release.
List<ChipPreset> _fmPresets(AppLocalizations l10n) => [
      ChipPreset(
        name: l10n.chipPresetEPiano,
        role: ChipRole.fm,
        fm: const ChipFmPatch(alg: 4, link: 0, bright: 0.45, bite: 0.1, ops: [
          ChipFmOp(14, 0.35, 0, 0.35, 0, 0.4),
          ChipFmOp(1, 1, 0, 0.55, 0.35, 0.45, detune: 1, fade: 0.35, keys: 1),
          ChipFmOp(1, 0.55, 0, 0.3, 0.2, 0.4, detune: -1),
          ChipFmOp(1, 0.9, 0, 0.55, 0.35, 0.45, detune: -1, fade: 0.35, keys: 1),
        ]),
      ),
      ChipPreset(
        name: l10n.chipPresetBass,
        role: ChipRole.fm,
        fm: const ChipFmPatch(alg: 3, link: 0, bright: 0.6, bite: 0.45, ops: [
          ChipFmOp(1, 0.7, 0, 0.45, 0.3, 0.25, fade: 0.3),
          ChipFmOp(2, 0.45, 0, 0.3, 0.2, 0.25),
          ChipFmOp(1, 0.35, 0, 0.6, 0.5, 0.25),
          ChipFmOp(1, 1, 0, 0.5, 0.6, 0.25, fade: 0.45),
        ]),
      ),
      ChipPreset(
        name: l10n.chipPresetBrass,
        role: ChipRole.fm,
        vibrato: 20,
        fm: const ChipFmPatch(alg: 2, link: 0, bright: 0.55, bite: 0.55, ops: [
          ChipFmOp(1, 0.6, 0.35, 0.6, 0.8, 0.3, detune: 2),
          ChipFmOp(1, 0.5, 0.3, 0.6, 0.8, 0.3, detune: -2),
          ChipFmOp(1, 0.6, 0.3, 0.6, 0.8, 0.3, detune: 1),
          ChipFmOp(1, 1, 0.25, 0.6, 0.9, 0.35, detune: -1),
        ]),
      ),
      ChipPreset(
        name: l10n.chipPresetOrgan,
        role: ChipRole.fm,
        fm: const ChipFmPatch(alg: 7, link: 1, bright: 0.2, bite: 0, ops: [
          ChipFmOp(0, 0.8, 0, 0.5, 1, 0.15),
          ChipFmOp(1, 0.9, 0, 0.5, 1, 0.15),
          ChipFmOp(2, 0.6, 0, 0.5, 1, 0.15),
          ChipFmOp(4, 0.4, 0, 0.5, 1, 0.15),
        ]),
      ),
      ChipPreset(
        name: l10n.chipPresetBell,
        role: ChipRole.fm,
        fm: const ChipFmPatch(alg: 4, link: 0, bright: 0.7, bite: 0, ops: [
          ChipFmOp(7, 0.6, 0, 0.45, 0, 0.8),
          ChipFmOp(1, 1, 0, 0.7, 0, 0.8),
          ChipFmOp(5, 0.5, 0, 0.4, 0, 0.8),
          ChipFmOp(2, 0.6, 0, 0.6, 0, 0.8),
        ]),
      ),
      ChipPreset(name: l10n.chipPresetDrums, role: ChipRole.kit),
    ];

/// The drawn wave's starting shapes, 32 points of 0-15: sine, sawtooth,
/// square, organ (a sine with its octave).
List<int> chipWaveShape(int index) {
  return [
    for (var k = 0; k < 32; k++)
      _level(switch (index) {
        0 => 7.5 + 7.5 * math.sin(2 * math.pi * k / 32),
        1 => (k ~/ 2).toDouble(),
        2 => k < 16 ? 15.0 : 0.0,
        _ => 7.5 +
            4.5 * math.sin(2 * math.pi * k / 32) +
            3 * math.sin(4 * math.pi * k / 32),
      }),
  ];
}

/// The envelope's starting shapes, 16 steps of 0-15: held, plucked, echo
/// (three repeats, each softer), swell.
List<int> chipEnvShape(int index) => switch (index) {
      0 => List.filled(16, 15),
      1 => const [15, 14, 12, 11, 10, 9, 8, 8, 7, 7, 6, 6, 6, 6, 6, 6],
      2 => const [15, 11, 7, 4, 11, 7, 4, 2, 7, 4, 2, 1, 4, 2, 1, 0],
      _ => const [2, 4, 6, 8, 10, 12, 13, 14, 15, 15, 15, 15, 15, 15, 15, 15],
    };

/// [v] rounded into 0-15.
int _level(double v) => v.round().clamp(0, 15);

/// The kit's pads: a name and the General MIDI note it plays.
List<(String, int)> chipKitPads(AppLocalizations l10n) => [
      (l10n.chipKitKick, 36),
      (l10n.chipKitSnare, 38),
      (l10n.chipKitClosedHat, 42),
      (l10n.chipKitOpenHat, 46),
      (l10n.chipKitTom, 45),
      (l10n.chipKitCrash, 49),
    ];

/// [note] as drum charts write it: "C1 · 36", middle C being C3.
String chipNoteName(int note) {
  const names = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];
  return '${names[note % 12]}${note ~/ 12 - 2} · $note';
}

/// The translated name of [channel].
String chipChannelName(AppLocalizations l10n, ChipChannel channel) =>
    switch (channel) {
      ChipChannel.pulse => l10n.chipChPulse,
      ChipChannel.square => l10n.chipChSquare,
      ChipChannel.triangle => l10n.chipChTriangle,
      ChipChannel.wave => l10n.chipChWave,
      ChipChannel.noise => l10n.chipChNoise,
      ChipChannel.toneNoise => l10n.chipChToneNoise,
      ChipChannel.kit => l10n.chipChKit,
      ChipChannel.fm => l10n.chipChFm,
    };

/// What [channel] sounds like and is for.
String chipChannelCaption(AppLocalizations l10n, ChipChannel channel) =>
    switch (channel) {
      ChipChannel.pulse => l10n.chipChPulseCaption,
      ChipChannel.square => l10n.chipChSquareCaption,
      ChipChannel.triangle => l10n.chipChTriangleCaption,
      ChipChannel.wave => l10n.chipChWaveCaption,
      ChipChannel.noise => l10n.chipChNoiseCaption,
      ChipChannel.toneNoise => l10n.chipChToneNoiseCaption,
      ChipChannel.kit => l10n.chipChKitCaption,
      ChipChannel.fm => l10n.chipChFmCaption,
    };

/// The line under a chip's part number on its cartridge.
String chipSubtitle(AppLocalizations l10n, ChipModel model) => switch (model) {
      ChipModel.nes2a03 => l10n.chipSub2a03,
      ChipModel.lr35902 => l10n.chipSubLr35902,
      ChipModel.sn76489 => l10n.chipSubSn76489,
      ChipModel.ay8910 => l10n.chipSubAy8910,
      ChipModel.ym2612 => l10n.chipSubYm2612,
      ChipModel.ym3812 => l10n.chipSubYm3812,
    };

/// What a chip sounds like, under the cartridges.
String chipCaption(AppLocalizations l10n, ChipModel model) => switch (model) {
      ChipModel.nes2a03 => l10n.chipCaption2a03,
      ChipModel.lr35902 => l10n.chipCaptionLr35902,
      ChipModel.sn76489 => l10n.chipCaptionSn76489,
      ChipModel.ay8910 => l10n.chipCaptionAy8910,
      ChipModel.ym2612 => l10n.chipCaptionYm2612,
      ChipModel.ym3812 => l10n.chipCaptionYm3812,
    };

/// The arpeggio chords' names, in [kChipArpChords]' order (shared with the
/// Stiletto's arpeggio).
List<String> chipChordNames(AppLocalizations l10n) => [
      l10n.stilettoChordMajor,
      l10n.stilettoChordMinor,
      l10n.stilettoChordDim,
      l10n.stilettoChordMaj7,
      l10n.stilettoChordMin7,
      l10n.stilettoChordDom7,
      l10n.stilettoChordOctave,
      l10n.stilettoChordFifth,
      l10n.stilettoChordHeld,
    ];
