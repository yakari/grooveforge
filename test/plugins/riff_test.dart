// Contract and routing tests for Riff, the modelled guitar.
//
// The guitar is driven through four layers edited separately: the
// descriptor, the C++ pool that receives its parameters by string id, the
// CC registry that points a pedal at a parameter by number, and the engine
// that routes a channel's MIDI to the right slot. A name one side does not
// recognise is silently ignored — the knob turns and nothing happens — so
// these tests read the native source and check the names line up, and drive
// the real engine to check where the notes go.
//
// The sound itself is measured by native_audio/gf_riff_smoke_test.c, and the
// native pool by native_audio/gf_riff_pool_smoke_test.c.

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge/constants/soundfont_sentinels.dart';
import 'package:grooveforge/models/audio_port_id.dart';
import 'package:grooveforge/models/gfpa_plugin_instance.dart';
import 'package:grooveforge/models/grooveforge_keyboard_plugin.dart';
import 'package:grooveforge/models/looper_plugin_instance.dart';
import 'package:grooveforge/models/plugin_instance.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/cc_mapping_service.dart';
import 'package:grooveforge/services/cc_param_registry.dart';
import 'package:grooveforge/services/rack_state.dart';
import 'package:grooveforge/services/transport_engine.dart';
import 'package:grooveforge/widgets/patch_cable_edits.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';

/// Records what the engine hands to the guitar.
class _RecordingSink implements RiffMidiSink {
  final events = <String>[];

  @override
  void riffNoteOn(int channel, int note, int velocity) =>
      events.add('on $channel $note $velocity');

  @override
  void riffNoteOff(int channel, int note) => events.add('off $channel $note');

  @override
  void riffPitchBend(int channel, double bend) =>
      events.add('bend $channel ${bend.toStringAsFixed(2)}');

  @override
  void riffControlChange(int channel, int controller, int value) =>
      events.add('cc $channel $controller $value');

  /// Logged as the cents of E4 (MIDI 64), the note Rast lowers on a C tonic.
  @override
  void riffSetTuning(int channel, Float64List? centsOffsets) => events.add(
      centsOffsets == null
          ? 'tune $channel off'
          : 'tune $channel ${centsOffsets[64].round()}');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Loaded once: rootBundle reads hang the second test in a file.
  late GFPluginDescriptor descriptor;

  setUpAll(() async {
    final yaml = await rootBundle.loadString('assets/plugins/riff.gfpd');
    final parsed = GFDescriptorLoader.parse(yaml);
    expect(parsed, isNotNull, reason: 'riff.gfpd must parse cleanly');
    descriptor = parsed!;
    GFPluginRegistry.instance.register(GFDescriptorPlugin(descriptor));
  });

  final pool = File(
    'packages/flutter_vst3/dart_vst_host/native/src/gfpa_riff.cpp',
  ).readAsStringSync();
  final dsp = File(
    'packages/flutter_vst3/dart_vst_host/native/src/gfpa_dsp.cpp',
  ).readAsStringSync();

