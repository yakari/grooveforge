// A MIDI FX's Scale Lock locks to the scale of the keyboard it plays for,
// and only when something sets one there.
//
// A user set a MIDI Harmonizer voice an octave down with Scale Lock on and
// nothing patched: C4 gave C3, but C#4 gave C3 too. The lock read channel 1
// whenever the FX had no chord source, so it snapped to the scale another
// keyboard was locked to. No bundled MIDI FX has a Scale Lock any more, but
// a user's `.gfpd` module can bind one (see locked_chord_gfpd.dart).

import 'package:flutter_test/flutter_test.dart';

import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';
import 'package:grooveforge/models/gfpa_plugin_instance.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/rack_state.dart';
import 'package:grooveforge/services/transport_engine.dart';

import '../support/locked_chord_gfpd.dart';

/// The pitch classes of C major.
const _cMajor = {0, 2, 4, 5, 7, 9, 11};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    GFDescriptorLoader.registerBuiltinNodes();
    GFDescriptorLoader.registerBuiltinMidiNodes();
    GFPluginRegistry.instance.register(
        GFMidiDescriptorPlugin(GFDescriptorLoader.parse(kLockedChordGfpd)!));
  });

  /// A rack with a keyboard on channel 1 locked to C major, a second
  /// keyboard on channel 2 and a chord expander playing minor chords with
  /// Scale Lock on, fed by the second keyboard.
  Future<(AudioEngine, RackState)> buildRack() async {
    final engine = AudioEngine();
    final rack = RackState(engine, TransportEngine(), AudioGraph());
    rack.addPlugin(GFpaPluginInstance(
        id: 'kb1', pluginId: 'com.grooveforge.keyboard', midiChannel: 1));
    rack.addPlugin(GFpaPluginInstance(
        id: 'kb2', pluginId: 'com.grooveforge.keyboard', midiChannel: 2));
    rack.addPlugin(GFpaPluginInstance(
      id: 'harm',
      pluginId: kLockedChordId,
      targetSlotIds: ['kb2'],
    ));
    await Future<void>.delayed(Duration.zero);

    final plugin = rack.midiFxInstanceForSlot('harm')!;
    void set(String id, double physical) {
      final p = plugin.descriptor.parameters.firstWhere((e) => e.id == id);
      plugin.setParameter(p.paramId, (physical - p.min) / (p.max - p.min));
    }

    set('chord_type', 1); // minor: the third is not in C major
    set('snap_to_scale', 1);

    // Keyboard 1 keeps its own scale lock, on C major.
    engine.channels[0].isScaleLocked.value = true;
    engine.channels[0].validPitchClasses.value = _cMajor;
    return (engine, rack);
  }

  /// The notes that come out when [note] is played on keyboard 2.
  List<int> play(RackState rack, int note) => rack
      .applyMidiFxToNote(
        sourceSlotId: 'kb2',
        channel: 1,
        note: note,
        velocity: 100,
        transport: GFTransportContext.stopped,
      )
      .map((e) => e.data1)
      .toList();

  test('with no scale on its keyboard, the lock leaves the voices alone',
      () async {
    final (_, rack) = await buildRack();
    expect(play(rack, 60), [60, 63, 67],
        reason: 'the minor third stays Eb, not the D of keyboard 1 scale');
    rack.dispose();
  });

  test('with its keyboard locked, the voices snap to that scale', () async {
    final (engine, rack) = await buildRack();
    engine.channels[1].isScaleLocked.value = true;
    engine.channels[1].validPitchClasses.value = _cMajor;
    // Eb is not in C major: down-first, it snaps to D.
    expect(play(rack, 60), [60, 62, 67]);
    rack.dispose();
  });
}
