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

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge/audio/audio_source_descriptor.dart';
import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/models/chip_model.dart';
import 'package:grooveforge/models/gfpa_plugin_instance.dart';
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
      expect(ids.length, 68);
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
    });

    test('every parameter is one the native chip recognises', () {
      for (final p in descriptor.parameters) {
        final table = p.id.startsWith('wave_') ||
            (p.id.startsWith('env_') && p.id != 'env_loop');
        if (table) continue; // matched by prefix, checked below
        expect(pool, contains('strcmp(id, "${p.id}")'),
            reason: '${p.id} would be silently ignored by the native chip');
      }
      expect(pool, contains('strncmp(id, "wave_", 5)'));
      expect(pool, contains('strncmp(id, "env_", 4)'));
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
      expect(models, ['2A03', 'LR35902', 'SN76489', 'AY8910']);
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
      live.setParameter(1, ChipChannel.triangle.index / 6);
      notifier.value++;
      live.setParameter(0, ChipModel.lr35902.index / 3);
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

  group('starting sounds', () {
    test('each lands on a channel the chip has, for its part', () {
      for (final model in ChipModel.values) {
        for (final preset in _presets) {
          expect(model.has(preset.channelFor(model)), isTrue,
              reason: '${preset.name} on ${model.label}');
        }
      }
      final bass = _presets.firstWhere((p) => p.role == ChipRole.bass);
      expect(bass.channelFor(ChipModel.nes2a03), ChipChannel.triangle);
      expect(bass.channelFor(ChipModel.lr35902), ChipChannel.wave);
      // A bass on the drawn wave gets a sawtooth.
      expect(bass.values(ChipChannel.wave)['wave_31'], 15);
      final drums = _presets.firstWhere((p) => p.role == ChipRole.kit);
      expect(drums.channelFor(ChipModel.ay8910), ChipChannel.kit);
    });

    test('every value a starting sound sets is a descriptor parameter', () {
      final ids = {for (final p in descriptor.parameters) p.id};
      for (final preset in _presets) {
        for (final c in ChipChannel.values) {
          expect(ids, containsAll(preset.values(c).keys), reason: preset.name);
        }
      }
    });
  });
}

/// The real starting sounds, named in English.
final List<ChipPreset> _presets =
    chipPresets(lookupAppLocalizations(const Locale('en')));
