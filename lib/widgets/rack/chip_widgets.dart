import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/chip_model.dart';

/// The Chip panel's own controls: the cartridges that pick a chip, the
/// grids of choices, the screen and the step editors (the drawn wave and
/// the drawn envelope). Each takes the chip's colour, so the panel reads as
/// one console.

/// Text colour of a control's label and of a caption.
const Color kChipMuted = Color(0xFF9D9DB0);

/// Background of an unselected control.
const Color kChipCell = Color(0xFF12121A);

/// Border of an unselected control.
const Color kChipBorder = Color(0xFF2E2E3A);

/// A labelled grid of choices, one selected, in the chip's [accent]: the
/// chips, the channels, the arpeggio's chords. Each choice has a name and
/// an optional smaller line under it.
class ChipChoiceGrid extends StatelessWidget {
  const ChipChoiceGrid({
    super.key,
    required this.options,
    required this.selected,
    required this.columns,
    required this.width,
    required this.cellHeight,
    required this.accent,
    required this.onChanged,
    this.label,
  });

  /// Shown above the grid, when given.
  final String? label;

  /// Each choice's name and, optionally, a smaller line under it.
  final List<(String, String?)> options;

  /// The chosen option's index; -1 for none.
  final int selected;

  /// How many choices per row.
  final int columns;

  /// The grid's width.
  final double width;

  /// The smallest height of a cell.
  final double cellHeight;

  /// The colour of the chosen cell.
  final Color accent;

  /// Picks the option at an index.
  final ValueChanged<int> onChanged;

  static const double _gap = 4;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null) ...[
          Text(label!, style: const TextStyle(color: kChipMuted, fontSize: 12)),
          const SizedBox(height: 6),
        ],
        Wrap(
          spacing: _gap,
          runSpacing: _gap,
          children: [
            for (var i = 0; i < options.length; i++)
              SizedBox(width: _cellWidth, child: _cell(i)),
          ],
        ),
      ],
    );
  }

  /// Each cell's width, so [columns] fill a row. Rounded down a hair so
  /// rounding never pushes the last cell of a row onto the next.
  double get _cellWidth {
    final cols = math.max(1, columns);
    return ((width - _gap * (cols - 1)) / cols).floorToDouble();
  }

  /// One choice: filled with the accent when chosen, outlined otherwise.
  Widget _cell(int index) {
    final on = index == selected;
    final (name, sub) = options[index];
    final fg = on ? const Color(0xFF0B0B10) : const Color(0xFFD6D6E0);
    return Semantics(
      button: true,
      selected: on,
      child: Material(
        color: on ? accent : kChipCell,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(7),
          side: BorderSide(color: on ? accent : kChipBorder),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(7),
          onTap: on ? null : () => onChanged(index),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: cellHeight),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: _cellText(name, sub, fg, on),
            ),
          ),
        ),
      ),
    );
  }

  /// The name of a choice and its smaller line.
  Widget _cellText(String name, String? sub, Color fg, bool on) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: fg,
            fontSize: 12,
            fontWeight: on ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
        if (sub != null)
          Text(
            sub,
            maxLines: 2,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: on ? const Color(0xCC0B0B10) : const Color(0xFF8E8EA2),
              fontSize: 10,
            ),
          ),
      ],
    );
  }
}

/// A row of bars the player draws with a finger or the mouse: the Wave
/// channel's 32 points, or the envelope's 16 steps. Each bar holds 0-15.
///
/// Dragging across the bars sets every bar the pointer passes over, so a
/// shape is drawn in one stroke. [cursor] marks one bar (the envelope's
/// step being played on the screen), -1 for none.
class ChipStepEditor extends StatelessWidget {
  const ChipStepEditor({
    super.key,
    required this.values,
    required this.accent,
    required this.height,
    required this.onChanged,
    this.semanticLabel,
  });

  /// The bars, 0-15 each.
  final List<int> values;

  /// The colour of the bars.
  final Color accent;

  /// The editor's height.
  final double height;

  /// Sets bar `index` to `value`.
  final void Function(int index, int value) onChanged;

  /// What a screen reader announces.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    // No LayoutBuilder: panel cards measure their intrinsic height, which a
    // LayoutBuilder cannot report. The width is read from the render box
    // when the pointer moves instead.
    return Semantics(
      label: semanticLabel,
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: Builder(
          builder: (box) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => _paint(d.localPosition, _sizeOf(box)),
            onPanStart: (d) => _paint(d.localPosition, _sizeOf(box)),
            onPanUpdate: (d) => _paint(d.localPosition, _sizeOf(box)),
            child: CustomPaint(painter: _StepPainter(values, accent)),
          ),
        ),
      ),
    );
  }

  /// The laid-out size of the editor under [box].
  static Size _sizeOf(BuildContext box) =>
      (box.findRenderObject() as RenderBox?)?.size ?? Size.zero;

  /// Sets the bar under [pos] to the level at [pos]'s height, when it
  /// changes.
  void _paint(Offset pos, Size size) {
    if (values.isEmpty || size.width <= 0) return;
    final index = (pos.dx / size.width * values.length)
        .floor()
        .clamp(0, values.length - 1);
    // The top of the editor is 15, the bottom 0.
    final level = ((1 - pos.dy / size.height) * 16).floor().clamp(0, 15);
    if (values[index] != level) onChanged(index, level);
  }
}

/// Paints [ChipStepEditor]'s bars over a faint grid of the 16 levels.
class _StepPainter extends CustomPainter {
  _StepPainter(this.values, this.accent);

