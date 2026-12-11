import 'package:flutter/material.dart';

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

  @override
  Widget build(BuildContext context) {
    final selector = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Container(
        padding: const EdgeInsets.all(3),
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label!,
          style: const TextStyle(color: Color(0xFF9D9DB0), fontSize: 12),
        ),
        const SizedBox(height: 6),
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
