import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

/// Gesture recognizers that win the drag on the finger's first movement on
/// a control, instead of after it has travelled a few pixels.
///
/// Why: a control sitting in a scrolling list (the rack) competes with the
/// list for every touch. Flutter hands the touch to whichever recognizer
/// sees enough movement in its own direction first. The list's vertical
/// scroll needs less travel than a knob's free (pan) drag, so the smallest
/// vertical wobble while turning a knob scrolled the rack instead and the
/// knob never moved. Claiming the touch on its first movement locks the
/// list for as long as the finger stays on the control; a scroll started
/// anywhere else is untouched.
///
/// The claim waits for movement rather than firing on pointer-down so that
/// a tap or a double tap on the same control (a fader's double tap resets
/// it) still reaches its own recognizer.
///
/// Only controls driven by a vertical or free drag claim this way. A
/// horizontal slider keeps the normal contest: it does not fight a vertical
/// scroll, and claiming it would make a full-width slider a dead zone for
/// scrolling the rack.
class GFClaimingPanRecognizer extends PanGestureRecognizer {
  /// Creates a pan recognizer that accepts its gesture on the first move.
  GFClaimingPanRecognizer({super.debugOwner});

  @override
  void handleEvent(PointerEvent event) {
    super.handleEvent(event);
    // On the finger's first movement, accept the gesture: the list's
    // scroll recognizer is still waiting for its slop at that point, so it
    // is rejected and the list stays put.
    if (event is PointerMoveEvent) {
      resolvePointer(event.pointer, GestureDisposition.accepted);
    }
  }
}

/// Vertical-drag counterpart of [GFClaimingPanRecognizer], for faders and
/// vertical sliders: a vertical drag is exactly what the list scroll wants
/// too, so without the claim the two tie and the list often wins.
class GFClaimingVerticalDragRecognizer extends VerticalDragGestureRecognizer {
  /// Creates a vertical-drag recognizer that accepts on the first move.
  GFClaimingVerticalDragRecognizer({super.debugOwner});

  @override
  void handleEvent(PointerEvent event) {
    super.handleEvent(event);
    // Same claim as [GFClaimingPanRecognizer.handleEvent].
    if (event is PointerMoveEvent) {
      resolvePointer(event.pointer, GestureDisposition.accepted);
    }
  }
}

/// Wraps [child] in a [RawGestureDetector] driven by a claiming recognizer.
///
/// [vertical] picks [GFClaimingVerticalDragRecognizer]; otherwise a free
/// [GFClaimingPanRecognizer] is used. [onDoubleTap], when given, sits in the
/// same detector: a double tap does not move, so the drag never claims it. The callbacks are those of a
/// [GestureDetector]'s drag; pass null for all of them to leave the control
/// inert (a disabled knob), in which case no recognizer is installed and the
/// list scrolls through the control as before.
class GFDragClaim extends StatelessWidget {
  /// Creates a drag area that keeps the touch from the scrolling list.
  const GFDragClaim({
    super.key,
    required this.child,
    this.vertical = false,
    this.onDown,
    this.onStart,
    this.onUpdate,
    this.onEnd,
    this.onCancel,
    this.onDoubleTap,
  });

  /// The control drawn under the finger.
  final Widget child;

  /// True for a vertical-only drag, false for a free drag.
  final bool vertical;

  /// Finger down, before any movement.
  final GestureDragDownCallback? onDown;

  /// Drag started.
  final GestureDragStartCallback? onStart;

  /// Finger moved.
  final GestureDragUpdateCallback? onUpdate;

  /// Finger lifted.
  final GestureDragEndCallback? onEnd;

  /// Gesture lost or aborted.
  final GestureDragCancelCallback? onCancel;

  /// Optional double tap on the same area.
  final GestureTapCallback? onDoubleTap;

  bool get _inert =>
      onDown == null && onStart == null && onUpdate == null && onEnd == null;

  @override
  Widget build(BuildContext context) {
    if (_inert) return child;
    return RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: {
        if (vertical)
          GFClaimingVerticalDragRecognizer: GestureRecognizerFactoryWithHandlers<
              GFClaimingVerticalDragRecognizer>(
            () => GFClaimingVerticalDragRecognizer(debugOwner: this),
            _configure,
          )
        else
          GFClaimingPanRecognizer:
              GestureRecognizerFactoryWithHandlers<GFClaimingPanRecognizer>(
            () => GFClaimingPanRecognizer(debugOwner: this),
            _configure,
          ),
        if (onDoubleTap != null)
          DoubleTapGestureRecognizer:
              GestureRecognizerFactoryWithHandlers<DoubleTapGestureRecognizer>(
            () => DoubleTapGestureRecognizer(debugOwner: this),
            (r) => r.onDoubleTap = onDoubleTap,
          ),
      },
      child: child,
    );
  }

  /// Hands the callbacks to the recognizer; shared by both drag kinds.
  void _configure(DragGestureRecognizer r) {
    r
      ..onDown = onDown
      ..onStart = onStart
      ..onUpdate = onUpdate
      ..onEnd = onEnd
      ..onCancel = onCancel;
  }
}
