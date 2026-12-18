import 'package:flutter/material.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';

import '../../constants/soundfont_sentinels.dart';
import '../../models/bass_generator_plugin_instance.dart';
import '../../models/drum_generator_plugin_instance.dart';
import '../../models/gfpa_plugin_instance.dart';
import '../../models/grooveforge_keyboard_plugin.dart';
import '../../models/live_input_source_plugin_instance.dart';
import '../../models/looper_plugin_instance.dart';
import '../../models/plugin_instance.dart';
import '../../models/vst3_plugin_instance.dart';

/// The icon a module shows in its header, also used by its row in the
/// collapsed rack while modules are being reordered and on its back panel
/// in the patch view.
IconData rackSlotIconFor(PluginInstance p) {
  if (p is DrumGeneratorPluginInstance) return Icons.album;
  if (p is BassGeneratorPluginInstance) return Icons.queue_music;
  if (p is GrooveForgeKeyboardPlugin) {
    return p.soundfontPath == kMidiControllerOnlySoundfont
        ? Icons.piano_outlined
        : Icons.piano;
  }
  if (p is LooperPluginInstance) return Icons.loop;
  if (p is LiveInputSourcePluginInstance) return Icons.mic;
  if (p is Vst3PluginInstance) {
    // Effect and analyzer plugins use a wand icon to distinguish them from
    // instrument slots (generic extension icon).
    switch (p.pluginType) {
      case Vst3PluginType.effect:
      case Vst3PluginType.analyzer:
        return Icons.auto_fix_high;
      case Vst3PluginType.instrument:
        return Icons.extension;
    }
  }
  if (p is GFpaPluginInstance) {
    switch (p.pluginId) {
      case 'com.grooveforge.keyboard': return Icons.piano;
      case 'com.grooveforge.vocoder': return Icons.mic;
      case 'com.grooveforge.jammode': return Icons.link;
      case 'com.grooveforge.xen': return Icons.travel_explore;
      case 'com.grooveforge.stylophone': return Icons.linear_scale;
      case 'com.grooveforge.theremin': return Icons.sensors;
      case 'com.grooveforge.reverb': return Icons.blur_on;
      case 'com.grooveforge.delay': return Icons.repeat;
      case 'com.grooveforge.wah': return Icons.graphic_eq;
      case 'com.grooveforge.eq': return Icons.equalizer;
      case 'com.grooveforge.compressor': return Icons.compress;
      case 'com.grooveforge.chorus': return Icons.waves;
      case 'com.grooveforge.autotune': return Icons.record_voice_over;
      case 'com.grooveforge.amp': return Icons.speaker;
      case kRiffPluginId: return Icons.electric_bolt;
      case kChipPluginId: return Icons.videogame_asset;
    }
    // Generic icon for any other descriptor-backed plugin.
    if (GFPluginRegistry.instance.findById(p.pluginId) is GFDescriptorPlugin) {
      return Icons.tune;
    }
  }
  return Icons.extension;
}
