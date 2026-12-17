/// What the Chip module knows about the sound chips it plays: which channels
/// each one has, its colour on the panel, and the arpeggio chords.
///
/// Mirrors native_audio/gf_chip.h (gf_chip_model, gf_chip_channel and
/// gf_chip_has_channel) and the chord table of gfpa_chip.cpp. The indices
/// are the values of the `chip`, `channel` and `arp_chord` parameters of
/// assets/plugins/chip.gfpd, so they must not be reordered.
library;

import 'dart:ui' show Color;

/// The four chips, in the order of the `chip` parameter.
enum ChipModel {
  /// Two pulses, a stepped triangle and a noise: 8-bit home consoles.
  nes2a03('2A03', Color(0xFFFF6B5B)),

  /// Like the 2A03, with a wave drawn by the player instead of the
  /// triangle: handheld consoles.
  lr35902('LR35902', Color(0xFF8FD14F)),

  /// Three pure squares and a noise, volume in 2 dB steps.
  sn76489('SN76489', Color(0xFF4EA3FF)),

  /// Three squares, a noise, and a hardware envelope that makes basses
  /// buzz: European home computers.
  ay8910('AY-3-8910', Color(0xFFFFC53D));

  const ChipModel(this.label, this.color);

  /// The chip's part number, shown as is in every language.
  final String label;

  /// The chip's colour on the panel: its cartridge, the scope, the
  /// selected controls.
  final Color color;

  /// The model at [index] (the `chip` parameter), the 2A03 when out of
  /// range.
  static ChipModel at(int index) =>
      index >= 0 && index < values.length ? values[index] : nes2a03;

  /// This chip's channels, in the order the panel lists them.
  List<ChipChannel> get channels => switch (this) {
        nes2a03 => const [
            ChipChannel.pulse,
            ChipChannel.triangle,
            ChipChannel.noise,
            ChipChannel.kit,
          ],
        lr35902 => const [
            ChipChannel.pulse,
            ChipChannel.wave,
            ChipChannel.noise,
            ChipChannel.kit,
          ],
        sn76489 => const [
            ChipChannel.square,
            ChipChannel.noise,
            ChipChannel.kit,
          ],
        ay8910 => const [
            ChipChannel.square,
            ChipChannel.toneNoise,
            ChipChannel.noise,
            ChipChannel.kit,
          ],
      };

  /// Whether this chip has [channel] (gf_chip_has_channel).
  bool has(ChipChannel channel) => channels.contains(channel);

  /// The channel this chip plays for [channel]: itself when the chip has
  /// it, else the one playing the same part (a bass stays a bass, a melody
  /// a melody), else the chip's first.
  ChipChannel closest(ChipChannel channel) {
    if (has(channel)) return channel;
    for (final c in channel.standIns) {
      if (has(c)) return c;
    }
    return channels.first;
  }
}

/// A channel of a chip, in the order of the `channel` parameter.
enum ChipChannel {
  /// 2A03 and LR35902: four duty cycles.
  pulse,

  /// SN76489 and AY-3-8910: a 50 % square.
  square,

  /// 2A03: the stepped triangle, the consoles' bass.
  triangle,

  /// LR35902: 32 points drawn by the player.
  wave,

  /// Every chip: the noise, its pitch picked by the key.
  noise,

  /// AY-3-8910: a square and the noise on one channel.
  toneNoise,

  /// Every chip: General MIDI drums made of the chip's channels.
  kit;

  /// The channel at [index] (the `channel` parameter), pulse when out of
  /// range.
  static ChipChannel at(int index) =>
      index >= 0 && index < values.length ? values[index] : pulse;

  /// The channels that play the same part on a chip that lacks this one,
  /// best first.
  List<ChipChannel> get standIns => switch (this) {
        pulse => const [square],
        square => const [pulse],
        triangle => const [wave, square],
        wave => const [triangle, square],
        toneNoise => const [square, pulse],
        noise || kit => const [],
      };

  /// Whether this channel plays tones, with a pitch (not the noise or the
  /// kit).
  bool get isTonal => this != noise && this != kit;
}

/// The arpeggio chords in semitones above the played note, in the order of
/// the `arp_chord` parameter. The last one is empty: the notes held on the
/// keyboard make the chord.
const List<List<int>> kChipArpChords = [
  [0, 4, 7],
  [0, 3, 7],
  [0, 3, 6],
  [0, 4, 7, 11],
  [0, 3, 7, 10],
  [0, 4, 7, 10],
  [0, 12],
  [0, 7],
  [],
];

/// Index of the held-notes chord in [kChipArpChords].
const int kChipArpHeldChord = 8;
