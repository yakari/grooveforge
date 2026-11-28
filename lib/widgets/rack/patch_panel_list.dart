import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../patch_cable_routing.dart';

import '../../models/plugin_instance.dart';
import 'rack_reorder.dart';
import 'slot_back_panel_widget.dart';

// ─── Patch view panels ───────────────────────────────────────────────────────

/// The back panels of the patch view, in a non-lazy column: every jack stays
/// mounted, so every cable can always be drawn.
///
/// While a module is moved here, its panel is lifted out of the column and
/// follows the finger above the others, jacks and all. It keeps its
/// GlobalKey, so it is the same element (same state, same jack keys) moved
/// in the tree, and the cable overlay, which reads the jacks' positions on
/// screen at every paint, draws its cables following it. A spacer of the
/// same height holds its old place in the column.
///
/// With the "fold the rack while moving a module" preference on, every panel
/// takes its folded form for the length of the drag. The front view folds
/// into rows with no jacks; here the folded panels keep theirs, smaller, so
/// the cables still have somewhere to plug in and follow the move.
class PatchPanelList extends StatefulWidget {
  /// Creates the patch view's panel list for [plugins], in rack order.
  const PatchPanelList({
    super.key,
    required this.cableLanes,
    required this.cableFocus,
    required this.plugins,
    required this.scrollController,
    required this.reorder,
    required this.backSlotKeys,
    required this.jackKeys,
    required this.onFlipToFront,
    this.foldAllWhileDragging,
  });

  /// Whether every panel folds while a module is moved: the preference,
  /// read when a drag starts.
  final bool Function()? foldAllWhileDragging;

  /// The rack's modules, in order.
  final List<PluginInstance> plugins;

  /// Lanes the cables need: the panels leave that gutter free on their
  /// right, for the cables to run in (see patch_cable_routing.dart).
  final ValueListenable<int> cableLanes;

  /// The module whose cables are in focus; a tap on a panel's name sets or
  /// clears it.
  final ValueNotifier<String?> cableFocus;

  /// The rack's scroll controller, shared with the cable overlay.
  final ScrollController scrollController;

  /// The module drag in progress, if any.
  final RackReorderController reorder;

  /// Key of each back panel, by module id, for the reorder overlay.
  final Map<String, GlobalKey> backSlotKeys;

  /// Keys of the jacks, shared with the cable overlay.
  final Map<String, GlobalKey> jackKeys;

  /// Flips the rack back to the front panels.
  final VoidCallback onFlipToFront;

  @override
  State<PatchPanelList> createState() => PatchPanelListState();
}

class PatchPanelListState extends State<PatchPanelList> {
  RackLift? _lift;

  /// The module held while every panel is folded, or null.
  String? _foldedFor;

  double get _scroll => widget.scrollController.hasClients
      ? widget.scrollController.offset
      : 0;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      controller: widget.scrollController,
      padding: const EdgeInsets.only(bottom: 88),
      // Rebuilt only when a module drag starts or ends, the cables need more
      // or fewer lanes, or the focus moves; the lifted panel's position is
      // updated by its own builder on every move.
      child: ListenableBuilder(
        listenable: Listenable.merge(
            [widget.reorder.held, widget.cableLanes, widget.cableFocus]),
        builder: (context, _) {
          final held = widget.reorder.held.value;
          final gutter = cableGutterWidth(widget.cableLanes.value);
          final focus = widget.cableFocus.value;
          if (held == null) {
            _lift = null;
            _endFoldAll();
          } else if (_foldedFor == null &&
              _lift?.slotId != held &&
              (widget.foldAllWhileDragging?.call() ?? false)) {
            // Fold first, lift once the folded rack is laid out.
            _foldedFor = held;
            WidgetsBinding.instance
                .addPostFrameCallback((_) => _liftFolded(held));
          } else if (_foldedFor == null && _lift?.slotId != held) {
            _lift = RackLift.measure(
                widget.reorder, held, widget.backSlotKeys[held]);
          }
          final foldAll = _foldedFor != null;
          final lift = _lift;
          Widget? lifted;
          final column = <Widget>[];
          for (final plugin in widget.plugins) {
            final panel = SlotBackPanelWidget(
              key: widget.backSlotKeys.putIfAbsent(plugin.id, GlobalKey.new),
              plugin: plugin,
              jackKeys: widget.jackKeys,
              onFlipToFront: widget.onFlipToFront,
              focused: focus == plugin.id,
              onNameTap: () => widget.cableFocus.value =
                  focus == plugin.id ? null : plugin.id,
              forceFolded: foldAll,
            );
            if (lift != null && plugin.id == lift.slotId) {
              column.add(SizedBox(
                  key: ValueKey('back:${plugin.id}'), height: lift.height));
              lifted = _buildLifted(lift, panel, gutter);
            } else {
              column.add(KeyedSubtree(
                  key: ValueKey('back:${plugin.id}'), child: panel));
            }
          }
          return Stack(clipBehavior: Clip.none, children: [
            Padding(
              padding: EdgeInsets.only(right: gutter),
              child: Column(children: column),
            ),
            if (lifted != null) lifted,
          ]);
        },
      ),
    );
  }

  /// Once every panel is folded, scrolls the held one under the finger,
  /// then lifts it, held by its middle. Folding shrinks the rack above the
  /// finger, so without the scroll the finger would end up over another
  /// module.
  void _liftFolded(String held) {
    if (!mounted || _foldedFor != held) return;
    final box = widget.backSlotKeys[held]?.currentContext?.findRenderObject()
        as RenderBox?;
    if (box == null || !box.hasSize) return;
    final reorder = widget.reorder;
    final top = reorder.toLocal(box.localToGlobal(Offset.zero)).dy;
    final height = box.size.height;
    final scroll = widget.scrollController;
    if (scroll.hasClients) {
      final position = scroll.position;
      final drift = top + height / 2 - reorder.pointerLocal.dy;
      scroll.jumpTo((position.pixels + drift)
          .clamp(position.minScrollExtent, position.maxScrollExtent));
    }
    setState(() =>
        _lift = RackLift(slotId: held, height: height, grab: height / 2));
  }

  /// After a drag with every panel folded: unfolds them, and brings the
  /// moved module back into view, since the full rack is much taller.
  void _endFoldAll() {
    final moved = _foldedFor;
    if (moved == null) return;
    _foldedFor = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = widget.backSlotKeys[moved]?.currentContext;
      if (!mounted || context == null) return;
      Scrollable.ensureVisible(
        context,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        alignmentPolicy: ScrollPositionAlignmentPolicy.explicit,
        alignment: 0.1,
      );
    });
  }

  /// The lifted panel, placed under the finger on every move and every
  /// scroll step, above the others.
  Widget _buildLifted(RackLift lift, Widget panel, double gutter) {
    return ListenableBuilder(
      listenable:
          Listenable.merge([widget.reorder, widget.scrollController]),
      builder: (context, child) => Positioned(
        left: 0,
        right: gutter,
        top: widget.reorder.pointerLocal.dy + _scroll - lift.grab,
        child: child!,
      ),
      child: RackLiftedPanel(child: panel),
    );
  }
}
