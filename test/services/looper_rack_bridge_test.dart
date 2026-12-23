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
import 'package:grooveforge/models/bass_generator_plugin_instance.dart';
import 'package:grooveforge/models/drum_generator_plugin_instance.dart';
import 'package:grooveforge/models/gfpa_plugin_instance.dart';
import 'package:grooveforge/models/grooveforge_keyboard_plugin.dart';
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

  test('every project has its looper, outside the rack', () {
    expect(looper.session(kProjectLooperId), isNotNull);
    expect(rack.plugins, isEmpty);
    // A new project clears it, but never removes it.
    looper.removeSession(kProjectLooperId);
    expect(looper.projectSession.tracks, isEmpty);
    // A project file without loops still has one.
    looper.loadFromJson(const {});
    expect(looper.session(kProjectLooperId), isNotNull);
  });

  test('a note played on an instrument is recorded under that instrument', () {
    addRiff('riff', 2);
    looper.startRecording(kProjectLooperId);

    engine.playNote(channel: 1, key: 52, velocity: 90);
    transport.position = 1.5;
    engine.stopNote(channel: 1, key: 52);
    transport.position = 5.0;
    looper.stopRecording(kProjectLooperId);

    final track = looper.session(kProjectLooperId)!.tracks.single;
    expect(track.sourceSlotId, 'riff');
    expect(track.events.map((e) => '${e.status} ${e.data1}'),
        ['${0x91} 52', '${0x81} 52']);
  });

  test('a replayed loop plays on its instrument and is not recorded again',
      () {
    addRiff('riff', 2);
    looper.startRecording(kProjectLooperId);
    engine.playNote(channel: 1, key: 52, velocity: 90);
    transport.position = 5.0;
    looper.stopRecording(kProjectLooperId);
    sink.events.clear();

    // Overdub while the loop's note replays: the replay must not come back.
    looper.startRecording(kProjectLooperId);
    looper.onMidiPlayback!(
        looper.session(kProjectLooperId)!.tracks.single, 0x90, 52, 90);
    expect(sink.events, ['on 1 52 90']);
    transport.position = 9.0;
    looper.stopRecording(kProjectLooperId);
    expect(looper.session(kProjectLooperId)!.tracks, hasLength(1));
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
    looper.startRecording(kProjectLooperId);

    // The keyboard's own channel stays silent; the guitar sounds.
    engine.playNote(channel: 0, key: 60, velocity: 80);
    engine.playNote(channel: 1, key: 60, velocity: 80);
    transport.position = 5.0;
    looper.stopRecording(kProjectLooperId);

    expect(looper.session(kProjectLooperId)!.tracks.map((t) => t.sourceSlotId), ['riff']);
  });

  test('removing an instrument keeps the looper', () {
    addRiff('riff', 2);
    rack.removePlugin('riff');
    expect(looper.session(kProjectLooperId), isNotNull);
  });
  test('a frozen generator line replays where its MIDI OUT is cabled', () {
    addRiff('riff', 2);
    rack.addPlugin(DrumGeneratorPluginInstance(id: 'drums', midiChannel: 10));
    rack.addPlugin(BassGeneratorPluginInstance(id: 'bass'));
    // A bass cabled nowhere is silent, like the generator itself.
    rack.replayLoopNote('bass', 0x90, 40, 100);
    expect(sink.events, isEmpty);

    graph.connect('bass', AudioPortId.midiOut, 'riff', AudioPortId.midiIn);
    graph.connect('drums', AudioPortId.midiOut, 'riff', AudioPortId.midiIn);
    rack.replayLoopNote('bass', 0x90, 40, 100);
    rack.replayLoopNote('drums', 0x99, 36, 110);
    expect(sink.events, ['on 1 40 100', 'on 1 36 110']);
  });
}
