// Widget tests for the Vocoder panel, on the cards every module shares.
//
// Tests have no audio library: the slot's native engine is never created,
// and the levels are fed through VocoderLevelDisplay.debugLevels. What is
// pinned down:
//
//   1. **Each control reaches the slot**, whose state the Vocoder reads.
//   2. **Harmony hides the robot's settings**, which it bypasses.
//   3. **The levels say what is happening.**
//   4. **The panel says which cable is missing.**
//   5. **The MIDI controller card binds a CC to this slot.**
//   6. **The panel fits every form factor** (Rule 1).

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';
import 'package:provider/provider.dart';

import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/models/audio_port_id.dart';
import 'package:grooveforge/models/gfpa_plugin_instance.dart';
import 'package:grooveforge/models/vocoder_settings.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/cc_mapping_service.dart';
import 'package:grooveforge/services/rack_state.dart';
import 'package:grooveforge/services/transport_engine.dart';
import 'package:grooveforge/widgets/rack/gfpa_vocoder_slot_ui.dart';

/// Builds the panel inside the providers it reads, runs [body], then tears
/// the tree down inside the test (the rack's MIDI FX ticker would outlive a
/// tear-down). The mic and output peaks read [levels].
Future<void> withVocoderPanel(
  WidgetTester tester, {
  required double width,
  (double, double) levels = (0, 0),
  CcMappingService? cc,
  required Future<void> Function(
    GFpaPluginInstance slot,
    RackState rack,
    AudioGraph graph,
  ) body,
}) async {
  final engine = AudioEngine();
  final graph = AudioGraph();
  final rack = RackState(engine, TransportEngine(), graph);
  final slot = GFpaPluginInstance(id: 'v', pluginId: kVocoderPluginId);
  rack.addPlugin(slot);
  VocoderLevelDisplay.debugLevels = () => levels;
  tester.view.physicalSize = Size(width, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<RackState>.value(value: rack),
        ChangeNotifierProvider<AudioGraph>.value(value: graph),
        ChangeNotifierProvider<AudioEngine>.value(value: engine),
        Provider<CcMappingService>.value(value: cc ?? CcMappingService()),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(child: GFpaVocoderSlotUI(plugin: slot)),
        ),
      ),
    ),
  );
  // Past one level reading.
  await tester.pump(const Duration(milliseconds: 60));

  try {
    await body(slot, rack, graph);
  } finally {
    await tester.pumpWidget(const SizedBox.shrink());
    rack.dispose();
    VocoderLevelDisplay.debugLevels = null;
    // Past the debounce a project change starts.
    await tester.pump(const Duration(seconds: 3));
  }
}

/// The knob labelled [label].
RotaryKnob knob(WidgetTester tester, String label) => tester.widget<RotaryKnob>(
      find.byWidgetPredicate((w) => w is RotaryKnob && w.label == label),
    );

