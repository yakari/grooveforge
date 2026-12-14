import 'package:flutter/material.dart';

import '../services/audio_latency_monitor.dart';
import '../widgets/rehearsals_layer.dart';
import 'rack_screen.dart';
import 'rehearsals_screen.dart';

/// Hosts GrooveForge's two views: the rack and, laid over it, rehearsals.
///
/// Rehearsals used to be a second tab, and the bar switching between the two
/// cost about 80 px of height on a phone, rack included, for a view most
/// sessions never open. There is no bar any more: the rack opens rehearsals
/// from its project menu (or an icon when its bar has room) through
/// [RehearsalsLayer], and the rehearsal screens close it with their back arrow.
///
/// The two are kept alive together in an [IndexedStack] rather than swapped.
/// [RackScreen] owns live audio state, per-slot FluidSynth instances and VST
/// plugin handles; disposing it whenever rehearsals open would tear the audio
/// graph down.
///
/// Rehearsals keep their own [Navigator]. Opening a tune used to push over the
/// whole app, which meant leaving a rehearsal to glance at the rack — losing
/// the open tune, its transport and its engine. Nested, the tune is a route
/// *inside* the rehearsals view: going back to the rack leaves it standing,
/// and opening rehearsals again lands on it exactly as it was.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  /// Whether the rehearsals view is showing over the rack.
  final ValueNotifier<bool> _rehearsalsVisible = ValueNotifier(false);

  /// The rehearsals view's own navigation stack.
  ///
  /// Held here so the system back button can pop a tune before it closes the
  /// view — without this, back from an open tune would leave rehearsals.
  final GlobalKey<NavigatorState> _rehearsalNav = GlobalKey<NavigatorState>();

  /// Keeps the rack screen alive across rebuilds of the shell.
  final GlobalKey _rackKey = GlobalKey();

  /// Whether the rack is showing its back panel.
  ///
  /// Owned here rather than inside the rack so a system back gesture can close
  /// the patch view. Leaving it took finding the same small icon again, which
  /// is the one thing every other screen lets you do with a swipe.
  final ValueNotifier<bool> _rackPatchView = ValueNotifier(false);

  /// Whether the system may handle a back gesture itself.
  ///
  /// False while rehearsals are showing or the rack shows its back panel: both
  /// are views rather than routes of the root navigator, so nothing else would
  /// close them. True otherwise, which matters more than it looks: the system
  /// then pops whatever route is actually on top. A route pushed above the
  /// shell — Preferences, the latency probe — is popped by the navigator that
  /// owns it, and this shell never hears about it; at the root, back sends the
  /// app to the background as Android expects.
  bool get _canPop => !(_rehearsalsVisible.value || _rackPatchView.value);

  /// Handles a back gesture the shell kept for itself (see [_canPop]).
  ///
  /// In rehearsals, back walks their own stack first — a document, the share
  /// screen, then the open tune — and only closes the view from the tune list.
  /// The nested navigator gets no back gesture of its own: the system sends
  /// it to the root navigator, whose top route is this shell.
  void _handleBack() {
    if (_rehearsalsVisible.value) {
      _backInRehearsals();
      return;
    }
    _rackPatchView.value = false;
  }

  /// Pops the rehearsals stack, or goes back to the rack from its first page.
  Future<void> _backInRehearsals() async {
    final nav = _rehearsalNav.currentState;
    if (nav != null && nav.canPop()) {
      // maybePop rather than pop: a route in there may ask to stay (a take
      // being recorded, an unsaved field).
      await nav.maybePop();
      return;
    }
    _rehearsalsVisible.value = false;
  }

  @override
  void initState() {
    super.initState();
    // Both are values, not routes, so nothing else would rebuild the shell
    // when they change — and the IndexedStack and [_canPop] would go stale.
    _rehearsalsVisible.addListener(_refreshAfterFrame);
    _rackPatchView.addListener(_refreshAfterFrame);

    // Watch the output path for as long as the app is up. Started here rather
    // than from a screen because the indicator lives in more than one, and a
    // latch taken while the rack was on screen still matters in Rehearsals.
    AudioLatencyMonitor.instance.start();
  }

  /// Rebuilds after the current frame rather than inside it.
  ///
  /// The rack flips the patch view from a listener, during a build. Calling
  /// setState there marks an element that is not yet in the tree, which trips
  /// `_elements.contains(element)` and paints the screen red. One frame of
  /// staleness costs nothing — no back gesture arrives inside a single frame.
  void _refreshAfterFrame() {
    if (!mounted) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _rehearsalsVisible.removeListener(_refreshAfterFrame);
    _rackPatchView.removeListener(_refreshAfterFrame);
    _rehearsalsVisible.dispose();
    _rackPatchView.dispose();
    super.dispose();
  }

  /// Strips Android's predictive-back page transition from a theme.
  ///
  /// That transition is what draws the peel-away preview while a back swipe is
  /// in progress, and it does so by listening for the gesture itself — a route
  /// claims the swipe whenever it is the top of *its own* navigator. With the
  /// rehearsals view hidden, an open tune is still the top of its navigator,
  /// and would answer a swipe made on the rack, closing itself where nobody
  /// could see it.
  ///
  /// Without the transition the rehearsal routes make no such claim, and the
  /// gesture takes the ordinary route: the shell decides. The cost is the
  /// drag-along preview in rehearsals; the animation it falls back to is the
  /// one Android itself uses for every non-gesture navigation.
  ThemeData _withoutPredictiveBack(ThemeData base) {
    final builders = Map<TargetPlatform, PageTransitionsBuilder>.from(
      base.pageTransitionsTheme.builders,
    );
    builders[TargetPlatform.android] =
        const FadeForwardsPageTransitionsBuilder();
    return base.copyWith(
      pageTransitionsTheme: PageTransitionsTheme(builders: builders),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rehearsals = Theme(
      data: _withoutPredictiveBack(Theme.of(context)),
      child: Navigator(
        key: _rehearsalNav,
        onGenerateRoute:
            (settings) => MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => const RehearsalsScreen(),
            ),
      ),
    );

    return RehearsalsLayer(
      visible: _rehearsalsVisible,
      child: PopScope(
        canPop: _canPop,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _handleBack();
        },
        child: IndexedStack(
          index: _rehearsalsVisible.value ? 1 : 0,
          children: [
            RackScreen(key: _rackKey, patchViewVisible: _rackPatchView),
            rehearsals,
          ],
        ),
      ),
    );
  }
}
