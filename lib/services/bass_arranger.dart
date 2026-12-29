import 'dart:math';

import '../models/bass_generator_plugin_instance.dart';
import '../models/chord_symbol.dart';
import 'bass_arpeggio.dart';
import 'bass_pitch.dart';
import 'bass_walking.dart';

/// One note of a bass line, within a bar.
class BassNote {
  /// Where the note starts, in beats from the start of the bar.
  final double start;

  /// How long it lasts, in beats.
  final double length;

  /// MIDI note number.
  final int note;

  /// MIDI velocity (1–127). While a line is being written, 0 stands for
  /// "a normal note" and -1 for "a ghost note"; [BassArranger.planBar]
  /// turns them into velocities.
  final int velocity;

  /// Constructs a [BassNote].
  const BassNote(this.start, this.length, this.note, this.velocity);

  @override
  String toString() => 'BassNote($start, $length, $note, $velocity)';
}

/// Writes a bass line, one bar at a time, from the chords of that bar.
///
/// Pure: the same chords, settings and seed always give the same notes, so
/// it is tested on its own and the engine only has to schedule what it
/// returns. The walking bass and the arpeggios have their own writers
/// ([WalkingLine], [ArpeggioLine]); the simpler styles are here.
class BassArranger {
  BassArranger._();

  /// Lowest note the bass plays (see [BassPitch.lowestNote]).
  static const int lowestNote = BassPitch.lowestNote;

  /// Highest note the bass plays (see [BassPitch.highestNote]).
  static const int highestNote = BassPitch.highestNote;

  /// The notes of one bar.
  ///
  /// [chords] holds the chord sounding on each beat of the bar (null where
  /// nothing is written, which leaves those beats silent). [nextChord] is
  /// the chord on the next bar's downbeat, which the walking bass and the
  /// arpeggios lead into. [barBeats] is the bar's length in beats (the
  /// length of [chords] when omitted). With [kicks] — the kick's hits, in
  /// beats from the start of the bar — the bass plays on the kick instead
  /// of its own rhythm.
  ///
  /// [previousNote] is where the bar before ended, so the line goes on
  /// from there. [walkColor] is how far the walking bass strays from the
  /// chord's scale. [seed] draws the walking bass's small choices: the
  /// same seed always gives the same bar.
  static List<BassNote> planBar({
    required List<ChordSymbol?> chords,
    required ChordSymbol? nextChord,
    required BassStyle style,
    required int octave,
    required int velocity,
    double? barBeats,
    List<double>? kicks,
    BassArpPattern arpPattern = BassArpPattern.upDown,
    BassWalkColor walkColor = BassWalkColor.simple,
    int? previousNote,
    int seed = 0,
  }) {
    final length = barBeats ?? chords.length.toDouble();
    final segments = _segments(chords, length);
    if (segments.isEmpty) return const [];
    final notes = kicks != null
        ? _onKicks(segments, kicks, style, arpPattern, octave)
        : switch (style) {
            BassStyle.walking => WalkingLine.write(
                segments: segments,
                nextChord: nextChord,
                octave: octave,
                rng: Random(seed),
                color: walkColor,
                previousNote: previousNote,
              ),
            BassStyle.arpeggio => ArpeggioLine.write(
                segments: segments,
                nextChord: nextChord,
                octave: octave,
                pattern: arpPattern,
                previousNote: previousNote,
              ),
            _ => [
                for (final seg in segments) ..._simple(seg, style, octave),
              ],
          };
    return [for (final n in notes) _accented(n, velocity)];
  }

  // ── Chords ──────────────────────────────────────────────────────────────

  /// Groups [chords] (one per beat) into runs of the same chord. Beats
  /// without a chord start no run.
  static List<BassSegment> _segments(
    List<ChordSymbol?> chords,
    double barBeats,
  ) {
    final segments = <BassSegment>[];
    var i = 0;
    while (i < chords.length) {
      final chord = chords[i];
      var j = i + 1;
      while (j < chords.length && chords[j]?.text == chord?.text) {
        j++;
      }
      if (chord != null) {
        final end = j >= chords.length ? barBeats : j.toDouble();
        segments.add(BassSegment(i.toDouble(), end - i, chord));
      }
      i = j;
    }
    return segments;
  }

