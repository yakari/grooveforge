// Tests for moving modules in the patch view (the back panels and cables).
//
// The back panels had neither the module's icon nor a handle, so the rack
// could only be reordered from the front. They now carry both, and a hold on
// the handle lifts the panel itself, jacks and all, so its cables follow the
// finger: back panels never fold, their jacks must stay on screen.

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:grooveforge/constants/soundfont_sentinels.dart';
import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/models/grooveforge_keyboard_plugin.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/patch_drag_controller.dart';
import 'package:grooveforge/services/rack_state.dart';
import 'package:grooveforge/services/transport_engine.dart';
import 'package:grooveforge/widgets/rack/patch_panel_list.dart';
import 'package:grooveforge/widgets/rack/rack_reorder.dart';
import 'package:grooveforge/widgets/rack/rack_slot_icon.dart';
import 'package:grooveforge/widgets/rack/slot_back_panel_widget.dart';

/// The patch view's wiring: back panels in a non-lazy column, the reorder
/// overlay on top, a Listener above following the pointer.
class _PatchHarness extends StatefulWidget {
  const _PatchHarness({
    required this.rack,
    required this.scroll,
    required this.jackKeys,
    this.foldAll = false,
  });

  /// The "fold the rack while moving a module" preference.
  final bool foldAll;

  final RackState rack;
  final ScrollController scroll;
  final Map<String, GlobalKey> jackKeys;

  @override
  State<_PatchHarness> createState() => _PatchHarnessState();
}

class _PatchHarnessState extends State<_PatchHarness> {
  final _areaKey = GlobalKey();
  final _panelKeys = <String, GlobalKey>{};
  final _lanes = ValueNotifier<int>(0);
  final _focus = ValueNotifier<String?>(null);
  late final _reorder = RackReorderController(
    areaKey: _areaKey,
    collapseWhileDragging: () => false,
  );

  @override
  void dispose() {
    _reorder.dispose();
    _lanes.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rack = widget.rack;
    return Listener(
      onPointerMove: _reorder.move,
      onPointerUp: _reorder.release,
      onPointerCancel: _reorder.cancel,
      child: RackReorderScope(
        controller: _reorder,
        child: Stack(key: _areaKey, children: [
          ListenableBuilder(
            listenable: rack,
            builder: (context, _) => PatchPanelList(
              cableLanes: _lanes,
              cableFocus: _focus,
              plugins: rack.plugins,
              scrollController: widget.scroll,
              reorder: _reorder,
              backSlotKeys: _panelKeys,
              jackKeys: widget.jackKeys,
              onFlipToFront: () {},
              foldAllWhileDragging: () => widget.foldAll,
            ),
          ),
          Positioned.fill(
            child: ValueListenableBuilder<String?>(
              valueListenable: _reorder.held,
              builder: (context, held, _) => held == null
                  ? const SizedBox.shrink()
                  : RackReorderInPlace(
                      controller: _reorder,
                      showFloatingRow: false,
                      scrollController: widget.scroll,
                      plugins: rack.plugins,
                      slotKeys: _panelKeys,
                      iconFor: rackSlotIconFor,
                      onReorder: rack.reorderPlugins,
                    ),
            ),
          ),
        ]),
      ),
    );
  }
}