  group('descriptor', () {
    test('is an instrument with fixed parameter ids', () {
      expect(descriptor.type, GFPluginType.instrument);
      // paramId values are stored in saved projects: never renumber these.
      final ids = {for (final p in descriptor.parameters) p.paramId: p.id};
      expect(ids, {
        0: 'palm_mute',
        1: 'pick_pos',
        2: 'attack',
        3: 'pickup',
        4: 'pickup_type',
        5: 'tone',
        6: 'sustain',
        7: 'bend_range',
        8: 'level',
        9: 'legato',
        10: 'legato_overlap',
        11: 'pedal_sustain',
        12: 'feedback',
        13: 'fb_harmonic',
        14: 'pick_noise',
        15: 'fret_mute',
        16: 'ghost_velocity',
        17: 'fret_buzz',
        18: 'finger_noise',
        19: 'finger_slide',
        20: 'slide_auto',
        21: 'guitar',
        22: 'body',
        23: 'noises_only',
        24: 'noise_samples',
        25: 'hd',
      });
    });

    test('every parameter is one the native guitar recognises', () {
      for (final p in descriptor.parameters) {
        expect(pool, contains('strcmp(id, "${p.id}")'),
            reason: '${p.id} would be silently ignored by the native guitar');
      }
    });

    test('the native side creates the guitar under this id', () {
      expect(dsp, contains('id == "$kRiffPluginId"'));
    });

    test('pickup options follow the native enum', () {
      final header = File('native_audio/gf_riff.h').readAsStringSync();
      List<String>? options(String id) =>
          descriptor.parameters.firstWhere((p) => p.id == id).options;
      expect(options('pickup'), ['Neck', 'Middle', 'Bridge', 'Neck+Bridge']);
      expect(
        header,
        matches(RegExp(r'GF_RIFF_PICKUP_NECK = 0,[^\n]*\n\s*GF_RIFF_PICKUP_MIDDLE,'
            r'[^\n]*\n\s*GF_RIFF_PICKUP_BRIDGE,[^\n]*\n\s*GF_RIFF_PICKUP_NECK_BRIDGE,')),
      );
      expect(options('pickup_type'), ['Single coil', 'Humbucker']);
    });

    test('guitar options follow the native enum', () {
      final header = File('native_audio/gf_riff.h').readAsStringSync();
      final guitar = descriptor.parameters.firstWhere((p) => p.id == 'guitar');
      expect(guitar.options, ['Electric', 'Folk', 'Classical']);
      expect(
        header,
        matches(RegExp(r'GF_RIFF_GUITAR_ELECTRIC = 0,[^\n]*\n\s*GF_RIFF_GUITAR_FOLK,'
            r'[^\n]*\n\s*GF_RIFF_GUITAR_CLASSICAL,')),
      );
    });

    test('pickups show on the electric, the body on simulated acoustics', () {
      final guitar = descriptor.groups.firstWhere((g) => g.label == 'Guitar');
      final blocks = {for (final b in guitar.effectiveBlocks) b.label: b};
      bool shows(String block, double guitar, double hd) =>
          blocks[block]!.isVisible(
            (id) => switch (id) {
              'guitar' => guitar,
              'hd' => hd,
              _ => null,
            },
          );
      expect(shows('Pickups', 0, 0), isTrue);
      expect(shows('Pickups', 1, 0), isFalse);
      expect(shows('Body', 0, 0), isFalse);
      expect(shows('Body', 2, 0), isTrue);
      expect(
        shows('Body', 1, 1),
        isFalse,
        reason: 'recorded strings carry their own body',
      );
    });

    test('recorded strings are a choice locked off on the electric', () {
      final strings = descriptor.groups
          .expand((g) => g.controls)
          .firstWhere((c) => c.paramId == 'hd');
      expect(strings.type, GFControlType.selector);
      expect(strings.options, ['Simulated', 'Recorded']);
      double? locked(double guitar) =>
          strings.lockedValue((id) => id == 'guitar' ? guitar : null);
      expect(locked(0), 0);
      expect(locked(1), isNull);
      expect(locked(2), isNull);
    });

    test('the panel uses every parameter, with switches as pads', () {
      expect(descriptor.uiLayout, GFUiLayout.panel);
      final shown = {
        for (final c in descriptor.groups.expand((g) => g.controls)) c.paramId,
      };
      expect(shown, {for (final p in descriptor.parameters) p.id});
      for (final c in descriptor.groups.expand((g) => g.controls)) {
        final param = descriptor.paramById(c.paramId!)!;
        if (param.type == GFDescriptorParamType.toggle) {
          expect(c.type, isNot(GFControlType.knob), reason: c.paramId);
        }
      }
    });

    test('feedback harmonic options follow the native table', () {
      final engine = File('native_audio/gf_riff.c').readAsStringSync();
      final options =
          descriptor.parameters.firstWhere((p) => p.id == 'fb_harmonic').options;
      expect(options, ['Root', 'Octave', 'Oct+5th', '2 Oct']);
      expect(engine, contains('k_fb_harm[4] = {1, 2, 3, 4}'));
    });

    test('the native entry points the bindings look up exist', () {
      final header = File(
        'packages/flutter_vst3/dart_vst_host/native/include/gfpa_dsp.h',
      ).readAsStringSync();
      final desktop = File(
        'packages/flutter_vst3/dart_vst_host/lib/src/bindings.dart',
      ).readAsStringSync();
      final android =
          File('lib/services/gfpa_android_bindings_native.dart').readAsStringSync();
      for (final symbol in [
        'gfpa_riff_note_on',
        'gfpa_riff_note_off',
        'gfpa_riff_pitch_bend',
        'gfpa_riff_control_change',
        'gfpa_riff_set_tuning',
      ]) {
        expect(header, contains('$symbol('), reason: symbol);
        expect(desktop, contains("'$symbol'"), reason: 'desktop $symbol');
        expect(android, contains("'$symbol'"), reason: 'Android $symbol');
      }
      expect(header, contains('gfpa_riff_render_fn('));
      expect(desktop, contains("'gfpa_riff_render_fn'"));
      expect(header, contains('gfpa_riff_bus_render_fn('));
      expect(android, contains("'gfpa_riff_bus_render_fn'"));
    });
  });

