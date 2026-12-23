// Tests of the MIDI import screen: what it shows of the file, the
// choices it offers, and the project it builds.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/models/drum_song_form.dart';
import 'package:grooveforge/models/gfpa_plugin_instance.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/looper_engine.dart';
import 'package:grooveforge/services/midi_file_reader.dart';
import 'package:grooveforge/services/rack_state.dart';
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
/// [width] by [height], then runs [body]. [form] is the project's form.
Future<void> withImportPage(
  WidgetTester tester, {
  double width = 400,
  double height = 900,
  DrumSongForm form = const DrumSongForm(),
  required Future<void> Function(RackState rack, LooperEngine looper,
          SongStructure song, ValueNotifier<int?> result)
      body,
}) async {
  final engine = AudioEngine();
  final transport = TransportEngine();
  final rack = RackState(engine, transport, AudioGraph());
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
                        MidiImportPage(file: _song(), fileName: 'song.mid'),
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

void main() {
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

  testWidgets('Chip-ify puts every track on a Chip, and Import builds it',
      (tester) async {
    await withImportPage(tester, body: (rack, looper, song, result) async {
      await tester.tap(find.text('4 bars'));
      await tester.tap(find.text('Chip-ify'));
      await tester.pumpAndSettle();
      expect(find.text('New Chip · 2A03 Bass'), findsOneWidget);
      expect(find.textContaining('New Chip · 2A03'), findsNWidgets(2));

      await tester.tap(find.text('Import'));
      await tester.pumpAndSettle();
      expect(result.value, 2);
      final chips = rack.plugins
          .whereType<GFpaPluginInstance>()
          .where((p) => p.pluginId == kChipPluginId);
      expect(chips.map((p) => p.customName), ['Bass', 'Kit']);
      expect(song.form.blocks.map((b) => b.partName), ['A', 'B', 'A']);
      expect(looper.projectSession.tracks, hasLength(4));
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

  for (final (width, height) in [(360.0, 740.0), (740.0, 360.0), (1400.0, 900.0)]) {
    testWidgets('no overflow at ${width.toInt()}x${height.toInt()}',
        (tester) async {
      await withImportPage(tester, width: width, height: height,
          form: const DrumSongForm(enabled: true, blocks: [
            DrumSongBlock(kind: DrumBlockKind.verse),
          ]), body: (rack, looper, song, result) async {
        // Down the list to the switch, then to its end: every card laid out.
        await tester.scrollUntilVisible(find.text('Chip-ify'), 200,
            scrollable: find.byType(Scrollable).first);
        await tester.tap(find.text('Chip-ify'));
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(find.text('Kit'), 200,
            scrollable: find.byType(Scrollable).first);
        expect(tester.takeException(), isNull);
      });
    });
  }
}
