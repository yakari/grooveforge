// Tests for the transport's shared tick: the drum and bass generators play
// from it instead of timers of their own, so their notes leave together.

import 'package:flutter_test/flutter_test.dart';

import 'package:grooveforge/services/transport_engine.dart';

void main() {
  late TransportEngine transport;

  setUp(() {
    // 300 BPM, the fastest tempo: five beats a second keeps the tests short.
    transport = TransportEngine()..bpm = 300;
  });

  tearDown(() {
    transport.stop();
    transport.dispose();
  });

  /// Waits [ms] milliseconds of real time, letting the clock tick.
  Future<void> wait(int ms) => Future<void>.delayed(Duration(milliseconds: ms));

  test('tick listeners run while playing, and stop with the transport',
      () async {
    var ticks = 0;
    transport.addTickListener(() => ticks++);
    await wait(40);
    expect(ticks, 0, reason: 'stopped');

    transport.play();
    await wait(100);
    expect(ticks, greaterThan(3));

    transport.stop();
    final atStop = ticks;
    await wait(50);
    expect(ticks, atStop);
  });

  test('listeners see the position already moved, in the order added',
      () async {
    final seen = <(String, double)>[];
    transport
      ..addTickListener(() => seen.add(('drums', transport.positionInBeats)))
      ..addTickListener(() => seen.add(('bass', transport.positionInBeats)));
    transport.play();
    await wait(60);
    transport.stop();

    expect(seen, isNotEmpty);
    // Drums then bass on every tick, reading the very same position: a
    // kick and the bass note due with it leave in the same pass.
    for (var i = 0; i + 1 < seen.length; i += 2) {
      expect(seen[i].$1, 'drums');
      expect(seen[i + 1].$1, 'bass');
      expect(seen[i + 1].$2, seen[i].$2);
    }
    // Play starts the position at beat 1; the first tick is past it.
    expect(seen.first.$2, greaterThan(1.0));
  });

  test('a listener added twice runs once per tick', () async {
    var ticks = 0;
    void listener() => ticks++;
    transport
      ..addTickListener(listener)
      ..addTickListener(listener);
    var beats = 0;
    transport.onBeat = (_) => beats++;
    transport.play();
    await wait(100);
    transport.stop();
    // Ten-millisecond ticks over ~100 ms: well under 20 if it ran once.
    expect(ticks, lessThan(15));
    expect(beats, greaterThan(0));
  });

  test('a listener that stops the transport ends the tick: no beat follows',
      () async {
    var beats = 0;
    transport.onBeat = (_) => beats++;
    transport.play();
    // Play fires beat 1 at once.
    expect(beats, 1);
    // The song's end: the drum generator stops the transport from its tick.
    transport.addTickListener(transport.stop);
    await wait(300);
    expect(transport.isPlaying, isFalse);
    expect(beats, 1);
  });

  test('removed listeners no longer run', () async {
    var ticks = 0;
    void listener() => ticks++;
    transport
      ..addTickListener(listener)
      ..removeTickListener(listener);
    transport.play();
    await wait(60);
    expect(ticks, 0);
  });
}
