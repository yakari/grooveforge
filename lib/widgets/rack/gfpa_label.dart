import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../models/gfpa_plugin_instance.dart';
import '../../models/plugin_instance.dart';

/// Translated text for the panels of the plugins bundled as `.gfpd` files.
///
/// The plugin UI package draws a descriptor's panel but holds no
/// translations, so it asks the host for every text it draws through
/// `GFDescriptorPluginUI.labelResolver`. This file is that host side, and
/// also names bundled plugins in the rack slot header.
///
/// gen-l10n offers no lookup by string, so the table below maps each text's
/// stable address — plugin, [GFLabelKind] and key — to its ARB getter. The
/// table is generated from the bundled `.gfpd` files; a text missing from it
/// (a third-party plugin, a symbol such as `BPM` or `1/8T`) keeps the
/// descriptor's own text.

/// Id prefix reserved for the plugins that ship with the app. Third-party
/// `.gfpd` files cannot use it, so only bundled plugins reach the table.
const _bundledPrefix = 'com.grooveforge.';

/// The language part of [l10n]'s locale (`fr` for `fr_CA`), used to pick the
/// text of `.gfpd` names and labels written as language maps.
String gfpaLanguageCode(AppLocalizations l10n) =>
    l10n.localeName.split(RegExp('[_-]')).first;

/// Returns the translation of one text of the bundled plugin [pluginId], or
/// [fallback] when there is none.
///
/// [kind] and [key] follow [GFLabelKind]: the key is a parameter id, a
/// button action, a group label slug or `<parameter id>.<option index>`.
String gfpaLabel(
  AppLocalizations l10n,
  String pluginId,
  GFLabelKind kind,
  String key,
  String fallback,
) {
  // The panel layout's own texts belong to no plugin: every module using
  // the layout shows them, third-party ones included.
  if (kind == GFLabelKind.panel) return _panelText(l10n, key) ?? fallback;
  if (!pluginId.startsWith(_bundledPrefix)) return fallback;
  final short = pluginId.substring(_bundledPrefix.length);
  return _bundledLabel(l10n, '$short|${kind.name}|$key') ?? fallback;
}

/// The resolver to hand to `GFDescriptorPluginUI.labelResolver` for a slot
/// running [pluginId].
GFLabelResolver gfpaLabelResolver(AppLocalizations l10n, String pluginId) =>
    (kind, key, fallback) => gfpaLabel(l10n, pluginId, kind, key, fallback);

/// The name a module goes by on screen: the name the user gave it, if any,
/// else its type's name ([gfpaDefaultSlotName]).
String gfpaSlotHeaderName(AppLocalizations l10n, PluginInstance plugin) {
  final custom = plugin.customName;
  if (custom != null && custom.isNotEmpty) return custom;
  return gfpaDefaultSlotName(l10n, plugin);
}

/// A module type's own name: translated for a descriptor plugin, the slot's
/// [PluginInstance.displayName] for everything else. Shown as the hint when
/// the user renames a module, and brought back when they clear the name.
String gfpaDefaultSlotName(AppLocalizations l10n, PluginInstance plugin) {
  if (plugin is! GFpaPluginInstance) return plugin.displayName;
  final registered = GFPluginRegistry.instance.findById(plugin.pluginId);
  if (registered is! GFAbstractDescriptorPlugin) return plugin.displayName;

  // A third-party name written as a language map resolves here; a bundled
  // plugin's name then goes through the ARB table.
  final descriptor = registered.descriptor;
  final ownName = descriptor.nameIn(gfpaLanguageCode(l10n));
  return gfpaLabel(l10n, descriptor.id, GFLabelKind.pluginName, '', ownName);
}

/// The ARB text addressed by `<plugin>|<kind>|<key>`, or null when the
/// bundled plugins have no such text.
///
/// Generated from `assets/plugins/*.gfpd`. Language-neutral texts (`BPM`,
/// `LFO`, note names, chord symbols, note divisions, amp model and cabinet
/// names) are left out on purpose and keep the descriptor's text.
/// The panel layout's own text [key] (see [GFLabelKind.panel]), or null for
/// a key this app does not know.
String? _panelText(AppLocalizations l10n, String key) => switch (key) {
      'fine_tuning' => l10n.gfpaPanelFineTuning,
      _ => null,
    };

