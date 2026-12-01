import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart'
    show GFTransportContext;
import 'audio_input_ffi.dart';
import 'vst_host_service.dart';

// Sample rate for positionInSamples advancement — must match the audio engine.
const int _kSampleRate = 48000;

/// Prints one `[TRANSPORT]` line per beat with its timing (see
/// [TransportEngine._logBeat]). Off by default: turn it on to measure how
/// late the clock ticks, e.g. when the rhythm sounds uneven.
const bool kLogTransportTiming = false;

class TransportEngine extends ChangeNotifier {
  double _bpm = 120.0;
  int _timeSigNumerator = 4;
  int _timeSigDenominator = 4;
  bool _isPlaying = false;
  final bool _isRecording = false;
  double _positionInBeats = 0.0;
  int _positionInSamples = 0;
  double _swing = 0.0;
  bool _metronomeEnabled = false;

  // Fires on each beat boundary while playing. [isDownbeat] == true on beat 1 of each bar.
  void Function(bool isDownbeat)? onBeat;
  /// Additional beat callback for the audio looper bar-sync.
  void Function(bool isDownbeat)? onBeatAudioLooper;

  // Incremented on each beat; listen with ValueListenableBuilder for visual pulse.
  final ValueNotifier<int> beatCount = ValueNotifier(0);

  Timer? _ticker;

  /// Callbacks run on every tick while playing, right after the position
  /// moves (see [addTickListener]).
  final List<VoidCallback> _tickListeners = [];

  /// Monotonic clock started on Play. The position advances by the time it
  /// measures between ticks, so a change of the system clock (NTP, manual)
  /// can never make the tempo jump, as it could with `DateTime.now()`.
  final Stopwatch _clock = Stopwatch();

  /// When the previous beat fired, in microseconds of [_clock].
  int _lastBeatMicros = 0;

  /// The longest wait between two ticks since the previous beat, in
  /// microseconds. A tick due every 10 ms that waits much longer means the
  /// Dart thread was busy (UI rebuild, heavy work), which delays every note
  /// the generators send.
  int _maxTickGapMicros = 0;

  /// When the previous tick ran, in microseconds of [_clock].
  int _lastTickMicros = 0;

  /// Registers [listener] to run on every tick of the transport clock while
  /// it plays (every 10 ms), after the position has moved and before the
  /// beat callbacks.
  ///
  /// The drum and bass generators play their notes from here rather than
  /// from timers of their own. With one timer each, a kick and the bass note
  /// due with it could leave up to a tick apart, and each generator read a
  /// position up to a tick old; on the shared tick both read the same,
  /// fresh position and fire in the same pass. Listeners run in the order
  /// they were added.
  void addTickListener(VoidCallback listener) {
    if (!_tickListeners.contains(listener)) _tickListeners.add(listener);
  }

  /// Removes a listener added with [addTickListener].
  void removeTickListener(VoidCallback listener) =>
      _tickListeners.remove(listener);

  void _syncToHost() {
    VstHostService.instance.setTransport(
      bpm: _bpm,
      timeSigNum: _timeSigNumerator,
      timeSigDen: _timeSigDenominator,
      isPlaying: _isPlaying,
      positionInBeats: _positionInBeats,
      positionInSamples: _positionInSamples,
    );
    // On Android, VstHostService.setTransport is a no-op — push transport
    // state directly to the audio looper via AudioInputFFI.
    if (!kIsWeb && Platform.isAndroid) {
      AudioInputFFI().alooperSetTransport(
          _bpm, _timeSigNumerator, _isPlaying, _positionInBeats);
    }
  }

  void _startTicker() {
    _positionInBeats = 0.0;
    _positionInSamples = 0;
    _clock
      ..reset()
      ..start();
    _lastBeatMicros = 0;
    _lastTickMicros = 0;
    _maxTickGapMicros = 0;
    // Always start on beat 1 (downbeat): fire immediately so the LED pulses
    // and the metronome click sounds the instant play is pressed.
    beatCount.value = 1;
    onBeat?.call(true);
    onBeatAudioLooper?.call(true);
    // Advance past beat-1 so the next tick crossing (b=2) is beat 2, not a
    // second downbeat.
    _positionInBeats = 1.0;
    _ticker = Timer.periodic(const Duration(milliseconds: 10), _tick);
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
    _clock.stop();
  }

  /// One step of the clock: moves the position by the time elapsed since
  /// the previous tick, lets the generators play what is due, then fires
  /// the callbacks of every beat crossed.
  void _tick(Timer _) {
    if (!_isPlaying) return;
    final nowMicros = _clock.elapsedMicroseconds;
    final elapsedMicros = nowMicros - _lastTickMicros;
    _maxTickGapMicros = max(_maxTickGapMicros, elapsedMicros);
    _lastTickMicros = nowMicros;
    if (elapsedMicros <= 0) return;

    final elapsedSeconds = elapsedMicros / 1e6;
    final prevBeat = _positionInBeats;
    _positionInBeats += elapsedSeconds * _bpm / 60.0;
    _positionInSamples += (elapsedSeconds * _kSampleRate).round();

    // The generators first: a listener may stop the transport (the drum
    // generator does at the end of the song), and then no beat follows.
    for (final listener in List.of(_tickListeners)) {
      listener();
      if (!_isPlaying) return;
    }

    final prevFloor = prevBeat.floor();
    final currFloor = _positionInBeats.floor();
    for (int b = prevFloor + 1; b <= currFloor; b++) {
      // Beat 1 fired at Play and the position then starts at 1.0, so the
      // first beat crossed here is b = 2; a bar starts when (b-1) is a
      // multiple of the numerator.
      final isDownbeat = (b - 1) % _timeSigNumerator == 0;
      beatCount.value++;
      _logBeat(b, isDownbeat, nowMicros);
      onBeat?.call(isDownbeat);
      onBeatAudioLooper?.call(isDownbeat);
    }

    _syncToHost();
  }

