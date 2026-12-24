// Widget tests for the MIDI Looper / Sequencer's tracker view.
//
// What is worth pinning down, none of it pixel layout:
//
//   1. **It opens from the grid**: a part's head opens the part, its notes
//      on their lines, and says the edit is heard in every block.
//   2. **Writing reaches the engine**: a key of the pad, a note-off, the
//      computer keyboard's hex digits and the effect list all change the
//      loop the engine plays (its events and its effects), not a copy.
//   3. **A track with no clip gets one** when a note is typed in it.
//   4. **It fits every form factor** (Rule 1), phone portrait included.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/models/drum_song_form.dart';
import 'package:grooveforge/models/grooveforge_keyboard_plugin.dart';
import 'package:grooveforge/models/loop_track.dart';
import 'package:grooveforge/models/sequencer.dart';
import 'package:grooveforge/models/tracker_effect.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/looper_engine.dart';
import 'package:grooveforge/services/rack_state.dart';
import 'package:grooveforge/services/song_structure.dart';
import 'package:grooveforge/services/transport_engine.dart';
import 'package:grooveforge/widgets/looper/looper_grid.dart';
import 'package:grooveforge/widgets/looper/tracker/tracker_page.dart';

/// A chorus loop of one C4 on the first beat, from the keyboard "kb1".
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

/// A rack that notes what it is asked to sound instead of reaching the
/// native synth, which widget tests do not load.
class _QuietRack extends RackState {
  _QuietRack(super.engine, super.transport, super.graph);

  @override
  void replayLoopNote(String slotId, int status, int key, int velocity) {}
}

/// A looper whose clips play at a phase the test sets, the way the
/// engine's clock would move them.
class _PlayingLooper extends LooperEngine {
  _PlayingLooper(super.transport, {super.song});

  /// Where every clip is, 0 to 1.
  double phase = 0;

  @override
  double? playbackPhase(String slotId, LoopTrack track) =>
      projectSession.isPlayingActive ? phase : null;

  /// Starts the project's loops playing, as far as the screens can tell.
  void play() {
    projectSession.state = LooperState.playing;
    notifyListeners();
  }
}

/// Builds the grid (keyboards "kb1" and "kb2") in a [width] × [height]
/// window, opens the chorus in the tracker, runs [body], then tears down.
Future<void> _withTracker(
  WidgetTester tester, {
  double width = 1440,
  double height = 900,
  required Future<void> Function(LooperSession session) body,
  Future<void> Function(_PlayingLooper looper)? whilePlaying,
}) async {
  final engine = AudioEngine();
  final transport = TransportEngine();
  final rack = _QuietRack(engine, transport, AudioGraph());
  final song = SongStructure(transport)..setForm(_form);
  final looper = _PlayingLooper(transport, song: song);
  rack.addPlugin(GrooveForgeKeyboardPlugin(id: 'kb1', midiChannel: 1));
  rack.addPlugin(GrooveForgeKeyboardPlugin(id: 'kb2', midiChannel: 2));
  final session = looper.projectSession;
  session.tracks.add(_chorus());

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
  // The heads: verse, chorus, bridge, then the free column.
  await tester.tap(find.byTooltip('Open the part in the tracker').at(1));
  await tester.pumpAndSettle();
  expect(find.byType(TrackerPage), findsOneWidget);

  try {
    await body(session);
    if (whilePlaying != null) await whilePlaying(looper);
  } finally {
    await tester.pumpWidget(const SizedBox.shrink());
    rack.dispose();
    looper.dispose();
    transport.stop();
    await tester.pump(const Duration(seconds: 1));
  }
}

/// The notes of the chorus layer of [slotId].
List<ClipNote> _notes(LooperSession s, String slotId) {
  final layer = s.tracks.firstWhere((t) => t.sourceSlotId == slotId);
  return splitNotes(layer.events, layer.lengthInBeats).notes;
}

/// Taps the cell of [column] on [line].
Future<void> _pick(WidgetTester tester, int line, int column) async {
  await tester.tap(find.byKey(ValueKey('tracker-cell-$line-$column')));
  await tester.pump();
}

/// Whether a text span showing [text] is on screen.
Finder _rich(String text) => find.byWidgetPredicate(
    (w) => w is RichText && w.text.toPlainText().contains(text));

