// Tests for the return path of a MIDI FX chain.
//
// A keyboard cabled into a MIDI FX hears what comes out of it, with no
// cable back: the FX's free MIDI OUT returns the notes to the keyboard. The
// patch view draws that return as a dashed cable. It can also be cabled by
// hand, back into the keyboard, which the loop check used to refuse; with
// a second cable into another instrument, both play the FX's notes. These
// tests plug the cables the way the patch view does and play notes through
// the rack.

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';

import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';
import 'package:grooveforge/audio/routing_plan.dart' show BackendCapabilities;
import 'package:grooveforge/models/audio_port_id.dart';
import 'package:grooveforge/models/gfpa_plugin_instance.dart';
import 'package:grooveforge/models/grooveforge_keyboard_plugin.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/rack_state.dart';
import 'package:grooveforge/services/transport_engine.dart';
import 'package:grooveforge/widgets/patch_cable_edits.dart';

/// A keyboard [kb] (channel 1), a keyboard [kb2] (channel 2) and two
/// transposers, [tr] (+7, a fifth) and [tr2] (+12, an octave).
class _Rack {
  _Rack(this.engine, this.graph, this.rack);

  final AudioEngine engine;
  final AudioGraph graph;
  final RackState rack;

  /// Every note-on an instrument sounded, as (slot, pitch).
  final voiced = <(String, int)>[];

  /// Plugs a MIDI cable from [from]'s MIDI OUT into [to]'s MIDI IN, as the
  /// patch view does. Returns why it was refused, or null.
  PatchRefusal? cable(String from, String to) => connectPatchCable(
        graph,
        rack,
        fromSlotId: from,
        fromPort: AudioPortId.midiOut,
        toSlotId: to,
        toPort: AudioPortId.midiIn,
        caps: BackendCapabilities.jack,
      );

  /// Plays a C on [slotId]'s screen, and returns the pitches it plays
  /// itself (what comes back through its MIDI FX, or its own note).
  List<int> play(String slotId) => [
        for (final e in rack.applyMidiFxToNote(
          sourceSlotId: slotId,
          channel: slotId == 'kb' ? 0 : 1,
          note: 60,
          velocity: 100,
          transport: GFTransportContext.stopped,
        ))
          if (e.isNoteOn) e.data1,
      ];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Loaded once: rootBundle reads hang the second test in a file.
  setUpAll(() async {
    GFDescriptorLoader.registerBuiltinNodes();
    GFDescriptorLoader.registerBuiltinMidiNodes();
    final yaml = await rootBundle.loadString('assets/plugins/transposer.gfpd');
    GFPluginRegistry.instance
        .register(GFMidiDescriptorPlugin(GFDescriptorLoader.parse(yaml)!));
  });

  Future<_Rack> buildRack() async {
    final engine = AudioEngine();
    final graph = AudioGraph();
    final rack = RackState(engine, TransportEngine(), graph);
    rack.addPlugin(GrooveForgeKeyboardPlugin(id: 'kb', midiChannel: 1));
    rack.addPlugin(GrooveForgeKeyboardPlugin(id: 'kb2', midiChannel: 2));
    for (final id in ['tr', 'tr2']) {
      rack.addPlugin(GFpaPluginInstance(
          id: id, pluginId: 'com.grooveforge.transposer', midiChannel: 0));
    }
    await Future<void>.delayed(Duration.zero);
    rack.midiFxInstanceForSlot('tr')!.setParameter(0, 31 / 48); // +7
    rack.midiFxInstanceForSlot('tr2')!.setParameter(0, 36 / 48); // +12
    // Muted: the notes are still reported, without reaching a synth.
    for (final ch in [0, 1]) {
      engine.channels[ch].isMuted.value = true;
    }
    final r = _Rack(engine, graph, rack);
    rack.onSlotNoteVoiced = (slotId, status, key, velocity) {
      if (status & 0xF0 == 0x90 && velocity > 0) r.voiced.add((slotId, key));
    };
    addTearDown(rack.dispose);
    return r;
  }

  test('a free MIDI OUT is a return path back to the keyboard', () async {
    final r = await buildRack();
    expect(r.cable('kb', 'tr'), isNull);
    expect(r.cable('tr', 'tr2'), isNull);

    // Drawn from the last FX of the chain to the keyboard that feeds it.
    expect(r.rack.midiReturnPaths(), [('tr2', 'kb')]);
    expect(r.play('kb'), [79], reason: 'C, a fifth up, an octave up');
  });

  test('a MIDI FX cabled back into its keyboard plays as the return path',
      () async {
    final r = await buildRack();
    expect(r.cable('kb', 'tr'), isNull);

    expect(r.cable('tr', 'kb'), isNull,
        reason: 'no note goes round: the keyboard passes none of them on');
    expect(r.rack.midiReturnPaths(), isEmpty,
        reason: 'the cable replaces the dashed return');
    expect(r.play('kb'), [67], reason: 'the fifth only, not the C as well');
  });

  test('cabled back and into another keyboard, both play the FX', () async {
    final r = await buildRack();
    r.cable('kb', 'tr');
    r.cable('tr', 'kb');
    r.cable('tr', 'kb2');

    expect(r.play('kb'), [67]);
    expect(r.voiced, [('kb2', 67)]);
  });

  test('into another keyboard only, the keyboard keeps its own notes',
      () async {
    final r = await buildRack();
    r.cable('kb', 'tr');
    r.cable('tr', 'kb2');

    expect(r.rack.midiReturnPaths(), isEmpty);
    expect(r.play('kb'), [60], reason: 'nothing comes back');
    expect(r.voiced, [('kb2', 67)]);
  });

  test('two keyboards on one FX, cabled back into one: it plays them all',
      () async {
    final r = await buildRack();
    r.cable('kb', 'tr');
    r.cable('kb2', 'tr');
    expect(r.rack.midiReturnPaths(), [('tr', 'kb'), ('tr', 'kb2')],
        reason: 'each keyboard gets its notes back');
    r.cable('tr', 'kb');

    // kb2's notes go where the cable goes: into kb. Nothing comes back
    // to kb2, which plays its own C.
    expect(r.play('kb2'), [60]);
    expect(r.voiced, [('kb', 67)]);
    expect(r.play('kb'), [67]);
  });

  test('a loop between MIDI FX is still refused', () async {
    final r = await buildRack();
    expect(r.cable('tr', 'tr2'), isNull);
    expect(r.cable('tr2', 'tr'), isA<PatchCycleRefusal>());
  });

  test('a cable back into the keyboard leaves the processing order alone',
      () async {
    final r = await buildRack();
    r.cable('kb', 'tr');
    r.cable('tr', 'kb');
    expect(r.graph.topologicalOrder(['tr', 'kb', 'kb2', 'tr2']),
        ['kb', 'kb2', 'tr2', 'tr'],
        reason: 'kb before tr; the cable back orders nothing');
  });
}
