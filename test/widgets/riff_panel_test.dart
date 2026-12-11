// Riff's real panel, in French, at a desktop's and a phone's width, through
// every guitar and strings setting: it must lay out without overflowing and
// show what the agreed mockups show.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';

import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/widgets/rack/gfpa_label.dart';
import 'package:grooveforge/widgets/rack/gfpa_param_readout.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Loaded once: rootBundle reads hang the second test in a file.
  late GFPluginDescriptor descriptor;
  setUpAll(() async {
    descriptor =
        GFDescriptorLoader.parse(
          await rootBundle.loadString('assets/plugins/riff.gfpd'),
        )!;
  });

  late GFDescriptorPlugin plugin;
  late ValueNotifier<int> notifier;
  setUp(() {
    plugin = GFDescriptorPlugin(descriptor);
    notifier = ValueNotifier(0);
  });

  /// Riff's panel at [width], wired to the app's French labels and readouts
  /// as the rack wires it.
  Future<void> pump(WidgetTester tester, double width) async {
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
    final p = descriptor.paramById(id)!;
    plugin.setParameter(p.paramId, (raw - p.min) / (p.max - p.min));
    notifier.value++;
    await tester.pump();
  }

  /// Opens every phone tab in turn.
  Future<void> visitTabs(WidgetTester tester) async {
    for (final tab in ['Jouer', 'Guitare', 'Mains', 'Bruits', 'Feedback']) {
      await tester.tap(find.text(tab).first);
      await tester.pump();
      expect(tester.takeException(), isNull, reason: tab);
    }
  }

  for (final width in [1280.0, 900.0, 600.0, 390.0, 360.0]) {
    testWidgets('lays out at $width px in every guitar and strings setting', (
      tester,
    ) async {
      await pump(tester, width);
      for (final guitar in [0.0, 1.0, 2.0]) {
        for (final hd in [0.0, 1.0]) {
          await set(tester, 'guitar', guitar);
          await set(tester, 'hd', hd);
          expect(
            tester.takeException(),
            isNull,
            reason: 'guitar $guitar, hd $hd',
          );
          if (width < 600) await visitTabs(tester);
        }
      }
    });
  }

  testWidgets('desktop: the mockup\'s cards and controls, in French', (
    tester,
  ) async {
    await pump(tester, 1280);
    expect(
      find.text('MAINS'),
      findsNothing,
      reason: 'fine tuning starts closed',
    );
    await tester.tap(find.text('Réglages fins'));
    await tester.pump();
    for (final heading in ['JOUER', 'GUITARE', 'MAINS', 'BRUITS', 'FEEDBACK']) {
      expect(find.text(heading), findsOneWidget, reason: heading);
    }
    expect(find.text('Réglages fins'), findsOneWidget);
    expect(find.text('Micros'), findsOneWidget);
    expect(find.text('Caisse'), findsNothing);
    expect(find.text('0 dB'), findsOneWidget);
    expect(find.text('Off'), findsOneWidget);
    expect(
      find.text(
        "L'électrique n'a pas d'enregistrements : ses cordes "
        'sont toujours simulées.',
      ),
      findsOneWidget,
    );
    // Legato, Overlap, Fret mute, Slide auto, Noises only.
    expect(find.byType(GFPadToggle), findsNWidgets(5));
  });

  for (final width in [1280.0, 1150.0, 1000.0]) {
    testWidgets(
      'desktop at $width px: Hands and Feedback share a row, Noises the next',
      (tester) async {
        await pump(tester, width);
        await tester.tap(find.text('Réglages fins'));
        await tester.pump();
        final hands = tester.getTopLeft(find.text('MAINS'));
        final feedback = tester.getTopLeft(find.text('FEEDBACK'));
        final noises = tester.getTopLeft(find.text('BRUITS'));
        expect(feedback.dy, hands.dy);
        expect(feedback.dx, greaterThan(hands.dx));
        expect(noises.dy, greaterThan(hands.dy));
        expect(noises.dx, hands.dx, reason: 'a row of its own');
      },
    );
  }

  testWidgets('desktop: recorded strings hide the body', (tester) async {
    await pump(tester, 1280);
    await tester.tap(find.text('Folk'));
    await tester.pump();
    expect(
      find.text('Caisse'),
      findsNWidgets(2),
      reason: 'the block subtitle and the knob label',
    );
    expect(find.text('Micros'), findsNothing);
    await tester.tap(find.text('Enregistrées'));
    await tester.pump();
    expect(find.text('Caisse'), findsNothing);
  });

  testWidgets('phone: the five tabs, Play first', (tester) async {
    await pump(tester, 390);
    for (final tab in ['Jouer', 'Guitare', 'Mains', 'Bruits', 'Feedback']) {
      expect(find.text(tab), findsOneWidget, reason: tab);
    }
    expect(find.text('Palm mute'), findsOneWidget);
    expect(find.text('Réglages fins'), findsNothing);
  });
}
