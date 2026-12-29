import 'dart:math';

import '../models/bass_generator_plugin_instance.dart';
import '../models/chord_symbol.dart';
import 'bass_arranger.dart';
import 'bass_pitch.dart';

/// A note of an arpeggio shape, named as a musician would: the bass note,
/// the chord's third, fifth, seventh, its octave and the tenth above.
enum _Tone { bass, third, fifth, seventh, octave, tenth }

/// Writes the Arpeggio style: the chord's notes in eighth notes, in one of
/// the shapes of [BassArpPattern].
///
/// The shapes are written in notes of the chord rather than in fixed
/// intervals, so one shape fits every chord: "the seventh" is the minor
/// seventh of a G7, the major seventh of a Cmaj7, and the octave of a plain
/// triad, which has none.
///
/// Each chord starts on its bass note, placed in the octave nearest to the
/// note played before, so the line moves by small steps from chord to
/// chord instead of jumping back to the same spot. On the last eighth
/// before a chord change it plays a note a half step from the next bass
/// note, which leads the ear into the new chord.
class ArpeggioLine {
  ArpeggioLine._();

  /// The shapes, eighth note by eighth note.
  static const Map<BassArpPattern, List<_Tone>> _shapes = {
    BassArpPattern.upDown: [
      _Tone.bass,
      _Tone.third,
      _Tone.fifth,
      _Tone.seventh,
      _Tone.fifth,
      _Tone.third,
    ],
    BassArpPattern.alberti: [_Tone.bass, _Tone.fifth, _Tone.third, _Tone.fifth],
    BassArpPattern.rolling: [
      _Tone.bass,
      _Tone.fifth,
      _Tone.octave,
      _Tone.fifth,
    ],
    BassArpPattern.rising: [_Tone.bass, _Tone.fifth, _Tone.octave, _Tone.tenth],
  };

  /// The arpeggio over [segments] (the chords of one bar, in order),
  /// leading into [nextChord] at the bar's end and going on from
  /// [previousNote], the last note of the bar before.
  static List<BassNote> write({
    required List<BassSegment> segments,
    required ChordSymbol? nextChord,
    required int octave,
    required BassArpPattern pattern,
    int? previousNote,
  }) {
    final shape = _shapes[pattern]!;
    final notes = <BassNote>[];
    // The first bass note sits near where the bar before ended (its last
    // note led into it by a half step); the next ones near the bass before,
    // so the roots move by small steps and the line never climbs away.
    var bass = _placeBass(segments.first.chord, shape, octave, previousNote);
    for (var s = 0; s < segments.length; s++) {
      final seg = segments[s];
      final next = s + 1 < segments.length ? segments[s + 1].chord : nextChord;
      final changes = next != null && next.text != seg.chord.text;
      // Where the next chord's bass will land, so the approach note leads
      // into that very note, in that octave.
      final nextBass = changes ? _placeBass(next, shape, octave, bass) : null;
      final eighths = (seg.length * 2).round().clamp(1, 128);
      int? last;
      for (var k = 0; k < eighths; k++) {
        final leads = nextBass != null && k == eighths - 1 && eighths >= 2;
        final note = leads
            ? _approach(nextBass, last ?? bass)
            : _toneNote(seg.chord, shape[k % shape.length], bass);
        notes.add(BassNote(seg.start + k * 0.5, 0.45, note, 0));
        last = note;
      }
      if (nextBass != null) bass = nextBass;
    }
    return notes;
  }

  /// The pitch class [tone] stands for on [chord], and how far above the
  /// root it sits (to tell the octave and the tenth from the root and the
  /// third).
  static int _offset(ChordSymbol chord, _Tone tone) => switch (tone) {
        _Tone.bass => 0,
        _Tone.third => BassPitch.third(chord),
        _Tone.fifth => BassPitch.fifth(chord),
        _Tone.seventh => BassPitch.seventh(chord) ?? 12,
        _Tone.octave => 12,
        _Tone.tenth => 12 + BassPitch.third(chord),
      };

  /// The note [tone] of [chord], in the arpeggio whose bass note is [bass].
  static int _toneNote(ChordSymbol chord, _Tone tone, int bass) {
    if (tone == _Tone.bass) return bass;
    // The root at or under the bass note: a slash chord (C/E) keeps its
    // notes above its bass.
    final root = bass - ((BassPitch.bassPc(chord) - chord.rootPitchClass) % 12);
    var note = root + _offset(chord, tone);
    if (note <= bass) note += 12;
    return note;
  }

  /// The bass note of [chord]: in the octave nearest to [from] (or the
  /// register's own bass note at first), and low enough for the whole
  /// [shape] to fit under the top of the bass's range.
  static int _placeBass(
    ChordSymbol chord,
    List<_Tone> shape,
    int octave,
    int? from,
  ) {
    final center = BassPitch.center(octave);
    final span = shape.map((t) => _offset(chord, t)).reduce(max);
    final low = max(BassPitch.lowestNote, center - 12);
    // The bass note stays in the lower half of the register: the shape
    // climbs from it, up to an octave and a third for the widest one.
    final high = max(low, min(BassPitch.highestNote - span, center + 5));
    final options = BassPitch.notesOf(BassPitch.bassPc(chord), low, high);
    if (options.isEmpty) {
      return BassPitch.inRange(12 * (octave + 1) + BassPitch.bassPc(chord));
    }
    final aim =
        from ?? BassPitch.inRange(12 * (octave + 1) + BassPitch.bassPc(chord));
    return options.reduce((a, b) => (a - aim).abs() <= (b - aim).abs() ? a : b);
  }

  /// A note a half step from [landing] (the next chord's bass note), on
  /// the side [from] comes from, so the line slides into the new chord.
  static int _approach(int landing, int from) =>
      BassPitch.inRange(from < landing ? landing - 1 : landing + 1);
}
