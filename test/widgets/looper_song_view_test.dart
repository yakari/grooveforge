// Widget tests for the MIDI Looper / Sequencer's song view, where blocks
// are detached from their part.
//
// What is worth pinning down here, none of it pixel layout:
//
//   1. **A change's reach is shown before it is made**: picking a chorus
//      says, in words, which other choruses play the same clip, and the
//      piano roll it opens says how many blocks the edit changes.
//   2. **Detach and back**: "Detach this block" gives the block its own
//      copy, in the engine, and the other choruses stop counting it; "Back
//      to the clip" asks, then erases the copy.
//   3. **It fits every form factor** (Rule 1): a long song scrolls
//      sideways, and linked blocks out of sight are named at the edge.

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
import 'package:grooveforge/widgets/looper/looper_song_view.dart';
import 'package:grooveforge/widgets/looper/piano_roll/piano_roll_page.dart';

/// A chorus loop of the keyboard on channel 1: one C4.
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

/// Verse, chorus, verse, chorus, bridge, chorus, each [bars] long.
DrumSongForm _form({int bars = 2}) => DrumSongForm(enabled: true, blocks: [
      for (final kind in const [
        DrumBlockKind.verse,
        DrumBlockKind.chorus,
        DrumBlockKind.verse,
        DrumBlockKind.chorus,
        DrumBlockKind.bridge,
        DrumBlockKind.chorus,
      ])
        DrumSongBlock(kind: kind, bars: bars),
    ]);

/// A rack that keeps the notes it is asked to sound away from the native
/// synth, which widget tests do not load.
class QuietRack extends RackState {
  QuietRack(super.engine, super.transport, super.graph);

  @override
  void replayLoopNote(String slotId, int status, int key, int velocity) {}
}

/// Builds the song view (one keyboard, "kb1" on channel 1) in a [width] ×
/// [height] window, runs [body], then tears the tree down.
Future<void> withSongView(
  WidgetTester tester, {
  double width = 1440,
  double height = 900,
  DrumSongForm? form,
  List<LoopTrack> loops = const [],
  required Future<void> Function(LooperSession session, SongStructure song) body,
}) async {
  final engine = AudioEngine();
  final transport = TransportEngine();
  final rack = QuietRack(engine, transport, AudioGraph());
  final song = SongStructure(transport)..setForm(form ?? _form());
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
          body: SingleChildScrollView(child: LooperSongView()),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();

  try {
    await body(session, song);
  } finally {
    await tester.pumpWidget(const SizedBox.shrink());
    rack.dispose();
    looper.dispose();
    transport.stop();
    await tester.pump(const Duration(seconds: 1));
  }
}

/// Picks the keyboard's tile in the block named [block] ("Chorus 2").
Future<void> pick(WidgetTester tester, String block) async {
  await tester.tap(find.bySemanticsLabel(RegExp('ch 1, $block')));
  await tester.pumpAndSettle();
}

