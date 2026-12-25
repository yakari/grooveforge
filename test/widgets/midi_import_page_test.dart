// Tests of the MIDI import screen: what it shows of the file, the
// choices it offers, and the project it builds.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';
import 'package:provider/provider.dart';

import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/models/drum_song_form.dart';
import 'package:grooveforge/models/gfpa_plugin_instance.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/looper_engine.dart';
import 'package:grooveforge/services/midi_file_reader.dart';
import 'package:grooveforge/services/rack_state.dart';
import 'package:grooveforge/widgets/rack/chip_presets.dart';
import 'package:grooveforge/services/song_structure.dart';
import 'package:grooveforge/services/transport_engine.dart';
import 'package:grooveforge/widgets/looper/midi_import_page.dart';

import '../support/smf_writer.dart';

/// A song of three 4-bar blocks, A B A, on a bass and the drums, at 100
/// BPM with a tempo change half way.
MidiFile _song() {
  final a = [for (var i = 0; i < 4; i++) ...smfBar(40)];
  final b = [for (var i = 0; i < 4; i++) ...smfBar(43)];
  return readMidiFile(smfFile([
    [(0, smfTempo(100)), (96 * 24, smfTempo(110))],
    [(0, smfName('Bass')), (0, [0xC0, 33]), ...smfQuarters([...a, ...b, ...a])],
    [(0, smfName('Kit')), ...smfQuarters([...a, ...a, ...a], channel: 9)],
  ]));
}

