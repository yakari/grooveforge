import '../models/bass_generator_plugin_instance.dart';
import '../models/chord_symbol.dart';

/// One note of a bass line, within a bar.
class BassNote {
  /// Where the note starts, in beats from the start of the bar.
  final double start;

  /// How long it lasts, in beats.
  final double length;

  /// MIDI note number.
  final int note;

  /// MIDI velocity (1–127).
  final int velocity;

  /// Constructs a [BassNote].
  const BassNote(this.start, this.length, this.note, this.velocity);

  @override
  String toString() => 'BassNote($start, $length, $note, $velocity)';
}

/// A run of beats on the same chord, within a bar.
class _Segment {
  final double start;
  final double length;
  final ChordSymbol chord;

  const _Segment(this.start, this.length, this.chord);

  double get end => start + length;
}

/// Writes a bass line, one bar at a time, from the chords of that bar.
///
/// Pure: the same chords and settings always give the same notes, so it is
/// tested on its own and the engine only has to schedule what it returns.
class BassArranger {
  BassArranger._();

  /// Lowest note the bass plays: E1, a bass guitar's open low string.
  static const int lowestNote = 28;

  /// Highest note the bass plays: G4, so the third register stays a bass.
  static const int highestNote = 67;

  /// The notes of one bar.
  ///
  /// [chords] holds the chord sounding on each beat of the bar (null where
  /// nothing is written, which leaves those beats silent). [nextChord] is
  /// the chord on the next bar's downbeat, which a walking bass leads into.
  /// [barBeats] is the bar's length in beats (the length of [chords] when
  /// omitted). With [kicks] — the kick's hits, in beats from the start of
  /// the bar — the bass plays on the kick instead of its own rhythm.
  static List<BassNote> planBar({
    required List<ChordSymbol?> chords,
    required ChordSymbol? nextChord,
    required BassStyle style,
    required int octave,
    required int velocity,
    double? barBeats,
    List<double>? kicks,
  }) {
    final length = barBeats ?? chords.length.toDouble();
    final segments = _segments(chords, length);
    if (segments.isEmpty) return const [];
    final notes = kicks == null
        ? _ownRhythm(segments, nextChord, style, octave)
        : _onKicks(segments, kicks, style, octave);
    return [for (final n in notes) _accented(n, velocity)];
  }

  // ── Chords ──────────────────────────────────────────────────────────────

  /// Groups [chords] (one per beat) into runs of the same chord. Beats
  /// without a chord start no run.
  static List<_Segment> _segments(List<ChordSymbol?> chords, double barBeats) {
    final segments = <_Segment>[];
    var i = 0;
    while (i < chords.length) {
      final chord = chords[i];
      var j = i + 1;
      while (j < chords.length && chords[j]?.text == chord?.text) {
        j++;
      }
      if (chord != null) {
        final end = j >= chords.length ? barBeats : j.toDouble();
        segments.add(_Segment(i.toDouble(), end - i, chord));
      }
      i = j;
    }
    return segments;
  }

  /// The pitch class the bass plays for [chord]: its slash bass when it has
  /// one (C/G plays G), otherwise its root.
  static int _bassPc(ChordSymbol chord) =>
      chord.bassPitchClass ?? chord.rootPitchClass;

  /// The fifth of [chord], in semitones above its root: flat on a
  /// diminished chord, sharp on an augmented one.
  static int _fifth(ChordSymbol chord) {
    final iv = chord.intervals;
    if (iv.contains(7)) return 7;
    if (iv.contains(6)) return 6;
    if (iv.contains(8)) return 8;
    return 7;
  }

  /// The third of [chord] in semitones (or its suspended note).
  static int _third(ChordSymbol chord) {
    final iv = chord.intervals;
    for (final candidate in const [4, 3, 5, 2]) {
      if (iv.contains(candidate)) return candidate;
    }
    return _fifth(chord);
  }

  /// The chord's notes for an arpeggio, as semitones above its root:
  /// root, third, fifth, octave, and back down.
  static List<int> _arpeggio(ChordSymbol chord) {
    final third = _third(chord);
    final fifth = _fifth(chord);
    return [0, third, fifth, 12, fifth, third];
  }

  // ── Placing notes ───────────────────────────────────────────────────────

  /// The bass note of [chord] in register [octave] (2 puts C on C2, 36).
  static int _bassNote(ChordSymbol chord, int octave) =>
      _inRange(12 * (octave + 1) + _bassPc(chord));

  /// The note of pitch class [pc] nearest to [reference], kept in range.
  static int _near(int pc, int reference) {
    final below = reference - ((reference - pc) % 12);
    final above = below + 12;
    final pick = (reference - below) <= (above - reference) ? below : above;
    return _inRange(pick);
  }

  /// [note] moved by octaves into the bass's range.
  static int _inRange(int note) {
    var n = note;
    while (n < lowestNote) {
      n += 12;
    }
    while (n > highestNote) {
      n -= 12;
    }
    return n;
  }

  /// [semitones] above [chord]'s root, placed near [reference].
  static int _tone(ChordSymbol chord, int semitones, int reference) {
    if (semitones == 12) return _inRange(reference + 12);
    return _near((chord.rootPitchClass + semitones) % 12, reference);
  }

  // ── Rhythms ─────────────────────────────────────────────────────────────

