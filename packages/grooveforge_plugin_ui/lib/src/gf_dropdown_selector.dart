import 'package:flutter/material.dart';

/// A compact dropdown control for discrete parameters with many options (> 5).
///
/// Displays the currently selected option name in a styled button that matches
/// the dark-metal plugin panel aesthetic. Tapping opens a scrollable popup menu
/// anchored below the button, showing all available options.
///
/// Use [GFOptionSelector] for small option sets (≤ 5 items) where a segmented
/// row fits comfortably. Use this widget when the option count would make
/// individual segments too narrow to read.
///
/// [selectedIndex] is the 0-based index of the current selection.
/// [onChanged] is called with the new index when the user picks an option.
class GFDropdownSelector extends StatelessWidget {
  const GFDropdownSelector({
    super.key,
    required this.options,
    required this.selectedIndex,
    required this.onChanged,
    required this.label,
    this.labelBeside = true,
  });

  /// Display labels for all available options.
  final List<String> options;

  /// Index of the currently selected option.
  final int selectedIndex;

  /// Called with the new index when the user selects an option from the menu.
  final ValueChanged<int> onChanged;

  /// Label shown before the button (parameter name), or below it when
  /// [labelBeside] is false.
  final String label;

  /// Puts [label] on the button's left (the default), read with the choice
  /// as one phrase ("Chords from [keyboard]"), as every dropdown of the app
  /// shows it; false puts it under the button like a knob's name. Beside, a
  /// choice that can be long (a module's name) shortens with an ellipsis
  /// rather than overflowing the row.
  /// An empty [label] shows none: the host draws it itself.
  final bool labelBeside;

  @override
  Widget build(BuildContext context) {
    if (labelBeside) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // An empty label leaves it to the host, which may line several
          // menus' labels up in a column of their own.
          if (label.isNotEmpty) ...[
            Text(
              label,
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
            const SizedBox(width: 10),
          ],
          Flexible(child: _button(ellipsize: true)),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _button(ellipsize: false),
        const SizedBox(height: 4),
        // Parameter name below the button, matching the knob/selector style.
        Text(
          label,
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 10,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }

  /// The button showing the current selection; a tap opens the menu under
  /// it. [ellipsize] shortens the text to the width the button is given,
  /// which needs a bounded width (the beside layout's [Flexible]).
  Widget _button({required bool ellipsize}) {
    final text = Text(
      options[selectedIndex.clamp(0, options.length - 1)],
      maxLines: 1,
      overflow: ellipsize ? TextOverflow.ellipsis : null,
      style: const TextStyle(
        color: Colors.white,
        fontSize: 11,
        fontWeight: FontWeight.bold,
        letterSpacing: 0.3,
      ),
    );
    // A Builder of its own, so the menu anchors to the button and not to
    // the label beside or under it.
    return Builder(
      builder: (context) => GestureDetector(
        onTapUp: (details) => _showMenu(context),
        child: Container(
          height: 28,
          constraints: const BoxConstraints(minWidth: 72),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: const Color(0xFF1A1A1A),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: Colors.orange.withValues(alpha: 0.3),
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Current selection label — bold.
              if (ellipsize) Flexible(child: text) else text,
              const SizedBox(width: 4),
              // Chevron indicating this is a dropdown.
              Icon(
                Icons.arrow_drop_down,
                color: Colors.orange.withValues(alpha: 0.8),
                size: 16,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Opens a Material popup menu anchored to the button's position.
  void _showMenu(BuildContext context) {
    // Compute the button's screen position so the menu appears below it.
    final box = context.findRenderObject() as RenderBox?;
    if (box == null) return;

    final overlay =
        Navigator.of(context).overlay?.context.findRenderObject() as RenderBox?;
    if (overlay == null) return;

    final topLeft = box.localToGlobal(Offset.zero, ancestor: overlay);
    final bottomRight =
        box.localToGlobal(box.size.bottomRight(Offset.zero), ancestor: overlay);
    final position = RelativeRect.fromRect(
      Rect.fromPoints(topLeft, bottomRight),
      Offset.zero & overlay.size,
    );

    showMenu<int>(
      context: context,
      position: position,
      // Constrains the popup height so it scrolls when all options don't fit.
      constraints: const BoxConstraints(maxHeight: 280),
      color: const Color(0xFF222222),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(
          color: Colors.orange.withValues(alpha: 0.25),
          width: 1,
        ),
      ),
      items: List.generate(options.length, (i) {
        final isSelected = i == selectedIndex;
        return PopupMenuItem<int>(
          value: i,
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            options[i],
            style: TextStyle(
              color: isSelected ? Colors.orange : Colors.white70,
              fontSize: 12,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            ),
          ),
        );
      }),
    ).then((value) {
      if (value != null) onChanged(value);
    });
  }
}
