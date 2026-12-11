// Widget tests for the Jam panel, on the cards every module shares.
//
// What is pinned down, none of it pixel layout:
//
//   1. **Each control reaches the module**: what the scale follows, its
//      type, the detection, the sync, the modules that follow it.
//   2. **The display says what the scale follows**, and the song form shows
//      when the song's chord grid is followed.
//   3. **The MIDI controller card binds a CC to this module** in place.
//   4. **The panel fits every form factor** (Rule 1), the display above the
//      tabs on a phone.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';
import 'package:provider/provider.dart';

import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/models/gfpa_plugin_instance.dart';
import 'package:grooveforge/models/grooveforge_keyboard_plugin.dart';
import 'package:grooveforge/plugins/gf_jam_mode_plugin.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/cc_mapping_service.dart';
import 'package:grooveforge/services/rack_state.dart';
import 'package:grooveforge/services/song_structure.dart';
import 'package:grooveforge/services/transport_engine.dart';
import 'package:grooveforge/widgets/rack/gfpa_jam_mode_slot_ui.dart';
import 'package:grooveforge/widgets/song_form_link.dart';

/// Builds the panel inside the providers it reads, runs [body], then tears
/// the tree down. The rack holds two keyboards (MIDI channels 1 and 2); with
/// [wired], the Jam follows the first and drives the second.
///
/// The panel is rebuilt on every rack change, as the rack slot does.
///
/// Disposal happens inside the test body rather than in `addTearDown`:
/// [RackState] starts a 10 ms MIDI FX ticker in its constructor, and the
/// test framework checks for pending timers before tear-downs run.
Future<void> withJamPanel(
  WidgetTester tester, {
  required double width,
  bool wired = false,
  CcMappingService? cc,
  required Future<void> Function(
    RackState rack,
    AudioEngine engine,
    GFpaPluginInstance jam,
  ) body,
}) async {
  final engine = AudioEngine();
  final transport = TransportEngine();
  final rack = RackState(engine, transport, AudioGraph());
  final song = SongStructure(transport);
  rack.addPlugin(GrooveForgeKeyboardPlugin(id: 'kb1', midiChannel: 1));
  rack.addPlugin(GrooveForgeKeyboardPlugin(id: 'kb2', midiChannel: 2));
  final jam = GFpaPluginInstance(
    id: 'jam',
    pluginId: 'com.grooveforge.jammode',
    midiChannel: 0,
  );
  rack.addPlugin(jam);
  if (wired) {
    rack.setJamModeMaster('jam', 'kb1');
    rack.addJamModeTarget('jam', 'kb2');
  }

  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<RackState>.value(value: rack),
        ChangeNotifierProvider<AudioEngine>.value(value: engine),
        ChangeNotifierProvider<TransportEngine>.value(value: transport),
        ChangeNotifierProvider<SongStructure>.value(value: song),
        Provider<CcMappingService>.value(value: cc ?? CcMappingService()),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: Consumer<RackState>(
              builder: (context, _, _) => GFpaJamModeSlotUI(plugin: jam),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();

  try {
    await body(rack, engine, jam);
  } finally {
    await tester.pumpWidget(const SizedBox.shrink());
    rack.dispose();
    await tester.pump();
  }
}

/// The dropdown labelled [label] in the scale card's table.
GFDropdownSelector menuBeside(WidgetTester tester, String label) {
  final row = find.ancestor(of: find.text(label), matching: find.byType(Table));
  final menus = find.descendant(of: row, matching: find.byType(GFDropdownSelector));
  final index = label == 'Follow' ? 0 : 1;
  return tester.widget<GFDropdownSelector>(menus.at(index));
}

/// Opens the fine-tuning panel.
Future<void> openFineTuning(WidgetTester tester) async {
  await tester.tap(find.text('Fine tuning'));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the scale', () {
    testWidgets('no source: the display says so', (tester) async {
      await withJamPanel(tester, width: 1280, body: (rack, engine, jam) async {
        expect(find.text('No source'), findsOneWidget);
        expect(find.textContaining('Pick what the scale follows'), findsOneWidget);
      });
    });

    testWidgets('Follow picks the keyboard, then the song grid', (
      tester,
    ) async {
      await withJamPanel(tester, width: 1280, body: (rack, engine, jam) async {
        menuBeside(tester, 'Follow').onChanged(2); // the first keyboard
        await tester.pumpAndSettle();
        expect(jam.masterSlotId, 'kb1');
        expect(find.textContaining('follows the chords played on'), findsOneWidget);

        menuBeside(tester, 'Follow').onChanged(1);
        await tester.pumpAndSettle();
        expect(jam.masterSlotId, kJamSongMaster);
        expect(find.byType(SongFormLink), findsOneWidget);
      });
    });

    testWidgets('the scale type menu sets the type', (tester) async {
      await withJamPanel(tester, width: 1280, body: (rack, engine, jam) async {
        menuBeside(tester, 'Scale').onChanged(ScaleType.blues.index);
        await tester.pumpAndSettle();
        expect(jam.state['scaleType'], ScaleType.blues.name);
      });
    });
  });

  group('modules', () {
    testWidgets('a module that follows is listed and can be removed', (
      tester,
    ) async {
      await withJamPanel(
        tester,
        width: 1280,
        wired: true,
        body: (rack, engine, jam) async {
          expect(find.text('CH 2'), findsOneWidget);
          await tester.tap(find.byTooltip('Delete').first);
          await tester.pumpAndSettle();
          expect(jam.targetSlotIds, isEmpty);
          expect(find.textContaining('No module follows the scale'), findsOneWidget);
        },
      );
    });

    testWidgets('a renamed module is listed by its rack name, uncut', (
      tester,
    ) async {
      await withJamPanel(
        tester,
        width: 1280,
        wired: true,
        body: (rack, engine, jam) async {
          // The Jam used to show a soundfont's file name cut to 12
          // characters ("default_soun…"), whatever the room.
          rack.renamePlugin('kb2', 'Electric piano lead');
          await tester.pumpAndSettle();
          expect(find.text('Electric piano lead'), findsOneWidget);
        },
      );
    });

    testWidgets('Add a module lists what can follow', (tester) async {
      await withJamPanel(tester, width: 1280, body: (rack, engine, jam) async {
        await tester.tap(find.text('Add a module'));
        await tester.pumpAndSettle();
        await tester.tap(find.textContaining('CH 2').last);
        await tester.pumpAndSettle();
        expect(jam.targetSlotIds, ['kb2']);
      });
    });
  });

  group('fine tuning', () {
    testWidgets('detection and sync reach the module', (tester) async {
      await withJamPanel(tester, width: 1280, body: (rack, engine, jam) async {
        await openFineTuning(tester);
        await tester.tap(find.text('The bass note'));
        await tester.pumpAndSettle();
        expect(jam.state['detectionMode'], JamDetectionMode.bassNote.name);
        expect(find.textContaining('walking bass'), findsOneWidget);

        await tester.tap(find.text('On the bar'));
        await tester.pumpAndSettle();
        expect(jam.state['bpmLockBeats'], 4);
      });
    });

    testWidgets('the display pads switch the keyboards and the pinned bar', (
      tester,
    ) async {
      await withJamPanel(tester, width: 1280, body: (rack, engine, jam) async {
        await openFineTuning(tester);
        final borders = engine.showJamModeBorders.value;
        await tester.tap(find.text('Frame the scale'));
        await tester.pumpAndSettle();
        expect(engine.showJamModeBorders.value, !borders);

        expect(jam.pinned, isFalse);
        await tester.tap(find.text('Pin below transport'));
        await tester.pumpAndSettle();
        expect(jam.pinned, isTrue);
      });
    });

    testWidgets('the MIDI controller card binds a CC to this module', (
      tester,
    ) async {
      final cc = CcMappingService();
      await withJamPanel(tester, width: 1280, cc: cc, body: (rack, engine, jam) async {
        await openFineTuning(tester);
        await tester.tap(find.text('Learn').first);
        await tester.pump();
        cc.updateLastEvent('CC', 0, 22, 127);
        await tester.pumpAndSettle();
        final target = cc.mappingsNotifier.value.single.target as SlotParamTarget;
        expect(target.slotId, 'jam');
        expect(target.paramKey, 'bypass');
        expect(find.text('CC 22'), findsOneWidget);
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
        await withJamPanel(
          tester,
          width: form.width,
          wired: true,
          body: (rack, engine, jam) async {
            expect(tester.takeException(), isNull);
          },
        );
      });
    }

    testWidgets('desktop: Source and Modules side by side', (tester) async {
      await withJamPanel(tester, width: 1280, body: (rack, engine, jam) async {
        expect(
          tester.getTopLeft(find.text('MODULES')).dy,
          tester.getTopLeft(find.text('SOURCE')).dy,
        );
      });
    });

    testWidgets('phone: the display stays above the tabs', (tester) async {
      await withJamPanel(tester, width: 390, body: (rack, engine, jam) async {
        await tester.tap(find.text('Listening'));
        await tester.pumpAndSettle();
        expect(find.text('The bass note'), findsOneWidget);
        expect(find.text('No source'), findsOneWidget);
      });
    });
  });
}
