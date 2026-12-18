import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/chip_model.dart';
import 'chip_sid_widgets.dart';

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
    this.fm,
    this.sid,
  });

  /// The FM voice drawn instead of a fixed wave, on the FM channel.
  final ChipFmShape? fm;

  /// The 6581 voice drawn instead of a fixed wave, on its voice channel.
  final ChipSidShape? sid;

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
    final painter = switch ((fm, sid)) {
      (final f?, _) => _ScopePainter(f.samples(128), accent, lit, smooth: true),
      (_, final s?) => _ScopePainter(s.samples(128), accent, lit, smooth: true),
      _ => _ScopePainter(_samples(), accent, lit),
    };
    return CustomPaint(
      painter: painter,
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
      case ChipChannel.fm:
      case ChipChannel.voice:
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
  _ScopePainter(this.samples, this.accent, this.lit, {this.smooth = false});

  final List<double> samples;
  final Color accent;
  final bool lit;

  /// Draws a curve through the samples instead of steps: an FM chip's
  /// output is a sine bent by its modulators, not a held level.
  final bool smooth;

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
      if (!smooth) path.lineTo((i + 1) * dx, y);
    }
    final trace = Paint()
      ..color = lit ? accent : accent.withValues(alpha: 0.7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = lit ? 2.2 : 1.6;
    canvas.drawPath(path, trace);
  }

  @override
  bool shouldRepaint(_ScopePainter old) =>
      old.accent != accent ||
      old.lit != lit ||
      old.smooth != smooth ||
      !_same(old.samples, samples);

  static bool _same(List<double> a, List<double> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}

/// An FM voice as the screen draws it: two periods of the sound its
/// operators make, worked out from the panel's settings (each operator a
/// sine whose phase the ones wired into it push about).
class ChipFmShape {
  const ChipFmShape({
    required this.algorithm,
    required this.ratios,
    required this.levels,
    required this.waves,
    required this.bright,
    required this.bite,
  });

  /// How the operators are wired.
  final ChipFmAlgorithm algorithm;

  /// Each operator's ratio (0 = half the note) and level (0-1).
  final List<int> ratios;
  final List<double> levels;

  /// Each operator's YM3812 wave (0 = sine); empty on the YM2612.
  final List<int> waves;

  /// Brightness and bite, 0-1.
  final double bright;
  final double bite;

  /// [n] samples over two periods, from -1 to 1.
  List<double> samples(int n) =>
      [for (var i = 0; i < n; i++) _at(2 * i / n)];

  /// The voice at phase [ph], in periods of the note.
  double _at(double ph) {
    final ops = ratios.length;
    final out = List<double>.filled(ops + 1, 0);
    // How hard a modulator pushes, as the Brightness knob sets it.
    final depth = 0.3 + 2.7 * bright;
    for (var k = 1; k <= ops; k++) {
      final r = ratios[k - 1];
      final theta = 2 * math.pi * ph * (r == 0 ? 0.5 : r);
      var mod = 0.0;
      for (final (from, to) in algorithm.links) {
        if (to == k) mod += out[from] * depth;
      }
      if (k == 1) mod += bite * 1.6 * math.sin(theta); // feedback
      out[k] = _shape(math.sin(theta + mod), theta + mod, k) * levels[k - 1];
    }
    final carriers = algorithm.carriers;
    var sum = 0.0;
    for (final k in carriers) {
      sum += out[k];
    }
    return (sum / math.sqrt(carriers.length)).clamp(-1.0, 1.0);
  }

  /// Operator [k]'s sine [v] (at angle [a]) through its YM3812 wave: half
  /// sine, rectified, or quarter pulses.
  double _shape(double v, double a, int k) {
    if (waves.length < k) return v;
    return switch (waves[k - 1]) {
      1 => math.max(0, v),
      2 => v.abs(),
      3 => (a / (math.pi / 2)) % 2 < 1 ? v.abs() : 0,
      _ => v,
    };
  }
}

/// The FM algorithms drawn as small diagrams, one to tap: operators in
/// boxes (filled when heard, the carriers), wires from modulator to the
/// operator it bends, and operator 1's feedback loop in orange.
class ChipAlgorithmPicker extends StatelessWidget {
  const ChipAlgorithmPicker({
    super.key,
    required this.algorithms,
    required this.operators,
    required this.selected,
    required this.names,
    required this.semanticNames,
    required this.width,
    required this.cellHeight,
    required this.accent,
    required this.onChanged,
    this.label,
  });

