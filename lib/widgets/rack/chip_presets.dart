import 'dart:math' as math;

import '../../l10n/app_localizations.dart';
import '../../models/chip_model.dart';

/// The Chip panel's data: its presets, the shapes the drawn wave
/// and envelope start from, the kit's pads, and the translated names of
/// chips, channels and chords.

/// Slot-state key of the last preset applied (its [ChipPreset.id]). Double
/// underscore: slot data outside the descriptor's parameters, kept by
/// RackState when the parameters are saved. An id rather than a place in
/// the list, since each chip lists its own presets.
const String kChipPresetKey = '__chipPreset';

/// What a preset plays: a melody, a bass, a sound on the drawn wave, the
/// noise, the drums, an FM voice or a 6581 voice. Picks the channel it
/// goes on.
enum ChipRole { tone, bass, wave, noise, kit, fm, sid }

/// The headings of the preset menu, in the order it lists them.
enum ChipPresetCategory { lead, bass, keys, brass, pad, fx, drums }

/// The translated heading of [category].
String chipCategoryName(AppLocalizations l10n, ChipPresetCategory category) =>
    switch (category) {
      ChipPresetCategory.lead => l10n.chipCatLead,
      ChipPresetCategory.bass => l10n.chipCatBass,
      ChipPresetCategory.keys => l10n.chipCatKeys,
      ChipPresetCategory.brass => l10n.chipCatBrass,
      ChipPresetCategory.pad => l10n.chipCatPad,
      ChipPresetCategory.fx => l10n.chipCatFx,
      ChipPresetCategory.drums => l10n.chipCatDrums,
    };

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
/// two-operator chip takes the first operator as its modulator and the
/// last as its carrier, so every patch keeps its main pair there.
class ChipFmPatch {
  const ChipFmPatch({
    required this.alg,
    required this.link,
    required this.bright,
    required this.bite,
    required this.ops,
    this.lfo = 3,
    this.trem = 0.4,
    this.waves = (0, 0),
    this.opl,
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

  /// The YM3812's waves for its modulator and its carrier, 0-3: sine,
  /// half, humps, quarters. The YM2612 only has sines.
  final (int, int) waves;

  /// The YM3812's own version, two operators long, for a sound the
  /// first and last operators alone do not carry: one carrier where the
  /// YM2612 sums two, or a fade the YM3812 can only run at its release
  /// speed. Its carrier takes no key tracking: on the YM3812 that lowers
  /// the level up high, some 6 dB by the fifth octave.
  final ChipFmPatch? opl;

  /// The parameters this patch sets on [model].
  Map<String, double> values(ChipModel model) {
    final two = model.operators == 2;
    if (two && opl != null) return opl!.values(model);
    final used = !two || ops.length == 2 ? ops : [ops[0], ops[3]];
    return {
      'fm_alg': (two ? link : alg).toDouble(),
      'fm_bright': bright * 100,
      'fm_bite': bite * 100,
      'fm_lfo': lfo.toDouble(),
      'fm_trem': trem * 100,
      for (final (i, op) in used.indexed) ...op.values(i + 1),
      if (two) 'op1_wave': waves.$1.toDouble(),
      if (two) 'op2_wave': waves.$2.toDouble(),
    };
  }
}

/// The 6581 half of a preset: its waves, pulse width and swing, sync and
/// ring modulation, ADSR (the chip's 0-15 steps) and filter. Every 6581
/// preset sets all of them; the chip model is the player's, left alone.
class ChipSidPatch {
  const ChipSidPatch({
    this.tri = false,
    this.saw = false,
    this.pulse = false,
    this.noise = false,
    this.pw = 0.5,
    this.pwmDepth = 0,
    this.pwmRate = 0.4,
    this.sync = false,
    this.ring = false,
    this.semis = 12,
    required this.adsr,
    this.lowPass = false,
    this.bandPass = false,
    this.highPass = false,
    this.cutoff = 0.6,
    this.resonance = 0.3,
    this.filterEnv = 0,
  });

  /// The waves switched on; several are combined the chip's way.
  final bool tri, saw, pulse, noise;

  /// The pulse width (0-1) and its swing: depth and speed, 0-1.
  final double pw, pwmDepth, pwmRate;

  /// Sync and ring modulation, and the second oscillator's distance.
  final bool sync, ring;
  final int semis;

  /// Attack, decay, sustain and release, each 0-15.
  final (int, int, int, int) adsr;

  /// The filter: its types, cutoff and resonance (0-1), and how far the
  /// envelope opens (above 0) or closes it, -1..1.
  final bool lowPass, bandPass, highPass;
  final double cutoff, resonance, filterEnv;

  /// The parameters this patch sets, by chip.gfpd id.
  Map<String, double> values() => {
        'sid_tri': tri ? 1 : 0,
        'sid_saw': saw ? 1 : 0,
        'sid_pulse': pulse ? 1 : 0,
        'sid_noise': noise ? 1 : 0,
        'sid_pw': pw * 100,
        'sid_pwm_depth': pwmDepth * 100,
        'sid_pwm_rate': pwmRate * 100,
        'sid_sync': sync ? 1 : 0,
        'sid_ring': ring ? 1 : 0,
        'sid_semis': semis.toDouble(),
        'sid_attack': adsr.$1.toDouble(),
        'sid_decay': adsr.$2.toDouble(),
        'sid_sustain': adsr.$3.toDouble(),
        'sid_release': adsr.$4.toDouble(),
        'sid_lp': lowPass ? 1 : 0,
        'sid_bp': bandPass ? 1 : 0,
        'sid_hp': highPass ? 1 : 0,
        'sid_cutoff': cutoff * 100,
        'sid_res': resonance * 100,
        'sid_fenv': filterEnv * 100,
      };
}

/// A preset: a channel for its role and the playing settings that
/// go with it, applied in one go from the screen. Every preset sets every
/// setting of its family, so picking one clears what the last one left.
class ChipPreset {
  const ChipPreset({
    required this.id,
    required this.name,
    required this.category,
    required this.role,
    this.only,
    this.duty = 1,
    this.envelope = 1,
    this.steps,
    this.loop = false,
    this.vibrato = 0,
    this.glide = 0,
    this.sweep = 0,
    this.arp = false,
    this.chord = 0,
    this.noise = 0,
    this.wave,
    this.ayShape,
    this.poly = false,
    this.fm,
    this.sid,
  });

  /// What the slot saves to remember the preset: never shown, never
  /// translated.
  final String id;

  /// Shown on the screen.
  final String name;

  /// The menu heading it is listed under.
  final ChipPresetCategory category;

  /// The part it plays.
  final ChipRole role;

  /// The only chip that lists it, for a sound that needs that chip's own
  /// channel or envelope; null lists it on every chip of its family.
  final ChipModel? only;

  /// Duty step, 0-3, for a pulse.
  final int duty;

  /// Index of its envelope in [chipEnvShape], unless [steps] draws one.
  final int envelope;

  /// Its own envelope, 16 steps of 0-15, or null for [envelope].
  final List<int>? steps;

  /// Whether the envelope repeats while the key is held.
  final bool loop;

  /// Vibrato, glide and sweep in the parameters' units (percent).
  final double vibrato;
  final double glide;
  final double sweep;

  /// Whether the fast arpeggio is on, and its chord (an index into the
  /// arp_chord options; 8 plays the held notes).
  final bool arp;
  final int chord;

  /// The noise mode: 0 hiss, 1 metallic.
  final int noise;

  /// Index of the drawn wave in [chipWaveShape], or null for the default:
  /// a sawtooth for a bass, a sine otherwise.
  final int? wave;

  /// The AY-3-8910's hardware envelope shape at the note's pitch, or null
  /// to leave it off.
  final int? ayShape;

  /// Whether it plays several notes at once (a chord, a pad) rather than
  /// one, as the real chip does.
  final bool poly;

  /// The FM voice, for an FM preset.
  final ChipFmPatch? fm;

  /// The 6581 voice, for a 6581 preset.
  final ChipSidPatch? sid;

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
      ChipRole.wave => const [ChipChannel.wave, ChipChannel.pulse],
      ChipRole.noise => const [ChipChannel.noise],
      ChipRole.fm => const [ChipChannel.fm],
      ChipRole.sid => const [ChipChannel.voice],
    };
    for (final c in wanted) {
      if (model.has(c)) return c;
    }
    return model.channels.first;
  }