void main() {
  group('a linked block', () {
    testWidgets('says which other blocks a change reaches', (tester) async {
      await withSongView(
        tester,
        loops: [_chorus()],
        body: (s, song) async {
          expect(find.textContaining('Tap a block'), findsOneWidget);
          await pick(tester, 'Chorus 2');
          expect(
            find.text('Linked: editing this block also changes Chorus 1 and Chorus 3.'),
            findsOneWidget,
          );
          expect(find.text('all 3 Chorus blocks at once'), findsOneWidget);
        },
      );
    });

    testWidgets('opens on a piano roll that changes every chorus', (tester) async {
      await withSongView(
        tester,
        loops: [_chorus()],
        body: (s, song) async {
          await pick(tester, 'Chorus 2');
          await tester.tap(find.text('Edit the notes'));
          await tester.pumpAndSettle();
          expect(find.byType(PianoRollPage), findsOneWidget);
          expect(find.text('Changes all 3 Chorus blocks'), findsOneWidget);
        },
      );
    });

    testWidgets('a block with nothing yet offers to write it', (tester) async {
      await withSongView(
        tester,
        body: (s, song) async {
          await pick(tester, 'Verse 1');
          expect(find.text('Nothing plays here yet.'), findsOneWidget);
          await tester.tap(find.text('Write the notes'));
          await tester.pumpAndSettle();
          expect(find.byType(PianoRollPage), findsOneWidget);
          expect(s.tracks.single.section, DrumBlockKind.verse);
          expect(s.tracks.single.blockId, isNull, reason: 'the part\'s clip');
        },
      );
    });
  });

  group('detaching', () {
    testWidgets('gives the block its own copy; the others no longer count it',
        (tester) async {
      await withSongView(
        tester,
        loops: [_chorus()],
        body: (s, song) async {
          await pick(tester, 'Chorus 2');
          await tester.tap(find.text('Detach this block'));
          await tester.pumpAndSettle();

          final second = song.form.blocks[3].id;
          expect(s.tracks.map((t) => t.blockId), [null, second]);
          expect(find.textContaining('Detached: this block has its own clip'), findsOneWidget);
          expect(find.bySemanticsLabel(RegExp('Chorus 2, detached')), findsOneWidget);

          await pick(tester, 'Chorus 1');
          expect(
            find.text('Linked: editing this block also changes Chorus 3.'),
            findsOneWidget,
          );
          await tester.tap(find.text('Edit the notes'));
          await tester.pumpAndSettle();
          expect(find.text('Changes 2 of the 3 Chorus blocks'), findsOneWidget);
        },
      );
    });

    testWidgets('its piano roll changes that block only', (tester) async {
      await withSongView(
        tester,
        loops: [_chorus()],
        body: (s, song) async {
          await pick(tester, 'Chorus 2');
          await tester.tap(find.text('Detach this block'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Edit the notes'));
          await tester.pumpAndSettle();
          expect(
            find.text('Only in Chorus 2: the other Chorus blocks do not change'),
            findsOneWidget,
          );
          expect(find.textContaining('Chorus 2'), findsWidgets, reason: 'in the title too');
        },
      );
    });

    testWidgets('back to the clip asks, then erases the copy', (tester) async {
      await withSongView(
        tester,
        loops: [_chorus()],
        body: (s, song) async {
          await pick(tester, 'Chorus 2');
          await tester.tap(find.text('Detach this block'));
          await tester.pumpAndSettle();

          await tester.tap(find.text('Back to the Chorus clip'));
          await tester.pumpAndSettle();
          expect(s.tracks, hasLength(2), reason: 'nothing erased before the answer');
          await tester.tap(find.widgetWithText(FilledButton, 'Back to the Chorus clip'));
          await tester.pumpAndSettle();

          expect(s.tracks.map((t) => t.id), ['a']);
          expect(
            find.text('Linked: editing this block also changes Chorus 1 and Chorus 3.'),
            findsOneWidget,
          );
        },
      );
    });
  });

  group('responsive layout (Rule 1)', () {
    for (final (name, size) in const [
      ('phone', Size(360, 800)),
      ('phone landscape', Size(740, 360)),
      ('tablet', Size(1000, 700)),
      ('desktop', Size(1440, 900)),
    ]) {
      testWidgets('fits a $name', (tester) async {
        await withSongView(
          tester,
          width: size.width,
          height: size.height,
          form: _form(bars: 8),
          loops: [_chorus()],
          body: (s, song) async {
            await pick(tester, 'Chorus 1');
            expect(tester.takeException(), isNull);
          },
        );
      });
    }

    testWidgets('on a phone, linked blocks out of sight are named at the edge',
        (tester) async {
      await withSongView(
        tester,
        width: 360,
        form: _form(bars: 8),
        loops: [_chorus()],
        body: (s, song) async {
          await pick(tester, 'Chorus 1');
          expect(find.text('Chorus 2, Chorus 3 ›'), findsOneWidget);
        },
      );
    });

    testWidgets('without a song form, it says how to get one', (tester) async {
      await withSongView(
        tester,
        form: const DrumSongForm(),
        body: (s, song) async {
          expect(find.textContaining('along the song form'), findsOneWidget);
        },
      );
    });
  });
}
