import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../services/looper_engine.dart';
import 'looper_back_panel.dart';
import 'looper_panel.dart';

// ── Design tokens (the looper's own, as on its panel) ────────────────────────

const _kBg = Color(0xFF15151F);
const _kBorder = Color(0xFF2A2A3F);
const _kHandle = Color(0xFF55557A);
const _kLabel = Color(0xFF8888AA);

/// Height of the strip that stays free for the rack under a drawer pulled
/// as far as it goes: enough to see a module header and tap back into it.
const double _kRackStrip = 64;

/// Height of the drag handle under the drawer.
const double _kHandleHeight = 22;

/// Height under which a drawer let go of closes instead of staying open.
const double _kCloseBelow = 80;

/// The three heights a drawer settles at once let go of, as the spec's
/// "notches": closed (the bar alone), half the room, or nearly all of it
/// (only [_kRackStrip] of rack left).
enum LooperDrawerNotch {
  /// Only the bar shows.
  closed,

  /// The drawer takes half of the room under the bar.
  half,

  /// The drawer takes everything but the strip kept for the rack.
  nearlyFull,
}

/// The project's MIDI Looper, always there under the transport bar, above
/// the rack ([child]).
///
/// The looper is not a rack module: every project has one, used or not. It
/// shows as a one-line bar ([LooperBarRow]) whose chevron opens a drawer
/// with the looper's whole interface. The drawer:
/// - pushes the rack down rather than covering it, so whatever plays in
///   the rack (a keyboard to record from) stays reachable under it;
/// - is resized with the handle at its bottom, and settles at one of three
///   heights ([LooperDrawerNotch]) when let go;
/// - never takes the whole screen: a strip of rack always stays at the
///   bottom, and the handle there says "Back to the rack" once the drawer
///   is nearly full.
///
/// The same widget serves phone and desktop: on a wide screen the drawer
/// reads as a resizable split between the looper and the rack.
///
/// With [barHidden] (the transport's fold button in compact display) the
/// bar and the drawer fold away and the rack takes all the room.
class LooperDock extends StatefulWidget {
  /// The rack, shown under the bar and its drawer.
  final Widget child;

  /// Whether the bar is folded away with the other bars under the
  /// transport (compact display only).
  final bool barHidden;

  /// Creates the dock above [child].
  const LooperDock({super.key, required this.child, this.barHidden = false});

  @override
  State<LooperDock> createState() => _LooperDockState();
}

class _LooperDockState extends State<LooperDock> {
  /// The drawer's height while open, in pixels; null while closed.
  double? _height;

  /// The notch the drawer opens at from the bar's chevron: the last one it
  /// settled at, half to begin with.
  LooperDrawerNotch _reopenAt = LooperDrawerNotch.half;

  /// The room the drawer may take in [room] under the bar: all of it but
  /// the handle and the rack's strip.
  double _maxHeight(double room) =>
      (room - _kHandleHeight - _kRackStrip).clamp(0, double.infinity);

  /// The drawer height of [notch] in a dock with [room] under the bar.
  double? _heightOf(LooperDrawerNotch notch, double room) => switch (notch) {
    LooperDrawerNotch.closed => null,
    LooperDrawerNotch.half => _maxHeight(room) / 2,
    LooperDrawerNotch.nearlyFull => _maxHeight(room),
  };

  /// The notch closest to the drawer's current height.
  LooperDrawerNotch _nearestNotch(double room) {
    final height = _height;
    if (height == null || height < _kCloseBelow) {
      return LooperDrawerNotch.closed;
    }
    final half = _maxHeight(room) / 2;
    final full = _maxHeight(room);
    return (height - half).abs() <= (height - full).abs()
        ? LooperDrawerNotch.half
        : LooperDrawerNotch.nearlyFull;
  }

  /// Opens the drawer at its last notch, or closes it.
  void _toggle(double room) {
    setState(() {
      _height = _height == null ? _heightOf(_reopenAt, room) : null;
    });
  }

  /// Follows the handle as it is dragged by [dy] pixels.
  void _drag(double dy, double room) {
    setState(() {
      final current = _height ?? 0;
      _height = (current + dy).clamp(0, _maxHeight(room));
    });
  }

  /// Settles the drawer at its nearest notch once the handle is let go.
  void _settle(double room) {
    final notch = _nearestNotch(room);
    setState(() {
      _height = _heightOf(notch, room);
      if (notch != LooperDrawerNotch.closed) _reopenAt = notch;
    });
  }

  /// The room under the bar at the last layout, for the bar's chevron.
  double _room = 0;

