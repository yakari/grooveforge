import 'package:flutter/widgets.dart';

/// Opens and closes the rehearsals view from anywhere under the main shell.
///
/// Rehearsals used to be a tab next to the rack, and the bar that switched
/// between the two cost a strip of height on every screen, the rack's included.
/// They are now a view laid over the rack, the way its back panel is: the rack
/// opens it from its project menu (or an icon when the bar has room), and the
/// rehearsal screens close it with their back arrow.
///
/// The shell keeps both views mounted, so closing this one does not close an
/// open tune: going back to the rack to set up the instrument and coming back
/// lands on the tune exactly as it was, transport and engine included.
class RehearsalsLayer extends InheritedNotifier<ValueNotifier<bool>> {
  /// Wraps [child] so that it can open or close the view held by [visible].
  const RehearsalsLayer({
    super.key,
    required ValueNotifier<bool> visible,
    required super.child,
  }) : super(notifier: visible);

  /// The nearest layer, or null outside the main shell (a widget test that
  /// pumps a screen on its own, for instance).
  ///
  /// Read without registering a dependency: callers only act on it from a tap,
  /// and do not need to rebuild when the view opens or closes.
  static ValueNotifier<bool>? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<RehearsalsLayer>()?.notifier;

  /// Shows the rehearsals view over the rack.
  static void open(BuildContext context) => maybeOf(context)?.value = true;

  /// Goes back to the rack, leaving any open tune standing behind.
  static void close(BuildContext context) => maybeOf(context)?.value = false;

  /// Whether a rehearsals view exists to go back from. Screens use it to
  /// decide whether to show their way back to the rack.
  static bool isAvailable(BuildContext context) => maybeOf(context) != null;
}
