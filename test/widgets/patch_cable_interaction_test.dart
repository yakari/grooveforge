// Tests for working with cables in the patch view: routed in lanes beside
// the panels, selected by a tap anywhere on them, focused by module, and
// unplugged by holding either jack they go into, added from the + beside a
// jack, and moved from the pill.
//
// Driven through the real back panels, cable overlay, AudioGraph and
// RackState. The rack screen hands taps to the overlay (handleTap), so the
// tests do the same.

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:grooveforge/constants/soundfont_sentinels.dart';
import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/models/audio_port_id.dart';
import 'package:grooveforge/models/bass_generator_plugin_instance.dart';
import 'package:grooveforge/models/drum_generator_plugin_instance.dart';
import 'package:grooveforge/models/grooveforge_keyboard_plugin.dart';
import 'package:grooveforge/models/plugin_instance.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/patch_drag_controller.dart';
import 'package:grooveforge/services/rack_state.dart';
import 'package:grooveforge/services/transport_engine.dart';
import 'package:grooveforge/widgets/patch_cable_edits.dart';
import 'package:grooveforge/widgets/patch_cable_end_picker.dart';
import 'package:grooveforge/widgets/patch_cable_overlay.dart';
import 'package:grooveforge/widgets/patch_cable_routing.dart';
import 'package:grooveforge/widgets/rack/patch_panel_list.dart';
import 'package:grooveforge/widgets/rack/rack_reorder.dart';
import 'package:grooveforge/widgets/rack/slot_back_panel_widget.dart';

/// Everything a test touches.
class PatchHarness {
  PatchHarness(this.graph, this.rack, this.drag, this.overlay, this.focus,
      this.lanes);

  final AudioGraph graph;
  final RackState rack;
  final PatchDragController drag;
  final GlobalKey<PatchCableOverlayState> overlay;
  final ValueNotifier<String?> focus;
  final ValueNotifier<int> lanes;

  PatchCableOverlayState get overlayState => overlay.currentState!;
}

/// Three MIDI-only keyboards; slot-0's MIDI OUT feeds slot-1 and slot-2.
/// The cables hang from jack to jack unless [inLanes], the preference.
Future<void> withPatch(
  WidgetTester tester,
  Future<void> Function(PatchHarness patch) body, {
  bool inLanes = true,
  VoidCallback? onFlipToFront,
  List<PluginInstance> extra = const [],
}) async {
  final graph = AudioGraph();
  final rack = RackState(AudioEngine(), TransportEngine(), graph);
  for (var i = 0; i < 3; i++) {
    rack.addPlugin(GrooveForgeKeyboardPlugin(
      id: 'slot-$i',
      midiChannel: i + 1,
      soundfontPath: kMidiControllerOnlySoundfont,
    ));
  }
  graph.connect('slot-0', AudioPortId.midiOut, 'slot-1', AudioPortId.midiIn);
  graph.connect('slot-0', AudioPortId.midiOut, 'slot-2', AudioPortId.midiIn);
  extra.forEach(rack.addPlugin);

  final drag = PatchDragController();
  final overlay = GlobalKey<PatchCableOverlayState>();
  final focus = ValueNotifier<String?>(null);
  final lanes = ValueNotifier<int>(0);
  final scroll = ScrollController();
  final areaKey = GlobalKey();
  final reorder = RackReorderController(
    areaKey: areaKey,
    collapseWhileDragging: () => false,
  );
  final jackKeys = <String, GlobalKey>{};
  final panelKeys = <String, GlobalKey>{};

  await tester.binding.setSurfaceSize(const Size(1600, 1400));
  addTearDown(() => tester.binding.setSurfaceSize(null));

  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider<AudioGraph>.value(value: graph),
      ChangeNotifierProvider<RackState>.value(value: rack),
      ChangeNotifierProvider<PatchDragController>.value(value: drag),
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
              backSlotKeys: panelKeys,
              jackKeys: jackKeys,
              onFlipToFront: onFlipToFront ?? () {},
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
                  routeInLanes: inLanes,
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
    await body(PatchHarness(graph, rack, drag, overlay, focus, lanes));
  } finally {
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpWidget(const SizedBox.shrink());
    rack.dispose();
    reorder.dispose();
    scroll.dispose();
    focus.dispose();
    lanes.dispose();
    await tester.pump();
  }
}

