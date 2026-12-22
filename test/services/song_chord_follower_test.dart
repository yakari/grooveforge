// Jam Mode following the song's chord grid: the chords written in the song
// form set the scale a follower snaps to, as the transport plays them.
// Driven through the transport and AudioEngine.snapNoteForChannel, the path
// every played note takes.

import 'package:flutter_test/flutter_test.dart';

import 'package:grooveforge/models/chord_bar.dart';
import 'package:grooveforge/models/chord_symbol.dart';
import 'package:grooveforge/models/drum_song_form.dart';
import 'package:grooveforge/models/song_part.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/song_chord_follower.dart';
import 'package:grooveforge/services/song_structure.dart';
import 'package:grooveforge/services/transport_engine.dart';

/// A transport whose position the test sets, beat by beat.
class _FakeTransport extends TransportEngine {
  bool playing = false;
  double position = 0;

  @override
  bool get isPlaying => playing;

  @override
  double get positionInBeats => position;

  @override
  int get timeSigNumerator => 4;

  /// Moves to [beat] and ticks the beat clock, as the real transport does.
  void moveTo(double beat) {
    playing = true;
    position = beat;
    beatCount.value++;
  }

  @override
  void stop() {
    playing = false;
    notifyListeners();
  }
}

void main() {
  late _FakeTransport transport;
  late SongStructure song;
  late AudioEngine engine;
  late SongChordFollower follower;

  /// Channel 2 follows the song in chord mode, standard scale.
  void follow({bool bassNote = false}) {
    engine.gfpaJamEntries.value = [
      GFpaJamEntry(
        masterCh: -1,
        followerCh: 2,
        scaleType: ScaleType.standard,
        bassNoteMode: bassNote,
        fromSong: true,
      ),
    ];
  }

  setUp(() {
    transport = _FakeTransport();
    song = SongStructure(transport)
      ..setForm(const DrumSongForm(enabled: true, blocks: [
        DrumSongBlock(kind: DrumBlockKind.verse, bars: 2),
      ]))
      ..setChords(SongPart.ofKind(DrumBlockKind.verse), [
        ChordBar(slots: ['C']),
        ChordBar(slots: ['Eb']),
      ]);
    engine = AudioEngine();
    follower = SongChordFollower(transport, song, engine);
  });

  tearDown(() => follower.dispose());

  test('the follower snaps to the scale of the chord being played', () {
    follow();
    transport.moveTo(1.0); // bar 1: C major
    expect(engine.songChord.value!.rootPc, 0);
    expect(engine.snapNoteForChannel(2, 63), isNot(63), reason: 'Eb not in C');
    expect(engine.snapNoteForChannel(2, 64), 64);

    transport.moveTo(5.0); // bar 2: Eb major
    expect(engine.songChord.value!.rootPc, 3);
    expect(engine.snapNoteForChannel(2, 63), 63);
    expect(engine.snapNoteForChannel(2, 64), isNot(64), reason: 'E not in Eb');
    // The rest of Eb major: G and Bb stay, A is not in it.
    expect(engine.snapNoteForChannel(2, 67), 67, reason: 'G in Eb');
    expect(engine.snapNoteForChannel(2, 70), 70, reason: 'Bb in Eb');
    expect(engine.snapNoteForChannel(2, 69), isNot(69), reason: 'A not in Eb');
  });

  test('a major chord off C is named and snapped as its own major scale', () {
    // F major: F G A Bb C D E. Measured from C instead of F, these notes
    // once read as F Mixolydian, with an Eb that is not in the chord's key.
    final f = chordMatchOf(ChordSymbol.parse('F')!);
    expect(engine.getDescriptiveScaleName(f, ScaleType.standard), 'Ionian');
    final g = chordMatchOf(ChordSymbol.parse('G')!);
    expect(engine.getDescriptiveScaleName(g, ScaleType.standard), 'Ionian');
    final am = chordMatchOf(ChordSymbol.parse('Am')!);
    expect(engine.getDescriptiveScaleName(am, ScaleType.standard), 'Aeolian');
  });

  test('stopping clears the chord: notes play as they are', () {
    follow();
    transport.moveTo(1.0);
    transport.stop();
    expect(engine.songChord.value, isNull);
    expect(engine.snapNoteForChannel(2, 63), 63);
  });

  test('bass-note mode builds the scale on the written root', () {
    follow(bassNote: true);
    transport.moveTo(5.0); // Eb
    expect(engine.snapNoteForChannel(2, 63), 63);
    expect(engine.snapNoteForChannel(2, 64), isNot(64));
  });

  test('a written chord gives the scale a played one would', () {
    final minor = chordMatchOf(ChordSymbol.parse('Am')!);
    expect((minor.rootPc, minor.isMinor), (9, true));
    final slash = chordMatchOf(ChordSymbol.parse('C/G')!);
    expect(slash.rootPc, 0);
    // A power chord is too thin to detect: it falls back to its major scale.
    final power = chordMatchOf(ChordSymbol.parse('E5')!);
    expect(power.rootPc, 4);
    expect(power.scalePitchClasses, containsAll([4, 6, 8, 9, 11, 1, 3]));
  });
}
