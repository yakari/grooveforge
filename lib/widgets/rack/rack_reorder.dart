import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../l10n/app_localizations.dart';
import '../../models/plugin_instance.dart';
import 'gfpa_label.dart';

// ─── Why the rack has its own reorder ────────────────────────────────────────
//
// Flutter's ReorderableListView scrolls as soon as the *rectangle of the
// dragged item* crosses an edge of the viewport, and picks the drop slot from
// that rectangle's middle. A rack module is often nearly as tall as the
// screen and is grabbed by a handle at its top, so the list started scrolling
// the instant a drag began and the drop point sat far below the finger.
//
// Here a module is picked up by holding its handle (a plain tap folds it
// instead). From then on only the finger counts: the drop point is where the
// finger is, and the list scrolls only once the finger has started moving and
// enters an edge band, faster the deeper it goes. Two looks, chosen in the
// preferences:
//   * in place (default): the other panels stay at full size, the held
//     module folds to its header and turns see-through, and a purple zone
//     marks where it will land ([RackReorderInPlace]);
//   * folded: the rack collapses to one row per module, so the whole rack
//     fits on screen ([RackReorderView]).

/// Tracks the one rack drag in progress, if any.
///
/// The handle lives inside the module panel, which the folded look unmounts
/// the moment the drag starts. So the handle only *starts* the drag; the
/// pointer is then followed by a [Listener] above the rack (it keeps
/// receiving the pointer's events whatever happens to the subtree below it)
/// which forwards them through [move], [release] and [cancel].
class RackReorderController extends ChangeNotifier {
  /// Creates a controller. [areaKey] is the key of the widget the rack
  /// fills, used to turn screen coordinates into rack coordinates.
  /// [collapseWhileDragging] is read when a drag starts and picks its look.
  RackReorderController({
    required this.areaKey,
    required bool Function() collapseWhileDragging,
  }) : _collapseWhileDragging = collapseWhileDragging;

  /// Key of the rack area the reorder views are laid out in.
  final GlobalKey areaKey;

  final bool Function() _collapseWhileDragging;

  String? _draggedId;
  int? _pointer;
  Offset _pointerGlobal = Offset.zero;
  bool _collapses = false;

  /// Called by the active reorder view on release, to commit the drop.
  VoidCallback? _onRelease;

  /// Id of the module being dragged, or null when no drag is in progress.
  String? get draggedId => _draggedId;

  final ValueNotifier<String?> _held = ValueNotifier<String?>(null);

  /// The held module's id, notifying only when a drag starts or ends.
  ///
  /// The controller itself notifies on every pointer move. Whatever has to
  /// change only when a drag starts or ends (the rack list switching look,
  /// fading the held panel) listens here, so the rack's panels are not
  /// rebuilt on every frame of the drag.
  ValueListenable<String?> get held => _held;

  /// True while a module is held.
  bool get isActive => _draggedId != null;

  /// True when the drag in progress folds the rack ([RackReorderView]);
  /// false when it happens at full size ([RackReorderInPlace]).
  bool get collapses => _collapses;

  /// The finger (or mouse) position, in rack-area coordinates.
  Offset get pointerLocal {
    final box = _areaBox;
    if (box == null) return _pointerGlobal;
    return box.globalToLocal(_pointerGlobal);
  }

  /// Height of the rack area, the viewport the edge bands are measured in.
  double get areaHeight => _areaBox?.size.height ?? 0;

  RenderBox? get _areaBox {
    final box = areaKey.currentContext?.findRenderObject() as RenderBox?;
    return (box == null || !box.hasSize) ? null : box;
  }

  /// Converts a point on screen to rack-area coordinates.
  Offset toLocal(Offset global) => _areaBox?.globalToLocal(global) ?? global;

