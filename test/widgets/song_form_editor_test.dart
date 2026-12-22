// Widget tests for the song-form editor.
//
// Two things matter here:
//   1. Editing goes through the engine: adding a block, applying a template
//      and changing a block's length all land on the slot's saved form.
//   2. Nothing moves while the song plays. The block being played is lit and
//      the status line changes every bar; the card must keep its exact size,
//      or the whole rack below it jumps in time with the music.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/models/chord_bar.dart';
import 'package:grooveforge/models/drum_generator_plugin_instance.dart';
import 'package:grooveforge/models/loop_track.dart';
import 'package:grooveforge/models/drum_song_form.dart';
import 'package:grooveforge/models/song_part.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/drum_generator_engine.dart';
import 'package:grooveforge/services/drum_pattern_parser.dart';
import 'package:grooveforge/services/drum_pattern_registry.dart';
import 'package:grooveforge/services/looper_engine.dart';
import 'package:grooveforge/services/song_structure.dart';
import 'package:grooveforge/services/transport_engine.dart';
import 'package:grooveforge/widgets/song_form_editor.dart';

const _pattern = '''
name: Test
family: rock
time_signature: [4, 4]
resolution: 16
instruments:
  kick: { note: 36 }
  crash: { note: 49 }
sections:
  groove:
    variations:
      - name: main
        kick: "X.......X......."
  fill:
    variations:
      - name: roll
        kick: "X.X.X.X.XXXXXXXX"
  crash:
    variations:
      - name: hit
        crash: "X..............."
''';

