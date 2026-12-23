// Widget tests for the MIDI Looper / Sequencer's grid and the sheet of a
// clip.
//
// What is worth pinning down here, none of it pixel layout:
//
//   1. **The grid's shape comes from the project**: one row per instrument
//      of the rack (and one for loops whose instrument is gone), one column
//      per part of the song form, in the order the song plays them, and
//      the free column; a part played three times says so.
//   2. **Cells do what they show**: a loop is a clip in its cell, its
//      passes as layers; an empty cell records its instrument in its part;
//      the red cell ends that pass.
//   3. **A clip opens on the piano roll**, whose settings sheet reaches
//      every layer: speed, mute, erasing.
//   4. **It fits every form factor** (Rule 1), scrolling sideways when the
//      song has more parts than the width holds.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';
import 'package:provider/provider.dart';

import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/models/bass_generator_plugin_instance.dart';
import 'package:grooveforge/models/chord_bar.dart';
import 'package:grooveforge/models/drum_song_form.dart';
import 'package:grooveforge/models/grooveforge_keyboard_plugin.dart';
import 'package:grooveforge/models/loop_track.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/bass_generator_engine.dart';
import 'package:grooveforge/services/drum_generator_engine.dart';
import 'package:grooveforge/services/looper_engine.dart';
import 'package:grooveforge/services/rack_state.dart';
import 'package:grooveforge/services/song_structure.dart';
import 'package:grooveforge/services/transport_engine.dart';
import 'package:grooveforge/widgets/looper/freeze_help.dart';
import 'package:grooveforge/widgets/looper/looper_grid.dart';

/// A loop of one note, recorded from [source] in [section].
LoopTrack _loop(String id, String? source, DrumBlockKind? section) => LoopTrack(
      id: id,
      sourceSlotId: source,
      section: section,
      lengthInBeats: 8,
      events: const [
        TimestampedMidiEvent(beatOffset: 0, status: 0x90, data1: 60, data2: 100),
        TimestampedMidiEvent(beatOffset: 1, status: 0x80, data1: 60, data2: 0),
      ],
    );

/// A verse, a chorus, a verse, a chorus, a bridge and a chorus: the chorus
/// is played three times.
const _form = DrumSongForm(enabled: true, blocks: [
  DrumSongBlock(kind: DrumBlockKind.verse, bars: 2),
  DrumSongBlock(kind: DrumBlockKind.chorus, bars: 2),
  DrumSongBlock(kind: DrumBlockKind.verse, bars: 2),
  DrumSongBlock(kind: DrumBlockKind.chorus, bars: 2),
  DrumSongBlock(kind: DrumBlockKind.bridge, bars: 2),
  DrumSongBlock(kind: DrumBlockKind.chorus, bars: 2),
]);

