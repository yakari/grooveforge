// Contract and routing tests for Chip, one channel of a vintage sound chip.
//
// Like Riff, Chip is driven through layers edited separately: the
// descriptor, the C++ pool that receives its settings by string id, the
// Dart model of which chip has which channel, the CC registry, and the
// engine that routes a channel's MIDI to the slot. A name one side does not
// recognise is silently ignored, so these tests read the native sources and
// check the names line up, and drive the real rack.
//
// The sound is measured by native_audio/gf_chip_smoke_test.c, and the pool
// by native_audio/gf_chip_pool_smoke_test.c.

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge/audio/audio_source_descriptor.dart';
import 'package:grooveforge/constants/soundfont_sentinels.dart';
import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/models/chip_model.dart';
import 'package:grooveforge/models/audio_port_id.dart';
import 'package:grooveforge/models/gfpa_plugin_instance.dart';
import 'package:grooveforge/models/grooveforge_keyboard_plugin.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/cc_mapping_service.dart';
import 'package:grooveforge/services/cc_param_registry.dart';
import 'package:grooveforge/services/rack_state.dart';
import 'package:grooveforge/services/transport_engine.dart';
import 'package:grooveforge/widgets/patch_harmony_links.dart';
import 'package:grooveforge/widgets/rack/chip_presets.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Loaded once: rootBundle reads hang the second test in a file.
  late GFPluginDescriptor descriptor;

  setUpAll(() async {
    final yaml = await rootBundle.loadString('assets/plugins/chip.gfpd');
    final parsed = GFDescriptorLoader.parse(yaml);
    expect(parsed, isNotNull, reason: 'chip.gfpd must parse cleanly');
    descriptor = parsed!;
    GFPluginRegistry.instance.register(GFDescriptorPlugin(descriptor));
  });

  final pool = File(
    'packages/flutter_vst3/dart_vst_host/native/src/gfpa_chip.cpp',
  ).readAsStringSync();
  final dsp = File(
    'packages/flutter_vst3/dart_vst_host/native/src/gfpa_dsp.cpp',
  ).readAsStringSync();
  final header = File('native_audio/gf_chip.h').readAsStringSync();

  GFDescriptorParameter param(String id) =>
      descriptor.parameters.firstWhere((p) => p.id == id);

  group('descriptor', () {
    test('is an instrument with fixed parameter ids', () {
      expect(descriptor.type, GFPluginType.instrument);
      // paramId values are stored in saved projects: never renumber these.
      final ids = {for (final p in descriptor.parameters) p.paramId: p.id};
      expect(ids.length, 143);
      const front = [
        'chip', 'channel', 'duty', 'noise_mode', 'volume', 'vibrato',
        'glide', 'sweep', 'arp', 'arp_chord', 'tick_rate', 'env_loop',
        'ay_env', 'ay_shape', 'ay_follow', 'voices', 'authentic',
        'out_filter', 'kit_pitch', 'bend_range',
      ];
      for (var i = 0; i < front.length; i++) {
        expect(ids[i], front[i]);
      }
      for (var i = 0; i < 32; i++) {
        expect(ids[20 + i], 'wave_$i');
      }
      for (var i = 0; i < 16; i++) {
        expect(ids[52 + i], 'env_$i');
      }
      // The FM chips' patch.
      const fm = ['fm_alg', 'fm_bright', 'fm_bite', 'fm_grain'];
      for (var i = 0; i < fm.length; i++) {
        expect(ids[68 + i], fm[i]);
      }
      for (var k = 0; k < 4; k++) {
        for (final (j, f) in _opFields.indexed) {
          expect(ids[72 + k * _opFields.length + j], 'op${k + 1}_$f');
        }
      }
      // Operator shaping and the LFO, added after the first 100.
      for (var k = 0; k < 4; k++) {
        for (final (j, f) in _opShaping.indexed) {
          expect(ids[100 + k * _opShaping.length + j], 'op${k + 1}_$f');
        }
      }
      expect(ids[116], 'fm_lfo');
      expect(ids[117], 'fm_trem');
      // The 6581's voice, added after the FM chips.
      for (final (i, f) in _sidFields.indexed) {
        expect(ids[118 + i], 'sid_$f');
      }
      // The YM2612's sampled drums, added after the 6581.
      const dac = ['dac', 'dac_kit', 'dac_rate', 'dac_mix'];
      for (var i = 0; i < dac.length; i++) {
        expect(ids[139 + i], dac[i]);
      }
    });

    test('every parameter is one the native chip recognises', () {
      for (final p in descriptor.parameters) {
        final table = p.id.startsWith('wave_') ||
            (p.id.startsWith('env_') && p.id != 'env_loop');
        final op = RegExp(r'^op[1-4]_').hasMatch(p.id);
        final sid = p.id.startsWith('sid_');
        if (table || op || sid) continue; // matched by prefix, checked below
        expect(pool, contains('strcmp(id, "${p.id}")'),
            reason: '${p.id} would be silently ignored by the native chip');
      }
      expect(pool, contains('strncmp(id, "wave_", 5)'));
      expect(pool, contains('strncmp(id, "env_", 4)'));
      // An operator's settings: "op", its number, then the field.
      expect(pool, contains('strncmp(id, "op", 2)'));
      for (final f in [..._opFields, ..._opShaping]) {
        expect(pool, contains('strcmp(f, "$f")'), reason: 'op*_$f');
      }
      // The 6581's settings: "sid_", then the field.
      expect(pool, contains('strncmp(id, "sid_", 4)'));
      for (final f in _sidFields) {
        expect(pool, contains('strcmp(f, "$f")'), reason: 'sid_$f');
      }
    });

    test('the native side creates the chip under this id', () {
      expect(dsp, contains('id == "$kChipPluginId"'));
    });

    test('chips and channels follow the native enums', () {
      String enumBody(String name) {
        final end = header.indexOf('} $name;');
        return header.substring(header.lastIndexOf('typedef enum', end), end);
      }

      final models = RegExp(r'GF_CHIP_(\w+?)(?: = 0)?,')
          .allMatches(enumBody('gf_chip_model'))
          .map((m) => m[1])
          .where((n) => n != 'MODEL_COUNT')
          .toList();
      expect(models,
          ['2A03', 'LR35902', 'SN76489', 'AY8910', 'YM2612', 'YM3812',
           'SID6581']);
      expect(param('chip').options, [for (final m in ChipModel.values) m.label]);

      final channels = RegExp(r'GF_CHIP_CH_(\w+?)(?: = 0)?,')
          .allMatches(enumBody('gf_chip_channel'))
          .map((m) => m[1]!.replaceAll('_', '').toLowerCase())
          .toList();
      expect(channels,
          [for (final c in ChipChannel.values) c.name.toLowerCase()]);
      expect(param('channel').options, hasLength(ChipChannel.values.length));
    });

    test('the chips have the channels gf_chip_has_channel gives them', () {
      expect(ChipModel.nes2a03.channels, [
        ChipChannel.pulse, ChipChannel.triangle, ChipChannel.noise,
        ChipChannel.kit,
      ]);
      expect(ChipModel.lr35902.has(ChipChannel.wave), isTrue);
      expect(ChipModel.lr35902.has(ChipChannel.triangle), isFalse);
      expect(ChipModel.sn76489.has(ChipChannel.pulse), isFalse);
      expect(ChipModel.ay8910.has(ChipChannel.toneNoise), isTrue);
      // A bass stays a bass from one chip to the next.
      expect(ChipModel.lr35902.closest(ChipChannel.triangle), ChipChannel.wave);
      expect(ChipModel.sn76489.closest(ChipChannel.pulse), ChipChannel.square);
      expect(ChipModel.nes2a03.closest(ChipChannel.toneNoise), ChipChannel.pulse);
      // The FM chips play FM voices and drums only.
      expect(ChipModel.ym2612.channels, [ChipChannel.fm, ChipChannel.kit]);
      expect(ChipModel.ym3812.closest(ChipChannel.triangle), ChipChannel.fm);
      expect(ChipModel.ym2612.closest(ChipChannel.kit), ChipChannel.kit);
      expect(ChipModel.nes2a03.closest(ChipChannel.fm), ChipChannel.pulse);
      // The 6581 plays its voice and drums only.
      expect(ChipModel.sid6581.channels, [ChipChannel.voice, ChipChannel.kit]);
      expect(ChipModel.sid6581.closest(ChipChannel.pulse), ChipChannel.voice);
    });

    test('the FM algorithms hear the carriers gf_chip_fm.cpp gives them', () {
      final src = File('native_audio/gf_chip_fm.cpp').readAsStringSync();
      final table = RegExp(r'kOpnCarriers\[[^\]]*\]\s*=\s*\{([^}]*)\}')
          .firstMatch(src)!;
      final masks = [
        for (final v in table[1]!.split(','))
          if (v.trim().isNotEmpty) int.parse(v.trim()),
      ];
      final algos = chipFmAlgorithms(ChipModel.ym2612);
      expect(masks, hasLength(algos.length));
      for (final (i, a) in algos.indexed) {
        final mask = a.carriers.fold(0, (m, k) => m | (1 << (k - 1)));
        expect(mask, masks[i], reason: 'algorithm ${i + 1}');
      }
      expect(chipFmAlgorithms(ChipModel.ym3812), hasLength(2));
    });

    test('the arpeggio chords match the native table', () {
      final rows = RegExp(r'\{(\d), \{([\d, ]+)\}\}')
          .allMatches(pool)
          .map((m) => [
                for (final s in m[2]!.split(','))
                  if (int.parse(m[1]!) > 0) int.parse(s.trim()),
              ])
          .toList();
      expect(rows, kChipArpChords);
      expect(param('arp_chord').options, hasLength(kChipArpChords.length));
    });

    test('the default wave and envelope are the panel\'s first shapes', () {
      expect([for (var i = 0; i < 32; i++) param('wave_$i').defaultValue.round()],
          chipWaveShape(0));
      expect([for (var i = 0; i < 16; i++) param('env_$i').defaultValue.round()],
          chipEnvShape(1));
    });
  });

  group('rack', () {
    test('a Chip is a source of its own kind, and a pool instrument', () {
      final chip = GFpaPluginInstance(
          id: 'c', pluginId: kChipPluginId, midiChannel: 3);
      expect(chip.describeAudioSource()?.kind, AudioSourceKind.chip);
      expect(isPoolInstrumentId(kChipPluginId), isTrue);
      expect(takesTuning(chip), isTrue, reason: 'Xen retunes it');
      expect(takesScale(chip), isTrue);
    });

    test('adding a Chip slot puts its channel in pool-instrument mode',
        () async {
      final engine = AudioEngine();
      final rack = RackState(engine, TransportEngine(), AudioGraph());
      rack.addPlugin(GFpaPluginInstance(
          id: 'chip-1', pluginId: kChipPluginId, midiChannel: 4));
      await Future<void>.delayed(Duration.zero);
      expect(engine.channels[3].soundfontPath, riffMode);
      rack.setPluginMidiChannel('chip-1', 6);
      expect(engine.channels[3].soundfontPath, isNot(riffMode));
      expect(engine.channels[5].soundfontPath, riffMode);
      rack.dispose();
    });

    // The Vortex sends on one channel: a Chip is played by cable from the
    // keyboard there, and Xen retunes that keyboard.
    test('a Chip played by cable takes the tuning of its keyboard', () async {
      final engine = AudioEngine();
      final graph = AudioGraph();
      final rack = RackState(engine, TransportEngine(), graph);
      // Controller only: the engine keeps its table without a native synth.
      rack.addPlugin(GrooveForgeKeyboardPlugin(
          id: 'kb',
          midiChannel: 1,
          soundfontPath: kMidiControllerOnlySoundfont));
      rack.addPlugin(GFpaPluginInstance(
          id: 'chip', pluginId: kChipPluginId, midiChannel: 2));
      await Future<void>.delayed(Duration.zero);
      final keyTable = Float64List(128)..[64] = -50.0;
      engine.applyChannelTuning(0, keyTable);
      expect(rack.poolInstrumentTuning('chip'), isNull,
          reason: 'no cable yet: equal temperament');

      graph.connect('kb', AudioPortId.midiOut, 'chip', AudioPortId.midiIn);
      expect(rack.poolInstrumentTuning('chip')?[64], -50.0);

      // A scale on the Chip's own channel wins over the keyboard's.
      final ownTable = Float64List(128)..[64] = 14.0;
      engine.applyChannelTuning(1, ownTable);
      expect(rack.poolInstrumentTuning('chip')?[64], 14.0);
      engine.applyChannelTuning(1, null);
      expect(rack.poolInstrumentTuning('chip')?[64], -50.0);
      rack.dispose();
    });

    /// A rack with one Chip slot, its live plugin ready.
    Future<(RackState, GFpaPluginInstance)> chipRack(String id) async {
      final rack = RackState(AudioEngine(), TransportEngine(), AudioGraph());
      final slot = GFpaPluginInstance(
          id: id, pluginId: kChipPluginId, midiChannel: 4);
      rack.addPlugin(slot);
      await Future<void>.delayed(Duration.zero);
      return (rack, slot);
    }

    /// The physical value of [id] in [slot]'s saved state.
    int saved(GFpaPluginInstance slot, String id) {
      final p = param(id);
      final norm = (slot.state[id] as num).toDouble();
      return (p.min + norm * (p.max - p.min)).round();
    }

    test('a change of chip keeps the channel on one the chip has', () async {
      final (rack, slot) = await chipRack('chip-valid');
      final live = rack.audioEffectInstanceForSlot('chip-valid')!;
      final notifier = rack.audioEffectParamNotifierForSlot('chip-valid')!;
      // The 2A03's triangle, then the LR35902, which has none.
      live.setParameter(1, ChipChannel.triangle.index / 8);
      notifier.value++;
      live.setParameter(0, ChipModel.lr35902.index / 6);
      notifier.value++;
      expect(saved(slot, 'channel'), ChipChannel.wave.index);
      rack.dispose();
    });

    test('a CC steps through the channels the chip has only', () async {
      final (rack, slot) = await chipRack('chip-cc');
      final entry = CcParamRegistry.findParam(kChipPluginId, 'channel')!;
      final seen = <int>[];
      for (var i = 0; i < 4; i++) {
        rack.handleSlotParamCc('chip-cc', 'channel', entry.defaultMode, 127);
        seen.add(saved(slot, 'channel'));
        await Future<void>.delayed(const Duration(milliseconds: 260));
      }
      expect(seen, [
        ChipChannel.triangle.index,
        ChipChannel.noise.index,
        ChipChannel.kit.index,
        ChipChannel.pulse.index,
      ]);
      rack.dispose();
    });

    test('a CC steps through the YM3812\'s two links only', () async {
      final (rack, slot) = await chipRack('chip-alg');
      final live = rack.audioEffectInstanceForSlot('chip-alg')!;
      live.setParameter(0, ChipModel.ym3812.index / 6);
      live.setParameter(68, 0);
      rack.audioEffectParamNotifierForSlot('chip-alg')!.value++;
      final entry = CcParamRegistry.findParam(kChipPluginId, 'fm_alg')!;
      final seen = <int>[];
      for (var i = 0; i < 3; i++) {
        rack.handleSlotParamCc('chip-alg', 'fm_alg', entry.defaultMode, 127);
        seen.add(saved(slot, 'fm_alg'));
        await Future<void>.delayed(const Duration(milliseconds: 260));
      }
      expect(seen, [1, 0, 1]);
      rack.dispose();
    });
  });

  group('CC registry', () {
    test('every entry points at a descriptor parameter', () {
      final byId = {for (final p in descriptor.parameters) p.paramId: p};
      for (final entry in CcParamRegistry.forPluginId(kChipPluginId)!) {
        if (entry.paramKey == 'bypass') continue;
        final p = byId[entry.gfpaParamId];
        expect(p, isNotNull, reason: entry.paramKey);
        expect(entry.paramKey, p!.id);
        if (entry.defaultMode == CcParamMode.cycle) {
          expect(entry.cycleCount, p.options.length, reason: p.id);
        }
      }
    });
  });

  group('presets', () {
    test('each lands on a channel the chip has, for its part', () {
      for (final model in ChipModel.values) {
        for (final preset in _presetsOf(model)) {
          expect(model.has(preset.channelFor(model)), isTrue,
              reason: '${preset.name} on ${model.label}');
        }
      }
      final bass = _presetsOf(ChipModel.nes2a03).firstWhere((p) => p.role == ChipRole.bass);
      expect(bass.channelFor(ChipModel.nes2a03), ChipChannel.triangle);
      expect(bass.channelFor(ChipModel.lr35902), ChipChannel.wave);
      // A bass on the drawn wave gets a sawtooth.
      expect(bass.values(ChipChannel.wave, ChipModel.lr35902)['wave_31'], 15);
      final drums = _presetsOf(ChipModel.nes2a03).firstWhere((p) => p.role == ChipRole.kit);
      expect(drums.channelFor(ChipModel.ay8910), ChipChannel.kit);
      // A groove sounds several drums at once.
      expect(drums.values(ChipChannel.kit, ChipModel.nes2a03), {'voices': 1});
    });

    test('every value a preset sets is a descriptor parameter', () {
      final ids = {for (final p in descriptor.parameters) p.id};
      for (final model in ChipModel.values) {
        for (final preset in _presetsOf(model)) {
          for (final c in model.channels) {
            expect(ids, containsAll(preset.values(c, model).keys),
                reason: '${preset.name} on ${model.label}');
          }
        }
      }
    });

    test('the FM chips get their own presets, sized to their operators', () {
      final fm = _presetsOf(ChipModel.ym2612);
      expect(fm.first.role, ChipRole.fm);
      expect(fm.first.channelFor(ChipModel.ym2612), ChipChannel.fm);
      expect(fm.last.channelFor(ChipModel.ym3812), ChipChannel.kit);
      final organ = fm.firstWhere((p) => p.name == 'Organ');
      final four = organ.values(ChipChannel.fm, ChipModel.ym2612);
      final two = organ.values(ChipChannel.fm, ChipModel.ym3812);
      expect(four['fm_alg'], 7);
      expect(four.containsKey('op4_ratio'), isTrue);
      // The YM3812 takes the first and last operators, and its additive
      // link: the note and its octave.
      expect(two['fm_alg'], 1);
      expect(two['op1_ratio'], 1);
      expect(two['op2_ratio'], 2);
      expect(two.containsKey('op3_ratio'), isFalse);
      expect(two['op1_wave'], 0);
      // A sound with a YM3812 version of its own plays that instead.
      final bell = fm.firstWhere((p) => p.id == 'fm_bell');
      final oplBell = bell.values(ChipChannel.fm, ChipModel.ym3812);
      expect(oplBell['op2_ratio'], 2);
      expect(oplBell['op2_level'], 100);
      // The square-wave chips keep theirs.
      expect(_presetsOf(ChipModel.ay8910).first.role, ChipRole.tone);
    });

    test('the 6581 gets its own presets, leaving its model alone', () {
      final sid = _presetsOf(ChipModel.sid6581);
      expect(sid.first.role, ChipRole.sid);
      expect(sid.first.channelFor(ChipModel.sid6581), ChipChannel.voice);
      expect(sid.last.channelFor(ChipModel.sid6581), ChipChannel.kit);
      final sync = sid.firstWhere((p) => p.id == 'sid_lead_sync');
      final v = sync.values(ChipChannel.voice, ChipModel.sid6581);
      expect(v['sid_sync'], 1);
      expect(v['sid_saw'], 1);
      expect(v['sid_pulse'], 0);
      // The 6581 or 8580 is the player's choice, kept across presets.
      for (final p in sid) {
        expect(p.values(ChipChannel.voice, ChipModel.sid6581).containsKey('sid_model'), isFalse);
      }
    });

    test('each chip lists its presets heading by heading, ids unique', () {
      for (final model in ChipModel.values) {
        final presets = _presetsOf(model);
        final ids = {for (final p in presets) p.id};
        expect(ids.length, presets.length, reason: model.label);
        expect(presets.length, inInclusiveRange(15, 24), reason: model.label);
        final order = [for (final p in presets) p.category.index];
        expect(order, [...order]..sort(), reason: model.label);
        expect(presets.last.role, ChipRole.kit);
      }
    });

    test('a preset kept for one chip is listed on that chip only', () {
      bool lists(ChipModel m, String id) => _presetsOf(m).any((p) => p.id == id);
      expect(lists(ChipModel.ay8910, 'bass_buzz'), isTrue);
      expect(lists(ChipModel.nes2a03, 'bass_buzz'), isFalse);
      expect(lists(ChipModel.lr35902, 'flute'), isTrue);
      expect(lists(ChipModel.sn76489, 'flute'), isFalse);
      // The flute and organ play the drawn wave.
      final flute = _presetsOf(ChipModel.lr35902).firstWhere((p) => p.id == 'flute');
      expect(flute.channelFor(ChipModel.lr35902), ChipChannel.wave);
    });

    test('every preset of a family sets the same settings', () {
      // So picking one clears whatever the last one left behind.
      for (final model in ChipModel.values) {
        Set<String>? keys;
        for (final p in _presetsOf(model)) {
          if (p.role == ChipRole.kit) continue;
          final ch = p.channelFor(model);
          final set = p.values(ch, model).keys.where((k) => !k.startsWith('wave_')).toSet();
          keys ??= set;
          expect(set, keys, reason: '${p.id} on ${model.label}');
        }
      }
    });
  });
}

/// The settings of each FM operator, in the order of their paramIds.
const List<String> _opFields = [
  'ratio', 'level', 'attack', 'decay', 'sustain', 'release', 'wave',
];

/// The operator shaping fields, ids 100-115, in the descriptor's order.
const List<String> _opShaping = ['detune', 'fade', 'keys', 'trem'];

/// The 6581's fields, ids 118-138, in the descriptor's order.
const List<String> _sidFields = [
  'tri', 'saw', 'pulse', 'noise', 'pw', 'pwm_depth', 'pwm_rate', 'sync',
  'ring', 'semis', 'attack', 'decay', 'sustain', 'release', 'lp', 'bp', 'hp',
  'cutoff', 'res', 'fenv', 'model',
];

/// The real presets of [model], named in English.
List<ChipPreset> _presetsOf(ChipModel model) =>
    chipPresets(lookupAppLocalizations(const Locale('en')), model);
