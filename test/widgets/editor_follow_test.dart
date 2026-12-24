// Widget tests for the clip editors following the playhead.
//
// What is worth pinning down:
//
//   1. **The piano roll turns the page**: when the playhead runs off the
//      right edge, the view jumps so it is on screen again, and when the
//      clip wraps to its start it comes back to the start.
//   2. **The drum grid turns the bar page** the playhead is in.
//   3. **A hand on the view wins**: once the user scrolls (or picks a bar
//      page) while the looper plays, the view stays where they put it
//      until the playhead comes back into it.
//
// The playhead is a value the test moves, the way the engine's clock
// would, so these tests check the editors and not the engine's timing.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/models/drum_song_form.dart';
import 'package:grooveforge/models/loop_track.dart';
import 'package:grooveforge/widgets/looper/piano_roll/drum_grid_canvas.dart';
import 'package:grooveforge/widgets/looper/piano_roll/piano_roll_canvas.dart';

/// A layer of [beats] beats with one C4 at its start.
LoopTrack _layer(double beats) => LoopTrack(
      id: 'a',
      sourceSlotId: 'kb1',
      section: DrumBlockKind.chorus,
      lengthInBeats: beats,
      events: const [
        TimestampedMidiEvent(beatOffset: 0, status: 0x90, data1: 60, data2: 100),
        TimestampedMidiEvent(beatOffset: 1, status: 0x80, data1: 60, data2: 0),
      ],
    );

/// Puts [child] alone on a [width] × [height] screen.
Future<void> _show(WidgetTester tester, Widget child,
    {double width = 800, double height = 500}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    locale: const Locale('en'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: child),
  ));
}

/// Moves the playhead to [phase] and lets a frame of the ticker run.
Future<void> _playAt(WidgetTester tester, List<double> playhead, double phase) async {
  playhead[0] = phase;
  await tester.pump(const Duration(milliseconds: 16));
  await tester.pump(const Duration(milliseconds: 16));
}

void main() {
  group('the piano roll', () {
    /// A 64-beat clip, far wider than the screen even at its widest fit.
    Widget roll(List<double> playhead) => PianoRollCanvas(
          layers: [_layer(64)],
          targetLayerId: 'a',
          length: 64,
          grid: 0.25,
          barBeats: 4,
          chords: const [],
          ghosts: const [],
          playing: true,
          phase: () => playhead[0],
          onCommit: (_, _) {},
          onPickLayer: (_) {},
          onAudition: (_, _) {},
        );

    PianoRollCanvasState state(WidgetTester tester) =>
        tester.state<PianoRollCanvasState>(find.byType(PianoRollCanvas));

    testWidgets('turns the page when the playhead runs off the view',
        (tester) async {
      final playhead = [0.0];
      await _show(tester, roll(playhead));
      await _playAt(tester, playhead, 0);
      final shown = state(tester).lastBeatShown;
      expect(state(tester).firstBeatShown, 0);
      expect(shown, lessThan(64), reason: 'the clip must not fit, for this test');

      // A beat past the right edge: the page turns to show it.
      final beat = shown + 1;
      await _playAt(tester, playhead, beat / 64);
      expect(state(tester).firstBeatShown, lessThan(beat));
      expect(state(tester).lastBeatShown, greaterThan(beat));

      // The clip wraps: back to its start.
      await _playAt(tester, playhead, 0.01);
      expect(state(tester).firstBeatShown, 0);
    });

    testWidgets('a drag on the view holds it until the playhead comes back',
        (tester) async {
      final playhead = [0.0];
      await _show(tester, roll(playhead));
      await _playAt(tester, playhead, 0);
      final width = state(tester).lastBeatShown;

      // The user drags the view to the right, away from the playhead.
      await tester.dragFrom(const Offset(500, 250), const Offset(-300, 0));
      await tester.pump();
      final held = state(tester).firstBeatShown;
      expect(held, greaterThan(0.5));

      // The playhead plays on, off the view to the left: the view stays.
      await _playAt(tester, playhead, 0.1 / 64);
      expect(state(tester).firstBeatShown, held);

      // It enters the view: following starts again from there, and turns
      // the page once it runs off the right edge.
      await _playAt(tester, playhead, (held + 0.5) / 64);
      final past = held + width + 1;
      await _playAt(tester, playhead, past / 64);
      expect(state(tester).lastBeatShown, greaterThan(past));
    });
  });

  group('the drum grid', () {
    /// A 4-bar drum clip: one bar a page on a phone.
    Widget grid(List<double> playhead) => DrumGridCanvas(
          layers: [_layer(16)],
          targetLayerId: 'a',
          length: 16,
          barBeats: 4,
          step: 0.25,
          playing: true,
          phase: () => playhead[0],
          onCommit: (_, _) {},
          onAudition: (_, _) {},
        );

    DrumGridCanvasState state(WidgetTester tester) =>
        tester.state<DrumGridCanvasState>(find.byType(DrumGridCanvas));

    testWidgets('shows the bar the playhead is in', (tester) async {
      final playhead = [0.0];
      await _show(tester, grid(playhead), width: 390, height: 700);
      await _playAt(tester, playhead, 0);
      expect(state(tester).firstBarShown, 0);
      await _playAt(tester, playhead, 9 / 16); // beat 9: bar 3
      expect(state(tester).firstBarShown, 2);
      await _playAt(tester, playhead, 0.01);
      expect(state(tester).firstBarShown, 0);
    });

    testWidgets('a bar picked by hand stays until the playhead reaches it',
        (tester) async {
      final playhead = [0.0];
      await _show(tester, grid(playhead), width: 390, height: 700);
      await _playAt(tester, playhead, 0);

      // The user picks bar 4 while bar 1 plays.
      await tester.tap(find.text('4'));
      await _playAt(tester, playhead, 1 / 16);
      expect(state(tester).firstBarShown, 3);
      await _playAt(tester, playhead, 5 / 16); // bar 2: still bar 4 shown
      expect(state(tester).firstBarShown, 3);

      // The playhead reaches bar 4, then wraps: following again.
      await _playAt(tester, playhead, 13 / 16);
      await _playAt(tester, playhead, 0.01);
      expect(state(tester).firstBarShown, 0);
    });
  });
}