/// Builds the grid inside the providers it reads, runs [body], then tears
/// the tree down.
///
/// The rack holds two keyboards, "kb1" and "kb2" (channels 1 and 2), unless
/// [noInstruments]. [form] is the song form; [loops] the looper's loops.
Future<void> withGrid(
  WidgetTester tester, {
  double width = 400,
  double height = 900,
  DrumSongForm form = _form,
  List<LoopTrack> loops = const [],
  bool noInstruments = false,
  bool bassGenerator = false,
  required Future<void> Function(LooperEngine looper, LooperSession session)
      body,
}) async {
  final engine = AudioEngine();
  final transport = TransportEngine();
  final rack = RackState(engine, transport, AudioGraph());
  final song = SongStructure(transport)..setForm(form);
  final looper = LooperEngine(transport, song: song);
  final drums = DrumGeneratorEngine(transport, engine, song);
  final bass = BassGeneratorEngine(transport, song, drums: drums);
  if (bassGenerator) {
    // A Bass Generator with a chord in each part, so it has a line.
    final plugin = BassGeneratorPluginInstance(id: 'bass');
    rack.addPlugin(plugin);
    bass.ensureSession('bass', plugin);
    for (final part in form.parts) {
      song.setChords(part, [ChordBar(slots: ['C'])]);
    }
  }
  if (!noInstruments) {
    rack.addPlugin(GrooveForgeKeyboardPlugin(id: 'kb1', midiChannel: 1));
    rack.addPlugin(GrooveForgeKeyboardPlugin(id: 'kb2', midiChannel: 2));
  }
  final session = looper.projectSession;
  session.tracks.addAll(loops);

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
        ChangeNotifierProvider<DrumGeneratorEngine>.value(value: drums),
        ChangeNotifierProvider<BassGeneratorEngine>.value(value: bass),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(
          body: SingleChildScrollView(child: LooperGrid()),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();

  try {
    await body(looper, session);
  } finally {
    await tester.pumpWidget(const SizedBox.shrink());
    rack.dispose();
    looper.dispose();
    bass.dispose();
    drums.dispose();
    // Recording starts the transport, whose ticker is a timer.
    transport.stop();
    await tester.pump(const Duration(seconds: 1));
  }
}

/// Opens the clip labelled [label] on the piano roll, then its settings.
Future<void> openSettings(WidgetTester tester, String label) async {
  await tester.tap(find.bySemanticsLabel(RegExp(label)));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Clip settings'));
  await tester.pumpAndSettle();
}

/// The empty cell of the keyboard on MIDI [channel] in [part].
Finder _emptyCell(int channel, String part) =>
    find.bySemanticsLabel('Record GrooveForge Keyboard · ch $channel in $part');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('shape', () {
    testWidgets('one column per part, in song order, then Free', (
      tester,
    ) async {
      await withGrid(tester, width: 1280, body: (looper, s) async {
        final xs = [
          for (final name in ['Verse', 'Chorus', 'Bridge', 'Free'])
            tester.getTopLeft(find.text(name)).dx,
        ];
        expect([...xs]..sort(), xs, reason: 'left to right in song order');
        // The chorus is played three times, the verse twice.
        expect(find.text('×3'), findsOneWidget);
        expect(find.text('×2'), findsOneWidget);
      });
    });

    testWidgets('a named part is a column of its own, by its name', (
      tester,
    ) async {
      await withGrid(
        tester,
        width: 1280,
        form: const DrumSongForm(enabled: true, blocks: [
          DrumSongBlock(kind: DrumBlockKind.verse),
          DrumSongBlock(kind: DrumBlockKind.verse, partName: 'Verse B'),
          DrumSongBlock(kind: DrumBlockKind.verse),
        ]),
        body: (looper, s) async {
          final xs = [
            for (final name in ['Verse', 'Verse B', 'Free'])
              tester.getTopLeft(find.text(name)).dx,
          ];
          expect([...xs]..sort(), xs);
          expect(find.text('×2'), findsOneWidget, reason: 'two plain verses');
          expect(_emptyCell(1, 'Verse B'), findsOneWidget);
        },
      );
    });

    testWidgets('without a song form, only the free column', (tester) async {
      await withGrid(
        tester,
        form: const DrumSongForm(),
        body: (looper, s) async {
          expect(find.text('Free'), findsOneWidget);
          expect(find.text('Verse'), findsNothing);
          expect(_emptyCell(1, 'Free'), findsOneWidget);
          expect(_emptyCell(2, 'Free'), findsOneWidget);
        },
      );
    });

    testWidgets('a loop whose instrument is gone keeps a row', (tester) async {
      await withGrid(
        tester,
        loops: [_loop('lost', 'slot-9', null)],
        body: (looper, s) async {
          expect(find.text('Instrument removed'), findsOneWidget);
        },
      );
    });

    testWidgets('no instrument: the grid says how to start', (tester) async {
      await withGrid(tester, noInstruments: true, body: (looper, s) async {
        expect(find.text('Add an instrument to the rack to record it here.'),
            findsOneWidget);
      });
    });
  });

  group('cells', () {
    testWidgets('passes on the same cell are one clip with its layers', (
      tester,
    ) async {
      await withGrid(
        tester,
        loops: [
          _loop('a', 'kb1', DrumBlockKind.chorus),
          _loop('b', 'kb1', DrumBlockKind.chorus),
          _loop('c', 'kb2', DrumBlockKind.verse),
        ],
        body: (looper, s) async {
          expect(
            find.bySemanticsLabel(RegExp(r'Chorus, 2 layers: open the clip')),
            findsOneWidget,
          );
          expect(
            find.bySemanticsLabel(RegExp(r'Verse, 1 layer: open the clip')),
            findsOneWidget,
          );
          // The cells with a clip offer no recording any more.
          expect(_emptyCell(1, 'Chorus'), findsNothing);
          expect(_emptyCell(2, 'Chorus'), findsOneWidget);
        },
      );
    });

    testWidgets('an empty cell records its instrument in its part', (
      tester,
    ) async {
      await withGrid(tester, body: (looper, s) async {
        await tester.tap(_emptyCell(2, 'Chorus'));
        await tester.pump();
        expect(s.state, LooperState.waitingForSection);
        expect(s.passBlock!.kind, DrumBlockKind.chorus);
        expect(s.passSource, 'kb2');
        expect(find.text('REC'), findsOneWidget);

        // Tapped again, the red cell gives the wait up.
        await tester.tap(find.text('REC'));
        await tester.pump();
        expect(s.state, LooperState.idle);
        expect(find.text('REC'), findsNothing);
      });
    });

    testWidgets('while one cell waits, the others do not record', (
      tester,
    ) async {
      await withGrid(tester, body: (looper, s) async {
        await tester.tap(_emptyCell(1, 'Verse'));
        await tester.pump();
        await tester.tap(_emptyCell(1, 'Bridge'));
        await tester.pump();
        expect(s.passBlock!.kind, DrumBlockKind.verse);
      });
    });
  });

  group('clip sheet', () {
    testWidgets('the clip settings reach every layer', (tester) async {
      await withGrid(
        tester,
        loops: [
          _loop('a', 'kb1', DrumBlockKind.chorus),
          _loop('b', 'kb1', DrumBlockKind.chorus),
        ],
        body: (looper, s) async {
          await openSettings(tester, 'Chorus, 2 layers');
          expect(find.text('Layer 1 · 1 note'), findsOneWidget);
          expect(find.text('Layer 2 · 1 note'), findsOneWidget);

          await tester.tap(find.text('½×'));
          await tester.pump();
          expect(s.tracks.map((t) => t.speed),
              everyElement(LoopTrackSpeed.half));

          await tester.tap(find.widgetWithText(GFPadToggle, 'Mute'));
          await tester.pump();
          expect(s.tracks.map((t) => t.muted), everyElement(isTrue));
        },
      );
    });

    testWidgets('erasing a layer keeps the clip; its last one closes it', (
      tester,
    ) async {
      await withGrid(
        tester,
        loops: [
          _loop('a', 'kb1', DrumBlockKind.chorus),
          _loop('b', 'kb1', DrumBlockKind.chorus),
        ],
        body: (looper, s) async {
          await openSettings(tester, 'Chorus, 2 layers');
          await tester.tap(find.byTooltip('Erase this layer').first);
          await tester.pumpAndSettle();
          expect(s.tracks.map((t) => t.id), ['b']);
          expect(find.text('Layer 1 · 1 note'), findsOneWidget);

          await tester.tap(find.text('Erase the clip'));
          await tester.pumpAndSettle();
          expect(s.tracks, isEmpty);
          expect(find.text('Erase the clip'), findsNothing,
              reason: 'the sheet closed with its clip');
          expect(find.byType(LooperGrid), findsOneWidget,
              reason: 'and so did its piano roll');
        },
      );
    });

    testWidgets('Record a layer arms the clip\'s cell', (tester) async {
      await withGrid(
        tester,
        loops: [_loop('a', 'kb2', DrumBlockKind.verse)],
        body: (looper, s) async {
          await openSettings(tester, 'Verse, 1 layer');
          await tester.tap(find.text('Record a layer'));
          await tester.pumpAndSettle();
          expect(s.passSource, 'kb2');
          expect(s.passBlock!.kind, DrumBlockKind.verse);
        },
      );
    });
  });

  group('detached blocks', () {
    testWidgets('a clip says how many of its blocks play their own',
        (tester) async {
      final detached = LoopTrack(
        id: 'own',
        sourceSlotId: 'kb1',
        section: DrumBlockKind.chorus,
        blockId: 'c2',
        lengthInBeats: 8,
      );
      await withGrid(
        tester,
        form: const DrumSongForm(enabled: true, blocks: [
          DrumSongBlock(kind: DrumBlockKind.chorus, bars: 2, id: 'c1'),
          DrumSongBlock(kind: DrumBlockKind.chorus, bars: 2, id: 'c2'),
        ]),
        loops: [_loop('a', 'kb1', DrumBlockKind.chorus), detached],
        body: (looper, s) async {
          expect(
            find.bySemanticsLabel(RegExp('Chorus, 1 layer: open the clip, 1 block detached')),
            findsOneWidget,
            reason: 'one clip in the cell, the detached one is not a second',
          );
        },
      );
    });
  });

  group('responsive layout (Rule 1)', () {
    for (final form in const [
      (name: 'phone portrait', width: 360.0, height: 800.0),
      (name: 'phone landscape', width: 740.0, height: 360.0),
      (name: 'tablet', width: 900.0, height: 1200.0),
      (name: 'desktop', width: 1280.0, height: 800.0),
    ]) {
      testWidgets('renders without overflow — ${form.name}', (tester) async {
        await withGrid(
          tester,
          width: form.width,
          height: form.height,
          loops: [
            _loop('a', 'kb1', DrumBlockKind.chorus),
            _loop('b', 'kb2', null),
            _loop('c', 'gone', DrumBlockKind.verse),
          ],
          body: (looper, s) async {
            expect(tester.takeException(), isNull);
          },
        );
      });
    }

    testWidgets('more parts than the phone holds: the grid scrolls sideways',
        (tester) async {
      await withGrid(
        tester,
        width: 360,
        form: const DrumSongForm(enabled: true, blocks: [
          DrumSongBlock(kind: DrumBlockKind.intro, bars: 2),
          DrumSongBlock(kind: DrumBlockKind.verse, bars: 2),
          DrumSongBlock(kind: DrumBlockKind.chorus, bars: 2),
          DrumSongBlock(kind: DrumBlockKind.bridge, bars: 2),
          DrumSongBlock(kind: DrumBlockKind.breakdown, bars: 2),
        ]),
        body: (looper, s) async {
          expect(tester.takeException(), isNull);
          final sideways = find.byWidgetPredicate((w) =>
              w is SingleChildScrollView && w.scrollDirection == Axis.horizontal);
          expect(sideways, findsOneWidget);
        },
      );
    });
  });
  group('a generator line', () {
    /// Opens the Bass Generator's sheet from its band.
    Future<void> openSheet(WidgetTester tester) async {
      await tester.tap(find.textContaining('Played by the generator'));
      await tester.pumpAndSettle();
    }

    testWidgets('shows as a band, freezes into clips, and undoes', (tester) async {
      await withGrid(tester, bassGenerator: true, body: (looper, session) async {
        expect(find.text('generator'), findsOneWidget);
        await openSheet(tester);
        await tester.tap(find.text('Freeze into notes'));
        await tester.pumpAndSettle();

        expect(looper.isFrozenLine('bass'), isTrue);
        // One clip per part: verse, chorus, bridge.
        expect(looper.lineLayers('bass').length, 3);
        expect(find.text('frozen'), findsOneWidget);
        expect(find.textContaining('Played by the generator'), findsNothing);

        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        expect(looper.isFrozenLine('bass'), isFalse);
        expect(looper.lineLayers('bass'), isEmpty);
      });
    });

    testWidgets('back to the generator keeps the clips aside', (tester) async {
      await withGrid(tester, bassGenerator: true, body: (looper, session) async {
        await openSheet(tester);
        await tester.tap(find.text('Freeze into notes'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('frozen'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Back to the generator'));
        await tester.pumpAndSettle();
        expect(looper.isFrozenLine('bass'), isFalse);
        expect(find.textContaining('frozen clips kept aside'), findsOneWidget);
      });
    });

    testWidgets('the help walks through its four cards', (tester) async {
      await withGrid(tester, bassGenerator: true, body: (looper, session) async {
        await openSheet(tester);
        await tester.tap(find.text('Freezing, how does it work?'));
        await tester.pumpAndSettle();
        expect(find.byType(FreezeHelp), findsOneWidget);
        expect(find.text('A generator improvises'), findsOneWidget);
        for (var i = 0; i < 3; i++) {
          await tester.tap(find.text('Next'));
          await tester.pumpAndSettle();
        }
        expect(find.text('You can always go back'), findsOneWidget);
        await tester.tap(find.text('Got it'));
        await tester.pumpAndSettle();
        expect(find.byType(FreezeHelp), findsNothing);
        expect(tester.takeException(), isNull);
      });
    });

    for (final (name, size) in const [
      ('phone', Size(360, 740)),
      ('phone landscape', Size(740, 360)),
      ('desktop', Size(1400, 900)),
    ]) {
      testWidgets('the sheet and the help fit a $name', (tester) async {
        await withGrid(tester,
            width: size.width,
            height: size.height,
            bassGenerator: true, body: (looper, session) async {
          await openSheet(tester);
          expect(find.text('Freeze into notes'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.tap(find.text('Freezing, how does it work?'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });
      });
    }
  });
}
