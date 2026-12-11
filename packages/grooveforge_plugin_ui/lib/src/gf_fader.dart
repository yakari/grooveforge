import 'package:flutter/material.dart';

import 'gf_drag_claim.dart';

/// A vertical fader for the panel layout: an equaliser band's gain, a
/// channel's level.
///
/// The knob's sibling, drawn in the same materials (a dark groove, an
/// orange glowing strip, a brushed-metal cap) so the two sit together on
/// one panel. Where a knob shows a position as an angle, a fader shows it
/// as a height, and a row of them draws the curve they make: four EQ bands
/// side by side read as the shape of the sound, which is why mixers and
/// graphic equalisers use them.
///
/// The strip glows from [origin] to the value, so a gain centred on 0 dB
/// grows up for a boost and down for a cut. A scale of ticks either side
/// of the groove marks the travel, the origin's tick longer.
///
/// Dragging is relative, like the knob: grabbing the cap never makes the
/// value jump. A double tap brings the fader back to [origin], the gesture
/// mixing software uses for "reset".
class GFFader extends StatefulWidget {
  const GFFader({
    super.key,
    required this.value,
    required this.min,
    required this.max,
    required this.label,
    required this.onChanged,
    this.valueLabel,
    this.origin = 0.0,
    this.height = 120.0,
    this.labelFontSize = 12.0,
    this.valueFontSize = 11.0,
    this.enabled = true,
  });

  /// Current value, in [min]..[max].
  final double value;
  final double min;
  final double max;

  /// Name printed under the fader.
  final String label;

  /// Called with the new value while dragging, and on a double-tap reset.
  final ValueChanged<double> onChanged;

  /// Readout printed under the label, in the accent colour.
  final String? valueLabel;

  /// Where the glowing strip starts, as a fraction of the travel from the
  /// bottom: 0 at the minimum, 0.5 at the middle (a gain's 0 dB).
  final double origin;

  /// Height of the fader's track, label and readout excluded.
  final double height;

  final double labelFontSize;
  final double valueFontSize;

  /// False greys the fader and ignores drags: the value is set elsewhere.
  final bool enabled;

  /// Width of the fader's drawing: the cap and the ticks either side.
  static const double trackWidth = 36.0;

  @override
  State<GFFader> createState() => _GFFaderState();
}

class _GFFaderState extends State<GFFader> {
  /// The value while a drag is under way, ahead of the host's: the host
  /// redraws on its own schedule, and a cap waiting for it would lag the
  /// finger. Null when no drag is.
  double? _dragValue;

  double get _range => widget.max - widget.min;

  /// The fraction of the travel [value] sits at, 0 at the bottom.
  double _fraction(double value) =>
      _range == 0 ? 0.0 : ((value - widget.min) / _range).clamp(0.0, 1.0);

  void _onDragStart(DragStartDetails _) {
    _dragValue = widget.value;
  }

  /// Moves the value by the drag: the whole track covers the whole range,
  /// so the cap stays under the finger.
  void _onDragUpdate(DragUpdateDetails details) {
    final travel = widget.height - _FaderPainter.capHeight;
    if (travel <= 0) return;
    final change = -details.delta.dy / travel * _range;
    final next = ((_dragValue ?? widget.value) + change)
        .clamp(widget.min, widget.max)
        .toDouble();
    setState(() => _dragValue = next);
    widget.onChanged(next);
  }

  void _onDragEnd(DragEndDetails _) => setState(() => _dragValue = null);

  /// Brings the fader back to its origin.
  void _reset() => widget.onChanged(widget.min + widget.origin * _range);

  @override
  Widget build(BuildContext context) {
    final value = _dragValue ?? widget.value;
    // Claims the touch from the rack's scroll on the first movement: a
    // fader moves vertically, exactly like the list it sits in.
    final fader = GFDragClaim(
      vertical: true,
      onStart: widget.enabled ? _onDragStart : null,
      onUpdate: widget.enabled ? _onDragUpdate : null,
      onEnd: widget.enabled ? _onDragEnd : null,
      onDoubleTap: widget.enabled ? _reset : null,
      child: SizedBox(
        width: GFFader.trackWidth,
        height: widget.height,
        child: CustomPaint(
          painter: _FaderPainter(
            value: _fraction(value),
            origin: widget.origin.clamp(0.0, 1.0),
          ),
        ),
      ),
    );
    final column = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        fader,
        const SizedBox(height: 6),
        _label(),
        if (widget.valueLabel != null) _readout(),
      ],
    );
    return widget.enabled ? column : Opacity(opacity: 0.45, child: column);
  }

  /// The fader's name, shrunk rather than wrapped when it is long.
  Widget _label() => FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          widget.label,
          maxLines: 1,
          style: TextStyle(
            color: Colors.white70,
            fontSize: widget.labelFontSize,
            fontWeight: FontWeight.bold,
          ),
        ),
      );

  /// The value, as wide as the fader's column at most, as under a knob.
  Widget _readout() => SizedBox(
        width: GFFader.trackWidth + 40,
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            widget.valueLabel!,
            maxLines: 1,
            style: TextStyle(
              color: Colors.orange,
              fontSize: widget.valueFontSize,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.3,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      );
}

