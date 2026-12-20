// Tests for harmony links: the MIDI cables that carry chords and scales to
// and from Jam Mode and Xen (patch_harmony_links.dart).
//
// They are not stored in the audio graph: they are re-derived from each
// module's fields on every build. One failure is easy to hit and hard to see
// in review: a module left out of the derivation patches and sounds right,
// and draws nothing, so the patch view denies a link that is plainly in
// effect. The other is the kind of a cable: Jam Mode, Xen and keyboards all
// have the same MIDI jacks now, and only the modules at the ends say whether
// a cable plays notes, gives chords, hands out a scale, or does nothing.

import 'package:flutter_test/flutter_test.dart';

import 'package:grooveforge/models/audio_port_id.dart';
import 'package:grooveforge/models/autotune_pitch.dart';
import 'package:grooveforge/models/looper_plugin_instance.dart';
import 'package:grooveforge/models/drum_generator_plugin_instance.dart';
import 'package:grooveforge/models/bass_generator_plugin_instance.dart';
import 'package:grooveforge/models/gfpa_plugin_instance.dart';
import 'package:grooveforge/models/grooveforge_keyboard_plugin.dart';
import 'package:grooveforge/models/plugin_instance.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/rack_state.dart';
import 'package:grooveforge/services/transport_engine.dart';
import 'package:grooveforge/widgets/patch_cable_edits.dart';
import 'package:grooveforge/widgets/patch_cable_overlay.dart';
import 'package:grooveforge/widgets/patch_harmony_links.dart';

GFpaPluginInstance _module(
  String id,
  String pluginId, {
  String? master,
  List<String> targets = const [],
}) =>
    GFpaPluginInstance(
      id: id,
      pluginId: pluginId,
      masterSlotId: master,
      targetSlotIds: List.of(targets),
    );

GrooveForgeKeyboardPlugin _keyboard(String id) =>
    GrooveForgeKeyboardPlugin(id: id, midiChannel: 1);

/// The factory rack: keyboard `slot-0`, locked and retuned by Xen
/// `slot-xen-0`.
Future<void> _withFactoryRack(
  Future<void> Function(RackState rack, AudioGraph graph) body,
) async {
  final graph = AudioGraph();
  final rack = RackState(AudioEngine(), TransportEngine(), graph);
  rack.initDefaults();
  try {
    await body(rack, graph);
  } finally {
    rack.dispose();
  }
}

GFpaPluginInstance _xen(RackState rack) =>
    rack.plugins.firstWhere((p) => p.id == 'slot-xen-0') as GFpaPluginInstance;

