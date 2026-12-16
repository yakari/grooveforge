// Tests for the stereo audio jack.
//
// The audio jacks used to come in left and right pairs, but only the left
// cable ever carried sound (both channels of it) and the right one did
// nothing; the rules that refuse a cable only looked at left cables too,
// so whether a patch was refused depended on the order it was cabled in
// (issue #32). Each module now has one stereo AUDIO IN and AUDIO OUT, and
// the MIDI FX, which make no sound, have no audio jack at all.

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';

import 'package:grooveforge/models/audio_graph_connection.dart';
import 'package:grooveforge/models/audio_port_id.dart';
import 'package:grooveforge/models/gfpa_plugin_instance.dart';
import 'package:grooveforge/models/grooveforge_keyboard_plugin.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/widgets/rack/slot_back_panel_widget.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';

/// The MIDI FX descriptors shipped with the app.
const _midiFx = [
  'arpeggiator',
  'chord_expand',
  'gate',
  'harmonizer',
  'microtone',
  'transposer',
  'velocity_curve',
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// The plugin id each descriptor file registers, by file name.
  final ids = <String, String>{};

  setUpAll(() async {
    for (final name in [..._midiFx, 'reverb']) {
      final yaml = await rootBundle.loadString('assets/plugins/$name.gfpd');
      GFDescriptorLoader.loadAndRegister(yaml, replace: true);
      ids[name] = RegExp(r'^id: "([^"]+)"', multiLine: true)
          .firstMatch(yaml)!
          .group(1)!;
    }
  });

  test('a MIDI FX has MIDI jacks only: it makes no sound', () {
    for (final name in _midiFx) {
      final fx = GFpaPluginInstance(
          id: 'fx', pluginId: ids[name]!, midiChannel: 0, state: {});
      expect(SlotBackPanelWidget.portsFor(fx),
          [AudioPortId.midiIn, AudioPortId.midiOut],
          reason: name);
    }
  });

  test('an effect has one stereo jack each way, an instrument one out', () {
    final reverb = GFpaPluginInstance(
        id: 'rev', pluginId: ids['reverb']!, midiChannel: 0, state: {});
    expect(SlotBackPanelWidget.portsFor(reverb),
        [AudioPortId.audioIn, AudioPortId.audioOut]);
    final keyboard = GrooveForgeKeyboardPlugin(id: 'kb', midiChannel: 1);
    expect(
        SlotBackPanelWidget.portsFor(keyboard)
            .where((p) => !p.isMidi),
        [AudioPortId.audioOut]);
  });

  test('a stereo cable is saved under the old left names', () {
    // So a project saved now still opens in a version from before.
    final cable = AudioGraphConnection.create(
      fromSlotId: 'kb',
      fromPort: AudioPortId.audioOut,
      toSlotId: 'rev',
      toPort: AudioPortId.audioIn,
    );
    expect(cable.toJson(), {
      'fromSlotId': 'kb',
      'fromPort': 'audioOutL',
      'toSlotId': 'rev',
      'toPort': 'audioInL',
    });
    expect(cable.id, 'kb:audioOutL>rev:audioInL');
    final back = AudioGraphConnection.fromJson(cable.toJson());
    expect(back.fromPort, AudioPortId.audioOut);
    expect(back.toPort, AudioPortId.audioIn);
  });

  test('a right-channel cable left in a file is skipped on load', () {
    final graph = AudioGraph()
      ..loadFromJson({
        'connections': [
          {
            'fromSlotId': 'kb',
            'fromPort': 'audioOutL',
            'toSlotId': 'rev',
            'toPort': 'audioInL',
          },
          {
            'fromSlotId': 'kb',
            'fromPort': 'audioOutR',
            'toSlotId': 'rev',
            'toPort': 'audioInR',
          },
        ],
      });
    expect(graph.connections.map((c) => c.id), ['kb:audioOutL>rev:audioInL']);
  });
}
