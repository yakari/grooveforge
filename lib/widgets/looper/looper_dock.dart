import 'package:flutter/material.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../services/looper_engine.dart';
import 'looper_back_panel.dart';
import 'looper_grid.dart';
import 'looper_song_view.dart';
import 'looper_panel.dart';
import 'midi_import_page.dart';
import 'play_strip.dart';

// ── Design tokens (the looper's own, as on its panel) ────────────────────────

const _kBg = Color(0xFF15151F);
const _kBorder = Color(0xFF2A2A3F);
const _kLabel = Color(0xFF8888AA);

/// The Rack | Looper switch's colour, as the transport's own chevron.
const _kSwitchAccent = Color(0xFFFFB74D);

/// The two full views under the transport: the rack, or the looper.
enum LooperDockView {
  /// The rack, under the looper's bar.
  rack,

  /// The looper's page, with the play strip at its bottom.
  looper,
}

/// The project's MIDI Looper, always there under the transport bar, above
/// the rack ([child]).
///
/// The looper is not a rack module: every project has one, used or not. It
/// shows as a one-line bar ([LooperBarRow]), always on screen: it is how
/// the loops are played live. A switch at the end of the bar shows one of
/// the full views, as mobile music apps switch between their tracks and
/// their instrument:
///
/// - the rack, its modules' faces;
/// - the rack's cables ([patchView]): its modules' backs, where they are
///   wired (the switch used to sit in the app bar, far from the rest);
/// - the looper, with the room it needs, and a play strip at its bottom
///   ([LooperPlayStrip]) that plays an instrument of the rack, so a take
///   is recorded while the looper shows.
///
/// The hidden rack stays built, so it keeps its state (scroll position,
/// open panels, held notes). Phone, tablet and desktop work the same way:
/// a split of the screen, tried first, squeezed both the rack and the
/// looper, and a page a line too tall for its half hid that line.
class LooperDock extends StatefulWidget {
  /// The rack, shown in the rack view.
  final Widget child;

  /// Where the play strip's notes go, as a controller's would; null leaves
  /// the play strip out.
  final MidiMessageSink? onPlayStripMidi;

  /// The view shown, for a screen that adapts to it (the rack's "add a
  /// module" button hides on the looper's view); the dock keeps its own
  /// when null.
  final ValueNotifier<LooperDockView>? view;

  /// Whether the rack shows its modules' backs, with their cables; null
  /// leaves the cables out of the switch.
  final ValueNotifier<bool>? patchView;

  /// Called before the switch turns the rack around, with whether it goes
  /// to the backs (the rack screen logs the rack's state then).
  final ValueChanged<bool>? onPatchViewSwitch;

  /// Brings the module of a slot id into view on the rack, after the dock
  /// has switched to it: how the looper's page sends the user to a
  /// generator's own panel ([LooperShowSlot]). Null: the rack is shown
  /// without scrolling to it.
  final ValueChanged<String>? onShowSlot;

  /// Creates the dock above [child].
  const LooperDock({
    super.key,
    required this.child,
    this.onPlayStripMidi,
    this.view,
    this.patchView,
    this.onPatchViewSwitch,
    this.onShowSlot,
  });

  @override
  State<LooperDock> createState() => _LooperDockState();
}

class _LooperDockState extends State<LooperDock> {
  /// The view, when no [LooperDock.view] is given.
  final ValueNotifier<LooperDockView> _ownView = ValueNotifier(
    LooperDockView.rack,
  );

  /// The notifier in use: the screen's, or the dock's own.
  ValueNotifier<LooperDockView> get _view => widget.view ?? _ownView;

  @override
  void dispose() {
    _ownView.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ListenableBuilder(
      listenable: Listenable.merge([
        _view,
        if (widget.patchView != null) widget.patchView!,
      ]),
      builder: (context, _) {
        final view = _view.value;
        return Column(
          children: [
            _bar(l10n, view),
            Expanded(child: _views(view)),
          ],
        );
      },
    );
  }

  /// The two full views. The hidden rack stays built (and keeps its
  /// state); the hidden looper page is not built at all.
  Widget _views(LooperDockView view) {
    final onLooper = view == LooperDockView.looper;
    return IndexedStack(
      index: onLooper ? 1 : 0,
      sizing: StackFit.expand,
      children: [
        widget.child,
        if (onLooper)
          LooperShowSlot(
            show: _showSlot,
            child: _LooperPage(onPlayStripMidi: widget.onPlayStripMidi),
          )
        else
          const SizedBox.shrink(),
      ],
    );
  }

