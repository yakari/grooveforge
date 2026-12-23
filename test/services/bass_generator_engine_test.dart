// Tests for the Bass Generator engine, driven through the transport: the
// notes it sends to its instrument, and when.

import 'package:flutter_test/flutter_test.dart';

import 'package:grooveforge/models/bass_generator_plugin_instance.dart';
import 'package:grooveforge/models/chord_bar.dart';
import 'package:grooveforge/models/drum_song_form.dart';
import 'package:grooveforge/models/song_part.dart';
import 'package:grooveforge/services/bass_generator_engine.dart';
import 'package:grooveforge/services/song_structure.dart';
import 'package:grooveforge/services/transport_engine.dart';

/// A transport whose position the test moves.
class _FakeTransport extends TransportEngine {
  bool playing = false;
  double position = 0;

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
    notifyListeners();
  }

  @override
  void stop() {
    playing = false;
    notifyListeners();
  }
}

/// A note the engine sent: (slot, on?, key).
typedef Sent = (String, bool, int);

void main() {
  late _FakeTransport transport;
  late SongStructure song;
  late BassGeneratorEngine engine;
  late BassGeneratorPluginInstance bass;
  late List<Sent> sent;
  late List<String> targets;

  /// Plays from the transport start to [beat], ticking every 1/16 beat.
  void playTo(double beat) {
    if (!transport.playing) transport.play();
    while (transport.position < beat) {
      transport.position += 1 / 16;
      engine.tick();
    }
  }

  /// The keys started so far.
  List<int> started() => [for (final s in sent) if (s.$2) s.$3];

  setUp(() {
    transport = _FakeTransport();
    // Verse of 2 bars, then a 1-bar chorus, looping.
    song = SongStructure(transport)
      ..setForm(const DrumSongForm(enabled: true, blocks: [
        DrumSongBlock(kind: DrumBlockKind.verse, bars: 2),
        DrumSongBlock(kind: DrumBlockKind.chorus, bars: 1),
      ]))
      ..setChords(SongPart.ofKind(DrumBlockKind.verse), [
        ChordBar(slots: ['C']),
        ChordBar(slots: ['G']),
      ])
      ..setChords(SongPart.ofKind(DrumBlockKind.chorus), [ChordBar(slots: ['F'])]);
    engine = BassGeneratorEngine(transport, song);
    sent = [];
    engine.onNote = (slot, status, key, vel) =>
        sent.add((slot, status & 0xF0 == 0x90, key));
    // The instruments its MIDI OUT is cabled into, as the bridge reads them.
    targets = ['riff'];
    engine.targetsOf = (_) => targets;
    bass = BassGeneratorPluginInstance(id: 'bass');
    engine.ensureSession('bass', bass);
  });

  tearDown(() => engine.dispose());

  test('plays the chord of each bar on its instrument, in time', () {
    playTo(1.5);
    expect(started(), [36], reason: 'C on the downbeat');
    playTo(5.5);
    expect(started(), [36, 43]);
    playTo(9.5);
    expect(started(), [36, 43, 41], reason: 'the chorus plays F');
    expect(sent.every((s) => s.$1 == 'riff'), isTrue);
    // Every note but the last has ended.
    expect(sent.where((s) => !s.$2).length, 2);
  });

  test('silent without an instrument, inactive, or without chords', () {
    targets = [];
    engine.routingChanged();
    playTo(4);
    expect(sent, isEmpty);

    targets = ['riff'];
    engine.routingChanged();
    engine.setActive('bass', false);
    playTo(8);
    expect(sent, isEmpty);

    engine.setActive('bass', true);
    song.setChords(SongPart.ofKind(DrumBlockKind.chorus), const []);
    playTo(12.5);
    expect(started(), [43], reason: 'G in bar 2; the chorus has no chords');
  });

  test('stopping ends the notes sounding', () {
    playTo(2);
    expect(started(), [36]);
    transport.stop();
    expect(sent.last, ('riff', false, 36));
  });

  test('a new chord is heard from the next bar', () {
    playTo(2);
    song.setChords(SongPart.ofKind(DrumBlockKind.verse), [
      ChordBar(slots: ['D']),
      ChordBar(slots: ['A']),
    ]);
    playTo(5.5);
    expect(started(), [36, 45], reason: 'C was already playing; then A');
  });

  test('moving the bass to another instrument ends its note on the old one',
      () {
    playTo(2);
    targets = ['keys'];
    engine.routingChanged();
    expect(sent.last, ('riff', false, 36));
    playTo(5.5);
    expect(sent.last, ('keys', true, 43));
  });

  test('cabled into two instruments, both play every note', () {
    targets = ['riff', 'keys'];
    playTo(1.5);
    expect(sent, [('riff', true, 36), ('keys', true, 36)]);
    // Unplugging one ends its note there only.
    targets = ['keys'];
    engine.routingChanged();
    expect(sent.last, ('riff', false, 36));
    playTo(5.5);
    expect(sent.last, ('keys', true, 43));
  });
  test('frozen: silent, and its line written out block by block', () {
    final blocks = engine.freezeForm('bass')!;
    expect(blocks.length, 2);
    expect(blocks.first.first.pitch, 36, reason: 'C on the verse downbeat');
    expect(blocks.last.first.pitch, 41, reason: 'F in the chorus');
    expect(blocks.first.every((n) => n.start >= 0 && n.start < 8), isTrue);

    engine.isFrozen = (id) => id == 'bass';
    playTo(9.5);
    expect(sent, isEmpty);
  });
}
