import 'package:flutter/material.dart';

import '../../models/plugin_instance.dart';
import 'rack_reorder.dart';
import 'slot_back_panel_widget.dart';

// ─── Patch view panels ───────────────────────────────────────────────────────

/// Where a lifted back panel sat when it was picked up, in scroll-content
/// coordinates, and where the finger held it.
class _Lift {
  const _Lift({required this.slotId, required this.height, required this.grab});

  final String slotId;

  /// The panel's height, kept by a spacer in its old place.
  final double height;

  /// Distance from the panel's top to the finger.
  final double grab;
}

/// The back panels of the patch view, in a non-lazy column: every jack stays
/// mounted, so every cable can always be drawn.
///
/// While a module is moved here, its panel is lifted out of the column and
/// follows the finger above the others, jacks and all. It keeps its
/// GlobalKey, so it is the same element (same state, same jack keys) moved
/// in the tree, and the cable overlay, which reads the jacks' positions on
/// screen at every paint, draws its cables following it. A spacer of the
/// same height holds its old place in the column.
class PatchPanelList extends StatefulWidget {
  /// Creates the patch view's panel list for [plugins], in rack order.
  const PatchPanelList({
    super.key,
    required this.plugins,
    required this.scrollController,
    required this.reorder,
    required this.backSlotKeys,
    required this.jackKeys,
    required this.onFlipToFront,
  });

  /// The rack's modules, in order.
  final List<PluginInstance> plugins;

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
  _Lift? _lift;

  double get _scroll => widget.scrollController.hasClients
      ? widget.scrollController.offset
      : 0;

  /// Measures the panel of [slotId] where it sits now, before it is lifted
  /// (the layout read is the last frame's, still the column's).
  _Lift? _measure(String slotId) {
    final box = widget.backSlotKeys[slotId]?.currentContext?.findRenderObject()
        as RenderBox?;
    if (box == null || !box.hasSize) return null;
    final top = widget.reorder.toLocal(box.localToGlobal(Offset.zero)).dy;
    return _Lift(
      slotId: slotId,
      height: box.size.height,
      grab: widget.reorder.pointerLocal.dy - top,
    );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      controller: widget.scrollController,
      padding: const EdgeInsets.only(bottom: 88),
      // Rebuilt only when a module drag starts or ends; the lifted panel's
      // position is updated by its own builder on every move.
      child: ValueListenableBuilder<String?>(
        valueListenable: widget.reorder.held,
        builder: (context, held, _) {
          if (held == null) {
            _lift = null;
          } else if (_lift?.slotId != held) {
            _lift = _measure(held);
          }
          final lift = _lift;
          Widget? lifted;
          final column = <Widget>[];
          for (final plugin in widget.plugins) {
            final panel = SlotBackPanelWidget(
              key: widget.backSlotKeys.putIfAbsent(plugin.id, GlobalKey.new),
              plugin: plugin,
              jackKeys: widget.jackKeys,
              onFlipToFront: widget.onFlipToFront,
            );
            if (lift != null && plugin.id == lift.slotId) {
              column.add(SizedBox(
                  key: ValueKey('back:${plugin.id}'), height: lift.height));
              lifted = _buildLifted(lift, panel);
            } else {
              column.add(KeyedSubtree(
                  key: ValueKey('back:${plugin.id}'), child: panel));
            }
          }
          return Stack(clipBehavior: Clip.none, children: [
            Column(children: column),
            if (lifted != null) lifted,
          ]);
        },
      ),
    );
  }

  /// The lifted panel, placed under the finger on every move and every
  /// scroll step, see-through and raised above the others.
  Widget _buildLifted(_Lift lift, Widget panel) {
    return ListenableBuilder(
      listenable:
          Listenable.merge([widget.reorder, widget.scrollController]),
      builder: (context, child) => Positioned(
        left: 0,
        right: 0,
        top: widget.reorder.pointerLocal.dy + _scroll - lift.grab,
        child: child!,
      ),
      child: IgnorePointer(
        child: Opacity(
          opacity: 0.8,
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              boxShadow: const [
                BoxShadow(color: Colors.black54, blurRadius: 16),
              ],
            ),
            child: panel,
          ),
        ),
      ),
    );
  }
}
