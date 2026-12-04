// Tests for the cable-free MIDI Looper wiring: notes are recorded where the
// engine sounds them, under the instrument that plays them, and loops replay
// on that instrument without being recorded again.
//
// Riff plays through a sink the test can read, so the engine's real
// playNote / stopNote run without the native audio library.

import 'dart:typed_data';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';

import 'package:grooveforge/models/audio_port_id.dart';
import 'package:grooveforge/models/drum_generator_plugin_instance.dart';
import 'package:grooveforge/models/gfpa_plugin_instance.dart';
import 'package:grooveforge/models/grooveforge_keyboard_plugin.dart';
import 'package:grooveforge/models/looper_plugin_instance.dart';
import 'package:grooveforge/constants/soundfont_sentinels.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/looper_engine.dart';
import 'package:grooveforge/services/looper_rack_bridge.dart';
import 'package:grooveforge/services/rack_state.dart';
import 'package:grooveforge/services/transport_engine.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';

/// Collects what reaches the Riff guitars, as "on ch note vel" / "off ch note".
class _RecordingSink implements RiffMidiSink {
  final events = <String>[];

  @override
  void riffNoteOn(int channel, int note, int velocity) =>
      events.add('on $channel $note $velocity');

  @override
  void riffNoteOff(int channel, int note) => events.add('off $channel $note');

  @override
  void riffPitchBend(int channel, double bend) {}

  @override
  void riffControlChange(int channel, int controller, int value) {}

  @override
  void riffSetTuning(int channel, Float64List? centsOffsets) {}
}

/// A transport the test moves by hand.
class _FakeTransport extends TransportEngine {
  double position = 1.0;

  @override
  bool get isPlaying => true;

  @override
  double get positionInBeats => position;

  @override
  int get timeSigNumerator => 4;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Loaded once: rootBundle reads hang the second test in a file.
  setUpAll(() async {
    final yaml = await rootBundle.loadString('assets/plugins/riff.gfpd');
    GFPluginRegistry.instance
        .register(GFDescriptorPlugin(GFDescriptorLoader.parse(yaml)!));
  });

  late AudioEngine engine;
  late _RecordingSink sink;
  late _FakeTransport transport;
  late AudioGraph graph;
  late RackState rack;
  late LooperEngine looper;

  setUp(() {
    engine = AudioEngine();
    sink = _RecordingSink();
    transport = _FakeTransport();
    graph = AudioGraph();
    rack = RackState(engine, transport, graph);
    engine.riffSink = sink;
    looper = LooperEngine(transport);
    connectLooperToRack(rack, looper);
  });

  tearDown(() async {
    looper.dispose();
    // Let the rack's deferred note bookkeeping run before it goes.
    await Future<void>.delayed(const Duration(milliseconds: 50));
    rack.dispose();
  });

  /// Adds a Riff guitar on MIDI channel [channel] (1-based).
  GFpaPluginInstance addRiff(String id, int channel) {
    final riff =
        GFpaPluginInstance(id: id, pluginId: kRiffPluginId, midiChannel: channel);
    rack.addPlugin(riff);
    return riff;
  }

  test('the looper always sits at the top of the rack and stays there', () {
    addRiff('riff', 2);
    rack.addPlugin(LooperPluginInstance(id: 'loop'));
    expect(rack.plugins.first.id, 'loop');

    rack.reorderPlugins(0, 2); // try to move the looper down
    expect(rack.plugins.first.id, 'loop');
    rack.reorderPlugins(1, 0); // try to drop the guitar above it
    expect(rack.plugins.first.id, 'loop');
  });

  test('a note played on an instrument is recorded under that instrument', () {
    addRiff('riff', 2);
    rack.addPlugin(LooperPluginInstance(id: 'loop'));
    looper.ensureSession('loop');
    looper.startRecording('loop');

    engine.playNote(channel: 1, key: 52, velocity: 90);
    transport.position = 1.5;
    engine.stopNote(channel: 1, key: 52);
    transport.position = 5.0;
    looper.stopRecording('loop');

    final track = looper.session('loop')!.tracks.single;
    expect(track.sourceSlotId, 'riff');
    expect(track.events.map((e) => '${e.status} ${e.data1}'),
        ['${0x91} 52', '${0x81} 52']);
  });

  test('a replayed loop plays on its instrument and is not recorded again',
      () {
    addRiff('riff', 2);
    rack.addPlugin(LooperPluginInstance(id: 'loop'));
    looper.ensureSession('loop');
    looper.startRecording('loop');
    engine.playNote(channel: 1, key: 52, velocity: 90);
    transport.position = 5.0;
    looper.stopRecording('loop');
    sink.events.clear();

    // Overdub while the loop's note replays: the replay must not come back.
    looper.startRecording('loop');
    looper.onMidiPlayback!(
        looper.session('loop')!.tracks.single, 0x90, 52, 90);
    expect(sink.events, ['on 1 52 90']);
    transport.position = 9.0;
    looper.stopRecording('loop');
    expect(looper.session('loop')!.tracks, hasLength(1));
  });

  test('a loop moved to another instrument replays there', () {
    addRiff('riff', 2);
    addRiff('bass', 3);
    rack.replayLoopNote('bass', 0x91, 40, 100);
    expect(sink.events, ['on 2 40 100']);
  });

  test('a track whose instrument is gone stays silent', () {
    rack.replayLoopNote('gone', 0x90, 40, 100);
    expect(sink.events, isEmpty);
  });

  test('drums and MIDI-only keyboards are not recordable', () {
    final riff = addRiff('riff', 2);
    final drums = DrumGeneratorPluginInstance(id: 'drums', midiChannel: 10);
    final controller = GrooveForgeKeyboardPlugin(
      id: 'ctl',
      midiChannel: 1,
      soundfontPath: kMidiControllerOnlySoundfont,
    );
    rack.addPlugin(drums);
    rack.addPlugin(controller);
    expect(rack.isLoopableInstrument(riff), isTrue);
    expect(rack.isLoopableInstrument(drums), isFalse);
    expect(rack.isLoopableInstrument(controller), isFalse);
  });

  test('a MIDI-only keyboard records the instrument it drives', () {
    addRiff('riff', 2);
    rack.addPlugin(GrooveForgeKeyboardPlugin(
      id: 'ctl',
      midiChannel: 1,
      soundfontPath: kMidiControllerOnlySoundfont,
    ));
    graph.connect('ctl', AudioPortId.midiOut, 'riff', AudioPortId.midiIn);
    rack.addPlugin(LooperPluginInstance(id: 'loop'));
    looper.ensureSession('loop');
    looper.startRecording('loop');

    // The keyboard's own channel stays silent; the guitar sounds.
    engine.playNote(channel: 0, key: 60, velocity: 80);
    engine.playNote(channel: 1, key: 60, velocity: 80);
    transport.position = 5.0;
    looper.stopRecording('loop');

    expect(looper.session('loop')!.tracks.map((t) => t.sourceSlotId), ['riff']);
  });

  test('removing the looper drops its session', () {
    rack.addPlugin(LooperPluginInstance(id: 'loop'));
    looper.ensureSession('loop');
    rack.removePlugin('loop');
    expect(looper.session('loop'), isNull);
    expect(rack.looperSlotId, isNull);
  });
}
