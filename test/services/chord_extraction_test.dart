// Tests for reading a loop's chords into a chord grid: the first draft the
// "Detect from the loop" button writes into a section of the song form.

import 'package:flutter_test/flutter_test.dart';

import 'package:grooveforge/models/chord_detector.dart';
import 'package:grooveforge/models/chord_symbol.dart';
import 'package:grooveforge/models/drum_song_form.dart';
import 'package:grooveforge/models/song_part.dart';
import 'package:grooveforge/models/loop_track.dart';
import 'package:grooveforge/services/chord_extraction.dart';
import 'package:grooveforge/services/looper_engine.dart';
import 'package:grooveforge/services/song_structure.dart';
import 'package:grooveforge/services/transport_engine.dart';

/// Note-on and note-off of [notes], held from [from] to [to] (beats).
List<TimestampedMidiEvent> held(List<int> notes, double from, double to) => [
      for (final n in notes) ...[
        TimestampedMidiEvent(beatOffset: from, status: 0x90, data1: n, data2: 90),
        TimestampedMidiEvent(beatOffset: to, status: 0x80, data1: n, data2: 0),
      ],
    ];

/// The slots of each bar read from [events] over [bars] bars of 4/4.
List<List<String?>> read(List<TimestampedMidiEvent> events, int bars) => [
      for (final b in chordsFromEvents(events,
          loopBeats: bars * 4.0, beatsPerBar: 4))
        b.slots,
    ];

void main() {
  test('one chord per bar: C, G, Am, F', () {
    final events = [
      ...held([60, 64, 67], 0, 4),
      ...held([55, 59, 62], 4, 8),
      ...held([57, 60, 64], 8, 12),
      ...held([53, 57, 60], 12, 16),
    ];
    expect(read(events, 4), [
      ['C'],
      ['G'],
      ['Am'],
      ['F'],
    ]);
  });

  test('a chord change in the middle of a bar splits it in two', () {
    final events = [
      ...held([60, 64, 67], 0, 2),
      ...held([53, 57, 60], 2, 4),
    ];
    expect(read(events, 1), [
      ['C', 'F'],
    ]);
  });

  test('a chord held over the bar line is read in both bars', () {
    expect(read(held([62, 65, 69], 0, 8), 2), [
      ['Dm'],
      ['Dm'],
    ]);
  });

  test('a quick passing note does not change the chord', () {
    final events = [
      ...held([60, 64, 67], 0, 4),
      ...held([62], 1, 1.25), // a sixteenth D over the C chord
    ];
    expect(read(events, 1), [
      ['C'],
    ]);
  });

  test('a bar of silence holds the chord before', () {
    expect(read(held([60, 64, 67], 0, 4), 2), [
      ['C'],
      [null],
    ]);
  });

  test("the detector's names become chart text the grid can read", () {
    for (final notes in [
      {60, 64, 67, 74}, // C(add9)
      {55, 60, 64, 67}, // C/G
      {60, 63, 67, 71}, // C minor-major 7
      {55, 59, 62, 65, 68}, // G7(b9)
    ]) {
      final match = ChordDetector.identifyChord(notes)!;
      expect(ChordSymbol.isValid(chordTextOf(match)), isTrue,
          reason: match.name);
    }
  });

  test('the looper reads the section loops of a kind together', () {
    final transport = TransportEngine();
    final song = SongStructure(transport);
    final looper = LooperEngine(transport, song: song)..ensureSession('lp');
    addTearDown(looper.dispose);
    final tracks = looper.session('lp')!.tracks;
    // A 2-bar keyboard loop and a 1-bar bass loop, both for the chorus.
    tracks.add(LoopTrack(
      id: 'keys',
      section: DrumBlockKind.chorus,
      lengthInBeats: 8,
      events: [...held([64, 67], 0, 4), ...held([65, 69], 4, 8)],
    ));
    tracks.add(LoopTrack(
      id: 'bass',
      section: DrumBlockKind.chorus,
      lengthInBeats: 4,
      events: held([36], 0, 4),
    ));
    expect(looper.hasSectionLoop(SongPart.ofKind(DrumBlockKind.verse)), isFalse);
    expect(looper.sectionChords(SongPart.ofKind(DrumBlockKind.verse)), isNull);
    final grid = looper.sectionChords(SongPart.ofKind(DrumBlockKind.chorus))!;
    // C under E-G is C; C under F-A is F over C (the bass loop repeats).
    expect([for (final b in grid) b.slots], [
      ['C'],
      ['F/C'],
    ]);
  });
}
