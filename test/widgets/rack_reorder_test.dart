// Tests for moving a module to a new place in the rack, and folding it.
//
// The rack used Flutter's ReorderableListView, which scrolls as soon as the
// dragged item's rectangle crosses a screen edge. A module is often nearly as
// tall as the screen, so the list ran away the instant a drag began and the
// drop point sat far below the finger.
//
// Now a hold on the handle picks the module up and a tap folds it. Only the
// finger counts from then on: the drop point is under it, and the rack
// scrolls only once it has started moving and enters an edge band. Two
// looks: full size (the held panel fades, a purple zone marks the landing
// point) and, as an option, the rack folded to one row per module.
//
// These drive a real RackState through the real handle and reorder views,
// with a harness wired the way the rack screen is: a Listener above the list
// follows the pointer after the handle's panel is gone.

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:grooveforge/constants/soundfont_sentinels.dart';
import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/models/grooveforge_keyboard_plugin.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/rack_state.dart';
import 'package:grooveforge/services/transport_engine.dart';
import 'package:grooveforge/widgets/rack/rack_reorder.dart';

/// Height of a fake module panel: most of the 600 px test screen, like a
/// real keyboard or drum module on a phone.
const double _moduleHeight = 400;

/// A rack of [count] MIDI-only keyboards, slot-0 to slot-(count-1).
RackState _rackOf(int count) {
  final rack = RackState(AudioEngine(), TransportEngine(), AudioGraph());
  for (var i = 0; i < count; i++) {
    rack.addPlugin(GrooveForgeKeyboardPlugin(
      id: 'slot-$i',
      midiChannel: (i % 16) + 1,
      soundfontPath: kMidiControllerOnlySoundfont,
    ));
  }
  return rack;
}

/// The rack screen's wiring, minus everything that is not the reorder.
class _Harness extends StatefulWidget {
  const _Harness({
    required this.rack,
    required this.listController,
    required this.collapse,
  });

  final RackState rack;
  final ScrollController listController;

  /// The "fold the rack while moving a module" preference.
  final bool collapse;

  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  final _areaKey = GlobalKey();
  final _slotKeys = <String, GlobalKey>{};
  late final _reorder = RackReorderController(
    areaKey: _areaKey,
    collapseWhileDragging: () => widget.collapse,
  )..held.addListener(_onHeld);

  /// The panel lifted by a full-size drag, as the rack screen does it:
  /// measured when the drag starts, a spacer in the list, the panel itself
  /// in a layer above following the finger.
  final _lift = ValueNotifier<RackLift?>(null);

  void _onHeld() {
    final held = _reorder.held.value;
    _lift.value = (held == null || _reorder.collapses)
        ? null
        : RackLift.measure(_reorder, held, _slotKeys[held]);
  }

  Widget _panel(String id) => SizedBox(
        key: _slotKeys.putIfAbsent(id, GlobalKey.new),
        height: widget.rack.isCollapsed(id) ? 40 : _moduleHeight,
        child: Align(
          alignment: Alignment.topLeft,
          child: RackReorderHandle(
            slotId: id,
            onTap: () => widget.rack.setCollapsed(id,
                collapsed: !widget.rack.isCollapsed(id)),
          ),
        ),
      );

  @override
  void dispose() {
    _reorder.dispose();
    _lift.dispose();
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
            listenable: Listenable.merge([_reorder.held, rack, _lift]),
            builder: (context, _) {
              final plugins = rack.plugins;
              if (_reorder.isActive && _reorder.collapses) {
                return RackReorderView(
                  controller: _reorder,
                  plugins: plugins,
                  iconFor: (_) => Icons.piano,
                  onReorder: rack.reorderPlugins,
                );
              }
              return ListView.builder(
                controller: widget.listController,
                itemCount: plugins.length,
                itemBuilder: (context, i) {
                  final id = plugins[i].id;
                  final lift = _lift.value;
                  if (lift != null && lift.slotId == id) {
                    return SizedBox(key: ValueKey(id), height: lift.height);
                  }
                  return KeyedSubtree(key: ValueKey(id), child: _panel(id));
                },
              );
            },
          ),
          Positioned.fill(
            child: ValueListenableBuilder<RackLift?>(
              valueListenable: _lift,
              builder: (context, lift, _) => lift == null
                  ? const SizedBox.shrink()
                  : Stack(children: [
                      ListenableBuilder(
                        listenable: _reorder,
                        builder: (context, child) => Positioned(
                          left: 0,
                          right: 0,
                          top: _reorder.pointerLocal.dy - lift.grab,
                          child: child!,
                        ),
                        child: RackLiftedPanel(child: _panel(lift.slotId)),
                      ),
                    ]),
            ),
          ),
          Positioned.fill(
            child: ValueListenableBuilder<String?>(
              valueListenable: _reorder.held,
              builder: (context, held, _) {
                if (held == null || _reorder.collapses) {
                  return const SizedBox.shrink();
                }
                return RackReorderInPlace(
                  controller: _reorder,
                  scrollController: widget.listController,
                  plugins: rack.plugins,
                  slotKeys: _slotKeys,
                  iconFor: (_) => Icons.piano,
                  onReorder: rack.reorderPlugins,
                );
              },
            ),
          ),
        ]),
      ),
    );
  }
}

