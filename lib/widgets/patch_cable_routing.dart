import 'dart:math' as math;
import 'dart:ui';

// ─── Cable routing in the patch view ─────────────────────────────────────────
//
// Cables used to run as one curve straight from jack to jack, across every
// panel in between, on top of each other's jacks and labels: past a few
// cables the patch could not be read. They now run like a wiring diagram:
//
//     ┌ KEYBOARD ─────────────┐
//     │ MIDI OUT ●────────────┼──┐      each cable rises a little above its
//     │ CHORD OUT ●───────────┼─┐│      jack, runs to a lane in the gutter
//     └───────────────────────┘ ││      on the right of the panels, goes
//     ┌ RIFF ─────────────────┐ ││      down (or up) that lane, and comes
//     │ MIDI IN ●─────────────┼─┼┘      back the same way into the other
//     └───────────────────────┘ │       jack.
//
// Two cables whose vertical runs overlap never share a lane, so the long
// vertical parts never lie on top of each other and never cross a panel.

/// One cable to route: its id and the centres of its two jacks.
class CableEnds {
  /// Describes the cable [id] from the jack at [from] to the jack at [to].
  const CableEnds({required this.id, required this.from, required this.to});

  /// The cable's id (an [AudioGraph] connection id or a data cable id).
  final String id;

  /// Centre of the source jack.
  final Offset from;

  /// Centre of the destination jack.
  final Offset to;

  double get _top => math.min(from.dy, to.dy);
  double get _bottom => math.max(from.dy, to.dy);
}

/// Lanes given to a set of cables, numbered from the outer edge inwards.
class CableLanes {
  /// The lane of each cable id, and how many lanes are in use.
  const CableLanes(this.laneOf, this.count);

  /// Lane of each cable, by id. Lane 0 is the outermost.
  final Map<String, int> laneOf;

  /// Number of lanes in use: the most cables running side by side at any
  /// height of the rack.
  final int count;
}

/// Gap below which two vertical runs count as overlapping, so that two
/// cables meeting at one jack (an output feeding two inputs) still get a
/// lane each.
const double _laneClearance = 12;

/// Gives each cable a lane so that no two cables whose vertical runs overlap
/// share one.
///
/// The classic interval-colouring greedy: cables sorted by the top of their
/// run, each takes the lowest lane already free at that height. This uses
/// as few lanes as possible: as many as the most cables stacked at one
/// height. Ties are broken by id, so the same patch always gets the same
/// lanes and the cables do not jump between frames.
CableLanes assignCableLanes(List<CableEnds> cables) {
  final sorted = [...cables]..sort((a, b) {
      final byTop = a._top.compareTo(b._top);
      return byTop != 0 ? byTop : a.id.compareTo(b.id);
    });
  final laneBottoms = <double>[]; // where each lane becomes free again
  final laneOf = <String, int>{};
  for (final cable in sorted) {
    var lane = laneBottoms.indexWhere((b) => b + _laneClearance <= cable._top);
    if (lane == -1) {
      lane = laneBottoms.length;
      laneBottoms.add(cable._bottom);
    } else {
      laneBottoms[lane] = cable._bottom;
    }
    laneOf[cable.id] = lane;
  }
  return CableLanes(laneOf, laneBottoms.length);
}

/// Distance between two lanes, shrinking when many are needed so the gutter
/// never takes more than [maxCableGutter].
double cableLaneSpacing(int laneCount) {
  const comfortable = 7.0;
  if (laneCount <= 0) return comfortable;
  final room = maxCableGutter - _gutterMargin * 2;
  return math.min(comfortable, room / laneCount);
}

/// Widest the gutter may grow on the right of the panels.
const double maxCableGutter = 64;

/// Space between the outermost lane and the screen edge, and between the
/// innermost lane and the panels.
const double _gutterMargin = 6;

