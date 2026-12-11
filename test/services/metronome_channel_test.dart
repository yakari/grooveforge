// Tests for the channel the metronome clicks on: it must sound as
// percussion even without a Drum Generator, which used to be the only thing
// moving a channel to the GM drum bank — without it the click played piano
// notes on channel 10.

import 'package:flutter_test/flutter_test.dart';

import 'package:grooveforge/models/drum_generator_plugin_instance.dart';
import 'package:grooveforge/models/grooveforge_keyboard_plugin.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/rack_state.dart';
import 'package:grooveforge/services/transport_engine.dart';

/// A soundfont path the engine believes is loaded.
const _sf = '/data/soundfonts/default.sf2';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AudioEngine engine;
  late RackState rack;

  setUp(() {
    engine = AudioEngine()..loadedSoundfonts.add(_sf);
    // Every channel on the default soundfont, bank 0, as after start-up.
    for (final channel in engine.channels) {
      channel.soundfontPath = _sf;
    }
    rack = RackState(engine, TransportEngine(), AudioGraph());
  });

  tearDown(() async {
    await Future<void>.delayed(const Duration(milliseconds: 50));
    rack.dispose();
  });

  /// A keyboard on MIDI channel [channel] (1-based), on a melodic patch.
  GrooveForgeKeyboardPlugin keyboard(String id, int channel) =>
      GrooveForgeKeyboardPlugin(
        id: id,
        midiChannel: channel,
        soundfontPath: _sf,
      );

  test('without a Drum Generator, channel 10 moves to the drum bank', () {
    rack.addPlugin(keyboard('piano', 1));
    expect(engine.channels[9].bank, 0);

    expect(rack.metronomeChannel(), 9);
    expect(engine.channels[9].bank, 128);
    // The keyboard's own channel is left alone.
    expect(engine.channels[0].bank, 0);
  });

  test('a keyboard on channel 10 keeps its patch; the click borrows 16', () {
    rack.addPlugin(keyboard('piano', 10));

    expect(rack.metronomeChannel(), 15);
    expect(engine.channels[15].bank, 128);
    expect(engine.channels[9].bank, 0);
  });

  test('a Drum Generator lends its own channel', () {
    rack.addPlugin(DrumGeneratorPluginInstance(id: 'drums', midiChannel: 5));

    expect(rack.metronomeChannel(), 4);
    expect(engine.channels[9].bank, 0);
  });

  test('a channel with no soundfont behind it is skipped', () {
    engine.channels[9].soundfontPath = null;

    expect(rack.metronomeChannel(), 15);
  });
}
