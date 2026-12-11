import 'package:flutter/material.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';

import '../../models/audio_looper_plugin_instance.dart';
import '../../models/bass_generator_plugin_instance.dart';
import '../../models/drum_generator_plugin_instance.dart';
import '../../models/gfpa_plugin_instance.dart';
import '../../models/grooveforge_keyboard_plugin.dart';
import '../../models/live_input_source_plugin_instance.dart';
import '../../models/looper_plugin_instance.dart';
import '../../models/plugin_instance.dart';
import '../../models/vst3_plugin_instance.dart';
import '../../models/vocoder_settings.dart' show kVocoderPluginId;

/// The kind of module a rack slot holds, shown as the colour of its header
/// band and of the stripe down its left edge, so a player scrolling the
/// rack sees where one module ends and what the next one is.
enum RackSlotFamily {
  /// Makes sound from notes or from a microphone: keyboards, Riff,
  /// Theremin, Stylophone, Live Input, VST3 instruments.
  instrument(Color(0xFF9B7BFF)),

  /// Changes a sound: Reverb, Amp, Vocoder, Harmonizer, VST3 effects…
  audioEffect(Color(0xFF2DD4BF)),

  /// Changes notes before they reach an instrument: Arpeggiator, Chord
  /// Expand, Gate…
  midiFx(Color(0xFFFF7A45)),

  /// Plays by itself or records what is played: drums, bass, loopers.
  rhythm(Color(0xFF4ADE80)),

  /// Decides which notes fit: Jam and Xen.
  scale(Color(0xFFFACC15));

  const RackSlotFamily(this.color);

  /// The family's colour, for the header band and the edge stripe.
  final Color color;
}

/// Plugin ids of the scale tools, which the plugin API files as MIDI FX.
const _kScaleToolIds = {'com.grooveforge.jammode', 'com.grooveforge.xen'};

/// The family of the module in [p], for its header colour.
RackSlotFamily rackSlotFamilyFor(PluginInstance p) {
  if (p is DrumGeneratorPluginInstance ||
      p is BassGeneratorPluginInstance ||
      p is LooperPluginInstance ||
      p is AudioLooperPluginInstance) {
    return RackSlotFamily.rhythm;
  }
  if (p is GrooveForgeKeyboardPlugin || p is LiveInputSourcePluginInstance) {
    return RackSlotFamily.instrument;
  }
  if (p is Vst3PluginInstance) {
    return p.pluginType == Vst3PluginType.instrument
        ? RackSlotFamily.instrument
        : RackSlotFamily.audioEffect;
  }
  if (p is GFpaPluginInstance) return _gfpaFamily(p.pluginId);
  return RackSlotFamily.instrument;
}

/// The family of a GFPA module, from its plugin type; the scale tools and
/// the Vocoder (an effect played by cables, with no registered plugin
/// class) are named by id.
RackSlotFamily _gfpaFamily(String pluginId) {
  if (_kScaleToolIds.contains(pluginId)) return RackSlotFamily.scale;
  if (pluginId == kVocoderPluginId) return RackSlotFamily.audioEffect;
  return switch (GFPluginRegistry.instance.findById(pluginId)?.type) {
    GFPluginType.effect => RackSlotFamily.audioEffect,
    GFPluginType.midiFx => RackSlotFamily.midiFx,
    _ => RackSlotFamily.instrument,
  };
}
