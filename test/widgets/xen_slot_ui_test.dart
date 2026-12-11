// Widget tests for the Xen rack slot panel, on the cards every module shares.
//
// What is worth pinning down here, none of it pixel layout:
//
//   1. **The gesture is reachable.** Tapping a scale pad must travel through
//      RackState to the live plugin and come back as a changed display —
//      the whole module in one interaction, across four layers. A held note
//      shows on the keyboard and in the hint before the tap.
//   2. **The panel fits every form factor** (Rule 1): two cards up front and
//      the Modules card beside them or under fine tuning, tabs on a phone
//      with the display kept above them.
//   3. **The two stages are separately reachable**, since the point of
//      splitting the lock from the retuning is dropping one and keeping the
//      other mid-piece.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';
import 'package:provider/provider.dart';

import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/models/gfpa_plugin_instance.dart';
import 'package:grooveforge/models/grooveforge_keyboard_plugin.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/cc_mapping_service.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/rack_state.dart';
import 'package:grooveforge/services/transport_engine.dart';
import 'package:grooveforge/widgets/rack/gfpa_xen_slot_ui.dart';

/// Builds the panel inside the providers it reads, runs [body], then tears
/// the tree down.
///
/// With [withKeyboard], a keyboard on MIDI channel 1 is in the rack and
/// driven by the module, so a note held on it reaches the panel.
///
/// Disposal happens inside the test body rather than in `addTearDown`:
/// [RackState] starts a 10 ms MIDI FX ticker in its constructor, and the
/// test framework checks for pending timers before tear-downs run.
Future<void> withXenPanel(
  WidgetTester tester, {
  required double width,
  bool withKeyboard = false,
  required Future<void> Function(RackState rack, AudioEngine engine) body,
}) async {
  final engine = AudioEngine();
  final transport = TransportEngine();
  final graph = AudioGraph();
  final rack = RackState(engine, transport, graph);

  final slot = GFpaPluginInstance(
    id: 'slot-xen',
    pluginId: 'com.grooveforge.xen',
    midiChannel: 0,
  );
  if (withKeyboard) {
    rack.addPlugin(GrooveForgeKeyboardPlugin(id: 'kb', midiChannel: 1));
    // Patched by hand: the rack's own call would retune the channel through
    // the native synth, which tests do not load.
    slot.targetSlotIds.add('kb');
  }
  rack.addPlugin(slot);

  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<CcMappingService>.value(value: CcMappingService()),
        ChangeNotifierProvider<RackState>.value(value: rack),
        ChangeNotifierProvider<AudioEngine>.value(value: engine),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(child: GFpaXenSlotUI(plugin: slot)),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();

  try {
    await body(rack, engine);
  } finally {
    await tester.pumpWidget(const SizedBox.shrink());
    rack.dispose();
    await tester.pump();
  }
}

