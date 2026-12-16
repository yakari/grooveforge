// Tests for the dashed return path in the patch view.
//
// A keyboard cabled into a MIDI FX hears what comes out of it with nothing
// on the FX's MIDI OUT: the notes come back on their own. That return used
// to be invisible, so a keyboard into a harmonizer looked like it went
// nowhere. It is now drawn dashed, from the FX's MIDI OUT to the keyboard's
// MIDI IN; a tap on it explains it rather than selecting it, and a real
// cable on the FX's MIDI OUT replaces it.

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
import 'package:grooveforge/widgets/patch_cable_routing.dart';
import 'package:grooveforge/widgets/rack/patch_panel_list.dart';
import 'package:grooveforge/widgets/rack/rack_reorder.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';

void main() {
  setUpAll(() async {
    GFDescriptorLoader.registerBuiltinMidiNodes();
    final yaml = await rootBundle.loadString('assets/plugins/transposer.gfpd');
    GFPluginRegistry.instance
        .register(GFMidiDescriptorPlugin(GFDescriptorLoader.parse(yaml)!));
  });

  testWidgets('the return path is drawn dashed, and a tap explains it',
      (tester) async {
    final graph = AudioGraph();
    final rack = RackState(AudioEngine(), TransportEngine(), graph);
    rack.addPlugin(GrooveForgeKeyboardPlugin(
      id: 'kb',
      midiChannel: 1,
      soundfontPath: kMidiControllerOnlySoundfont,
    ));
    rack.addPlugin(GFpaPluginInstance(
        id: 'tr', pluginId: 'com.grooveforge.transposer', midiChannel: 0));
    graph.connect('kb', AudioPortId.midiOut, 'tr', AudioPortId.midiIn);

    final scroll = ScrollController();
    final areaKey = GlobalKey();
    final reorder = RackReorderController(
      areaKey: areaKey,
      collapseWhileDragging: () => false,
    );
    final lanes = ValueNotifier<int>(0);
    final focus = ValueNotifier<String?>(null);
    final overlay = GlobalKey<PatchCableOverlayState>();
    final jackKeys = <String, GlobalKey>{};
    await tester.binding.setSurfaceSize(const Size(1200, 1400));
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
        home: Scaffold(
          body: RackReorderScope(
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
                child: ListenableBuilder(
                  listenable: Listenable.merge([graph, rack]),
                  builder: (context, _) => PatchCableOverlay(
                    key: overlay,
                    graph: graph,
                    rack: rack,
                    jackKeys: jackKeys,
                    scrollController: scroll,
                    focusSlot: focus,
                    onLaneCount: (n) => lanes.value = n,
                    routeInLanes: true,
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    try {
      const returnId = 'return:tr>kb';
      final state = overlay.currentState!;
      final box = overlay.currentContext!.findRenderObject() as RenderBox;

      // The return path comes into the keyboard from its lane on the
      // right, just above the jacks, past the keyboard's MIDI OUT to its
      // MIDI IN: between those two jacks, it is the only line.
      final midiIn = tester.getCenter(find.byKey(jackKeys['kb:midiIn']!));
      final midiOut = tester.getCenter(find.byKey(jackKeys['kb:midiOut']!));
      final local = box.globalToLocal(
          Offset((midiIn.dx + midiOut.dx) / 2, midiIn.dy - cableRise(1)));
      expect(state.cableIdsAt(local), [returnId],
          reason: 'drawn from the FX back to the keyboard');

      state.handleTap(box.localToGlobal(local));
      await tester.pump();
      expect(state.selectedCableId, isNull,
          reason: 'nothing to select: no cable is plugged');
      expect(find.textContaining('goes back to GrooveForge Keyboard'),
          findsOneWidget);

      // A cable on the FX's MIDI OUT replaces the dashed return.
      graph.connect('tr', AudioPortId.midiOut, 'kb', AudioPortId.midiIn);
      await tester.pumpAndSettle();
      expect(state.cableIdsAt(local), isNot(contains(returnId)));
    } finally {
      await tester.pump(const Duration(seconds: 6));
      await tester.pumpWidget(const SizedBox.shrink());
      rack.dispose();
      reorder.dispose();
      scroll.dispose();
      focus.dispose();
      lanes.dispose();
    }
  });
}
