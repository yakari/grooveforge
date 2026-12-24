// Tests for the MIDI Looper's recording model: no cables, one track per
// instrument that played during a pass, each replaying on its instrument.
//
// The looper reads the transport clock; a fake transport lets each test set
// the beat position by hand.

import 'package:flutter_test/flutter_test.dart';

import 'package:grooveforge/models/drum_song_form.dart';
import 'package:grooveforge/models/chord_bar.dart';
import 'package:grooveforge/models/song_part.dart';
import 'package:grooveforge/models/loop_track.dart';
import 'package:grooveforge/models/sequencer.dart';
import 'package:grooveforge/models/tracker_effect.dart';
import 'package:grooveforge/services/looper_engine.dart';
import 'package:grooveforge/services/song_structure.dart';
import 'package:grooveforge/services/transport_engine.dart';

/// A transport whose position the test sets, instead of a wall-clock ticker.
class _FakeTransport extends TransportEngine {
  bool playing = true;
  double position = 1.0;

  @override
  bool get isPlaying => playing;

  @override
  double get positionInBeats => position;

  @override
  int get timeSigNumerator => 4;

  @override
  void play() {
    playing = true;
    position = 1.0;
  }

  @override
  void stop() => playing = false;
}

const _looperId = 'looper';

/// Note-on / note-off status bytes on channel 1.
const _on = 0x90;
const _off = 0x80;

