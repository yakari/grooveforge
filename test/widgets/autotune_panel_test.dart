// Widget tests for the Autotune panel: the live note display and the
// generated controls at a phone's width.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';

import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/models/autotune_pitch.dart';
import 'package:grooveforge/widgets/rack/autotune_pitch_display.dart';
import 'package:grooveforge/widgets/rack/gfpa_param_readout.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Loaded once up front: a second rootBundle read from inside a
  // testWidgets body deadlocks the harness.
  late GFPluginDescriptor descriptor;
  setUpAll(() async {
    descriptor =
        GFDescriptorLoader.parse(
          await rootBundle.loadString('assets/plugins/autotune.gfpd'),
        )!;
  });

  Widget app(Widget child, {Locale locale = const Locale('en')}) => MaterialApp(
    locale: locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(
      backgroundColor: Colors.black,
      body: SingleChildScrollView(child: child),
    ),
  );

  group('AutotunePitchDisplay', () {
    testWidgets('asks for a voice when nothing is heard', (tester) async {
      await tester.pumpWidget(
        app(AutotunePitchDisplay(read: () => AutotunePitch.silent)),
      );
      expect(find.text('Sing something…'), findsOneWidget);
    });

    testWidgets('shows the note sung, how far off, and the target', (
      tester,
    ) async {
      await tester.pumpWidget(
        app(
          AutotunePitchDisplay(
            read:
                () => const AutotunePitch(
                  inputNote: 57.3,
                  targetNote: 57,
                  correction: -0.3,
                ),
          ),
        ),
      );
      expect(find.text('A3'), findsNWidgets(2));
      expect(find.text('+30 ¢'), findsOneWidget);
    });

    testWidgets('follows the voice as the DSP readings change', (tester) async {
      var reading = AutotunePitch.silent;
      await tester.pumpWidget(app(AutotunePitchDisplay(read: () => reading)));
      expect(find.text('Sing something…'), findsOneWidget);

      reading = const AutotunePitch(
        inputNote: 60.1,
        targetNote: 60,
        correction: -0.1,
      );
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('C4'), findsNWidgets(2));
      expect(find.text('Sing something…'), findsNothing);
    });

    testWidgets('names notes in solfège when asked', (tester) async {
      await tester.pumpWidget(
        app(
          AutotunePitchDisplay(
            solfege: true,
            read:
                () => const AutotunePitch(
                  inputNote: 69,
                  targetNote: 69,
                  correction: 0,
                ),
          ),
          locale: const Locale('fr'),
        ),
      );
      expect(find.text('La3'), findsNWidgets(2));
    });

    testWidgets('says when a patched scale is in charge', (tester) async {
      await tester.pumpWidget(
        app(
          AutotunePitchDisplay(
            scalePatched: true,
            read: () => AutotunePitch.silent,
          ),
        ),
      );
      expect(find.text('Following the patched scale'), findsOneWidget);
    });
  });

  group('Autotune controls', () {
    Future<void> pumpPanel(
      WidgetTester tester,
      double width, {
      bool Function(GFDescriptorControlGroup)? laneEnabled,
    }) async {
      tester.view.physicalSize = Size(width, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final plugin = GFDescriptorPlugin(descriptor);
      await tester.pumpWidget(
        app(
          Builder(
            builder: (ctx) {
              final l10n = AppLocalizations.of(ctx)!;
              return GFDescriptorPluginUI(
                plugin: plugin,
                paramNotifier: ValueNotifier<int>(0),
                valueFormatter:
                    (param, raw) => gfpaParamReadout(l10n, param, raw),
                laneEnabled: laneEnabled,
              );
            },
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
    }

    for (final width in [360.0, 768.0, 1280.0]) {
      testWidgets('lays out without overflow at $width px', (tester) async {
        await pumpPanel(tester, width);
        expect(tester.takeException(), isNull);
        if (width >= 600) {
          for (final card in ['NOTES', 'TUNE']) {
            expect(find.text(card), findsOneWidget, reason: card);
          }
        } else {
          for (final tab in ['Notes', 'Tune', 'Voice']) {
            expect(find.text(tab), findsOneWidget, reason: tab);
          }
        }
      });
    }

    testWidgets('the voice shows beside the front cards when it fits', (
      tester,
    ) async {
      await pumpPanel(tester, 1280);
      expect(find.text('VOICE'), findsOneWidget);
      expect(find.text('Fine tuning'), findsNothing);
    });

    testWidgets('transpose is a semitone ruler naming the interval, the '
        'mix on its right', (tester) async {
      for (final width in [1280.0, 390.0]) {
        await pumpPanel(tester, width);
        if (width < 600) {
          await tester.tap(find.text('Voice'));
          await tester.pump();
        }
        final bar = find.byType(GFIntervalBar);
        expect(bar, findsOneWidget, reason: '$width');
        final mix = find.ancestor(
          of: find.text('Mix'),
          matching: find.byType(RotaryKnob),
        );
        expect(
          tester.getCenter(mix).dx,
          greaterThan(tester.getTopRight(bar).dx),
          reason: 'mix beside the bar at $width',
        );
        expect(find.text('Transpose'), findsOneWidget);
        // One step up names the interval.
        await tester.tap(find.byIcon(Icons.add));
        await tester.pump();
        expect(find.text('+1 st'), findsOneWidget, reason: '$width');
        expect(find.text('Minor 2nd'), findsOneWidget, reason: '$width');
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('Key and Scale: labels on the left, menus lined up', (
      tester,
    ) async {
      for (final width in [1280.0, 390.0]) {
        await pumpPanel(tester, width);
        final menus = find.byType(GFDropdownSelector);
        expect(menus, findsNWidgets(2), reason: '$width');
        final key = tester.getRect(find.text('Key'));
        final first = tester.getRect(menus.at(0));
        final second = tester.getRect(menus.at(1));
        expect(key.right, lessThanOrEqualTo(first.left), reason: '$width');
        expect(key.center.dy, closeTo(first.center.dy, 4), reason: '$width');
        expect(second.left, first.left, reason: 'menus aligned at $width');
      }
    });

    testWidgets('knobs print their values, Off at zero', (tester) async {
      await pumpPanel(tester, 1280);
      expect(find.text('100 %'), findsNWidgets(2)); // strength and mix
      expect(find.text('0 ms'), findsOneWidget);
      expect(find.text('Off'), findsNWidgets(2)); // humanize and flex
    });

    testWidgets('a patched scale locks only the key and the scale', (
      tester,
    ) async {
      await pumpPanel(
        tester,
        1280,
        laneEnabled:
            (g) =>
                !g.controls.any(
                  (c) => c.paramId == 'key' || c.paramId == 'scale',
                ),
      );

      // Locked dropdowns: greyed and out of reach.
      final dropdowns = find.byType(GFDropdownSelector);
      expect(dropdowns, findsNWidgets(2));
      for (var i = 0; i < 2; i++) {
        final greyed = find.ancestor(
          of: dropdowns.at(i),
          matching: find.byWidgetPredicate(
            (w) => w is Opacity && w.opacity < 1.0,
          ),
        );
        expect(greyed, findsOneWidget, reason: 'dropdown $i greyed');
      }
      // A tap opens no menu: the scale list never shows its other options.
      await tester.tap(dropdowns.at(1), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('Blues'), findsNothing);
      // The correction stays live.
      final knobs = tester.widgetList<RotaryKnob>(find.byType(RotaryKnob));
      expect(knobs.every((k) => k.enabled), isTrue);
    });

    testWidgets('without a cable the key and the scale are live', (
      tester,
    ) async {
      await pumpPanel(tester, 1280);
      expect(
        find.ancestor(
          of: find.byType(GFDropdownSelector).first,
          matching: find.byType(Opacity),
        ),
        findsNothing,
      );
      // The same tap as in the locked test opens the scale list.
      await tester.tap(find.byType(GFDropdownSelector).at(1));
      await tester.pumpAndSettle();
      expect(find.text('Blues'), findsWidgets);
    });
  });
}