void main() {
  group('derivation', () {
    test('Xen draws one cable per target', () {
      final cables = deriveHarmonyCables(<PluginInstance>[
        _module('xen', kXenPluginId, targets: ['kb', 'riff']),
      ]);
      expect(cables.map((c) => '${c.fromSlotId}>${c.toSlotId}'),
          ['xen>kb', 'xen>riff']);
      expect(cables.every((c) => c.fromPort == AudioPortId.midiOut), isTrue);
      expect(cables.every((c) => c.color == kXenLinkColor), isTrue);
    });

    test('Jam Mode draws its master and its targets, in purple', () {
      final cables = deriveHarmonyCables(<PluginInstance>[
        _module('jam', kJamModePluginId, master: 'a', targets: ['b', 'c']),
      ]);
      expect(cables.map((c) => '${c.fromSlotId}>${c.toSlotId}'),
          ['a>jam', 'jam>b', 'jam>c']);
      expect(cables.every((c) => c.color == kHarmonyLinkColor), isTrue);
    });

    test('the song chord grid as master draws no cable', () {
      final cables = deriveHarmonyCables(<PluginInstance>[
        _module('jam', kJamModePluginId, master: kJamSongMaster),
      ]);
      expect(cables, isEmpty);
    });

    test('the Audio Harmonizer draws its chord cable, the MIDI one does not',
        () {
      // The MIDI Harmonizer picks its chord keyboard in its panel: its MIDI
      // IN takes the notes it harmonizes.
      final cables = deriveHarmonyCables(<PluginInstance>[
        _module('ah', 'com.grooveforge.audio_harmonizer', master: 'kb'),
        _module('mh', 'com.grooveforge.harmonizer', master: 'kb'),
      ]);
      expect(cables.map((c) => '${c.fromSlotId}>${c.toSlotId}'), ['kb>ah']);
    });

    test('compares by value, so the painter can skip identical repaints', () {
      // Without this every fresh list differed from the last, and the patch
      // view repainted in a loop for as long as it was open.
      final rack = <PluginInstance>[
        _module('xen', kXenPluginId, targets: ['kb']),
      ];
      expect(deriveHarmonyCables(rack), deriveHarmonyCables(rack));
    });
  });

  group('what a MIDI cable is', () {
    final kb = _keyboard('kb');
    final jam = _module('jam', kJamModePluginId);
    final xen = _module('xen', kXenPluginId);
    final riff = _module('riff', kRiffPluginId);
    final autotune = _module('at', kAutotunePluginId);
    final theremin = _module('th', 'com.grooveforge.theremin');

    test('a keyboard into Jam Mode or Xen gives its chords', () {
      expect(midiCableKind(kb, jam), MidiCableKind.chord);
      expect(midiCableKind(kb, xen), MidiCableKind.chord);
    });

    test('Jam Mode or Xen into a keyboard hands out the scale', () {
      expect(midiCableKind(jam, kb), MidiCableKind.scale);
      expect(midiCableKind(xen, autotune), MidiCableKind.scale);
    });

    test('Riff follows the scale of Xen and of Jam Mode', () {
      expect(midiCableKind(xen, riff), MidiCableKind.scale);
      expect(midiCableKind(jam, riff), MidiCableKind.scale);
    });

    test('cables that carry nothing usable are refused', () {
      expect(midiCableKind(theremin, jam), MidiCableKind.none);
      expect(midiCableKind(kb, autotune), MidiCableKind.none,
          reason: 'the Autotune takes a scale, never notes');
    });

    test('between instruments, a MIDI cable still plays notes', () {
      expect(midiCableKind(kb, _keyboard('kb2')), MidiCableKind.notes);
      expect(midiCableKind(kb, riff), MidiCableKind.notes);
    });
  });

  group('patching on the factory rack', () {
    test('a keyboard into the Xen locking it is no loop', () async {
      await _withFactoryRack((rack, graph) async {
        final refusal = connectPatchCable(
          graph,
          rack,
          fromSlotId: 'slot-0',
          fromPort: AudioPortId.midiOut,
          toSlotId: 'slot-xen-0',
          toPort: AudioPortId.midiIn,
        );
        expect(refusal, isNull);
        expect(_xen(rack).masterSlotId, 'slot-0');
        expect(graph.connections, isEmpty,
            reason: 'a harmony link lives in the module, not the graph');
        expect(
          patchCableWouldLoop(
              graph, rack, 'slot-0', AudioPortId.midiOut, 'slot-xen-0'),
          isFalse,
        );
      });
    });

    test('unplugging the Xen cable frees the keyboard',
        () async {
      await _withFactoryRack((rack, graph) async {
        final cable = allPatchCables(graph, rack.plugins).single;
        expect(cable.fromSlotId, 'slot-xen-0');

        disconnectPatchCable(graph, rack, cable.id);

        expect(_xen(rack).targetSlotIds, isEmpty);
        expect(allPatchCables(graph, rack.plugins), isEmpty);
      });
    });

    test('plugging it back targets the keyboard again', () async {
      await _withFactoryRack((rack, graph) async {
        disconnectPatchCable(
            graph, rack, allPatchCables(graph, rack.plugins).single.id);

        final refusal = connectPatchCable(
          graph,
          rack,
          fromSlotId: 'slot-xen-0',
          fromPort: AudioPortId.midiOut,
          toSlotId: 'slot-0',
          toPort: AudioPortId.midiIn,
        );

        expect(refusal, isNull);
        expect(_xen(rack).targetSlotIds, ['slot-0']);
      });
    });

    test('Jam Mode cabled into Riff locks the guitar\'s channel', () async {
      final engine = AudioEngine();
      final graph = AudioGraph();
      final rack = RackState(engine, TransportEngine(), graph);
      rack.initDefaults();
      try {
        rack.addPlugin(_module('riff', kRiffPluginId)..midiChannel = 2);
        rack.addPlugin(_module('jam', kJamModePluginId, master: 'slot-0'));

        final refusal = connectPatchCable(
          graph,
          rack,
          fromSlotId: 'jam',
          fromPort: AudioPortId.midiOut,
          toSlotId: 'riff',
          toPort: AudioPortId.midiIn,
        );

        expect(refusal, isNull);
        expect(graph.connections, isEmpty,
            reason: 'a harmony link lives in the module, not the graph');
        expect(
          engine.gfpaJamEntries.value.map((e) => e.followerCh),
          contains(1),
          reason: 'Riff, on MIDI channel 2, follows the scale',
        );
      } finally {
        rack.dispose();
      }
    });
  });

  group('the generators\' MIDI OUT', () {
    final drums = DrumGeneratorPluginInstance(id: 'drums');
    final bass = BassGeneratorPluginInstance(id: 'bass');

    test('plays notes on instruments', () {
      final chip = GFpaPluginInstance(
          id: 'chip', pluginId: kChipPluginId, midiChannel: 4);
      final kb = GrooveForgeKeyboardPlugin(id: 'kb', midiChannel: 1);
      expect(midiCableKind(drums, chip), MidiCableKind.notes);
      expect(midiCableKind(bass, kb), MidiCableKind.notes);
    });

    test('is refused into what plays no notes', () {
      final jam = GFpaPluginInstance(
          id: 'jam', pluginId: kJamModePluginId, midiChannel: 0);
      final looper = LooperPluginInstance(id: 'looper');
      expect(midiCableKind(drums, jam), MidiCableKind.none);
      expect(midiCableKind(drums, bass), MidiCableKind.none);
      expect(midiCableKind(bass, looper), MidiCableKind.none);
    });
  });
}
