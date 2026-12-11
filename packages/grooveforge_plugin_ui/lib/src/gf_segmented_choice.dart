import 'package:flutter/material.dart';

import 'gf_compact.dart';

/// A segmented choice between two to four options, as wide as its parent
/// allows: the panel layout's widget for a short list of options and for a
/// switch between two modes.
///
/// Unlike [GFOptionSelector], built for the rack's dense rows, its label
/// sits above it and its segments are tall enough for a finger. It can be
/// [locked]: the choice does not apply in the current state, so it shows the
/// option that does, greyed, and ignores taps — a caption beside it says why.
class GFSegmentedChoice extends StatelessWidget {
  const GFSegmentedChoice({
    super.key,
    required this.options,
    required this.selectedIndex,
    required this.onChanged,
    this.label,
    this.segmentHeight = 34.0,
    this.locked = false,
    this.maxWidth = 420.0,
  });

  /// One label per option.
  final List<String> options;

  /// Index of the option shown as selected.
  final int selectedIndex;

  /// Called with the index of a tapped option. Not called while [locked].
  final ValueChanged<int> onChanged;

  /// The choice's name, above it, or null for none.
  final String? label;

  /// Height of each segment; at least 44 on a touch screen.
  final double segmentHeight;

  /// True shows [selectedIndex] greyed and ignores taps.
  final bool locked;

  /// The widest the selector grows; options of a few letters look lost
  /// across a whole desktop card.
  final double maxWidth;

  /// Narrowest a segment gets in compact mode, so "1" stays a fingertip.
  static const _compactSegmentMinWidth = 30.0;

  /// Width of the compact selector: every segment as wide as the longest
  /// option needs, so the selector hugs its options instead of spanning the
  /// card ("1 2 3 4" leaves room on its line for the next control) while a
  /// long name ("Neck+Bridge") still shows whole.
  double _compactWidth(BuildContext context) {
    var widest = 0.0;
    for (final option in options) {
      final painter = TextPainter(
        // The app's own font, as the segment draws it: the engine's
        // default font measures narrower and cut "The bass note".
        text: TextSpan(
          text: option,
          style: DefaultTextStyle.of(context).style.merge(
                const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
        ),
        maxLines: 1,
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      if (painter.width > widest) widest = painter.width;
      painter.dispose();
    }
    // 8 px of segment padding, 4 px of slack for rounding and the
    // selected option's bolder weight.
    final segment = (widest + 12).clamp(_compactSegmentMinWidth, maxWidth);
    // Segments, the 2 px gaps between them and the 2 px frame padding.
    return options.length * segment + (options.length - 1) * 2 + 4 + 2;
  }

  @override
  Widget build(BuildContext context) {
    final compact = GFCompact.of(context);
    final width = compact
        ? _compactWidth(context).clamp(0.0, maxWidth)
        : maxWidth;
    final selector = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: width),
      child: Container(
        padding: EdgeInsets.all(compact ? 2 : 3),
        decoration: BoxDecoration(
          color: const Color(0xFF12121A),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFF2E2E3A)),
        ),
        child: Row(
          children: [
            for (var i = 0; i < options.length; i++) ...[
              if (i > 0) const SizedBox(width: 2),
              Expanded(child: _segment(i)),
            ],
          ],
        ),
      ),
    );
    if (label == null) return selector;
    // Compact mode puts the label on the selector's line, to its left, as
    // long as both fit; a long choice in a narrow card wraps under its
    // label rather than cutting its options short. (A Wrap, not a
    // LayoutBuilder: panel cards measure their intrinsic height.)
    if (compact) {
      return Wrap(
        spacing: 8,
        runSpacing: 3,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            label!,
            style: const TextStyle(color: Color(0xFF9D9DB0), fontSize: 11),
          ),
          selector,
        ],
      );
    }
    return _stacked(selector, fontSize: 12, gap: 6);
  }

  /// [label] above [selector], [gap] px apart.
  Widget _stacked(
    Widget selector, {
    required double fontSize,
    required double gap,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label!,
          style: TextStyle(color: const Color(0xFF9D9DB0), fontSize: fontSize),
        ),
        SizedBox(height: gap),
        selector,
      ],
    );
  }

  /// One option's segment.
  Widget _segment(int index) {
    final selected = index == selectedIndex;
    final Color background;
    final Color foreground;
    if (selected) {
      // A locked choice keeps its selection visible but drops the accent,
      // which means "yours to change".
      background = locked ? const Color(0xFF3A3A46) : Colors.orange;
      foreground = locked ? const Color(0xFFD6D6E0) : const Color(0xFF1C1204);
    } else {
      background = Colors.transparent;
      foreground = locked ? const Color(0xFF6C6C7E) : const Color(0xFFA9A9BA);
    }
    return Semantics(
      button: true,
      selected: selected,
      enabled: !locked,
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: locked || selected ? null : () => onChanged(index),
          child: SizedBox(
            height: segmentHeight,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  options[index],
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: foreground,
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
