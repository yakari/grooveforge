// Widget tests for the Audio Looper panel, on the cards every module shares.
//
// Tests do not load the native audio library, so the looper has no clip of
// its own; a recorded take is put in place with `debugPutClip`. What is
// pinned down:
//
//   1. **The pedal names its next action**, and Clear asks once more.
//   2. **The source menu rewires the looper's input cables**, the front
//      panel's replacement for drawing them on the back.
//   3. **The panel fits every form factor** (Rule 1).

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';
import 'package:provider/provider.dart';

import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/models/audio_looper_plugin_instance.dart';
import 'package:grooveforge/models/grooveforge_keyboard_plugin.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/audio_looper_engine.dart';
import 'package:grooveforge/services/cc_mapping_service.dart';
import 'package:grooveforge/services/rack_state.dart';
import 'package:grooveforge/services/transport_engine.dart';
import 'package:grooveforge/widgets/rack/audio_looper_slot_ui.dart';

/// Builds the panel inside the providers it reads, runs [body], then tears
/// the tree down. A keyboard is in the rack to record from. With [take],
/// the looper holds an 8-second take, playing.
///
/// Disposal happens inside the test body rather than in `addTearDown`:
/// [RackState] starts a 10 ms MIDI FX ticker in its constructor, and the
/// test framework checks for pending timers before tear-downs run.
Future<void> withAudioLooperPanel(
  WidgetTester tester, {
  required double width,
  bool take = false,
  bool twoLoopers = false,
  CcMappingService? cc,
  required Future<void> Function(AudioGraph graph) body,
}) async {
  final engine = AudioEngine();
  final transport = TransportEngine();
  final graph = AudioGraph();
  final rack = RackState(engine, transport, graph);
  final looper = AudioLooperEngine(transport);
  rack.addPlugin(GrooveForgeKeyboardPlugin(id: 'kb1', midiChannel: 1));
  final slot = AudioLooperPluginInstance(id: 'al');
  rack.addPlugin(slot);
  if (twoLoopers) rack.addPlugin(AudioLooperPluginInstance(id: 'al2'));
  if (take) {
    looper.debugPutClip(
      'al',
      AudioLooperClip(nativeIdx: 0, label: 'Clip 1')
        ..lengthFrames = 48000 * 8
        ..capacityFrames = 48000 * 60
        ..state = AudioLooperState.playing
        ..waveformRms = List.filled(64, 0.5),
    );
  }

  tester.view.physicalSize = Size(width, 1200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<RackState>.value(value: rack),
        ChangeNotifierProvider<AudioGraph>.value(value: graph),
        ChangeNotifierProvider<AudioEngine>.value(value: engine),
        ChangeNotifierProvider<TransportEngine>.value(value: transport),
        ChangeNotifierProvider<AudioLooperEngine>.value(value: looper),
        Provider<CcMappingService>.value(value: cc ?? CcMappingService()),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(child: AudioLooperSlotUI(plugin: slot)),
        ),
      ),
    ),
  );
  await tester.pump();

  try {
    await body(graph);
  } finally {
    await tester.pumpWidget(const SizedBox.shrink());
    rack.dispose();
    await tester.pump(const Duration(seconds: 1));
  }
}