/// Width the panels leave free on their right for [laneCount] lanes.
double cableGutterWidth(int laneCount) {
  if (laneCount <= 0) return 0;
  return _gutterMargin * 2 + (laneCount - 1) * cableLaneSpacing(laneCount);
}

/// Horizontal position of [lane] in an area [width] wide.
double cableLaneX(int lane, int laneCount, double width) =>
    width - _gutterMargin - lane * cableLaneSpacing(laneCount);

/// How far above its jack a cable runs to its lane: clear of the jack and of
/// the jacks beside it in the same row, staggered a little by lane so two
/// cables leaving one row do not share their horizontal run.
double cableRise(int lane) => 18 + (lane % 3) * 3;

/// The path of a cable along its [lane]: up from the source jack, across to
/// the lane, along it, across to the destination, down into its jack, with
/// rounded corners.
Path routeCable(CableEnds cable, int lane, int laneCount, double width) {
  final x = cableLaneX(lane, laneCount, width);
  final rise = cableRise(lane);
  final a = cable.from;
  final b = cable.to;
  return roundedPolyline([
    a,
    Offset(a.dx, a.dy - rise),
    Offset(x, a.dy - rise),
    Offset(x, b.dy - rise),
    Offset(b.dx, b.dy - rise),
    b,
  ]);
}

/// A path through [points] whose corners are rounded with [radius], or less
/// where a segment is too short for it.
Path roundedPolyline(List<Offset> points, {double radius = 6}) {
  final path = Path();
  if (points.isEmpty) return path;
  path.moveTo(points.first.dx, points.first.dy);
  for (var i = 1; i < points.length - 1; i++) {
    final prev = points[i - 1];
    final corner = points[i];
    final next = points[i + 1];
    final inLength = (corner - prev).distance;
    final outLength = (next - corner).distance;
    final r = math.min(radius, math.min(inLength, outLength) / 2);
    if (r <= 0.01) {
      path.lineTo(corner.dx, corner.dy);
      continue;
    }
    final entry = corner - (corner - prev) / inLength * r;
    final exit = corner + (next - corner) / outLength * r;
    path.lineTo(entry.dx, entry.dy);
    path.quadraticBezierTo(corner.dx, corner.dy, exit.dx, exit.dy);
  }
  path.lineTo(points.last.dx, points.last.dy);
  return path;
}

/// [path] cut into dashes [dash] long with [gap] between them, for a line
/// that is drawn but not there (a MIDI FX chain's return path).
Path dashPath(Path path, {double dash = 7, double gap = 5}) {
  final dashed = Path();
  for (final metric in path.computeMetrics()) {
    for (var d = 0.0; d < metric.length; d += dash + gap) {
      dashed.addPath(
        metric.extractPath(d, math.min(d + dash, metric.length)),
        Offset.zero,
      );
    }
  }
  return dashed;
}

/// Points along [path] every [step] pixels, used to find which cable a tap
/// landed on.
List<Offset> samplePath(Path path, {double step = 6}) {
  final points = <Offset>[];
  for (final metric in path.computeMetrics()) {
    for (var d = 0.0; d < metric.length; d += step) {
      final tangent = metric.getTangentForOffset(d);
      if (tangent != null) points.add(tangent.position);
    }
    final end = metric.getTangentForOffset(metric.length);
    if (end != null) points.add(end.position);
  }
  return points;
}

/// Shortest distance from [point] to any of [samples].
double distanceToSamples(Offset point, List<Offset> samples) {
  var best = double.infinity;
  for (final s in samples) {
    final d = (s - point).distanceSquared;
    if (d < best) best = d;
  }
  return math.sqrt(best);
}

/// How far a hanging cable from [from] to [to] droops: more the further
/// apart its jacks are across the screen, as a longer span of cable would,
/// within 30 to 90 px: enough to see it hang, not so much that it loops
/// down onto the jacks below its far end.
double cableSag(Offset from, Offset to) =>
    ((to.dx - from.dx).abs() * 0.25 + 30).clamp(50.0, 120.0);
