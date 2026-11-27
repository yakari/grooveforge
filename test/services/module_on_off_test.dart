// Tests for switching a rack module on and off.
//
// Every module that can be switched off now has one power button, in its
// header, and it goes through RackState.isModuleOn / toggleModuleOn, as does
// a CC mapped to "bypass". Before, each kind of module had its own switch,
// and a bypass CC took the audio-effect path for everything that was not an
// initialised MIDI FX:
//   * on Jam Mode it wrote `__bypass`, which Jam never reads: the toast said
//     bypassed and Jam went on following the chords;
//   * on Xen it skipped the scale-lock sync: the toast said bypassed and the
//     keyboard went on snapping to the scale.

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge/models/gfpa_plugin_instance.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/cc_mapping_service.dart';
import 'package:grooveforge/services/rack_state.dart';
import 'package:grooveforge/services/transport_engine.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';

/// Runs [body] on a factory rack (a keyboard and a Xen), then disposes it.
Future<void> withRack(Future<void> Function(RackState rack) body) async {
  final rack = RackState(AudioEngine(), TransportEngine(), AudioGraph());
  rack.initDefaults();
  try {
    await body(rack);
  } finally {
    rack.dispose();
  }
}

GFpaPluginInstance _gfpa(String id, String pluginId,
        [Map<String, dynamic>? state]) =>
    GFpaPluginInstance(
      id: id,
      pluginId: pluginId,
      midiChannel: 0,
      state: state ?? {},
    );

/// Sends a CC mapped to the slot's "bypass" parameter, as a pedal would.
void _bypassCc(RackState rack, String slotId) =>
    rack.handleSlotParamCc(slotId, 'bypass', CcParamMode.toggle, 127);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    for (final name in ['reverb', 'arpeggiator']) {
      final yaml = await rootBundle.loadString('assets/plugins/$name.gfpd');
      GFDescriptorLoader.loadAndRegister(yaml, replace: true);
    }
  });

  test('a module without a switch has none', () async {
    await withRack((rack) async {
      expect(rack.isModuleOn('slot-0'), isNull, reason: 'keyboard');
      rack.addPlugin(_gfpa('voc', 'com.grooveforge.vocoder'));
      expect(rack.isModuleOn('voc'), isNull);
      rack.toggleModuleOn('slot-0'); // harmless
    });
  });

  test('an audio effect switches with __bypass', () async {
    await withRack((rack) async {
      rack.addPlugin(_gfpa('rev', 'com.grooveforge.reverb'));
      expect(rack.isModuleOn('rev'), isTrue);
      rack.toggleModuleOn('rev');
      expect(rack.isModuleOn('rev'), isFalse);
      final reverb = rack.plugins.last as GFpaPluginInstance;
      expect(reverb.state, containsPair('__bypass', true));
    });
  });

  test('a MIDI FX switches off and stops processing', () async {
    await withRack((rack) async {
      rack.addPlugin(_gfpa('arp', 'com.grooveforge.arpeggiator'));
      rack.toggleModuleOn('arp');
      expect(rack.isModuleOn('arp'), isFalse);
      expect(rack.isMidiFxBypassed('arp'), isTrue);
    });
  });

  test('Jam Mode: the button and a bypass CC both reach `enabled`', () async {
    await withRack((rack) async {
      rack.addPlugin(_gfpa('jam', 'com.grooveforge.jammode', {'enabled': true}));
      rack.toggleModuleOn('jam');
      expect(rack.isModuleOn('jam'), isFalse);
      rack.toggleModuleOn('jam');
      expect(rack.isModuleOn('jam'), isTrue);

      // The bug: a CC wrote `__bypass`, leaving `enabled` (what Jam reads)
      // untouched.
      _bypassCc(rack, 'jam');
      final jam = rack.plugins.last as GFpaPluginInstance;
      expect(jam.state['enabled'], isFalse);
    });
  });

  test('Xen: a bypass CC stops the snapping at once', () async {
    await withRack((rack) async {
      final xen = rack.plugins.whereType<GFpaPluginInstance>().single;
      rack.setXenEnabled(xen.id, enabled: true);
      expect(rack.xenScaleLocksForTest, isNotEmpty);

      // The bug: the CC flipped the flag the LED reads, but the keyboard's
      // scale lock was not released until something else re-synced it.
      _bypassCc(rack, xen.id);
      expect(rack.isModuleOn(xen.id), isFalse);
      expect(rack.xenScaleLocksForTest, isEmpty);
    });
  });

  test('Xen: the header button turns it back on', () async {
    await withRack((rack) async {
      final xen = rack.plugins.whereType<GFpaPluginInstance>().single;
      expect(rack.isModuleOn(xen.id), isFalse, reason: 'factory rack: off');
      rack.toggleModuleOn(xen.id);
      expect(rack.isModuleOn(xen.id), isTrue);
      expect(rack.xenScaleLocksForTest, isNotEmpty);
    });
  });
}
