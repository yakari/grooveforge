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
  BassArpPattern pattern = BassArpPattern.upDown,
  int? previousNote,
  BassWalkColor color = BassWalkColor.simple,
  int seed = 0,
}) =>
    BassArranger.planBar(
      chords: chords,
      nextChord: next == null ? null : c(next),
      style: style,
      octave: octave,
      velocity: 100,
      kicks: kicks,
      arpPattern: pattern,
      previousNote: previousNote,
      walkColor: color,
      seed: seed,
    );

/// The notes on the beats (ghost notes, between beats, left out).
List<BassNote> onBeats(List<BassNote> notes) => [
      for (final n in notes)
        if ((n.start - n.start.roundToDouble()).abs() < 1e-6) n,
    ];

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
    // The fifth below, as country bassists alternate.
    expect(line(plan(bar(['C', 'C', 'C', 'C']), style: BassStyle.rootFifth)),
        [(0.0, 36), (2.0, 31)]);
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

  group('walking', () {
    // A jazz cycle with a turnaround: each bar is checked on its own, then
    // as a chain, over many seeds.
    const progression = ['Dm7', 'G7', 'Cmaj7', 'A7'];

    /// Walks the progression bar after bar with [seed], each bar going on
    /// from the last note of the one before.
    List<List<BassNote>> walk(
      int seed, {
      int octave = 2,
      BassWalkColor color = BassWalkColor.simple,
    }) {
      final bars = <List<BassNote>>[];
      int? previous;
      for (var i = 0; i < 8; i++) {
        final chord = progression[i % 4];
        final notes = plan(
          bar([chord, chord, chord, chord]),
          style: BassStyle.walking,
          next: progression[(i + 1) % 4],
          previousNote: previous,
          octave: octave,
          color: color,
          seed: seed * 31 + i,
        );
        bars.add(notes);
        previous = notes.last.note;
      }
      return bars;
    }

    /// The notes on the beats of every bar of [walk], in a row.
    List<int> beatsOf(List<List<BassNote>> bars) => [
          for (final b in bars) ...[for (final n in onBeats(b)) n.note],
        ];

    test('a note on every beat, the bass note of the chord on the downbeat',
        () {
      for (var seed = 0; seed < 40; seed++) {
        final bars = walk(seed);
        for (var i = 0; i < bars.length; i++) {
          final beats = onBeats(bars[i]);
          expect([for (final n in beats) n.start], [0.0, 1.0, 2.0, 3.0]);
          expect(beats.first.note % 12, c(progression[i % 4]).rootPitchClass,
              reason: 'seed $seed, bar ${i + 1}');
        }
      }
    });

    test('beat 3 plays a note of the triad', () {
      for (var seed = 0; seed < 40; seed++) {
        final bars = walk(seed);
        for (var i = 0; i < bars.length; i++) {
          final chord = c(progression[i % 4]);
          final root = chord.rootPitchClass;
          final third = (root + (chord.intervals.contains(3) ? 3 : 4)) % 12;
          final fifth = (root + 7) % 12;
          expect({root, third, fifth}, contains(onBeats(bars[i])[2].note % 12),
              reason: 'seed $seed, bar ${i + 1}');
        }
      }
    });

    test('the last beat leads into the next chord, and the next bar lands '
        'where it led', () {
      // The approaches real bassists use (FiloBass): a half or whole step,
      // a fourth below or a fifth above.
      const approaches = {-1, 1, 2, -2, 5, -7};
      for (var seed = 0; seed < 40; seed++) {
        final bars = walk(seed);
        for (var i = 1; i < bars.length; i++) {
          final gap = bars[i].first.note - bars[i - 1].last.note;
          expect(approaches, contains(gap), reason: 'seed $seed, bar $i');
        }
      }
    });

    test('a smooth line: no leap over a fifth, no note twice in a row, '
        'in range', () {
      for (var seed = 0; seed < 40; seed++) {
        for (final octave in [1, 2, 3]) {
          final notes = beatsOf(walk(seed, octave: octave));
          for (var i = 1; i < notes.length; i++) {
            final leap = (notes[i] - notes[i - 1]).abs();
            expect(leap, inInclusiveRange(1, 7),
                reason: 'seed $seed, octave $octave, beat $i');
          }
          for (final n in notes) {
            expect(n, inInclusiveRange(BassArranger.lowestNote,
                BassArranger.highestNote));
          }
        }
      }
    });

    test('about as many steps as real bassists, and a line that varies', () {
      // Real walking lines move by a half or whole step about half the
      // time (47.5 % in FiloBass); a line that only steps sounds like a
      // scale exercise.
      var steps = 0;
      var moves = 0;
      final lines = <String>{};
      for (var seed = 0; seed < 40; seed++) {
        final notes = beatsOf(walk(seed));
        for (var i = 1; i < notes.length; i++) {
          moves++;
          if ((notes[i] - notes[i - 1]).abs() <= 2) steps++;
        }
        lines.add(notes.join(','));
      }
      expect(steps / moves, inInclusiveRange(0.4, 0.7));
      expect(lines.length, greaterThan(30));
    });

    test('the line does not zigzag around a note', () {
      // Going to a note and straight back (F, E flat, F) makes the line
      // sound stuck: inside a bar it never happens, across a bar line only
      // rarely.
      var zigzags = 0;
      var beats = 0;
      for (var seed = 0; seed < 40; seed++) {
        final notes = beatsOf(walk(seed));
        for (var i = 2; i < notes.length; i++) {
          beats++;
          if (notes[i] == notes[i - 2]) zigzags++;
        }
      }
      expect(zigzags / beats, lessThan(0.08));
    });

    test('Simple keeps every note in the chord scales; Jazz goes chromatic',
        () {
      final scales = {
        'Dm7': {2, 4, 5, 7, 9, 11, 0},
        'G7': {7, 9, 11, 0, 2, 4, 5},
        'Cmaj7': {0, 2, 4, 5, 7, 9, 11},
        'A7': {9, 11, 1, 2, 4, 6, 7},
      };
      var chromatic = 0;
      for (var seed = 0; seed < 40; seed++) {
        for (final color in BassWalkColor.values) {
          final bars = walk(seed, color: color);
          for (var i = 0; i < bars.length; i++) {
            final here = scales[progression[i % 4]]!;
            final next = scales[progression[(i + 1) % 4]]!;
            for (final n in onBeats(bars[i])) {
              final inScale =
                  here.contains(n.note % 12) || next.contains(n.note % 12);
              if (color == BassWalkColor.simple) {
                expect(inScale, isTrue, reason: 'seed $seed, bar ${i + 1}');
              } else if (!inScale) {
                chromatic++;
              }
            }
          }
        }
      }
      expect(chromatic, greaterThan(20));
    });

    test('two chords in a bar: root, then an approach into the second', () {
      for (var seed = 0; seed < 40; seed++) {
        final notes = onBeats(plan(bar(['Dm7', 'Dm7', 'G7', 'G7']),
            style: BassStyle.walking, next: 'Cmaj7', seed: seed));
        expect(notes.length, 4);
        expect(notes[0].note % 12, 2);
        expect(notes[2].note % 12, 7);
        expect(const {-1, 1, 2, -2, 5, -7},
            contains(notes[2].note - notes[1].note));
      }
    });

    test('the same seed always gives the same bar', () {
      expect(line(walk(7).first), line(walk(7).first));
    });

    test('a fresh line opens on the root, low in the register', () {
      expect(plan(bar(['C', 'C', 'C', 'C']), style: BassStyle.walking)
          .first
          .note, 36);
    });

    test('a half-diminished chord walks its own scale (locrian)', () {
      // Over Am7b5 the notes come from A B♭ C D E♭ F G: never the natural
      // B, E or F# of the A dorian scale.
      for (var seed = 0; seed < 40; seed++) {
        final notes = plan(bar(['Am7b5', 'Am7b5', 'Am7b5', 'Am7b5']),
            style: BassStyle.walking, next: 'Am7b5', previousNote: 45,
            seed: seed);
        for (final n in notes) {
          expect(const {11, 4, 6}, isNot(contains(n.note % 12)),
              reason: 'seed $seed');
        }
      }
    });

    test('ghost notes are soft and between beats', () {
      final ghosts = [
        for (var seed = 0; seed < 40; seed++)
          for (final b in walk(seed))
            for (final n in b)
              if (n.velocity < 80) n,
      ];
      expect(ghosts, isNotEmpty);
      for (final g in ghosts) {
        expect(g.start % 1, closeTo(2 / 3, 1e-6));
      }
    });
  });

  group('arpeggio', () {
    test('up and down: the seventh is played when the chord has one', () {
      final notes = plan(bar(['G7', 'G7', 'G7', 'G7']),
          style: BassStyle.arpeggio);
      expect([for (final n in notes.take(4)) n.note % 12], [7, 11, 2, 5]);
      final triad = plan(bar(['C', 'C', 'C', 'C']), style: BassStyle.arpeggio);
      expect(triad[3].note - triad[0].note, 12, reason: 'no seventh: octave');
    });

    test('each shape, in notes of the chord', () {
      List<int> shape(BassArpPattern p) => [
            for (final n in plan(bar(['Am', 'Am', 'Am', 'Am']),
                    style: BassStyle.arpeggio, pattern: p)
                .take(4))
              n.note - 45,
          ];
      expect(shape(BassArpPattern.alberti), [0, 7, 3, 7]);
      expect(shape(BassArpPattern.rolling), [0, 7, 12, 7]);
      expect(shape(BassArpPattern.rising), [0, 7, 12, 15]);
    });

    test('the last eighth slides into the next chord', () {
      final notes = plan(bar(['C', 'C', 'C', 'C']),
          style: BassStyle.arpeggio, next: 'F');
      final last = notes.last.note;
      expect(((last - 5) % 12 == 1) || ((last - 5) % 12 == 11), isTrue);
      // No slide when the chord stays.
      final same = plan(bar(['C', 'C', 'C', 'C']),
          style: BassStyle.arpeggio, next: 'C');
      expect({0, 4, 7}, contains(same.last.note % 12));
    });

    test('a new chord starts near the note before, not back at the bottom',
        () {
      final low = plan(bar(['G', 'G', 'G', 'G']),
          style: BassStyle.arpeggio, previousNote: 30);
      final high = plan(bar(['G', 'G', 'G', 'G']),
          style: BassStyle.arpeggio, previousNote: 44);
      expect(low.first.note, 31);
      expect(high.first.note, 43);
    });

    test('the line never climbs out of the bass register', () {
      // Bar after bar, each going on from the last note of the one before:
      // the widest shape must not drag the bass up into a tenor's range.
      const progression = ['C', 'G', 'Am', 'F'];
      for (final pattern in BassArpPattern.values) {
        int? previous;
        for (var i = 0; i < 16; i++) {
          final notes = plan(bar(List.filled(4, progression[i % 4])),
              style: BassStyle.arpeggio,
              pattern: pattern,
              next: progression[(i + 1) % 4],
              previousNote: previous);
          expect(notes.first.note, lessThanOrEqualTo(48),
              reason: '$pattern, bar $i: the bass note stays low');
          previous = notes.last.note;
        }
      }
    });

    test('the slide lands a half step from the next bass, in its octave', () {
      const progression = ['C', 'G', 'Am', 'F', 'Dm7', 'G7'];
      for (final pattern in BassArpPattern.values) {
        int? previous;
        for (var i = 0; i < 12; i++) {
          final notes = plan(bar(List.filled(4, progression[i % 6])),
              style: BassStyle.arpeggio,
              pattern: pattern,
              next: progression[(i + 1) % 6],
              previousNote: previous);
          if (previous != null) {
            expect((notes.first.note - previous).abs(), 1,
                reason: '$pattern, bar $i');
          }
          previous = notes.last.note;
        }
      }
    });

    test('a slash chord starts on its bass and keeps its notes above', () {
      final notes = plan(bar(['C/E', 'C/E', 'C/E', 'C/E']),
          style: BassStyle.arpeggio);
      expect(notes.first.note % 12, 4);
      for (final n in notes.skip(1)) {
        expect(n.note, greaterThanOrEqualTo(notes.first.note));
      }
      expect(notes[1].note, greaterThan(notes.first.note));
    });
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
