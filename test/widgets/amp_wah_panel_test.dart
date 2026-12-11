// The Amp's and the Wah's real panels, in French, at a desktop's and a
// phone's width, through every mode: they must lay out without overflowing
// and show what the agreed mockups show.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';

import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/widgets/rack/gfpa_label.dart';
import 'package:grooveforge/widgets/rack/gfpa_param_readout.dart';

/// Stands in for the host's IR row, which needs a running rack.
const _irRowMarker = 'IR row';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Loaded once: rootBundle reads hang the second test in a file.
  final descriptors = <String, GFPluginDescriptor>{};
  setUpAll(() async {
    for (final name in ['amp', 'wah']) {
      descriptors[name] =
          GFDescriptorLoader.parse(
            await rootBundle.loadString('assets/plugins/$name.gfpd'),
          )!;
    }
  });

  late GFDescriptorPlugin plugin;
  late ValueNotifier<int> notifier;

  /// [name]'s panel at [width], wired to the app's French labels and
  /// readouts as the rack wires it, the Amp's cabinet card ending with a
  /// stand-in for the IR row.
  Future<void> pump(WidgetTester tester, String name, double width) async {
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
              // The rack's own margins around a slot's panel.
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Builder(
                builder: (context) {
                  final l10n = AppLocalizations.of(context)!;
                  return GFDescriptorPluginUI(
                    plugin: plugin,
                    paramNotifier: notifier,
                    valueFormatter: (p, raw) => gfpaParamReadout(l10n, p, raw),
                    labelResolver: gfpaLabelResolver(l10n, descriptor.id),
                    languageCode: gfpaLanguageCode(l10n),
                    groupFooters: {'cab': (_) => const Text(_irRowMarker)},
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

  /// Opens every phone tab named in [tabs] in turn.
  Future<void> visitTabs(WidgetTester tester, List<String> tabs) async {
    for (final tab in tabs) {
      await tester.tap(find.text(tab).first);
      await tester.pump();
      expect(tester.takeException(), isNull, reason: tab);
    }
  }

  for (final width in [1280.0, 900.0, 600.0, 390.0, 360.0]) {
    testWidgets('amp lays out at $width px with every section on or off', (
      tester,
    ) async {
      await pump(tester, 'amp', width);
      for (final on in [0.0, 1.0]) {
        for (final id in ['drive_on', 'amp_on', 'cab_on']) {
          await set(tester, id, on);
        }
        expect(tester.takeException(), isNull, reason: 'sections $on');
        if (width < 600) {
          await visitTabs(tester, ['Drive', 'Ampli', 'Baffle']);
        }
      }
    });

    testWidgets('wah lays out at $width px in every mode', (tester) async {
      await pump(tester, 'wah', width);
      for (final mode in [0.0, 1.0]) {
        for (final sync in [0.0, 1.0]) {
          await set(tester, 'mode', mode);
          await set(tester, 'bpm_sync', sync);
          expect(tester.takeException(), isNull, reason: 'mode $mode $sync');
          if (width < 600) await visitTabs(tester, ['Wah', 'Filtre']);
        }
      }
    });
  }

  // The rack's panel on Yann's laptop is about 1170 px wide.
  for (final width in [1280.0, 1170.0]) {
    testWidgets('amp desktop at $width px: Drive, Amp and Cab in one row', (
      tester,
    ) async {
      await pump(tester, 'amp', width);
      final drive = tester.getTopLeft(find.text('DRIVE'));
      final amp = tester.getTopLeft(find.text('AMPLI'));
      final cab = tester.getTopLeft(find.text('BAFFLE'));
      expect(amp.dy, drive.dy);
      expect(cab.dy, drive.dy);
      expect(cab.dx, greaterThan(amp.dx));
      expect(find.text('Réglages fins'), findsNothing);
      for (final text in ['Préampli', 'Gain', 'Graves', 'Médiums', 'Aigus']) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      expect(find.text('0 dB'), findsOneWidget, reason: 'level from 0 dB');
      expect(find.byType(GFVuMeter), findsOneWidget);
      expect(find.byType(GFPadToggle), findsNWidgets(3));
    });
  }

  testWidgets('amp desktop: the output under the model, the preamp 2 x 2', (
    tester,
  ) async {
    await pump(tester, 'amp', 1280);
    final model = tester.getTopLeft(find.text('Modèle'));
    final output = tester.getTopLeft(find.text('Sortie'));
    expect(output.dx, model.dx);
    expect(output.dy, greaterThan(model.dy));
    // Centres: each label is centred under its knob.
    final gain = tester.getCenter(find.text('Gain'));
    final bass = tester.getCenter(find.text('Graves'));
    final middle = tester.getCenter(find.text('Médiums'));
    expect(bass.dy, gain.dy);
    expect(middle.dy, greaterThan(gain.dy), reason: 'a second row');
    expect(middle.dx, gain.dx);
  });

  testWidgets('amp phone: preamp on one row, then the output', (
    tester,
  ) async {
    await pump(tester, 'amp', 390);
    await tester.tap(find.text('Ampli').first);
    await tester.pump();
    final gain = tester.getTopLeft(find.text('Gain'));
    expect(tester.getTopLeft(find.text('Aigus')).dy, gain.dy);
    expect(
      tester.getTopLeft(find.text('Sortie')).dy,
      greaterThan(gain.dy),
    );
  });

  testWidgets('amp desktop: the cabinet card ends with the IR row', (
    tester,
  ) async {
    await pump(tester, 'amp', 1280);
    expect(find.text('Haut-parleurs'), findsOneWidget);
    final ir = tester.getTopLeft(find.text(_irRowMarker));
    final speakers = tester.getTopLeft(find.text('Haut-parleurs'));
    expect(ir.dy, greaterThan(speakers.dy));
  });

  testWidgets('amp at 900 px: the cabinet waits in fine tuning', (
    tester,
  ) async {
    await pump(tester, 'amp', 900);
    expect(find.text('BAFFLE'), findsNothing);
    await tester.tap(find.text('Réglages fins'));
    await tester.pump();
    expect(find.text('BAFFLE'), findsOneWidget);
  });

  testWidgets('amp: a section switched off keeps its knobs', (tester) async {
    await pump(tester, 'amp', 1280);
    await set(tester, 'drive_on', 0);
    await set(tester, 'amp_on', 0);
    expect(find.text('Timbre'), findsOneWidget);
    expect(find.text('Gain'), findsOneWidget);
  });

  testWidgets('amp phone: the IR row shows on the cabinet tab only', (
    tester,
  ) async {
    await pump(tester, 'amp', 390);
    expect(find.text(_irRowMarker), findsNothing);
    await tester.tap(find.text('Baffle').first);
    await tester.pump();
    expect(find.text(_irRowMarker), findsOneWidget);
  });

  testWidgets('wah: Auto shows the LFO, Manual the pedal', (tester) async {
    await pump(tester, 'wah', 1280);
    await set(tester, 'mode', 0);
    await set(tester, 'bpm_sync', 0);
    expect(find.text('Vitesse'), findsOneWidget);
    expect(find.text('Synchro BPM'), findsOneWidget);
    expect(find.text('Pédale'), findsNothing);
    expect(find.text('80 %'), findsOneWidget, reason: 'depth in percent');

    await set(tester, 'mode', 1);
    expect(find.text('Pédale'), findsOneWidget);
    expect(find.text('Profondeur'), findsOneWidget);
    expect(find.text('Vitesse'), findsNothing);
    expect(find.text('Synchro BPM'), findsNothing);
    expect(
      find.text(
        'La Pédale ouvre et ferme le filtre à la main. En Auto, '
        "c'est le LFO qui le balaie.",
      ),
      findsOneWidget,
    );
  });

  testWidgets('wah: BPM sync swaps the rate for a division', (tester) async {
    await pump(tester, 'wah', 1280);
    await set(tester, 'mode', 0);
    await set(tester, 'bpm_sync', 1);
    expect(find.text('Division'), findsOneWidget);
    expect(find.text('Vitesse'), findsNothing);
    expect(find.byType(GFDropdownSelector), findsOneWidget);
  });

  testWidgets('wah desktop: the filter sits beside the wah', (tester) async {
    await pump(tester, 'wah', 1170);
    final wah = tester.getTopLeft(find.text('WAH'));
    final filter = tester.getTopLeft(find.text('FILTRE'));
    expect(filter.dy, wah.dy);
    expect(find.text('Réglages fins'), findsNothing);
  });

  testWidgets('wah phone: rate, depth and mix share one row', (tester) async {
    await pump(tester, 'wah', 360);
    await set(tester, 'mode', 0);
    await set(tester, 'bpm_sync', 0);
    final rate = tester.getTopLeft(find.text('Vitesse'));
    for (final knob in ['Profondeur', 'Mix']) {
      expect(tester.getTopLeft(find.text(knob)).dy, rate.dy, reason: knob);
    }
    expect(find.text('Sortie'), findsNothing, reason: 'merged into the row');
  });

  testWidgets('wah: the wave only shows in Auto', (tester) async {
    await pump(tester, 'wah', 1280);
    await set(tester, 'mode', 0);
    expect(find.text('Onde'), findsOneWidget);
    await set(tester, 'mode', 1);
    expect(find.text('Onde'), findsNothing);
  });

  for (final name in ['amp', 'wah']) {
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
}
