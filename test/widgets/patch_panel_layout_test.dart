// Tests for the jack layout of the back panels on narrow screens.
//
// An audio effect used to have four audio jacks in one row (L and R in and
// out; they are one stereo jack each way now). On a phone, once the lanes'
// gutter took its share of the width, that row no longer fitted and
// overflowed past the panel's edge. The jacks now wrap to a second line.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/models/gfpa_plugin_instance.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/patch_drag_controller.dart';
import 'package:grooveforge/services/rack_state.dart';
import 'package:grooveforge/services/transport_engine.dart';
import 'package:grooveforge/widgets/rack/patch_panel_list.dart';
import 'package:grooveforge/widgets/rack/rack_reorder.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';

void main() {
  setUpAll(() async {
    final yaml = await rootBundle.loadString('assets/plugins/reverb.gfpd');
    GFDescriptorLoader.loadAndRegister(yaml, replace: true);
  });

  testWidgets('an effect\'s audio jacks wrap instead of overflowing',
      (tester) async {
    final graph = AudioGraph();
    final rack = RackState(AudioEngine(), TransportEngine(), graph);
    rack.addPlugin(GFpaPluginInstance(
      id: 'rev',
      pluginId: 'com.grooveforge.reverb',
      midiChannel: 0,
      state: {},
    ));
    final scroll = ScrollController();
    final areaKey = GlobalKey();
    final reorder = RackReorderController(
      areaKey: areaKey,
      collapseWhileDragging: () => false,
    );
    // A phone in portrait, with a full gutter of lanes on the right.
    final lanes = ValueNotifier<int>(8);
    final focus = ValueNotifier<String?>(null);
    await tester.binding.setSurfaceSize(const Size(330, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<AudioGraph>.value(value: graph),
        ChangeNotifierProvider<RackState>.value(value: rack),
        ChangeNotifierProvider<PatchDragController>(
            create: (_) => PatchDragController()),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Material(
          child: RackReorderScope(
            controller: reorder,
            child: Stack(key: areaKey, children: [
              PatchPanelList(
                cableLanes: lanes,
                cableFocus: focus,
                plugins: rack.plugins,
                scrollController: scroll,
                reorder: reorder,
                backSlotKeys: {},
                jackKeys: {},
                onFlipToFront: () {},
              ),
            ]),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    try {
      // An overflow is reported as an exception by the test framework.
      expect(tester.takeException(), isNull);
      expect(find.text('AUDIO OUT'), findsOneWidget);
    } finally {
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpWidget(const SizedBox.shrink());
      rack.dispose();
      reorder.dispose();
      scroll.dispose();
      lanes.dispose();
      focus.dispose();
      await tester.pump();
    }
  });

  testWidgets('a folded effect fits a phone, its jacks on one line below its name',
      (tester) async {
    final graph = AudioGraph();
    final rack = RackState(AudioEngine(), TransportEngine(), graph);
    rack.addPlugin(GFpaPluginInstance(
      id: 'rev',
      pluginId: 'com.grooveforge.reverb',
      midiChannel: 0,
      state: {},
    ));
    rack.setCollapsed('rev', collapsed: true);
    final scroll = ScrollController();
    final areaKey = GlobalKey();
    final reorder = RackReorderController(
      areaKey: areaKey,
      collapseWhileDragging: () => false,
    );
    // A phone in portrait, with a full gutter of lanes on the right.
    final lanes = ValueNotifier<int>(8);
    final focus = ValueNotifier<String?>(null);
    await tester.binding.setSurfaceSize(const Size(330, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<AudioGraph>.value(value: graph),
        ChangeNotifierProvider<RackState>.value(value: rack),
        ChangeNotifierProvider<PatchDragController>(
            create: (_) => PatchDragController()),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Material(
          child: RackReorderScope(
            controller: reorder,
            child: Stack(key: areaKey, children: [
              PatchPanelList(
                cableLanes: lanes,
                cableFocus: focus,
                plugins: rack.plugins,
                scrollController: scroll,
                reorder: reorder,
                backSlotKeys: {},
                jackKeys: {},
                onFlipToFront: () {},
              ),
            ]),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    try {
      // An overflow is reported as an exception by the test framework.
      expect(tester.takeException(), isNull);
      // Short labels, and every jack in a single row under the header.
      expect(find.text('AUDIO OUT'), findsNothing);
      expect(find.text('AUDIO'), findsNWidgets(2));
      final rows = tester
          .widgetList<SizedBox>(find.byWidgetPredicate(
              (w) => w is SizedBox && w.key is GlobalKey && w.width == 18))
          .map((w) => tester.getCenter(find.byWidget(w)).dy)
          .toSet();
      expect(rows, hasLength(1));
    } finally {
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpWidget(const SizedBox.shrink());
      rack.dispose();
      reorder.dispose();
      scroll.dispose();
      lanes.dispose();
      focus.dispose();
      await tester.pump();
    }
  });
}