  /// The bass note of [chord] in register [octave] (2 puts C on C2, 36).
  static int _bassNote(ChordSymbol chord, int octave) =>
      BassPitch.inRange(12 * (octave + 1) + BassPitch.bassPc(chord));

  /// The fifth of [chord] nearest to [bass]: the fifth below when it fits,
  /// as country and folk bassists alternate.
  static int _fifthNear(ChordSymbol chord, int bass) => BassPitch.near(
        (chord.rootPitchClass + BassPitch.fifth(chord)) % 12,
        bass,
      );

  // ── Simple styles ───────────────────────────────────────────────────────

  /// Root, root and fifth, or octaves, over one run of a chord.
  static List<BassNote> _simple(BassSegment seg, BassStyle style, int octave) {
    final bass = _bassNote(seg.chord, octave);
    return switch (style) {
      BassStyle.rootFifth =>
        _alternating(seg, bass, _fifthNear(seg.chord, bass), step: 2),
      BassStyle.octaves =>
        _alternating(seg, bass, BassPitch.inRange(bass + 12), step: 0.5),
      _ => [BassNote(seg.start, _gap(seg.length), bass, 0)],
    };
  }

  /// [first] then [second], every [step] beats.
  static List<BassNote> _alternating(
    BassSegment seg,
    int first,
    int second, {
    required double step,
  }) {
    final notes = <BassNote>[];
    var k = 0;
    for (var t = seg.start; t < seg.end - 1e-6; t += step) {
      final length = (seg.end - t) < step ? seg.end - t : step;
      notes.add(BassNote(t, _gap(length), k.isEven ? first : second, 0));
      k++;
    }
    return notes;
  }

  // ── On the kick ─────────────────────────────────────────────────────────

  /// The bass on the kick: one note per hit, held until the next hit or the
  /// chord change, the pitch following the style's pattern.
  static List<BassNote> _onKicks(
    List<BassSegment> segments,
    List<double> kicks,
    BassStyle style,
    BassArpPattern pattern,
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
          _kickPitch(seg.chord, style, pattern, k, bass, octave),
          0,
        ));
      }
    }
    return notes;
  }

  /// The pitch of the [k]-th kick note on [chord], following [style].
  static int _kickPitch(
    ChordSymbol chord,
    BassStyle style,
    BassArpPattern pattern,
    int k,
    int bass,
    int octave,
  ) {
    if (k == 0) return bass;
    final root = chord.rootPitchClass;
    return switch (style) {
      BassStyle.root => bass,
      BassStyle.rootFifth => k.isEven ? bass : _fifthNear(chord, bass),
      BassStyle.octaves => k.isEven ? bass : BassPitch.inRange(bass + 12),
      BassStyle.walking => BassPitch.near(
          (root +
                  [BassPitch.fifth(chord), 0, BassPitch.third(chord)][
                      (k - 1) % 3]) %
              12,
          bass + 4,
        ),
      BassStyle.arpeggio => _kickArpeggio(chord, pattern, k, bass, octave),
    };
  }

  /// The [k]-th note of [pattern]'s shape over [chord], from [bass].
  static int _kickArpeggio(
    ChordSymbol chord,
    BassArpPattern pattern,
    int k,
    int bass,
    int octave,
  ) {
    final line = ArpeggioLine.write(
      segments: [BassSegment(0, 4, chord)],
      nextChord: null,
      octave: octave,
      pattern: pattern,
      previousNote: bass,
    );
    return line[k % line.length].note;
  }

  // ── Feel ────────────────────────────────────────────────────────────────

  /// A note slightly shorter than its slot, so repeated notes are heard as
  /// separate plucks.
  static double _gap(double length) =>
      length > 0.2 ? length - 0.05 : length * 0.8;

  /// Gives [note] its velocity: full on the beat, a little softer between
  /// beats as a bass player leans on the beat, and much softer for a ghost
  /// note.
  static BassNote _accented(BassNote note, int velocity) {
    final onBeat = (note.start - note.start.roundToDouble()).abs() < 0.05;
    final v = note.velocity < 0
        ? velocity - 35
        : onBeat
            ? velocity
            : velocity - 12;
    return BassNote(note.start, note.length, note.note, v.clamp(1, 127));
  }
}