/// Picks [family] in the family menu, as its popup would.
Future<void> pickFamily(WidgetTester tester, GFScaleFamily family) async {
  final menu = find.ancestor(
    of: find.text('Family'),
    matching: find.byType(GFDropdownSelector),
  );
  tester
      .widget<GFDropdownSelector>(menu)
      .onChanged(GFScaleFamily.values.indexOf(family));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the gesture', () {
    testWidgets('tapping a scale drives the live plugin and the display', (
      tester,
    ) async {
      await withXenPanel(tester, width: 1280, body: (rack, _) async {
        expect(rack.xenPluginFor('slot-xen')!.scale.id, 'major');
        expect(find.text('C Major'), findsOneWidget);

        // Cross to the Maqam family and pick Rast — the headline case.
        await pickFamily(tester, GFScaleFamily.maqam);
        await tester.tap(find.text('Rast'));
        await tester.pumpAndSettle();

        expect(rack.xenPluginFor('slot-xen')!.scale.id, 'maqamRast');
        expect(find.text('C Rast'), findsOneWidget);
      });
    });

    testWidgets('the tonic keyboard sets the root', (tester) async {
      await withXenPanel(tester, width: 1280, body: (rack, _) async {
        await tester.tap(find.text('F#'));
        await tester.pumpAndSettle();
        expect(rack.xenPluginFor('slot-xen')!.rootPc, 6);
        expect(find.text('F# Major'), findsOneWidget);
      });
    });

    testWidgets('the hint explains the gesture when nothing is held', (
      tester,
    ) async {
      await withXenPanel(tester, width: 1280, body: (rack, _) async {
        expect(find.textContaining('then tap a scale'), findsOneWidget);
      });
    });

    testWidgets('a held note is named before the tap, then becomes the tonic',
        (tester) async {
      await withXenPanel(
        tester,
        width: 1280,
        withKeyboard: true,
        body: (rack, engine) async {
          engine.channels[0].activeNotes.value = {62}; // D4 held
          await tester.pump();
          expect(
            find.text('D held: the scale you tap starts on D.'),
            findsOneWidget,
          );

          await tester.tap(find.text('Dorian'));
          await tester.pumpAndSettle();
          final xen = rack.xenPluginFor('slot-xen')!;
          expect(xen.scale.id, 'dorian');
          expect(xen.rootPc, 2);
          engine.channels[0].activeNotes.value = {};
          await tester.pump();
        },
      );
    });

    testWidgets('tapping the display explains the module', (tester) async {
      await withXenPanel(tester, width: 1280, body: (rack, _) async {
        // The display is the panel's explanatory surface; if it stops
        // opening, the module ships with an unreachable description.
        await tester.tap(find.text('C Major'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Hold a note, tap a scale'), findsOneWidget);

        await tester.tap(find.text('Close'));
        await tester.pumpAndSettle();
      });
    });
  });

  group('the two stages', () {
    testWidgets('lock and retune toggle independently', (tester) async {
      await withXenPanel(tester, width: 1280, body: (rack, _) async {
        final xen = rack.xenPluginFor('slot-xen')!;
        expect(xen.snapEnabled, isTrue);
        expect(xen.tuneEnabled, isTrue);

        await tester.tap(find.text('Lock to the scale'));
        await tester.pumpAndSettle();
        expect(xen.snapEnabled, isFalse);
        expect(
          xen.tuneEnabled,
          isTrue,
          reason: 'dropping the lock must not drop the intonation',
        );

        await tester.tap(find.text('Retune'));
        await tester.pumpAndSettle();
        expect(xen.tuneEnabled, isFalse);
        expect(xen.snapEnabled, isFalse);
      });
    });

    testWidgets('a driven module is listed by its channel and whole name', (
      tester,
    ) async {
      await withXenPanel(
        tester,
        width: 1280,
        withKeyboard: true,
        body: (rack, _) async {
          expect(find.text('CH 1'), findsOneWidget);
          expect(find.text('No module driven: add a keyboard, or an effect '
              'that follows a scale.'), findsNothing);
        },
      );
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
        await withXenPanel(tester, width: form.width, body: (rack, _) async {
          expect(tester.takeException(), isNull);
          expect(find.byType(GFpaXenSlotUI), findsOneWidget);
        });
      });

      testWidgets('a scale stays tappable — ${form.name}', (tester) async {
        await withXenPanel(tester, width: form.width, body: (rack, _) async {
          await tester.tap(find.text('Blues'));
          await tester.pumpAndSettle();
          expect(rack.xenPluginFor('slot-xen')!.scale.id, 'blues');
          expect(tester.takeException(), isNull);
        });
      });
    }

    testWidgets('desktop: the three cards on one row, the MIDI card folded', (
      tester,
    ) async {
      await withXenPanel(tester, width: 1280, body: (rack, _) async {
        final scale = tester.getTopLeft(find.text('SCALE'));
        for (final title in ['TONIC', 'MODULES']) {
          expect(tester.getTopLeft(find.text(title)).dy, scale.dy,
              reason: title);
        }
        // Only the MIDI controller card gives way under the bar.
        expect(find.text('MIDI CONTROLLER'), findsNothing);
        await tester.tap(find.text('Fine tuning'));
        await tester.pumpAndSettle();
        expect(find.text('MIDI CONTROLLER'), findsOneWidget);
        expect(find.text('Set up'), findsNWidgets(2), reason: 'scale, root pads');
      });
    });

    testWidgets('narrower: Modules under fine tuning', (tester) async {
      await withXenPanel(tester, width: 900, body: (rack, _) async {
        expect(find.text('MODULES'), findsNothing);
        await tester.tap(find.text('Fine tuning'));
        await tester.pumpAndSettle();
        expect(find.text('MODULES'), findsOneWidget);
        expect(find.text('Lock to the scale'), findsOneWidget);
      });
    });

    testWidgets('phone: the display stays above the tabs', (tester) async {
      await withXenPanel(tester, width: 390, body: (rack, _) async {
        expect(find.text('C Major'), findsOneWidget);
        await tester.tap(find.text('Tonic'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('A'));
        await tester.pumpAndSettle();
        // The tonic tab is open, and the display already says the new key.
        expect(find.text('A Major'), findsOneWidget);
        expect(find.text('Blues'), findsNothing);
      });
    });
  });

  group('every family is browsable', () {
    testWidgets('the menu reaches each family and its scales', (tester) async {
      await withXenPanel(tester, width: 1280, body: (rack, _) async {
        for (final family in const [
          (GFScaleFamily.maqam, 'Rast'),
          (GFScaleFamily.raga, 'Yaman'),
          (GFScaleFamily.farEast, 'Hirajoshi'),
          (GFScaleFamily.europe, 'Highland Pipe'),
          (GFScaleFamily.persian, 'Šur'),
          (GFScaleFamily.africa, 'Tizita'),
          (GFScaleFamily.southeastAsia, 'Thai (7 equal)'),
          (GFScaleFamily.gamelan, 'Slendro'),
          (GFScaleFamily.temperament, 'Pythagorean'),
        ]) {
          await pickFamily(tester, family.$1);
          expect(find.text(family.$2), findsOneWidget,
              reason: '${family.$1} must list ${family.$2}');
        }
      });
    });

    testWidgets('each family says how many scales it holds', (tester) async {
      await withXenPanel(tester, width: 1280, body: (rack, _) async {
        final menu = tester.widget<GFDropdownSelector>(find.ancestor(
          of: find.text('Family'),
          matching: find.byType(GFDropdownSelector),
        ));
        final western = GFScaleLibrary.byFamily(GFScaleFamily.western).length;
        expect(menu.options.first, 'Western · $western');
      });
    });

    testWidgets('My Scales offers a new scale', (tester) async {
      await withXenPanel(tester, width: 1280, body: (rack, _) async {
        await pickFamily(tester, GFScaleFamily.custom);
        expect(find.text('New scale'), findsOneWidget);
      });
    });
  });
}