  /// Shown above the diagrams.
  final String? label;

  /// The algorithms, in the order of the `fm_alg` parameter.
  final List<ChipFmAlgorithm> algorithms;

  /// How many operators each voice has (4 or 2).
  final int operators;

  /// The chosen algorithm.
  final int selected;

  /// Each algorithm's short name under its diagram, and its spoken name.
  final List<String> names;
  final List<String> semanticNames;

  /// The picker's width and the smallest height of a cell.
  final double width;
  final double cellHeight;

  /// The chip's colour.
  final Color accent;

  /// Picks an algorithm.
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final cols = algorithms.length > 4 ? 4 : algorithms.length;
    final cell = ((width - 6 * (cols - 1)) / cols).floorToDouble();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null) ...[
          Text(label!, style: const TextStyle(color: kChipMuted, fontSize: 12)),
          const SizedBox(height: 6),
        ],
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (var i = 0; i < algorithms.length; i++)
              SizedBox(width: cell, child: _cell(i)),
          ],
        ),
      ],
    );
  }

  /// One algorithm's tappable diagram and name.
  Widget _cell(int i) {
    final on = i == selected;
    return Semantics(
      button: true,
      selected: on,
      label: semanticNames[i],
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () => onChanged(i),
        child: Container(
          constraints: BoxConstraints(minHeight: cellHeight),
          padding: const EdgeInsets.fromLTRB(2, 6, 2, 4),
          decoration: BoxDecoration(
            color: on ? accent.withValues(alpha: 0.14) : kChipCell,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: on ? accent : kChipBorder),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 52,
                width: double.infinity,
                child: CustomPaint(
                  painter: _AlgorithmPainter(
                    algorithms[i],
                    operators,
                    accent,
                    on,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                names[i],
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: on ? const Color(0xFFECECF3) : kChipMuted,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Draws one algorithm: operators placed in columns by how many steps they
/// are from the output, carriers on the right.
class _AlgorithmPainter extends CustomPainter {
  _AlgorithmPainter(this.algorithm, this.operators, this.accent, this.on);

  final ChipFmAlgorithm algorithm;
  final int operators;
  final Color accent;
  final bool on;

  static const double _boxW = 13;
  static const double _boxH = 11;

  @override
  void paint(Canvas canvas, Size size) {
    final pos = _layout(size);
    final wire = Paint()
      ..color = on ? accent : const Color(0xFF6E6E82)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    _drawLinks(canvas, pos, wire);
    _drawOutput(canvas, size, pos, wire);
    _drawFeedback(canvas, pos[1]!);
    for (final e in pos.entries) {
      _drawBox(canvas, e.key, e.value);
    }
  }

  /// Steps from operator [k] to the output: 0 for a carrier.
  int _depth(int k, Map<int, int> memo) {
    if (memo[k] case final d?) return d;
    if (algorithm.carriers.contains(k)) return memo[k] = 0;
    var deepest = 0;
    for (final (from, to) in algorithm.links) {
      if (from == k) deepest = math.max(deepest, _depth(to, memo));
    }
    return memo[k] = 1 + deepest;
  }

  /// Each operator's box, top-left corner: deeper modulators to the left,
  /// operators of one column spread evenly from top to bottom.
  Map<int, Offset> _layout(Size size) {
    final memo = <int, int>{};
    final columns = <int, List<int>>{};
    var maxDepth = 0;
    for (var k = 1; k <= operators; k++) {
      final d = _depth(k, memo);
      maxDepth = math.max(maxDepth, d);
      (columns[d] ??= []).add(k);
    }
    final usable = size.width - 18 - _boxW;
    final colW = maxDepth == 0 ? 0.0 : usable / maxDepth;
    final pos = <int, Offset>{};
    for (final e in columns.entries) {
      final gap = size.height / (e.value.length + 1);
      for (final (j, k) in e.value.indexed) {
        pos[k] = Offset(
          6 + (maxDepth - e.key) * colW,
          gap * (j + 1) - _boxH / 2,
        );
      }
    }
    return pos;
  }

  /// A wire from each modulator to the operator it bends.
  void _drawLinks(Canvas canvas, Map<int, Offset> pos, Paint wire) {
    for (final (from, to) in algorithm.links) {
      final a = pos[from]! + const Offset(_boxW, _boxH / 2);
      final b = pos[to]! + const Offset(0, _boxH / 2);
      final mx = (a.dx + b.dx) / 2;
      canvas.drawPath(
        Path()
          ..moveTo(a.dx, a.dy)
          ..lineTo(mx, a.dy)
          ..lineTo(mx, b.dy)
          ..lineTo(b.dx, b.dy),
        wire,
      );
    }
  }

  /// The carriers gathered on a bus to the output, on the right.
  void _drawOutput(Canvas canvas, Size size, Map<int, Offset> pos, Paint wire) {
    final bus = size.width - 6;
    final ys = <double>[];
    for (final k in algorithm.carriers) {
      final p = pos[k]! + const Offset(_boxW, _boxH / 2);
      canvas.drawLine(p, Offset(bus, p.dy), wire);
      ys.add(p.dy);
    }
    canvas.drawLine(Offset(bus, ys.reduce(math.min)),
        Offset(bus, ys.reduce(math.max)), wire);
    canvas.drawLine(Offset(bus, size.height / 2),
        Offset(size.width, size.height / 2), wire);
  }

  /// Operator 1's loop into itself: the bite.
  void _drawFeedback(Canvas canvas, Offset p) {
    final paint = Paint()
      ..color = on ? const Color(0xFFFFAD42) : const Color(0xFF4A4A58)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawPath(
      Path()
        ..moveTo(p.dx + _boxW, p.dy + 3)
        ..relativeLineTo(3, 0)
        ..relativeLineTo(0, -6)
        ..relativeLineTo(-(_boxW + 6), 0)
        ..relativeLineTo(0, _boxH / 2 + 3)
        ..relativeLineTo(3, 0),
      paint,
    );
  }

  /// Operator [k]'s box and number.
  void _drawBox(Canvas canvas, int k, Offset p) {
    final carrier = algorithm.carriers.contains(k);
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(p.dx, p.dy, _boxW, _boxH),
      const Radius.circular(2),
    );
    final fill = carrier
        ? (on ? accent : const Color(0xFF5A5A6A))
        : const Color(0xFF16161E);
    canvas.drawRRect(rect, Paint()..color = fill);
    canvas.drawRRect(
      rect,
      Paint()
        ..color = on ? accent : const Color(0xFF5A5A6A)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
    final text = TextPainter(
      text: TextSpan(
        text: '$k',
        style: TextStyle(
          fontSize: 8,
          fontWeight: FontWeight.w700,
          color: carrier
              ? const Color(0xFF0B0B10)
              : (on ? const Color(0xFFECECF3) : kChipMuted),
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    text.paint(
      canvas,
      p + Offset((_boxW - text.width) / 2, (_boxH - text.height) / 2),
    );
  }

  @override
  bool shouldRepaint(_AlgorithmPainter old) =>
      old.algorithm != algorithm ||
      old.operators != operators ||
      old.accent != accent ||
      old.on != on;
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

/// One FM operator's envelope settings, each 0-1 as the panel's knobs
/// show them, and the level they give over time.
///
/// The times are a drawing, not a measure: the real chip's speeds depend
/// on the note played (key scaling), so the graph shows the shape of the
/// envelope at middle C, as the mockup agreed.
class ChipOpEnvelope {
  const ChipOpEnvelope({
    required this.attack,
    required this.decay,
    required this.sustain,
    required this.release,
    this.fade = 0,
    this.fadeAtReleaseSpeed = false,
  });

  /// How long the level takes to climb to full.
  final double attack;

  /// How long it takes to fall from full to [sustain].
  final double decay;

  /// The level held while the key stays down, before [fade].
  final double sustain;

  /// How long the level takes to die once the key is let go.
  final double release;

  /// The YM2612's second decay: 0 holds the sustain, above 0 the level
  /// keeps falling while the key is held, faster as it grows.
  final double fade;

  /// The YM3812's "fades while held": its only second decay runs at the
  /// release speed, so [fade] only switches it on.
  final bool fadeAtReleaseSpeed;

  /// Where the graph lets the key go, in milliseconds.
  static const double releaseAtMs = 1500;

  /// How much time the graph spans, in milliseconds.
  static const double spanMs = 2400;

  double get _attackMs => attack * attack * 2000;
  double get _decayMs => math.max(20, decay * decay * 3000);
  double get _releaseMs => math.max(20, release * release * 3000);

  /// The time constant of the fall while held, or 0 when the sustain
  /// holds.
  double get _fadeMs {
    if (fade < 0.005) return 0;
    if (fadeAtReleaseSpeed) return math.max(120, _releaseMs);
    return 150 + 5000 * (1 - fade) * (1 - fade);
  }

  /// The level, 0-1, while the key is held, [ms] after the note starts.
  double _heldLevel(double ms) {
    final a = _attackMs;
    if (ms < a) return ms / a; // the attack climbs in a straight line
    // The decay falls towards the sustain; the fade, if any, pulls the
    // whole curve down while the key stays held.
    final fall = math.exp(-(ms - a) / _decayMs * 3);
    final fadeMs = _fadeMs;
    final held = fadeMs > 0 ? math.exp(-(ms - a) / fadeMs) : 1.0;
    return (sustain + (1 - sustain) * fall) * held;
  }

  /// The level, 0-1, [ms] after the note starts, the key being let go at
  /// [releaseAtMs].
  double levelAt(double ms) {
    if (ms <= releaseAtMs) return _heldLevel(ms);
    final atRelease = _heldLevel(releaseAtMs);
    return atRelease * math.exp(-(ms - releaseAtMs) / _releaseMs * 3);
  }
}

/// The envelopes of every operator of an FM voice on one graph: the one
/// being edited in the chip's colour, the others in grey behind it, and a
/// mark where the key is let go.
class ChipEnvelopeGraph extends StatelessWidget {
  const ChipEnvelopeGraph({
    super.key,
    required this.envelopes,
    required this.selected,
    required this.accent,
    required this.heldLabel,
    required this.releasedLabel,
    this.height = 96,
  });

  /// One envelope per operator, operator 1 first.
  final List<ChipOpEnvelope> envelopes;

  /// The index in [envelopes] of the operator being edited.
  final int selected;

  /// The colour of the edited operator's curve.
  final Color accent;

  /// The label over the held part of the graph.
  final String heldLabel;

  /// The label at the release mark.
  final String releasedLabel;

  /// The graph's height.
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _EnvelopePainter(
          envelopes,
          selected,
          accent,
          heldLabel,
          releasedLabel,
        ),
      ),
    );
  }
}

/// Paints [ChipEnvelopeGraph].
class _EnvelopePainter extends CustomPainter {
  _EnvelopePainter(
    this.envelopes,
    this.selected,
    this.accent,
    this.heldLabel,
    this.releasedLabel,
  );

  final List<ChipOpEnvelope> envelopes;
  final int selected;
  final Color accent;
  final String heldLabel;
  final String releasedLabel;

  /// Room left above the curves for the labels.
  static const double _top = 16;

  @override
  void paint(Canvas canvas, Size size) {
    final box = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(6),
    );
    canvas.drawRRect(box, Paint()..color = kChipCell);
    final releaseX = size.width *
        ChipOpEnvelope.releaseAtMs /
        ChipOpEnvelope.spanMs;
    _paintReleaseMark(canvas, size, releaseX);
    // The other operators first, so the edited one is drawn on top.
    for (var i = 0; i < envelopes.length; i++) {
      if (i != selected) _paintCurve(canvas, size, envelopes[i], kChipBorder);
    }
    if (selected >= 0 && selected < envelopes.length) {
      _paintCurve(canvas, size, envelopes[selected], accent);
    }
    _paintLabel(canvas, heldLabel, const Offset(6, 2));
    _paintLabel(canvas, releasedLabel, Offset(releaseX + 4, 2));
  }

  /// A dashed vertical line where the key is let go.
  void _paintReleaseMark(Canvas canvas, Size size, double x) {
    final dash = Paint()
      ..color = kChipMuted.withValues(alpha: 0.5)
      ..strokeWidth = 1;
    for (var y = _top; y < size.height; y += 6) {
      canvas.drawLine(Offset(x, y), Offset(x, math.min(y + 3, size.height)), dash);
    }
  }

  /// One envelope as a line across the graph.
  void _paintCurve(Canvas canvas, Size size, ChipOpEnvelope env, Color color) {
    final usable = size.height - _top - 4;
    final path = Path();
    const steps = 160;
    for (var i = 0; i <= steps; i++) {
      final ms = ChipOpEnvelope.spanMs * i / steps;
      final x = size.width * i / steps;
      final y = _top + (1 - env.levelAt(ms).clamp(0.0, 1.0)) * usable;
      i == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
  }

  /// A small muted label at [at].
  void _paintLabel(Canvas canvas, String text, Offset at) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(color: kChipMuted, fontSize: 10),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, at);
  }

  @override
  bool shouldRepaint(_EnvelopePainter old) => true; // cheap; params change often
}
