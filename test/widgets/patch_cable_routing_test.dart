// Tests for the geometry of cables in the patch view: lanes in a gutter on
// the right of the panels, so the long vertical runs never lie on top of
// each other or across a panel.

import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge/widgets/patch_cable_routing.dart';

CableEnds _cable(String id, double fromY, double toY, {double x = 40}) =>
    CableEnds(id: id, from: Offset(x, fromY), to: Offset(x + 20, toY));

void main() {
  group('lanes', () {
    test('cables one after the other share a lane', () {
      final lanes = assignCableLanes([
        _cable('a', 0, 100),
        _cable('b', 200, 300),
      ]);
      expect(lanes.count, 1);
      expect(lanes.laneOf['a'], lanes.laneOf['b']);
    });

    test('cables side by side never share one', () {
      final lanes = assignCableLanes([
        _cable('a', 0, 300),
        _cable('b', 100, 400),
        _cable('c', 350, 500), // overlaps b, not a
      ]);
      expect(lanes.count, 2);
      expect(lanes.laneOf['a'], isNot(lanes.laneOf['b']));
      expect(lanes.laneOf['b'], isNot(lanes.laneOf['c']));
    });

    test('an output feeding two inputs gives each cable its own lane', () {
      // Both start at the same jack: touching runs count as overlapping.
      final lanes = assignCableLanes([
        _cable('to-near', 100, 200),
        _cable('to-far', 100, 500),
      ]);
      expect(lanes.count, 2);
    });

    test('upward cables are routed like downward ones', () {
      final lanes = assignCableLanes([
        _cable('up', 400, 100),
        _cable('down', 150, 300),
      ]);
      expect(lanes.count, 2);
    });

    test('the same patch always gets the same lanes', () {
      final cables = [
        _cable('b', 0, 300),
        _cable('a', 0, 300),
        _cable('c', 100, 200),
      ];
      final first = assignCableLanes(cables).laneOf;
      final again = assignCableLanes(cables.reversed.toList()).laneOf;
      expect(again, first);
    });
  });

  group('gutter', () {
    test('no cable, no gutter', () => expect(cableGutterWidth(0), 0));

    test('it grows with the lanes, up to a cap', () {
      expect(cableGutterWidth(2), greaterThan(cableGutterWidth(1)));
      expect(cableGutterWidth(40), lessThanOrEqualTo(maxCableGutter));
    });

    test('every lane sits inside the gutter', () {
      const width = 400.0;
      for (final count in [1, 3, 12, 40]) {
        final gutterStart = width - cableGutterWidth(count);
        for (var lane = 0; lane < count; lane++) {
          final x = cableLaneX(lane, count, width);
          expect(x, greaterThanOrEqualTo(gutterStart), reason: '$count lanes');
          expect(x, lessThan(width));
        }
      }
    });
  });

  group('route', () {
    test('a cable leaves its jack, runs down its lane, and plugs in', () {
      const width = 400.0;
      final cable = _cable('a', 100, 400);
      final path = routeCable(cable, 0, 1, width);
      final points = samplePath(path, step: 2);
      final laneX = cableLaneX(0, 1, width);

      expect(points.first, offsetMoreOrLessEquals(cable.from, epsilon: 0.5));
      expect(points.last, offsetMoreOrLessEquals(cable.to, epsilon: 0.5));
      // Halfway down, the cable is in its lane, not over the panels.
      final middle = points.where((p) => (p.dy - 250).abs() < 2);
      expect(middle, isNotEmpty);
      for (final p in middle) {
        expect(p.dx, closeTo(laneX, 0.5));
      }
    });

    test('a tap near the cable is close to it, a tap on a panel is not', () {
      final path = routeCable(_cable('a', 100, 400), 0, 1, 400);
      final samples = samplePath(path);
      expect(distanceToSamples(Offset(cableLaneX(0, 1, 400) - 8, 250), samples),
          lessThan(10));
      expect(distanceToSamples(const Offset(150, 250), samples),
          greaterThan(100));
    });
  });
}