  @override
  Widget build(BuildContext context) {
    if (widget.barHidden) return widget.child;
    final l10n = AppLocalizations.of(context)!;
    return Column(
      children: [
        _bar(l10n, _height != null),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) =>
                _underBar(l10n, constraints.maxHeight),
          ),
        ),
      ],
    );
  }

  /// What is under the bar, [room] pixels high: the drawer and its handle
  /// when open, then the rack.
  Widget _underBar(AppLocalizations l10n, double room) {
    _room = room;
    // The room can shrink (a phone turned, a keyboard shown): an open
    // drawer never squeezes the rack's strip.
    final height = _height?.clamp(0.0, _maxHeight(room));
    final open = height != null;
    final nearlyFull = open && height >= _maxHeight(room) - 1;

    return Column(
      children: [
        if (open) ...[
          SizedBox(height: height, child: const _LooperDrawer()),
          _DrawerHandle(
            l10n: l10n,
            nearlyFull: nearlyFull,
            onDrag: (dy) => _drag(dy, room),
            onDragEnd: () => _settle(room),
            onBackToRack: () => setState(() => _height = null),
          ),
        ],
        Expanded(child: widget.child),
      ],
    );
  }

  /// The looper's bar, with the chevron that opens or closes the drawer.
  Widget _bar(AppLocalizations l10n, bool open) {
    return Container(
      color: _kBg,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Divider(height: 1, color: _kBorder),
          LooperBarRow(
            trailing: IconButton(
              tooltip: open ? l10n.looperDrawerClose : l10n.looperDrawerOpen,
              // As tight as a touch target allows: a phone's bar is full.
              constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
              padding: EdgeInsets.zero,
              icon: Icon(
                open ? Icons.expand_less : Icons.expand_more,
                color: Colors.white70,
              ),
              onPressed: () => _toggle(_room),
            ),
          ),
        ],
      ),
    );
  }
}

/// What the open drawer holds: the looper's panel, and its settings (what
/// it listens to, what keeps it from recording) in a second tab.
class _LooperDrawer extends StatelessWidget {
  const _LooperDrawer();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ColoredBox(
      color: _kBg,
      child: DefaultTabController(
        length: 2,
        child: Column(
          children: [
            TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelColor: Colors.white,
              unselectedLabelColor: _kLabel,
              dividerColor: _kBorder,
              tabs: [
                Tab(height: 36, text: l10n.looperDrawerTabLoops),
                Tab(height: 36, text: l10n.looperDrawerTabSettings),
              ],
            ),
            const Expanded(
              child: TabBarView(
                children: [
                  SingleChildScrollView(child: LooperPanel()),
                  SingleChildScrollView(
                    padding: EdgeInsets.all(12),
                    child: LooperBackPanel(slotId: kProjectLooperId),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The bar under the open drawer: dragged, it resizes the drawer; once the
/// drawer is nearly full, it also offers the way back to the rack.
class _DrawerHandle extends StatelessWidget {
  /// Labels for the tooltip and the "back to the rack" button.
  final AppLocalizations l10n;

  /// Whether the drawer takes all the room it may.
  final bool nearlyFull;

  /// Called with the vertical distance the handle moved.
  final ValueChanged<double> onDrag;

  /// Called when the handle is let go.
  final VoidCallback onDragEnd;

  /// Closes the drawer.
  final VoidCallback onBackToRack;

  const _DrawerHandle({
    required this.l10n,
    required this.nearlyFull,
    required this.onDrag,
    required this.onDragEnd,
    required this.onBackToRack,
  });

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.resizeRow,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragUpdate: (d) => onDrag(d.delta.dy),
        onVerticalDragEnd: (_) => onDragEnd(),
        // A tap on the handle of a full drawer goes back to the rack.
        onTap: nearlyFull ? onBackToRack : null,
        child: Tooltip(
          message: l10n.looperDrawerResize,
          child: Container(
            height: _kHandleHeight,
            decoration: const BoxDecoration(
              color: _kBg,
              border: Border(bottom: BorderSide(color: _kBorder)),
            ),
            alignment: Alignment.center,
            child: nearlyFull ? _backToRack() : _grip(),
          ),
        ),
      ),
    );
  }

  /// The grip: a short rounded bar, as on a bottom sheet.
  Widget _grip() => Container(
    width: 36,
    height: 4,
    decoration: BoxDecoration(
      color: _kHandle,
      borderRadius: BorderRadius.circular(2),
    ),
  );

  /// "Back to the rack", with an arrow pointing down to it.
  Widget _backToRack() => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Icon(Icons.keyboard_arrow_down, size: 16, color: _kLabel),
      const SizedBox(width: 4),
      Text(
        l10n.looperDrawerBackToRack,
        style: const TextStyle(color: _kLabel, fontSize: 11),
      ),
    ],
  );
}
