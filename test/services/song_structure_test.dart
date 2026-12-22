// Tests for the project's shared song form: where the transport is in the
// song, and which block comes next.

import 'package:flutter_test/flutter_test.dart';

import 'package:grooveforge/models/chord_bar.dart';
import 'package:grooveforge/models/drum_song_form.dart';
import 'package:grooveforge/models/song_part.dart';
import 'package:grooveforge/services/song_structure.dart';
import 'package:grooveforge/services/transport_engine.dart';

/// A 4/4 song: verse 2 bars, chorus 1 bar, then [tail] if given.
DrumSongForm _form({List<DrumSongBlock> tail = const []}) => DrumSongForm(
      enabled: true,
      blocks: [
        const DrumSongBlock(kind: DrumBlockKind.verse, bars: 2),
        const DrumSongBlock(kind: DrumBlockKind.chorus, bars: 1),
        ...tail,
      ],
    );

/// Transport beat at which song bar [bar] starts (4/4, song on beat 1).
double _bar(int bar) => 1.0 + 4.0 * bar;

void main() {
  late SongStructure song;

  setUp(() => song = SongStructure(TransportEngine())..setForm(_form()));

  test('without a form there is no position', () {
    song.setForm(const DrumSongForm());
    expect(song.spotAt(_bar(0)), isNull);
    expect(song.nextBlockStart(_bar(0)), isNull);
  });

  test('a form without an ending loops, block after block', () {
    final verse = song.spotAt(_bar(1) + 2)!;
    expect((verse.kind, verse.bar, verse.startBeat, verse.bars),
        (DrumBlockKind.verse, 1, _bar(0), 2));

    final chorus = song.spotAt(_bar(2))!;
    expect((chorus.kind, chorus.startBeat, chorus.lengthBeats),
        (DrumBlockKind.chorus, _bar(2), 4.0));

    // Second pass: the verse comes back on bar 3.
    expect(song.spotAt(_bar(3))!.startBeat, _bar(3));
    expect(song.spotAt(_bar(3))!.kind, DrumBlockKind.verse);
  });

  test('the drum count-in delays the song; the ending ends it', () {
    song.timing = () => (countInBars: 1, endingBars: 3);
    song.setForm(_form(tail: const [DrumSongBlock(kind: DrumBlockKind.ending)]));
    expect(song.spotAt(_bar(0)), isNull, reason: 'count-in');
    expect(song.spotAt(_bar(1))!.kind, DrumBlockKind.verse);
    final ending = song.spotAt(_bar(4))!;
    expect((ending.kind, ending.bars), (DrumBlockKind.ending, 3));
    expect(song.spotAt(_bar(7)), isNull, reason: 'after the ending');
  });

  test('the next block of a kind is found, even on the next pass', () {
    expect(song.nextBlockStart(_bar(0) + 1)!.startBeat, _bar(2));
    expect(
      song.nextBlockStart(_bar(0) + 1, kind: DrumBlockKind.verse)!.startBeat,
      _bar(3),
    );
    // Pressing a hair late on a block's downbeat still takes that block.
    expect(song.nextBlockStart(_bar(2) + 0.05)!.startBeat, _bar(2));
  });

  test('no block of a kind is left once the ending has started', () {
    song.setForm(_form(tail: const [DrumSongBlock(kind: DrumBlockKind.ending)]));
    expect(song.nextBlockStart(_bar(1), kind: DrumBlockKind.verse), isNull);
    expect(song.nextBlockStart(_bar(1), kind: DrumBlockKind.ending)!.startBeat,
        _bar(3));
  });

  test('a song started at a block begins there, after the count-in', () {
    final transport = TransportEngine();
    final started = SongStructure(transport)
      ..timing = (() => (countInBars: 1, endingBars: 2))
      ..setForm(_form(tail: const [DrumSongBlock(kind: DrumBlockKind.ending)]));
    started.startAtBlock(1); // the chorus
    expect(started.startBars, 2);
    expect(started.spotAt(_bar(0)), isNull, reason: 'count-in');
    final first = started.spotAt(_bar(1))!;
    expect((first.kind, first.block, first.startBeat),
        (DrumBlockKind.chorus, 1, _bar(1)));
    expect(started.spotAt(_bar(2))!.kind, DrumBlockKind.ending);
    expect(started.spotAt(_bar(4)), isNull, reason: 'after the ending');
    expect(started.nextBlockStart(_bar(0), kind: DrumBlockKind.chorus)!.startBeat,
        _bar(1));

    // The next stop of the transport brings the song back to its start.
    transport.play();
    transport.stop();
    expect(started.startBlock, 0);
    expect(started.spotAt(_bar(1))!.kind, DrumBlockKind.verse);
    started.dispose();
    transport.dispose();
  });

  test('the kinds are listed in the order of the song', () {
    song.setForm(DrumSongForm.fromTemplate(DrumSongTemplate.rock));
    expect(song.kinds, [
      DrumBlockKind.intro,
      DrumBlockKind.verse,
      DrumBlockKind.chorus,
      DrumBlockKind.ending,
    ]);
  });

  group('chord grid', () {
    /// The chord name at transport beat [beat], or null.
    String? chordAt(double beat) => song.chordAt(beat)?.text;

    test('a section plays its grid; empty slots hold the chord before',
        () {
      song.setChords(SongPart.ofKind(DrumBlockKind.verse), [
        ChordBar(slots: ['C', null]),
        ChordBar(slots: [null, 'G7']),
      ]);
      expect(chordAt(_bar(0)), 'C');
      expect(chordAt(_bar(0) + 3), 'C', reason: 'empty half holds C');
      expect(chordAt(_bar(1)), 'C', reason: 'bar opens on a hold');
      expect(chordAt(_bar(1) + 2), 'G7');
      expect(chordAt(_bar(2)), isNull, reason: 'the chorus has no grid');
    });

    test('a short grid repeats in its block, a long one is cut', () {
      song.setForm(DrumSongForm(enabled: true, blocks: const [
        DrumSongBlock(kind: DrumBlockKind.verse, bars: 4),
        DrumSongBlock(kind: DrumBlockKind.chorus, bars: 1),
      ]));
      song.setChords(SongPart.ofKind(DrumBlockKind.verse), [
        ChordBar(slots: ['Am']),
        ChordBar(slots: ['F']),
      ]);
      song.setChords(SongPart.ofKind(DrumBlockKind.chorus), [
        ChordBar(slots: ['C']),
        ChordBar(slots: ['G']),
      ]);
      expect([for (var b = 0; b < 4; b++) chordAt(_bar(b))],
          ['Am', 'F', 'Am', 'F']);
      expect(chordAt(_bar(4)), 'C');
      expect(chordAt(_bar(5)), 'Am', reason: 'G is cut: the verse is back');
    });

    test('a grid that starts on a hold wraps round to its last chord', () {
      song.setChords(SongPart.ofKind(DrumBlockKind.verse), [
        ChordBar(slots: [null]),
        ChordBar(slots: ['Dm']),
      ]);
      expect(chordAt(_bar(0)), 'Dm');
    });

    test('no chord in the count-in, and a typo is skipped', () {
      song.timing = () => (countInBars: 1, endingBars: 2);
      song.setChords(SongPart.ofKind(DrumBlockKind.verse), [
        ChordBar(slots: ['E', 'Xq']),
      ]);
      expect(chordAt(_bar(0)), isNull, reason: 'count-in');
      expect(chordAt(_bar(1) + 3), 'E');
    });

    test('the grids are saved with the song', () {
      song.setChords(SongPart.ofKind(DrumBlockKind.chorus), [
        ChordBar(slots: ['F', 'G']),
      ]);
      final copy = SongStructure(TransportEngine())..loadFromJson(song.toJson());
      expect(copy.chordsFor(SongPart.ofKind(DrumBlockKind.chorus)).single.slots, ['F', 'G']);
      expect(copy.chordsFor(SongPart.ofKind(DrumBlockKind.verse)), isEmpty);
      copy.reset();
      expect(copy.hasChords, isFalse);
    });

    test('a named part has its own grid, saved under its name', () {
      song.setForm(DrumSongForm(enabled: true, blocks: const [
        DrumSongBlock(kind: DrumBlockKind.verse, bars: 1),
        DrumSongBlock(kind: DrumBlockKind.verse, bars: 1, partName: 'Verse B'),
      ]));
      final partB = SongPart(DrumBlockKind.verse, 'Verse B');
      song.setChords(SongPart.ofKind(DrumBlockKind.verse), [ChordBar(slots: ['C'])]);
      song.setChords(partB, [ChordBar(slots: ['Am'])]);
      expect([chordAt(_bar(0)), chordAt(_bar(1))], ['C', 'Am']);

      final copy = SongStructure(TransportEngine())..loadFromJson(song.toJson());
      expect(copy.chordsFor(partB).single.slots, ['Am']);
      expect(copy.form.blocks[1].part, partB);
    });
  });
}
