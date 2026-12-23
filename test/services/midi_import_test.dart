// Tests of the MIDI file import: reading Standard MIDI Files, cutting the
// song into blocks and parts, "Chip-ify", and building the project.

import 'dart:typed_data';
import 'dart:ui' show Locale;

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/models/chip_model.dart';
import 'package:grooveforge/models/drum_song_form.dart';
import 'package:grooveforge/models/gfpa_plugin_instance.dart';
import 'package:grooveforge/models/grooveforge_keyboard_plugin.dart';
import 'package:grooveforge/models/sequencer.dart';
import 'package:grooveforge/models/song_part.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/looper_engine.dart';
import 'package:grooveforge/services/midi_file_reader.dart';
import 'package:grooveforge/services/midi_import_plan.dart';
import 'package:grooveforge/services/midi_importer.dart';
import 'package:grooveforge/services/rack_state.dart';
import 'package:grooveforge/services/song_structure.dart';
import 'package:grooveforge/services/transport_engine.dart';
import 'package:grooveforge/widgets/rack/chip_presets.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart'
    show GFDescriptorLoader, GFDescriptorPlugin, GFPluginRegistry;

import '../support/smf_writer.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    // The Chip's descriptor gives the ranges its preset values are stored
    // over. Loaded once: rootBundle reads hang the second test in a file.
    final yaml = await rootBundle.loadString('assets/plugins/chip.gfpd');
    GFPluginRegistry.instance
        .register(GFDescriptorPlugin(GFDescriptorLoader.parse(yaml)!));
  });

  group('reading a MIDI file', () {
    test('tempo, meter, names, running status and note-on at 0 as note-off',
        () {
      final bytes = smfFile([
        [(0, smfName('Tempo')), (0, smfTempo(100)), (0, smfMeter(3, 4))],
        [
          (0, smfName('Bass')),
          (0, [0xC1, 33]),
          (0, [0x91, 40, 90]),
          (96, [40, 0]), // running status: a note-on at 0, a note-off
          (0, [43, 80]),
          (48, [0x81, 43, 0]),
        ],
      ]);
      final file = readMidiFile(bytes);
      expect(file.format, 1);
      expect(file.division, 96);
      expect(file.tracks.map((t) => t.name), ['Tempo', 'Bass']);
      expect(file.tempos.single.quarterBpm, closeTo(100, 0.01));
      expect(file.meters.single.numerator, 3);
      final events = file.tracks[1].events;
      expect(events.map((e) => e.tick), [0, 0, 96, 96, 144]);
      expect(events[2].isNoteOff, isTrue);
      expect(events[3].isNoteOn, isTrue);
      expect(events[1].channel, 1);
    });

    test('refuses what is not a MIDI file, and SMPTE time', () {
      expect(() => readMidiFile(Uint8List.fromList('hello'.codeUnits)),
          throwsA(isA<MidiFileException>()));
      final smpte = smfFile([[]], division: 0xE728);
      expect(() => readMidiFile(smpte), throwsA(isA<MidiFileException>()));
    });
  });

  group('the plan', () {
    test('identical blocks share a part, in order of first appearance', () {
      // Four 4-bar blocks: A A B A, plus a tempo track without notes.
      final a = [for (var i = 0; i < 4; i++) ...smfBar(48)];
      final b = [for (var i = 0; i < 4; i++) ...smfBar(50)];
      final plan = planMidiImport(
        readMidiFile(smfFile([
          [(0, smfTempo(90))],
          [(0, smfName('Bass')), ...smfQuarters([...a, ...a, ...b, ...a])],
        ])),
        barsPerBlock: 4,
      );
      expect(plan.voices, hasLength(1));
      expect(plan.voices.single.name, 'Bass');
      expect(plan.bpm, closeTo(90, 0.01));
      expect(plan.totalBars, 16);
      expect(plan.blockParts, [0, 0, 1, 0]);
      expect(plan.partCount, 2);
      final notes = splitNotes(plan.partEvents(0, 1), 16).notes;
      expect(notes, hasLength(16));
      expect(notes.every((n) => n.pitch == 50), isTrue);
      expect(notes.first.start, 0);
    });

    test('one note of difference makes a part of its own', () {
      final a = [for (var i = 0; i < 4; i++) ...smfBar(48)];
      final almost = [...a]..[15] = 49;
      final plan = planMidiImport(
        readMidiFile(smfFile([smfQuarters([...a, ...almost, ...a])])),
        barsPerBlock: 4,
      );
      expect(plan.blockParts, [0, 1, 0]);
    });

    test('a note held past its block ends there; the last block is shorter',
        () {
      // Six bars: a note held from beat 15 for two beats (into block 2).
      final plan = planMidiImport(
        readMidiFile(smfFile([
          [
            (15 * 96, [0x90, 60, 100]),
            (2 * 96, [0x80, 60, 0]),
            (6 * 96, [0x90, 62, 100]),
            (96, [0x80, 62, 0]),
          ],
        ])),
        barsPerBlock: 4,
      );
      expect(plan.blockBars, [4, 2]);
      final held = splitNotes(plan.partEvents(0, 0), 16).notes.single;
      expect(held.start, 15);
      expect(held.length, 1);
    });

    test('6/8 counts in eighth notes; a tempo change is reported', () {
      final plan = planMidiImport(readMidiFile(smfFile([
        [(0, smfTempo(60)), (0, smfMeter(6, 8)), (96 * 6, smfTempo(80))],
        smfQuarters([60, 62, 64]),
      ])));
      expect(plan.beatsPerBar, 6);
      expect(plan.beatUnit, 8);
      // 60 quarters a minute = 120 eighths.
      expect(plan.bpm, closeTo(120, 0.01));
      expect(plan.tempoChanges, isTrue);
      expect(plan.meterChanges, isFalse);
      // Three quarters = six eighths: one bar.
      expect(plan.totalBars, 1);
    });

    test('a format 0 file splits by channel; channel 10 is the drums', () {
      final plan = planMidiImport(readMidiFile(smfFile([
        [
          (0, [0xC0, 81]),
          ...smfQuarters([60]),
          ...smfQuarters([36], channel: 9),
        ],
      ], format: 0)));
      expect(plan.voices.map((v) => v.channel), [0, 9]);
      expect(plan.voices.first.program, 81);
      expect(plan.voices.last.isDrums, isTrue);
    });
  });

  group('Chip-ify', () {
    test('every program and the drums get a preset their chip has', () {
      final l10n = lookupAppLocalizations(const Locale('en'));
      for (var program = 0; program < 128; program++) {
        final voice = MidiImportVoice(
          name: null, channel: 0, program: program, notes: const [],
          others: const []);
        final sound = chipSoundFor(voice);
        expect(chipPresetById(l10n, sound.model, sound.presetId), isNotNull,
            reason: 'program $program');
      }
      const drums = MidiImportVoice(
          name: null, channel: 9, program: 0, notes: [], others: []);
      expect(chipSoundFor(drums).presetId, 'drums');
      const bass = MidiImportVoice(
          name: null, channel: 0, program: 33, notes: [], others: []);
      expect(chipSoundFor(bass).model, ChipModel.nes2a03);
      expect(chipSoundFor(bass).presetId, 'bass');
    });

    test('a Chip on a preset stores the chip, its channel and its values', () {
      final l10n = lookupAppLocalizations(const Locale('en'));
      final state = chipPresetState(
          l10n, (model: ChipModel.ym2612, presetId: 'fm_pad'));
      expect(state[kChipPresetKey], 'fm_pad');
      // The YM2612 is the fifth chip: index 4 of 0-6.
      expect(state['chip'], closeTo(4 / 6, 1e-9));
      expect(state.keys, contains('fm_alg'));
    });
  });

  group('building the project', () {
    late RackState rack;
    late TransportEngine transport;
    late SongStructure song;
    late LooperEngine looper;
    final l10n = lookupAppLocalizations(const Locale('en'));

    setUp(() {
      transport = TransportEngine();
      rack = RackState(AudioEngine(), transport, AudioGraph());
      song = SongStructure(transport);
      looper = LooperEngine(transport, song: song)
        ..ensureSession(kProjectLooperId);
    });

    /// A file of two voices over three 4-bar blocks, A B A.
    MidiImportPlan twoVoices() {
      final a = [for (var i = 0; i < 4; i++) ...smfBar(48)];
      final b = [for (var i = 0; i < 4; i++) ...smfBar(50)];
      return planMidiImport(
        readMidiFile(smfFile([
          [(0, smfTempo(100)), (0, smfMeter(4, 4))],
          [(0, smfName('Bass')), (0, [0xC0, 33]), ...smfQuarters([...a, ...b, ...a])],
          [(0, smfName('Drums')), ...smfQuarters([...a, ...a, ...a], channel: 9)],
        ])),
        barsPerBlock: 4,
      );
    }

    test('the blocks become the form, the voices instruments and clips', () {
      final plan = twoVoices();
      final count = applyMidiImport(
        plan: plan,
        targets: const [
          MidiTarget(MidiTargetKind.soundfont),
          MidiTarget(MidiTargetKind.chip),
        ],
        replaceForm: true,
        rack: rack,
        looper: looper,
        song: song,
        transport: transport,
        l10n: l10n,
      );
      expect(count, 2);
      expect(transport.bpm, closeTo(100, 0.01));
      expect(transport.timeSigNumerator, 4);
      final form = song.form;
      expect(form.blocks.map((b) => b.partName), ['A', 'B', 'A']);
      expect(form.blocks.map((b) => b.bars), [4, 4, 4]);

      final keyboard = rack.plugins.whereType<GrooveForgeKeyboardPlugin>()
          .firstWhere((p) => p.customName == 'Bass');
      expect(keyboard.program, 33);
      final chip = rack.plugins.whereType<GFpaPluginInstance>()
          .firstWhere((p) => p.customName == 'Drums');
      expect(chip.pluginId, kChipPluginId);
      expect(chip.state[kChipPresetKey], 'drums');

      final tracks = looper.session(kProjectLooperId)!.tracks;
      final bass = tracks.where((t) => t.sourceSlotId == keyboard.id);
      expect(bass.map((t) => t.part),
          [SongPart(DrumBlockKind.verse, 'A'), SongPart(DrumBlockKind.verse, 'B')]);
      expect(bass.first.lengthInBeats, 16);
      // The drums play the same notes in A and B: still one clip per part.
      expect(tracks.where((t) => t.sourceSlotId == chip.id), hasLength(2));
    });

    test('kept form: one clip of the whole song in the Free column', () {
      final before = song.form;
      final bpm = transport.bpm;
      applyMidiImport(
        plan: twoVoices(),
        targets: const [MidiTarget(MidiTargetKind.soundfont), MidiTarget.skip],
        replaceForm: false,
        rack: rack,
        looper: looper,
        song: song,
        transport: transport,
        l10n: l10n,
      );
      expect(song.form.blocks, before.blocks);
      expect(transport.bpm, bpm);
      final track = looper.session(kProjectLooperId)!.tracks.single;
      expect(track.part, isNull);
      expect(track.lengthInBeats, 48);
    });

    test('part names already used by the looper are skipped', () {
      looper.createClip(kProjectLooperId, 'slot-x',
          SongPart(DrumBlockKind.verse, 'A'));
      applyMidiImport(
        plan: twoVoices(),
        targets: const [MidiTarget(MidiTargetKind.soundfont), MidiTarget.skip],
        replaceForm: true,
        rack: rack,
        looper: looper,
        song: song,
        transport: transport,
        l10n: l10n,
      );
      expect(song.form.blocks.map((b) => b.partName), ['B', 'C', 'B']);
    });

    test('past the free MIDI channels, the proposal leaves voices out', () {
      final plan = twoVoices();
      final targets =
          proposeMidiTargets(plan, chipify: true, freeChannels: 1);
      expect(targets, const [MidiTarget(MidiTargetKind.chip), MidiTarget.skip]);
    });
  });
}
