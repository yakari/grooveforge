// Tests for the MIDI Looper's recording model: no cables, one track per
// instrument that played during a pass, each replaying on its instrument.
//
// The looper reads the transport clock; a fake transport lets each test set
// the beat position by hand.

import 'package:flutter_test/flutter_test.dart';

import 'package:grooveforge/models/loop_track.dart';
import 'package:grooveforge/services/looper_engine.dart';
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
}