  /// The parameters this sound sets on [channel] of [model], by chip.gfpd
  /// id. The drums play several at once, since a groove sounds its ride,
  /// hat and kick together; an FM voice sets its patch and leaves the
  /// arpeggio and sweep off.
  Map<String, double> values(ChipChannel channel, ChipModel model) {
    if (role == ChipRole.kit) return const {'voices': 1};
    final voices = poly ? 1.0 : 0.0;
    if (fm case final patch?) {
      return {
        ...patch.values(model),
        'vibrato': vibrato,
        'glide': glide,
        'sweep': 0,
        'arp': 0,
        'voices': voices,
      };
    }
    if (sid case final patch?) {
      return {
        ...patch.values(),
        'vibrato': vibrato,
        'glide': glide,
        'sweep': sweep,
        'arp': arp ? 1 : 0,
        'arp_chord': chord.toDouble(),
        'voices': voices,
      };
    }
    return {
      'duty': duty.toDouble(),
      'noise_mode': noise.toDouble(),
      'vibrato': vibrato,
      'glide': glide,
      'sweep': sweep,
      'arp': arp ? 1 : 0,
      'arp_chord': chord.toDouble(),
      'env_loop': loop ? 1 : 0,
      'voices': voices,
      for (final (i, v) in (steps ?? chipEnvShape(envelope)).indexed)
        'env_$i': v.toDouble(),
      if (model == ChipModel.ay8910) ..._ayValues(),
      if (channel == ChipChannel.wave) ..._waveValues(),
    };
  }

  /// The AY-3-8910's hardware envelope: on at the note's pitch for a
  /// buzzing sound, off otherwise.
  Map<String, double> _ayValues() => {
        'ay_env': ayShape == null ? 0 : 1,
        'ay_shape': (ayShape ?? 2).toDouble(),
        'ay_follow': 1,
      };

  /// The drawn wave: a sawtooth for a bass, which growls where a sine
  /// would only hum.
  Map<String, double> _waveValues() {
    final shape = wave ?? (role == ChipRole.bass ? 1 : 0);
    return {
      for (final (i, v) in chipWaveShape(shape).indexed) 'wave_$i': v.toDouble(),
    };
  }
}

/// The presets of [model], in the order the screen menu lists them: by
/// heading, the FM chips and the 6581 with their own, the square-wave
/// chips sharing theirs, and a few kept for the one chip that can play
/// them.
List<ChipPreset> chipPresets(AppLocalizations l10n, ChipModel model) {
  final all = model.isSid
      ? _sidPresets(l10n)
      : (model.isFm ? _fmPresets(l10n) : _psgPresets(l10n));
  // Heading by heading; within one, the order written below.
  return [
    for (final category in ChipPresetCategory.values)
      for (final p in all)
        if (p.category == category && (p.only == null || p.only == model)) p,
  ];
}

/// The preset [id] among [model]'s, or null when the chip does not list
/// it (a preset of another chip, or of the other family).
ChipPreset? chipPresetById(AppLocalizations l10n, ChipModel model, String? id) {
  for (final p in chipPresets(l10n, model)) {
    if (p.id == id) return p;
  }
  return null;
}

// Envelopes, 16 frames of 0-15 (a frame is a 60th of a second): the last
// step holds while the key stays down.

