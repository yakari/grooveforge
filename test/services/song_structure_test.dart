// Tests for the project's shared song form: where the transport is in the
// song, and which block comes next.

import 'package:flutter_test/flutter_test.dart';

import 'package:grooveforge/models/drum_song_form.dart';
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

  test('the kinds are listed in the order of the song', () {
    song.setForm(DrumSongForm.fromTemplate(DrumSongTemplate.rock));
    expect(song.kinds, [
      DrumBlockKind.intro,
      DrumBlockKind.verse,
      DrumBlockKind.chorus,
      DrumBlockKind.ending,
    ]);
  });
}
