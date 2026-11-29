// Riff's HD switch needs its guitar's pack (the FG460s for the folk, the
// FreePats nylon for the classical): switched on without it, the panel
// offers the download in a dialog, and closing it without downloading
// switches HD back off. With the pack installed, or on the electric,
// nothing is asked.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/widgets/rack/riff_hd_guard.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';
import 'package:provider/provider.dart';

/// The FG460s pack, as a loaded soundfont.
const _fg460s = '/data/soundfonts/Studio_FG460s_II_Pro_Guitar_Pack.sf2';

/// Guitar selector values, normalized: folk, classical.
const _folk = 0.5;
const _classical = 1.0;

void main() {
  late GFPluginDescriptor descriptor;
  late int hdId;
  late int guitarId;

  setUpAll(() {
    // Read from disk, not rootBundle: a second testWidgets would hang.
    descriptor = GFDescriptorLoader.parse(
      File('assets/plugins/riff.gfpd').readAsStringSync(),
    )!;
    int id(String name) =>
        descriptor.parameters.firstWhere((p) => p.id == name).paramId;
    hdId = id('hd');
    guitarId = id('guitar');
  });

  Future<(GFDescriptorPlugin, ValueNotifier<int>)> pump(
    WidgetTester tester,
    AudioEngine engine,
  ) async {
    final plugin = GFDescriptorPlugin(descriptor);
    final notifier = ValueNotifier<int>(0);
    await tester.pumpWidget(
      ChangeNotifierProvider<AudioEngine>.value(
        value: engine,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: RiffHdGuard(
              plugin: plugin,
              descriptor: descriptor,
              paramNotifier: notifier,
              child: const SizedBox(),
            ),
          ),
        ),
      ),
    );
    return (plugin, notifier);
  }

  /// Sets [guitar] and HD on, as the panel would, and lets the guard answer.
  Future<void> play(
    WidgetTester tester,
    GFDescriptorPlugin plugin,
    ValueNotifier<int> notifier,
    double guitar,
  ) async {
    plugin.setParameter(guitarId, guitar);
    plugin.setParameter(hdId, 1.0);
    notifier.value++;
    await tester.pumpAndSettle();
  }

  testWidgets('HD on without the pack offers it, and Not now switches HD off', (
    tester,
  ) async {
    final (plugin, notifier) = await pump(tester, AudioEngine());
    await play(tester, plugin, notifier, _folk);
    expect(find.textContaining('Yamaha FG460s guitar'), findsOneWidget);
    expect(find.text('Download'), findsOneWidget);
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(find.text('Download'), findsNothing);
    expect(plugin.getParameter(hdId), lessThan(0.5));
  });

  testWidgets('HD on with the pack installed asks nothing', (tester) async {
    final engine = AudioEngine()..loadedSoundfonts.add(_fg460s);
    final (plugin, notifier) = await pump(tester, engine);
    await play(tester, plugin, notifier, _folk);
    expect(find.byType(AlertDialog), findsNothing);
    expect(plugin.getParameter(hdId), greaterThan(0.5));
  });

  testWidgets('moving HD to the classical guitar asks for the nylon pack', (
    tester,
  ) async {
    final engine = AudioEngine()..loadedSoundfonts.add(_fg460s);
    final (plugin, notifier) = await pump(tester, engine);
    await play(tester, plugin, notifier, _folk);
    expect(find.byType(AlertDialog), findsNothing);
    plugin.setParameter(guitarId, _classical);
    notifier.value++;
    await tester.pumpAndSettle();
    expect(find.textContaining('Spanish classical guitar'), findsWidgets);
  });

  testWidgets('HD on the electric asks nothing', (tester) async {
    final (plugin, notifier) = await pump(tester, AudioEngine());
    await play(tester, plugin, notifier, 0.0);
    expect(find.byType(AlertDialog), findsNothing);
  });
}