  final List<int> values;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    final bg = Paint()..color = kChipCell;
    final r = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(6));
    canvas.drawRRect(r, bg);
    _paintGrid(canvas, size);
    final w = size.width / values.length;
    final bar = Paint()..color = accent;
    for (var i = 0; i < values.length; i++) {
      final h = (values[i] + 1) / 16 * (size.height - 4);
      canvas.drawRect(
        Rect.fromLTWH(i * w + 1, size.height - 2 - h, math.max(1, w - 2), h),
        bar,
      );
    }
  }

  /// Four faint lines: the quarters of the 16 levels.
  void _paintGrid(Canvas canvas, Size size) {
    final line = Paint()
      ..color = kChipBorder
      ..strokeWidth = 1;
    for (var q = 1; q < 4; q++) {
      final y = size.height * q / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
    }
  }

  @override
  bool shouldRepaint(_StepPainter old) =>
      old.accent != accent || !_same(old.values, values);

  static bool _same(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// What the Chip screen draws: one cycle of the channel's wave in the
/// chip's colour, as an oscilloscope frozen on a period.
class ChipScope extends StatelessWidget {
  const ChipScope({
    super.key,
    required this.channel,
    required this.duty,
    required this.wave,
    required this.accent,
    required this.lit,
  });

  /// The channel whose wave is drawn.
  final ChipChannel channel;

  /// The pulse's duty step, 0-3.
  final int duty;

  /// The drawn wave's 32 points (Wave channel).
  final List<int> wave;

  /// The trace's colour.
  final Color accent;

  /// Whether a note plays: the trace glows brighter.
  final bool lit;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _ScopePainter(_samples(), accent, lit),
      size: Size.infinite,
    );
  }

  /// Two periods of the wave, as 64 levels from -1 to 1.
  List<double> _samples() {
    const n = 64;
    return [for (var i = 0; i < n; i++) _at((i % 32) / 32, i)];
  }

  /// The wave at phase [p] (0-1); [i] seeds the noise.
  double _at(double p, int i) {
    switch (channel) {
      case ChipChannel.pulse:
        const duties = [0.125, 0.25, 0.5, 0.75];
        return p < duties[duty.clamp(0, 3)] ? 1 : -1;
      case ChipChannel.square:
        return p < 0.5 ? 1 : -1;
      case ChipChannel.triangle:
        // 32 steps, as the 2A03 plays it.
        final step = (p * 32).floor();
        final v = step < 16 ? 15 - step : step - 16;
        return v / 7.5 - 1;
      case ChipChannel.wave:
        return wave[(p * 32).floor() % 32] / 7.5 - 1;
      case ChipChannel.noise:
      case ChipChannel.kit:
        // A fixed pseudo-random pattern: the look of noise.
        return ((i * 7919 + 13) % 31) / 15 - 1;
      case ChipChannel.toneNoise:
        final sq = p < 0.5 ? 0.7 : -0.7;
        return sq + (((i * 7919 + 13) % 7) / 7 - 0.5) * 0.5;
    }
  }
}

/// Paints [ChipScope]'s trace as steps, the way a chip's output moves.
class _ScopePainter extends CustomPainter {
  _ScopePainter(this.samples, this.accent, this.lit);

  final List<double> samples;
  final Color accent;
  final bool lit;

  @override
  void paint(Canvas canvas, Size size) {
    final mid = size.height / 2;
    final amp = size.height * 0.38;
    final axis = Paint()
      ..color = accent.withValues(alpha: 0.18)
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, mid), Offset(size.width, mid), axis);
    final path = Path();
    final dx = size.width / samples.length;
    for (var i = 0; i < samples.length; i++) {
      final y = mid - samples[i] * amp;
      if (i == 0) {
        path.moveTo(0, y);
      } else {
        path.lineTo(i * dx, y);
      }
      path.lineTo((i + 1) * dx, y);
    }
    final trace = Paint()
      ..color = lit ? accent : accent.withValues(alpha: 0.7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = lit ? 2.2 : 1.6;
    canvas.drawPath(path, trace);
  }

  @override
  bool shouldRepaint(_ScopePainter old) =>
      old.accent != accent || old.lit != lit || old.samples != samples;
}

/// A chip's cartridge: its part number in a blocky face, a coloured label
/// strip and what it is, lit when chosen.
class ChipCartridge extends StatelessWidget {
  const ChipCartridge({
    super.key,
    required this.model,
    required this.subtitle,
    required this.selected,
    required this.minHeight,
    required this.onTap,
  });

  /// The chip on the cartridge.
  final ChipModel model;

  /// What the chip is ("4 channels · handheld console").
  final String subtitle;

  /// Whether this chip is the one playing.
  final bool selected;

  /// The cartridge's smallest height.
  final double minHeight;

  /// Picks this chip.
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = model.color;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? c.withValues(alpha: 0.16) : kChipCell,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: selected ? c : kChipBorder, width: selected ? 1.5 : 1),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: selected ? null : onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: minHeight),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
              child: _face(c),
            ),
          ),
        ),
      ),
    );
  }

  /// The label strip, the part number and the subtitle.
  Widget _face(Color c) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 28, height: 4, color: c),
        const SizedBox(height: 6),
        Text(model.label, style: chipPixelStyle(c, 15)),
        const SizedBox(height: 3),
        Text(
          subtitle,
          maxLines: 2,
          style: const TextStyle(color: kChipMuted, fontSize: 10.5),
        ),
      ],
    );
  }
}

/// The blocky lettering of the chip's names and of the screen: a heavy
/// monospace, spaced like a console's font.
TextStyle chipPixelStyle(Color color, double size) => TextStyle(
      color: color,
      fontSize: size,
      fontFamily: 'monospace',
      fontFamilyFallback: const ['Courier New', 'Courier'],
      fontWeight: FontWeight.w800,
      letterSpacing: 1.2,
    );
