// Widget tests for the generated harmonizer panels: one card, the voice
// count and the scale lock, then one semitone ruler per voice in play,
// stacked on a shared scale so the handles read as the chord.
//
// Pinned here: the readouts are rendered and localised (a French user
// reads "Quinte juste"), voices past the count are hidden, each voice's
// level sits on its ruler's row, and no width overflows (Rule 1).

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';

import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/widgets/rack/gfpa_param_readout.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Descriptors are read once, up front. Reaching for `rootBundle` from
  // inside a `testWidgets` body borrows the same host channel the test
  // harness is driving the widget test over, and the second such read in a
  // file deadlocks it.
  final descriptors = <String, GFPluginDescriptor>{};

  setUpAll(() async {
    for (final asset in const [
      'assets/plugins/audio_harmonizer.gfpd',
      'assets/plugins/harmonizer.gfpd',
    ]) {
      final parsed = GFDescriptorLoader.parse(await rootBundle.loadString(asset));
      expect(parsed, isNotNull, reason: '$asset must parse cleanly');
      descriptors[asset] = parsed!;
    }
  });

  /// Renders one descriptor plugin's generated panel at [width] logical
  /// pixels, wired to the same localised readout the rack uses.
  Future<void> pumpPanel(
    WidgetTester tester, {
    required String asset,
    required double width,
    Locale locale = const Locale('en'),
    int? voices,
  }) async {
    final descriptor = descriptors[asset]!;
    final plugin = descriptor.type == GFPluginType.midiFx
        ? GFMidiDescriptorPlugin(descriptor) as GFAbstractDescriptorPlugin
        : GFDescriptorPlugin(descriptor);
    if (voices != null) {
      // Voice count runs 1..4: normalised as (count - 1) / 3.
      final count = descriptor.paramById('voice_count')!;
      plugin.setParameter(count.paramId, (voices - 1) / 3);
    }

    tester.view.physicalSize = Size(width, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          backgroundColor: Colors.black,
          body: SingleChildScrollView(
            child: Builder(
              builder: (ctx) {
                final l10n = AppLocalizations.of(ctx)!;
                return GFDescriptorPluginUI(
                  plugin: plugin,
                  paramNotifier: ValueNotifier<int>(0),
                  valueFormatter: (param, raw) =>
                      gfpaParamReadout(l10n, param, raw),
                );
              },
            ),
          ),
        ),
      ),
    );
    // Two frames rather than pumpAndSettle: the panel has no entry
    // animation to wait out, and pumpAndSettle would keep pumping for its
    // full ten-minute budget if any knob ever scheduled a repeating frame.
    await tester.pump();
    await tester.pump();
  }

  group('Audio Harmonizer panel', () {
    for (final width in [1280.0, 390.0]) {
      testWidgets('Dry/Wet sits in the levels\' column, at their size '
          '(${width.toInt()} px)', (tester) async {
        await pumpPanel(tester,
            asset: 'assets/plugins/audio_harmonizer.gfpd',
            width: width,
            voices: 2);
        expect(find.text('Number of voices'), findsOneWidget);
        final knobs = find.byType(RotaryKnob);
        expect(knobs, findsNWidgets(3), reason: 'Dry/Wet and two levels');
        final x = tester.getCenter(knobs.first).dx;
        double dial(int i) => tester.widget<RotaryKnob>(knobs.at(i)).size;
        for (var i = 1; i < 3; i++) {
          expect(tester.getCenter(knobs.at(i)).dx, closeTo(x, 0.5));
          expect(dial(i), dial(0));
        }
        // Dry/Wet is on the count's row, above the voices.
        expect(
          tester.getCenter(knobs.first).dy,
          lessThan(tester.getTopLeft(find.byType(GFIntervalBar).first).dy),
        );
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('each voice gets its own ruler, all on one scale',
        (tester) async {
      await pumpPanel(tester,
          asset: 'assets/plugins/audio_harmonizer.gfpd',
          width: 1280,
          voices: 4);

      for (final voice in ['V1', 'V2', 'V3', 'V4']) {
        expect(find.text(voice), findsOneWidget);
      }
      final bars = find.byType(GFIntervalBar);
      expect(bars, findsNWidgets(4));
      // The rulers line up, so the handles stack as the chord's shape.
      final left = tester.getTopLeft(bars.first).dx;
      final width = tester.getSize(bars.first).width;
      for (var i = 1; i < 4; i++) {
        expect(tester.getTopLeft(bars.at(i)).dx, left, reason: 'bar $i');
        expect(tester.getSize(bars.at(i)).width, width, reason: 'bar $i');
      }

      // Defaults are +7, +12, +4 and -5 semitones, each shown as the count
      // and the interval it names.
      expect(find.text('+7 st'), findsOneWidget);
      expect(find.text('Perfect 5th'), findsOneWidget);
      expect(find.text('+12 st'), findsOneWidget);
      expect(find.text('Octave'), findsOneWidget);
      expect(find.text('+4 st'), findsOneWidget);
      expect(find.text('Major 3rd'), findsOneWidget);
      expect(find.text('-5 st'), findsOneWidget);
      expect(find.text('Perfect 4th'), findsOneWidget);
    });

    testWidgets('voice count is a segmented selector, not a knob',
        (tester) async {
      await pumpPanel(tester,
          asset: 'assets/plugins/audio_harmonizer.gfpd', width: 1280);

      // Every count is on screen as its own segment: a four-position
      // choice should not need a drag.
      expect(find.byType(GFSegmentedChoice), findsOneWidget);
      for (final n in ['1', '2', '3', '4']) {
        expect(find.text(n), findsOneWidget);
      }
    });

    testWidgets('each voice keeps its level on its ruler\'s row',
        (tester) async {
      await pumpPanel(tester,
          asset: 'assets/plugins/audio_harmonizer.gfpd',
          width: 1280,
          voices: 4);
      final levels = find.ancestor(
        of: find.text('Level'),
        matching: find.byType(RotaryKnob),
      );
      expect(levels, findsNWidgets(4));
      final bars = find.byType(GFIntervalBar);
      for (var i = 0; i < 4; i++) {
        final bar = tester.getRect(bars.at(i));
        final level = tester.getRect(levels.at(i));
        expect(level.left, greaterThan(bar.right), reason: 'voice $i');
        expect(
          level.top < bar.center.dy && level.bottom > bar.center.dy,
          isTrue,
          reason: 'voice $i level beside its ruler',
        );
      }
    });

    testWidgets('voices past the count are hidden', (tester) async {
      // The descriptor defaults to two voices: V3 and V4 are silent.
      await pumpPanel(tester,
          asset: 'assets/plugins/audio_harmonizer.gfpd', width: 1280);
      expect(find.text('V1'), findsOneWidget);
      expect(find.text('V2'), findsOneWidget);
      expect(find.text('V3'), findsNothing);
      expect(find.text('V4'), findsNothing);
      expect(find.text('Level'), findsNWidgets(2));
    });

    testWidgets('the step button moves the interval one semitone',
        (tester) async {
      await pumpPanel(tester,
          asset: 'assets/plugins/audio_harmonizer.gfpd', width: 1280);

      // V1 starts at a perfect fifth; one step up is a minor sixth.
      final bar = find.byType(GFIntervalBar).first;
      await tester.tap(find.descendant(
        of: bar,
        matching: find.byIcon(Icons.add),
      ));
      await tester.pump();
      await tester.pump();
      expect(find.text('+8 st'), findsOneWidget);
      expect(find.text('Minor 6th'), findsOneWidget);
    });

    testWidgets('dragging the track moves the voice and keeps the value',
        (tester) async {
      // The first cut mirrored the value locally, compared the new value
      // against its own mirror, and so never told the host: the handle
      // followed the finger and then snapped back on release.
      await pumpPanel(tester,
          asset: 'assets/plugins/audio_harmonizer.gfpd', width: 1280);

      final track = find.descendant(
        of: find.byType(GFIntervalBar).first,
        matching: find.byType(CustomPaint),
      );

      await tester.drag(track.first, const Offset(60, 0));
      await tester.pump();
      await tester.pump();

      // Moved up, and stayed there after the finger left.
      expect(find.text('+7 st'), findsNothing);
      expect(find.textContaining('st'), findsWidgets);
      final moved = tester
          .widgetList<GFIntervalBar>(find.byType(GFIntervalBar))
          .first
          .value;
      expect(moved, greaterThan(7));
    });

    testWidgets('the readout carries a tooltip spelling the interval out',
        (tester) async {
      await pumpPanel(tester,
          asset: 'assets/plugins/audio_harmonizer.gfpd', width: 1280);

      final tooltip = tester.widgetList<Tooltip>(find.byType(Tooltip));
      expect(
        tooltip.map((t) => t.message),
        contains('Perfect 5th, 7 semitones above the played note'),
      );
    });
  });

  group('MIDI Harmonizer panel', () {
    testWidgets('four voice rulers and a count selector', (tester) async {
      await pumpPanel(tester,
          asset: 'assets/plugins/harmonizer.gfpd', width: 1280, voices: 4);

      for (final voice in ['V1', 'V2', 'V3', 'V4']) {
        expect(find.text(voice), findsOneWidget);
      }
      expect(find.byType(GFIntervalBar), findsNWidgets(4));
      expect(find.byType(GFSegmentedChoice), findsOneWidget);
      expect(find.byType(GFPadToggle), findsNothing,
          reason: 'no scale lock: the keyboard keeps the voices in its scale');
      expect(find.text('+4 st'), findsOneWidget);
      expect(find.text('+7 st'), findsOneWidget);
      expect(find.text('+12 st'), findsOneWidget);
      expect(find.text('+16 st'), findsOneWidget);
      expect(find.text('Major 3rd +1 oct'), findsOneWidget);
    });

    testWidgets('French names the intervals its own way', (tester) async {
      await pumpPanel(tester,
          asset: 'assets/plugins/harmonizer.gfpd',
          width: 1280,
          locale: const Locale('fr'));
      expect(find.text('Quinte juste'), findsOneWidget);
      expect(find.text('Tierce majeure'), findsOneWidget);
    });
  });

  group('responsive layout (Rule 1)', () {
    for (final width in [360.0, 390.0, 600.0, 900.0, 1280.0]) {
      testWidgets('audio harmonizer renders without overflow at $width dp',
          (tester) async {
        await pumpPanel(tester,
            asset: 'assets/plugins/audio_harmonizer.gfpd',
            width: width,
            voices: 4);
        expect(tester.takeException(), isNull);
        // The readout survives every width — below the track on a phone,
        // beside it on a tablet — rather than being dropped to make room.
        expect(find.text('+7 st'), findsOneWidget);
        expect(find.text('Perfect 5th'), findsOneWidget);
      });

      testWidgets('midi harmonizer renders without overflow at $width dp',
          (tester) async {
        await pumpPanel(tester,
            asset: 'assets/plugins/harmonizer.gfpd', width: width, voices: 4);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
