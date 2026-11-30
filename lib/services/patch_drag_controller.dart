import 'package:flutter/material.dart';
import '../models/audio_port_id.dart';

/// The two ends of a cable about to be plugged: an output and an input.
typedef PatchCableEnds =
    ({
      String fromSlotId,
      AudioPortId fromPort,
      String toSlotId,
      AudioPortId toPort,
    });

/// Holds the transient state of a cable drag gesture in the patch view.
///
/// A drag holds a cable by one end, the anchor, while the other end follows
/// the finger. The anchor is an output when the user pulls a new cable from
/// an output, or unplugs one from an input; it is an input when they pull a
/// new cable from an input, or unplug one from an output. The free end can
/// only be dropped on the other kind of jack.
///
/// [pointerPosition] is updated as the finger or cursor moves. The
/// [DragCableOverlay] reads this controller to draw the in-progress cable
/// following the pointer.
///
/// The drag ends when [endDrag] is called (typically from [RackScreen]'s
/// pointer-up handler), whether the drop landed on a compatible jack or not.
///
/// Fires [notifyListeners] on every position update so that the live-cable
/// overlay repaints smoothly.
class PatchDragController extends ChangeNotifier {
  /// The slot ID that owns the jack the cable hangs from.
  /// Null when no drag is active.
  String? anchorSlotId;

  /// The jack the cable hangs from, an output or an input.
  /// Null when no drag is active.
  AudioPortId? anchorPort;

  /// Current pointer position in global (screen) coordinates.
  /// Null when no drag is active.
  Offset? pointerPosition;

  /// Whether a cable drag is currently in progress.
  bool get isDragging => anchorSlotId != null;

  /// Whether the free end of the cable can be plugged into [port]: an input
  /// that takes the anchor output's signal, or an output whose signal the
  /// anchor input takes.
  bool accepts(AudioPortId port) {
    final anchor = anchorPort;
    if (anchor == null) return false;
    if (anchor.isOutput) return port.isInput && anchor.compatibleWith(port);
    return port.isOutput && port.compatibleWith(anchor);
  }

  /// The cable that dropping the free end on [slotId]'s [port] would make,
  /// output first. Only meaningful when [accepts] says yes.
  PatchCableEnds endsWith(String slotId, AudioPortId port) {
    final anchor = anchorPort!;
    if (anchor.isOutput) {
      return (
        fromSlotId: anchorSlotId!,
        fromPort: anchor,
        toSlotId: slotId,
        toPort: port,
      );
    }
    return (
      fromSlotId: slotId,
      fromPort: port,
      toSlotId: anchorSlotId!,
      toPort: anchor,
    );
  }

  // ── Lifecycle ─────────────────────────────────────────────────────────────

  /// Begins a drag from the jack [port] on [slotId] at [startPos].
  ///
  /// [startPos] should be the global centre of the jack widget, so the live
  /// cable originates exactly from the jack circle.
  void startDrag(String slotId, AudioPortId port, Offset startPos) {
    anchorSlotId = slotId;
    anchorPort = port;
    pointerPosition = startPos;
    notifyListeners();
  }

  /// Updates the live cable endpoint as the pointer moves.
  ///
  /// Called on every pointer-move event while [isDragging] is true.
  /// No-op when no drag is active.
  void updatePosition(Offset pos) {
    if (!isDragging) return;
    pointerPosition = pos;
    notifyListeners();
  }

  /// Clears all drag state, ending the in-progress cable gesture.
  ///
  /// Called after a successful drop (connection created) or an unsuccessful
  /// one (dropped on empty space / incompatible jack).
  void endDrag() {
    anchorSlotId = null;
    anchorPort = null;
    pointerPosition = null;
    notifyListeners();
  }
}