/// Lets a tap's animations run; the levels' timer never lets the tree
/// settle, so no pumpAndSettle.
Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('sound', () {
    testWidgets('the mode reaches the slot; Harmony hides the robot', (
      tester,
    ) async {
      await withVocoderPanel(tester, width: 1280, body: (slot, rack, graph) async {
        expect(find.text('Sharpness'), findsOneWidget);
        await tester.tap(find.text('Choral'));
        await settle(tester);
        expect(vocoderSetting(slot.state, kVocoderMode), 2);

        await tester.tap(find.text('Harmony'));
        await settle(tester);
        expect(vocoderSetting(slot.state, kVocoderMode), 3);
        expect(find.textContaining('No synth: your own voice'), findsOneWidget);
        expect(find.text('Sharpness'), findsNothing);
        expect(find.text('Breath'), findsNothing);
      });
    });

    testWidgets('a knob writes the slot and redraws', (
      tester,
    ) async {
      await withVocoderPanel(tester, width: 1280, body: (slot, rack, graph) async {
        expect(knob(tester, 'Sharpness').valueLabel, '20 %');
        var changed = 0;
        rack.addListener(() => changed++);
        knob(tester, 'Sharpness').onChanged(0.9);
        await tester.pump();
        expect(vocoderSetting(slot.state, kVocoderSharpness), 0.9);
        expect(knob(tester, 'Sharpness').valueLabel, '90 %');
        expect(changed, greaterThan(0));
      });
    });
  });

  group('input', () {
    testWidgets('Sensitivity and Gate read in decibels', (tester) async {
      await withVocoderPanel(tester, width: 1280, body: (slot, rack, graph) async {
        expect(knob(tester, 'Sensitivity').valueLabel, '0 dB');
        expect(knob(tester, 'Gate').valueLabel, '-40 dB');
        knob(tester, 'Gate').onChanged(0);
        await tester.pump();
        expect(vocoderSetting(slot.state, kVocoderGate), 0);
        expect(knob(tester, 'Gate').valueLabel, 'Off');
        knob(tester, 'Sensitivity').onChanged(4);
        await tester.pump();
        expect(vocoderSetting(slot.state, kVocoderSensitivity), 4);
        expect(knob(tester, 'Sensitivity').valueLabel, '+12 dB');
      });
    });

    testWidgets('names the cables it still needs, until they are laid', (
      tester,
    ) async {
      await withVocoderPanel(tester, width: 1280, body: (slot, rack, graph) async {
        expect(find.textContaining('Nothing feeds its input'), findsOneWidget);
        expect(find.textContaining('No keyboard plays it'), findsOneWidget);
        // Any audio cable will do (a Live Input cannot be added without the
        // audio library).
        graph.connect('mic', AudioPortId.audioOutL, 'v', AudioPortId.audioInL);
        await tester.pump(const Duration(milliseconds: 60));
        expect(find.textContaining('Nothing feeds its input'), findsNothing);
        expect(find.textContaining('No keyboard plays it'), findsOneWidget);
      });
    });

    testWidgets('silence: the levels say what to do', (tester) async {
      await withVocoderPanel(tester, width: 1280, body: (slot, rack, graph) async {
        expect(find.textContaining('Sing or speak'), findsOneWidget);
      });
    });

    testWidgets('a voice: the levels say what it does in each mode', (
      tester,
    ) async {
      await withVocoderPanel(
        tester,
        width: 1280,
        levels: (0.1, 0.5),
        body: (slot, rack, graph) async {
          expect(find.textContaining('shapes the synth'), findsOneWidget);
          rack.setVocoderSetting('v', kVocoderMode, 3);
          await tester.pump(const Duration(milliseconds: 60));
          expect(find.textContaining('shifted onto the held'), findsOneWidget);
        },
      );
    });
  });

  testWidgets('the MIDI controller card binds a CC to this slot', (
    tester,
  ) async {
    final cc = CcMappingService();
    await withVocoderPanel(tester, width: 1280, cc: cc, body: (slot, rack, graph) async {
      await tester.tap(find.text('Fine tuning'));
      await settle(tester);
      // Named as the panel names them.
      expect(find.text('Next mode'), findsOneWidget);
      expect(find.text('Sharpness'), findsNWidgets(2), reason: 'knob, row');
      await tester.tap(find.text('Learn').first);
      await tester.pump();
      cc.updateLastEvent('CC', 0, 40, 127);
      await settle(tester);
      final target = cc.mappingsNotifier.value.single.target as SlotParamTarget;
      expect(target.slotId, 'v');
      expect(target.paramKey, 'waveform');
      expect(find.text('CC 40'), findsOneWidget);
    });
  });

  group('responsive layout (Rule 1)', () {
    for (final form in const [
      (name: 'phone portrait', width: 360.0),
      (name: 'phone', width: 390.0),
      (name: 'tablet portrait', width: 700.0),
      (name: 'tablet landscape', width: 900.0),
      (name: 'desktop', width: 1280.0),
    ]) {
      testWidgets('renders without overflow — ${form.name}', (tester) async {
        await withVocoderPanel(
          tester,
          width: form.width,
          body: (slot, rack, graph) async {
            expect(tester.takeException(), isNull);
          },
        );
      });
    }

    testWidgets('desktop: Sound and Input side by side', (tester) async {
      await withVocoderPanel(tester, width: 1280, body: (slot, rack, graph) async {
        expect(
          tester.getTopLeft(find.text('INPUT')).dy,
          tester.getTopLeft(find.text('SOUND')).dy,
        );
      });
    });

    testWidgets('phone: the levels stay above the tabs', (tester) async {
      await withVocoderPanel(tester, width: 390, body: (slot, rack, graph) async {
        await tester.ensureVisible(find.text('MIDI controller'));
        await tester.tap(find.text('MIDI controller'));
        await settle(tester);
        expect(find.text('Next mode'), findsOneWidget);
        expect(find.textContaining('Sing or speak'), findsOneWidget);
      });
    });
  });
}