  /// The style's own rhythm, segment by segment.
  static List<BassNote> _ownRhythm(
    List<_Segment> segments,
    ChordSymbol? nextChord,
    BassStyle style,
    int octave,
  ) {
    final notes = <BassNote>[];
    for (var s = 0; s < segments.length; s++) {
      final seg = segments[s];
      // What the walking bass leads into: the next chord of the bar, or
      // the next bar's first chord.
      final target = s + 1 < segments.length
          ? segments[s + 1].chord
          : nextChord;
      notes.addAll(switch (style) {
        BassStyle.root => _held(seg, octave),
        BassStyle.rootFifth => _alternating(seg, octave, step: 2, fifth: true),
        BassStyle.octaves => _alternating(seg, octave, step: 0.5, fifth: false),
        BassStyle.walking => _walking(seg, target, octave),
        BassStyle.arpeggio => _arpeggiated(seg, octave),
      });
    }
    return notes;
  }

  /// One note per chord, held until it changes.
  static List<BassNote> _held(_Segment seg, int octave) =>
      [BassNote(seg.start, _gap(seg.length), _bassNote(seg.chord, octave), 0)];

  /// Bass note, then the fifth (or the octave), every [step] beats.
  static List<BassNote> _alternating(
    _Segment seg,
    int octave, {
    required double step,
    required bool fifth,
  }) {
    final bass = _bassNote(seg.chord, octave);
    final other = fifth
        ? _tone(seg.chord, _fifth(seg.chord), bass + 5)
        : _inRange(bass + 12);
    final notes = <BassNote>[];
    var k = 0;
    for (var t = seg.start; t < seg.end - 1e-6; t += step) {
      final length = (seg.end - t) < step ? seg.end - t : step;
      notes.add(BassNote(t, _gap(length), k.isEven ? bass : other, 0));
      k++;
    }
    return notes;
  }

  /// One note per beat: the bass note, chord tones, and on the last beat a
  /// note a half step below [target]'s bass, which leads into it.
  static List<BassNote> _walking(
    _Segment seg,
    ChordSymbol? target,
    int octave,
  ) {
    final beats = seg.length.round().clamp(1, 64);
    final bass = _bassNote(seg.chord, octave);
    // Chord tones climbing from the bass note, then back down.
    final climb = [_third(seg.chord), _fifth(seg.chord), 12, _fifth(seg.chord)];
    final notes = <BassNote>[];
    var previous = bass;
    for (var b = 0; b < beats; b++) {
      final int note;
      if (b == 0) {
        note = bass;
      } else if (b == beats - 1 && target != null) {
        // The approach: a half step under where the next chord lands.
        final landing = _near(_bassPc(target), previous);
        note = _inRange(landing - 1);
      } else {
        note = _tone(seg.chord, climb[(b - 1) % climb.length], previous);
      }
      final length = b == beats - 1 ? seg.end - (seg.start + b) : 1.0;
      notes.add(BassNote(seg.start + b, _gap(length), note, 0));
      previous = note;
    }
    return notes;
  }

  /// The chord's notes up and down, in eighth notes.
  static List<BassNote> _arpeggiated(_Segment seg, int octave) {
    final bass = _bassNote(seg.chord, octave);
    final shape = _arpeggio(seg.chord);
    final notes = <BassNote>[];
    var k = 0;
    for (var t = seg.start; t < seg.end - 1e-6; t += 0.5) {
      final note = k == 0 ? bass : _tone(seg.chord, shape[k % shape.length], bass);
      notes.add(BassNote(t, _gap(0.5), note, 0));
      k++;
    }
    return notes;
  }

  /// The bass on the kick: one note per hit, held until the next hit or the
  /// chord change, the pitch following the style's pattern.
  static List<BassNote> _onKicks(
    List<_Segment> segments,
    List<double> kicks,
    BassStyle style,
    int octave,
  ) {
    final notes = <BassNote>[];
    final hits = [...kicks]..sort();
    for (final seg in segments) {
      // A kick pushed a hair ahead of the chord still belongs to it.
      final own = [
        for (final t in hits)
          if (t >= seg.start - 0.25 && t < seg.end - 0.25) t,
      ];
      final bass = _bassNote(seg.chord, octave);
      for (var k = 0; k < own.length; k++) {
        final until = k + 1 < own.length ? own[k + 1] : seg.end;
        final length = (until - own[k]).clamp(0.1, 2.0);
        notes.add(BassNote(
          own[k],
          _gap(length),
          _kickPitch(seg.chord, style, k, bass),
          0,
        ));
      }
    }
    return notes;
  }

  /// The pitch of the [k]-th kick note on [chord], following [style].
  static int _kickPitch(ChordSymbol chord, BassStyle style, int k, int bass) {
    if (k == 0) return bass;
    return switch (style) {
      BassStyle.root => bass,
      BassStyle.rootFifth =>
        k.isEven ? bass : _tone(chord, _fifth(chord), bass + 5),
      BassStyle.octaves => k.isEven ? bass : _inRange(bass + 12),
      BassStyle.walking => _tone(
          chord,
          [_fifth(chord), 12, _third(chord)][(k - 1) % 3],
          bass,
        ),
      BassStyle.arpeggio => _tone(
          chord,
          _arpeggio(chord)[k % _arpeggio(chord).length],
          bass,
        ),
    };
  }

  // ── Feel ────────────────────────────────────────────────────────────────

  /// A note slightly shorter than its slot, so repeated notes are heard as
  /// separate plucks.
  static double _gap(double length) =>
      length > 0.2 ? length - 0.05 : length * 0.8;

  /// Gives [note] its velocity: full on the beat, a little softer between
  /// beats, as a bass player leans on the beat.
  static BassNote _accented(BassNote note, int velocity) {
    final onBeat = (note.start - note.start.roundToDouble()).abs() < 0.05;
    final v = onBeat ? velocity : velocity - 12;
    return BassNote(note.start, note.length, note.note, v.clamp(1, 127));
  }
}
