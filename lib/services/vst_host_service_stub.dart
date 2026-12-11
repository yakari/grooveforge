import 'dart:typed_data';

import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';

import '../models/plugin_instance.dart';
import '../models/vst3_plugin_instance.dart';
import 'audio_graph.dart';

// Re-export so callers always get Vst3PluginType from the same import.
export '../models/vst3_plugin_instance.dart' show Vst3PluginType;

/// Stub VstHostService for mobile and web platforms where VST3 hosting
/// is not supported. All methods are no-ops or throw immediately.
class VstHostService {
  static final VstHostService instance = VstHostService._();
  VstHostService._();

  bool get isSupported => false;

  /// Stub: always null on unsupported platforms.
  dynamic get host => null;

  /// Stub: no-op — audio looper engine reference not needed on web.
  set audioLooperEngine(dynamic _) {}

  Future<void> initialize() async {}

  Future<Vst3PluginInstance?> loadPlugin(
    String path,
    String slotId, {
    Vst3PluginType pluginType = Vst3PluginType.instrument,
  }) async => null;

  void unloadPlugin(String slotId) {}

  void noteOn(String slotId, int channel, int note, double velocity) {}

  void noteOff(String slotId, int channel, int note) {}

  void pitchBend(String slotId, int channel, int value14) {}

  void controlChange(String slotId, int channel, int cc, int value) {}

  void channelPressure(String slotId, int channel, int value) {}

  /// No plugin editor without the native host.
  bool get supportsPluginEditor => false;

  void setTransport({
    required double bpm,
    required int timeSigNum,
    required int timeSigDen,
    required bool isPlaying,
    required double positionInBeats,
    required int positionInSamples,
  }) {}

  bool setParameter(String slotId, int paramId, double normalized) => false;

  double getParameter(String slotId, int paramId) => 0.0;

  List<VstParamInfo> getParameters(String slotId) => [];

  Map<int, String> getUnitNames(String slotId) => {};

  Future<List<String>> scanPluginPaths(List<String> searchPaths) async => [];

  static List<String> get defaultSearchPaths => [];

  void startAudio() {}
  void stopAudio() {}

  bool openEditor(String slotId, {String title = 'Plugin Editor'}) => false;
  void closeEditor(String slotId) {}
  bool isEditorOpen(String slotId) => false;

  void syncAudioRouting(
    AudioGraph graph,
    List<PluginInstance> allPlugins, {
    Map<String, int> keyboardSfIds = const {},
  }) {}

  /// Stub: native GFPA DSP is not supported on this platform. Returns true
  /// so a user `.gfpd` is not singled out as silent where every effect is.
  bool registerGfpaDsp(
    String slotId,
    String pluginId, {
    GFPluginDescriptor? descriptor,
  }) =>
      true;

  /// Stub: no-op.
  void unregisterGfpaDsp(String slotId) {}

  /// Stub: no-op.
  void setGfpaDspParam(String slotId, String paramId, double physicalValue) {}

  /// Stub: no-op.
  void setGfpaDspBypass(String slotId, bool bypassed) {}

  /// Stub: native DSP publishes nothing on this platform.
  double? getGfpaDspReadout(String slotId, String readoutId) => null;

  /// Not supported on web — the Amp's DSP is native only.
  bool loadGfpaDspIr(String slotId, Float32List samples, double sampleRate) =>
      false;

  /// Not supported on web — nothing is ever loaded.
  bool clearGfpaDspIr(String slotId) => false;

  /// Not supported on web — Riff is native only.
  int riffLoadNoiseBank(String sf2Path) => 0;

  /// Not supported on web — Riff is native only.
  int riffLoadClassicalBank(String sf2Path) => 0;

  /// No Vocoder on this platform.
  void vocoderNoteOn(String slotId, int note, int velocity) {}

  /// No Vocoder on this platform.
  void vocoderNoteOff(String slotId, int note) {}

  /// No Vocoder on this platform.
  void vocoderAllNotesOff(String slotId) {}

  /// No Vocoder on this platform.
  void vocoderPitchBend(String slotId, int raw) {}

  /// No Vocoder on this platform.
  void vocoderControlChange(String slotId, int cc, int value) {}

  /// No Vocoder on this platform.
  void vocoderSetTuning(String slotId, Float64List? centsOffsets) {}

  /// No Vocoder on this platform.
  void vocoderSetMicDirect(String slotId, bool direct) {}

  /// No Vocoder on this platform: silent meters.
  (double, double) vocoderTakePeaks(String slotId) => (0.0, 0.0);

  /// Not supported on web — Riff is native only.
  void riffNoteOn(String slotId, int note, int velocity) {}

  /// Not supported on web — Riff is native only.
  void riffNoteOff(String slotId, int note) {}

  /// Not supported on web — Riff is native only.
  void riffPitchBend(String slotId, double bend) {}

  /// Not supported on web — Riff is native only.
  void riffControlChange(String slotId, int cc, int value) {}

  /// Not supported on web — Riff is native only.
  void riffSetTuning(String slotId, Float64List? centsOffsets) {}

  /// Stub: no-op on web — audio looper WAV import not supported.
  Future<void> importAudioLooperWavs(String gfPath, Map<String, dynamic> clips) async {}

  /// Stub: no-op on web — audio looper WAV export not supported.
  Future<void> exportAudioLooperWavs(String gfPath, Map<String, dynamic> clips) async {}

  /// Stub: no rack audio device on web, so nothing is routed through it.
  bool get isMonitorRouted => false;

  /// Stub: no rack output to tap.
  void setRackTap(int tapFnAddr) {}

  void dispose() {}
}

/// Describes a single VST3 parameter (ID, display name, unit string, group).
class VstParamInfo {
  final int id;
  final String title;
  final String units;
  final int unitId;

  const VstParamInfo({
    required this.id,
    required this.title,
    required this.units,
    this.unitId = -1,
  });
}
