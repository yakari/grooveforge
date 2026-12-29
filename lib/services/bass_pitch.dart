import '../models/chord_symbol.dart';

/// Music theory the bass styles share: where the bass sits, which notes of
/// a chord it may play, and the scale a chord implies for passing notes.
class BassPitch {
  BassPitch._();

  /// Lowest note the bass plays: E1, a bass guitar's open low string.
  static const int lowestNote = 28;

  /// Highest note the bass plays: G4, so the third register stays a bass.
  static const int highestNote = 67;

  /// The middle of register [octave]: G1, G2 or G3. Lines are kept near it.
  static int center(int octave) => 12 * (octave + 1) + 7;

  /// The pitch class the bass plays for [chord]: its slash bass when it has
  /// one (C/G plays G), otherwise its root.
  static int bassPc(ChordSymbol chord) =>
      chord.bassPitchClass ?? chord.rootPitchClass;

  /// The fifth of [chord], in semitones above its root: flat on a
  /// diminished chord, sharp on an augmented one.
  static int fifth(ChordSymbol chord) {
    final iv = chord.intervals;
    if (iv.contains(7)) return 7;
    if (iv.contains(6)) return 6;
    if (iv.contains(8)) return 8;
    return 7;
  }

  /// The third of [chord] in semitones (or its suspended note).
  static int third(ChordSymbol chord) {
    final iv = chord.intervals;
    for (final candidate in const [4, 3, 5, 2]) {
      if (iv.contains(candidate)) return candidate;
    }
    return fifth(chord);
  }

  /// The seventh of [chord] in semitones, or null when it has none (a
  /// sixth chord counts its sixth here, as a jazz bassist would).
  static int? seventh(ChordSymbol chord) {
    final iv = chord.intervals;
    for (final candidate in const [10, 11, 9]) {
      if (iv.contains(candidate)) return candidate;
    }
    return null;
  }

  /// The pitch classes of [chord]'s own notes.
  static Set<int> chordPcs(ChordSymbol chord) => {
        for (final i in chord.intervals) (chord.rootPitchClass + i) % 12,
        bassPc(chord),
      };

  /// The scale a bassist walks through over [chord], as pitch classes:
  /// major over a major chord, mixolydian over a dominant seventh, dorian
  /// over a minor seventh, aeolian over a bare minor triad, locrian over a
  /// half-diminished one, and so on. The
  /// chord's own notes (an added ninth, an altered fifth) always belong.
  static Set<int> scalePcs(ChordSymbol chord) {
    const ionian = [0, 2, 4, 5, 7, 9, 11];
    const mixolydian = [0, 2, 4, 5, 7, 9, 10];
    const dorian = [0, 2, 3, 5, 7, 9, 10];
    const aeolian = [0, 2, 3, 5, 7, 8, 10];
    const melodicMinor = [0, 2, 3, 5, 7, 9, 11];
    const locrian = [0, 1, 3, 5, 6, 8, 10];
    const halfWhole = [0, 2, 3, 5, 6, 8, 9, 11];
    const wholeTone = [0, 2, 4, 6, 8, 10];
    final scale = switch (chord.triad) {
      ChordTriad.major => chord.seventh == ChordSeventh.minor
          ? mixolydian
          : ionian,
      ChordTriad.minor => switch (chord.seventh) {
          ChordSeventh.major => melodicMinor,
          // A bare minor triad is more often a vi than a ii (Am in C):
          // aeolian, whose flat sixth keeps a pop line from sounding jazzy.
          ChordSeventh.none => aeolian,
          _ => dorian,
        },
      ChordTriad.diminished => chord.seventh == ChordSeventh.diminished
          ? halfWhole
          : locrian,
      ChordTriad.augmented => wholeTone,
      ChordTriad.suspendedSecond ||
      ChordTriad.suspendedFourth =>
        mixolydian,
      ChordTriad.power => ionian,
    };
    return {
      for (final i in _altered(scale, chord.intervals))
        (chord.rootPitchClass + i) % 12,
      ...chordPcs(chord),
    };
  }

  /// [scale] bent to the chord's own alterations, so a passing note never
  /// clashes with a chord note a half step away: a half-diminished chord
  /// (Am7b5) walks the locrian mode; otherwise a flat or sharp fifth
  /// replaces the natural fifth, and a flat ninth the natural second.
  static List<int> _altered(List<int> scale, Set<int> intervals) {
    final iv = {for (final i in intervals) i % 12};
    // A minor chord with a flat fifth is half-diminished: it walks the
    // locrian mode, whose second and sixth are flat too.
    if (iv.contains(3) && iv.contains(6) && !iv.contains(7)) {
      return const [0, 1, 3, 5, 6, 8, 10];
    }
    final out = [...scale];
    // Replaces the scale note [from] by [to] (or just drops it when [to] is
    // already in the scale).
    void swap(int from, int to) {
      final k = out.indexOf(from);
      if (k < 0) return;
      if (out.contains(to)) {
        out.removeAt(k);
      } else {
        out[k] = to;
      }
    }

    // The fifth: flat or sharp when the chord has it and no natural fifth.
    if (!iv.contains(7) && iv.contains(6)) swap(7, 6);
    if (!iv.contains(7) && iv.contains(8)) swap(7, 8);
    // A flat ninth (13 semitones, written b9) replaces the natural second.
    if (intervals.contains(13)) swap(2, 1);
    out.sort();
    return out;
  }

  /// [note] moved by octaves into the bass's range.
  static int inRange(int note) {
    var n = note;
    while (n < lowestNote) {
      n += 12;
    }
    while (n > highestNote) {
      n -= 12;
    }
    return n;
  }

  /// The note of pitch class [pc] nearest to [reference], kept in range.
  static int near(int pc, int reference) {
    final below = reference - ((reference - pc) % 12);
    final above = below + 12;
    final pick = (reference - below) <= (above - reference) ? below : above;
    return inRange(pick);
  }

  /// Every note of pitch class [pc] between [low] and [high] included.
  static List<int> notesOf(int pc, int low, int high) => [
        for (var n = low + ((pc - low) % 12); n <= high; n += 12) n,
      ];
}

/// A run of beats on the same chord, within a bar.
class BassSegment {
  /// Where the run starts, in beats from the start of the bar.
  final double start;

  /// How long it lasts, in beats.
  final double length;

  /// The chord of the run.
  final ChordSymbol chord;

  /// Constructs a [BassSegment].
  const BassSegment(this.start, this.length, this.chord);

  /// Where the run ends, in beats from the start of the bar.
  double get end => start + length;
}
