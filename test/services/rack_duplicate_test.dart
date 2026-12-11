import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge/constants/soundfont_sentinels.dart';
import 'package:grooveforge/models/audio_port_id.dart';
import 'package:grooveforge/models/gfpa_plugin_instance.dart';
import 'package:grooveforge/models/grooveforge_keyboard_plugin.dart';
import 'package:grooveforge/models/keyboard_display_config.dart';
import 'package:grooveforge/models/looper_plugin_instance.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/rack_state.dart';
import 'package:grooveforge/services/transport_engine.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';

/// "Duplicate" in a module's header: a copy right under the original, with
/// its settings, on a free channel, without cables or CC mappings.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    final yaml = await rootBundle.loadString('assets/plugins/reverb.gfpd');
    GFDescriptorLoader.loadAndRegister(yaml, replace: true);
  });

  late AudioGraph graph;
  late RackState rack;

  setUp(() {
    graph = AudioGraph();
    rack = RackState(AudioEngine(), TransportEngine(), graph);
  });

  GrooveForgeKeyboardPlugin keyboard(String id, int channel) =>
      GrooveForgeKeyboardPlugin(
        id: id,
        midiChannel: channel,
        soundfontPath: kMidiControllerOnlySoundfont,
        keyboardConfig: const KeyboardDisplayConfig(keysToShow: 37),
      );

  test('the copy goes right under the original, on a free channel', () {
    rack.addPlugin(keyboard('kb', 1));
    rack.addPlugin(keyboard('other', 2));

    final result = rack.duplicatePlugin('kb');

    expect(result.outcome, DuplicateOutcome.done);
    final copy = result.copy! as GrooveForgeKeyboardPlugin;
    expect(rack.plugins.map((p) => p.id), ['kb', copy.id, 'other']);
    expect(copy.id, isNot('kb'));
    expect(copy.midiChannel, 3, reason: 'channels 1 and 2 are taken');
    expect(copy.soundfontPath, kMidiControllerOnlySoundfont);
    expect(copy.keyboardConfig?.keysToShow, 37);
  });

  test('an effect keeps its settings, in a map of its own', () {
    rack.addPlugin(GFpaPluginInstance(
      id: 'rev',
      pluginId: 'com.grooveforge.reverb',
      midiChannel: 0,
      state: {'mix': 0.3},
    ));

    final copy = rack.duplicatePlugin('rev').copy! as GFpaPluginInstance;

    expect(copy.pluginId, 'com.grooveforge.reverb');
    expect(copy.midiChannel, 0, reason: 'an effect has no channel');
    expect(copy.state['mix'], 0.3);
    copy.state['mix'] = 0.9;
    expect(
      (rack.plugins.first as GFpaPluginInstance).state['mix'],
      0.3,
      reason: 'changing the copy leaves the original alone',
    );
  });

  test('cables stay with the original', () {
    rack.addPlugin(keyboard('kb', 1));
    rack.addPlugin(keyboard('target', 2));
    graph.connect('kb', AudioPortId.midiOut, 'target', AudioPortId.midiIn);

    final copy = rack.duplicatePlugin('kb').copy!;

    expect(graph.connectionsFrom(copy.id), isEmpty);
    expect(graph.connectionsFrom('kb'), hasLength(1));
  });

  test('a renamed module gives its copy the name with a suffix', () {
    rack.addPlugin(keyboard('kb', 1));
    rack.renamePlugin('kb', 'Lead');

    final copy =
        rack.duplicatePlugin('kb', copyName: (n) => '$n (copy)').copy!;

    expect(copy.customName, 'Lead (copy)');
  });

  test('a folded module gives a folded copy', () {
    rack.addPlugin(keyboard('kb', 1));
    rack.setCollapsed('kb', collapsed: true);

    final copy = rack.duplicatePlugin('kb').copy!;

    expect(rack.isCollapsed(copy.id), isTrue);
  });

  test('no copy when every MIDI channel is taken', () {
    for (var ch = 1; ch <= 16; ch++) {
      rack.addPlugin(keyboard('kb$ch', ch));
    }

    final result = rack.duplicatePlugin('kb1');

    expect(result.outcome, DuplicateOutcome.noFreeChannel);
    expect(rack.plugins, hasLength(16));
  });

  test('hasPlugin tells whether a module type is in the rack', () {
    expect(rack.hasPlugin('com.grooveforge.reverb'), isFalse);
    rack.addPlugin(GFpaPluginInstance(
      id: 'rev',
      pluginId: 'com.grooveforge.reverb',
      midiChannel: 0,
    ));
    expect(rack.hasPlugin('com.grooveforge.reverb'), isTrue);
  });

  test('single modules do not offer it', () {
    expect(RackState.canDuplicate(LooperPluginInstance(id: 'l')), isFalse);
    for (final id in [
      'com.grooveforge.jammode',
      'com.grooveforge.stylophone',
      'com.grooveforge.theremin',
    ]) {
      expect(
        RackState.canDuplicate(
          GFpaPluginInstance(id: 's', pluginId: id, midiChannel: 0),
        ),
        isFalse,
        reason: id,
      );
    }
    expect(RackState.canDuplicate(keyboard('kb', 1)), isTrue);
  });
}