  /// Starts dragging the module [slotId] with the pointer [pointer], which is
  /// at [globalPosition] on screen. Ignored if a drag is already running.
  void begin(String slotId, int pointer, Offset globalPosition) {
    if (isActive) return;
    _draggedId = slotId;
    _pointer = pointer;
    _pointerGlobal = globalPosition;
    _collapses = _collapseWhileDragging();
    HapticFeedback.mediumImpact();
    _held.value = slotId;
    notifyListeners();
  }

  /// Follows the held pointer. Events from any other pointer are ignored,
  /// so a second finger resting on the screen changes nothing.
  void move(PointerEvent event) {
    if (event.pointer != _pointer) return;
    _pointerGlobal = event.position;
    notifyListeners();
  }

  /// Drops the module where the active view currently shows it landing.
  void release(PointerEvent event) {
    if (event.pointer != _pointer) return;
    _pointerGlobal = event.position;
    _onRelease?.call();
    _clear();
  }

  /// Abandons the drag (the system took the pointer): nothing moves.
  void cancel(PointerEvent event) {
    if (event.pointer != _pointer) return;
    _clear();
  }

  void _clear() {
    _draggedId = null;
    _pointer = null;
    _onRelease = null;
    _held.value = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _held.dispose();
    super.dispose();
  }
}

/// Makes the [RackReorderController] reachable from each module's handle.
class RackReorderScope extends InheritedWidget {
  /// Provides [controller] to the rack below.
  const RackReorderScope({
    super.key,
    required this.controller,
    required super.child,
  });

  /// The controller of the rack this widget wraps.
  final RackReorderController controller;

  /// The nearest controller, or null outside a rack (the handle then cannot
  /// start a drag).
  static RackReorderController? maybeOf(BuildContext context) => context
      .getInheritedWidgetOfExactType<RackReorderScope>()
      ?.controller;

  @override
  bool updateShouldNotify(RackReorderScope oldWidget) =>
      controller != oldWidget.controller;
}

/// The handle at the top left of a module: a tap calls [onTap] (the rack
/// folds or unfolds the module), a hold picks the module up.
///
/// Holding, rather than dragging, starts the move: a finger that slides off
/// the handle before the hold registers scrolls the rack as usual, and once
/// the hold registers the long-press recognizer has won the gesture, so the
/// rack cannot scroll under the finger until the finger moves into an edge
/// band.
class RackReorderHandle extends StatefulWidget {
  /// Creates the handle of the module [slotId].
  const RackReorderHandle({
    super.key,
    required this.slotId,
    this.onTap,
    this.folded = false,
    this.movable = true,
  });

  /// False for a module that stays where it is (the MIDI Looper, always on
  /// top): a hold does nothing, the handle only folds, and the cursor is
  /// not a grab hand.
  final bool movable;

  /// Id of the module this handle moves.
  final String slotId;

  /// True when the module is folded down to its header. The handle then
  /// turns a quarter and takes the accent colour, so folded modules stand
  /// out in the rack while the icon still reads as something to grab.
  final bool folded;

  /// Called on a tap.
  final VoidCallback? onTap;

  @override
  State<RackReorderHandle> createState() => _RackReorderHandleState();
}

class _RackReorderHandleState extends State<RackReorderHandle> {
  /// The pointer that went down on the handle. A long-press event does not
  /// carry it, and the controller needs it to ignore other fingers.
  int? _pointer;

