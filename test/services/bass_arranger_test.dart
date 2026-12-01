// Tests for the bass line writer: what each style plays over a bar of
// chords, where the notes sit, and how the bass follows the kick.

import 'package:flutter_test/flutter_test.dart';

import 'package:grooveforge/models/bass_generator_plugin_instance.dart';
import 'package:grooveforge/models/chord_symbol.dart';
import 'package:grooveforge/services/bass_arranger.dart';

ChordSymbol c(String text) => ChordSymbol.parse(text)!;

/// A 4/4 bar: [chords] spread over its four beats.
List<ChordSymbol?> bar(List<String?> chords) =>
    [for (final t in chords) t == null ? null : c(t)];

List<BassNote> plan(
  List<ChordSymbol?> chords, {
  BassStyle style = BassStyle.root,
  String? next,
  int octave = 2,
  List<double>? kicks,
}) =>
    BassArranger.planBar(
      chords: chords,
      nextChord: next == null ? null : c(next),
      style: style,
      octave: octave,
      velocity: 100,
      kicks: kicks,
    );

/// (start, note) of each note.
List<(double, int)> line(List<BassNote> notes) =>
    [for (final n in notes) (n.start, n.note)];

void main() {
  test('root: one note per chord, held until it changes', () {
    final notes = plan(bar(['C', 'C', 'G', 'G']));
    expect(line(notes), [(0.0, 36), (2.0, 43)]);
    expect(notes.first.length, closeTo(2, 0.1));
  });

  test('beats without a chord stay silent', () {
    expect(plan(bar([null, null, null, null])), isEmpty);
    expect(line(plan(bar([null, null, 'F', 'F']))), [(2.0, 41)]);
  });

  test('a slash chord plays its bass note', () {
    expect(line(plan(bar(['C/E', 'C/E', 'C/E', 'C/E']))), [(0.0, 40)]);
  });

  test('the register follows the octave and stays in range', () {
    expect(plan(bar(['C', 'C', 'C', 'C']), octave: 1).single.note, 36,
        reason: 'C1 is below E1: one octave up');
    expect(plan(bar(['E', 'E', 'E', 'E']), octave: 1).single.note, 28);
    expect(plan(bar(['B', 'B', 'B', 'B']), octave: 3).single.note, 59);
    for (final style in BassStyle.values) {
      for (final n in plan(bar(['B', 'B', 'F#', 'F#']), style: style, octave: 3)) {
        expect(n.note, inInclusiveRange(BassArranger.lowestNote,
            BassArranger.highestNote));
      }
    }
  });

  test('root-fifth alternates every half bar, with a flat fifth on dim', () {
    expect(line(plan(bar(['C', 'C', 'C', 'C']), style: BassStyle.rootFifth)),
        [(0.0, 36), (2.0, 43)]);
    expect(
        plan(bar(['Bdim', 'Bdim', 'Bdim', 'Bdim']), style: BassStyle.rootFifth)
                .last
                .note %
            12,
        5, // F, the flat fifth of B
    );
  });

  test('octaves: eighth notes, root then octave, softer off the beat', () {
    final notes = plan(bar(['A', 'A', 'A', 'A']), style: BassStyle.octaves);
    expect(notes.length, 8);
    expect(notes[0].note + 12, notes[1].note);
    expect(notes[1].velocity, lessThan(notes[0].velocity));
  });

  test('walking: a note per beat, the last one a half step under the next root',
      () {
    final notes = plan(bar(['C', 'C', 'C', 'C']),
        style: BassStyle.walking, next: 'F');
    expect(notes.length, 4);
    expect(notes.first.note, 36);
    expect((notes.last.note + 1) % 12, 5, reason: 'E leads into F');
  });

  test('walking leads into a chord change inside the bar', () {
    final notes = plan(bar(['C', 'C', 'G', 'G']), style: BassStyle.walking);
    expect((notes[1].note + 1) % 12, 7, reason: 'F# leads into G');
    expect(notes[2].note % 12, 7);
  });

  test('arpeggio: the chord notes in eighths, minor third on a minor chord',
      () {
    final notes = plan(bar(['Am', 'Am', 'Am', 'Am']), style: BassStyle.arpeggio);
    expect(notes.length, 8);
    expect([for (final n in notes.take(3)) n.note % 12], [9, 0, 4]);
  });

  test('on the kick: one note per hit, held until the next', () {
    final notes = plan(bar(['C', 'C', 'G', 'G']),
        style: BassStyle.octaves, kicks: [0, 1.5, 2, 3.5]);
    expect(line(notes), [(0.0, 36), (1.5, 48), (2.0, 43), (3.5, 55)]);
    expect(notes[0].length, closeTo(1.5, 0.1));
  });

  test('no kick, no bass: the band drops out with the drums', () {
    expect(plan(bar(['C', 'C', 'C', 'C']), kicks: const []), isEmpty);
  });
}