/// Shows the import screen of [_song] over a page that opens it, at
/// [width] by [height], then runs [body]. [form] is the project's form;
/// the rack starts with [chipsInRack] Chip modules.
Future<void> withImportPage(
  WidgetTester tester, {
  double width = 400,
  double height = 900,
  DrumSongForm form = const DrumSongForm(),
  MidiFile? file,
  int chipsInRack = 0,
  required Future<void> Function(RackState rack, LooperEngine looper,
          SongStructure song, ValueNotifier<int?> result)
      body,
}) async {
  final engine = AudioEngine();
  final transport = TransportEngine();
  final rack = RackState(engine, transport, AudioGraph());
  for (var i = 0; i < chipsInRack; i++) {
    rack.addPlugin(GFpaPluginInstance(
      id: rack.generateSlotId(),
      pluginId: kChipPluginId,
      midiChannel: rack.nextAvailableMidiChannel(),
    ));
  }
  final song = SongStructure(transport)..setForm(form);
  final looper = LooperEngine(transport, song: song)
    ..ensureSession(kProjectLooperId);
  final result = ValueNotifier<int?>(null);

  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<RackState>.value(value: rack),
        ChangeNotifierProvider<AudioEngine>.value(value: engine),
        ChangeNotifierProvider<TransportEngine>.value(value: transport),
        ChangeNotifierProvider<SongStructure>.value(value: song),
        ChangeNotifierProvider<LooperEngine>.value(value: looper),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                result.value = await Navigator.of(context).push<int>(
                  MaterialPageRoute(
                    builder: (_) =>
                        MidiImportPage(file: file ?? _song(), fileName: 'song.mid'),
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();

  try {
    await body(rack, looper, song, result);
  } finally {
    await tester.pumpWidget(const SizedBox.shrink());
    rack.dispose();
    looper.dispose();
  }
}

/// A piano playing three-note chords, a bar of them, eight times over.
MidiFile _chords() {
  final events = <SmfEvent>[(0, smfName('Piano'))];
  for (var i = 0; i < 32; i++) {
    events.addAll([
      (0, [0x90, 60, 100]),
      (0, [0x90, 64, 100]),
      (0, [0x90, 67, 100]),
      (96, [0x80, 60, 0]),
      (0, [0x80, 64, 0]),
      (0, [0x80, 67, 0]),
    ]);
  }
  return readMidiFile(smfFile([
    [(0, smfTempo(120))],
    events,
  ]));
}

/// Six tracks for the plumbers' four voices: a bass, a tune, the drums, a
/// trumpet, a pad and strings.
MidiFile _crowd() {
  List<SmfEvent> part(String name, int pitch, int channel, int program, int count) => [
        (0, smfName(name)),
        (0, [0xC0 | channel, program]),
        ...smfQuarters([for (var i = 0; i < count; i++) pitch], channel: channel),
      ];
  return readMidiFile(smfFile([
    [(0, smfTempo(120))],
    part('Bass', 40, 0, 33, 16),
    part('Tune', 79, 1, 73, 16),
    part('Kit', 36, 9, 0, 16),
    part('Trumpet', 72, 2, 56, 8),
    part('Pad', 62, 3, 89, 6),
    part('Strings', 67, 4, 48, 4),
  ]));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    // The Chip's descriptor gives the ranges its values are stored over.
    // Loaded once: rootBundle reads hang the second test in a file.
    final yaml = await rootBundle.loadString('assets/plugins/chip.gfpd');
    GFPluginRegistry.instance.register(GFDescriptorPlugin(GFDescriptorLoader.parse(yaml)!));
  });

  testWidgets('shows the file: tempo, the tempo warning, the form A B A',
      (tester) async {
    await withImportPage(tester, body: (rack, looper, song, result) async {
      expect(find.text('Import song.mid'), findsOneWidget);
      expect(find.text('100 BPM · 4/4 · 12 bars'), findsOneWidget);
      expect(find.textContaining('changes tempo'), findsOneWidget);
      // Blocks of 8 bars by default: the form is cut in two blocks.
      expect(find.text('A'), findsOneWidget);
      expect(find.text('B'), findsOneWidget);
      await tester.tap(find.text('4 bars'));
      await tester.pumpAndSettle();
      expect(find.text('A'), findsNWidgets(2));
      expect(find.text('B'), findsOneWidget);
      // No form in the project: nothing to replace, no choice shown.
      expect(find.text('Replace the form'), findsNothing);
      expect(find.text('Bass'), findsOneWidget);
      expect(find.text('New keyboard · Electric Bass (finger)'), findsOneWidget);
      expect(find.text('New keyboard · Drums'), findsOneWidget);
    });
  });

  testWidgets('a machine puts each track on its voice, and Import builds it',
      (tester) async {
    await withImportPage(tester, body: (rack, looper, song, result) async {
      await tester.tap(find.text('4 bars'));
      await tester.tap(find.text('Chiptune'));
      await tester.pumpAndSettle();
      await tester.tap(find.text("The plumbers' console"));
      await tester.pumpAndSettle();
      // The bass on the triangle, the kit on the noise: no room needed.
      expect(find.text("The machine's voices"), findsOneWidget);
      expect(find.text('2 of 4'), findsOneWidget);
      expect(find.textContaining('Every track has a voice'), findsOneWidget);

      await tester.tap(find.text('Import'));
      await tester.pumpAndSettle();
      expect(result.value, 2);
      final chips = rack.plugins
          .whereType<GFpaPluginInstance>()
          .where((p) => p.pluginId == kChipPluginId)
          .toList();
      expect(chips.map((p) => p.customName), ['Bass', 'Kit']);
      expect(chips.first.state[kChipPresetKey], 'bass');
      expect(chips.last.state[kChipPresetKey], 'drums');
      expect(song.form.blocks.map((b) => b.partName), ['A', 'B', 'A']);
      expect(looper.projectSession.tracks, hasLength(4));
    });
  });

  testWidgets('a rack near its Chip limit places only what it can play',
      (tester) async {
    await withImportPage(tester, chipsInRack: 7, body: (rack, looper, song, result) async {
      expect(rack.chipSlotsLeft, 1);
      await tester.tap(find.text('Chiptune'));
      await tester.pumpAndSettle();
      await tester.tap(find.text("The plumbers' console"));
      await tester.pumpAndSettle();
      // One Chip left: the drums take it, the bass is left out.
      expect(find.byKey(const ValueKey('machine-chip-budget')), findsOneWidget);
      expect(find.text('1 of 4'), findsOneWidget);

      await tester.ensureVisible(find.text('Import'));
      await tester.tap(find.text('Import'));
      await tester.pumpAndSettle();
      final chips = rack.plugins
          .whereType<GFpaPluginInstance>()
          .where((p) => p.pluginId == kChipPluginId);
      expect(chips, hasLength(8));
      expect(chips.last.customName, 'Kit');
      expect(rack.chipSlotsLeft, 0);
    });
  });

  testWidgets('merging on a phone: each track left out plays with a placed one',
      (tester) async {
    await withImportPage(tester, width: 360, height: 740, file: _crowd(),
        body: (rack, looper, song, result) async {
      await tester.tap(find.text('Chiptune'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text("The plumbers' console"));
      await tester.tap(find.text("The plumbers' console"));
      await tester.pumpAndSettle();
      final merge = find.byKey(const ValueKey('machine-merge'));
      // Centred: at the bottom edge it would sit under the Import bar.
      await Scrollable.ensureVisible(tester.element(merge), alignment: 0.5);
      await tester.pumpAndSettle();
      await tester.tap(merge);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // The trumpet takes the second pulse. One guest a voice: the pad,
      // busier, joins the trumpet, the nearest in range; the strings the
      // tune.
      expect(find.text('Plays with Trumpet'), findsOneWidget);
      expect(find.text('Plays with Tune'), findsOneWidget);
      expect(find.text('+ Pad'), findsOneWidget);
      expect(find.text('+ Strings'), findsOneWidget);

      await tester.ensureVisible(find.text('Import'));
      await tester.tap(find.text('Import'));
      await tester.pumpAndSettle();
      final chips = rack.plugins
          .whereType<GFpaPluginInstance>()
          .where((p) => p.pluginId == kChipPluginId);
      expect(chips, hasLength(4), reason: 'one Chip per voice, no more');
    });
  });

  testWidgets('the Free mix starts from the machine and comes back to it',
      (tester) async {
    await withImportPage(tester, body: (rack, looper, song, result) async {
      await tester.tap(find.text('Chiptune'));
      await tester.pumpAndSettle();
      await tester.tap(find.text("The plumbers' console"));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Change'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Free mix'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Free mix'));
      await tester.pumpAndSettle();
      expect(find.textContaining('started from The plumbers'), findsOneWidget);
      await tester.tap(find.text('Back to the machine'));
      await tester.pumpAndSettle();
      expect(find.text("The machine's voices"), findsOneWidget);
    });
  });

  testWidgets('with a form, the Free column keeps it', (tester) async {
    const form = DrumSongForm(enabled: true, blocks: [
      DrumSongBlock(kind: DrumBlockKind.verse, bars: 4),
    ]);
    await withImportPage(tester, form: form,
        body: (rack, looper, song, result) async {
      await tester.tap(find.text('Free column'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Import'));
      await tester.pumpAndSettle();
      expect(song.form.blocks.single.partName, isNull);
      final tracks = looper.projectSession.tracks;
      expect(tracks, hasLength(2));
      expect(tracks.every((t) => t.part == null), isTrue);
    });
  });

  testWidgets('chords on a phone: three FM voices, or the arpeggio', (tester) async {
    await withImportPage(tester, width: 360, height: 740, file: _chords(),
        body: (rack, looper, song, result) async {
      await tester.tap(find.text('Chiptune'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text("The hedgehogs' console"));
      await tester.pumpAndSettle();
      await tester.tap(find.text("The hedgehogs' console"));
      await tester.pumpAndSettle();
      expect(find.text('3 voices'), findsOneWidget);
      expect(find.text('3 of 10'), findsOneWidget);
      await tester.ensureVisible(find.text('arpeggio'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('arpeggio'));
      await tester.pumpAndSettle();
      expect(find.text('1 of 10'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Import'));
      await tester.pumpAndSettle();
      final chip = rack.plugins.whereType<GFpaPluginInstance>().single;
      expect(chip.state['arp'], 1.0, reason: 'the held notes as the arpeggio');
      expect(chip.state['voices'], 0.0, reason: 'one voice');
    });
  });

  for (final (width, height) in [(360.0, 740.0), (740.0, 360.0), (1000.0, 700.0), (1400.0, 900.0)]) {
    testWidgets('no overflow at ${width.toInt()}x${height.toInt()}',
        (tester) async {
      await withImportPage(tester, width: width, height: height,
          form: const DrumSongForm(enabled: true, blocks: [
            DrumSongBlock(kind: DrumBlockKind.verse),
          ]), body: (rack, looper, song, result) async {
        final list = find.byType(Scrollable).first;
        await tester.scrollUntilVisible(find.text('Chiptune'), 200, scrollable: list);
        await tester.tap(find.text('Chiptune'));
        await tester.pumpAndSettle();
        // Every machine, then the voices of the one picked, then the Free
        // mix: each laid out at this size.
        for (final name in ["The hedgehogs' console", 'Free mix']) {
          await tester.ensureVisible(find.text(name));
          await tester.pumpAndSettle();
          await tester.tap(find.text(name));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: name);
          if (find.text('Change').evaluate().isNotEmpty) {
            await tester.ensureVisible(find.text('Change'));
            await tester.pumpAndSettle();
            await tester.tap(find.text('Change'));
            await tester.pumpAndSettle();
          }
        }
      });
    });
  }
}
