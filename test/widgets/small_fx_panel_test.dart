// The real panels of the audio effects (Delay, Chorus, Reverb, Compressor,
// EQ), in French, at a desktop's and a phone's width: laid out without
// overflowing, the small ones as one untitled card, BPM sync swapping a knob
// for the division it is taken from, the EQ's gains up front as faders.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';

import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/widgets/rack/gfpa_label.dart';
import 'package:grooveforge/widgets/rack/gfpa_param_readout.dart';

/// The small effects, one card each, by file name.
const _modules = ['delay', 'chorus', 'reverb', 'compressor'];

/// Every effect this file covers.
const _all = [..._modules, 'eq'];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Loaded once: rootBundle reads hang the second test in a file.
  final descriptors = <String, GFPluginDescriptor>{};
  setUpAll(() async {
    for (final name in _all) {
      descriptors[name] =
          GFDescriptorLoader.parse(
            await rootBundle.loadString('assets/plugins/$name.gfpd'),
          )!;
    }
  });

  late GFDescriptorPlugin plugin;
  late ValueNotifier<int> notifier;

  /// [name]'s panel at [width], wired to the app's French labels and
  /// readouts as the rack wires it.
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
    for (final name in _all) {
      testWidgets('$name lays out at $width px', (tester) async {
        await pump(tester, name, width);
        expect(tester.takeException(), isNull);
        if (plugin.descriptor.paramById('bpm_sync') == null) return;
        await set(tester, 'bpm_sync', 1);
        expect(tester.takeException(), isNull, reason: 'BPM sync');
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

      await pump(tester, name, 360);
      expect(find.text(title), findsNothing, reason: 'no tab bar');
    });
  }

  for (final name in ['delay', 'chorus']) {
    testWidgets('$name: BPM sync swaps the knob for a division', (
      tester,
    ) async {
      // The knob the BPM replaces: the echo's time, the LFO's rate.
      final knob = name == 'delay' ? 'time' : 'rate';
      final knobLabel = name == 'delay' ? 'Temps' : 'Vitesse';
      await pump(tester, name, 1280);
      await set(tester, 'bpm_sync', 0);
      expect(find.text('Synchro BPM'), findsOneWidget);
      expect(find.text('Division'), findsNothing);
      final shown = find.text(knobLabel).evaluate().length;

      await set(tester, 'bpm_sync', 1);
      expect(find.text('Division'), findsOneWidget);
      expect(find.byType(GFDropdownSelector), findsOneWidget);
      expect(
        find.text(knobLabel).evaluate().length,
        shown - 1,
        reason: '$knob hidden',
      );
    });
  }

  testWidgets('compressor desktop: its three blocks side by side', (
    tester,
  ) async {
    await pump(tester, 'compressor', 1280);
    final compression = tester.getTopLeft(find.text('Compression'));
    final envelope = tester.getTopLeft(find.text('Enveloppe'));
    final output = tester.getTopLeft(find.text('Sortie'));
    expect(envelope.dy, compression.dy);
    expect(output.dy, compression.dy);
    expect(envelope.dx, greaterThan(compression.dx));
    expect(output.dx, greaterThan(envelope.dx));
    expect(find.byType(GFVuMeter), findsOneWidget);
  });

  testWidgets('compressor phone: the envelope keeps its title, the output '
      'joins its row', (tester) async {
    await pump(tester, 'compressor', 390);
    expect(find.text('Enveloppe'), findsOneWidget);
    expect(find.text('Sortie'), findsNothing);
    final attack = tester.getTopLeft(find.text('Attaque'));
    expect(tester.getTopLeft(find.text('Gain')).dy, attack.dy);
    expect(
      tester.getTopLeft(find.text('Seuil')).dy,
      lessThan(attack.dy),
      reason: 'compression on a row of its own',
    );
  });

  testWidgets('chorus: says what makes a flanger', (tester) async {
    await pump(tester, 'chorus', 1280);
    expect(
      find.text(
        'Un délai court et un LFO profond font un flanger ; un délai plus '
        'long et un LFO léger, un chorus.',
      ),
      findsOneWidget,
    );
    expect(find.text('Feedback'), findsOneWidget);
  });

  testWidgets('reverb: room values read as percentages', (tester) async {
    await pump(tester, 'reverb', 1280);
    for (final text in ['Taille', 'Amorti', 'Largeur', 'Mix']) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.text('100 %'), findsOneWidget, reason: 'width at 1.0');
  });

  testWidgets('eq desktop: four gain faders from 0 dB, then Flat under them', (
    tester,
  ) async {
    await pump(tester, 'eq', 1280);
    // One row of four faders and the meter. (A long label shrinks to fit,
    // so labels and values may sit a few pixels apart.)
    expect(find.text('0 dB'), findsNWidgets(4));
    final faders = find.byType(GFFader);
    expect(faders, findsNWidgets(4));
    for (var i = 0; i < 4; i++) {
      expect(tester.widget<GFFader>(faders.at(i)).origin, 0.5, reason: '0 dB');
    }
    // Tops: a fader widget holds its label, so a shrunk one is shorter.
    final row = tester.getTopLeft(faders.first).dy;
    for (var i = 1; i < 4; i++) {
      expect(tester.getTopLeft(faders.at(i)).dy, row, reason: 'gain $i');
    }
    final meter = find.byType(GFVuMeter);
    expect(
      tester.getCenter(meter).dx,
      greaterThan(tester.getCenter(faders.at(3)).dx),
    );
    expect(tester.getTopLeft(meter).dy, row, reason: 'beside the faders');
    expect(tester.getSize(meter).height, 120, reason: 'as tall as a track');
    final flat = tester.getTopLeft(find.text('À plat'));
    expect(flat.dy, greaterThan(row));
  });

  testWidgets('eq: a fader drags its gain, a double tap brings back 0 dB', (
    tester,
  ) async {
    await pump(tester, 'eq', 1280);
    final low = find.byType(GFFader).first;
    // The cap sits mid-track at 0 dB; dragging up boosts.
    final cap = Offset(
      tester.getCenter(low).dx,
      tester.getTopLeft(low).dy + 60,
    );
    await tester.dragFrom(cap, const Offset(0, -40));
    await tester.pump();
    final p = plugin.descriptor.paramById('low_gain')!;
    final raw = plugin.getParameter(p.paramId) * (p.max - p.min) + p.min;
    expect(raw, greaterThan(3), reason: 'boosted');
    expect(find.text('0 dB'), findsNWidgets(3));

    await tester.tap(low);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(low);
    // Past the double-tap window; the meter never settles.
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('0 dB'), findsNWidgets(4));
  });

  testWidgets('eq: Flat brings every band back', (tester) async {
    await pump(tester, 'eq', 1280);
    await set(tester, 'low_gain', 6);
    await set(tester, 'lmid_freq', 1000);
    expect(find.text('0 dB'), findsNWidgets(3));
    await tester.tap(find.text('À plat'));
    await tester.pump();
    expect(find.text('0 dB'), findsNWidgets(4));
    final p = plugin.descriptor.paramById('lmid_freq')!;
    expect(
      plugin.getParameter(p.paramId),
      closeTo((500 - p.min) / (p.max - p.min), 1e-6),
    );
  });

  testWidgets('eq phone: the frequencies on their own tab', (tester) async {
    await pump(tester, 'eq', 390);
    expect(find.text('Largeur (Q)'), findsNothing);
    await tester.tap(find.text('Fréquences'));
    await tester.pump();
    expect(find.text('Largeur (Q)'), findsOneWidget);
    expect(find.text('Graves'), findsOneWidget, reason: 'one per tab');
    expect(tester.takeException(), isNull);
  });

  for (final name in _all) {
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
