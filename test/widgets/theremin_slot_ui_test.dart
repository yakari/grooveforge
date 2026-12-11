// Widget tests for the Theremin panel, on the cards every module shares.
//
// What is worth pinning down here, none of it pixel layout:
//
//   1. **The pad is the instrument**: on a phone it stays above the tabs,
//      and it names the octaves it spans.
//   2. **Each setting reaches the slot**: where the pad starts, how many
//      octaves it spans, the vibrato, the pad's height, the mute.
//   3. **The panel fits every form factor** (Rule 1).
//
// The camera needs Android, iOS or macOS, so these tests run in touch mode.
// Playing the pad reaches the native synth, absent in tests, so the pad is
// looked at, not played.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';
import 'package:provider/provider.dart';

import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/models/gfpa_plugin_instance.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/cc_mapping_service.dart';
import 'package:grooveforge/services/rack_state.dart';
import 'package:grooveforge/services/transport_engine.dart';
import 'package:grooveforge/widgets/rack/gfpa_theremin_slot_ui.dart';

/// Builds the panel [width] wide inside the providers it reads, runs
/// [body], then tears the tree down.
Future<void> withThereminPanel(
  WidgetTester tester, {
  required double width,
  required Future<void> Function(GFpaPluginInstance slot) body,
}) async {
  final engine = AudioEngine();
  final graph = AudioGraph();
  final transport = TransportEngine();
  final rack = RackState(engine, transport, graph);
  final slot = GFpaPluginInstance(
    id: 'th',
    pluginId: 'com.grooveforge.theremin',
    midiChannel: 0,
  );
  // Not added to the rack: adding a theremin starts its native synth, which
  // tests do not have. The panel only reads the slot it is given.
  tester.view.physicalSize = Size(width, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<RackState>.value(value: rack),
        ChangeNotifierProvider<AudioGraph>.value(value: graph),
        ChangeNotifierProvider<AudioEngine>.value(value: engine),
        ChangeNotifierProvider<TransportEngine>.value(value: transport),
        Provider<CcMappingService>.value(value: CcMappingService()),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(child: GFpaThereminSlotUI(plugin: slot)),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();

  try {
    await body(slot);
  } finally {
    await tester.pumpWidget(const SizedBox.shrink());
    rack.dispose();
    // Past the debounce a project change starts.
    await tester.pump(const Duration(seconds: 3));
  }
}

/// The pad's octave lines, which cover the whole pad: a place to touch it.
final Finder padFinder = find.byWidgetPredicate(
  (w) =>
      w is CustomPaint &&
      w.painter.runtimeType.toString() == '_OctaveLinesPainter',
);

/// The text [label] inside a segmented choice (not the pad's octave names).
Finder segment(String label) => find.descendant(
      of: find.byType(GFSegmentedChoice),
      matching: find.text(label),
    );

/// The text [label] drawn on the pad.
Finder onPad(String label) => find.descendant(
      of: find.byWidgetPredicate(
        (w) => w.runtimeType.toString() == '_ThereminPad',
      ),
      matching: find.text(label),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the pad', () {
    testWidgets('names the octaves it spans', (tester) async {
      await withThereminPanel(tester, width: 390, body: (s) async {
        // Starts on C3 over two octaves: lines at C3, C4 and C5.
        for (final c in ['C3', 'C4', 'C5']) {
          expect(onPad(c), findsOneWidget);
        }
        expect(find.textContaining(' Hz'), findsNothing);

        await tester.tap(segment('3oct'));
        await tester.pumpAndSettle();
        expect(onPad('C6'), findsOneWidget);
      });
    });

    testWidgets('phone: the pad stays above the tabs', (tester) async {
      await withThereminPanel(tester, width: 390, body: (s) async {
        final padTop = tester.getTopLeft(padFinder).dy;
        expect(padTop, lessThan(tester.getTopLeft(find.text('Sound')).dy));
        await tester.tap(find.text('Input'));
        await tester.pumpAndSettle();
        expect(find.text('Pad height'), findsOneWidget);
        expect(tester.getTopLeft(padFinder).dy, padTop);
      });
    });
  });

  group('settings reach the slot', () {
    testWidgets('start, range and vibrato', (tester) async {
      await withThereminPanel(tester, width: 390, body: (s) async {
        await tester.tap(segment('C4'));
        await tester.pumpAndSettle();
        expect(s.state['baseNote'], 60);

        await tester.tap(segment('3oct'));
        await tester.pumpAndSettle();
        expect(s.state['rangeOctaves'], 3);

        final vibrato = tester.widget<RotaryKnob>(
          find.byWidgetPredicate((w) => w is RotaryKnob && w.label == 'Vibrato'),
        );
        expect(vibrato.valueLabel, 'Off');
      });
    });

    testWidgets('pad height and mute, under fine tuning', (tester) async {
      await withThereminPanel(tester, width: 390, body: (s) async {
        await tester.tap(find.text('Input'));
        await tester.pumpAndSettle();
        final before = tester.getSize(padFinder).height;
        await tester.tap(segment('XL'));
        await tester.pumpAndSettle();
        expect(s.state['padHeightIdx'], 3);
        expect(tester.getSize(padFinder).height, greaterThan(before));

        await tester.tap(find.text('Mute the sound'));
        await tester.pumpAndSettle();
        expect(s.state['muteSound'], isTrue);
      });
    });
  });

  group('responsive layout (Rule 1)', () {
    for (final width in [360.0, 390.0, 700.0, 900.0, 1280.0]) {
      testWidgets('renders without overflow at $width dp', (tester) async {
        await withThereminPanel(tester, width: width, body: (s) async {
          expect(tester.takeException(), isNull);
          expect(padFinder, findsOneWidget);
        });
      });
    }
  });
}