/// A point on screen on the vertical run of the cable into [slotId]'s MIDI
/// IN: in its lane, halfway down.
Offset _onCableInto(WidgetTester tester, PatchHarness patch, String slotId) {
  final box = patch.overlay.currentContext!.findRenderObject() as RenderBox;
  final width = box.size.width;
  final id = patch.graph.connections
      .singleWhere((c) => c.toSlotId == slotId)
      .id;
  for (var lane = 0; lane < patch.lanes.value; lane++) {
    final x = cableLaneX(lane, patch.lanes.value, width);
    final top = tester.getCenter(_jack('slot-0', AudioPortId.midiOut)).dy;
    final bottom = tester.getCenter(_jack(slotId, AudioPortId.midiIn)).dy;
    final probe = box.localToGlobal(Offset(x, (top + bottom) / 2));
    final local = box.globalToLocal(probe);
    if (patch.overlayState.cableIdsAt(local).contains(id)) return probe;
  }
  fail('no lane found for the cable into $slotId');
}

Finder _jack(String slotId, AudioPortId port) => find.byWidgetPredicate((w) =>
    w is SizedBox &&
    w.key is GlobalKey &&
    w.width == w.height &&
    (w.width == 24 || w.width == 18) &&
    _jackKeyMatches(w.key! as GlobalKey, slotId, port));

final _jackKeyIndex = <GlobalKey, String>{};
bool _jackKeyMatches(GlobalKey key, String slotId, AudioPortId port) =>
    _jackKeyIndex[key] == '$slotId:${port.name}';

