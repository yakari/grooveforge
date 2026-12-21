// Widget tests for the MIDI Looper's settings panel (the Settings tab of
// its page), on the cards every module shares. Its loops are on the grid
// (looper_grid_test.dart) and its pedal in its bar (looper_dock_test.dart).
//
// What is worth pinning down here, none of it pixel layout:
//
//   1. **The recording settings reach the session**: the instruments taken
//      and the quantize grid.
//   2. **The MIDI pedal's bindings** are learnt in place.
//   3. **The panel fits every form factor** (Rule 1): Recording and MIDI
//      pedal on a row on a desktop.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';
import 'package:provider/provider.dart';

import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/models/drum_song_form.dart';
import 'package:grooveforge/models/grooveforge_keyboard_plugin.dart';
import 'package:grooveforge/models/loop_track.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/cc_mapping_service.dart';
import 'package:grooveforge/services/looper_engine.dart';
import 'package:grooveforge/services/rack_state.dart';
import 'package:grooveforge/services/song_structure.dart';
import 'package:grooveforge/services/transport_engine.dart';
import 'package:grooveforge/widgets/looper/looper_panel.dart';
import 'package:grooveforge/widgets/song_form_link.dart';
import 'package:grooveforge/widgets/song_form_strip.dart';

/// Builds the panel inside the providers it reads, runs [body], then tears
/// the tree down.
///
/// The rack holds two keyboards (MIDI channels 1 and 2).
///
/// Disposal happens inside the test body rather than in `addTearDown`:
/// [RackState] starts a 10 ms MIDI FX ticker in its constructor, and the
/// test framework checks for pending timers before tear-downs run.
Future<void> withLooperPanel(
  WidgetTester tester, {
  required double width,
  double height = 1600,
  CcMappingService? cc,
  required Future<void> Function(LooperEngine looper, LooperSession session)
      body,
}) async {
  final engine = AudioEngine();
  final transport = TransportEngine();
  final rack = RackState(engine, transport, AudioGraph());
  final song = SongStructure(transport);
  final looper = LooperEngine(transport, song: song);
  rack.addPlugin(GrooveForgeKeyboardPlugin(id: 'kb1', midiChannel: 1));
  rack.addPlugin(GrooveForgeKeyboardPlugin(id: 'kb2', midiChannel: 2));
  final session = looper.projectSession;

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
        Provider<CcMappingService>.value(value: cc ?? CcMappingService()),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          // The transport bar's song form strip above the looper, as in
          // the rack screen; it shows nothing while the form is off.
          body: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: const [SongFormStrip(), LooperPanel()],
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();

  try {
    await body(looper, session);
  } finally {
    await tester.pumpWidget(const SizedBox.shrink());
    rack.dispose();
    looper.dispose();
    // Record and Play start the transport, whose ticker is a timer.
    transport.stop();
    await tester.pump(const Duration(seconds: 1));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('recording settings', () {
    testWidgets('the quantize grid reaches the session', (tester) async {
      await withLooperPanel(tester, width: 1280, body: (looper, s) async {
        await tester.tap(find.text('1/8'));
        await tester.pump();
        expect(s.quantize, LoopQuantize.eighth);
      });
    });

    testWidgets('the instruments menu records one instrument alone', (
      tester,
    ) async {
      await withLooperPanel(tester, width: 1280, body: (looper, s) async {
        final menu = tester.widget<GFDropdownSelector>(find.ancestor(
          of: find.text('Every instrument'),
          matching: find.byType(GFDropdownSelector),
        ));
        menu.onChanged(2);
        await tester.pump();
        expect(s.recordSourceFilter, 'kb2');
      });
    });

    testWidgets('the song form link shows only while the form is off', (
      tester,
    ) async {
      await withLooperPanel(tester, width: 1280, body: (looper, s) async {
        // Form off: the link in Recording is the way to switch it on.
        expect(find.byType(SongFormLink), findsOneWidget);

        looper.song!.setForm(DrumSongForm.fromTemplate(DrumSongTemplate.pop));
        await tester.pump();
        // Form on: the strip under the transport bar shows it.
        expect(find.byType(SongFormLink), findsNothing);
      });
    });
  });

  group('MIDI pedal', () {
    testWidgets('an older system binding shows; learning replaces it', (
      tester,
    ) async {
      final cc = CcMappingService()
        ..addMapping(CcMapping(
          incomingCc: 64,
          target: const SystemTarget(actionCode: 1009, targetChannel: -2),
        ));
      await withLooperPanel(tester, width: 1280, cc: cc, body: (looper, s) async {
        expect(find.text('CC 64'), findsOneWidget);
        await tester.tap(find.text('Change'));
        await tester.pump();
        expect(find.text('Cancel'), findsOneWidget);
        cc.updateLastEvent('CC', 0, 30, 127);
        await tester.pump();
        final only = cc.mappingsNotifier.value.single;
        expect(only.incomingCc, 30);
        expect((only.target as SlotParamTarget).paramKey, 'loop_button');
      });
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
        await withLooperPanel(tester, width: form.width, body: (looper, s) async {
          expect(tester.takeException(), isNull);
        });
      });
    }

    testWidgets('desktop: Recording and MIDI pedal on a row', (tester) async {
      await withLooperPanel(tester, width: 1280, body: (looper, s) async {
        final record = tester.getTopLeft(find.text('RECORDING'));
        expect(tester.getTopLeft(find.text('MIDI PEDAL')).dy, record.dy);
        expect(find.text('Fine tuning'), findsNothing);
      });
    });

  });
}