void main() {
  late _FakeTransport transport;
  late LooperEngine looper;

  setUp(() {
    transport = _FakeTransport();
    looper = LooperEngine(transport)..ensureSession(_looperId);
  });

  tearDown(() => looper.dispose());

  /// Plays [note] on instrument [source] at beat [at], held for half a beat.
  void play(String source, int note, double at) {
    transport.position = at;
    looper.recordFromSource(source, _on, note, 100);
    transport.position = at + 0.5;
    looper.recordFromSource(source, _off, note, 0);
  }

  LooperSession session() => looper.session(_looperId)!;

  test('two instruments played in one pass give two tracks of equal length',
      () {
    looper.startRecording(_looperId); // at beat 1, a downbeat
    play('kb1', 60, 1.5);
    play('kb2', 48, 2.0);
    transport.position = 5.0; // one bar later
    looper.stopRecording(_looperId);

    final tracks = session().tracks;
    expect(tracks.map((t) => t.sourceSlotId), ['kb1', 'kb2']);
    expect(tracks.map((t) => t.lengthInBeats), [4.0, 4.0]);
    expect(tracks.first.events.map((e) => e.data1), [60, 60]);
    expect(session().state, LooperState.playing);
  });

  test('the record filter keeps only the chosen instrument', () {
    looper.setRecordSourceFilter(_looperId, 'kb2');
    looper.startRecording(_looperId);
    play('kb1', 60, 1.5);
    play('kb2', 48, 2.0);
    transport.position = 5.0;
    looper.stopRecording(_looperId);

    expect(session().tracks.map((t) => t.sourceSlotId), ['kb2']);
  });

  test('an overdub adds a track per instrument and keeps the loop length', () {
    looper.startRecording(_looperId);
    play('kb1', 60, 1.5);
    transport.position = 5.0;
    looper.stopRecording(_looperId);

    // Recording again while the loop plays overdubs straight away.
    looper.startRecording(_looperId);
    expect(session().state, LooperState.overdubbing);
    play('riff', 40, 6.0);
    transport.position = 13.0; // two bars later: the loop stays one bar
    looper.stopRecording(_looperId);

    final tracks = session().tracks;
    expect(tracks.map((t) => t.sourceSlotId), ['kb1', 'riff']);
    expect(tracks.map((t) => t.lengthInBeats), [4.0, 4.0]);
  });

  test('notes before the next downbeat are not recorded', () {
    transport.position = 2.5; // mid-bar
    looper.startRecording(_looperId);
    expect(session().state, LooperState.waitingToRecord);

    play('kb1', 60, 3.0); // still before beat 5
    expect(session().passHasNotes, isFalse);

    play('kb1', 62, 5.0); // on the downbeat
    transport.position = 9.0;
    looper.stopRecording(_looperId);
    expect(session().tracks.single.events.first.data1, 62);
  });

  test('a pass where nothing played creates no track', () {
    looper.startRecording(_looperId);
    transport.position = 5.0;
    looper.stopRecording(_looperId);
    expect(session().tracks, isEmpty);
    expect(session().state, LooperState.idle);
  });

  test('playback hands each event to its own track', () async {
    final fired = <String>[];
    looper.onMidiPlayback = (LoopTrack track, int status, int key, int vel) {
      if (status & 0xF0 == 0x90) fired.add('${track.sourceSlotId} $key');
    };
    looper.startRecording(_looperId);
    play('kb1', 60, 1.5);
    play('kb2', 48, 2.0);
    transport.position = 5.0;
    looper.stopRecording(_looperId);

    // Walk through the second time round the loop; the looper's own 10 ms
    // ticker fires the events as the position passes them.
    for (var beat = 5.0; beat < 9.0; beat += 0.25) {
      transport.position = beat;
      await Future<void>.delayed(const Duration(milliseconds: 15));
    }
    expect(fired, containsAllInOrder(['kb1 60', 'kb2 48']));
  });

  test('tracker effects play as bends, and stopping puts the pitch back',
      () async {
    final bends = <int>[];
    looper.onMidiPlayback = (LoopTrack track, int status, int key, int vel) {
      if (status & 0xF0 == 0xE0) bends.add(key | (vel << 7));
    };
    looper.bendRangeOf = (_) => 12;
    looper.startRecording(_looperId);
    play('kb1', 60, 1.0);
    transport.position = 5.0;
    looper.stopRecording(_looperId);
    final layer = session().tracks.single;
    looper.setLayerEffects(_looperId, layer.id, [
      TrackerEffect.of(TrackerCommand.slideUp, 0x10, beat: 0, length: 0.25),
    ]);

    for (var beat = 5.0; beat < 6.0; beat += 0.02) {
      transport.position = beat;
      await Future<void>.delayed(const Duration(milliseconds: 11));
    }
    expect(bends.where((b) => b > 8192), isNotEmpty);
    looper.stop(_looperId);
    expect(bends.last, 8192);
  });

  test('every instrument lights up the activity, recording or not', () {
    var bumps = 0;
    looper.inputActivity.addListener(() => bumps++);
    looper.recordFromSource('kb1', _on, 60, 100);
    expect(looper.lastNoteOnMsBySource.keys, ['kb1']);
    expect(bumps, 1);
    // A second note right away is the same burst: no rebuild needed.
    looper.recordFromSource('kb1', _on, 62, 100);
    expect(bumps, 1);
  });

  test('removing the filtered instrument goes back to every instrument', () {
    looper.setRecordSourceFilter(_looperId, 'kb2');
    looper.forgetSource('kb2');
    expect(session().recordSourceFilter, isNull);
  });

  test('a track can be moved to another instrument and is saved with it', () {
    looper.startRecording(_looperId);
    play('kb1', 60, 1.5);
    transport.position = 5.0;
    looper.stopRecording(_looperId);

    final track = session().tracks.single;
    looper.setTrackSource(_looperId, track.id, 'bass');
    final json = looper.toJson();

    final reloaded = LooperEngine(transport)..loadFromJson(json);
    expect(reloaded.session(_looperId)!.tracks.single.sourceSlotId, 'bass');
    reloaded.dispose();
  });

  test('Stop stops the loops first, then the transport', () {
    looper.ensureSession(_looperId);
    final s = looper.session(_looperId)!;
    s.state = LooperState.playing;
    looper.stopPressed(_looperId);
    expect(s.state, LooperState.idle);
    expect(transport.playing, isTrue, reason: 'the drums keep going');
    expect(looper.stopsTransportNext(s), isTrue);
    looper.stopPressed(_looperId);
    expect(transport.playing, isFalse);
  });

  group('with a song form', () {
    // 4/4: verse bars 0-1 (beats 1-9), chorus bar 2 (beats 9-13), and the
    // form loops: verse 13-21, chorus 21-25…
    late SongStructure song;
    late LooperEngine sectioned;

    setUp(() {
      song = SongStructure(transport)
        ..setForm(const DrumSongForm(enabled: true, blocks: [
          DrumSongBlock(kind: DrumBlockKind.verse, bars: 2),
          DrumSongBlock(kind: DrumBlockKind.chorus, bars: 1),
        ]));
      sectioned = LooperEngine(transport, song: song)..ensureSession(_looperId);
    });

    tearDown(() => sectioned.dispose());

    LooperSession sec() => sectioned.session(_looperId)!;

    /// Plays [note] on [source] at beat [at] into the sectioned looper.
    void playInto(String source, int note, double at) {
      transport.position = at;
      sectioned.recordFromSource(source, _on, note, 100);
      transport.position = at + 0.5;
      sectioned.recordFromSource(source, _off, note, 0);
    }

    /// Lets the looper's 10 ms ticker run at beat [beat].
    Future<void> tickAt(double beat) async {
      transport.position = beat;
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }

    group('a cell of the grid', () {
      test('records its instrument alone, in its part, for one pass',
          () async {
        transport.position = 2.0; // in the verse
        sectioned.recordCell(_looperId, 'kb2', SongPart.ofKind(DrumBlockKind.chorus));
        expect(sec().state, LooperState.waitingForSection);
        expect(sectioned.passCell(sec()),
            (part: SongPart.ofKind(DrumBlockKind.chorus), source: 'kb2'));

        playInto('kb1', 60, 9.0); // another instrument: not taken
        playInto('kb2', 48, 10.0);
        await tickAt(13.0);

        final track = sec().tracks.single;
        expect((track.sourceSlotId, track.section),
            ('kb2', DrumBlockKind.chorus));
        // The pass is over: every instrument records again, and the user's
        // own choice was never touched.
        expect(sec().passSource, isNull);
        expect(sec().recordSourceFilter, isNull);
        expect(sectioned.passCell(sec()), isNull);
      });

      test('tapped again, it gives the wait up', () {
        transport.position = 2.0;
        sectioned.recordCell(_looperId, 'kb1', SongPart.ofKind(DrumBlockKind.chorus));
        sectioned.endPass(_looperId);
        expect(sec().state, LooperState.idle);
        expect(sec().passSource, isNull);
      });

      test('another cell waits while one pass is pending', () {
        transport.position = 2.0;
        sectioned.recordCell(_looperId, 'kb1', SongPart.ofKind(DrumBlockKind.chorus));
        sectioned.recordCell(_looperId, 'kb2', SongPart.ofKind(DrumBlockKind.verse));
        expect(sec().passSource, 'kb1');
        expect(sec().passBlock!.kind, DrumBlockKind.chorus);
      });

      test('the free column records a free loop until tapped again', () {
        transport.position = 1.0; // a downbeat
        sectioned.recordCell(_looperId, 'kb1', null);
        expect(sec().state, LooperState.recording);
        expect(sectioned.passCell(sec()), (part: null, source: 'kb1'));
        playInto('kb1', 60, 1.5);
        playInto('kb2', 62, 2.0); // not this cell's instrument
        transport.position = 5.0;
        sectioned.endPass(_looperId);
        final track = sec().tracks.single;
        expect((track.sourceSlotId, track.section), ('kb1', null));
        expect(sec().state, LooperState.playing);
      });

      test('a loop playing in its block shows where it is', () async {
        sectioned.recordCell(_looperId, 'kb1', SongPart.ofKind(DrumBlockKind.chorus));
        playInto('kb1', 60, 9.0);
        await tickAt(13.0); // recorded; the form loops: verse 13-21
        final track = sec().tracks.single;
        transport.position = 15.0;
        expect(sectioned.playbackPhase(_looperId, track), isNull,
            reason: 'the verse is playing, not the chorus');
        transport.position = 22.0; // a quarter into the chorus 21-25
        expect(sectioned.playbackPhase(_looperId, track), closeTo(0.25, 1e-9));
      });
    });

    test('a section pass waits for its block, records it whole and stops',
        () async {
      sectioned.setRecordTarget(_looperId,
          free: false, part: SongPart.ofKind(DrumBlockKind.chorus));
      transport.position = 2.0; // in the verse
      sectioned.looperButtonPress(_looperId);
      expect(sec().state, LooperState.waitingForSection);
      expect(sec().passBlock!.startBeat, 9.0);
      expect(sectioned.barsUntilSectionPass(sec()), 2);

      playInto('kb1', 50, 5.0); // still in the verse: not recorded
      playInto('kb1', 60, 9.0); // the chorus downbeat starts the pass
      expect(sec().state, LooperState.recordingSection);
      await tickAt(13.0); // the chorus is over

      final track = sec().tracks.single;
      expect(track.section, DrumBlockKind.chorus);
      expect(track.lengthInBeats, 4.0);
      expect(track.events.map((e) => (e.data1, e.beatOffset)),
          [(60, 0.0), (60, 0.5)]);
      expect(sec().state, LooperState.playing);
    });

    test('a song moved to a block while stopped starts there', () {
      transport.playing = false;
      sectioned.setRecordTarget(_looperId,
          free: false, part: SongPart.ofKind(DrumBlockKind.chorus));
      expect(sectioned.sectionPassWait(sec())!.bars, 2);
      song.jumpToBlock(1); // the chorus
      expect(sectioned.sectionPassWait(sec())!.bars, 0);

      sectioned.recordSection(_looperId);
      expect(transport.playing, isTrue);
      expect(sec().passBlock!.block, 1);
      expect(sec().passBlock!.startBeat, 1.0);
    });

    test('a jump while playing re-aims a waiting section pass', () {
      sectioned.setRecordTarget(_looperId,
          free: false, part: SongPart.ofKind(DrumBlockKind.chorus));
      transport.position = 2.0; // first bar of the verse
      sectioned.looperButtonPress(_looperId);
      expect(sec().passBlock!.startBeat, 9.0);

      song.jumpToBlock(1); // the chorus, from the next bar
      expect(song.pendingJumpBlock, 1);
      expect(song.spotAt(5.0)!.kind, DrumBlockKind.chorus);
      expect(sec().state, LooperState.waitingForSection);
      expect(sec().passBlock!.startBeat, 5.0);
      // The bar already playing keeps its block.
      expect(song.spotAt(2.0)!.kind, DrumBlockKind.verse);
    });

    test('a jump drops a section pass that is recording', () {
      sectioned.setRecordTarget(_looperId,
          free: false, part: SongPart.ofKind(DrumBlockKind.chorus));
      transport.position = 2.0;
      sectioned.looperButtonPress(_looperId);
      playInto('kb1', 60, 9.0); // the chorus starts: recording
      expect(sec().state, LooperState.recordingSection);
      song.jumpToBlock(0);
      expect(sec().state, isNot(LooperState.recordingSection));
      expect(sec().passBlock, isNull);
    });

    test('by default the pass takes whichever block comes next', () {
      transport.position = 2.0;
      sectioned.looperButtonPress(_looperId);
      expect(sec().passBlock!.kind, DrumBlockKind.chorus);
    });

    group('a detached block', () {
      // 4/4: verse 1-5, chorus 5-9, chorus 9-13, then the form loops.
      setUp(() => song.setForm(const DrumSongForm(enabled: true, blocks: [
            DrumSongBlock(kind: DrumBlockKind.verse, bars: 1),
            DrumSongBlock(kind: DrumBlockKind.chorus, bars: 1),
            DrumSongBlock(kind: DrumBlockKind.chorus, bars: 1),
          ])));

      /// A chorus loop of kb1: one C4 on its first beat.
      LoopTrack chorus() => LoopTrack(
            id: 'c',
            sourceSlotId: 'kb1',
            section: DrumBlockKind.chorus,
            lengthInBeats: 4,
            events: const [
              TimestampedMidiEvent(beatOffset: 0, status: _on, data1: 60, data2: 100),
              TimestampedMidiEvent(beatOffset: 1, status: _off, data1: 60, data2: 0),
            ],
          );

      /// The notes played from beat [from] to [to], as (key, beat).
      Future<List<(int, double)>> notesBetween(double from, double to) async {
        final played = <(int, double)>[];
        sectioned.onMidiPlayback = (track, status, key, vel) {
          if (status & 0xF0 == _on && vel > 0) played.add((key, transport.position));
        };
        for (var beat = from; beat < to; beat += 0.5) {
          await tickAt(beat);
        }
        sectioned.onMidiPlayback = null;
        return played;
      }

      test('plays its own copy; the other chorus keeps the part\'s', () async {
        sec().tracks.add(chorus());
        final second = song.form.blocks[2].id!;
        final copy = sectioned.detachBlock(_looperId, 'kb1', second).single;
        expect(copy.blockId, second);
        expect(copy.events, hasLength(2), reason: 'a copy of the part clip');
        sectioned.setLayerNotes(_looperId, copy.id, const [
          ClipNote(start: 0, length: 1, pitch: 64, velocity: 100),
        ]);

        transport.position = 1.0;
        sectioned.startPlayback(_looperId);
        expect(await notesBetween(1.0, 13.0), [(60, 5.0), (64, 9.0)]);
        expect(sec().tracks.firstWhere((t) => t.id == 'c').events.first.data1, 60,
            reason: 'the part clip was not touched');
      });

      test('tied back, it plays its part\'s clip again', () async {
        sec().tracks.add(chorus());
        final second = song.form.blocks[2].id!;
        sectioned.detachBlock(_looperId, 'kb1', second);
        sectioned.reattachBlock(_looperId, 'kb1', second);
        expect(sec().tracks.map((t) => t.id), ['c']);

        transport.position = 1.0;
        sectioned.startPlayback(_looperId);
        expect(await notesBetween(1.0, 13.0), [(60, 5.0), (60, 9.0)]);
      });

      test('a block keeps its name when the form is edited', () {
        final ids = song.form.blocks.map((b) => b.id).toList();
        song.setForm(song.form.withMoved(2, 0));
        expect(song.form.blocks.first.id, ids[2]);
        song.setForm(song.form.withDuplicated(0));
        final now = song.form.blocks.map((b) => b.id).toList();
        expect(now.toSet(), hasLength(4), reason: 'a copy gets a new name');
        expect(now.first, ids[2], reason: 'the original keeps its own');
      });

      test('is saved with its block', () {
        sec().tracks.add(chorus());
        final second = song.form.blocks[2].id!;
        sectioned.detachBlock(_looperId, 'kb1', second);
        final json = sectioned.toJson();
        final again = LooperEngine(transport, song: song)
          ..loadFromJson(json);
        addTearDown(again.dispose);
        expect(again.projectSession.tracks.map((t) => t.blockId), [null, second]);
      });
    });

    group('a named part', () {
      // 4/4: verse 1-5, "Verse B" 5-9, verse 9-13, then the form loops.
      const b = 'Verse B';
      final partB = SongPart(DrumBlockKind.verse, b);
      setUp(() => song.setForm(const DrumSongForm(enabled: true, blocks: [
            DrumSongBlock(kind: DrumBlockKind.verse, bars: 1),
            DrumSongBlock(kind: DrumBlockKind.verse, bars: 1, partName: b),
            DrumSongBlock(kind: DrumBlockKind.verse, bars: 1),
          ])));

      /// A verse loop of kb1 in the part named [name] (null: the verse's
      /// own), one [key] on its first beat.
      LoopTrack verse(String id, String? name, int key) => LoopTrack(
            id: id,
            sourceSlotId: 'kb1',
            section: DrumBlockKind.verse,
            partName: name,
            lengthInBeats: 4,
            events: [
              TimestampedMidiEvent(beatOffset: 0, status: _on, data1: key, data2: 100),
              TimestampedMidiEvent(beatOffset: 1, status: _off, data1: key, data2: 0),
            ],
          );

      /// The notes played from beat [from] to [to], as (key, beat).
      Future<List<(int, double)>> notesBetween(double from, double to) async {
        final played = <(int, double)>[];
        sectioned.onMidiPlayback = (track, status, key, vel) {
          if (status & 0xF0 == _on && vel > 0) played.add((key, transport.position));
        };
        for (var beat = from; beat < to; beat += 0.5) {
          await tickAt(beat);
        }
        sectioned.onMidiPlayback = null;
        return played;
      }

      test('plays its own clip; the other verses play the verse\'s', () async {
        sec().tracks
          ..add(verse('a', null, 60))
          ..add(verse('b', b, 64));
        transport.position = 1.0;
        sectioned.startPlayback(_looperId);
        expect(await notesBetween(1.0, 13.0), [(60, 1.0), (64, 5.0), (60, 9.0)]);
      });

      test('is a column of its own, and its cell waits for its block', () async {
        expect(song.parts, [SongPart.ofKind(DrumBlockKind.verse), partB]);
        sectioned.recordCell(_looperId, 'kb1', partB);
        expect(sec().passBlock?.block, 1);
        expect(sectioned.passCell(sec())?.part, partB);
      });

      test('renamed, its clips, chords and choice follow it', () {
        sec().tracks.add(verse('b', b, 64));
        sectioned.setRecordTarget(_looperId, free: false, part: partB);
        song.setChords(partB, [ChordBar(slots: ['Am'])]);

        expect(song.renamePart(partB, 'Bridge-ish'), isTrue);
        final renamed = SongPart(DrumBlockKind.verse, 'Bridge-ish');
        expect(song.form.blocks[1].part, renamed);
        expect(sec().tracks.single.part, renamed);
        expect(sec().recordPart, renamed);
        expect(song.chordsFor(renamed).single.slots, ['Am']);
        expect(song.chordsFor(partB), isEmpty);
      });

      test('a rename onto a part the form has is refused', () {
        expect(song.renamePart(partB, null), isFalse,
            reason: 'the verse\'s own part is still in the form');
        expect(song.form.blocks[1].part, partB);
      });

      test('its name is saved with its loops and the choice', () {
        sec().tracks.add(verse('b', b, 64));
        sectioned.setRecordTarget(_looperId, free: false, part: partB);
        final again = LooperEngine(transport, song: song)
          ..loadFromJson(sectioned.toJson());
        addTearDown(again.dispose);
        expect(again.projectSession.tracks.single.part, partB);
        expect(again.projectSession.recordPart, partB);
      });
    });

    test('a section loop plays only in its section, from each block start',
        () async {
      sectioned.setRecordTarget(_looperId,
          free: false, part: SongPart.ofKind(DrumBlockKind.chorus));
      transport.position = 2.0;
      sectioned.looperButtonPress(_looperId);
      playInto('kb1', 60, 9.0);
      await tickAt(13.0);

      final firedAt = <double>[];
      sectioned.onMidiPlayback = (track, status, key, vel) {
        if (status & 0xF0 == 0x90) firedAt.add(transport.position);
      };
      // The verse (13-21), then the next chorus (21-25), then the verse.
      for (var beat = 13.0; beat < 27.0; beat += 0.5) {
        await tickAt(beat);
      }
      expect(firedAt, [21.0]);
    });

    test('the free loop is still there, and ignores the form', () {
      sectioned.setRecordTarget(_looperId, free: true);
      transport.position = 1.0;
      sectioned.looperButtonPress(_looperId);
      expect(sec().state, LooperState.recording);
      playInto('kb1', 60, 2.0);
      transport.position = 5.0;
      sectioned.looperButtonPress(_looperId);
      expect(sec().tracks.single.section, isNull);
      expect(sec().tracks.single.lengthInBeats, 4.0);
    });

    test('no block of the section left before the ending: nothing armed', () {
      song.setForm(const DrumSongForm(enabled: true, blocks: [
        DrumSongBlock(kind: DrumBlockKind.verse, bars: 1),
        DrumSongBlock(kind: DrumBlockKind.ending),
      ]));
      sectioned.setRecordTarget(_looperId,
          free: false, part: SongPart.ofKind(DrumBlockKind.verse));
      transport.position = 6.0; // in the ending
      sectioned.looperButtonPress(_looperId);
      expect(sec().state, LooperState.idle);
      expect(sec().noBlockAhead, isTrue);
    });

    test('without a form the looper records free loops as before', () {
      song.setForm(const DrumSongForm());
      sectioned.setRecordTarget(_looperId,
          free: false, part: SongPart.ofKind(DrumBlockKind.chorus));
      transport.position = 1.0;
      sectioned.looperButtonPress(_looperId);
      expect(sec().state, LooperState.recording);
    });

    test('the section of a loop and the choice are saved', () async {
      sectioned.setRecordTarget(_looperId,
          free: false, part: SongPart.ofKind(DrumBlockKind.chorus));
      transport.position = 2.0;
      sectioned.looperButtonPress(_looperId);
      playInto('kb1', 60, 9.0);
      await tickAt(13.0);

      final reloaded = LooperEngine(transport, song: song)
        ..loadFromJson(sectioned.toJson());
      final s = reloaded.session(_looperId)!;
      expect(s.tracks.single.section, DrumBlockKind.chorus);
      expect((s.recordFree, s.recordPart), (false, SongPart.ofKind(DrumBlockKind.chorus)));
      reloaded.dispose();
    });
    group('a frozen generator line', () {
      // 4/4: verse 1-5, chorus 5-9, chorus 9-13, then the form loops.
      setUp(() => song.setForm(const DrumSongForm(enabled: true, blocks: [
            DrumSongBlock(kind: DrumBlockKind.verse, bars: 1),
            DrumSongBlock(kind: DrumBlockKind.chorus, bars: 1),
            DrumSongBlock(kind: DrumBlockKind.chorus, bars: 1),
          ])));

      /// A kick on each of [beats], in beats from the block's start.
      List<ClipNote> kicks(List<double> beats) => [
            for (final b in beats)
              ClipNote(start: b, length: 0.125, pitch: 36, velocity: 100, channel: 9),
          ];

      test('one clip per part, and a detached block where the fill differs', () {
        final outcome = sectioned.freezeLine('drums', [
          kicks([0, 2]),
          kicks([0, 2]),
          kicks([0, 2, 3, 3.5]), // the second chorus ends on a fill
        ])!;
        expect((outcome.clips, outcome.detached), (2, 1));
        expect(sectioned.isFrozenLine('drums'), isTrue);
        final layers = sectioned.lineLayers('drums');
        expect(layers.map((t) => t.section),
            [DrumBlockKind.verse, DrumBlockKind.chorus, DrumBlockKind.chorus]);
        expect(layers.last.blockId, song.form.blocks[2].id);
        expect(layers.every((t) => t.lengthInBeats == 4.0), isTrue);
        expect(splitNotes(layers.last.events, 4).notes.length, 4);
      });

      test('blocks that play the same notes share their part\'s clip', () {
        final outcome = sectioned.freezeLine(
            'drums', [kicks([0]), kicks([0, 2]), kicks([0, 2.0000001])])!;
        expect((outcome.clips, outcome.detached), (2, 0));
        expect(LooperEngine.sameNotes(kicks([0, 2]), kicks([2, 0])), isTrue,
            reason: 'order does not matter');
        expect(LooperEngine.sameNotes(kicks([0]), kicks([0.5])), isFalse);
      });

      test('a form that does not match is refused', () {
        expect(sectioned.freezeLine('drums', [kicks([0])]), isNull);
        expect(sectioned.isFrozenLine('drums'), isFalse);
      });

      test('undo takes the clips away and brings the kept ones back', () {
        final first = sectioned.freezeLine('drums', [kicks([0]), kicks([0]), kicks([0])])!;
        sectioned.unfreezeLine('drums');
        expect(sectioned.isFrozenLine('drums'), isFalse);
        expect(sectioned.lineLayers('drums').every((t) => t.muted), isTrue,
            reason: 'kept aside, muted');

        final again = sectioned.freezeLine('drums', [kicks([1]), kicks([1]), kicks([1])])!;
        expect(again.replaced.map((t) => t.id), first.made,
            reason: 'freezing again replaces the kept clips');
        sectioned.undoFreeze(again);
        expect(sectioned.isFrozenLine('drums'), isFalse);
        expect(sectioned.lineLayers('drums').map((t) => t.id), first.made);
      });

      test('kept clips play again, or are erased', () {
        sectioned.freezeLine('drums', [kicks([0]), kicks([0]), kicks([0])]);
        sectioned.unfreezeLine('drums');
        sectioned.replayKeptLine('drums');
        expect(sectioned.isFrozenLine('drums'), isTrue);
        expect(sectioned.lineLayers('drums').any((t) => t.muted), isFalse);

        sectioned.deleteKeptLine('drums');
        expect(sectioned.lineLayers('drums'), isNotEmpty,
            reason: 'a frozen line\'s clips are not kept aside');
        sectioned.unfreezeLine('drums');
        sectioned.deleteKeptLine('drums');
        expect(sectioned.lineLayers('drums'), isEmpty);
      });

      test('the frozen lines are saved with the project', () {
        sectioned.freezeLine('drums', [kicks([0]), kicks([0]), kicks([0])]);
        final reloaded = LooperEngine(transport, song: song)
          ..loadFromJson(sectioned.toJson());
        expect(reloaded.isFrozenLine('drums'), isTrue);
        expect(reloaded.lineLayers('drums').length, 2);
        reloaded.dispose();
      });
    });

  });
}