  group('CC registry', () {
    test('every entry points at a descriptor parameter', () {
      final byId = {for (final p in descriptor.parameters) p.paramId: p};
      for (final entry in CcParamRegistry.forPluginId(kRiffPluginId)!) {
        if (entry.paramKey == 'bypass') continue;
        final param = byId[entry.gfpaParamId];
        expect(param, isNotNull, reason: entry.paramKey);
        // A "_switch" entry is the same parameter on a button.
        // A "_switch", "_hold" or "_slider" entry is the same parameter on
        // another kind of control.
        expect(entry.paramKey.replaceAll(RegExp(r'_(switch|hold|slider)$'), ''),
            param!.id);
      }
    });

    test('palm mute and pick position ride a continuous controller', () {
      for (final key in ['palm_mute', 'pick_pos']) {
        final entry = CcParamRegistry.findParam(kRiffPluginId, key)!;
        expect(entry.defaultMode, CcParamMode.absolute, reason: key);
      }
    });

    test('a pedal moves the palm mute of the slot', () async {
      final rack = RackState(AudioEngine(), TransportEngine(), AudioGraph());
      final slot = GFpaPluginInstance(
        id: 'riff-cc',
        pluginId: kRiffPluginId,
        midiChannel: 3,
      );
      rack.addPlugin(slot);
      await Future<void>.delayed(Duration.zero);

      rack.handleSlotParamCc('riff-cc', 'palm_mute', CcParamMode.absolute, 127);
      expect(slot.state['palm_mute'], 1.0);
      rack.handleSlotParamCc('riff-cc', 'palm_mute', CcParamMode.absolute, 0);
      expect(slot.state['palm_mute'], 0.0);
      rack.dispose();
    });

    /// A rack with one Riff slot, its live plugin ready.
    Future<(RackState, GFpaPluginInstance)> riffRack(String id) async {
      final rack = RackState(AudioEngine(), TransportEngine(), AudioGraph());
      final slot = GFpaPluginInstance(
        id: id,
        pluginId: kRiffPluginId,
        midiChannel: 4,
      );
      rack.addPlugin(slot);
      await Future<void>.delayed(Duration.zero);
      return (rack, slot);
    }

    /// One pad press, as the Alesis Vortex sends it: value 0, every time.
    /// Spaced past the 250 ms debounce of switch mappings.
    Future<void> press(RackState rack, String slot, String key) async {
      final entry = CcParamRegistry.findParam(kRiffPluginId, key)!;
      rack.handleSlotParamCc(slot, key, entry.defaultMode, 0);
      await Future<void>.delayed(const Duration(milliseconds: 260));
    }

    test('a pad switches legato on and off, whatever value it sends',
        () async {
      final (rack, slot) = await riffRack('riff-legato');
      await press(rack, 'riff-legato', 'legato');
      expect(slot.state['legato'], 1.0);
      await press(rack, 'riff-legato', 'legato');
      expect(slot.state['legato'], 0.0);
      rack.dispose();
    });

    test('a mapping saved when Legato was absolute now works as a switch',
        () async {
      final (rack, slot) = await riffRack('riff-old-map');
      // The mode an older version saved in the mapping; the pad sends 0.
      for (final expected in [1.0, 0.0, 1.0]) {
        rack.handleSlotParamCc('riff-old-map', 'legato', CcParamMode.absolute, 0);
        expect(slot.state['legato'], expected);
        await Future<void>.delayed(const Duration(milliseconds: 260));
      }
      rack.dispose();
    });

    test('a slider mutes as soon as it leaves 0', () async {
      final (rack, slot) = await riffRack('fret-slider');
      // The slider's path, and the switch state after each value.
      const path = [(0, 0.0), (1, 1.0), (64, 1.0), (127, 1.0), (3, 1.0), (0, 0.0)];
      for (final (value, expected) in path) {
        rack.handleSlotParamCc(
            'fret-slider', 'fret_mute_slider', CcParamMode.absolute, value);
        expect(slot.state['fret_mute'], expected, reason: 'CC $value');
      }
      rack.dispose();
    });

    group('hold pads', () {
      /// One message from a hold-mode pad: [value] as the pad sends it,
      /// then [gapMs] of real time before the next.
      Future<void> send(RackState rack, String slot, String key, int value,
          {int gapMs = 60}) async {
        final entry = CcParamRegistry.findParam(kRiffPluginId, key)!;
        rack.handleSlotParamCc(slot, key, entry.defaultMode, value);
        await Future<void>.delayed(Duration(milliseconds: gapMs));
      }

      test('a pad sending 127 then 0 mutes only while held', () async {
        final (rack, slot) = await riffRack('hold-127');
        await send(rack, 'hold-127', 'fret_mute_hold', 127);
        expect(slot.state['fret_mute'], 1.0);
        // A pad repeating its held value changes nothing.
        await send(rack, 'hold-127', 'fret_mute_hold', 127);
        expect(slot.state['fret_mute'], 1.0);
        await send(rack, 'hold-127', 'fret_mute_hold', 0);
        expect(slot.state['fret_mute'], 0.0);
        rack.dispose();
      });

      test('a pad sending 0 on press and on release (Vortex) holds too',
          () async {
        final (rack, slot) = await riffRack('hold-vortex');
        for (var i = 0; i < 3; ++i) {
          await send(rack, 'hold-vortex', 'fret_mute_hold', 0);
          expect(slot.state['fret_mute'], 1.0, reason: 'press $i');
          await send(rack, 'hold-vortex', 'fret_mute_hold', 0);
          expect(slot.state['fret_mute'], 0.0, reason: 'release $i');
        }
        rack.dispose();
      });

      test('a quick funk tap keeps its release', () async {
        final (rack, slot) = await riffRack('hold-tap');
        // 60 ms between press and release: a switch's 250 ms debounce
        // would swallow the release and leave the strings muted.
        await send(rack, 'hold-tap', 'fret_mute_hold', 0, gapMs: 60);
        await send(rack, 'hold-tap', 'fret_mute_hold', 0, gapMs: 60);
        expect(slot.state['fret_mute'], 0.0);
        rack.dispose();
      });

      test('a press sent twice in a row is one press', () async {
        final (rack, slot) = await riffRack('hold-echo');
        await send(rack, 'hold-echo', 'fret_mute_hold', 0, gapMs: 5);
        await send(rack, 'hold-echo', 'fret_mute_hold', 0, gapMs: 60);
        expect(slot.state['fret_mute'], 1.0);
        await send(rack, 'hold-echo', 'fret_mute_hold', 0);
        expect(slot.state['fret_mute'], 0.0);
        rack.dispose();
      });

      test('holding the palm-mute pad goes to the knob\'s amount and back',
          () async {
        final (rack, slot) = await riffRack('hold-palm');
        // A light palm already set on the knob stays when the pad lets go.
        rack.handleSlotParamCc('hold-palm', 'palm_mute', CcParamMode.absolute, 20);
        final light = slot.state['palm_mute'] as double;
        await send(rack, 'hold-palm', 'palm_mute_hold', 127);
        expect(slot.state['palm_mute'], 1.0);
        await send(rack, 'hold-palm', 'palm_mute_hold', 0);
        expect(slot.state['palm_mute'], light);
        rack.dispose();
      });

      test('holding the legato pad slurs only while held', () async {
        final (rack, slot) = await riffRack('hold-legato');
        await send(rack, 'hold-legato', 'legato_hold', 127);
        expect(slot.state['legato'], 1.0);
        await send(rack, 'hold-legato', 'legato_hold', 0);
        expect(slot.state['legato'], 0.0);
        rack.dispose();
      });
    });

    test('a pad switches palm mute off and back to the knob\'s amount',
        () async {
      final (rack, slot) = await riffRack('riff-palm');
      // Never set: a press brings the full mute.
      await press(rack, 'riff-palm', 'palm_mute_switch');
      expect(slot.state['palm_mute'], 1.0);
      // The knob (here a pedal) sets an amount; the pad toggles around it.
      rack.handleSlotParamCc('riff-palm', 'palm_mute', CcParamMode.absolute, 64);
      final amount = slot.state['palm_mute'] as double;
      await press(rack, 'riff-palm', 'palm_mute_switch');
      expect(slot.state['palm_mute'], 0.0);
      await press(rack, 'riff-palm', 'palm_mute_switch');
      expect(slot.state['palm_mute'], amount);
      rack.dispose();
    });

    test('a CC moves the panel too, and a knob turned after keeps it',
        () async {
      final (rack, slot) = await riffRack('riff-panel');
      rack.handleSlotParamCc('riff-panel', 'palm_mute', CcParamMode.absolute, 127);
      final live = rack.audioEffectInstanceForSlot('riff-panel')!;
      expect(live.getParameter(0), 1.0, reason: 'the panel knob follows');
      // Turning another knob on the panel must not put the old palm mute back.
      live.setParameter(5, 0.2); // tone
      rack.audioEffectParamNotifierForSlot('riff-panel')!.value++;
      expect(slot.state['palm_mute'], 1.0);
      rack.dispose();
    });

    test('the guitar takes CC 68 as the legato pedal', () {
      expect(pool, contains('case 68:  gf_riff_legato_pedal'));
    });
  });

