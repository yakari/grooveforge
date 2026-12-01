import '../constants/soundfont_sentinels.dart';
import 'audio_looper_plugin_instance.dart';
import 'bass_generator_plugin_instance.dart';
import 'drum_generator_plugin_instance.dart';
import 'grooveforge_keyboard_plugin.dart';
import 'gfpa_plugin_instance.dart';
import 'keyboard_display_config.dart';
import 'live_input_source_plugin_instance.dart';
import 'looper_plugin_instance.dart';
import 'vst3_plugin_instance.dart';

/// Abstract base for every slot that can live in the GrooveForge rack.
///
/// Concrete subtypes:
///   - [GrooveForgeKeyboardPlugin] — built-in keyboard (FluidSynth and/or MIDI-only)
///   - [Vst3PluginInstance]        — external VST3 plugin (desktop only)
///   - [GFpaPluginInstance]        — GFPA plugin (all platforms, Phase 3+)
///   - [LooperPluginInstance]      — multi-track MIDI looper rack slot
abstract class PluginInstance {
  String get id;

  /// MIDI channel (1–16) for instrument slots.
  /// 0 = no MIDI channel for [GFpaPluginInstance] effect / MIDI FX slots.
  int get midiChannel;
  set midiChannel(int v);

  /// The module type's own name ("GrooveForge Keyboard", "Riff"...).
  /// What the user sees is [PluginInstanceName.shownName], which prefers
  /// [customName].
  String get displayName;

  /// The name the user gave this module, or null to show [displayName].
  /// Saved with the project by the rack (see `RackState.toJson`), not by
  /// each module's own `toJson`.
  String? get customName;
  set customName(String? name);

  /// Serialise this instance to a JSON-compatible map (for .gf project files).
  Map<String, dynamic> toJson();

  /// Reconstruct a [PluginInstance] from its serialised representation.
  static PluginInstance fromJson(Map<String, dynamic> json) {
    final type = json['type'] as String?;
    switch (type) {
      case 'grooveforge_keyboard':
        return GrooveForgeKeyboardPlugin.fromJson(json);
      case 'vst3':
        return Vst3PluginInstance.fromJson(json);
      case 'gfpa':
        return GFpaPluginInstance.fromJson(json);
      case 'virtual_piano':
        return _keyboardPluginMigratedFromVirtualPiano(json);
      case 'looper':
        return LooperPluginInstance.fromJson(json);
      case 'drum_generator':
        return DrumGeneratorPluginInstance.fromJson(json);
      case 'bass_generator':
        return BassGeneratorPluginInstance.fromJson(json);
      case 'audio_looper':
        return AudioLooperPluginInstance.fromJson(json);
      case 'live_input_source':
        return LiveInputSourcePluginInstance.fromJson(json);
      default:
        throw ArgumentError('Unknown plugin type: $type');
    }
  }
}

/// Legacy `.gf` files stored [VirtualPianoPlugin] as `type: virtual_piano`.
/// That slot type is removed: the same behaviour is a [GrooveForgeKeyboardPlugin]
/// with [kMidiControllerOnlySoundfont].
GrooveForgeKeyboardPlugin _keyboardPluginMigratedFromVirtualPiano(
  Map<String, dynamic> json,
) {
  final cfgJson = json['keyboardConfig'] as Map<String, dynamic>?;
  return GrooveForgeKeyboardPlugin(
    id: json['id'] as String,
    midiChannel: (json['midiChannel'] as num?)?.toInt() ?? 1,
    soundfontPath: kMidiControllerOnlySoundfont,
    keyboardConfig:
        cfgJson != null ? KeyboardDisplayConfig.fromJson(cfgJson) : null,
  );
}

/// The name a module goes by on screen.
extension PluginInstanceName on PluginInstance {
  /// The user's name for the module when they gave one, its type's name
  /// otherwise. Screens that can translate the type's name use
  /// `gfpaSlotHeaderName` instead, which gives the same precedence.
  String get shownName {
    final custom = customName;
    return (custom != null && custom.isNotEmpty) ? custom : displayName;
  }
}
