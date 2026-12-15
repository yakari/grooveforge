// The MIDI FX's real panels (Arpeggiator, Chord Expand, Gate, Transposer,
// Velocity Curve, Microtone), in French, at a desktop's and a phone's
// width: one untitled card each, laid out without overflowing, the
// sentences following the mode, notes printed by name.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';

import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/widgets/rack/gfpa_label.dart';
import 'package:grooveforge/widgets/rack/gfpa_param_readout.dart';

/// The MIDI FX this file covers, by file name.
const _modules = [
  'arpeggiator',
  'chord_expand',
  'gate',
  'transposer',
  'velocity_curve',
  'microtone',
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Loaded once: rootBundle reads hang the second test in a file.
  final descriptors = <String, GFPluginDescriptor>{};
  setUpAll(() async {
    for (final name in _modules) {
      descriptors[name] =
          GFDescriptorLoader.parse(
            await rootBundle.loadString('assets/plugins/$name.gfpd'),
          )!;
    }
  });

  late GFDescriptorPlugin plugin;
  late ValueNotifier<int> notifier;

  /// [name]'s panel at [width], wired to the app's French labels and
  /// readouts as the rack wires it, notes in letters or in [solfege].
  Future<void> pump(
    WidgetTester tester,
    String name,
    double width, {
    bool solfege = false,
  }) async {
    final descriptor = descriptors[name]!;
    plugin = GFDescriptorPlugin(descriptor);
    notifier = ValueNotifier(0);
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = Size(width, 2400);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('fr'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Builder(
                builder: (context) {
                  final l10n = AppLocalizations.of(context)!;
                  return GFDescriptorPluginUI(
                    plugin: plugin,
                    paramNotifier: notifier,
                    valueFormatter:
                        (p, raw) =>
                            gfpaParamReadout(l10n, p, raw, solfege: solfege),
                    labelResolver: gfpaLabelResolver(l10n, descriptor.id),
                    languageCode: gfpaLanguageCode(l10n),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Sets [id] to [raw] as the engine would.
  Future<void> set(WidgetTester tester, String id, double raw) async {
    final p = plugin.descriptor.paramById(id)!;
    plugin.setParameter(p.paramId, (raw - p.min) / (p.max - p.min));
    notifier.value++;
    await tester.pump();
  }

  for (final width in [1280.0, 900.0, 600.0, 390.0, 360.0]) {
    for (final name in _modules) {
      testWidgets('$name lays out at $width px', (tester) async {
        await pump(tester, name, width);
        expect(tester.takeException(), isNull);
      });
    }
  }

  for (final name in _modules) {
    testWidgets('$name: one card, untitled, without tabs', (tester) async {
      await pump(tester, name, 1280);
      final l10n = lookupAppLocalizations(const Locale('fr'));
      final title = gfpaLabel(
        l10n,
        plugin.descriptor.id,
        GFLabelKind.pluginName,
        '',
        '',
      );
      expect(find.text(title.toUpperCase()), findsNothing);
      expect(find.text('Réglages fins'), findsNothing);
    });

    test('$name: the panel uses every parameter', () {
      final d = descriptors[name]!;
      final used = {
        for (final g in d.groups)
          for (final b in g.effectiveBlocks)
            for (final c in b.controls)
              if (c.paramId != null) c.paramId!,
      };
      expect(used, {for (final p in d.parameters) p.id});
    });
  }

  testWidgets('arpeggiator: the gate prints the real length, 10 % to 100 %', (
    tester,
  ) async {
    await pump(tester, 'arpeggiator', 1280);
    expect(find.text('75 %'), findsOneWidget, reason: 'default');
    // The node plays 0.1 + 0.9 x the normalised value: 0 is 10 %.
    final p = plugin.descriptor.paramById('gate')!;
    plugin.setParameter(p.paramId, 0);
    notifier.value++;
    await tester.pump();
    expect(find.text('10 %'), findsOneWidget);
    expect(find.byType(GFSegmentedChoice), findsOneWidget, reason: 'octaves');
    expect(find.byType(GFDropdownSelector), findsNWidgets(2));
  });

  testWidgets('chord expand: the sentence follows the spread', (
    tester,
  ) async {
    await pump(tester, 'chord_expand', 1280);
    const close =
        "Toutes les notes ajoutées dans l'octave au-dessus de celle jouée.";
    const wide =
        'Toutes les notes ajoutées montées d\'une octave, celle jouée '
        'restant en place.';
    expect(find.text(close), findsOneWidget);
    await set(tester, 'spread', 2);
    expect(find.text(close), findsNothing);
    expect(find.text(wide), findsOneWidget);
    expect(find.byType(GFPadToggle), findsNothing,
        reason: 'no scale lock: the keyboard keeps the chord in its scale');
  });

  testWidgets('gate: four knobs on one row, notes named', (tester) async {
    await pump(tester, 'gate', 1280);
    final knobs = find.byType(RotaryKnob);
    expect(knobs, findsNWidgets(4));
    final row = tester.getTopLeft(knobs.first).dy;
    for (var i = 1; i < 4; i++) {
      expect(tester.getTopLeft(knobs.at(i)).dy, row, reason: 'knob $i');
    }
    expect(find.text('C-1'), findsOneWidget);
    expect(find.text('G9'), findsOneWidget);
    await set(tester, 'min_pitch', 60);
    expect(find.text('C4'), findsOneWidget, reason: 'middle C');
  });

  testWidgets('gate: notes in solfège when the player reads it', (
    tester,
  ) async {
    await pump(tester, 'gate', 1280, solfege: true);
    await set(tester, 'min_pitch', 60);
    expect(find.text('Do3'), findsOneWidget, reason: 'middle C');
  });

  testWidgets('transposer: a semitone ruler naming the interval', (
    tester,
  ) async {
    await pump(tester, 'transposer', 390);
    expect(find.byType(GFIntervalBar), findsOneWidget);
    await set(tester, 'semitones', 7);
    expect(find.text('+7 st'), findsOneWidget);
    expect(find.text('Quinte juste'), findsOneWidget);
  });

  testWidgets('velocity curve: the sentence follows the mode', (
    tester,
  ) async {
    await pump(tester, 'velocity_curve', 1280);
    expect(find.textContaining('Au milieu, rien ne change'), findsOneWidget);
    await set(tester, 'mode', 2);
    expect(find.textContaining('Au milieu'), findsNothing);
    expect(
      find.textContaining('Toutes les notes jouent à la même vélocité'),
      findsOneWidget,
    );
  });

  testWidgets('microtone: the cluster beside the output on a desktop', (
    tester,
  ) async {
    await pump(tester, 'microtone', 1280);
    final cluster = tester.getTopLeft(find.text('Cluster'));
    final output = tester.getTopLeft(find.text('Sortie'));
    expect(output.dy, cluster.dy);
    expect(output.dx, greaterThan(cluster.dx));
    expect(find.text('30 ms'), findsOneWidget);
  });
}