  @override
  Widget build(BuildContext context) {
    final controller = RackReorderScope.maybeOf(context);
    return Semantics(
      button: true,
      label: AppLocalizations.of(context)!.rackHandleSemantics,
      child: Listener(
        onPointerDown: (e) => _pointer = e.pointer,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onLongPressStart: controller == null || !widget.movable
              ? null
              : (details) {
                  final pointer = _pointer;
                  if (pointer == null) return;
                  controller.begin(
                      widget.slotId, pointer, details.globalPosition);
                },
          child: MouseRegion(
            cursor: widget.movable
                ? SystemMouseCursors.grab
                : SystemMouseCursors.click,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
              child: AnimatedRotation(
                turns: widget.folded ? 0.25 : 0,
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeInOut,
                child: Icon(
                  Icons.drag_handle,
                  size: 20,
                  color: widget.folded
                      ? Colors.deepPurpleAccent.shade100
                      : Colors.white38,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Lifting a panel ─────────────────────────────────────────────────────────

/// A module panel picked up by the finger: where it was held, and how tall
/// it is, so a spacer can keep its place while it floats.
class RackLift {
  /// Describes the panel of [slotId], [height] tall, held [grab] below its
  /// top edge.
  const RackLift({
    required this.slotId,
    required this.height,
    required this.grab,
  });

  /// The lifted module.
  final String slotId;

  /// The panel's height, kept by a spacer in its old place.
  final double height;

  /// Distance from the panel's top to the finger.
  final double grab;

  /// Measures the panel under [key] where it sits now, before it is lifted
  /// (the layout read is the last frame's). Null when it is not laid out.
  static RackLift? measure(
    RackReorderController controller,
    String slotId,
    GlobalKey? key,
  ) {
    final box = key?.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return null;
    final top = controller.toLocal(box.localToGlobal(Offset.zero)).dy;
    return RackLift(
      slotId: slotId,
      height: box.size.height,
      grab: controller.pointerLocal.dy - top,
    );
  }
}

/// How a lifted panel looks while it follows the finger: see-through so the
/// landing zone shows through it, raised, and outlined in the accent colour.
/// Ignores the pointer: the drag is followed by the Listener above the rack.
class RackLiftedPanel extends StatelessWidget {
  /// Wraps [child], the lifted panel.
  const RackLiftedPanel({super.key, required this.child});

  /// The module panel itself, with its own key so it keeps its state.
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Opacity(
        opacity: 0.8,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            boxShadow: const [
              BoxShadow(color: Colors.black54, blurRadius: 16),
            ],
          ),
          position: DecorationPosition.background,
          child: DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.deepPurpleAccent, width: 2),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

// ─── Edge scrolling, shared by both looks ────────────────────────────────────

/// Scrolls a list while the held finger sits in an edge band.
///
/// Edge scrolling stays off until the finger has travelled [armDistance]
/// from where it picked the module up: a module grabbed near the top of the
/// screen puts the finger straight into the top band, and the list must not
/// run away before the user has even started to move.
mixin _EdgeScroller<T extends StatefulWidget> on State<T> {
  /// How far the finger must travel before the edge bands scroll.
  static const double armDistance = 24;

  late final Ticker _edgeTicker;
  Duration _lastTick = Duration.zero;
  late final double _startY;
  bool _edgeArmed = false;

  /// The drag in progress.
  RackReorderController get reorder;

  /// The list to scroll, if it is laid out.
  ScrollController? get edgeScroll;

  /// Height of the viewport the bands are measured in.
  double get edgeViewportHeight;

  /// Called after each scroll step, to recompute the drop point.
  void onEdgeScrolled();

  /// Call from initState, with this state as [vsync].
  void initEdgeScroller(TickerProvider vsync) {
    _startY = reorder.pointerLocal.dy;
    _edgeTicker = vsync.createTicker(_onEdgeTick);
  }

  /// Call from dispose.
  void disposeEdgeScroller() => _edgeTicker.dispose();

  /// Call on every pointer move: arms the bands, starts or stops scrolling.
  void updateEdgeScroller() {
    final y = reorder.pointerLocal.dy;
    if ((y - _startY).abs() > armDistance) _edgeArmed = true;
    final speed = _edgeSpeed();
    if (speed != 0 && !_edgeTicker.isActive) {
      _lastTick = Duration.zero;
      _edgeTicker.start();
    } else if (speed == 0 && _edgeTicker.isActive) {
      _edgeTicker.stop();
    }
  }

  double _edgeSpeed() {
    if (!_edgeArmed) return 0;
    return RackReorderView.edgeVelocity(
        reorder.pointerLocal.dy, edgeViewportHeight);
  }

  /// One frame of edge scrolling: speed times the frame's length, so the
  /// speed is the same at 60 and 120 Hz.
  void _onEdgeTick(Duration elapsed) {
    final scroll = edgeScroll;
    if (scroll == null || !scroll.hasClients) return;
    final dt = (elapsed - _lastTick).inMicroseconds / 1e6;
    _lastTick = elapsed;
    final speed = _edgeSpeed();
    if (speed == 0) {
      _edgeTicker.stop();
      return;
    }
    final position = scroll.position;
    final next = (position.pixels + speed * dt)
        .clamp(position.minScrollExtent, position.maxScrollExtent);
    if (next == position.pixels) return;
    scroll.jumpTo(next);
    onEdgeScrolled();
  }
}

/// The rack collapsed to one row per module, shown while a module is held.
class RackReorderView extends StatefulWidget {
  /// Creates the collapsed rack for [plugins], in rack order.
  ///
  /// [iconFor] gives each row the icon its module shows in its header.
  /// [onReorder] receives the move in [ReorderableListView]'s convention
  /// (the new index counts the item still in its old place), which is what
  /// `RackState.reorderPlugins` expects.
  const RackReorderView({
    super.key,
    required this.controller,
    required this.plugins,
    required this.iconFor,
    required this.onReorder,
  });

  /// The drag in progress.
  final RackReorderController controller;

  /// The rack's modules, in order.
  final List<PluginInstance> plugins;

  /// The header icon of a module.
  final IconData Function(PluginInstance) iconFor;

  /// Commits the move (see the constructor).
  final void Function(int oldIndex, int newIndex) onReorder;

  /// Height of one collapsed row.
  static const double rowHeight = 48;

  /// Distance from one row's top to the next one's.
  static const double rowPitch = rowHeight + 6;

  /// Space above the first row.
  static const double topPadding = 8;

  /// Space below the last row, clear of the add button.
  static const double bottomPadding = 88;

  /// Height of the band along the top and bottom edges where a held finger
  /// scrolls the list.
  static const double edgeBand = 72;

  /// Scroll speed with the finger at the very edge, in logical pixels per
  /// second. It grows with the square of the depth into the band, so a
  /// finger that just brushes the band barely moves the list.
  static const double maxScrollSpeed = 700;

  /// The slot (0 = top) under the vertical position [contentY], measured
  /// from the top of the scrolled content, for a rack of [count] modules.
  static int slotAt(double contentY, int count) {
    final slot = ((contentY - topPadding) / rowPitch).floor();
    return slot.clamp(0, count - 1);
  }

  /// Scroll velocity, in pixels per second, for a finger at [localY] in a
  /// viewport of [viewportHeight]: negative scrolls up, zero outside the
  /// edge bands.
  static double edgeVelocity(double localY, double viewportHeight) {
    if (localY < edgeBand) {
      final depth = ((edgeBand - localY) / edgeBand).clamp(0.0, 1.0);
      return -maxScrollSpeed * depth * depth;
    }
    final bottomStart = viewportHeight - edgeBand;
    if (localY > bottomStart) {
      final depth = ((localY - bottomStart) / edgeBand).clamp(0.0, 1.0);
      return maxScrollSpeed * depth * depth;
    }
    return 0;
  }

  @override
  State<RackReorderView> createState() => _RackReorderViewState();
}

class _RackReorderViewState extends State<RackReorderView>
    with SingleTickerProviderStateMixin, _EdgeScroller {
  late final String _draggedId;
  late final int _fromIndex;

  /// The other modules, in rack order: the rows that make room for the gap.
  late final List<PluginInstance> _others;

  /// Where the held module would land if released now.
  late int _target;

  ScrollController? _scroll;
  double _viewportHeight = 0;

  @override
  RackReorderController get reorder => widget.controller;

  @override
  ScrollController? get edgeScroll => _scroll;

  @override
  double get edgeViewportHeight => _viewportHeight;

  @override
  void onEdgeScrolled() => _updateTarget();

  @override
  void initState() {
    super.initState();
    _draggedId = widget.controller.draggedId!;
    _fromIndex = widget.plugins.indexWhere((p) => p.id == _draggedId);
    _others = widget.plugins.where((p) => p.id != _draggedId).toList();
    _target = _fromIndex;
    initEdgeScroller(this);
    widget.controller._onRelease = _commit;
    widget.controller.addListener(_onPointerMoved);
    // The scroll position is only known after the first layout; the row
    // under the finger may then differ from the grabbed one at the ends of
    // the list, where the opening scroll is clamped.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.controller.isActive) _updateTarget();
    });
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onPointerMoved);
    disposeEdgeScroller();
    _scroll?.dispose();
    super.dispose();
  }

  /// The scroll controller, created on first layout so that the held
  /// module's row opens right under the finger, wherever the module sat on
  /// screen when it was grabbed.
  ScrollController _scrollFor(double viewportHeight) {
    final existing = _scroll;
    if (existing != null) return existing;
    final fingerY = widget.controller.pointerLocal.dy;
    final rowCentre = RackReorderView.topPadding +
        _fromIndex * RackReorderView.rowPitch +
        RackReorderView.rowHeight / 2;
    final maxOffset =
        (_contentHeight - viewportHeight).clamp(0.0, double.infinity);
    final offset = (rowCentre - fingerY).clamp(0.0, maxOffset);
    return _scroll = ScrollController(initialScrollOffset: offset);
  }

  double get _contentHeight =>
      RackReorderView.topPadding +
      widget.plugins.length * RackReorderView.rowPitch +
      RackReorderView.bottomPadding;

  /// Recomputes the gap from the finger, and starts or stops edge scrolling.
  void _onPointerMoved() {
    if (!widget.controller.isActive) return;
    _updateTarget();
    updateEdgeScroller();
    setState(() {}); // the floating row follows the finger
  }

  /// Moves the gap to the row under the finger, with a tick on Android each
  /// time it changes slot.
  void _updateTarget() {
    final scroll = _scroll;
    final offset = (scroll != null && scroll.hasClients) ? scroll.offset : 0.0;
    final contentY = widget.controller.pointerLocal.dy + offset;
    final next = RackReorderView.slotAt(contentY, widget.plugins.length);
    if (next == _target) return;
    HapticFeedback.selectionClick();
    setState(() => _target = next);
  }

  /// Called by the controller on release: commits the move, if any.
  void _commit() {
    _updateTarget();
    if (_target == _fromIndex) return;
    // ReorderableListView's convention: moving down counts the item that is
    // still in its old place.
    final newIndex = _target > _fromIndex ? _target + 1 : _target;
    widget.onReorder(_fromIndex, newIndex);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final dragged = widget.plugins[_fromIndex];

    return LayoutBuilder(builder: (context, constraints) {
      _viewportHeight = constraints.maxHeight;
      final scroll = _scrollFor(constraints.maxHeight);
      // The floating row is centred on the finger.
      final floatingTop = widget.controller.pointerLocal.dy -
          RackReorderView.rowHeight / 2;

      return TweenAnimationBuilder<double>(
        // A short fade so the switch from full panels to rows reads as one
        // gesture rather than a jump.
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 120),
        builder: (context, t, child) => Opacity(opacity: t, child: child),
        child: Stack(children: [
          SingleChildScrollView(
            controller: scroll,
            physics: const NeverScrollableScrollPhysics(),
            child: SizedBox(
              height: _contentHeight,
              child: Stack(children: [
                _positioned(_target, const _GapRow(), key: 'gap'),
                for (var i = 0; i < _others.length; i++)
                  _positioned(
                    i < _target ? i : i + 1,
                    _ModuleRow(
                      icon: widget.iconFor(_others[i]),
                      name: gfpaSlotHeaderName(l10n, _others[i]),
                    ),
                    key: _others[i].id,
                  ),
              ]),
            ),
          ),
          Positioned(
            left: 8,
            right: 8,
            top: floatingTop,
            height: RackReorderView.rowHeight,
            child: IgnorePointer(
              child: Opacity(
                // Half transparent, so the gap and the rows around it stay
                // visible under the held module.
                opacity: 0.6,
                child: _ModuleRow(
                  icon: widget.iconFor(dragged),
                  name: gfpaSlotHeaderName(l10n, dragged),
                  lifted: true,
                ),
              ),
            ),
          ),
        ]),
      );
    });
  }

  /// A row at [slot], sliding to a new slot when the gap moves past it.
  Widget _positioned(int slot, Widget child, {required String key}) {
    return AnimatedPositioned(
      key: ValueKey('reorder:$key'),
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOutCubic,
      left: 8,
      right: 8,
      top: RackReorderView.topPadding + slot * RackReorderView.rowPitch,
      height: RackReorderView.rowHeight,
      child: child,
    );
  }
}

/// The default look of a module drag: the other panels stay at full size.
///
/// Laid over the rack, which stays mounted and scrolls underneath. The held
/// module folds to its header in its place, see-through (the rack folds and
/// fades it), a purple zone sits on the boundary between modules nearest
/// the finger, and a see-through copy of its header follows the finger.
///
/// The zone is drawn over the rack rather than opened as a gap in the list:
/// a gap would shift the panels under the finger, and with tall panels the
/// drop point would flicker back and forth across a boundary.
class RackReorderInPlace extends StatefulWidget {
  /// Creates the overlay for the drag held by [controller].
  ///
  /// [slotKeys] are the keys of the rack's module panels, used to find where
  /// each one currently sits on screen; [scrollController] is the rack list's
  /// own. [onReorder] uses [RackReorderView.onReorder]'s convention.
  const RackReorderInPlace({
    super.key,
    required this.controller,
    required this.scrollController,
    required this.plugins,
    required this.slotKeys,
    required this.iconFor,
    required this.onReorder,
    this.showFloatingRow = true,
  });

  /// Whether a copy of the held module's header follows the finger. Off
  /// when the held panel itself follows it (the patch view).
  final bool showFloatingRow;

  /// The drag in progress.
  final RackReorderController controller;

  /// The rack list's scroll controller, driven by the edge bands.
  final ScrollController scrollController;

  /// The rack's modules, in order.
  final List<PluginInstance> plugins;

  /// Key of each module's panel, by module id.
  final Map<String, GlobalKey> slotKeys;

  /// The header icon of a module.
  final IconData Function(PluginInstance) iconFor;

  /// Commits the move.
  final void Function(int oldIndex, int newIndex) onReorder;

  /// Height of the purple landing zone.
  static const double zoneHeight = 36;

  @override
  State<RackReorderInPlace> createState() => _RackReorderInPlaceState();
}

class _RackReorderInPlaceState extends State<RackReorderInPlace>
    with SingleTickerProviderStateMixin, _EdgeScroller {
  late final int _fromIndex;

  /// Where the module would be inserted if released now, counting it in its
  /// old place: 0 is above the first module, `plugins.length` below the
  /// last. [_fromIndex] and `_fromIndex + 1` both mean "stay put".
  late int _insertion;

  /// Vertical position of the boundary the zone marks, in rack coordinates;
  /// null until the rack's panels have been measured.
  double? _boundaryY;

  @override
  RackReorderController get reorder => widget.controller;

  @override
  ScrollController? get edgeScroll => widget.scrollController;

  @override
  double get edgeViewportHeight => widget.controller.areaHeight;

  @override
  void onEdgeScrolled() {
    // The panels move on the next layout; measure them after it.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && widget.controller.isActive) _updateTarget();
    });
  }

  @override
  void initState() {
    super.initState();
    final draggedId = widget.controller.draggedId!;
    _fromIndex = widget.plugins.indexWhere((p) => p.id == draggedId);
    _insertion = _fromIndex;
    initEdgeScroller(this);
    widget.controller._onRelease = _commit;
    widget.controller.addListener(_onPointerMoved);
    // Measure the panels once this overlay is in the tree.
    onEdgeScrolled();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onPointerMoved);
    disposeEdgeScroller();
    super.dispose();
  }