void main() {
  /// Lets the jack finder map keys back to their jack.
  void indexJacks(WidgetTester tester) {
    final panels = tester
        .widgetList<SlotBackPanelWidget>(find.byType(SlotBackPanelWidget));
    for (final panel in panels) {
      panel.jackKeys.forEach((id, key) => _jackKeyIndex[key] = id);
    }
  }

  testWidgets('the Drum and Bass Generators show a MIDI OUT to cable',
      (tester) async {
    await withPatch(tester, (patch) async {
      // Drawn on the back, not only listed: the bass once had a text there.
      for (final id in ['bass', 'drums']) {
        expect(find.byKey(ValueKey('jack_${id}_midiOut')), findsOneWidget,
            reason: id);
      }
      expect(find.byKey(const ValueKey('jack_bass_midiIn')), findsNothing);
    }, extra: [
      BassGeneratorPluginInstance(id: 'bass'),
      DrumGeneratorPluginInstance(id: 'drums'),
    ]);
  });

  testWidgets('the cables run in lanes beside the panels', (tester) async {
    await withPatch(tester, (patch) async {
      // Two cables leave one output side by side: two lanes, and a gutter.
      expect(patch.lanes.value, 2);
      final panelRight = tester
          .getTopRight(find.byType(SlotBackPanelWidget).first)
          .dx;
      expect(panelRight, lessThanOrEqualTo(1600 - cableGutterWidth(2) + 0.5),
          reason: 'the panels leave the gutter free for the lanes');
    });
  });

  testWidgets('by default the cables hang, and the panels keep their width',
      (tester) async {
    await withPatch(inLanes: false, tester, (patch) async {
      indexJacks(tester);
      expect(patch.lanes.value, 0);
      final panelRight = tester
          .getTopRight(find.byType(SlotBackPanelWidget).first)
          .dx;
      expect(panelRight, greaterThan(1600 - 1));

      // A hanging cable is selected by a tap on its curve too: halfway
      // along, where it sags lowest between its two jacks.
      final from = tester.getCenter(_jack('slot-0', AudioPortId.midiOut));
      final to = tester.getCenter(_jack('slot-1', AudioPortId.midiIn));
      final box = patch.overlay.currentContext!.findRenderObject() as RenderBox;
      final local = box.globalToLocal((from + to) / 2);
      final sag = cableSag(from, to);
      final point = box.localToGlobal(local + Offset(0, sag * 0.75));
      patch.overlayState.handleTap(point);
      await tester.pump();
      final target =
          patch.graph.connections.singleWhere((c) => c.toSlotId == 'slot-1');
      expect(patch.overlayState.cableIdsAt(box.globalToLocal(point)),
          contains(target.id));
    });
  });

  testWidgets('a tap anywhere on a cable selects it, and its pill unplugs it',
      (tester) async {
    await withPatch(tester, (patch) async {
      indexJacks(tester);
      final target = patch.graph.connections
          .singleWhere((c) => c.toSlotId == 'slot-2');
      final point = _onCableInto(tester, patch, 'slot-2');

      patch.overlayState.handleTap(point);
      await tester.pump();
      expect(patch.overlayState.selectedCableId, isNotNull);
      // Where the two cables share a stretch, tapping again steps to the
      // other one; keep tapping until the far cable is selected.
      for (var i = 0;
          i < 2 && patch.overlayState.selectedCableId != target.id;
          i++) {
        patch.overlayState.handleTap(point);
        await tester.pump();
      }
      expect(patch.overlayState.selectedCableId, target.id);

      // The pill names the cable and disconnects it.
      expect(find.textContaining('MIDI OUT'), findsWidgets);
      await tester.tap(find.byIcon(Icons.link_off));
      await tester.pumpAndSettle();
      expect(patch.graph.connections.map((c) => c.toSlotId), ['slot-1']);
      expect(patch.overlayState.selectedCableId, isNull);
    });
  });

  testWidgets('a tap away from the cables clears the selection',
      (tester) async {
    await withPatch(tester, (patch) async {
      indexJacks(tester);
      patch.overlayState.handleTap(_onCableInto(tester, patch, 'slot-2'));
      await tester.pump();
      expect(patch.overlayState.selectedCableId, isNotNull);

      patch.overlayState.handleTap(const Offset(800, 1350));
      await tester.pump();
      expect(patch.overlayState.selectedCableId, isNull);
    });
  });

  testWidgets('a tap on a module name puts its cables in focus',
      (tester) async {
    await withPatch(tester, (patch) async {
      // Each keyboard is called "GrooveForge Keyboard" on its back panel,
      // as on its front.
      final names = find.text('GrooveForge Keyboard');
      await tester.tap(names.at(1));
      await tester.pump();
      expect(patch.focus.value, 'slot-1');
      expect(find.byIcon(Icons.visibility), findsOneWidget);

      await tester.tap(names.at(1));
      await tester.pump();
      expect(patch.focus.value, isNull, reason: 'a second tap releases it');
    });
  });

  testWidgets('each back header has a button back to the front',
      (tester) async {
    var flips = 0;
    await withPatch(tester, onFlipToFront: () => flips++, (patch) async {
      final buttons = find.byIcon(Icons.view_agenda_outlined);
      expect(buttons, findsNWidgets(3));
      await tester.tap(buttons.first);
      expect(flips, 1);
    });
  });

  testWidgets('the × on a back header removes the module, after asking',
      (tester) async {
    await withPatch(tester, (patch) async {
      final close = find.byIcon(Icons.close);
      expect(close, findsNWidgets(3));
      await tester.tap(close.at(1));
      await tester.pumpAndSettle();
      expect(find.text('Remove'), findsOneWidget, reason: 'it asks first');
      await tester.tap(find.text('Remove'));
      await tester.pumpAndSettle();
      expect(patch.rack.plugins.map((p) => p.id), ['slot-0', 'slot-2']);
    });
  });

  testWidgets('folded on one line, the buttons stay at the end of it',
      (tester) async {
    await withPatch(tester, (patch) async {
      patch.rack.setCollapsed('slot-1', collapsed: true);
      await tester.pumpAndSettle();
      final panel = find.byWidgetPredicate(
          (w) => w is SlotBackPanelWidget && w.plugin.id == 'slot-1');
      Rect inPanel(IconData icon) => tester.getRect(
          find.descendant(of: panel, matching: find.byIcon(icon)));
      // The keyboard's last jack, folded: its audio output.
      final lastJack = tester.getRect(
          find.descendant(of: panel, matching: find.text('AUDIO')).last);
      final flip = inPanel(Icons.view_agenda_outlined);
      final close = inPanel(Icons.close);
      expect(close.left, greaterThan(flip.left), reason: '× comes last');
      expect(flip.left, greaterThan(lastJack.right),
          reason: 'after the jacks');
      // Only the band's padding and the button's own margin after it.
      expect(tester.getRect(panel).right - close.right, lessThan(32),
          reason: 'at the end of the line');
    });
  });

  testWidgets('a tap on the handle folds the back panel, cables and all',
      (tester) async {
    await withPatch(tester, (patch) async {
      indexJacks(tester);
      Finder panel(String id) => find.byWidgetPredicate(
          (w) => w is SlotBackPanelWidget && w.plugin.id == id);
      Finder handle(String id) => find.byWidgetPredicate(
          (w) => w is RackReorderHandle && w.slotId == id);
      final fullHeight = tester.getSize(panel('slot-1')).height;

      await tester.tap(handle('slot-1'));
      await tester.pumpAndSettle();

      // One fold for both views: the front panel reads the same flag.
      expect(patch.rack.isCollapsed('slot-1'), isTrue);
      expect(tester.getSize(panel('slot-1')).height, lessThan(fullHeight / 2));
      expect(tester.widget<RackReorderHandle>(handle('slot-1')).folded,
          isTrue);

      // Its jack is still there, smaller, and its cable still plugged in
      // and still selectable by a tap.
      expect(tester.getSize(_jack('slot-1', AudioPortId.midiIn)),
          const Size(18, 18));
      patch.overlayState.handleTap(_onCableInto(tester, patch, 'slot-1'));
      await tester.pump();
      expect(patch.overlayState.selectedCableId, isNotNull);

      await tester.tap(handle('slot-1'));
      await tester.pumpAndSettle();
      expect(patch.rack.isCollapsed('slot-1'), isFalse);
      expect(tester.getSize(panel('slot-1')).height, fullHeight);
    });
  });

  testWidgets('holding an input pulls its cable out onto the finger',
      (tester) async {
    await withPatch(tester, (patch) async {
      indexJacks(tester);
      final input = _jack('slot-1', AudioPortId.midiIn);
      final gesture = await tester.startGesture(tester.getCenter(input));
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));

      // The cable is out of the jack, and its free end is in hand, coming
      // from the same output.
      expect(patch.graph.connections.map((c) => c.toSlotId), ['slot-2']);
      expect(patch.drag.isDragging, isTrue);
      expect(patch.drag.anchorSlotId, 'slot-0');
      expect(patch.drag.anchorPort, AudioPortId.midiOut);

      await gesture.up();
      await tester.pump();
    });
  });

  testWidgets('holding an empty input pulls a new cable out of it',
      (tester) async {
    await withPatch(tester, (patch) async {
      indexJacks(tester);
      final input = _jack('slot-0', AudioPortId.midiIn);
      final gesture = await tester.startGesture(tester.getCenter(input));
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));

      // The cable hangs from the input: only an output can take its end.
      expect(patch.drag.anchorSlotId, 'slot-0');
      expect(patch.drag.anchorPort, AudioPortId.midiIn);
      expect(patch.drag.accepts(AudioPortId.midiOut), isTrue);
      expect(patch.drag.accepts(AudioPortId.midiIn), isFalse);
      expect(patch.graph.connections, hasLength(2));

      // Its end would go to slot-2's MIDI OUT: a cable from slot-2 into
      // slot-0. slot-0 already feeds slot-2, so that is a loop, refused.
      final ends = patch.drag.endsWith('slot-2', AudioPortId.midiOut);
      expect(ends.fromSlotId, 'slot-2');
      expect(ends.toSlotId, 'slot-0');
      expect(_plug(patch, ends), isA<PatchCycleRefusal>());
      expect(patch.graph.connections, hasLength(2));

      await gesture.up();
      await tester.pump();
    });
  });

  testWidgets('a cable in hand dims every jack it cannot go into',
      (tester) async {
    await withPatch(tester, (patch) async {
      indexJacks(tester);
      double opacityOf(String slotId, AudioPortId port) => tester
          .widget<Opacity>(find
              .ancestor(of: _jack(slotId, port), matching: find.byType(Opacity))
              .first)
          .opacity;

      final gesture = await tester
          .startGesture(tester.getCenter(_jack('slot-0', AudioPortId.midiIn)));
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      expect(patch.drag.anchorPort, AudioPortId.midiIn);

      // An input never takes an input, nor a MIDI cable an audio jack.
      expect(opacityOf('slot-1', AudioPortId.midiIn), lessThan(1));
      expect(opacityOf('slot-1', AudioPortId.audioOut), lessThan(1));
      // The outputs it can go to stay lit, and so does the jack holding it.
      expect(opacityOf('slot-1', AudioPortId.midiOut), 1);
      expect(opacityOf('slot-0', AudioPortId.midiIn), 1);

      await gesture.up();
      await tester.pump();
    });
  });

  testWidgets('holding an output pulls its last cable out, still in the input',
      (tester) async {
    await withPatch(tester, (patch) async {
      indexJacks(tester);
      final output = _jack('slot-0', AudioPortId.midiOut);
      final gesture = await tester.startGesture(tester.getCenter(output));
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));

      // The last cable patched (into slot-2) comes out of the output and
      // now hangs from slot-2's input; the first one stays.
      expect(patch.graph.connections.map((c) => c.toSlotId), ['slot-1']);
      expect(patch.drag.anchorSlotId, 'slot-2');
      expect(patch.drag.anchorPort, AudioPortId.midiIn);

      await gesture.up();
      await tester.pump();
    });
  });

  testWidgets('holding the + beside a cabled output pulls out one more cable',
      (tester) async {
    await withPatch(tester, (patch) async {
      indexJacks(tester);
      final plus = find.byKey(const ValueKey('plus_slot-0_midiOut'));
      final gesture = await tester.startGesture(tester.getCenter(plus));
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));

      // Both cables stay in; a new one hangs from the output.
      expect(patch.graph.connections, hasLength(2));
      expect(patch.drag.anchorSlotId, 'slot-0');
      expect(patch.drag.anchorPort, AudioPortId.midiOut);

      await gesture.up();
      await tester.pump();
    });
  });

  testWidgets('a free jack keeps the room of its + without showing it',
      (tester) async {
    await withPatch(tester, (patch) async {
      indexJacks(tester);
      // slot-0's MIDI IN has no cable: nothing to add to, nothing drawn,
      // but the same width as a cabled jack's, so no jack moves when the
      // first cable goes in.
      final free = find.byKey(const ValueKey('plus_slot-0_midiIn'));
      final cabled = find.byKey(const ValueKey('plus_slot-0_midiOut'));
      expect(tester.getSize(free), tester.getSize(cabled));
      expect(
        find.descendant(of: free, matching: find.byIcon(Icons.add)),
        findsNothing,
      );
    });
  });

  testWidgets('Shift + click on a cabled jack pulls out one more cable, '
      'with no hold', (tester) async {
    await withPatch(tester, (patch) async {
      indexJacks(tester);
      final input = _jack('slot-1', AudioPortId.midiIn);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      final gesture = await tester.startGesture(tester.getCenter(input));
      await tester.pump();

      // At once: the cable into slot-1 stays; a new one hangs from its input.
      expect(patch.drag.isDragging, isTrue);
      expect(patch.graph.connections, hasLength(2));
      expect(patch.drag.anchorSlotId, 'slot-1');
      expect(patch.drag.anchorPort, AudioPortId.midiIn);

      await gesture.up();
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
    });
  });

  testWidgets('a double tap held on a folded jack pulls out one more cable',
      (tester) async {
    await withPatch(tester, (patch) async {
      // Folded: no "+" under the jack, the double tap is the way.
      patch.rack.setCollapsed('slot-0', collapsed: true);
      await tester.pumpAndSettle();
      indexJacks(tester);
      final output = tester.getCenter(_jack('slot-0', AudioPortId.midiOut));

      await tester.tapAt(output);
      await tester.pump(const Duration(milliseconds: 100));
      final gesture = await tester.startGesture(output);
      await tester.pump();

      expect(patch.drag.isDragging, isTrue);
      expect(patch.drag.anchorSlotId, 'slot-0');
      expect(patch.drag.anchorPort, AudioPortId.midiOut);
      expect(patch.graph.connections, hasLength(2),
          reason: 'nothing unplugged');

      // The rack does not scroll away under the finger as it moves off.
      await gesture.moveBy(const Offset(0, 120));
      await tester.pump();
      expect(patch.drag.isDragging, isTrue);

      await gesture.up();
      await tester.pump();
    });
  });

  testWidgets('the pill moves the start of a cable to the jack picked',
      (tester) async {
    await withPatch(tester, (patch) async {
      indexJacks(tester);
      patch.overlayState.handleTap(_onCableInto(tester, patch, 'slot-1'));
      await tester.pump();

      // The start of the cable, "… · MIDI OUT", is a button of its own.
      await tester.tap(find.byTooltip('Plug this end into another jack').first);
      await tester.pumpAndSettle();
      expect(find.text('Take the signal from'), findsOneWidget);
      expect(find.textContaining('plugged here'), findsOneWidget);

      // slot-2 is the only other module with a MIDI OUT for slot-1.
      final free = find.byWidgetPredicate((w) => w is ListTile && w.enabled);
      expect(free, findsOneWidget);
      await tester.tap(free);
      await tester.pumpAndSettle();

      expect(patch.graph.connections.map((c) => c.id), unorderedEquals([
        'slot-2:midiOut>slot-1:midiIn',
        'slot-0:midiOut>slot-2:midiIn',
      ]));
      // The moved cable stays selected, so the user sees where it went.
      expect(patch.overlayState.selectedCableId,
          'slot-2:midiOut>slot-1:midiIn');
    });
  });

  testWidgets('a move that would make a loop is greyed, and refused',
      (tester) async {
    await withPatch(tester, (patch) async {
      // slot-1 now feeds slot-2: taking slot-1's input from slot-2 would
      // send the notes round in a circle.
      patch.graph.connect(
          'slot-1', AudioPortId.midiOut, 'slot-2', AudioPortId.midiIn);
      final cable = allPatchCables(patch.graph, patch.rack.plugins)
          .firstWhere((c) => c.id == 'slot-0:midiOut>slot-1:midiIn');

      final choices = patchCableEndChoices(
          patch.graph, patch.rack, cable,
          moveStart: true);
      final statuses = {for (final c in choices) c.$1.slotId: c.$2};
      expect(statuses, {
        'slot-0': PatchJackStatus.current,
        'slot-2': PatchJackStatus.loop,
      });

      // Forced anyway, the move is refused and the cable stays put.
      final refusal = reroutePatchCable(patch.graph, patch.rack, cable,
          fromSlotId: 'slot-2',
          fromPort: AudioPortId.midiOut,
          toSlotId: 'slot-1',
          toPort: AudioPortId.midiIn);
      expect(refusal, isA<PatchCycleRefusal>());
      expect(patch.graph.connections.map((c) => c.id),
          contains('slot-0:midiOut>slot-1:midiIn'));
      expect(patch.graph.connections, hasLength(3));
    });
  });
}

/// Plugs the cable [ends] the way the rack screen does on a drop.
PatchRefusal? _plug(PatchHarness patch, PatchCableEnds ends) =>
    connectPatchCable(patch.graph, patch.rack,
        fromSlotId: ends.fromSlotId,
        fromPort: ends.fromPort,
        toSlotId: ends.toSlotId,
        toPort: ends.toPort);