  group('engine routing', () {
    test('a Riff channel sends notes, bends and controllers to the guitar', () {
      final engine = AudioEngine();
      final sink = _RecordingSink();
      engine.riffSink = sink;
      engine.assignSoundfontToChannel(2, riffMode);

      engine.playNote(channel: 2, key: 52, velocity: 100);
      engine.setPitchBend(channel: 2, value: 16383);
      engine.setControlChange(channel: 2, controller: 64, value: 127);
      engine.stopNote(channel: 2, key: 52);

      expect(sink.events, [
        'on 2 52 100',
        'bend 2 1.00',
        'cc 2 64 127',
        'off 2 52',
      ]);
    });

    test('a Xen scale on a Riff channel retunes the guitar, and lets go', () {
      final engine = AudioEngine();
      final sink = _RecordingSink();
      engine.riffSink = sink;
      engine.assignSoundfontToChannel(2, riffMode);

      final table = Float64List(128)..[64] = -50.0;
      engine.applyChannelTuning(2, table);
      // A guitar created after the scale (project load) gets it again.
      engine.reapplyChannelTuning(2);
      engine.applyChannelTuning(2, null);

      expect(sink.events, ['tune 2 -50', 'tune 2 -50', 'tune 2 off']);
    });

    test('a Xen cabled to a Riff slot both retunes and locks it in Rast',
        () async {
      final engine = AudioEngine();
      final sink = _RecordingSink();
      final graph = AudioGraph();
      final rack = RackState(engine, TransportEngine(), graph);
      engine.riffSink = sink;
      rack.addPlugin(
          GFpaPluginInstance(id: 'riff', pluginId: kRiffPluginId, midiChannel: 2));
      rack.addPlugin(GFpaPluginInstance(
        id: 'xen',
        pluginId: 'com.grooveforge.xen',
        midiChannel: 0,
        state: {
          'enabled': true,
          'scaleId': 'maqamRast',
          'rootPc': 0,
          'snapEnabled': true,
          'tuneEnabled': true,
        },
      ));
      expect(
        connectPatchCable(graph, rack,
            fromSlotId: 'xen',
            fromPort: AudioPortId.midiOut,
            toSlotId: 'riff',
            toPort: AudioPortId.midiIn),
        isNull,
      );

      expect(sink.events, contains('tune 1 -50'),
          reason: 'Rast on C lowers E by a quarter tone');
      // The same cable locks it: C# is not in Rast, and lands on C.
      engine.playNote(channel: 1, key: 61, velocity: 90);
      expect(sink.events, contains('on 1 60 90'));
      await Future<void>.delayed(const Duration(seconds: 2));
      rack.dispose();
    });

    test('other channels never reach the guitar', () {
      final engine = AudioEngine();
      final sink = _RecordingSink();
      engine.riffSink = sink;
      engine.assignSoundfontToChannel(2, riffMode);
      // A controller-only channel: no synth of its own, so nothing native
      // is reached, and nothing may leak to the guitar on channel 2.
      engine.assignSoundfontToChannel(5, kMidiControllerOnlySoundfont);
      engine.playNote(channel: 5, key: 60, velocity: 90);
      engine.setPitchBend(channel: 5, value: 8192);
      engine.setControlChange(channel: 5, controller: 1, value: 64);
      expect(sink.events, isEmpty);
    });

    // The Vortex sends on one channel only: a keyboard playing a guitar
    // soundfont there must also drive Riff, in Noises only, on another one.
    test('a soundfont keyboard drives Riff on another channel through its cable',
        () async {
      final engine = AudioEngine();
      final sink = _RecordingSink();
      final graph = AudioGraph();
      final rack = RackState(engine, TransportEngine(), graph);
      engine.riffSink = sink;
      final keyboard = GrooveForgeKeyboardPlugin(
          id: 'kb', midiChannel: 1, soundfontPath: 'guitar.sf2');
      final riff =
          GFpaPluginInstance(id: 'riff', pluginId: kRiffPluginId, midiChannel: 2);
      final twin = GrooveForgeKeyboardPlugin(
          id: 'twin', midiChannel: 1, soundfontPath: 'guitar.sf2');
      final looper = LooperPluginInstance(id: 'loop');
      for (final p in <PluginInstance>[keyboard, riff, twin, looper]) {
        rack.addPlugin(p);
      }
      for (final to in ['riff', 'twin', 'loop']) {
        graph.connect('kb', AudioPortId.midiOut, to, AudioPortId.midiIn);
      }
      await Future<void>.delayed(Duration.zero);

      // The looper is fed apart; the twin on the keyboard's own channel
      // already plays what that channel plays.
      expect(rack.cabledInstruments(keyboard).map((p) => p.id), ['riff', 'twin']);
      expect(
        rack.cabledInstruments(keyboard, otherChannelsOnly: true).map((p) => p.id),
        ['riff'],
      );

      // Played on the instrument's channel, the note reaches the guitar.
      for (final target in rack.cabledInstruments(keyboard, otherChannelsOnly: true)) {
        engine.playNote(channel: target.midiChannel - 1, key: 52, velocity: 90);
      }
      expect(sink.events, ['on 1 52 90']);
      await Future<void>.delayed(const Duration(seconds: 2));
      rack.dispose();
    });

    test('adding a Riff slot puts its channel in Riff mode', () async {
      final engine = AudioEngine();
      final rack = RackState(engine, TransportEngine(), AudioGraph());
      expect(engine.riffSink, isNotNull, reason: 'the rack routes Riff MIDI');
      rack.addPlugin(GFpaPluginInstance(
        id: 'riff-1',
        pluginId: kRiffPluginId,
        midiChannel: 4,
      ));
      await Future<void>.delayed(Duration.zero);
      expect(engine.channels[3].soundfontPath, riffMode);

      // Moving it hands the old channel back.
      rack.setPluginMidiChannel('riff-1', 6);
      expect(engine.channels[3].soundfontPath, isNot(riffMode));
      expect(engine.channels[5].soundfontPath, riffMode);
      rack.dispose();
    });
  });
}