/// Opens the fine-tuning panel when the MIDI pedal card sits under it; on a
/// panel wide enough, it already shows beside the others.
Future<void> openFineTuning(WidgetTester tester) async {
  final bar = find.text('Fine tuning');
  if (bar.evaluate().isEmpty) return;
  await tester.tap(bar);
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the pedal', () {
    testWidgets('no take: Record, and a sentence on what to do', (
      tester,
    ) async {
      await withAudioLooperPanel(tester, width: 1280, body: (graph) async {
        expect(find.text('Record'), findsOneWidget);
        expect(find.text('No audio recorded'), findsOneWidget);
      });
    });

    testWidgets('a playing take: Add a layer, its state and length', (
      tester,
    ) async {
      await withAudioLooperPanel(
        tester,
        width: 1280,
        take: true,
        body: (graph) async {
          expect(find.text('Add a layer'), findsOneWidget);
          expect(find.text('PLAY'), findsOneWidget);
          expect(find.text('8.0 s'), findsOneWidget);
        },
      );
    });

    testWidgets('Clear asks once more, then gives up', (tester) async {
      await withAudioLooperPanel(
        tester,
        width: 1280,
        take: true,
        body: (graph) async {
          await tester.tap(find.text('Clear'));
          await tester.pump();
          expect(find.text('Clear the recording?'), findsOneWidget);
          await tester.pump(const Duration(seconds: 4));
          expect(find.text('Clear'), findsOneWidget);
        },
      );
    });
  });

  group('the source menu', () {
    testWidgets('picking an instrument cables it in, None cables it out', (
      tester,
    ) async {
      await withAudioLooperPanel(tester, width: 1280, body: (graph) async {
        GFDropdownSelector menu() => tester.widget<GFDropdownSelector>(
              find.ancestor(
                of: find.text('Source'),
                matching: find.byType(GFDropdownSelector),
              ),
            );
        expect(menu().selectedIndex, 0);

        menu().onChanged(1);
        await tester.pump();
        final cables = graph.connections.where((c) => c.toSlotId == 'al');
        expect(cables, hasLength(1), reason: 'one stereo cable');
        expect(cables.every((c) => c.fromSlotId == 'kb1'), isTrue);
        expect(menu().selectedIndex, 1);

        menu().onChanged(0);
        await tester.pump();
        expect(graph.connections.where((c) => c.toSlotId == 'al'), isEmpty);
      });
    });
  });

  group('MIDI pedal', () {
    testWidgets('shows the bound CC of each action', (
      tester,
    ) async {
      final cc = CcMappingService()
        ..addMapping(CcMapping(
          incomingCc: 80,
          target: const SystemTarget(actionCode: 1015, targetChannel: -2),
        ));
      await withAudioLooperPanel(tester, width: 1280, cc: cc, body: (graph) async {
        await openFineTuning(tester);
        expect(find.text('MIDI PEDAL'), findsOneWidget);
        expect(find.text('CC 80'), findsOneWidget);
        expect(find.text('Learn'), findsOneWidget, reason: 'Stop is unbound');
      });
    });

    testWidgets('Learn binds the next CC to this looper', (tester) async {
      final cc = CcMappingService();
      await withAudioLooperPanel(tester, width: 1280, cc: cc, body: (graph) async {
        await openFineTuning(tester);
        await tester.tap(find.text('Learn').first);
        await tester.pump();
        cc.updateLastEvent('CC', 0, 21, 127);
        await tester.pump();
        final target = cc.mappingsNotifier.value.single.target as SlotParamTarget;
        expect(cc.mappingsNotifier.value.single.incomingCc, 21);
        expect(target.slotId, 'al', reason: 'this looper, not the first one');
        expect(target.paramKey, 'loop_button');
        expect(find.text('CC 21'), findsOneWidget);
      });
    });
  });

  group('responsive layout (Rule 1)', () {
    for (final form in const [
      (name: 'phone portrait', width: 360.0),
      (name: 'phone', width: 390.0),
      (name: 'tablet portrait', width: 700.0),
      (name: 'desktop', width: 1280.0),
    ]) {
      testWidgets('renders without overflow — ${form.name}', (tester) async {
        await withAudioLooperPanel(
          tester,
          width: form.width,
          take: true,
          body: (graph) async {
            expect(tester.takeException(), isNull);
            expect(find.text('Add a layer'), findsOneWidget);
            expect(find.text('Lock to the bar'), findsOneWidget);
          },
        );
      });
    }

    testWidgets('desktop: Loop and Settings side by side', (tester) async {
      await withAudioLooperPanel(tester, width: 1280, body: (graph) async {
        expect(
          tester.getTopLeft(find.text('SETTINGS')).dy,
          tester.getTopLeft(find.text('LOOP')).dy,
        );
      });
    });
  });
}