Future<void> _pumpHarness(
  WidgetTester tester,
  RackState rack,
  ScrollController listController, {
  required bool collapse,
}) async {
  await tester.binding.setSurfaceSize(const Size(400, 600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Material(
      child: _Harness(
        rack: rack,
        listController: listController,
        collapse: collapse,
      ),
    ),
  ));
}

/// The scroll offset of whichever list the drag is scrolling.
double _offset(WidgetTester tester, ScrollController list) {
  final folded = find.descendant(
    of: find.byType(RackReorderView),
    matching: find.byType(Scrollable),
  );
  if (folded.evaluate().isEmpty) return list.offset;
  return tester.state<ScrollableState>(folded).position.pixels;
}

/// Vertical centre, on screen, of folded row [slot] at scroll [offset].
double _rowCentre(int slot, double offset) =>
    RackReorderView.topPadding +
    slot * RackReorderView.rowPitch +
    RackReorderView.rowHeight / 2 -
    offset;

List<String> _ids(RackState rack) => rack.plugins.map((p) => p.id).toList();

/// Holds the finger with a pixel of jitter every frame: a real finger is
/// never perfectly still, and a test that sends no move at all would not
/// notice a list that scrolls on the slightest one.
Future<void> _jitter(WidgetTester tester, TestGesture gesture, int frames) async {
  for (var i = 0; i < frames; i++) {
    await gesture.moveBy(Offset(0, i.isEven ? 1 : -1));
    await tester.pump(const Duration(milliseconds: 16));
  }
}

/// Lets [frames] frames go by without moving the finger.
Future<void> _waitFrames(WidgetTester tester, int frames) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 16));
  }
}

Finder _handleOf(String slotId) => find.byWidgetPredicate(
    (w) => w is RackReorderHandle && w.slotId == slotId);

/// Holds the handle of [slotId] until the module is picked up.
Future<TestGesture> _pickUp(WidgetTester tester, String slotId) async {
  final gesture = await tester.startGesture(tester.getCenter(_handleOf(slotId)));
  await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
  await tester.pump();
  return gesture;
}

/// Tears down the widget tree, then the rack. Done in the test body, not in
/// `addTearDown`: [RackState] starts a MIDI FX ticker in its constructor, and
/// the test framework checks for pending timers before tear-downs run.
Future<void> _settle(WidgetTester tester, RackState rack) async {
  // Adding keyboards arms the engine's debounced state save; let it fire.
  await tester.pump(const Duration(seconds: 2));
  await tester.pumpWidget(const SizedBox.shrink());
  rack.dispose();
  await tester.pump();
}