/// Struck, then a held body: a lead that speaks at once.
const List<int> _kStruck = [15, 15, 14, 14, 13, 13, 12, 12, 12, 12, 12, 12, 12, 12, 12, 12];

/// A fast fall to a quiet body: a plucked bass.
const List<int> _kPluck = [15, 13, 11, 9, 8, 7, 6, 5, 5, 4, 4, 3, 3, 3, 3, 3];

/// A struck bar dying away: a chime, a toy piano.
const List<int> _kRing = [15, 12, 10, 9, 8, 7, 6, 5, 5, 4, 4, 3, 3, 2, 2, 1];

/// Up and down again, repeated while held: a tremolo.
const List<int> _kWobble = [15, 13, 11, 9, 8, 9, 11, 13, 15, 13, 11, 9, 8, 9, 11, 13];

/// A short blip that falls silent: a jump, a coin.
const List<int> _kBlip = [15, 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 0];

/// A loud burst that fades to a low rumble: an explosion.
const List<int> _kBlast = [15, 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1];

/// The square-wave chips' presets.
List<ChipPreset> _psgPresets(AppLocalizations l10n) => [
      // ── Leads ──
      ChipPreset(
        id: 'lead',
        name: l10n.chipPresetLead,
        category: ChipPresetCategory.lead,
        role: ChipRole.tone,
        vibrato: 30,
      ),
      ChipPreset(
        id: 'lead_thin',
        name: l10n.chipPresetThinLead,
        category: ChipPresetCategory.lead,
        role: ChipRole.tone,
        duty: 0,
        steps: _kStruck,
        vibrato: 25,
      ),
      ChipPreset(
        id: 'lead_soft',
        name: l10n.chipPresetSoftLead,
        category: ChipPresetCategory.lead,
        role: ChipRole.tone,
        duty: 2,
        envelope: 3,
        vibrato: 35,
      ),
      ChipPreset(
        id: 'lead_glide',
        name: l10n.chipPresetGlideLead,
        category: ChipPresetCategory.lead,
        role: ChipRole.tone,
        steps: _kStruck,
        glide: 45,
        vibrato: 20,
      ),
      ChipPreset(
        id: 'echo',
        name: l10n.chipPresetEcho,
        category: ChipPresetCategory.lead,
        role: ChipRole.tone,
        duty: 2,
        envelope: 2,
        vibrato: 15,
      ),
      ChipPreset(
        id: 'flute',
        name: l10n.chipPresetFlute,
        category: ChipPresetCategory.lead,
        role: ChipRole.wave,
        only: ChipModel.lr35902,
        envelope: 3,
        wave: 0,
        vibrato: 30,
      ),
      // ── Basses ──
      ChipPreset(
        id: 'bass',
        name: l10n.chipPresetBass,
        category: ChipPresetCategory.bass,
        role: ChipRole.bass,
        duty: 2,
        envelope: 0,
        glide: 20,
      ),
      ChipPreset(
        id: 'bass_pulse',
        name: l10n.chipPresetPulseBass,
        category: ChipPresetCategory.bass,
        role: ChipRole.tone,
        duty: 2,
        steps: _kStruck,
      ),
      ChipPreset(
        id: 'bass_pluck',
        name: l10n.chipPresetPluckBass,
        category: ChipPresetCategory.bass,
        role: ChipRole.tone,
        duty: 0,
        steps: _kPluck,
      ),
      ChipPreset(
        id: 'bass_buzz',
        name: l10n.chipPresetBuzzBass,
        category: ChipPresetCategory.bass,
        role: ChipRole.tone,
        only: ChipModel.ay8910,
        envelope: 0,
        ayShape: 2,
      ),
      // ── Keys ──
      ChipPreset(
        id: 'chord',
        name: l10n.chipPresetChord,
        category: ChipPresetCategory.keys,
        role: ChipRole.tone,
        duty: 0,
        arp: true,
      ),
      ChipPreset(
        id: 'chord_minor',
        name: l10n.chipPresetMinorChord,
        category: ChipPresetCategory.keys,
        role: ChipRole.tone,
        duty: 0,
        arp: true,
        chord: 1,
      ),
      ChipPreset(
        id: 'chord_held',
        name: l10n.chipPresetHeldChord,
        category: ChipPresetCategory.keys,
        role: ChipRole.tone,
        arp: true,
        chord: 8,
      ),
      ChipPreset(
        id: 'chime',
        name: l10n.chipPresetChime,
        category: ChipPresetCategory.keys,
        role: ChipRole.tone,
        duty: 0,
        steps: _kRing,
        poly: true,
      ),
      ChipPreset(
        id: 'toy_piano',
        name: l10n.chipPresetToyPiano,
        category: ChipPresetCategory.keys,
        role: ChipRole.tone,
        steps: _kRing,
        poly: true,
      ),
      ChipPreset(
        id: 'organ',
        name: l10n.chipPresetOrgan,
        category: ChipPresetCategory.keys,
        role: ChipRole.wave,
        only: ChipModel.lr35902,
        envelope: 0,
        wave: 3,
        poly: true,
      ),
      // ── Pads ──
      ChipPreset(
        id: 'pad',
        name: l10n.chipPresetPad,
        category: ChipPresetCategory.pad,
        role: ChipRole.tone,
        duty: 2,
        envelope: 3,
        vibrato: 15,
        poly: true,
      ),
      ChipPreset(
        id: 'pad_tremolo',
        name: l10n.chipPresetTremoloPad,
        category: ChipPresetCategory.pad,
        role: ChipRole.tone,
        steps: _kWobble,
        loop: true,
        poly: true,
      ),
      // ── Effects ──
      ChipPreset(
        id: 'laser',
        name: l10n.chipPresetLaser,
        category: ChipPresetCategory.fx,
        role: ChipRole.tone,
        duty: 0,
        sweep: -80,
      ),
      ChipPreset(
        id: 'jump',
        name: l10n.chipPresetJump,
        category: ChipPresetCategory.fx,
        role: ChipRole.tone,
        duty: 2,
        steps: _kBlip,
        sweep: 55,
      ),
      ChipPreset(
        id: 'coin',
        name: l10n.chipPresetCoin,
        category: ChipPresetCategory.fx,
        role: ChipRole.tone,
        steps: _kBlip,
        arp: true,
        chord: 7,
      ),
      ChipPreset(
        id: 'siren',
        name: l10n.chipPresetSiren,
        category: ChipPresetCategory.fx,
        role: ChipRole.tone,
        duty: 2,
        envelope: 0,
        vibrato: 100,
      ),
      ChipPreset(
        id: 'blast',
        name: l10n.chipPresetBlast,
        category: ChipPresetCategory.fx,
        role: ChipRole.noise,
        steps: _kBlast,
        sweep: -30,
      ),
      // ── Drums ──
      ChipPreset(
        id: 'drums',
        name: l10n.chipPresetDrums,
        category: ChipPresetCategory.drums,
        role: ChipRole.kit,
      ),
    ];

