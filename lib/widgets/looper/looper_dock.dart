import 'package:flutter/material.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';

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

/// The share of the room a drawer opens at the first time: half, so the
/// rack (a keyboard to record from) stays in view under it.
const double _kFirstOpenShare = 0.5;

/// The project's MIDI Looper, always there under the transport bar, above
/// the rack ([child]).
///
/// The looper is not a rack module: every project has one, used or not. It
/// shows as a one-line bar ([LooperBarRow]) whose chevron opens a drawer
/// with the looper's whole interface. The drawer:
/// - pushes the rack down rather than covering it, so whatever plays in
///   the rack (a keyboard to record from) stays reachable under it;
/// - is resized with the handle at its bottom and stays where it is let
///   go (a drawer pushed nearly shut closes); it reopens at that height;
/// - never takes the whole screen: a strip of rack always stays at the
///   bottom, and the handle there says "Back to the rack" once the drawer
///   is as tall as it goes.
///
/// The bar stays on screen in every display, the transport folded or not:
/// it is how the loops are played live.
///
/// The same widget serves phone and desktop: on a wide screen the drawer
/// reads as a resizable split between the looper and the rack.
class LooperDock extends StatefulWidget {
  /// The rack, shown under the bar and its drawer.
  final Widget child;

  /// Creates the dock above [child].
  const LooperDock({super.key, required this.child});

  @override
  State<LooperDock> createState() => _LooperDockState();
}

class _LooperDockState extends State<LooperDock> {
  /// The drawer's height while open, in pixels; null while closed.
  double? _height;

  /// The share of the drawer's maximum height it reopens at from the bar's
  /// chevron: where it was last let go. A share rather than pixels, so a
  /// phone turned since keeps the same proportion.
  double _reopenShare = _kFirstOpenShare;

  /// The room the drawer may take in [room] under the bar: all of it but
  /// the handle and the rack's strip.
  double _maxHeight(double room) =>
      (room - _kHandleHeight - _kRackStrip).clamp(0, double.infinity);

  /// Opens the drawer where it was last let go, or closes it.
  void _toggle(double room) {
    setState(() {
      _height = _height == null ? _maxHeight(room) * _reopenShare : null;
    });
  }

  /// Follows the handle as it is dragged by [dy] pixels.
  void _drag(double dy, double room) {
    setState(() {
      final current = _height ?? 0;
      _height = (current + dy).clamp(0, _maxHeight(room));
    });
  }

  /// Once the handle is let go, the drawer stays where it is, unless it
  /// was pushed nearly shut: then it closes, and keeps its last height for
  /// the next opening.
  void _settle(double room) {
    final height = _height;
    if (height == null) return;
    setState(() {
      if (height < _kCloseBelow) {
        _height = null;
        return;
      }
      final max = _maxHeight(room);
      if (max > 0) _reopenShare = height / max;
    });
  }

  /// The room under the bar at the last layout, for the bar's chevron.
  double _room = 0;

  @override
  Widget build(BuildContext context) {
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
    final full = open && height >= _maxHeight(room) - 1;

    return Column(
      children: [
        if (open) ...[
          SizedBox(height: height, child: const _LooperDrawer()),
          _DrawerHandle(
            l10n: l10n,
            nearlyFull: full,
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
///
/// In compact display, the panel's explanations gather behind one "?" at
/// the end of the tab row ([GFHelpScope]) instead of each taking a line.
class _LooperDrawer extends StatelessWidget {
  const _LooperDrawer();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ColoredBox(
      color: _kBg,
      child: GFHelpScope(
        child: DefaultTabController(
          length: 2,
          child: Column(
            children: [
              _tabRow(l10n),
              const Expanded(
                child: TabBarView(
                  children: [
                    ScrollHinted(child: LooperPanel()),
                    ScrollHinted(
                      padding: EdgeInsets.all(12),
                      child: LooperBackPanel(slotId: kProjectLooperId),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The tabs, and the "?" that opens the explanations of what is shown.
  Widget _tabRow(AppLocalizations l10n) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: _kBorder)),
      ),
      child: Row(
        children: [
          Expanded(
            child: TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelColor: Colors.white,
              unselectedLabelColor: _kLabel,
              dividerColor: Colors.transparent,
              tabs: [
                Tab(height: 36, text: l10n.looperDrawerTabLoops),
                Tab(height: 36, text: l10n.looperDrawerTabSettings),
              ],
            ),
          ),
          GFHelpScopeButton(tooltip: l10n.rackHelpTooltip),
          const SizedBox(width: 8),
        ],
      ),
    );
  }
}

/// A scrolling page of the drawer that shows when there is more below.
///
/// A drawer is often shorter than what it holds, and a phone shows no
/// scrollbar until it is touched: the bar is always drawn here, and while
/// content is hidden below, the page's bottom edge fades out under a
/// "more below" arrow that scrolls down a page when tapped.
class ScrollHinted extends StatefulWidget {
  /// What scrolls.
  final Widget child;

  /// Space around [child], inside the scrolling area.
  final EdgeInsetsGeometry? padding;

  /// Creates the page around [child].
  const ScrollHinted({super.key, required this.child, this.padding});

  @override
  State<ScrollHinted> createState() => _ScrollHintedState();
}

class _ScrollHintedState extends State<ScrollHinted> {
  final ScrollController _controller = ScrollController();

  /// Whether content is hidden below the visible part.
  bool _moreBelow = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Reads whether anything is left below from the scroll [metrics].
  bool _onMetrics(ScrollMetrics metrics) {
    // A few pixels of slack: a rounding error is not "more".
    final more = metrics.extentAfter > 4;
    if (more != _moreBelow) setState(() => _moreBelow = more);
    return false;
  }

  /// Scrolls down by most of a page, keeping a little of the last one in
  /// view so the eye finds its place.
  void _scrollDown() {
    final position = _controller.position;
    final target = (position.pixels + position.viewportDimension * 0.8)
        .clamp(0.0, position.maxScrollExtent);
    _controller.animateTo(
      target,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return NotificationListener<ScrollMetricsNotification>(
      // Fired when the content's size changes (a tab opened, a track
      // added) without the user scrolling.
      onNotification: (n) => _onMetrics(n.metrics),
      child: NotificationListener<ScrollNotification>(
        onNotification: (n) => _onMetrics(n.metrics),
        child: Stack(
          children: [
            Scrollbar(
              controller: _controller,
              thumbVisibility: true,
              child: SingleChildScrollView(
                controller: _controller,
                padding: widget.padding,
                child: widget.child,
              ),
            ),
            if (_moreBelow) _moreHint(l10n),
          ],
        ),
      ),
    );
  }

  /// The fade at the bottom edge and its arrow.
  Widget _moreHint(AppLocalizations l10n) {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // The fade lets touches through to what is under it.
          IgnorePointer(
            child: Container(
              height: 24,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [_kBg.withValues(alpha: 0), _kBg],
                ),
              ),
            ),
          ),
          ColoredBox(
            color: _kBg,
            child: Center(
              child: IconButton(
                tooltip: l10n.looperDrawerMoreBelow,
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minHeight: 28),
                padding: EdgeInsets.zero,
                icon: const Icon(Icons.keyboard_double_arrow_down, size: 18),
                color: _kLabel,
                onPressed: _scrollDown,
              ),
            ),
          ),
        ],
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