void main() {
  testWidgets('opens on the part, its note on line 00, linked to its blocks',
      (tester) async {
    await _withTracker(tester, body: (s) async {
      expect(find.text('Chorus · tracker'), findsOneWidget);
      expect(find.textContaining('all 3 Chorus blocks'), findsOneWidget);
      expect(_rich('C-4 32'), findsOneWidget); // velocity 100 is volume 50, hex 32
    });
  });

  testWidgets('a pad key writes a note in the loop, ringing to the end',
      (tester) async {
    await _withTracker(tester, width: 390, height: 844, body: (s) async {
      await _pick(tester, 8, 0); // beat 2
      await tester.tap(find.byKey(const ValueKey('tracker-key-64')));
      await tester.pump();
      final e = _notes(s, 'kb1').firstWhere((n) => n.pitch == 64);
      expect(e.start, 2);
      expect(e.end, 8);
    });
  });

  testWidgets('a note-off stops the ringing note', (tester) async {
    await _withTracker(tester, width: 390, height: 844, body: (s) async {
      await _pick(tester, 2, 0); // beat 0.5, inside the C4
      await tester.tap(find.widgetWithText(OutlinedButton, '=== off'));
      await tester.pump();
      expect(_notes(s, 'kb1').single.end, 0.5);
    });
  });

  testWidgets('three hex digits type an effect on the keyboard', (tester) async {
    await _withTracker(tester, body: (s) async {
      await _pick(tester, 4, 1); // kb1's effect column, beat 1
      for (final key in [
        LogicalKeyboardKey.digit3,
        LogicalKeyboardKey.digit0,
        LogicalKeyboardKey.digit8,
      ]) {
        await tester.sendKeyEvent(key);
      }
      await tester.pump();
      final effect = s.tracks.single.effects.single;
      expect(effect.command, TrackerCommand.glide);
      expect(effect.param, 8);
      expect(effect.beat, 1);
      expect(_rich('308'), findsWidgets); // the cell and the status line
    });
  });

  testWidgets('the keyboard plays the piano rows from the octave picked',
      (tester) async {
    await _withTracker(tester, body: (s) async {
      await _pick(tester, 8, 0);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyC); // E of octave 4
      await tester.pump();
      expect(_notes(s, 'kb1').map((n) => n.pitch), contains(64));
    });
  });

  testWidgets('an effect picked in words is written on the line',
      (tester) async {
    await _withTracker(tester, width: 390, height: 844, body: (s) async {
      await _pick(tester, 0, 0);
      await tester.tap(find.text('Effect…'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Vibrato'));
      await tester.pump();
      await tester.tap(find.text('Write 444'));
      await tester.pumpAndSettle();
      expect(s.tracks.single.effects.single.command, TrackerCommand.vibrato);
    });
  });

  testWidgets('a note typed for a track with no clip makes its clip',
      (tester) async {
    await _withTracker(tester, body: (s) async {
      // kb1 takes a note column and its effects: kb2's notes come third.
      await _pick(tester, 0, 2);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ); // C of octave 4
      await tester.pump();
      final made = s.tracks.where((t) => t.sourceSlotId == 'kb2').single;
      expect(made.section, DrumBlockKind.chorus);
      expect(made.lengthInBeats, 8);
      expect(_notes(s, 'kb2').single.pitch, 60);
    });
  });

  group('following the playhead', () {
    /// The tracker's lines, the list scrolled to follow the playhead.
    ScrollController lines(WidgetTester tester) => tester
        .widgetList<ListView>(find.byType(ListView))
        .firstWhere((l) => l.itemExtent != null)
        .controller!;

    /// Moves every clip to [phase] and lets the ticker run a frame.
    Future<void> playAt(WidgetTester tester, _PlayingLooper looper, double phase) async {
      looper.phase = phase;
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pump(const Duration(milliseconds: 16));
    }

    testWidgets('keeps the line played in the middle of the screen',
        (tester) async {
      await _withTracker(tester, width: 390, height: 844, body: (_) async {},
          whilePlaying: (looper) async {
        looper.play();
        await playAt(tester, looper, 0);
        final list = lines(tester);
        expect(list.offset, 0);
        expect(list.position.maxScrollExtent, greaterThan(0),
            reason: 'the part must not fit, for this test');

        // Line 16 of 32 plays: it sits in the middle of the list.
        await playAt(tester, looper, 16 / 32);
        final row = 22.0;
        final middle = list.offset + list.position.viewportDimension / 2;
        expect((16 * row + row / 2 - middle).abs(), lessThan(row),
            reason: 'line 16 out of the middle');
        // The part wraps: back to the top.
        await playAt(tester, looper, 0);
        expect(list.offset, 0);
      });
    });

    testWidgets('a scroll by hand holds the lines until the playhead is back',
        (tester) async {
      await _withTracker(tester, width: 390, height: 844, body: (_) async {},
          whilePlaying: (looper) async {
        looper.play();
        await playAt(tester, looper, 0);
        final list = lines(tester);
        final max = list.position.maxScrollExtent;

        // The user scrolls to the end while line 0 plays.
        await tester.drag(find.byKey(const ValueKey('tracker-cell-2-0')), const Offset(0, -2000));
        // The playhead's ticker never settles: let the fling run out.
        for (var i = 0; i < 4; i++) {
          await tester.pump(const Duration(milliseconds: 500));
        }
        expect(list.offset, max);
        await playAt(tester, looper, 1 / 32);
        expect(list.offset, max, reason: 'line 1 is off screen: left alone');

        // The playhead reaches the lines shown: following again.
        await playAt(tester, looper, 31 / 32);
        await playAt(tester, looper, 0);
        expect(list.offset, 0);
      });
    });
  });

  group('responsive layout (Rule 1)', () {
    for (final (name, size) in const [
      ('phone', Size(390, 844)),
      ('phone landscape', Size(740, 360)),
      ('tablet', Size(1000, 700)),
      ('desktop', Size(1440, 900)),
    ]) {
      testWidgets('fits a $name', (tester) async {
        await _withTracker(tester, width: size.width, height: size.height, body: (s) async {
          expect(tester.takeException(), isNull);
        });
      });
    }
  });
}