/// The FM chips' presets. Operators: ratio (0 = half), level, attack,
/// decay, sustain, release. The first operator is the main modulator and
/// the fourth the main carrier, the pair the YM3812 keeps.
List<ChipPreset> _fmPresets(AppLocalizations l10n) => [
      // ── Leads ──
      ChipPreset(
        id: 'fm_lead_square',
        name: l10n.chipPresetSquareLead,
        category: ChipPresetCategory.lead,
        role: ChipRole.fm,
        vibrato: 25,
        // Operator 1 feeds back on itself into a buzzy, square-ish wave;
        // the second stack adds a detuned octave for width.
        fm: const ChipFmPatch(alg: 4, link: 0, bright: 0.5, bite: 0.7, waves: (2, 0), ops: [
          ChipFmOp(1, 0.6, 0, 0.5, 0.85, 0.25),
          ChipFmOp(1, 0.85, 0, 0.5, 0.85, 0.25, detune: 1),
          ChipFmOp(2, 0.4, 0, 0.5, 0.8, 0.25),
          ChipFmOp(1, 1, 0, 0.5, 0.85, 0.25, detune: -1),
        ]),
      ),
      ChipPreset(
        id: 'fm_lead_bright',
        name: l10n.chipPresetBrightLead,
        category: ChipPresetCategory.lead,
        role: ChipRole.fm,
        vibrato: 20,
        // The modulators start loud and settle: each note opens bright,
        // then mellows.
        fm: const ChipFmPatch(alg: 4, link: 0, bright: 0.6, bite: 0.35, waves: (0, 1), ops: [
          ChipFmOp(1, 0.75, 0, 0.35, 0.45, 0.25, keys: 1),
          ChipFmOp(1, 0.8, 0, 0.5, 0.85, 0.25, detune: 2),
          ChipFmOp(3, 0.55, 0, 0.4, 0.5, 0.25, keys: 1),
          ChipFmOp(1, 1, 0, 0.5, 0.85, 0.25, detune: -2),
        ]),
      ),
      ChipPreset(
        id: 'fm_guitar',
        name: l10n.chipPresetGuitar,
        category: ChipPresetCategory.lead,
        role: ChipRole.fm,
        vibrato: 10,
        // A chain of three modulators with strong feedback drives the
        // carrier into a grinding, overdriven tone that fades like a string.
        fm: const ChipFmPatch(alg: 0, link: 0, bright: 0.6, bite: 0.85, waves: (1, 1), ops: [
          ChipFmOp(1, 0.65, 0, 0.6, 0.8, 0.3),
          ChipFmOp(1, 0.6, 0, 0.6, 0.8, 0.3),
          ChipFmOp(2, 0.5, 0, 0.6, 0.75, 0.3),
          ChipFmOp(1, 1, 0, 0.7, 0.7, 0.3, fade: 0.25, keys: 1),
        ], opl: ChipFmPatch(alg: 0, link: 0, bright: 0.6, bite: 0.8, waves: (1, 0), ops: [
          ChipFmOp(1, 0.7, 0, 0.6, 0.8, 0.3),
          ChipFmOp(1, 1, 0, 0.7, 0.7, 0.3),
        ])),
      ),
      ChipPreset(
        id: 'fm_flute',
        name: l10n.chipPresetFlute,
        category: ChipPresetCategory.lead,
        role: ChipRole.fm,
        vibrato: 35,
        // Almost pure sines, a soft attack and a breath of brightness.
        fm: const ChipFmPatch(alg: 4, link: 0, bright: 0.3, bite: 0.15, ops: [
          ChipFmOp(1, 0.3, 0.35, 0.5, 0.8, 0.3),
          ChipFmOp(2, 0.35, 0.35, 0.5, 0.9, 0.3),
          ChipFmOp(2, 0.2, 0.35, 0.5, 0.8, 0.3),
          ChipFmOp(1, 1, 0.35, 0.5, 0.9, 0.3),
        ]),
      ),
      // ── Basses ──
      ChipPreset(
        id: 'fm_bass',
        name: l10n.chipPresetBass,
        category: ChipPresetCategory.bass,
        role: ChipRole.fm,
        fm: const ChipFmPatch(alg: 3, link: 0, bright: 0.6, bite: 0.45, ops: [
          ChipFmOp(1, 0.7, 0, 0.45, 0.3, 0.25, fade: 0.3),
          ChipFmOp(2, 0.45, 0, 0.3, 0.2, 0.25),
          ChipFmOp(1, 0.35, 0, 0.6, 0.5, 0.25),
          ChipFmOp(1, 1, 0, 0.5, 0.6, 0.25, fade: 0.45),
        ]),
      ),
      ChipPreset(
        id: 'fm_slap',
        name: l10n.chipPresetSlapBass,
        category: ChipPresetCategory.bass,
        role: ChipRole.fm,
        // Modulators that die at once give the pop of the thumb; the
        // carriers fade like a string.
        fm: const ChipFmPatch(alg: 4, link: 0, bright: 0.6, bite: 0.4, ops: [
          ChipFmOp(1, 0.8, 0, 0.3, 0, 0.2, keys: 1),
          ChipFmOp(1, 0.8, 0, 0.55, 0.4, 0.2, fade: 0.4),
          ChipFmOp(3, 0.7, 0, 0.2, 0, 0.2),
          ChipFmOp(1, 1, 0, 0.5, 0.3, 0.2, fade: 0.45, keys: 1),
        ]),
      ),
      ChipPreset(
        id: 'fm_synth_bass',
        name: l10n.chipPresetSynthBass,
        category: ChipPresetCategory.bass,
        role: ChipRole.fm,
        glide: 15,
        // Feedback for a sawtooth bite, and a sub-octave underneath.
        fm: const ChipFmPatch(alg: 4, link: 0, bright: 0.55, bite: 0.75, waves: (0, 1), ops: [
          ChipFmOp(1, 0.7, 0, 0.5, 0.6, 0.2),
          ChipFmOp(0, 0.7, 0, 0.5, 0.9, 0.2),
          ChipFmOp(1, 0.25, 0, 0.5, 0.6, 0.2),
          ChipFmOp(1, 1, 0, 0.5, 0.9, 0.2),
        ]),
      ),
      ChipPreset(
        id: 'fm_deep_bass',
        name: l10n.chipPresetDeepBass,
        category: ChipPresetCategory.bass,
        role: ChipRole.fm,
        // Round and low: barely any modulation.
        fm: const ChipFmPatch(alg: 4, link: 0, bright: 0.35, bite: 0.1, ops: [
          ChipFmOp(1, 0.35, 0, 0.4, 0.4, 0.2),
          ChipFmOp(0, 0.6, 0, 0.5, 0.9, 0.2),
          ChipFmOp(1, 0.2, 0, 0.5, 0.6, 0.2),
          ChipFmOp(1, 1, 0, 0.5, 0.9, 0.2),
        ]),
      ),
      // ── Keys ──
      ChipPreset(
        id: 'fm_epiano',
        name: l10n.chipPresetEPiano,
        category: ChipPresetCategory.keys,
        role: ChipRole.fm,
        poly: true,
        fm: const ChipFmPatch(alg: 4, link: 0, bright: 0.45, bite: 0.1, ops: [
          ChipFmOp(14, 0.35, 0, 0.35, 0, 0.4),
          ChipFmOp(1, 1, 0, 0.55, 0.35, 0.45, detune: 1, fade: 0.35, keys: 1),
          ChipFmOp(1, 0.55, 0, 0.3, 0.2, 0.4, detune: -1),
          ChipFmOp(1, 0.9, 0, 0.55, 0.35, 0.45, detune: -1, fade: 0.35, keys: 1),
        ], opl: ChipFmPatch(alg: 0, link: 0, bright: 0.45, bite: 0.1, ops: [
          ChipFmOp(1, 0.55, 0, 0.4, 0.2, 0.4, keys: 1),
          ChipFmOp(1, 1, 0, 0.6, 0.4, 0.45),
        ])),
      ),
      ChipPreset(
        id: 'fm_piano',
        name: l10n.chipPresetPiano,
        category: ChipPresetCategory.keys,
        role: ChipRole.fm,
        poly: true,
        // A hammer of bright modulation that fades fast, over two
        // detuned strings.
        fm: const ChipFmPatch(alg: 4, link: 0, bright: 0.55, bite: 0.2, ops: [
          ChipFmOp(1, 0.65, 0, 0.45, 0.1, 0.35, keys: 2),
          ChipFmOp(2, 0.6, 0, 0.5, 0.2, 0.4, detune: 1, fade: 0.45),
          ChipFmOp(3, 0.45, 0, 0.4, 0, 0.35, keys: 2),
          ChipFmOp(1, 1, 0, 0.6, 0.3, 0.4, detune: -1, fade: 0.4, keys: 1),
        ]),
      ),
      ChipPreset(
        id: 'fm_marimba',
        name: l10n.chipPresetMarimba,
        category: ChipPresetCategory.keys,
        role: ChipRole.fm,
        poly: true,
        // A wooden knock: a high modulator gone in a flash, over a short
        // ring.
        fm: const ChipFmPatch(alg: 4, link: 0, bright: 0.5, bite: 0, ops: [
          ChipFmOp(4, 0.55, 0, 0.25, 0, 0.3),
          ChipFmOp(4, 0.35, 0, 0.3, 0, 0.3),
          ChipFmOp(10, 0.35, 0, 0.15, 0, 0.3),
          ChipFmOp(1, 1, 0, 0.45, 0, 0.4, keys: 2),
        ], opl: ChipFmPatch(alg: 0, link: 0, bright: 0.5, bite: 0, ops: [
          ChipFmOp(4, 0.6, 0, 0.25, 0, 0.3),
          ChipFmOp(1, 1, 0, 0.5, 0, 0.4),
        ])),
      ),
      ChipPreset(
        id: 'fm_vibes',
        name: l10n.chipPresetVibraphone,
        category: ChipPresetCategory.keys,
        role: ChipRole.fm,
        poly: true,
        // Long-ringing bars, their volume rocked by the chip's LFO.
        fm: const ChipFmPatch(alg: 4, link: 0, bright: 0.4, bite: 0, lfo: 1, trem: 0.6, ops: [
          ChipFmOp(4, 0.4, 0, 0.35, 0, 0.5),
          ChipFmOp(1, 0.6, 0, 0.75, 0, 0.6, trem: true),
          ChipFmOp(1, 0.3, 0, 0.5, 0, 0.5),
          ChipFmOp(1, 1, 0, 0.8, 0, 0.6, trem: true),
        ]),
      ),
      ChipPreset(
        id: 'fm_harpsichord',
        name: l10n.chipPresetHarpsichord,
        category: ChipPresetCategory.keys,
        role: ChipRole.fm,
        poly: true,
        // A bright, nasal pluck that fades while held.
        fm: const ChipFmPatch(alg: 4, link: 0, bright: 0.65, bite: 0.3, waves: (0, 1), ops: [
          ChipFmOp(3, 0.75, 0, 0.35, 0.2, 0.25),
          ChipFmOp(1, 0.6, 0, 0.5, 0.2, 0.25, fade: 0.5),
          ChipFmOp(5, 0.45, 0, 0.3, 0, 0.25),
          ChipFmOp(1, 1, 0, 0.5, 0.25, 0.25, fade: 0.5, keys: 1),
        ], opl: ChipFmPatch(alg: 0, link: 0, bright: 0.65, bite: 0.3, waves: (0, 1), ops: [
          ChipFmOp(3, 0.75, 0, 0.35, 0.2, 0.25),
          ChipFmOp(1, 1, 0, 0.55, 0.25, 0.25),
        ])),
      ),
      ChipPreset(
        id: 'fm_organ',
        name: l10n.chipPresetOrgan,
        category: ChipPresetCategory.keys,
        role: ChipRole.fm,
        poly: true,
        // Four drawbars: the note, its octave below and above, two octaves
        // up.
        fm: const ChipFmPatch(alg: 7, link: 1, bright: 0.2, bite: 0, waves: (0, 0), ops: [
          ChipFmOp(1, 0.9, 0, 0.5, 1, 0.15),
          ChipFmOp(0, 0.8, 0, 0.5, 1, 0.15),
          ChipFmOp(4, 0.4, 0, 0.5, 1, 0.15),
          ChipFmOp(2, 0.6, 0, 0.5, 1, 0.15),
        ]),
      ),
      ChipPreset(
        id: 'fm_bell',
        name: l10n.chipPresetBell,
        category: ChipPresetCategory.keys,
        role: ChipRole.fm,
        poly: true,
        fm: const ChipFmPatch(alg: 4, link: 0, bright: 0.7, bite: 0, ops: [
          ChipFmOp(7, 0.6, 0, 0.45, 0, 0.8),
          ChipFmOp(1, 1, 0, 0.7, 0, 0.8),
          ChipFmOp(5, 0.5, 0, 0.4, 0, 0.8),
          ChipFmOp(2, 0.6, 0, 0.6, 0, 0.8),
        ], opl: ChipFmPatch(alg: 0, link: 0, bright: 0.7, bite: 0, ops: [
          ChipFmOp(7, 0.6, 0, 0.5, 0, 0.8),
          ChipFmOp(2, 1, 0, 0.7, 0, 0.8),
        ])),
      ),
      // ── Brass ──
      ChipPreset(
        id: 'fm_brass',
        name: l10n.chipPresetBrass,
        category: ChipPresetCategory.brass,
        role: ChipRole.fm,
        vibrato: 20,
        poly: true,
        fm: const ChipFmPatch(alg: 2, link: 0, bright: 0.55, bite: 0.55, waves: (0, 1), ops: [
          ChipFmOp(1, 0.6, 0.35, 0.6, 0.8, 0.3, detune: 2),
          ChipFmOp(1, 0.5, 0.3, 0.6, 0.8, 0.3, detune: -2),
          ChipFmOp(1, 0.6, 0.3, 0.6, 0.8, 0.3, detune: 1),
          ChipFmOp(1, 1, 0.25, 0.6, 0.9, 0.35, detune: -1),
        ]),
      ),
      ChipPreset(
        id: 'fm_synth_brass',
        name: l10n.chipPresetSynthBrass,
        category: ChipPresetCategory.brass,
        role: ChipRole.fm,
        poly: true,
        // Two detuned stacks whose brightness swells in after the note.
        fm: const ChipFmPatch(alg: 4, link: 0, bright: 0.55, bite: 0.4, ops: [
          ChipFmOp(1, 0.7, 0.3, 0.5, 0.7, 0.3),
          ChipFmOp(1, 0.9, 0.1, 0.5, 0.9, 0.35, detune: 3),
          ChipFmOp(1, 0.7, 0.3, 0.5, 0.7, 0.3),
          ChipFmOp(1, 1, 0.1, 0.5, 0.9, 0.35, detune: -3),
        ]),
      ),
      ChipPreset(
        id: 'fm_orch_hit',
        name: l10n.chipPresetOrchHit,
        category: ChipPresetCategory.brass,
        role: ChipRole.fm,
        poly: true,
        // One modulator drives three carriers on the note, its octave and
        // its fifth above: a whole orchestra stabbing one chord, then gone.
        fm: const ChipFmPatch(alg: 5, link: 0, bright: 0.6, bite: 0.5, ops: [
          ChipFmOp(1, 0.7, 0, 0.4, 0.3, 0.3),
          ChipFmOp(2, 0.8, 0, 0.45, 0, 0.3, detune: 2),
          ChipFmOp(3, 0.6, 0, 0.4, 0, 0.3, detune: -2),
          ChipFmOp(1, 1, 0, 0.5, 0, 0.35),
        ]),
      ),
      // ── Pads ──
      ChipPreset(
        id: 'fm_pad',
        name: l10n.chipPresetPad,
        category: ChipPresetCategory.pad,
        role: ChipRole.fm,
        vibrato: 15,
        poly: true,
        // Slow swells on widely detuned carriers.
        fm: const ChipFmPatch(alg: 4, link: 0, bright: 0.35, bite: 0.15, ops: [
          ChipFmOp(1, 0.45, 0.5, 0.5, 0.8, 0.5),
          ChipFmOp(1, 0.8, 0.55, 0.5, 0.9, 0.55, detune: 3),
          ChipFmOp(2, 0.3, 0.5, 0.5, 0.8, 0.5),
          ChipFmOp(1, 1, 0.55, 0.5, 0.9, 0.55, detune: -3),
        ]),
      ),
      ChipPreset(
        id: 'fm_strings',
        name: l10n.chipPresetStrings,
        category: ChipPresetCategory.pad,
        role: ChipRole.fm,
        vibrato: 25,
        poly: true,
        // A bowed attack and a sawtooth-ish body from mild feedback.
        fm: const ChipFmPatch(alg: 4, link: 0, bright: 0.45, bite: 0.45, ops: [
          ChipFmOp(1, 0.55, 0.45, 0.5, 0.8, 0.45),
          ChipFmOp(1, 0.85, 0.45, 0.5, 0.9, 0.45, detune: 1),
          ChipFmOp(1, 0.5, 0.45, 0.5, 0.8, 0.45),
          ChipFmOp(1, 1, 0.5, 0.5, 0.9, 0.45, detune: -1),
        ]),
      ),
      // ── Effects ──
      ChipPreset(
        id: 'fm_metal',
        name: l10n.chipPresetMetal,
        category: ChipPresetCategory.fx,
        role: ChipRole.fm,
        poly: true,
        // Out-of-tune ratios ring like struck metal, and the LFO at its
        // top speed makes them buzz.
        fm: const ChipFmPatch(alg: 4, link: 0, bright: 0.75, bite: 0.3, lfo: 7, trem: 0.8, ops: [
          ChipFmOp(7, 0.7, 0, 0.5, 0, 0.5),
          ChipFmOp(1, 0.8, 0, 0.6, 0, 0.5, trem: true),
          ChipFmOp(11, 0.6, 0, 0.45, 0, 0.5),
          ChipFmOp(3, 1, 0, 0.6, 0, 0.5, trem: true),
        ]),
      ),
      // ── Drums ──
      ChipPreset(
        id: 'drums',
        name: l10n.chipPresetDrums,
        category: ChipPresetCategory.drums,
        role: ChipRole.kit,
      ),
    ];