String? _bundledLabel(AppLocalizations l10n, String address) {
  return switch (address) {
      'amp|pluginName|' => l10n.rackAddAmp,
      'amp|group|drive' => l10n.gfpaAmpDrive,
      'amp|group|amp' => l10n.gfpaAmpAmp,
      'amp|group|cab' => l10n.gfpaAmpCab,
      'amp|block|amp.1' => l10n.gfpaAmpPreamp,
      'amp|block|amp.2' => l10n.gfpaLabelOutput,
      'amp|caption|cab.0.0' => l10n.gfpaAmpCaptionCab,
      'amp|control|drive_on' => l10n.gfpaAmpDrive,
      'amp|control|drive_mode' => l10n.gfpaLabelType,
      'amp|option|drive_mode.0' => l10n.gfpaAmpOverdrive,
      'amp|option|drive_mode.1' => l10n.vst3EffectTypeDistortion,
      'amp|control|drive' => l10n.gfpaAmpDrive,
      'amp|control|drive_tone' => l10n.gfpaLabelTone,
      'amp|control|amp_on' => l10n.gfpaAmpAmp,
      'amp|control|amp_model' => l10n.gfpaAmpModel,
      'amp|control|gain' => l10n.gfpaAmpGain,
      'amp|control|bass' => l10n.gfpaAmpBass,
      'amp|control|middle' => l10n.gfpaAmpMiddle,
      'amp|control|treble' => l10n.gfpaAmpTreble,
      'amp|control|cab_on' => l10n.gfpaAmpCab,
      'amp|control|cab_type' => l10n.gfpaAmpSpeakers,
      'amp|control|level' => l10n.gfpaLabelLevel,
      'arpeggiator|pluginName|' => l10n.rackAddArpeggiator,
      'arpeggiator|group|pattern' => l10n.gfpaArpeggiatorPattern,
      'arpeggiator|group|rhythm' => l10n.gfpaArpeggiatorRhythm,
      'arpeggiator|group|gate' => l10n.gfpaArpeggiatorGate,
      'arpeggiator|group|range' => l10n.gfpaArpeggiatorRange,
      'arpeggiator|control|pattern' => l10n.gfpaArpeggiatorPattern,
      'arpeggiator|option|pattern.0' => l10n.gfpaArpeggiatorUp,
      'arpeggiator|option|pattern.1' => l10n.gfpaArpeggiatorDown,
      'arpeggiator|option|pattern.2' => l10n.gfpaArpeggiatorUpDown,
      'arpeggiator|option|pattern.3' => l10n.gfpaArpeggiatorDnUp,
      'arpeggiator|option|pattern.4' => l10n.gfpaArpeggiatorPlayed,
      'arpeggiator|option|pattern.5' => l10n.drumGeneratorFillRandom,
      'arpeggiator|control|division' => l10n.gfpaArpeggiatorDivision,
      'arpeggiator|control|gate' => l10n.gfpaArpeggiatorGate,
      'arpeggiator|control|octaves' => l10n.gfpaArpeggiatorOctaves,
      'arpeggiator|group|arpeggiator' => l10n.rackAddArpeggiator,
      'arpeggiator|caption|arpeggiator.1.0' => l10n.gfpaArpeggiatorCaptionGate,
      'audio_harmonizer|pluginName|' => l10n.rackAddAudioHarmonizer,
      'audio_harmonizer|group|setup' => l10n.gfpaLabelSetup,
      'audio_harmonizer|control|voice_count' => l10n.harmonizerVoiceCount,
      'audio_harmonizer|control|dry_wet' => l10n.gfpaAudioHarmonizerDryWet,
      'audio_harmonizer|control|scale_lock' => l10n.gfpaLabelScaleLock,
      'audio_harmonizer|control|voice1_mix' => l10n.gfpaLabelLevel,
      'audio_harmonizer|control|voice2_mix' => l10n.gfpaLabelLevel,
      'audio_harmonizer|control|voice3_mix' => l10n.gfpaLabelLevel,
      'audio_harmonizer|control|voice4_mix' => l10n.gfpaLabelLevel,
      'audio_harmonizer|group|voices' => l10n.gfpaLabelVoices,
      'audio_harmonizer|group|following' => l10n.gfpaHarmonizerFollowing,
      'audio_harmonizer|caption|scale_lock' =>
        l10n.gfpaAudioHarmonizerCaptionScaleLock,
      'audio_harmonizer|control|single_note_mute' =>
        l10n.harmonizerSingleNoteMute,
      'audio_harmonizer|caption|single_note_mute' =>
        l10n.harmonizerSingleNoteMuteCaption,
      'autotune|pluginName|' => l10n.rackAddAutotune,
      'autotune|group|notes' => l10n.gfpaAutotuneNotes,
      'autotune|group|tune' => l10n.gfpaAutotuneTune,
      'autotune|group|voice' => l10n.gfpaAutotuneVoice,
      'autotune|control|key' => l10n.gfpaAutotuneKey,
      'autotune|control|scale' => l10n.gfpaLabelScale,
      'autotune|option|scale.0' => l10n.gfpaAutotuneChromatic,
      'autotune|option|scale.1' => l10n.gfpaAutotuneMajor,
      'autotune|option|scale.2' => l10n.gfpaAutotuneMinor,
      'autotune|option|scale.3' => l10n.gfpaAutotuneHarmonicMinor,
      'autotune|option|scale.4' => l10n.gfpaAutotuneMajorPenta,
      'autotune|option|scale.5' => l10n.gfpaAutotuneMinorPenta,
      'autotune|option|scale.6' => l10n.gfpaAutotuneBlues,
      'autotune|control|strength' => l10n.gfpaAutotuneStrength,
      'autotune|control|retune' => l10n.gfpaAutotuneRetune,
      'autotune|control|humanize' => l10n.gfpaAutotuneHumanize,
      'autotune|control|mix' => l10n.gfpaLabelMix,
      'autotune|control|transpose' => l10n.gfpaAutotuneTranspose,
      'autotune|caption|tune.0.0' => l10n.gfpaAutotuneCaptionTune,
      'autotune|zeroLabel|humanize' => l10n.gfpaRiffOff,
      'autotune|zeroLabel|flex_tune' => l10n.gfpaRiffOff,
      'chord|pluginName|' => l10n.rackAddChordExpand,
      'chord|group|chord' => l10n.gfpaChordChord,
      'chord|group|voicing' => l10n.gfpaChordVoicing,
      'chord|group|scale' => l10n.gfpaLabelScale,
      'chord|control|chord_type' => l10n.gfpaChordChordType,
      'chord|control|spread' => l10n.gfpaChordSpread,
      'chord|option|spread.0' => l10n.gfpaChordClose,
      'chord|option|spread.1' => l10n.gfpaChordOpen,
      'chord|option|spread.2' => l10n.gfpaChordWide,
      'chord|control|snap_to_scale' => l10n.gfpaLabelScaleLock,
      'chord|group|chord_expand' => l10n.rackAddChordExpand,
      'chord|caption|chord_expand.0.0' => l10n.gfpaChordCaptionClose,
      'chord|caption|chord_expand.0.1' => l10n.gfpaChordCaptionOpen,
      'chord|caption|chord_expand.0.2' => l10n.gfpaChordCaptionWide,
      'chord|caption|snap_to_scale' => l10n.gfpaChordCaptionScaleLock,
      'chorus|pluginName|' => l10n.rackAddChorus,
      'chorus|group|chorus' => l10n.rackAddChorus,
      'chorus|block|chorus.1' => l10n.gfpaLabelDelay,
      'chorus|block|chorus.2' => l10n.gfpaLabelOutput,
      'chorus|caption|chorus.1.0' => l10n.gfpaChorusCaption,
      'chorus|control|bpm_sync' => l10n.ccParamBpmSync,
      'chorus|control|beat_div' => l10n.ccParamDivision,
      'chorus|control|feedback' => l10n.gfpaLabelFeedback,
      'chorus|parameter|rate' => l10n.gfpaLabelRate,
      'chorus|parameter|depth' => l10n.gfpaLabelDepth,
      'chorus|option|beat_div.0' => l10n.drumGeneratorIntroCountIn2,
      'chorus|option|beat_div.1' => l10n.drumGeneratorIntroCountIn1,
      'chorus|parameter|delay' => l10n.gfpaLabelDelay,
      'chorus|parameter|mix' => l10n.gfpaLabelMix,
      'compressor|pluginName|' => l10n.rackAddCompressor,
      'compressor|group|compressor' => l10n.rackAddCompressor,
      'compressor|block|compressor.0' => l10n.gfpaCompressorCompression,
      'compressor|block|compressor.1' => l10n.gfpaCompressorEnvelope,
      'compressor|block|compressor.2' => l10n.gfpaLabelOutput,
      'compressor|parameter|threshold' => l10n.gfpaCompressorThresh,
      'compressor|parameter|ratio' => l10n.gfpaCompressorRatio,
      'compressor|parameter|attack' => l10n.gfpaLabelAttack,
      'compressor|parameter|release' => l10n.gfpaCompressorRelease,
      'compressor|parameter|makeup' => l10n.gfpaCompressorMakeup,
      'delay|pluginName|' => l10n.rackAddDelay,
      'delay|group|delay' => l10n.rackAddDelay,
      'delay|block|delay.0' => l10n.gfpaDelayTime,
      'delay|block|delay.1' => l10n.gfpaLabelOutput,
      'delay|control|bpm_sync' => l10n.ccParamBpmSync,
      'delay|control|beat_div' => l10n.ccParamDivision,
      'delay|parameter|time' => l10n.gfpaDelayTime,
      'delay|option|beat_div.0' => l10n.drumGeneratorIntroCountIn2,
      'delay|option|beat_div.1' => l10n.drumGeneratorIntroCountIn1,
      'delay|parameter|feedback' => l10n.gfpaLabelFeedback,
      'delay|parameter|mix' => l10n.gfpaLabelMix,
      'eq|pluginName|' => l10n.rackAddEq,
      'eq|group|gains' => l10n.gfpaEqGains,
      'eq|group|frequencies' => l10n.gfpaEqFrequencies,
      'eq|block|frequencies.1' => l10n.gfpaEqWidthQ,
      'eq|caption|frequencies.1.0' => l10n.gfpaEqCaptionQ,
      'eq|control|low_gain' => l10n.gfpaEqLow,
      'eq|control|lmid_gain' => l10n.gfpaEqLowMid,
      'eq|control|hmid_gain' => l10n.gfpaEqHighMid,
      'eq|control|high_gain' => l10n.gfpaEqHigh,
      'eq|control|low_freq' => l10n.gfpaEqLow,
      'eq|control|lmid_freq' => l10n.gfpaEqLowMid,
      'eq|control|hmid_freq' => l10n.gfpaEqHighMid,
      'eq|control|high_freq' => l10n.gfpaEqHigh,
      'eq|control|lmid_q' => l10n.gfpaEqLowMid,
      'eq|control|hmid_q' => l10n.gfpaEqHighMid,
      'eq|parameter|low_freq' => l10n.gfpaEqLowHz,
      'eq|parameter|low_gain' => l10n.gfpaEqLowGain,
      'eq|parameter|lmid_freq' => l10n.gfpaEqLMHz,
      'eq|parameter|lmid_q' => l10n.gfpaEqLMQ,
      'eq|parameter|lmid_gain' => l10n.gfpaEqLM,
      'eq|parameter|hmid_freq' => l10n.gfpaEqHMHz,
      'eq|parameter|hmid_q' => l10n.gfpaEqHMQ,
      'eq|parameter|hmid_gain' => l10n.gfpaEqHM,
      'eq|parameter|high_freq' => l10n.gfpaEqHiHz,
      'eq|parameter|high_gain' => l10n.gfpaEqHighGain,
      'eq|control|reset' => l10n.gfpaEqFlat,
      'gate|pluginName|' => l10n.rackAddGate,
      'gate|group|velocity' => l10n.gfpaLabelVelocity,
      'gate|group|pitch' => l10n.gfpaGatePitch,
      'gate|control|min_velocity' => l10n.gfpaGateMinVel,
      'gate|control|max_velocity' => l10n.gfpaGateMaxVel,
      'gate|control|min_pitch' => l10n.gfpaGateMinNote,
      'gate|control|max_pitch' => l10n.gfpaGateMaxNote,
      'gate|group|gate' => l10n.rackAddGate,
      'gate|caption|gate.0.0' => l10n.gfpaGateCaption,
      'harmonizer|pluginName|' => l10n.rackAddHarmonizer,
      'harmonizer|group|setup' => l10n.gfpaLabelSetup,
      'harmonizer|control|voice_count' => l10n.harmonizerVoiceCount,
      'harmonizer|control|snap_to_scale' => l10n.gfpaLabelScaleLock,
      'harmonizer|group|harmonizer' => l10n.rackAddHarmonizer,
      'harmonizer|caption|snap_to_scale' => l10n.gfpaHarmonizerCaptionScaleLock,
      'microtone|pluginName|' => l10n.rackAddMicrotone,
      'microtone|group|cluster' => l10n.gfpaMicrotoneCluster,
      'microtone|group|output' => l10n.gfpaLabelOutput,
      'microtone|control|chord_window' => l10n.gfpaLabelDelay,
      'microtone|control|cluster_mode' => l10n.gfpaLabelMode,
      'microtone|option|cluster_mode.0' => l10n.gfpaMicrotoneOuterAvg,
      'microtone|option|cluster_mode.1' => l10n.gfpaMicrotoneMean,
      'microtone|control|bend_range' => l10n.gfpaMicrotoneBendRange,
      'microtone|control|velocity_mode' => l10n.gfpaLabelVelocity,
      'microtone|option|velocity_mode.0' => l10n.gfpaMicrotoneAverage,
      'microtone|option|velocity_mode.1' => l10n.gfpaMicrotoneLastNote,
      'microtone|group|microtone' => l10n.rackAddMicrotone,
      'microtone|block|microtone.0' => l10n.gfpaMicrotoneCluster,
      'microtone|block|microtone.1' => l10n.gfpaLabelOutput,
      'microtone|caption|microtone.0.0' => l10n.gfpaMicrotoneCaptionCluster,
      'microtone|caption|microtone.1.0' => l10n.gfpaMicrotoneCaptionBend,
      'reverb|pluginName|' => l10n.rackAddReverb,
      'reverb|group|reverb' => l10n.rackAddReverb,
      'reverb|block|reverb.0' => l10n.gfpaReverbRoom,
      'reverb|block|reverb.1' => l10n.gfpaLabelOutput,
      'reverb|parameter|room_size' => l10n.gfpaReverbRoomSize,
      'reverb|parameter|damping' => l10n.gfpaReverbDamp,
      'reverb|parameter|width' => l10n.gfpaReverbWidth,
      'reverb|parameter|mix' => l10n.gfpaLabelMix,
      'riff|pluginName|' => l10n.rackAddRiff,
      'riff|group|guitar' => l10n.gfpaRiffGuitar,
      'riff|group|play' => l10n.gfpaRiffPlay,
      'riff|group|hands' => l10n.gfpaRiffHands,
      'riff|block|guitar.1' => l10n.gfpaRiffPickups,
      'riff|block|guitar.2' => l10n.gfpaRiffBody,
      'riff|block|noises.0' => l10n.gfpaRiffVolumes,
      'riff|block|noises.1' => l10n.gfpaRiffSlidingHand,
      'riff|block|noises.2' => l10n.gfpaRiffSource,
      'riff|block|feedback.0' => l10n.gfpaRiffRinging,
      'riff|block|feedback.1' => l10n.gfpaRiffHowl,
      'riff|control|hd' => l10n.gfpaRiffStrings,
      'riff|option|hd.0' => l10n.gfpaRiffSimulated,
      'riff|option|hd.1' => l10n.gfpaRiffRecordedStrings,
      'riff|control|noise_samples' => l10n.gfpaRiffNoises,
      'riff|option|noise_samples.0' => l10n.gfpaRiffSynthesized,
      'riff|option|noise_samples.1' => l10n.gfpaRiffNoiseSamples,
      'riff|control|finger_slide' => l10n.gfpaRiffPosition,
      'riff|zeroLabel|ghost_velocity' => l10n.gfpaRiffOff,
      'riff|caption|guitar.0.0' => l10n.gfpaRiffCaptionStringsElectric,
      'riff|caption|guitar.0.1' => l10n.gfpaRiffCaptionStringsRecorded,
      'riff|caption|guitar.0.2' => l10n.gfpaRiffCaptionStringsSimulated,
      'riff|caption|guitar.2.0' => l10n.gfpaRiffCaptionBody,
      'riff|caption|hands.0.0' => l10n.gfpaRiffCaptionGhosts,
      'riff|caption|noises.0.0' => l10n.gfpaRiffCaptionVolumes,
      'riff|caption|noises.1.0' => l10n.gfpaRiffCaptionSlidingHand,
      'riff|caption|slide_auto' => l10n.gfpaRiffCaptionSlideAuto,
      'riff|caption|noises.2.0' => l10n.gfpaRiffCaptionNoisesRecorded,
      'riff|caption|noises.2.1' => l10n.gfpaRiffCaptionNoisesSynthesized,
      'riff|caption|noises_only' => l10n.gfpaRiffCaptionNoisesOnly,
      'riff|caption|feedback.0.0' => l10n.gfpaRiffCaptionRinging,
      'riff|group|feedback' => l10n.gfpaLabelFeedback,
      'riff|group|noises' => l10n.gfpaRiffNoises,
      'riff|control|palm_mute' => l10n.gfpaRiffPalmMute,
      'riff|control|pick_pos' => l10n.gfpaRiffPickPos,
      'riff|control|attack' => l10n.gfpaLabelAttack,
      'riff|control|legato' => l10n.gfpaRiffLegato,
      'riff|control|legato_overlap' => l10n.gfpaRiffOverlap,
      'riff|control|bend_range' => l10n.gfpaRiffBend,
      'riff|control|pickup' => l10n.gfpaRiffPickup,
      'riff|option|pickup.0' => l10n.gfpaRiffNeck,
      'riff|option|pickup.1' => l10n.gfpaRiffMiddle,
      'riff|option|pickup.2' => l10n.gfpaRiffBridge,
      'riff|option|pickup.3' => l10n.gfpaRiffNeckPlusBridge,
      'riff|control|guitar' => l10n.gfpaRiffGuitar,
      'riff|option|guitar.0' => l10n.gfpaRiffElectric,
      'riff|option|guitar.1' => l10n.gfpaRiffFolk,
      'riff|option|guitar.2' => l10n.gfpaRiffClassical,
      'riff|control|body' => l10n.gfpaRiffBody,
      'riff|control|noises_only' => l10n.gfpaRiffNoisesOnly,
      'riff|control|pickup_type' => l10n.gfpaLabelType,
      'riff|option|pickup_type.0' => l10n.gfpaRiffSingleCoil,
      'riff|option|pickup_type.1' => l10n.gfpaRiffHumbucker,
      'riff|control|tone' => l10n.gfpaLabelTone,
      'riff|control|feedback' => l10n.gfpaLabelFeedback,
      'riff|control|fb_harmonic' => l10n.gfpaRiffHarmonic,
      'riff|option|fb_harmonic.0' => l10n.gfpaRiffRoot,
      'riff|option|fb_harmonic.1' => l10n.intervalNameOctave,
      'riff|option|fb_harmonic.2' => l10n.gfpaRiffOctPlus5th,
      'riff|option|fb_harmonic.3' => l10n.gfpaRiff2Oct,
      'riff|control|pick_noise' => l10n.gfpaRiffPickNoise,
      'riff|control|fret_buzz' => l10n.gfpaRiffBuzz,
      'riff|control|finger_noise' => l10n.gfpaRiffFingers,
      'riff|control|slide_auto' => l10n.gfpaRiffSlideAuto,
      'riff|control|fret_mute' => l10n.gfpaRiffFretMute,
      'riff|control|ghost_velocity' => l10n.gfpaRiffGhosts,
      'riff|control|sustain' => l10n.gfpaRiffSustain,
      'riff|control|pedal_sustain' => l10n.gfpaRiffPedalSus,
      'riff|control|level' => l10n.gfpaLabelLevel,
      'transposer|pluginName|' => l10n.rackAddTransposer,
      'transposer|group|pitch_shift' => l10n.gfpaTransposerPitchShift,
      'transposer|control|semitones' => l10n.gfpaTransposerSemitones,
      'transposer|group|transposer' => l10n.rackAddTransposer,
      'velocity_curve|pluginName|' => l10n.rackAddVelocityCurve,
      'velocity_curve|group|curve_type' => l10n.gfpaVelocityCurveCurveType,
      'velocity_curve|group|intensity' => l10n.gfpaVelocityCurveIntensity,
      'velocity_curve|control|mode' => l10n.gfpaLabelMode,
      'velocity_curve|option|mode.0' => l10n.gfpaVelocityCurvePower,
      'velocity_curve|option|mode.1' => l10n.gfpaVelocityCurveSigmoid,
      'velocity_curve|option|mode.2' => l10n.gfpaVelocityCurveFixed,
      'velocity_curve|control|amount' => l10n.gfpaVelocityCurveAmount,
      'velocity_curve|group|velocity_curve' => l10n.rackAddVelocityCurve,
      'velocity_curve|caption|velocity_curve.0.0' =>
        l10n.gfpaVelocityCurveCaptionPower,
      'velocity_curve|caption|velocity_curve.0.1' =>
        l10n.gfpaVelocityCurveCaptionSigmoid,
      'velocity_curve|caption|velocity_curve.0.2' =>
        l10n.gfpaVelocityCurveCaptionFixed,
      'wah|pluginName|' => l10n.rackAddWah,
      'wah|group|filter' => l10n.gfpaWahFilter,
      'wah|group|wah' => l10n.rackAddWah,
      'wah|block|wah.0' => l10n.gfpaWahSweep,
      'wah|block|wah.1' => l10n.gfpaLabelOutput,
      'wah|caption|wah.0.0' => l10n.gfpaWahCaptionManual,
      'wah|control|bpm_sync' => l10n.ccParamBpmSync,
      'wah|control|beat_div' => l10n.ccParamDivision,
      'wah|parameter|center' => l10n.gfpaWahCenter,
      'wah|parameter|resonance' => l10n.gfpaWahReso,
      'wah|parameter|depth' => l10n.gfpaLabelDepth,
      'wah|control|mode' => l10n.gfpaLabelMode,
      'wah|option|mode.0' => l10n.gfpaWahAuto,
      'wah|option|mode.1' => l10n.gfpaWahManual,
      'wah|parameter|pedal' => l10n.gfpaWahPedal,
      'wah|parameter|rate' => l10n.gfpaLabelRate,
      'wah|control|waveform' => l10n.gfpaWahWave,
      'wah|option|waveform.0' => l10n.gfpaWahSine,
      'wah|option|waveform.2' => l10n.gfpaWahSaw,
      'wah|option|beat_div.0' => l10n.drumGeneratorIntroCountIn2,
      'wah|option|beat_div.1' => l10n.drumGeneratorIntroCountIn1,
      'wah|parameter|mix' => l10n.gfpaLabelMix,
      _ => null,
  };
}
