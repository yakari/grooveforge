// Widget tests for the project's MIDI Looper dock: its bar, always under
// the transport bar, and the two full views it switches between, the rack
// and the looper.
//
// What is worth pinning down here:
//
//   1. **The bar's bin asks before erasing.** It sits right under the
//      transport bar's Play: a stray tap must not wipe every loop (a user
//      lost an unsaved beat that way, the autosave overwritten half a second
//      later).
//   2. **Every screen switches between two full views**, and the hidden
//      rack keeps its state: a drawer (then a split on desktop) hid the
//      last line of the looper behind its "more" arrow, which is what
//      dropped them.
//   3. **The play strip plays an instrument of the rack** on its channel,
//      as a controller would, so its notes are recorded the same way.
//   4. **A page taller than its room scrolls, nothing laid over its end**:
//      an arrow there hid the very line it announced.
//   5. **Compact display gathers the explanations** behind one "?" in the
//      looper's tab row, rather than a "?" alone on a line for each.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';
import 'package:provider/provider.dart';

import 'package:grooveforge/constants/soundfont_sentinels.dart';
import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/models/grooveforge_keyboard_plugin.dart';
import 'package:grooveforge/models/keyboard_display_config.dart';
import 'package:grooveforge/models/loop_track.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/cc_mapping_service.dart';
import 'package:grooveforge/services/looper_engine.dart';
import 'package:grooveforge/services/rack_state.dart';
import 'package:grooveforge/services/song_structure.dart';
import 'package:grooveforge/services/transport_engine.dart';
import 'package:grooveforge/widgets/looper/looper_dock.dart';
import 'package:grooveforge/widgets/looper/looper_grid.dart';
import 'package:grooveforge/widgets/looper/looper_panel.dart' show LooperBarRow;
import 'package:grooveforge/widgets/virtual_piano.dart';

/// Key of the stand-in rack under the dock.
const _rackKey = Key('rack');

/// A stand-in rack with a state of its own, to tell whether the dock keeps
/// the rack's state while it is hidden.
class _StandInRack extends StatefulWidget {
  const _StandInRack() : super(key: _rackKey);

  @override
  State<_StandInRack> createState() => _StandInRackState();
}

class _StandInRackState extends State<_StandInRack> {
  @override
  Widget build(BuildContext context) =>
      const SizedBox.expand(child: ColoredBox(color: Colors.black));
}

/// Where the tests' screens split: a phone, and a desktop window.
const _phone = Size(400, 800);
const _desktop = Size(1280, 800);