  void _onPointerMoved() {
    if (!widget.controller.isActive) return;
    _updateTarget();
    updateEdgeScroller();
    setState(() {}); // the floating row follows the finger
  }

  /// Where module [index]'s panel sits, in rack coordinates, or null when
  /// the lazy list has not built it.
  Rect? _slotRect(int index) {
    final context = widget.slotKeys[widget.plugins[index].id]?.currentContext;
    final box = context?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached || !box.hasSize) return null;
    final topLeft = widget.controller.toLocal(box.localToGlobal(Offset.zero));
    return topLeft & box.size;
  }

  /// Finds the boundary nearest the finger: above the first built panel
  /// whose middle lies below the finger, or below the last one. The held
  /// module's own panel is skipped: it is folded or follows the finger, and
  /// either way its two edges both mean "stay put".
  void _updateTarget() {
    final y = widget.controller.pointerLocal.dy;
    int? insertion;
    double? boundary;
    for (var i = 0; i < widget.plugins.length; i++) {
      if (i == _fromIndex) continue;
      final rect = _slotRect(i);
      if (rect == null) continue;
      if (y < rect.center.dy) {
        insertion = i;
        boundary = rect.top;
        break;
      }
      insertion = i + 1;
      boundary = rect.bottom;
    }
    if (insertion == null) return; // nothing measured yet
    if (insertion != _insertion) HapticFeedback.selectionClick();
    setState(() {
      _insertion = insertion!;
      _boundaryY = boundary;
    });
  }

  /// Called by the controller on release: commits the move, if any.
  void _commit() {
    _updateTarget();
    if (_insertion == _fromIndex || _insertion == _fromIndex + 1) return;
    widget.onReorder(_fromIndex, _insertion);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final dragged = widget.plugins[_fromIndex];
    final finger = widget.controller.pointerLocal;
    final boundary = _boundaryY;

    return IgnorePointer(
      child: Stack(children: [
        if (boundary != null)
          Positioned(
            left: 8,
            right: 8,
            top: boundary - RackReorderInPlace.zoneHeight / 2,
            height: RackReorderInPlace.zoneHeight,
            child: const _GapRow(),
          ),
        if (widget.showFloatingRow)
          Positioned(
          left: 8,
          right: 8,
          top: finger.dy - RackReorderView.rowHeight / 2,
          height: RackReorderView.rowHeight,
          child: Opacity(
            opacity: 0.6,
            child: _ModuleRow(
              icon: widget.iconFor(dragged),
              name: gfpaSlotHeaderName(l10n, dragged),
              lifted: true,
            ),
          ),
        ),
      ]),
    );
  }
}

/// One collapsed module: its header icon and name.
class _ModuleRow extends StatelessWidget {
  const _ModuleRow({required this.icon, required this.name, this.lifted = false});

  final IconData icon;
  final String name;

  /// True for the held module, drawn raised and outlined.
  final bool lifted;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.grey[900],
      elevation: lifted ? 10 : 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: lifted ? Colors.deepPurpleAccent : Colors.white12,
          width: lifted ? 2 : 1,
        ),
      ),
      child: Row(children: [
        const SizedBox(width: 12),
        const Icon(Icons.drag_handle, color: Colors.white38, size: 20),
        const SizedBox(width: 12),
        Icon(icon, color: Colors.deepPurpleAccent, size: 18),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            name,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 14,
              color: Colors.white70,
            ),
          ),
        ),
      ]),
    );
  }
}

/// The empty slot where the held module will land.
class _GapRow extends StatelessWidget {
  const _GapRow();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.deepPurpleAccent.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Colors.deepPurpleAccent.withValues(alpha: 0.6),
          width: 1.5,
        ),
      ),
    );
  }
}
