import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'chip_widgets.dart';

/// The 6581's own drawings on the Chip panel: its voice on the screen, its
/// ADSR and its filter's answer. They mirror native_audio/gf_chip_sid.c,
/// simplified where a drawing allows.

/// The 6581's sixteen attack times, in milliseconds, from silence to the
/// top.
const List<int> kSidAttackMs = [
  2, 8, 16, 24, 38, 56, 68, 80, 100, 250, 500, 800, 1000, 3000, 5000, 8000,
];

/// The 6581's sixteen decay and release times, in milliseconds, from the
/// top to silence.
const List<int> kSidFallMs = [
  6, 24, 48, 72, 114, 168, 204, 240, 300, 750, 1500, 2400, 3000, 9000,
  15000, 24000,
];

/// The filter's cutoff, in Hz, for the panel's 0-1 position: 30 Hz to
/// 12 kHz on a log scale, as gf_chip_sid.c maps it.
double sidCutoffHz(double position) => 30.0 * math.pow(400.0, position);

/// The pulse width swing's speed, in Hz, for its 0-1 position: 0.1 to 8 Hz.
double sidPwmHz(double position) => 0.1 * math.pow(80.0, position);

/// The filter's damping (1/Q) for a 0-1 resonance: Q from 0.7 to 5.7.
double sidDamping(double resonance) => 1.0 / (0.707 * math.pow(8.0, resonance));

/// The 6581 voice the screen draws: two periods of its waves, with sync
/// and ring modulation, through its filter. Mirrors gf_chip_sid.c without
/// the band-limiting (a drawing has no aliases to fear).
class ChipSidShape {
  const ChipSidShape({
    required this.tri,
    required this.saw,
    required this.pulse,
    required this.noise,
    required this.pw,
    required this.sync,
    required this.ring,
    required this.semis,
    required this.lowPass,
    required this.bandPass,
    required this.highPass,
    required this.cutoff,
    required this.resonance,
    required this.is8580,
  });

  /// The waves switched on.
  final bool tri, saw, pulse, noise;

  /// The pulse width, 0-1.
  final double pw;

  /// Sync and ring modulation, and the second oscillator's distance in
  /// semitones.
  final bool sync, ring;
  final int semis;

  /// The filter's types, its cutoff (0-1 position) and resonance (0-1).
  final bool lowPass, bandPass, highPass;
  final double cutoff, resonance;

  /// The cleaner chip: louder combined waves, a filter that does not
  /// saturate.
  final bool is8580;

  /// Whether the filter is in the path.
  bool get filtered => lowPass || bandPass || highPass;

  /// [n] points over two periods, -1..1. The filter runs over half a
  /// period first, so it has settled when the drawing starts.
  List<double> samples(int n) {
    final ratio = math.pow(2.0, semis / 12.0).toDouble();
    final damp = sidDamping(resonance);
    // The cutoff in cycles per point, from its frequency against a note
    // drawn at 220 Hz: n / 2 points a period.
    final f = 2 * math.sin(math.pi * math.min(0.2, sidCutoffHz(cutoff) / 220.0 / (n / 2) / 2));
    var low = 0.0, band = 0.0;
    final out = <double>[];
    for (var i = -n ~/ 2; i < n; i++) {
      var v = _raw(i / n * 2, ratio);
      if (filtered) {
        // A state-variable filter, run twice per point for stability.
        var high = 0.0;
        for (var k = 0; k < 2; k++) {
          low += f * band;
          high = v - low - damp * band;
          band += f * high;
        }
        v = _mix(low, band * damp, high);
      }
      if (i >= 0) out.add(v);
    }
    return out;
  }

  /// The filter types chosen, added; the 6581 saturates them, more as the
  /// resonance rises.
  double _mix(double low, double band, double high) {
    var y = (lowPass ? low : 0.0) + (bandPass ? band : 0.0) + (highPass ? high : 0.0);
    if (!is8580) {
      final drive = 1.0 + 1.5 * resonance;
      y = _tanh(drive * y) / drive;
    }
    return y.clamp(-1.0, 1.0);
  }