void main() {
  testWidgets('a back panel shows its icon and moves by its handle',
      (tester) async {
    final rack = RackState(AudioEngine(), TransportEngine(), AudioGraph());
    for (var i = 0; i < 3; i++) {
      rack.addPlugin(GrooveForgeKeyboardPlugin(
        id: 'slot-$i',
        midiChannel: i + 1,
        soundfontPath: kMidiControllerOnlySoundfont,
      ));
    }
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    final jackKeys = <String, GlobalKey>{};
    await tester.binding.setSurfaceSize(const Size(1600, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<AudioGraph>.value(value: AudioGraph()),
        ChangeNotifierProvider<RackState>.value(value: rack),
        ChangeNotifierProvider<PatchDragController>(
            create: (_) => PatchDragController()),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Material(child: _PatchHarness(rack: rack, scroll: scroll, jackKeys: jackKeys)),
      ),
    ));
    await tester.pumpAndSettle();

    try {
      // Each back panel has the module's icon and a handle.
      expect(find.byType(RackReorderHandle), findsNWidgets(3));
      expect(find.byIcon(Icons.piano_outlined), findsNWidgets(3));

      // Hold slot-0's handle and drop it below slot-1's middle.
      final handle = find.byWidgetPredicate(
          (w) => w is RackReorderHandle && w.slotId == 'slot-0');
      final slot1 = tester.getRect(find.byWidgetPredicate(
          (w) => w is SlotBackPanelWidget && w.plugin.id == 'slot-1'));
      final gesture = await tester.startGesture(tester.getCenter(handle));
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      await tester.pump();
      expect(find.byType(RackReorderInPlace), findsOneWidget);

      // The held panel follows the finger, jacks included, so the cable
      // overlay (which reads the jacks' positions on screen) follows too.
      Offset jack() {
        final key = jackKeys.entries
            .firstWhere((e) => e.key.startsWith('slot-0:'))
            .value;
        return tester.getCenter(find.byKey(key));
      }

      final jackBefore = jack();
      await gesture.moveTo(Offset(800, slot1.center.dy + slot1.height / 4));
      await tester.pump();
      await gesture.moveBy(const Offset(0, 1));
      await tester.pump();
      final moved = jack().dy - jackBefore.dy;
      expect(moved, greaterThan(slot1.height / 2),
          reason: 'the held panel travelled with the finger');
      await gesture.up();
      await tester.pump();

      expect(rack.plugins.map((p) => p.id), ['slot-1', 'slot-0', 'slot-2']);
    } finally {
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpWidget(const SizedBox.shrink());
      rack.dispose();
      await tester.pump();
    }
  });

  testWidgets('with the preference on, every back panel folds while one is moved',
      (tester) async {
    final rack = RackState(AudioEngine(), TransportEngine(), AudioGraph());
    for (var i = 0; i < 3; i++) {
      rack.addPlugin(GrooveForgeKeyboardPlugin(
        id: 'slot-$i',
        midiChannel: i + 1,
        soundfontPath: kMidiControllerOnlySoundfont,
      ));
    }
    final scroll = ScrollController();
    addTearDown(scroll.dispose);
    final jackKeys = <String, GlobalKey>{};
    await tester.binding.setSurfaceSize(const Size(1600, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<AudioGraph>.value(value: AudioGraph()),
        ChangeNotifierProvider<RackState>.value(value: rack),
        ChangeNotifierProvider<PatchDragController>(
            create: (_) => PatchDragController()),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Material(child: _PatchHarness(rack: rack, scroll: scroll, jackKeys: jackKeys, foldAll: true)),
      ),
    ));
    await tester.pumpAndSettle();

    try {
      // Each back panel has the module's icon and a handle.
      expect(find.byType(RackReorderHandle), findsNWidgets(3));
      expect(find.byIcon(Icons.piano_outlined), findsNWidgets(3));

      // Hold slot-0's handle and drop it below slot-1's middle.
      final handle = find.byWidgetPredicate(
          (w) => w is RackReorderHandle && w.slotId == 'slot-0');
      final slot1 = tester.getRect(find.byWidgetPredicate(
          (w) => w is SlotBackPanelWidget && w.plugin.id == 'slot-1'));
      final gesture = await tester.startGesture(tester.getCenter(handle));
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      await tester.pump();
      expect(find.byType(RackReorderInPlace), findsOneWidget);

      // Every panel folded, jacks and all, without touching their own fold.
      await tester.pump();
      final slot2 = find.byWidgetPredicate(
          (w) => w is SlotBackPanelWidget && w.plugin.id == 'slot-2');
      expect(tester.getSize(slot2).height, lessThan(slot1.height / 2));
      expect(tester.getSize(find.byKey(jackKeys.entries
              .firstWhere((e) => e.key.startsWith('slot-2:'))
              .value)),
          const Size(18, 18));
      expect(rack.isCollapsed('slot-2'), isFalse);

      // The held panel follows the finger, jacks included, so the cable
      // overlay (which reads the jacks' positions on screen) follows too.
      Offset jack() {
        final key = jackKeys.entries
            .firstWhere((e) => e.key.startsWith('slot-0:'))
            .value;
        return tester.getCenter(find.byKey(key));
      }

      final jackBefore = jack();
      final folded1 = tester.getRect(find.byWidgetPredicate(
          (w) => w is SlotBackPanelWidget && w.plugin.id == 'slot-1'));
      await gesture.moveTo(Offset(800, folded1.bottom - 2));
      await tester.pump();
      await gesture.moveBy(const Offset(0, 1));
      await tester.pump();
      final moved = jack().dy - jackBefore.dy;
      expect(moved, greaterThan(0),
          reason: 'the held panel travelled with the finger');
      await gesture.up();
      await tester.pump();

      expect(rack.plugins.map((p) => p.id), ['slot-1', 'slot-0', 'slot-2']);
      // Released: back to full size.
      await tester.pumpAndSettle();
      expect(tester.getSize(slot2).height, slot1.height);
    } finally {
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpWidget(const SizedBox.shrink());
      rack.dispose();
      await tester.pump();
    }
  });
}
