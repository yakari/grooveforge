import 'package:flutter/material.dart';

import 'gf_compact.dart';

/// An on/off pad with a LED: the panel layout's widget for every switch.
///
/// A switch drawn as a knob looks turnable and is not, so a `.gfpd` toggle
/// in the panel layout is always one of these. With a [caption] it becomes a
/// wide pad holding its label and the sentence explaining it, and the whole
/// sentence is the touch target.
class GFPadToggle extends StatelessWidget {
  const GFPadToggle({
    super.key,
    required this.value,
    required this.onChanged,
    required this.label,
    this.caption,
    this.minHeight = 40.0,
    this.enabled = true,
    this.accent = defaultAccent,
  });

  /// Whether the pad is on.
  final bool value;

  /// Called with the new state when the pad is tapped.
  final ValueChanged<bool> onChanged;

  /// The pad's name, beside its LED.
  final String label;

  /// One sentence under the label, or null for a plain pad.
  final String? caption;

  /// Height of a plain pad; at least 44 on a touch screen.
  final double minHeight;

  /// False greys the pad and ignores taps.
  final bool enabled;

  /// Colour of the LED and outline when on. Orange, the knobs' arc, unless
  /// a module ties the switch to a signal of another colour (the Xen's
  /// purple scale lock and teal retuning, the colours of their jacks).
  final Color accent;

  /// The accent shared with the knobs' glowing arc.
  static const defaultAccent = Colors.orange;

  /// Height of a pad in compact mode.
  static const compactHeight = 32.0;

  @override
  Widget build(BuildContext context) {
    final on = value && enabled;
    // Compact mode: a plain pad, its sentence handed to the module's "?"
    // (a GFHelpText under a GFHelpScope draws nothing).
    final compact = GFCompact.of(context);
    final showCaption = caption != null && !compact;
    return Semantics(
      toggled: on,
      enabled: enabled,
      button: true,
      label: label,
      excludeSemantics: true,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.45,
        child: Material(
          color: on ? accent.withValues(alpha: 0.12) : const Color(0xFF20202A),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
            side: BorderSide(
              color: on ? accent : const Color(0xFF363644),
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: enabled ? () => onChanged(!value) : null,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: compact ? compactHeight : minHeight,
              ),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 10 : 12,
                  vertical: showCaption ? 10 : 0,
                ),
                child: showCaption ? _withCaption(on) : _compactRow(on),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The plain pad's row; in compact mode it also carries the caption as
  /// help, which a module's "?" gathers.
  Widget _compactRow(bool on) {
    if (caption == null) return _labelRow(on);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: _labelRow(on)),
        GFHelpText(caption!, title: label),
      ],
    );
  }

  /// The LED and the label, side by side.
  Widget _labelRow(bool on) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _Led(on: on, accent: accent),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: on
                  ? Color.lerp(accent, Colors.white, 0.72)
                  : const Color(0xFFC4C4D2),
              fontSize: 13,
              fontWeight: caption == null ? FontWeight.w500 : FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  /// The label row with the caption under it, for a wide pad.
  Widget _withCaption(bool on) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _labelRow(on),
        const SizedBox(height: 5),
        Text(
          caption!,
          style: const TextStyle(
            color: Color(0xFFA9A9BA),
            fontSize: 12,
            height: 1.4,
          ),
        ),
      ],
    );
  }
}

/// The pad's LED: glowing in the pad's accent when on, dark when off.
class _Led extends StatelessWidget {
  const _Led({required this.on, required this.accent});

  final bool on;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: on ? accent : const Color(0xFF4A4A58),
        boxShadow: on
            ? [
                BoxShadow(
                  color: accent.withValues(alpha: 0.8),
                  blurRadius: 6,
                ),
              ]
            : null,
      ),
    );
  }
}
