// The MIDI controller card at the end of every `.gfpd` module's panel, as
// the rack adds it (GFDescriptorPluginUI.extraCards ← slotCcCard).
//
// What is pinned down:
//
//   1. **Every module with CC parameters gets the card**, at every width,
//      without overflowing; a module with none gets no empty card.
//   2. **The card keeps its heading** beside a single untitled card.
//   3. **Learn binds the next CC to this slot.**
//   4. **The slot header drops its CC button** for these modules only.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';
import 'package:provider/provider.dart';

import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/cc_mapping_service.dart';
import 'package:grooveforge/services/cc_param_registry.dart';
import 'package:grooveforge/services/rack_state.dart';
import 'package:grooveforge/services/transport_engine.dart';
import 'package:grooveforge/widgets/rack/gfpa_label.dart';
import 'package:grooveforge/widgets/rack/gfpa_param_readout.dart';
import 'package:grooveforge/widgets/rack/slot_cc_bindings.dart';

/// Every module described by a `.gfpd` file, by file name.
const _files = [
  'amp', 'arpeggiator', 'audio_harmonizer', 'autotune', 'chord_expand',
  'chorus', 'compressor', 'delay', 'eq', 'gate', 'harmonizer', 'microtone',
  'reverb', 'riff', 'transposer', 'velocity_curve', 'wah',
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Loaded once: rootBundle reads hang the second test in a file.
  final descriptors = <String, GFPluginDescriptor>{};
  setUpAll(() async {
    for (final name in _files) {
      descriptors[name] = GFDescriptorLoader.parse(
        await rootBundle.loadString('assets/plugins/$name.gfpd'),
      )!;
    }
  });

  /// [name]'s panel at [width] with its MIDI controller card, in English,
  /// inside the providers the card reads. Runs [body], then tears the rack
  /// down inside the test (its MIDI FX ticker would outlive a tear-down).
  Future<void> withPanel(
    WidgetTester tester,
    String name,
    double width, {
    CcMappingService? cc,
    bool compact = false,
    Future<void> Function()? body,
  }) async {
    final descriptor = descriptors[name]!;
    final GFAbstractDescriptorPlugin plugin =
        descriptor.type == GFPluginType.midiFx
            ? GFMidiDescriptorPlugin(descriptor)
            : GFDescriptorPlugin(descriptor);
    final rack = RackState(AudioEngine(), TransportEngine(), AudioGraph());
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = Size(width, 2400);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<RackState>.value(value: rack),
          Provider<CcMappingService>.value(value: cc ?? CcMappingService()),
        ],
        child: MaterialApp(
          builder: (context, child) => GFCompact(compact: compact, child: child!),
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Builder(builder: (context) {
                  final l10n = AppLocalizations.of(context)!;
                  final card = slotCcCard(
                    slotId: 'fx',
                    registryId: descriptor.id,
                    slotName: name,
                    title: l10n.ccCardTitle,
                    caption: l10n.ccCardCaption,
                  );
                  return GFDescriptorPluginUI(
                    plugin: plugin,
                    paramNotifier: ValueNotifier(0),
                    valueFormatter: (p, raw) => gfpaParamReadout(l10n, p, raw),
                    labelResolver: gfpaLabelResolver(l10n, descriptor.id),
                    languageCode: gfpaLanguageCode(l10n),
                    extraCards: [if (card != null) card],
                  );
                }),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    try {
      await body?.call();
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      rack.dispose();
      await tester.pump();
    }
  }

  /// Lets a tap's animations run; not pumpAndSettle, which a panel with a
  /// live VU meter never satisfies.
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// Opens the fine-tuning panel when the card sits under it.
  Future<void> openFineTuning(WidgetTester tester) async {
    final bar = find.text('Fine tuning');
    if (bar.evaluate().isEmpty) return;
    await tester.tap(bar);
    await settle(tester);
  }

  for (final width in [1280.0, 900.0, 390.0]) {
    for (final name in _files) {
      testWidgets('$name: the card at $width px', (tester) async {
        await withPanel(tester, name, width, body: () async {
          expect(tester.takeException(), isNull);
          final params =
              CcParamRegistry.forPluginId(descriptors[name]!.id) ?? const [];
          if (params.isEmpty) {
            expect(find.byType(SlotCcBindings), findsNothing);
            return;
          }
          if (width < 600) {
            await tester.ensureVisible(find.text('MIDI controller'));
            await tester.tap(find.text('MIDI controller'));
            await settle(tester);
          } else {
            await openFineTuning(tester);
          }
          expect(tester.takeException(), isNull);
          expect(find.byType(SlotCcBindings), findsOneWidget);
          expect(find.text('Learn'), findsNWidgets(params.length));
        });
      });
    }
  }

  // Compact display mode: every module still lays out at a phone, an
  // unfolded Fold and a desktop width; the MIDI controller card is gone (the
  // slot header's CC button opens the list), and no explanation is printed
  // in full, only its "?" button.
  for (final width in [1280.0, 700.0, 360.0]) {
    for (final name in _files) {
      testWidgets('$name: compact at $width px', (tester) async {
        await withPanel(tester, name, width, compact: true, body: () async {
          expect(tester.takeException(), isNull);
          await openFineTuning(tester);
          expect(tester.takeException(), isNull);
          expect(find.byType(SlotCcBindings), findsNothing);
          expect(find.text('MIDI controller'), findsNothing);
          for (final help in tester.widgetList<GFHelpText>(
            find.byType(GFHelpText),
          )) {
            expect(find.text(help.text), findsNothing,
                reason: 'the sentence is behind its "?"');
          }
        });
      });
    }
  }

  testWidgets('compact: a "?" opens its explanation in a dialog', (
    tester,
  ) async {
    // The Amp explains its mode under the selector.
    await withPanel(tester, 'amp', 1280, compact: true, body: () async {
      final button = find.byType(GFHelpButton).first;
      final text = tester.widget<GFHelpButton>(button).text!;
      await tester.ensureVisible(button);
      await tester.tap(button);
      await settle(tester);
      expect(find.text(text), findsOneWidget);
      await tester.tap(find.text('OK'));
      await settle(tester);
      expect(find.text(text), findsNothing);
    });
  });

  testWidgets('beside a single untitled card, the card keeps its heading', (
    tester,
  ) async {
    await withPanel(tester, 'gate', 1280, body: () async {
      expect(find.text('MIDI CONTROLLER'), findsOneWidget);
      expect(find.text('Fine tuning'), findsNothing, reason: 'it fits beside');
    });
  });

  testWidgets('Learn binds the next CC to this slot', (tester) async {
    final cc = CcMappingService();
    await withPanel(tester, 'reverb', 1280, cc: cc, body: () async {
      await openFineTuning(tester);
      await tester.tap(find.text('Learn').first);
      await tester.pump();
      cc.updateLastEvent('CC', 0, 30, 127);
      await settle(tester);
      final target = cc.mappingsNotifier.value.single.target as SlotParamTarget;
      expect(target.slotId, 'fx');
      expect(target.paramKey, 'bypass');
      expect(find.text('CC 30'), findsOneWidget);
    });
  });

  test('the header keeps its CC button only where the panel has no card', () {
    expect(panelHasCcCard('com.grooveforge.reverb'), isTrue);
    expect(panelHasCcCard('_drum_generator'), isTrue);
    expect(panelHasCcCard('com.grooveforge.xen'), isTrue);
    expect(panelHasCcCard('com.grooveforge.vocoder'), isTrue);
    expect(panelHasCcCard('com.grooveforge.theremin'), isTrue);
    expect(panelHasCcCard('com.grooveforge.stylophone'), isTrue);
    expect(panelHasCcCard('_gf_keyboard'), isFalse);
  });
}