  /// When [kLogTransportTiming] is on, prints one line per beat with its
  /// timing, to tell a steady clock
  /// from a busy Dart thread:
  /// - `t`: milliseconds since Play;
  /// - `late`: how far behind its ideal time the beat fired (beat 1 fires
  ///   at Play, beat b ideally (b - 1) beats later at the current tempo);
  /// - `gap`: milliseconds since the previous beat (one beat = 60000 / BPM);
  /// - `maxTick`: the longest wait between two 10 ms ticks since then.
  void _logBeat(int b, bool isDownbeat, int nowMicros) {
    if (!kLogTransportTiming) {
      _maxTickGapMicros = 0;
      return;
    }
    final idealMicros = ((b - 1) * 60e6 / _bpm).round();
    String ms(int micros) => (micros / 1000).toStringAsFixed(1);
    debugPrint('[TRANSPORT] beat $b (pos=${_positionInBeats.toStringAsFixed(2)}) '
        't=${ms(nowMicros)}ms late=${ms(nowMicros - idealMicros)}ms '
        'gap=${ms(nowMicros - _lastBeatMicros)}ms '
        'maxTick=${ms(_maxTickGapMicros)}ms'
        '${isDownbeat ? " * BAR" : ""}');
    _lastBeatMicros = nowMicros;
    _maxTickGapMicros = 0;
  }

  double get bpm => _bpm;
  set bpm(double value) {
    if (value < 20.0) value = 20.0;
    if (value > 300.0) value = 300.0;
    if (_bpm != value) {
      _bpm = value;
      _syncToHost();
      notifyListeners();
    }
  }

  int get timeSigNumerator => _timeSigNumerator;
  set timeSigNumerator(int value) {
    if (_timeSigNumerator != value) {
      _timeSigNumerator = value;
      _syncToHost();
      notifyListeners();
    }
  }

  int get timeSigDenominator => _timeSigDenominator;
  set timeSigDenominator(int value) {
    if (_timeSigDenominator != value) {
      _timeSigDenominator = value;
      _syncToHost();
      notifyListeners();
    }
  }

  bool get isPlaying => _isPlaying;
  bool get isRecording => _isRecording;
  double get positionInBeats => _positionInBeats;
  int get positionInSamples => _positionInSamples;
  double get swing => _swing;
  set swing(double value) {
    if (_swing != value) {
      _swing = value;
      notifyListeners();
    }
  }

  bool get metronomeEnabled => _metronomeEnabled;
  set metronomeEnabled(bool value) {
    if (_metronomeEnabled != value) {
      _metronomeEnabled = value;
      notifyListeners();
    }
  }

  // Playback Control
  void play() {
    if (!_isPlaying) {
      _isPlaying = true;
      beatCount.value = 0;
      _startTicker();
      _syncToHost();
      notifyListeners();
    }
  }

  void stop() {
    if (_isPlaying) {
      _isPlaying = false;
      _stopTicker();
      _syncToHost();
      notifyListeners();
    }
  }

  void reset() {
    _stopTicker();
    _positionInBeats = 0.0;
    _positionInSamples = 0;
    beatCount.value = 0;
    if (_isPlaying) _startTicker();
    _syncToHost();
    notifyListeners();
  }

  @override
  void dispose() {
    _stopTicker();
    beatCount.dispose();
    super.dispose();
  }

  /// Snapshot the current transport state as a [GFTransportContext].
  ///
  /// Used by MIDI FX processing to pass BPM and playback state to nodes
  /// that perform beat-quantised transforms (e.g. arpeggiator).
  GFTransportContext toGFTransportContext() => GFTransportContext(
        bpm: _bpm,
        timeSigNumerator: _timeSigNumerator,
        timeSigDenominator: _timeSigDenominator,
        isPlaying: _isPlaying,
        isRecording: _isRecording,
        positionInBeats: _positionInBeats,
      );

  // Tap Tempo logic
  final List<DateTime> _tapTimestamps = [];

  void tapTempo() {
    final now = DateTime.now();

    if (_tapTimestamps.isNotEmpty && now.difference(_tapTimestamps.last).inSeconds > 2) {
      _tapTimestamps.clear();
    }

    _tapTimestamps.add(now);

    if (_tapTimestamps.length > 4) {
      _tapTimestamps.removeAt(0);
    }

    if (_tapTimestamps.length >= 2) {
      int totalMs = 0;
      for (int i = 1; i < _tapTimestamps.length; i++) {
        totalMs += _tapTimestamps[i].difference(_tapTimestamps[i - 1]).inMilliseconds;
      }

      final double avgMs = totalMs / (_tapTimestamps.length - 1);

      if (avgMs > 0) {
        bpm = (60000.0 / avgMs).roundToDouble();
      }
    }
  }
}