  /// The waves at [phase] (in periods of the note), combined as the chip
  /// does: one alone as it is, several ANDed bit by bit.
  double _raw(double phase, double ratio) {
    final p = _frac(phase);
    final pc = sync ? _frac(p * ratio) : p;
    final msbm = _frac(phase * ratio) >= 0.5;
    final msbc = pc >= 0.5;
    final half = 2 * pc - (msbc ? 1 : 0);
    final t = (msbc != (ring && msbm)) ? 1 - half : half;
    final waves = <int>[
      if (tri) (t * 4095).round(),
      if (saw) (pc * 4095).round(),
      if (pulse) (pc < pw ? 4095 : 0),
      if (noise) ((phase * 24).floor() * 7919 + 13) % 256 << 4,
    ];
    if (waves.isEmpty) return 0;
    if (waves.length == 1) return waves.first / 2047.5 - 1;
    final bits = waves.reduce((a, b) => a & b);
    return (bits / 2047.5 - 1) * (is8580 ? 0.9 : 0.6);
  }

  static double _frac(double v) => v - v.floorToDouble();

  static double _tanh(double x) {
    final e = math.exp(2 * x);
    return (e - 1) / (e + 1);
  }
}

/// The 6581's ADSR as a curve: the key held, then let go at 1.5 s, the
/// times the chip's own.
class ChipSidEnvelopeGraph extends StatelessWidget {
  const ChipSidEnvelopeGraph({
    super.key,
    required this.attack,
    required this.decay,
    required this.sustain,
    required this.release,
    required this.accent,
    required this.heldLabel,
    required this.releasedLabel,
    required this.height,
  });

  /// The chip's steps, 0-15.
  final int attack, decay, sustain, release;
  final Color accent;

  /// The labels under the curve: while the key is held, and where it is
  /// let go.
  final String heldLabel, releasedLabel;
  final double height;

  /// The level, 0-1, [ms] after the key went down, the key still held:
  /// a straight climb, then a fall that slows towards the sustain.
  double levelAt(double ms) {
    final a = kSidAttackMs[attack.clamp(0, 15)].toDouble();
    if (ms < a) return ms / a;
    final s = sustain.clamp(0, 15) / 15;
    final d = kSidFallMs[decay.clamp(0, 15)].toDouble();
    return s + (1 - s) * math.exp(-(ms - a) / d * 3);
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: CustomPaint(
        painter: _SidEnvelopePainter(this),
        size: Size.infinite,
      ),
    );
  }
}

/// Paints [ChipSidEnvelopeGraph].
class _SidEnvelopePainter extends CustomPainter {
  _SidEnvelopePainter(this.g);

  final ChipSidEnvelopeGraph g;

  /// Where the key is let go, and the span drawn, in ms.
  static const double _off = 1500, _span = 2400;

  @override
  void paint(Canvas canvas, Size size) {
    final bottom = size.height - 18;
    double x(double ms) => ms / _span * size.width;
    double y(double l) => bottom - l * (bottom - 6);
    final rel = kSidFallMs[g.release.clamp(0, 15)].toDouble();
    final atOff = g.levelAt(_off);
    final path = Path();
    for (var i = 0; i <= 160; i++) {
      final ms = i / 160 * _span;
      final l = ms <= _off ? g.levelAt(ms) : atOff * math.exp(-(ms - _off) / rel * 3);
      i == 0 ? path.moveTo(x(ms), y(l)) : path.lineTo(x(ms), y(l));
    }
    _axes(canvas, size, bottom, x(_off));
    canvas.drawPath(
      path,
      Paint()
        ..color = g.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );
    _label(canvas, g.heldLabel, Offset(2, bottom + 3));
    _label(canvas, g.releasedLabel, Offset(x(_off) + 4, bottom + 3));
  }

