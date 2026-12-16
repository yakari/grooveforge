// Tests for the Audio Looper's wait for the bar.
//
// With "Lock to the bar" on, Record arms the clip and recording starts on the
// next downbeat. Until then the armed state exists only on the Dart side: the
// native clip is still idle. Tests do not load the native audio library, so
// the native state always reads idle here, which is exactly the situation of
// an armed clip on a device. What is pinned down:
//
//   1. **The state poll leaves an armed clip armed** (it used to show IDLE
//      within 33 ms, and a second press armed it again).
//   2. **Cancel really cancels**: the next downbeat no longer starts
//      recording.

import 'package:flutter_test/flutter_test.dart';

import 'package:grooveforge/services/audio_looper_engine.dart';
import 'package:grooveforge/services/transport_engine.dart';

/// Puts an empty, idle clip in slot `al` and returns the looper.
AudioLooperEngine _looperWithEmptyClip(TransportEngine transport) {
  final looper = AudioLooperEngine(transport);
  looper.debugPutClip('al', AudioLooperClip(nativeIdx: 0, label: 'Clip 1'));
  return looper;
}

void main() {
  testWidgets('an armed clip stays armed while the state poll runs',
      (tester) async {
    final transport = TransportEngine();
    final looper = _looperWithEmptyClip(transport);

    looper.looperButtonPress('al');
    expect(looper.clips['al']!.state, AudioLooperState.armed);

    // Several poll periods (33 ms each) go by before the downbeat.
    await tester.pump(const Duration(milliseconds: 200));
    expect(looper.clips['al']!.state, AudioLooperState.armed);

    // The downbeat starts recording.
    looper.onTransportBeat(true);
    expect(looper.clips['al']!.state, AudioLooperState.recording);

    looper.stop('al');
    transport.stop();
    await tester.pump(const Duration(milliseconds: 100));
    looper.dispose();
  });

  testWidgets('cancelling an armed clip stops the next downbeat recording',
      (tester) async {
    final transport = TransportEngine();
    final looper = _looperWithEmptyClip(transport);

    looper.looperButtonPress('al'); // Record: armed
    looper.looperButtonPress('al'); // Cancel
    expect(looper.clips['al']!.state, AudioLooperState.idle);

    looper.onTransportBeat(true);
    expect(looper.clips['al']!.state, AudioLooperState.idle);

    transport.stop();
    await tester.pump(const Duration(milliseconds: 100));
    looper.dispose();
  });
}
