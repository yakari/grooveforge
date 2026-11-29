// Riff's HD switch needs the FG460s pack: switched on without it, the panel
// offers the download in a dialog, and closing it without downloading
// switches HD back off. With the pack installed, nothing is asked.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/widgets/rack/riff_hd_guard.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';
import 'package:provider/provider.dart';

void main() {
  late GFPluginDescriptor descriptor;
  late int hdId;

  setUpAll(() {
    // Read from disk, not rootBundle: see the rootBundle note in the
    // project memory (a second testWidgets would hang).
    descriptor =
        GFDescriptorLoader.parse(
          File('assets/plugins/riff.gfpd').readAsStringSync(),
        )!;
    hdId = descriptor.parameters.firstWhere((p) => p.id == 'hd').paramId;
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

  testWidgets('HD on without the pack offers it, and Not now switches HD off', (
    tester,
  ) async {
    final (plugin, notifier) = await pump(tester, AudioEngine());
    plugin.setParameter(hdId, 1.0);
    notifier.value++;
    await tester.pumpAndSettle();
    expect(find.textContaining('Yamaha FG460s guitar'), findsOneWidget);
    expect(find.text('Download'), findsOneWidget);
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(find.text('Download'), findsNothing);
    expect(plugin.getParameter(hdId), lessThan(0.5));
  });

  testWidgets('HD on with the pack installed asks nothing', (tester) async {
    final engine = AudioEngine();
    engine.loadedSoundfonts.add(
      '/data/soundfonts/Studio_FG460s_II_Pro_Guitar_Pack.sf2',
    );
    final (plugin, notifier) = await pump(tester, engine);
    plugin.setParameter(hdId, 1.0);
    notifier.value++;
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(plugin.getParameter(hdId), greaterThan(0.5));
  });
}