/// The 6581's presets. ADSR in the chip's steps: attack 0 is 2 ms, 4 is
/// 38 ms, 9 is 250 ms; decay and release 3 is 72 ms, 7 is 240 ms, 9 is
/// 750 ms, 11 is 2.4 s.
List<ChipPreset> _sidPresets(AppLocalizations l10n) => [
      // ── Leads ──
      ChipPreset(
        id: 'sid_lead',
        name: l10n.chipPresetLead,
        category: ChipPresetCategory.lead,
        role: ChipRole.sid,
        vibrato: 30,
        // The chip's signature lead: a pulse whose width swings.
        sid: const ChipSidPatch(pulse: true, pw: 0.4, pwmDepth: 0.5, pwmRate: 0.35, adsr: (0, 8, 11, 7)),
      ),
      ChipPreset(
        id: 'sid_lead_sync',
        name: l10n.chipPresetSyncLead,
        category: ChipPresetCategory.lead,
        role: ChipRole.sid,
        vibrato: 20,
        // A saw restarted by the note: biting, vocal.
        sid: const ChipSidPatch(saw: true, sync: true, semis: 19, adsr: (1, 9, 10, 8), lowPass: true, cutoff: 0.85),
      ),
      ChipPreset(
        id: 'sid_lead_soft',
        name: l10n.chipPresetSoftLead,
        category: ChipPresetCategory.lead,
        role: ChipRole.sid,
        vibrato: 35,
        sid: const ChipSidPatch(tri: true, adsr: (3, 9, 12, 8)),
      ),
      ChipPreset(
        id: 'sid_lead_glide',
        name: l10n.chipPresetGlideLead,
        category: ChipPresetCategory.lead,
        role: ChipRole.sid,
        glide: 45,
        vibrato: 20,
        sid: const ChipSidPatch(pulse: true, pw: 0.3, pwmDepth: 0.3, pwmRate: 0.3, adsr: (0, 8, 12, 6)),
      ),
      // ── Basses ──
      ChipPreset(
        id: 'sid_bass',
        name: l10n.chipPresetBass,
        category: ChipPresetCategory.bass,
        role: ChipRole.sid,
        glide: 15,
        // A saw whose filter opens on each note and closes behind it.
        sid: const ChipSidPatch(saw: true, adsr: (0, 6, 5, 4), lowPass: true, cutoff: 0.3, resonance: 0.6, filterEnv: 0.5),
      ),
      ChipPreset(
        id: 'sid_bass_pulse',
        name: l10n.chipPresetPulseBass,
        category: ChipPresetCategory.bass,
        role: ChipRole.sid,
        sid: const ChipSidPatch(pulse: true, pw: 0.25, adsr: (0, 5, 9, 3), lowPass: true, cutoff: 0.45, resonance: 0.2, filterEnv: 0.2),
      ),
      ChipPreset(
        id: 'sid_bass_pluck',
        name: l10n.chipPresetPluckBass,
        category: ChipPresetCategory.bass,
        role: ChipRole.sid,
        sid: const ChipSidPatch(saw: true, adsr: (0, 5, 0, 3), lowPass: true, cutoff: 0.25, resonance: 0.4, filterEnv: 0.6),
      ),
      ChipPreset(
        id: 'sid_bass_reso',
        name: l10n.chipPresetResoBass,
        category: ChipPresetCategory.bass,
        role: ChipRole.sid,
        glide: 25,
        // Resonance near the top: the filter sings as it closes.
        sid: const ChipSidPatch(saw: true, adsr: (0, 7, 2, 4), lowPass: true, cutoff: 0.15, resonance: 0.9, filterEnv: 0.7),
      ),
      // ── Keys ──
      ChipPreset(
        id: 'sid_chord',
        name: l10n.chipPresetChord,
        category: ChipPresetCategory.keys,
        role: ChipRole.sid,
        arp: true,
        sid: const ChipSidPatch(pulse: true, pw: 0.3, pwmDepth: 0.4, pwmRate: 0.5, adsr: (0, 7, 9, 5)),
      ),
      ChipPreset(
        id: 'sid_chord_minor',
        name: l10n.chipPresetMinorChord,
        category: ChipPresetCategory.keys,
        role: ChipRole.sid,
        arp: true,
        chord: 1,
        sid: const ChipSidPatch(pulse: true, pw: 0.3, pwmDepth: 0.4, pwmRate: 0.5, adsr: (0, 7, 9, 5)),
      ),
      ChipPreset(
        id: 'sid_bell',
        name: l10n.chipPresetBell,
        category: ChipPresetCategory.keys,
        role: ChipRole.sid,
        poly: true,
        // A triangle ring-modulated off the note's harmonics: struck metal.
        sid: const ChipSidPatch(tri: true, ring: true, semis: 17, adsr: (0, 11, 0, 11)),
      ),
      ChipPreset(
        id: 'sid_organ',
        name: l10n.chipPresetOrgan,
        category: ChipPresetCategory.keys,
        role: ChipRole.sid,
        poly: true,
        sid: const ChipSidPatch(pulse: true, adsr: (0, 0, 15, 3), lowPass: true, cutoff: 0.55, resonance: 0.1),
      ),
      // ── Brass ──
      ChipPreset(
        id: 'sid_brass',
        name: l10n.chipPresetBrass,
        category: ChipPresetCategory.brass,
        role: ChipRole.sid,
        poly: true,
        vibrato: 15,
        // The filter opens with a slow attack: a blown note.
        sid: const ChipSidPatch(saw: true, adsr: (4, 8, 11, 6), lowPass: true, cutoff: 0.2, resonance: 0.3, filterEnv: 0.55),
      ),
      // ── Pads ──
      ChipPreset(
        id: 'sid_pad',
        name: l10n.chipPresetFilteredPad,
        category: ChipPresetCategory.pad,
        role: ChipRole.sid,
        poly: true,
        vibrato: 20,
        sid: const ChipSidPatch(saw: true, adsr: (9, 10, 12, 11), lowPass: true, cutoff: 0.25, resonance: 0.75, filterEnv: 0.4),
      ),
      ChipPreset(
        id: 'sid_pad_pwm',
        name: l10n.chipPresetPwmPad,
        category: ChipPresetCategory.pad,
        role: ChipRole.sid,
        poly: true,
        sid: const ChipSidPatch(pulse: true, pwmDepth: 0.7, pwmRate: 0.25, adsr: (8, 9, 13, 10), lowPass: true, cutoff: 0.55, resonance: 0.2),
      ),
      // ── Effects ──
      ChipPreset(
        id: 'sid_laser',
        name: l10n.chipPresetLaser,
        category: ChipPresetCategory.fx,
        role: ChipRole.sid,
        sweep: -80,
        sid: const ChipSidPatch(pulse: true, adsr: (0, 6, 0, 6)),
      ),
      ChipPreset(
        id: 'sid_jump',
        name: l10n.chipPresetJump,
        category: ChipPresetCategory.fx,
        role: ChipRole.sid,
        sweep: 60,
        sid: const ChipSidPatch(tri: true, adsr: (0, 8, 0, 7)),
      ),
      ChipPreset(
        id: 'sid_wind',
        name: l10n.chipPresetWind,
        category: ChipPresetCategory.fx,
        role: ChipRole.sid,
        poly: true,
        // Noise through a ringing low pass that the envelope opens: a howl.
        sid: const ChipSidPatch(noise: true, adsr: (6, 10, 11, 10), lowPass: true, cutoff: 0.45, resonance: 0.7, filterEnv: 0.3),
      ),
      ChipPreset(
        id: 'sid_blast',
        name: l10n.chipPresetBlast,
        category: ChipPresetCategory.fx,
        role: ChipRole.sid,
        sid: const ChipSidPatch(noise: true, adsr: (0, 9, 0, 9), lowPass: true, cutoff: 0.7, filterEnv: -0.6),
      ),
      // ── Drums ──
      ChipPreset(
        id: 'drums',
        name: l10n.chipPresetDrums,
        category: ChipPresetCategory.drums,
        role: ChipRole.kit,
      ),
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
      ChipChannel.voice => l10n.chipChVoice,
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
      ChipChannel.voice => l10n.chipChVoiceCaption,
    };

/// The line under a chip's part number on its cartridge.
String chipSubtitle(AppLocalizations l10n, ChipModel model) => switch (model) {
      ChipModel.nes2a03 => l10n.chipSub2a03,
      ChipModel.lr35902 => l10n.chipSubLr35902,
      ChipModel.sn76489 => l10n.chipSubSn76489,
      ChipModel.ay8910 => l10n.chipSubAy8910,
      ChipModel.ym2612 => l10n.chipSubYm2612,
      ChipModel.ym3812 => l10n.chipSubYm3812,
      ChipModel.sid6581 => l10n.chipSub6581,
    };

/// What a chip sounds like, under the cartridges.
String chipCaption(AppLocalizations l10n, ChipModel model) => switch (model) {
      ChipModel.nes2a03 => l10n.chipCaption2a03,
      ChipModel.lr35902 => l10n.chipCaptionLr35902,
      ChipModel.sn76489 => l10n.chipCaptionSn76489,
      ChipModel.ay8910 => l10n.chipCaptionAy8910,
      ChipModel.ym2612 => l10n.chipCaptionYm2612,
      ChipModel.ym3812 => l10n.chipCaptionYm3812,
      ChipModel.sid6581 => l10n.chipCaption6581,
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
