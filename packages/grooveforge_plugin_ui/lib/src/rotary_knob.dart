import 'package:flutter/material.dart';

import 'gf_drag_claim.dart';
import 'dart:math' as math;
import 'dart:async';

class RotaryKnob extends StatefulWidget {
  final double value;
  final double min;
  final double max;
  final String label;
  final IconData? icon;
  final ValueChanged<double> onChanged;
  final double size;
  final bool isCompact;

  /// Optional readout printed under the label, e.g. `3` for a voice count
  /// or `+7 st · P5` for a harmony interval.
  ///
  /// A knob communicates a position, not a number, which is all a "how much
  /// reverb" control needs. Parameters whose exact value is the point —
  /// counts, intervals — pass their formatted value here instead of leaving
  /// the user to guess it from the pointer angle. Null keeps the plain
  /// label-only knob every other control uses.
  final String? valueLabel;

  /// Where the glowing arc starts, as a fraction of the knob's travel: 0
  /// (the default) starts it at the minimum, 0.5 at twelve o'clock.
  ///
  /// For a parameter with a natural middle — an output level from −24 to
  /// +12 dB passes 0 dB two thirds of the way round — the arc grows either
  /// way from that point, so "louder" and "quieter" read at a glance.
  final double arcOrigin;

  /// Font size of [label]. The rack's dense rows keep the default 10; the
  /// panel layout, with room to spare, uses a larger one.
  final double labelFontSize;

  /// Font size of [valueLabel].
  final double valueFontSize;

  /// False greys the knob and ignores drags: the value is set by something
  /// else, and the knob only shows it.
  final bool enabled;

  /// Whether dragging pops up the enlarged knob and value above the finger.
  ///
  /// The rack's small knobs need it: a finger hides a 36 px knob and its
  /// tiny readout. A knob drawn large with its value always printed under
  /// it, as in the panel layout, does not, and the bubble only gets in the
  /// way.
  final bool zoomOnDrag;

  const RotaryKnob({
    super.key,
    required this.value,
    this.min = 0.0,
    this.max = 1.0,
    required this.label,
    this.icon,
    required this.onChanged,
    this.size = 50.0,
    this.isCompact = false,
    this.valueLabel,
    this.arcOrigin = 0.0,
    this.labelFontSize = 10.0,
    this.valueFontSize = 9.0,
    this.enabled = true,
    this.zoomOnDrag = true,
  });

  @override
  State<RotaryKnob> createState() => _RotaryKnobState();
}

class _RotaryKnobState extends State<RotaryKnob> {
  late double _currentValue;
  final LayerLink _layerLink = LayerLink();
  OverlayEntry? _overlayEntry;
  // Use a ValueNotifier to update the overlay without triggering a full rebuild of the knob widget.
  // This prevents "setState() during build" errors when the knob value is updated by the engine.
  late final ValueNotifier<double> _overlayValueNotifier;
  Timer? _overlayTimer;

  @override
  void initState() {
    super.initState();
    _currentValue = widget.value;
    _overlayValueNotifier = ValueNotifier<double>(widget.value);
  }

