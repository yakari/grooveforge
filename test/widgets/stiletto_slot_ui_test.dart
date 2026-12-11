// Widget tests for the Stiletto panel (plugin id com.grooveforge.stylophone),
// on the cards every module shares.
//
// What is worth pinning down here, none of it pixel layout:
//
//   1. **The keyboard is the instrument**: on a phone it stays above the
//      tabs; its octave steps and its span change the notes it shows.
//   2. **Where a finger lands picks the right note**: sharps over the top
//      half, naturals below (pure geometry, no engine needed).
//   3. **Each setting reaches the slot**: waveform, duty cycle shown for the
//      square only, mute, the 8-bit effects and the arpeggio.
//   4. **The panel fits every form factor** (Rule 1).
//
// Playing a key reaches the native synth, absent in tests, so the keyboard
// is looked at, not played.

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
import 'package:grooveforge/widgets/rack/gfpa_stylophone_slot_ui.dart';
import 'package:grooveforge/plugins/gf_stylophone_plugin.dart';
import 'package:grooveforge/widgets/rack/stiletto_strip.dart';

/// Builds the panel [width] × [height] inside the providers it reads, runs
/// [body], then tears the tree down.
Future<void> withStilettoPanel(
  WidgetTester tester, {
  required double width,
  double height = 1400,
  required Future<void> Function(GFpaPluginInstance slot) body,
}) async {
  final engine = AudioEngine();
  final graph = AudioGraph();
  final transport = TransportEngine();
  final rack = RackState(engine, transport, graph);
  final slot = GFpaPluginInstance(
    id: 'st',
    pluginId: 'com.grooveforge.stylophone',
    midiChannel: 0,
  );
  // Not added to the rack: adding one starts its native synth, which tests
  // do not have. The panel only reads the slot it is given.
  tester.view.physicalSize = Size(width, height);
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
          body: SingleChildScrollView(
            child: GFpaStyloPhoneSlotUI(plugin: slot),
          ),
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

/// The keyboard's chassis.
final Finder stripFinder = find.byType(StilettoStrip);

/// The knob labelled [label].
Finder knob(String label) =>
    find.byWidgetPredicate((w) => w is RotaryKnob && w.label == label);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // No native library or sensors in tests: the panel only updates the
  // slot's state.
  GFpaStyloPhoneSlotUI.debugNoPlatform = true;

  group('the keyboard', () {
    testWidgets('phone: it stays above the tabs', (tester) async {
      await withStilettoPanel(tester, width: 390, body: (s) async {
        final top = tester.getTopLeft(stripFinder).dy;
        expect(top, lessThan(tester.getTopLeft(find.text('Sound')).dy));
        await tester.tap(find.text('8-bit effects'));
        await tester.pumpAndSettle();
        expect(find.text('Resolution'), findsOneWidget);
        expect(tester.getTopLeft(stripFinder).dy, top);
      });
    });

    testWidgets('octave steps and span change the notes shown',
        (tester) async {
      await withStilettoPanel(tester, width: 390, body: (s) async {
        expect(find.text('C3 – C5'), findsOneWidget);

        await tester.tap(find.byIcon(Icons.add));
        await tester.pumpAndSettle();
        expect(s.state['octaveShift'], 1);
        expect(find.text('C4 – C6'), findsOneWidget);

        await tester.tap(find.text('1oct'));
        await tester.pumpAndSettle();
        expect(s.state['span'], 1);
        expect(find.text('C4 – C5'), findsOneWidget);

        await tester.tap(find.text('3oct'));
        await tester.pumpAndSettle();
        expect(s.state['span'], 3);
        expect(find.text('C4 – C7'), findsOneWidget);
      });
    });

    testWidgets('wide: the VIBRATO switch sets the depth', (tester) async {
      await withStilettoPanel(tester, width: 1280, body: (s) async {
        await tester.tap(find.text('VIBRATO'));
        await tester.pumpAndSettle();
        expect(s.state['vibrato'], 0.7);
        expect(tester.widget<RotaryKnob>(knob('Vibrato')).valueLabel, '70 %');

        await tester.tap(find.text('VIBRATO'));
        await tester.pumpAndSettle();
        expect(s.state['vibrato'], 0.0);
      });
    });
  });

  group('where a finger lands', () {
    final g = StilettoBoardGeometry(
      size: const Size(150, 100),
      baseNote: 48,
      keyCount: 13,
    );

    test('one octave and the top C: eight naturals, five sharps', () {
      expect(g.naturals.length, 8);
      expect(g.sharps.length, 5);
    });

    test('the bottom half always plays a natural', () {
      // Each natural is 150 / 8 wide; x = 20 lies on the second one, D.
      expect(g.noteAt(const Offset(20, 80)), 50);
      expect(g.noteAt(const Offset(5, 80)), 48);
    });

    test('the top half plays the sharp astride two naturals', () {
      // C# straddles the line between C and D at x = 18.75.
      expect(g.noteAt(const Offset(16, 20)), 49);
      expect(g.noteAt(const Offset(22, 20)), 49);
      // Between E and F there is no sharp: the natural plays.
      expect(g.noteAt(const Offset(56.25, 20)), 53);
    });

    test('a slide past either end holds the last plate', () {
      expect(g.noteAt(const Offset(-30, 80)), 48);
      expect(g.noteAt(const Offset(400, 80)), 60);
    });
  });

  group('settings reach the slot', () {
    /// Fingers on the keyboard of the panel under test: [press] lands a
    /// finger on the natural that plays a note, [held] reads the lit keys.
    Future<(Future<TestGesture> Function(int note), Set<int> Function(),
        int Function())> fingers(WidgetTester tester) async {
      final board = find.byKey(const ValueKey('stilettoBoard'));
      final strip = tester.widget<StilettoStrip>(stripFinder);
      final g = StilettoBoardGeometry(
        size: tester.getSize(board),
        baseNote: strip.baseNote,
        keyCount: strip.keyCount,
      );
      final origin = tester.getTopLeft(board);
      var pointer = 1;
      Future<TestGesture> press(int note) async {
        final i = g.naturals.indexWhere((k) => k.note == note);
        final at = origin +
            Offset((i + 0.5) * g.naturalWidth, g.size.height * 0.8);
        final finger = await tester.startGesture(at, pointer: pointer++);
        await tester.pump();
        return finger;
      }

      StilettoStrip now() => tester.widget<StilettoStrip>(stripFinder);
      return (press, () => now().heldNotes, () => now().activeNote);
    }

    testWidgets('held notes: several fingers make the chord', (tester) async {
      await withStilettoPanel(tester, width: 1280, body: (slot) async {
        slot.state['chipArpEnabled'] = true;
        slot.state['chipArpChord'] = GFStyloPhonePlugin.chipArpCustomIndex;
        final (press, lit, active) = await fingers(tester);
        final c = tester.widget<StilettoStrip>(stripFinder).baseNote;
        final one = await press(c);
        final two = await press(c + 4);
        final three = await press(c + 7);
        expect(lit(), {c, c + 4, c + 7});

        await three.up();
        await tester.pump();
        expect(lit(), {c, c + 4});

        await one.up();
        await two.up();
        await tester.pump();
        expect(lit(), isEmpty);
        expect(active(), -1);
      });
    });

    testWidgets('otherwise one note at a time, back to the key still held',
        (tester) async {
      await withStilettoPanel(tester, width: 1280, body: (slot) async {
        final (press, lit, active) = await fingers(tester);
        final c = tester.widget<StilettoStrip>(stripFinder).baseNote;
        // A high key first, then a lower one: the lower one sounds alone.
        final high = await press(c + 7);
        final low = await press(c);
        expect(lit(), {c});
        expect(active(), c);

        // Lifting it brings back the high key, still held.
        await low.up();
        await tester.pump();
        expect(lit(), {c + 7});
        expect(active(), c + 7);

        await high.up();
        await tester.pump();
        expect(lit(), isEmpty);
      });
    });

    testWidgets('a finger lifted that is not sounding changes nothing',
        (tester) async {
      await withStilettoPanel(tester, width: 1280, body: (slot) async {
        final (press, lit, _) = await fingers(tester);
        final c = tester.widget<StilettoStrip>(stripFinder).baseNote;
        final first = await press(c);
        final second = await press(c + 4);
        await first.up();
        await tester.pump();
        expect(lit(), {c + 4});
        await second.up();
        await tester.pump();
        expect(lit(), isEmpty);
      });
    });

    testWidgets('waveform, duty cycle and mute', (tester) async {
      await withStilettoPanel(tester, width: 390, body: (s) async {
        // A quarter turn until the player turns it: an eighth of the old
        // level, close to a soundfont keyboard.
        expect(tester.widget<RotaryKnob>(knob('Volume')).valueLabel, '25 %');

        // The square wave shows its duty cycle.
        expect(knob('Duty cycle'), findsOneWidget);

        await tester.tap(find.text('Sawtooth'));
        await tester.pumpAndSettle();
        expect(s.state['waveform'], 1);
        expect(knob('Duty cycle'), findsNothing);
        expect(find.text('Bright and biting, like an analogue synth.'),
            findsOneWidget);

        await tester.ensureVisible(find.text('Mute the sound'));
        await tester.tap(find.text('Mute the sound'));
        await tester.pumpAndSettle();
        expect(s.state['muteSound'], isTrue);
      });
    });

    testWidgets('resolution and the arpeggio, under fine tuning',
        (tester) async {
      await withStilettoPanel(tester, width: 390, body: (s) async {
        await tester.tap(find.text('8-bit effects'));
        await tester.pumpAndSettle();
        // The sub-oscillator is off: its octave is not offered.
        expect(find.text('Sub-oscillator octave'), findsNothing);
        expect(find.text('Arpeggio chord'), findsNothing);

        await tester.tap(find.text('4'));
        await tester.pumpAndSettle();
        expect(s.state['bitDepth'], 4);

        await tester.tap(find.text('Arpeggio'));
        await tester.pumpAndSettle();
        expect(s.state['chipArpEnabled'], isTrue);
        expect(find.text('Arpeggio chord'), findsOneWidget);
        expect(find.text('0 3 7'), findsOneWidget);

        await tester.ensureVisible(find.text('Minor'));
        await tester.tap(find.text('Minor'));
        await tester.pumpAndSettle();
        expect(s.state['chipArpChord'], 2);

        await tester.ensureVisible(find.text('Held notes'));
        await tester.tap(find.text('Held notes'));
        await tester.pumpAndSettle();
        expect(s.state['chipArpChord'], 9);
        expect(find.textContaining('notes held on the keyboard'),
            findsOneWidget);

        await tester.ensureVisible(find.text('50 Hz · Europe'));
        await tester.tap(find.text('50 Hz · Europe'));
        await tester.pumpAndSettle();
        expect(s.state['chipArpRate'], 50.0);
      });
    });

    testWidgets('the MIDI controller card names its CCs', (tester) async {
      await withStilettoPanel(tester, width: 390, body: (s) async {
        // The last tab can sit past the phone's edge: scroll it in first.
        await tester.ensureVisible(find.text('MIDI controller'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('MIDI controller'));
        await tester.pumpAndSettle();
        for (final name in ['Arpeggio', 'Arpeggio chord', 'Rate', 'Waveform']) {
          expect(find.text(name), findsWidgets);
        }
      });
    });
  });

  group('responsive layout (Rule 1)', () {
    for (final size in const [
      Size(360, 1400),
      Size(390, 1400),
      Size(707, 823),
      Size(853, 1365),
      Size(900, 1400),
      Size(1280, 1400),
    ]) {
      testWidgets('renders without overflow at $size', (tester) async {
        await withStilettoPanel(
          tester,
          width: size.width,
          height: size.height,
          body: (s) async {
            expect(tester.takeException(), isNull);
            expect(stripFinder, findsOneWidget);
          },
        );
      });
    }
  });
}
