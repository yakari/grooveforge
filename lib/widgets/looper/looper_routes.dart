import 'package:flutter/widgets.dart';

/// The route name the piano roll is pushed under, so that a sheet opened on
/// top of it can find its way back to the grid.
const String kPianoRollRouteName = 'looper/piano-roll';

/// Closes the route that holds [context], even when another route (a sheet,
/// a dialog) sits on top of it.
///
/// `Navigator.maybePop` always pops the topmost route: when a clip vanishes
/// while its settings sheet is open over its piano roll, both would pop the
/// sheet and the piano roll would stay open on nothing. Removing the route
/// by identity closes the right one.
void closeOwnRoute(BuildContext context) {
  final route = ModalRoute.of(context);
  if (route == null || !route.isActive) return;
  final navigator = Navigator.of(context);
  if (route.isCurrent) {
    navigator.pop();
  } else {
    navigator.removeRoute(route);
  }
}

/// Closes every route above the grid: the sheet holding [context] and the
/// piano roll under it, if any. Used when an action (recording a layer)
/// is followed on the grid rather than in the editor.
void returnToGrid(BuildContext context) {
  Navigator.of(context).popUntil(
    (route) => route is! PopupRoute && route.settings.name != kPianoRollRouteName,
  );
}