  /// The looper's bar, ending with the Rack | Looper switch.
  Widget _bar(AppLocalizations l10n, LooperDockView view) {
    return Container(
      color: _kBg,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Divider(height: 1, color: _kBorder),
          LooperBarRow(trailing: _viewSwitch(l10n, view)),
        ],
      ),
    );
  }

  /// The switch: Rack, Cables (when the screen has a patch view) and
  /// Looper, as icons, the one shown lit.
  Widget _viewSwitch(AppLocalizations l10n, LooperDockView view) {
    final patch = widget.patchView;
    final onRack = view == LooperDockView.rack;
    final backs = patch?.value ?? false;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: _kSwitchAccent.withValues(alpha: 0.4)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _switchButton(
            lit: onRack && !backs,
            icon: Icons.view_agenda_outlined,
            tooltip: l10n.looperViewRack,
            onTap: () => _show(LooperDockView.rack, backs: false),
          ),
          if (patch != null)
            _switchButton(
              lit: onRack && backs,
              icon: Icons.cable_outlined,
              tooltip: l10n.looperViewCables,
              onTap: () => _show(LooperDockView.rack, backs: true),
            ),
          _switchButton(
            lit: !onRack,
            icon: Icons.grid_view,
            tooltip: l10n.looperViewLooper,
            onTap: () => _show(LooperDockView.looper),
          ),
        ],
      ),
    );
  }

  /// Switches to the rack's faces and brings the module [slotId] into view.
  void _showSlot(String slotId) {
    _show(LooperDockView.rack, backs: false);
    widget.onShowSlot?.call(slotId);
  }

  /// Shows [view]; for the rack, its backs (cables) when [backs] says so.
  /// The looper leaves the rack turned as it was.
  void _show(LooperDockView view, {bool? backs}) {
    final patch = widget.patchView;
    if (patch != null && backs != null && patch.value != backs) {
      widget.onPatchViewSwitch?.call(backs);
      patch.value = backs;
    }
    _view.value = view;
  }

  /// One button of the switch, filled while [lit].
  Widget _switchButton({
    required bool lit,
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Semantics(
      selected: lit,
      child: Tooltip(
        message: tooltip,
        child: InkWell(
          onTap: onTap,
          child: Container(
            width: 40,
            height: 34,
            color: lit ? _kSwitchAccent : Colors.transparent,
            alignment: Alignment.center,
            child: Icon(icon, size: 18, color: lit ? _kBg : _kSwitchAccent),
          ),
        ),
      ),
    );
  }
}

/// The looper's view: its interface, and the play strip at the bottom to
/// record from an instrument of the rack.
class _LooperPage extends StatelessWidget {
  /// Where the play strip's notes go; null leaves the strip out.
  final MidiMessageSink? onPlayStripMidi;

  const _LooperPage({required this.onPlayStripMidi});

  @override
  Widget build(BuildContext context) {
    final sink = onPlayStripMidi;
    return Column(
      children: [
        const Expanded(child: _LooperTabs()),
        if (sink != null) LooperPlayStrip(onMidi: sink),
      ],
    );
  }
}

/// The looper's interface: its grid of clips ([LooperGrid]), and its
/// settings in a second tab (what the next take records, the MIDI pedal,
/// what it listens to and what keeps it from recording).
///
/// In compact display, the panel's explanations gather behind one "?" at
/// the end of the tab row ([GFHelpScope]) instead of each taking a line.
class _LooperTabs extends StatelessWidget {
  const _LooperTabs();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ColoredBox(
      color: _kBg,
      child: GFHelpScope(
        child: DefaultTabController(
          length: 3,
          child: Column(
            children: [
              _tabRow(l10n),
              const Expanded(
                child: TabBarView(
                  children: [
                    LooperScrollPage(child: LooperGrid()),
                    LooperScrollPage(child: LooperSongView()),
                    LooperScrollPage(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          LooperPanel(),
                          Padding(
                            padding: EdgeInsets.fromLTRB(12, 0, 12, 12),
                            child: LooperBackPanel(slotId: kProjectLooperId),
                          ),
                        ],
                      ),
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
                Tab(height: 36, text: l10n.looperTabGrid),
                Tab(height: 36, text: l10n.looperTabSong),
                Tab(height: 36, text: l10n.looperTabSettings),
              ],
            ),
          ),
          if (canImportMidiFiles) const _ImportMidiButton(),
          GFHelpScopeButton(tooltip: l10n.rackHelpTooltip),
          const SizedBox(width: 8),
        ],
      ),
    );
  }
}

/// The tab row's button that imports a MIDI file ([importMidiFile]), then
/// shows the song view: an imported song is read as a form first.
class _ImportMidiButton extends StatelessWidget {
  const _ImportMidiButton();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return IconButton(
      tooltip: l10n.midiImportButton,
      icon: const Icon(Icons.file_open_outlined, size: 20, color: _kLabel),
      onPressed: () {
        // Read now: the tab controller is this button's ancestor.
        final tabs = DefaultTabController.of(context);
        importMidiFile(context, onImported: () => tabs.animateTo(1));
      },
    );
  }
}

/// A scrolling page of the looper, its scrollbar always drawn so a page
/// taller than its room shows it has more.
///
/// Nothing is laid over the page's bottom edge: an arrow there (with a
/// fade) hid the very line it announced, on pages only a line too tall.
class LooperScrollPage extends StatefulWidget {
  /// What scrolls.
  final Widget child;

  /// Space around [child], inside the scrolling area.
  final EdgeInsetsGeometry? padding;

  /// Creates the page around [child].
  const LooperScrollPage({super.key, required this.child, this.padding});

  @override
  State<LooperScrollPage> createState() => _LooperScrollPageState();
}

class _LooperScrollPageState extends State<LooperScrollPage> {
  /// Shared by the scrollbar and the scroll view, so the bar can always
  /// be drawn.
  final ScrollController _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scrollbar(
      controller: _controller,
      thumbVisibility: true,
      child: SingleChildScrollView(
        controller: _controller,
        padding: widget.padding,
        child: widget.child,
      ),
    );
  }
}

/// Gives the looper's page a way back to a module of the rack: switches
/// the dock to the rack and scrolls the module [show] names into view. The
/// generator freeze sheet uses it for "Set its style in the rack".
class LooperShowSlot extends InheritedWidget {
  /// Shows the rack's module of a slot id.
  final ValueChanged<String> show;

  /// Gives [child] the way to the rack's modules.
  const LooperShowSlot({super.key, required this.show, required super.child});

  /// The nearest way to the rack's modules, or null outside a dock.
  static ValueChanged<String>? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LooperShowSlot>()?.show;

  @override
  bool updateShouldNotify(LooperShowSlot old) => old.show != show;
}
