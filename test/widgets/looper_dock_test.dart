// Widget tests for the project's MIDI Looper dock: its bar, always under
// the transport bar, and the drawer the bar opens above the rack.
//
// What is worth pinning down here:
//
//   1. **The bar's bin asks before erasing.** It sits right under the
//      transport bar's Play: a stray tap must not wipe every loop (a user
//      lost an unsaved beat that way, the autosave overwritten half a second
//      later).
//   2. **The chevron opens and closes the drawer**, which pushes the rack
//      down rather than covering it.
//   3. **The drawer never takes the whole screen**: dragged all the way, a
//      strip of rack stays, and the handle there leads back to it.
//   4. **Let go, the drawer settles at a notch**: closed, half or nearly
//      full.
//   5. **The compact fold hides it**, with the other bars.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/models/loop_track.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/cc_mapping_service.dart';
import 'package:grooveforge/services/looper_engine.dart';
import 'package:grooveforge/services/rack_state.dart';
import 'package:grooveforge/services/song_structure.dart';
import 'package:grooveforge/services/transport_engine.dart';
import 'package:grooveforge/widgets/looper/looper_dock.dart';
import 'package:grooveforge/widgets/looper/looper_panel.dart';

/// Key of the stand-in rack under the dock, to measure the room it keeps.
const _rackKey = Key('rack');

/// Builds a [LooperDock] over a stand-in rack on a [width] × [height]
/// screen, runs [body], then tears the tree down.
///
/// The looper holds one finished loop. Disposal happens inside the test
/// body: [RackState] starts a ticker the framework would flag as pending.
Future<void> withDock(
  WidgetTester tester, {
  double width = 400,
  double height = 800,
  bool barHidden = false,
  required Future<void> Function(LooperEngine looper) body,
}) async {
  final engine = AudioEngine();
  final transport = TransportEngine();
  final rack = RackState(engine, transport, AudioGraph());
  final song = SongStructure(transport);
  final looper = LooperEngine(transport, song: song);
  looper.projectSession.tracks.add(LoopTrack(
    id: 't1',
    sourceSlotId: 'kb1',
    lengthInBeats: 4,
    events: [
      TimestampedMidiEvent(beatOffset: 0, status: 0x90, data1: 60, data2: 100),
    ],
  ));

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
        Provider<CcMappingService>.value(value: CcMappingService()),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: LooperDock(
            barHidden: barHidden,
            child: const SizedBox.expand(
              key: _rackKey,
              child: ColoredBox(color: Colors.black),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();

  try {
    await body(looper);
  } finally {
    await tester.pumpWidget(const SizedBox.shrink());
    rack.dispose();
    looper.dispose();
    transport.stop();
    await tester.pump(const Duration(seconds: 4));
  }
}

/// The height the stand-in rack is given.
double rackHeight(WidgetTester tester) =>
    tester.getSize(find.byKey(_rackKey)).height;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the bar is there, drawer closed, and its bin asks once', (
    tester,
  ) async {
    // The narrowest phone: Clear's question must still fit on the bar.
    await withDock(tester, width: 360, body: (looper) async {
      expect(find.byType(LooperBarRow), findsOneWidget);
      expect(find.byType(LooperPanel), findsNothing);

      final bin = find.byIcon(Icons.delete_outline);
      expect(bin, findsOneWidget);
      await tester.tap(bin);
      await tester.pump();
      expect(looper.projectSession.tracks, hasLength(1),
          reason: 'one tap only asks');
      expect(find.text('Clear 1 track?'), findsOneWidget,
          reason: 'the question shows on the bar, not only in a tooltip');

      await tester.tap(bin);
      await tester.pump();
      expect(looper.projectSession.tracks, isEmpty);
    });
  });

  testWidgets('the chevron opens the drawer above the rack, and closes it', (
    tester,
  ) async {
    await withDock(tester, body: (looper) async {
      final closedRack = rackHeight(tester);
      await tester.tap(find.byTooltip('Open the looper'));
      await tester.pumpAndSettle();
      expect(find.byType(LooperPanel), findsOneWidget);
      expect(rackHeight(tester), lessThan(closedRack),
          reason: 'the drawer pushes the rack down, it does not cover it');

      await tester.tap(find.byTooltip('Close the looper'));
      await tester.pumpAndSettle();
      expect(find.byType(LooperPanel), findsNothing);
      expect(rackHeight(tester), closedRack);
    });
  });

  testWidgets('dragged all the way, a strip of rack stays, and leads back', (
    tester,
  ) async {
    await withDock(tester, body: (looper) async {
      await tester.tap(find.byTooltip('Open the looper'));
      await tester.pumpAndSettle();
      await tester.drag(
        find.byTooltip('Drag to resize the looper'),
        const Offset(0, 2000),
      );
      await tester.pumpAndSettle();
      expect(rackHeight(tester), 64);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Back to the rack'));
      await tester.pumpAndSettle();
      expect(find.byType(LooperPanel), findsNothing);
    });
  });

  testWidgets('let go, the drawer settles at the nearest notch', (
    tester,
  ) async {
    await withDock(tester, body: (looper) async {
      await tester.tap(find.byTooltip('Open the looper'));
      await tester.pumpAndSettle();
      final half = rackHeight(tester);

      // A little past half: back to half.
      await tester.drag(
        find.byTooltip('Drag to resize the looper'),
        const Offset(0, 60),
      );
      await tester.pumpAndSettle();
      expect(rackHeight(tester), half);

      // Pushed nearly shut: it closes.
      await tester.drag(
        find.byTooltip('Drag to resize the looper'),
        const Offset(0, -2000),
      );
      await tester.pumpAndSettle();
      expect(find.byType(LooperPanel), findsNothing);
    });
  });

  testWidgets('the compact fold hides the bar with the other bars', (
    tester,
  ) async {
    await withDock(tester, barHidden: true, body: (looper) async {
      expect(find.byType(LooperBarRow), findsNothing);
      expect(rackHeight(tester), 800);
    });
  });

  for (final form in const [
    (name: 'phone', width: 360.0, height: 740.0),
    (name: 'phone landscape', width: 740.0, height: 360.0),
    (name: 'desktop', width: 1280.0, height: 800.0),
  ]) {
    testWidgets('opens without overflow — ${form.name}', (tester) async {
      await withDock(
        tester,
        width: form.width,
        height: form.height,
        body: (looper) async {
          await tester.tap(find.byTooltip('Open the looper'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        },
      );
    });
  }
}