/// Builds the editor for a slot whose form is [form], at [width] pixels,
/// runs [body], then tears the tree down.
Future<void> withEditor(
  WidgetTester tester, {
  required double width,
  required DrumSongForm form,
  bool withDrums = true,
  required Future<void> Function(
          DrumGeneratorEngine engine, DrumGeneratorPluginInstance plugin)
      body,
  void Function(LooperEngine looper)? setUpLooper,
}) async {
  DrumPatternRegistry.instance
      .register(DrumPatternParser.parse(_pattern, id: 'editor_test')!);
  final transport = TransportEngine();
  final engine = DrumGeneratorEngine(transport, AudioEngine());
  final plugin = DrumGeneratorPluginInstance(
    id: 'drums',
    builtinPatternId: 'editor_test',
  );
  if (withDrums) engine.ensureSession('drums', plugin);
  engine.setSongForm(form);
  final looper = LooperEngine(transport, song: engine.song);
  setUpLooper?.call(looper);

  tester.view.physicalSize = Size(width, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<DrumGeneratorEngine>.value(value: engine),
        ChangeNotifierProvider<TransportEngine>.value(value: transport),
        ChangeNotifierProvider<SongStructure>.value(value: engine.song),
        ChangeNotifierProvider<LooperEngine>.value(value: looper),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: ListenableBuilder(
              listenable: engine,
              builder: (_, _) =>
                  SongFormEditor(plugin: withDrums ? plugin : null),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  try {
    await body(engine, plugin);
  } finally {
    await tester.pumpWidget(const SizedBox.shrink());
    engine.dispose();
    looper.dispose();
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  testWidgets('turning the form on starts from a real song shape',
      (tester) async {
    await withEditor(tester, width: 380, form: const DrumSongForm(),
        body: (engine, plugin) async {
      expect(find.text('Song form'), findsOneWidget);
      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      expect(engine.song.form.isActive, isTrue);
      expect(engine.song.form.blocks.last.kind, DrumBlockKind.ending);
      expect(find.text('Chorus'), findsWidgets);
    });
  });

  testWidgets('a block added with + goes before the ending', (tester) async {
    await withEditor(tester,
        width: 800,
        form: DrumSongForm.fromTemplate(DrumSongTemplate.rock),
        body: (engine, plugin) async {
      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bridge').last);
      await tester.pumpAndSettle();
      final kinds = engine.song.form.blocks.map((b) => b.kind).toList();
      expect(kinds.last, DrumBlockKind.ending);
      expect(kinds[kinds.length - 2], DrumBlockKind.bridge);
    });
  });

  testWidgets('a template replaces the form, and a block can be edited',
      (tester) async {
    await withEditor(tester,
        width: 800,
        form: DrumSongForm.fromTemplate(DrumSongTemplate.jam),
        body: (engine, plugin) async {
      await tester.tap(find.text('Templates'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Blues'));
      await tester.pumpAndSettle();
      expect([for (final b in engine.song.form.blocks) (b.kind, b.bars)].take(3),
          List.filled(3, (DrumBlockKind.verse, 12)));
      expect(engine.song.form.blocks.last.kind, DrumBlockKind.ending);

      // Open the first block and shorten it by one bar.
      await tester.tap(find.text('Verse').first);
      await tester.pumpAndSettle();
      expect(find.text('Block 1: Verse'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.remove));
      await tester.pumpAndSettle();
      expect(engine.song.form.blocks.first.bars, 11);
    });
  });

  testWidgets('without any drum generator, the song form is still edited',
      (tester) async {
    await withEditor(tester,
        width: 800,
        withDrums: false,
        form: const DrumSongForm(),
        body: (engine, plugin) async {
      expect(engine.leadInstance, isNull);
      await tester.tap(find.byType(Switch).first);
      await tester.pumpAndSettle();
      expect(engine.song.isActive, isTrue);
      await tester.tap(find.text('Templates'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Rock'));
      await tester.pumpAndSettle();
      expect(engine.song.form.blocks.first.kind, DrumBlockKind.intro);
    });
  });

  for (final width in [380.0, 800.0]) {
    testWidgets('a block shows the chords of its kind, editable ($width px)',
        (tester) async {
      await withEditor(tester,
          width: width,
          form: DrumSongForm.fromTemplate(DrumSongTemplate.pop),
          body: (engine, plugin) async {
        await tester.tap(find.text('Chorus').first);
        await tester.pumpAndSettle();
        expect(find.text('Chords of every Chorus block'), findsOneWidget);
        // Nothing written yet: one empty bar per bar of the block.
        expect(find.text('·'), findsNWidgets(8));
        expect(engine.song.chordsFor(SongPart.ofKind(DrumBlockKind.chorus)), isEmpty);

        // Write a chord in the first bar through the bar editor.
        await tester.ensureVisible(find.text('·').first);
        await tester.tap(find.text('·').first);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).first, 'Am');
        await tester.tap(find.text('Save').last);
        await tester.pumpAndSettle();
        final grid = engine.song.chordsFor(SongPart.ofKind(DrumBlockKind.chorus));
        expect(grid.length, 8);
        expect(grid.first.slots, ['Am']);
      });
    });
  }

  testWidgets('a block moves to a new part, which can be renamed', (tester) async {
    late LooperEngine looper;
    await withEditor(tester,
        width: 800,
        form: DrumSongForm.fromTemplate(DrumSongTemplate.pop),
        setUpLooper: (l) => looper = l,
        body: (engine, plugin) async {
      await tester.tap(find.text('Verse').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('New part'));
      await tester.pumpAndSettle();
      final partB = SongPart(DrumBlockKind.verse, 'Verse B');
      expect(engine.song.form.blocks[0].part, partB);
      expect(engine.song.form.blocks[2].part, SongPart.ofKind(DrumBlockKind.verse),
          reason: 'the other verse stays in the verse part');
      expect(find.text('Verse B'), findsWidgets);

      // A clip of the new part follows its rename.
      looper.createClip(kProjectLooperId, 'kb1', partB);
      await tester.tap(find.byTooltip('Rename the part'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'chorus');
      await tester.pump();
      expect(find.text('Another part already has this name'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'Pre-chorus');
      await tester.pump();
      await tester.tap(find.text('Rename'));
      await tester.pumpAndSettle();
      final renamed = SongPart(DrumBlockKind.verse, 'Pre-chorus');
      expect(engine.song.form.blocks[0].part, renamed);
      expect(looper.projectSession.tracks.single.part, renamed);
    });
  });

  testWidgets('Detect fills the grid from the section loop', (tester) async {
    await withEditor(tester,
        width: 800,
        form: DrumSongForm.fromTemplate(DrumSongTemplate.pop),
        setUpLooper: (looper) {
          looper.ensureSession('lp');
          looper.session('lp')!.tracks.add(LoopTrack(
                id: 'keys',
                section: DrumBlockKind.verse,
                lengthInBeats: 4,
                events: [
                  for (final n in [62, 65, 69]) ...[
                    TimestampedMidiEvent(
                        beatOffset: 0, status: 0x90, data1: n, data2: 90),
                    TimestampedMidiEvent(
                        beatOffset: 4, status: 0x80, data1: n, data2: 0),
                  ],
                ],
              ));
        },
        body: (engine, plugin) async {
      // The chorus has no loop: nothing to detect.
      await tester.tap(find.text('Chorus').first);
      await tester.pumpAndSettle();
      final detect = find.widgetWithText(TextButton, 'Detect from the loop');
      expect(tester.widget<TextButton>(detect).onPressed, isNull);

      await tester.tap(find.text('Verse').first);
      await tester.pumpAndSettle();
      await tester.tap(detect);
      await tester.pumpAndSettle();
      expect(engine.song.chordsFor(SongPart.ofKind(DrumBlockKind.verse)).single.slots, ['Dm']);

      // Detecting again asks before replacing what is written.
      engine.song.setChords(SongPart.ofKind(DrumBlockKind.verse), [ChordBar(slots: ['G'])]);
      await tester.pumpAndSettle();
      await tester.tap(detect);
      await tester.pumpAndSettle();
      expect(find.text('Replace the chords?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(engine.song.chordsFor(SongPart.ofKind(DrumBlockKind.verse)).single.slots, ['G']);
    });
  });

  for (final width in [380.0, 800.0]) {
    testWidgets('the card keeps its size while the song plays ($width px)',
        (tester) async {
      await withEditor(tester,
          width: width,
          form: DrumSongForm.fromTemplate(DrumSongTemplate.pop),
          body: (engine, plugin) async {
        final card = find.byType(SongFormEditor);
        final stopped = tester.getSize(card);
        // The engine publishes the play position on this notifier, once a
        // bar; step it through every bar of the song.
        final position =
            engine.formPositionFor('drums')! as ValueNotifier<DrumFormPosition?>;
        final blocks = engine.song.form.blocks;
        for (var b = 0; b < blocks.length; b++) {
          for (var bar = 0; bar < blocks[b].bars; bar++) {
            position.value = DrumFormPosition(b, bar);
            await tester.pump();
            expect(tester.getSize(card), stopped,
                reason: 'block ${b + 1}, bar ${bar + 1}');
          }
        }
        position.value = null;
        await tester.pump();
        expect(tester.getSize(card), stopped);
      });
    });
  }
}