  @override
  void didUpdateWidget(RotaryKnob oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value) {
      _currentValue = widget.value;
      // Use addPostFrameCallback to avoid "setState() during build" if this update
      // happens during a build phase (which is common for ValueListenableBuilder updates).
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _overlayValueNotifier.value = widget.value;
        }
      });
    }
  }

  @override
  void dispose() {
    _overlayTimer?.cancel();
    _hideOverlay();
    _overlayValueNotifier.dispose();
    super.dispose();
  }

  void _showOverlay() {
    if (_overlayEntry != null) return;

    _overlayEntry = OverlayEntry(
      builder: (context) {
        return Positioned(
          width: 140,
          child: IgnorePointer(
            child: CompositedTransformFollower(
              link: _layerLink,
              showWhenUnlinked: false,
              offset: const Offset(-45.0, -120.0), // Positioned above the knob
              child: ValueListenableBuilder<double>(
                valueListenable: _overlayValueNotifier,
                builder: (context, val, _) {
                  final normalizedValue =
                      (val - widget.min) / (widget.max - widget.min);
                  return Material(
                    color: Colors.transparent,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        vertical: 10,
                        horizontal: 12,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.9),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: Colors.orange.withValues(alpha: 0.6),
                          width: 2.0,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.5),
                            blurRadius: 15,
                            spreadRadius: 3,
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (widget.icon != null) ...[
                                Icon(
                                  widget.icon,
                                  size: 14,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 6),
                              ],
                              // A long label ("Sub-oscillator") must not push
                              // the 140 px bubble open: it ends with "…".
                              Flexible(
                                child: Text(
                                  widget.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    letterSpacing: 0.8,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          SizedBox(
                            width: 70,
                            height: 70,
                            child: CustomPaint(
                              painter: _KnobPainter(
                                value: normalizedValue,
                                origin: widget.arcOrigin,
                              ),
                            ),
                          ),
                          // The readout matters most while dragging, so the
                          // overlay repeats it larger than the inline one.
                          if (widget.valueLabel != null) ...[
                            const SizedBox(height: 8),
                            Text(
                              widget.valueLabel!,
                              style: const TextStyle(
                                color: Colors.orange,
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        );
      },
    );

    Overlay.of(context).insert(_overlayEntry!);
  }

  void _hideOverlay() {
    _overlayTimer?.cancel();
    _overlayTimer = null;
    _overlayEntry?.remove();
    _overlayEntry = null;
  }

  void _onPanDown(DragDownDetails details) {
    _overlayTimer?.cancel();
    if (!widget.zoomOnDrag) return;
    _overlayTimer = Timer(const Duration(milliseconds: 200), () {
      _showOverlay();
    });
  }

  void _onPanStart(DragStartDetails details) {
    _overlayTimer?.cancel();
    if (!widget.zoomOnDrag) return;
    _showOverlay();
  }

  void _onPanUpdate(DragUpdateDetails details) {
    // Up or Right -> increase, Down or Left -> decrease
    final delta = -details.delta.dy + details.delta.dx;
    final range = widget.max - widget.min;

    // ~150px drag covers the full range
    final change = (delta / 150.0) * range;

    setState(() {
      _currentValue = (_currentValue + change).clamp(widget.min, widget.max);
      _overlayValueNotifier.value = _currentValue;
    });
    widget.onChanged(_currentValue);
  }

  void _onPanEnd(DragEndDetails details) {
    _hideOverlay();
  }

  @override
  Widget build(BuildContext context) {
    final normalizedValue =
        (_currentValue - widget.min) / (widget.max - widget.min);

    return CompositedTransformTarget(
      link: _layerLink,
      child: _withEnabled(Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Claims the touch from the rack's scroll on the first movement:
          // a knob is turned with a vertical drag, which the list would
          // otherwise take for a scroll. A disabled knob still shows its
          // value but takes no drag, and lets the list scroll through it.
          GFDragClaim(
            onDown: widget.enabled ? _onPanDown : null,
            onStart: widget.enabled ? _onPanStart : null,
            onUpdate: widget.enabled ? _onPanUpdate : null,
            onEnd: widget.enabled ? _onPanEnd : null,
            onCancel: widget.enabled ? _hideOverlay : null,
            child: SizedBox(
              width: widget.size,
              height: widget.size,
              child: CustomPaint(
                painter: _KnobPainter(
                  value: normalizedValue,
                  origin: widget.arcOrigin,
                ),
              ),
            ),
          ),
          SizedBox(height: widget.isCompact ? 1 : 4),
          if (widget.isCompact && widget.icon != null)
            Icon(widget.icon, size: 14, color: Colors.white70)
          else
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (widget.icon != null) ...[
                    Icon(widget.icon, size: 12, color: Colors.white70),
                    const SizedBox(width: 4),
                  ],
                  Text(
                    widget.label,
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: widget.labelFontSize,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          // Bounded to roughly the knob's own width: a readout like
          // "+14 st · M2+8ve" is far wider than a 36 px knob, and letting
          // it size the column would stretch every row of controls it sits
          // in. FittedBox shrinks the text instead of overflowing.
          if (widget.valueLabel != null)
            SizedBox(
              width: widget.size + 28,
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
            ),
        ],
      )),
    );
  }

  /// Dims [child] while the knob is disabled.
  Widget _withEnabled(Widget child) =>
      widget.enabled ? child : Opacity(opacity: 0.45, child: child);
}

class _KnobPainter extends CustomPainter {
  final double value; // Always 0.0 to 1.0

  /// Where the glowing arc starts, 0.0 to 1.0 (see [RotaryKnob.arcOrigin]).
  final double origin;

  _KnobPainter({required this.value, this.origin = 0.0});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;

    // Outer track background
    final startAngle = math.pi * 0.75;
    final sweepAngle = math.pi * 1.5;

    final trackPaint = Paint()
      ..color = Colors.black54
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.0
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius - 2),
      startAngle,
      sweepAngle,
      false,
      trackPaint,
    );

    // LED Indicator strip (Glowing orange)
    final activePaint = Paint()
      ..color = Colors.orange
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.solid, 2.0);

    // The arc runs from the origin to the value, on whichever side of the
    // origin the value lies.
    final from = math.min(origin, value);
    final to = math.max(origin, value);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius - 2),
      startAngle + sweepAngle * from,
      sweepAngle * (to - from),
      false,
      activePaint,
    );

    // Inner Metallic Body
    final innerRadius = radius - 8;

    // Shadow under the knob body
    canvas.drawCircle(
      center.translate(0, 2),
      innerRadius,
      Paint()
        ..color = Colors.black87
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4.0),
    );

    // Metallic conical gradient
    final metalGradient = SweepGradient(
      colors: const [
        Color(0xFF333333), // Dark
        Color(0xFF666666), // Light
        Color(0xFF333333), // Dark
        Color(0xFF666666), // Light
        Color(0xFF333333), // Dark
      ],
      stops: const [0.0, 0.25, 0.5, 0.75, 1.0],
      transform: GradientRotation(math.pi / 4),
    );

    final metalPaint = Paint()
      ..shader = metalGradient.createShader(
        Rect.fromCircle(center: center, radius: innerRadius),
      )
      ..style = PaintingStyle.fill;

    canvas.drawCircle(center, innerRadius, metalPaint);

    // Top rim highlight for realistic bevel
    final innerBevelPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.15)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawCircle(center, innerRadius, innerBevelPaint);

    // Draw the indicator mark on the metal knob
    final currentAngle = startAngle + (sweepAngle * value);
    final lineStart = Offset(
      center.dx + math.cos(currentAngle) * (innerRadius * 0.2),
      center.dy + math.sin(currentAngle) * (innerRadius * 0.2),
    );
    final lineEnd = Offset(
      center.dx + math.cos(currentAngle) * (innerRadius * 0.8),
      center.dy + math.sin(currentAngle) * (innerRadius * 0.8),
    );

    final indicatorPaint = Paint()
      ..color = Colors.orange
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.0;

    canvas.drawLine(lineStart, lineEnd, indicatorPaint);

    // A small black line shadow next to indicator for depth
    final shadowIndicatorPaint = Paint()
      ..color = Colors.black54
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.0;

    canvas.drawLine(
      lineStart.translate(1, 1),
      lineEnd.translate(1, 1),
      shadowIndicatorPaint,
    );
  }

  @override
  bool shouldRepaint(_KnobPainter oldDelegate) {
    return oldDelegate.value != value || oldDelegate.origin != origin;
  }
}