void main() {
  group('the handle', () {
    testWidgets('a tap folds and unfolds the module, without moving it',
        (tester) async {
      final rack = _rackOf(3);
      final list = ScrollController();
      addTearDown(list.dispose);
      await _pumpHarness(tester, rack, list, collapse: false);

      await tester.tap(_handleOf('slot-1'));
      await tester.pump();
      expect(rack.isCollapsed('slot-1'), isTrue);
      expect(find.byType(RackReorderInPlace), findsNothing,
          reason: 'a tap is not a pick-up');

      await tester.tap(_handleOf('slot-1'));
      await tester.pump();
      expect(rack.isCollapsed('slot-1'), isFalse);
      expect(_ids(rack), ['slot-0', 'slot-1', 'slot-2']);
      await _settle(tester, rack);
    });

    testWidgets('a hold picks the module up, before the finger moves',
        (tester) async {
      final rack = _rackOf(3);
      final list = ScrollController();
      addTearDown(list.dispose);
      await _pumpHarness(tester, rack, list, collapse: false);

      final gesture = await _pickUp(tester, 'slot-0');
      expect(find.byType(RackReorderInPlace), findsOneWidget);
      expect(rack.isCollapsed('slot-0'), isFalse,
          reason: 'the hold must not also count as a tap');

      await gesture.up();
      await tester.pump();
      expect(find.byType(RackReorderInPlace), findsNothing);
      expect(_ids(rack), ['slot-0', 'slot-1', 'slot-2']);
      await _settle(tester, rack);
    });
  });

  group('full size (default)', () {
    testWidgets('the held panel is lifted whole and follows the finger',
        (tester) async {
      final rack = _rackOf(4);
      final list = ScrollController();
      addTearDown(list.dispose);
      await _pumpHarness(tester, rack, list, collapse: false);

      final handle = _handleOf('slot-0');
      final before = tester.getTopLeft(handle);
      final gesture = await _pickUp(tester, 'slot-0');
      await tester.pump();
      // A spacer of the panel's height keeps its place in the list...
      expect(tester.getSize(find.byKey(const ValueKey('slot-0'))).height,
          _moduleHeight);
      expect(find.byType(RackLiftedPanel), findsOneWidget);

      // ...while the panel itself, handle included, rides with the finger.
      await gesture.moveBy(const Offset(0, 120));
      await tester.pump();
      expect(tester.getTopLeft(handle).dy - before.dy, closeTo(120, 1));

      await gesture.up();
      await tester.pump();
      expect(find.byType(RackLiftedPanel), findsNothing);
      await _settle(tester, rack);
    });

    testWidgets('above the next module\'s middle, the module stays put',
        (tester) async {
      final rack = _rackOf(4);
      final list = ScrollController();
      addTearDown(list.dispose);
      await _pumpHarness(tester, rack, list, collapse: false);

      // slot-1 spans 400-800, middle at 600: at 560 the nearest boundary is
      // slot-0's own lower edge, so releasing there changes nothing.
      final gesture = await _pickUp(tester, 'slot-0');
      await gesture.moveTo(const Offset(200, 500));
      await tester.pump();
      await gesture.moveTo(const Offset(200, 560));
      await tester.pump();
      await gesture.up();
      await tester.pump();

      expect(_ids(rack), ['slot-0', 'slot-1', 'slot-2', 'slot-3']);
      await _settle(tester, rack);
    });

    testWidgets('dropped above a module\'s middle, it lands before it',
        (tester) async {
      final rack = _rackOf(4);
      final list = ScrollController();
      addTearDown(list.dispose);
      await _pumpHarness(tester, rack, list, collapse: false);
      // slot-0 now spans -100..300 (middle at 100), slot-1 300..700.
      list.jumpTo(100);
      await tester.pump();

      // Pick slot-1 up and drop it above slot-0's middle, outside the top
      // edge band so the rack does not scroll.
      final gesture = await _pickUp(tester, 'slot-1');
      await gesture.moveTo(const Offset(200, 85));
      await tester.pump();
      await gesture.moveBy(const Offset(0, 1));
      await tester.pump();
      await gesture.up();
      await tester.pump();

      expect(_ids(rack), ['slot-1', 'slot-0', 'slot-2', 'slot-3']);
      await _settle(tester, rack);
    });

    testWidgets('holding near the top edge does not scroll until the drag',
        (tester) async {
      final rack = _rackOf(10);
      final list = ScrollController();
      addTearDown(list.dispose);
      await _pumpHarness(tester, rack, list, collapse: false);
      list.jumpTo(5 * _moduleHeight);
      await tester.pump();

      // slot-5's handle is at the very top of the screen, deep in the band.
      final gesture = await _pickUp(tester, 'slot-5');
      await _jitter(tester, gesture, 60);
      expect(list.offset, 5 * _moduleHeight);

      // Moving down past the arming distance and back up into the band
      // scrolls the rack up.
      await gesture.moveBy(const Offset(0, 40));
      await tester.pump();
      await gesture.moveTo(const Offset(200, 2));
      await _waitFrames(tester, 20);
      expect(list.offset, lessThan(5 * _moduleHeight));

      await gesture.up();
      await tester.pump();
      await _settle(tester, rack);
    });

    testWidgets('a cancelled drag leaves the rack as it was', (tester) async {
      final rack = _rackOf(4);
      final list = ScrollController();
      addTearDown(list.dispose);
      await _pumpHarness(tester, rack, list, collapse: false);

      final gesture = await _pickUp(tester, 'slot-0');
      await gesture.moveTo(const Offset(200, 590));
      await tester.pump();
      await gesture.cancel();
      await tester.pump();

      expect(_ids(rack), ['slot-0', 'slot-1', 'slot-2', 'slot-3']);
      expect(find.byType(RackReorderInPlace), findsNothing);
      await _settle(tester, rack);
    });
  });

  group('folded (option)', () {
    testWidgets('the rack folds and the module lands on the row under the '
        'finger', (tester) async {
      final rack = _rackOf(5);
      final list = ScrollController();
      addTearDown(list.dispose);
      await _pumpHarness(tester, rack, list, collapse: true);

      final gesture = await _pickUp(tester, 'slot-0');
      expect(find.byType(RackReorderView), findsOneWidget);

      await gesture
          .moveTo(Offset(200, _rowCentre(3, _offset(tester, list))));
      await tester.pump(const Duration(milliseconds: 200));
      await gesture.up();
      await tester.pump();

      expect(_ids(rack), ['slot-1', 'slot-2', 'slot-3', 'slot-0', 'slot-4']);
      expect(find.byType(RackReorderView), findsNothing);
      await _settle(tester, rack);
    });

    testWidgets('grabbing near the top edge does not scroll the rack',
        (tester) async {
      final rack = _rackOf(30);
      final list = ScrollController();
      addTearDown(list.dispose);
      await _pumpHarness(tester, rack, list, collapse: true);
      list.jumpTo(10 * _moduleHeight);
      await tester.pump();

      final gesture = await _pickUp(tester, 'slot-10');
      await tester.pump();
      final opening = _offset(tester, list);
      expect(opening, greaterThan(0),
          reason: 'the folded rack opens on the grabbed row, not its top');

      await _jitter(tester, gesture, 60);
      expect(_offset(tester, list), opening);

      await gesture.up();
      await tester.pump();
      expect(_ids(rack)[10], 'slot-10', reason: 'released in place');
      await _settle(tester, rack);
    });

    testWidgets('the bottom edge scrolls, faster deeper in, and the drop '
        'follows', (tester) async {
      final rack = _rackOf(30);
      final list = ScrollController();
      addTearDown(list.dispose);
      await _pumpHarness(tester, rack, list, collapse: true);

      final gesture = await _pickUp(tester, 'slot-0');
      await tester.pump();
      // The folded rack opens with slot-0's row under the finger.
      final opening = _offset(tester, list);

      // Mid-screen: nothing scrolls.
      await gesture.moveTo(const Offset(200, 300));
      await _waitFrames(tester, 20);
      expect(_offset(tester, list), opening);

      // At the edge of the band: barely moves. Deep in it: moves fast.
      await gesture.moveTo(Offset(200, 600 - RackReorderView.edgeBand + 8));
      await _waitFrames(tester, 20);
      final shallow = _offset(tester, list) - opening;
      await gesture.moveTo(const Offset(200, 598));
      await _waitFrames(tester, 20);
      final deep = _offset(tester, list) - opening - shallow;
      expect(shallow, greaterThan(0));
      expect(deep, greaterThan(shallow * 5));

      // Back to mid-screen: the scroll stops, and the drop is the row under
      // the finger in the scrolled list.
      await gesture.moveTo(const Offset(200, 300));
      await tester.pump();
      final offset = _offset(tester, list);
      await _waitFrames(tester, 12);
      expect(_offset(tester, list), offset);
      final slot = RackReorderView.slotAt(300 + offset, 30);
      await gesture.up();
      await tester.pump();

      expect(_ids(rack)[slot], 'slot-0');
      await _settle(tester, rack);
    });
  });

  test('edge speed is zero mid-screen and grows with depth', () {
    const h = 600.0;
    expect(RackReorderView.edgeVelocity(300, h), 0);
    expect(RackReorderView.edgeVelocity(0, h), -RackReorderView.maxScrollSpeed);
    expect(RackReorderView.edgeVelocity(h, h), RackReorderView.maxScrollSpeed);
    final half = RackReorderView.edgeVelocity(h - RackReorderView.edgeBand / 2, h);
    expect(half, RackReorderView.maxScrollSpeed / 4);
  });
}