  void _axes(Canvas canvas, Size size, double bottom, double offX) {
    final line = Paint()
      ..color = kChipBorder
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, bottom), Offset(size.width, bottom), line);
    canvas.drawLine(Offset(offX, 4), Offset(offX, bottom), line..color = kChipMuted.withValues(alpha: 0.5));
  }

  @override
  bool shouldRepaint(_SidEnvelopePainter old) =>
      old.g.attack != g.attack ||
      old.g.decay != g.decay ||
      old.g.sustain != g.sustain ||
      old.g.release != g.release ||
      old.g.accent != g.accent;
}

/// What the 6581's filter lets through, from 30 Hz to 12 kHz: the types
/// chosen added up, the cutoff marked. A flat line when no type is on.
class ChipFilterGraph extends StatelessWidget {
  const ChipFilterGraph({
    super.key,
    required this.lowPass,
    required this.bandPass,
    required this.highPass,
    required this.cutoff,
    required this.resonance,
    required this.accent,
    required this.lowLabel,
    required this.highLabel,
    required this.height,
  });

  final bool lowPass, bandPass, highPass;

  /// The cutoff's 0-1 position and the resonance, 0-1.
  final double cutoff, resonance;
  final Color accent;

  /// The labels at both ends: the low and the high frequencies.
  final String lowLabel, highLabel;
  final double height;

  bool get _on => lowPass || bandPass || highPass;

  /// The filter's gain at [hz], in dB: each type's answer over the shared
  /// denominator (1 − r²) + j·r·damping, r the frequency over the cutoff.
  double gainDb(double hz) {
    if (!_on) return 0;
    final r = hz / sidCutoffHz(cutoff);
    final d = sidDamping(resonance);
    final re = (lowPass ? 1.0 : 0.0) - (highPass ? r * r : 0.0);
    final im = bandPass ? r * d : 0.0;
    final dr = 1 - r * r, di = r * d;
    final mag = math.sqrt((re * re + im * im) / (dr * dr + di * di));
    return 20 * math.log(math.max(mag, 1e-4)) / math.ln10;
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: CustomPaint(painter: _FilterPainter(this), size: Size.infinite),
    );
  }
}

/// Paints [ChipFilterGraph]: +18 dB at the top, −30 dB at the bottom.
class _FilterPainter extends CustomPainter {
  _FilterPainter(this.g);

  final ChipFilterGraph g;

  static final double _lo = math.log(30), _hi = math.log(12000);

  @override
  void paint(Canvas canvas, Size size) {
    final bottom = size.height - 18;
    double x(double hz) => (math.log(hz) - _lo) / (_hi - _lo) * size.width;
    double y(double db) => 4 + (18 - db.clamp(-30.0, 18.0)) / 48 * (bottom - 4);
    final line = Paint()
      ..color = kChipBorder
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, y(0)), Offset(size.width, y(0)), line);
    if (g._on) {
      final cx = x(sidCutoffHz(g.cutoff));
      canvas.drawLine(Offset(cx, 4), Offset(cx, bottom), line..color = kChipMuted.withValues(alpha: 0.5));
    }
    final path = Path();
    for (var i = 0; i <= 120; i++) {
      final hz = math.exp(_lo + i / 120 * (_hi - _lo));
      final p = Offset(x(hz), y(g.gainDb(hz)));
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = g._on ? g.accent : kChipMuted
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2,
    );
    _label(canvas, g.lowLabel, Offset(2, bottom + 3));
    final high = _measure(g.highLabel);
    _label(canvas, g.highLabel, Offset(size.width - high.width - 2, bottom + 3));
  }

  @override
  bool shouldRepaint(_FilterPainter old) =>
      old.g.lowPass != g.lowPass ||
      old.g.bandPass != g.bandPass ||
      old.g.highPass != g.highPass ||
      old.g.cutoff != g.cutoff ||
      old.g.resonance != g.resonance ||
      old.g.accent != g.accent;
}

/// [text] laid out in the graphs' small muted face.
TextPainter _measure(String text) => TextPainter(
      text: TextSpan(text: text, style: const TextStyle(color: kChipMuted, fontSize: 10)),
      textDirection: TextDirection.ltr,
    )..layout();

/// Draws [text] at [at] in the graphs' small muted face.
void _label(Canvas canvas, String text, Offset at) => _measure(text).paint(canvas, at);