/// Builds a [LooperDock] over a stand-in rack on a [width] × [height]
/// screen, runs [body], then tears the tree down.
///
/// The looper holds one finished loop. Disposal happens inside the test
/// body: [RackState] starts a ticker the framework would flag as pending.
Future<void> withDock(
  WidgetTester tester, {
  double width = 400,
  double height = 800,
  bool compact = false,
  bool withKeyboard = false,
  List<List<int>>? midiSent,
  ValueNotifier<bool>? patchView,
  required Future<void> Function(LooperEngine looper) body,
}) async {
  final engine = AudioEngine();
  final transport = TransportEngine();
  final rack = RackState(engine, transport, AudioGraph());
  final song = SongStructure(transport);
  final looper = LooperEngine(transport, song: song);
  if (withKeyboard) {
    // Controller only: no native synth needed in a test.
    rack.addPlugin(GrooveForgeKeyboardPlugin(
      id: 'kb',
      midiChannel: 3,
      soundfontPath: kMidiControllerOnlySoundfont,
    ));
  }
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
          body: GFCompact(
            compact: compact,
            child: LooperDock(
              patchView: patchView,
              onPlayStripMidi: (status, data1, data2) =>
                  midiSent?.add([status, data1, data2]),
              child: const _StandInRack(),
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

/// Shows the looper's view, from the switch at the end of the bar.
Future<void> openLooper(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Show the looper'));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the bar is there, looper closed, and its bin asks once', (
    tester,
  ) async {
    // The narrowest phone: Clear's question must still fit on the bar.
    await withDock(tester, width: 360, body: (looper) async {
      expect(find.byType(LooperBarRow), findsOneWidget);
      expect(find.byType(LooperGrid), findsNothing);

      final bin = find.byIcon(Icons.delete_outline);
      expect(bin, findsOneWidget);
      await tester.tap(bin);
      await tester.pump();
      expect(looper.projectSession.tracks, hasLength(1),
          reason: 'one tap only asks');
      expect(find.text('Clear 1 track?'), findsOneWidget,
          reason: 'the question shows on the bar, not only in a tooltip');
      expect(tester.takeException(), isNull);

      await tester.tap(bin);
      await tester.pump();
      expect(looper.projectSession.tracks, isEmpty);
    });
  });

  group('phone', () {
    testWidgets('the switch shows the looper full screen; the rack keeps '
        'its state', (tester) async {
      await withDock(
        tester,
        width: _phone.width,
        height: _phone.height,
        body: (looper) async {
          final rackState = tester.state(find.byType(_StandInRack));

          await openLooper(tester);
          expect(find.byType(LooperGrid), findsOneWidget);
          expect(find.byType(_StandInRack), findsNothing,
              reason: 'the rack is hidden');
          expect(
            find.byType(_StandInRack, skipOffstage: false),
            findsOneWidget,
            reason: 'but still built',
          );

          await tester.tap(find.byTooltip('Show the rack'));
          await tester.pumpAndSettle();
          expect(find.byType(LooperGrid), findsNothing);
          expect(tester.state(find.byType(_StandInRack)), same(rackState));
        },
      );
    });

    testWidgets('the play strip plays an instrument of the rack on its '
        'channel', (tester) async {
      final sent = <List<int>>[];
      await withDock(
        tester,
        width: _phone.width,
        height: _phone.height,
        withKeyboard: true,
        midiSent: sent,
        body: (looper) async {
          await openLooper(tester);
          expect(find.byType(VirtualPiano), findsNothing,
              reason: 'the strip starts folded');
          await tester.tap(find.byTooltip('Open the keyboard'));
          await tester.pumpAndSettle();
          expect(find.byType(VirtualPiano), findsOneWidget);
          expect(tester.takeException(), isNull);

          await tester.tap(find.byType(VirtualPiano));
          await tester.pump();
          // Channel 3 is 2 on the wire: a note-on, then its note-off. (A
          // vibrato gesture, the default, also resets its controller as
          // the key is let go, as a GF Keyboard does.)
          final notes = [
            for (final m in sent)
              if (m[0] & 0xE0 == 0x80) m,
          ];
          expect(notes, hasLength(2));
          expect(notes.first[0], 0x92);
          expect(notes.last[0], 0x82);
          expect(notes.last[1], notes.first[1]);
          expect(sent.every((m) => m[0] & 0x0F == 2), isTrue,
              reason: 'everything on the instrument\'s channel');
        },
      );
    });

    testWidgets('with no instrument in the rack, the strip says so', (
      tester,
    ) async {
      await withDock(
        tester,
        width: _phone.width,
        height: _phone.height,
        body: (looper) async {
          await openLooper(tester);
          expect(
            find.text('Add an instrument to the rack to play it here'),
            findsOneWidget,
          );
          expect(find.byTooltip('Open the keyboard'), findsOneWidget);
          await tester.tap(find.byTooltip('Open the keyboard'));
          await tester.pumpAndSettle();
          expect(find.byType(VirtualPiano), findsNothing);
        },
      );
    });

    testWidgets('a page taller than the screen scrolls, and nothing covers '
        'its end', (tester) async {
      // A phone in landscape: the panel cannot fit in its height.
      await withDock(tester, width: 740, height: 360, body: (looper) async {
        await openLooper(tester);
        final page = find.byType(LooperScrollPage).first;
        final scroll = tester.state<ScrollableState>(
          // The page's own, the outermost: the tracks hold more inside.
          find.descendant(of: page, matching: find.byType(Scrollable)).first,
        );
        expect(scroll.position.maxScrollExtent, greaterThan(0));
        // An arrow laid over the page's bottom edge hid its last line.
        expect(find.byTooltip('More below'), findsNothing);

        scroll.position.jumpTo(scroll.position.maxScrollExtent);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    });
  });

  testWidgets('the cables are a third view of the switch', (tester) async {
    final patch = ValueNotifier(false);
    addTearDown(patch.dispose);
    await withDock(tester, patchView: patch, body: (looper) async {
      await openLooper(tester);
      await tester.tap(find.byTooltip('Show the cables'));
      await tester.pumpAndSettle();
      expect(patch.value, isTrue, reason: 'the rack shows its backs');
      expect(find.byType(_StandInRack), findsOneWidget);

      await tester.tap(find.byTooltip('Show the rack'));
      await tester.pumpAndSettle();
      expect(patch.value, isFalse, reason: 'and its faces again');
    });
  });

  testWidgets('the play strip keyboard takes the size set for it', (
    tester,
  ) async {
    await withDock(
      tester,
      width: _desktop.width,
      height: _desktop.height,
      withKeyboard: true,
      body: (looper) async {
        await openLooper(tester);
        await tester.tap(find.byTooltip('Open the keyboard'));
        await tester.pumpAndSettle();
        final normal = tester.getSize(find.byType(VirtualPiano)).height;

        final engine = Provider.of<AudioEngine>(
          tester.element(find.byType(VirtualPiano)),
          listen: false,
        );
        engine.playStripKeyHeight.value = KeyHeightOption.small;
        await tester.pumpAndSettle();
        expect(
          tester.getSize(find.byType(VirtualPiano)).height,
          lessThan(normal),
        );

        // The settings sit at the end of the strip's line, with its chevron.
        final tune = tester.getCenter(find.byTooltip('Keyboard Config'));
        final fold = tester.getCenter(find.byTooltip('Fold the keyboard'));
        expect(fold.dx, greaterThan(_desktop.width - 60));
        expect(tune.dx, lessThan(fold.dx));
      },
    );
  });

  testWidgets('the play strip keyboard takes its gestures, as a GF Keyboard',
      (tester) async {
    await withDock(
      tester,
      width: _desktop.width,
      height: _desktop.height,
      withKeyboard: true,
      body: (looper) async {
        await openLooper(tester);
        await tester.tap(find.byTooltip('Open the keyboard'));
        await tester.pumpAndSettle();
        final engine = Provider.of<AudioEngine>(
          tester.element(find.byType(VirtualPiano)),
          listen: false,
        );
        engine.horizontalGestureAction.value = GestureAction.pitchBend;
        await tester.pump();
        // By default, the app's gestures.
        VirtualPiano piano() => tester.widget(find.byType(VirtualPiano));
        expect(piano().horizontalAction, GestureAction.pitchBend);

        // The strip's dialog sets its own, with a GF Keyboard's choices.
        await tester.tap(find.byTooltip('Keyboard Config'));
        await tester.pumpAndSettle();
        expect(find.text('Vertical swipe'), findsOneWidget);
        expect(find.text('Horizontal swipe'), findsOneWidget);
        engine.playStripHorizontalAction.value = GestureAction.glissando;
        await tester.pumpAndSettle();
        expect(piano().horizontalAction, GestureAction.glissando);
        expect(piano().onPitchBend, isNotNull);
        expect(piano().onControlChange, isNotNull);
      },
    );
  });

  testWidgets('a desktop switches between the same two views', (
    tester,
  ) async {
    await withDock(
      tester,
      width: _desktop.width,
      height: _desktop.height,
      body: (looper) async {
        await openLooper(tester);
        expect(find.byType(LooperGrid), findsOneWidget);
        expect(find.byType(_StandInRack), findsNothing);
        await tester.tap(find.byTooltip('Show the rack'));
        await tester.pumpAndSettle();
        expect(find.byType(_StandInRack), findsOneWidget);
      },
    );
  });

  testWidgets('compact display gathers the explanations behind one "?"', (
    tester,
  ) async {
    await withDock(tester, compact: true, body: (looper) async {
      await openLooper(tester);
      // One "?" for the whole looper, in its tab row.
      expect(find.byType(GFHelpScopeButton), findsOneWidget);
      expect(find.byType(GFHelpButton), findsOneWidget);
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
        withKeyboard: true,
        body: (looper) async {
          await openLooper(tester);
          expect(tester.takeException(), isNull);
          final keyboard = find.byTooltip('Open the keyboard');
          if (keyboard.evaluate().isEmpty) return;
          await tester.tap(keyboard);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        },
      );
    });
  }
}
