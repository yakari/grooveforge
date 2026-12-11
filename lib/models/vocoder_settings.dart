/// The Vocoder module's settings, as each slot stores them.
///
/// Each Vocoder in the rack has its own native engine now, so its settings
/// live in its slot ([GFpaPluginInstance.state]) and are saved with the
/// project, rather than in app-wide notifiers shared by every Vocoder.
library;

/// The Vocoder's plugin id.
const kVocoderPluginId = 'com.grooveforge.vocoder';

/// Mode: 0 Saw, 1 Square, 2 Choral, 3 Harmony (the voice itself, moved onto
/// the keys held).
const kVocoderMode = 'waveform';

/// Breath, 0..1: how much of the voice's hiss is added to the synth.
const kVocoderBreath = 'noiseMix';

/// Response, 0..1: how fast the synth follows the voice.
const kVocoderResponse = 'envRelease';

/// Sharpness, 0..1: how narrow the bands are (more robotic when sharp).
const kVocoderSharpness = 'bandwidth';

/// Gate, 0..0.1 amplitude: quieter voice is treated as silence.
const kVocoderGate = 'gateThreshold';

/// Sensitivity, 0..20: the gain applied to the voice.
const kVocoderSensitivity = 'inputGain';

/// The index of the Harmony mode, which uses neither the synth nor the bands.
const kVocoderHarmonyMode = 3;

/// The value each setting starts at, and falls back to when a saved project
/// does not have it.
const Map<String, num> kVocoderDefaults = {
  kVocoderMode: 0,
  kVocoderBreath: 0.05,
  kVocoderResponse: 0.02,
  kVocoderSharpness: 0.2,
  kVocoderGate: 0.01,
  kVocoderSensitivity: 1.0,
};

/// [key]'s value in a Vocoder slot's [state], or its default.
double vocoderSetting(Map<String, dynamic> state, String key) =>
    ((state[key] as num?) ?? kVocoderDefaults[key] ?? 0).toDouble();
