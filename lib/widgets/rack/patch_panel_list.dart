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
  });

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
          } else if (_lift?.slotId != held) {
            _lift = RackLift.measure(
                widget.reorder, held, widget.backSlotKeys[held]);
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
              focused: focus == plugin.id,
              onNameTap: () => widget.cableFocus.value =
                  focus == plugin.id ? null : plugin.id,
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
