// Regression test for issue #32: with the cables routed in lanes, a
// keyboard into a Velocity Curve whose AUDIO OUT L fed a reverb made the
// whole rack flicker.
//
// The lane count sizes the gutter, the gutter sizes the panels, and on a
// narrow panel a module's AUDIO OUT wraps below its MIDI OUT. At the right
// width, two lanes narrowed the panel until one lane was enough, and one
// lane widened it until two were needed again: the rack was laid out anew
// on every frame. The Velocity Curve has lost its audio jacks since (a MIDI
// FX makes no sound), so a second keyboard, whose outputs wrap the same
// way, stands in for it. The test sweeps the widths around that wrap and
// checks the lane count settles at every one of them.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:grooveforge/constants/soundfont_sentinels.dart';
import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/models/audio_port_id.dart';
import 'package:grooveforge/models/gfpa_plugin_instance.dart';
import 'package:grooveforge/models/grooveforge_keyboard_plugin.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/patch_drag_controller.dart';
import 'package:grooveforge/services/rack_state.dart';
import 'package:grooveforge/services/transport_engine.dart';
import 'package:grooveforge/widgets/patch_cable_overlay.dart';
import 'package:grooveforge/widgets/rack/patch_panel_list.dart';
import 'package:grooveforge/widgets/rack/rack_reorder.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';

void main() {
  setUpAll(() async {
    final yaml = await rootBundle.loadString('assets/plugins/reverb.gfpd');
    GFDescriptorLoader.loadAndRegister(yaml, replace: true);
  });

  testWidgets("the lanes settle where a panel's jacks wrap (issue #32)",
      (tester) async {
    final graph = AudioGraph();
    final rack = RackState(AudioEngine(), TransportEngine(), graph);
    rack.addPlugin(GrooveForgeKeyboardPlugin(
      id: 'kbd',
      midiChannel: 1,
      soundfontPath: kMidiControllerOnlySoundfont,
    ));
    rack.addPlugin(GrooveForgeKeyboardPlugin(
      id: 'kbd2',
      midiChannel: 2,
      soundfontPath: kMidiControllerOnlySoundfont,
    ));
    rack.addPlugin(GFpaPluginInstance(
      id: 'rev',
      pluginId: 'com.grooveforge.reverb',
      midiChannel: 0,
      state: {},
    ));
    graph.connect('kbd', AudioPortId.midiOut, 'kbd2', AudioPortId.midiIn);
    graph.connect('kbd2', AudioPortId.audioOut, 'rev', AudioPortId.audioIn);

    final scroll = ScrollController();
    final areaKey = GlobalKey();
    final reorder = RackReorderController(
      areaKey: areaKey,
      collapseWhileDragging: () => false,
    );
    final lanes = ValueNotifier<int>(0);
    final focus = ValueNotifier<String?>(null);
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final jackKeys = <String, GlobalKey>{};
    // Stands in for whatever repaints the cables in the app (a scroll, a
    // module moved): each repaint routes the cables again on the current
    // layout, which is what lets the lane count chase its own gutter.
    final repaint = _Repaint();

    Widget app() => MultiProvider(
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
                    jackKeys: jackKeys,
                    onFlipToFront: () {},
                  ),
                  Positioned.fill(
                    child: PatchCableOverlay(
                      graph: graph,
                      rack: rack,
                      jackKeys: jackKeys,
                      scrollController: scroll,
                      focusSlot: focus,
                      moduleDrag: repaint,
                      onLaneCount: (n) => lanes.value = n,
                      routeInLanes: true,
                    ),
                  ),
                ]),
              ),
            ),
          ),
        );

    // A pixel at a time across the width where the second keyboard's AUDIO
    // OUT wraps below its MIDI OUT: the flicker only shows at the few
    // widths where that wrap sits inside the gutter's swing. With the
    // test font (Ahem, every glyph a square) it lands near 495 px; on a
    // phone it is nearer 370 dp.
    for (var width = 480.0; width <= 520; width += 1) {
      await tester.binding.setSurfaceSize(Size(width, 1400));
      await tester.pumpWidget(app());
      for (var i = 0; i < 6; i++) {
        repaint.ping();
        await tester.pump();
      }
      var changes = 0;
      void count() => changes++;
      lanes.addListener(count);
      for (var i = 0; i < 6; i++) {
        repaint.ping();
        await tester.pump();
      }
      lanes.removeListener(count);
      expect(changes, 0,
          reason: 'at $width px the lane count must settle, not flip-flop');
      expect(lanes.value, greaterThan(0));
    }

    await tester.pump(const Duration(seconds: 2));
    await tester.pumpWidget(const SizedBox.shrink());
    rack.dispose();
    reorder.dispose();
    scroll.dispose();
    focus.dispose();
    lanes.dispose();
    repaint.dispose();
  });
}

/// A repaint request the test fires by hand.
class _Repaint extends ChangeNotifier {
  /// Asks the cable painter to paint again.
  void ping() => notifyListeners();
}
