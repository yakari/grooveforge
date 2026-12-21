// Widget tests for the MIDI Looper / Sequencer's piano roll.
//
// What is worth pinning down here, none of it pixel layout:
//
//   1. **It opens from the grid**: tapping a clip opens it, long-pressing
//      an empty cell makes an empty clip to write in (taken away again if
//      nothing was written).
//   2. **Writing reaches the engine**: a tap on an empty spot adds a note
//      to the layer the loop plays, a long press on a note erases it. The
//      tests read the loop's MIDI events, not the canvas' own list, so a
//      canvas that forgot to commit would fail (see "tests must drive the
//      engine" in the project notes).
//   3. **A linked clip says so**: a clip of a part played three times
//      changes all three blocks, and the header says it in words.
//   4. **It fits every form factor** (Rule 1), phone landscape included.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/models/drum_song_form.dart';
import 'package:grooveforge/models/grooveforge_keyboard_plugin.dart';
import 'package:grooveforge/models/loop_track.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/looper_engine.dart';
import 'package:grooveforge/services/rack_state.dart';
import 'package:grooveforge/services/song_structure.dart';
import 'package:grooveforge/services/transport_engine.dart';
import 'package:grooveforge/widgets/looper/looper_grid.dart';
import 'package:grooveforge/widgets/looper/piano_roll/piano_roll_canvas.dart';
import 'package:grooveforge/widgets/looper/piano_roll/piano_roll_page.dart';

/// A chorus loop of one C4 on the first beat, recorded from the keyboard
/// on channel 1.
LoopTrack _chorus() => LoopTrack(
      id: 'a',
      sourceSlotId: 'kb1',
      section: DrumBlockKind.chorus,
      lengthInBeats: 8,
      events: const [
        TimestampedMidiEvent(beatOffset: 0, status: 0x90, data1: 60, data2: 100),
        TimestampedMidiEvent(beatOffset: 1, status: 0x80, data1: 60, data2: 0),
      ],
    );

/// A verse, then a chorus played three times around a bridge.
const _form = DrumSongForm(enabled: true, blocks: [
  DrumSongBlock(kind: DrumBlockKind.verse, bars: 2),
  DrumSongBlock(kind: DrumBlockKind.chorus, bars: 2),
  DrumSongBlock(kind: DrumBlockKind.verse, bars: 2),
  DrumSongBlock(kind: DrumBlockKind.chorus, bars: 2),
  DrumSongBlock(kind: DrumBlockKind.bridge, bars: 2),
  DrumSongBlock(kind: DrumBlockKind.chorus, bars: 2),
]);

/// A rack that notes the loop notes it is asked to sound instead of
/// reaching the native synth, which widget tests do not load.
class QuietRack extends RackState {
  QuietRack(super.engine, super.transport, super.graph);

  /// The (status, key) pairs replayed, in order.
  final List<(int, int)> replayed = [];

  @override
  void replayLoopNote(String slotId, int status, int key, int velocity) =>
      replayed.add((status & 0xF0, key));
}

/// Builds the grid (one keyboard, "kb1" on channel 1) in a [width] ×
/// [height] window, runs [body], then tears the tree down.
Future<void> withLooper(
  WidgetTester tester, {
  double width = 1440,
  double height = 900,
  List<LoopTrack> loops = const [],
  required Future<void> Function(LooperSession session, QuietRack rack)
      body,
}) async {
  final engine = AudioEngine();
  final transport = TransportEngine();
  final rack = QuietRack(engine, transport, AudioGraph());
  final song = SongStructure(transport)..setForm(_form);
  final looper = LooperEngine(transport, song: song);
  rack.addPlugin(GrooveForgeKeyboardPlugin(id: 'kb1', midiChannel: 1));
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
    await body(session, rack);
  } finally {
    await tester.pumpWidget(const SizedBox.shrink());
    rack.dispose();
    looper.dispose();
    transport.stop();
    await tester.pump(const Duration(seconds: 1));
  }
}

/// Opens the chorus clip on the piano roll.
Future<void> openChorus(WidgetTester tester) async {
  await tester.tap(find.bySemanticsLabel(RegExp('Chorus, 1 layer')));
  await tester.pumpAndSettle();
  expect(find.byType(PianoRollPage), findsOneWidget);
}

/// The canvas' state, to find where a note sits on screen.
PianoRollCanvasState _canvas(WidgetTester tester) =>
    tester.state<PianoRollCanvasState>(find.byType(PianoRollCanvas));

/// The pitches of the note-ons of the loop [id], in time order.
List<int> _noteOns(LooperSession s, String id) => s.tracks
    .firstWhere((t) => t.id == id)
    .events
    .where((e) => e.status & 0xF0 == 0x90 && e.data2 > 0)
    .map((e) => e.data1)
    .toList();

void main() {
  group('opening', () {
    testWidgets('a linked clip says it changes all its blocks', (tester) async {
      await withLooper(
        tester,
        loops: [_chorus()],
        body: (s, rack) async {
          await openChorus(tester);
          expect(find.text('Changes all 3 Chorus blocks'), findsOneWidget);
        },
      );
    });

    testWidgets('an empty cell makes a clip, taken away if left empty',
        (tester) async {
      await withLooper(
        tester,
        body: (s, rack) async {
          await tester.longPress(
            find.bySemanticsLabel(RegExp('Record GrooveForge Keyboard · ch 1 in Verse')),
          );
          await tester.pumpAndSettle();
          expect(find.byType(PianoRollPage), findsOneWidget);
          expect(s.tracks, hasLength(1), reason: 'an empty clip to write in');

          await tester.tap(find.byType(BackButton));
          await tester.pumpAndSettle();
          expect(s.tracks, isEmpty, reason: 'nothing was written in it');
        },
      );
    });
  });

  group('writing', () {
    testWidgets('a tap on an empty spot adds a note to the loop',
        (tester) async {
      await withLooper(
        tester,
        loops: [_chorus()],
        body: (s, rack) async {
          await openChorus(tester);
          await tester.tapAt(_canvas(tester).globalPointFor(4.1, 64));
          // Let the note played to be heard end.
          await tester.pump(const Duration(milliseconds: 400));
          expect(_noteOns(s, 'a'), [60, 64]);
          expect(rack.replayed, [(0x90, 64), (0x80, 64)],
              reason: 'the new note is played to be heard, then let go');
        },
      );
    });

    testWidgets('a long press on a note erases it from the loop',
        (tester) async {
      await withLooper(
        tester,
        loops: [_chorus()],
        body: (s, rack) async {
          await openChorus(tester);
          await tester.longPressAt(_canvas(tester).globalPointFor(0.5, 60));
          await tester.pump(const Duration(milliseconds: 400));
          expect(_noteOns(s, 'a'), isEmpty);
        },
      );
    });
  });

  group('responsive layout (Rule 1)', () {
    for (final (name, size) in const [
      ('phone landscape', Size(740, 360)),
      ('tablet', Size(1000, 700)),
      ('desktop', Size(1440, 900)),
    ]) {
      testWidgets('fits a $name', (tester) async {
        await withLooper(
          tester,
          width: size.width,
          height: size.height,
          loops: [_chorus()],
          body: (s, rack) async {
            await openChorus(tester);
            expect(tester.takeException(), isNull);
          },
        );
      });
    }
  });
}