/// Paints the groove, its scale, the glowing strip and the cap.
class _FaderPainter extends CustomPainter {
  _FaderPainter({required this.value, required this.origin});

  /// Position of the cap and of the origin, as fractions from the bottom.
  final double value;
  final double origin;

  /// The cap's size: wide enough to grab, short enough to show the strip.
  static const double capHeight = 18.0;
  static const double capWidth = 30.0;

  /// Width of the groove the cap slides in.
  static const double grooveWidth = 6.0;

  /// Ticks on the scale: every eighth of the travel.
  static const int tickSteps = 8;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    // The cap's centre travels from half a cap below the top to half a cap
    // above the bottom, so it never leaves the widget.
    final top = capHeight / 2;
    final bottom = size.height - capHeight / 2;
    double yAt(double f) => bottom - (bottom - top) * f;

    _paintScale(canvas, size, cx, yAt);
    _paintGroove(canvas, cx, top, bottom);
    _paintStrip(canvas, cx, yAt(origin), yAt(value));
    _paintCap(canvas, cx, yAt(value));
  }

  /// Ticks either side of the groove, the origin's longer and brighter: a
  /// mixer's printed scale.
  void _paintScale(
    Canvas canvas,
    Size size,
    double cx,
    double Function(double) yAt,
  ) {
    final minor = Paint()
      ..color = Colors.white.withValues(alpha: 0.18)
      ..strokeWidth = 1;
    final major = Paint()
      ..color = Colors.white.withValues(alpha: 0.45)
      ..strokeWidth = 1;
    final gap = grooveWidth / 2 + 3;
    for (var i = 0; i <= tickSteps; i++) {
      final f = i / tickSteps;
      final isOrigin = (f - origin).abs() < 1e-6;
      final length = isOrigin ? 9.0 : 5.0;
      final y = yAt(f);
      final paint = isOrigin ? major : minor;
      canvas.drawLine(Offset(cx - gap - length, y), Offset(cx - gap, y), paint);
      canvas.drawLine(Offset(cx + gap, y), Offset(cx + gap + length, y), paint);
    }
  }

  /// The slot the cap rides in, sunk into the panel.
  void _paintGroove(Canvas canvas, double cx, double top, double bottom) {
    final rect = Rect.fromLTRB(
      cx - grooveWidth / 2,
      top - 2,
      cx + grooveWidth / 2,
      bottom + 2,
    );
    final groove = RRect.fromRectAndRadius(
      rect,
      const Radius.circular(grooveWidth / 2),
    );
    canvas.drawRRect(groove, Paint()..color = Colors.black.withValues(alpha: 0.7));
    // A faint lower edge catches the light, as a cut in metal does.
    canvas.drawRRect(
      groove,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.06)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  /// The glowing strip from the origin to the cap, as the knob's arc.
  void _paintStrip(Canvas canvas, double cx, double fromY, double toY) {
    final top = fromY < toY ? fromY : toY;
    final bottom = fromY < toY ? toY : fromY;
    if (bottom - top < 0.5) return;
    final rect = Rect.fromLTRB(cx - 1.5, top, cx + 1.5, bottom);
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(1.5)),
      Paint()
        ..color = Colors.orange
        ..maskFilter = const MaskFilter.blur(BlurStyle.solid, 2.0),
    );
  }

  /// The cap: a shadow, a brushed-metal body lit from above, two grip
  /// grooves and the orange line that marks the value.
  void _paintCap(Canvas canvas, double cx, double cy) {
    final rect = Rect.fromCenter(
      center: Offset(cx, cy),
      width: capWidth,
      height: capHeight,
    );
    final cap = RRect.fromRectAndRadius(rect, const Radius.circular(4));

    canvas.drawRRect(
      cap.shift(const Offset(0, 2)),
      Paint()
        ..color = Colors.black87
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );
    const metal = LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xFF777777), Color(0xFF4A4A4A), Color(0xFF3A3A3A)],
      stops: [0.0, 0.55, 1.0],
    );
    canvas.drawRRect(cap, Paint()..shader = metal.createShader(rect));
    canvas.drawRRect(
      cap,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.15)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );

    // Grip grooves above and below the value line.
    final grip = Paint()
      ..color = Colors.black.withValues(alpha: 0.35)
      ..strokeWidth = 1;
    for (final dy in [-5.0, 5.0]) {
      canvas.drawLine(
        Offset(rect.left + 6, cy + dy),
        Offset(rect.right - 6, cy + dy),
        grip,
      );
    }
    canvas.drawLine(
      Offset(rect.left + 4, cy),
      Offset(rect.right - 4, cy),
      Paint()
        ..color = Colors.orange
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_FaderPainter old) =>
      old.value != value || old.origin != origin;
}
