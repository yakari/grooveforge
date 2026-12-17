import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';

import '../audio/audio_source_descriptor.dart';
import 'keyboard_display_config.dart';
import 'plugin_instance.dart';

/// Plugin id of Riff, the modelled electric guitar.
const String kRiffPluginId = 'com.grooveforge.riff';

/// Plugin id of Chip, one channel of a vintage sound chip (2A03, LR35902,
/// SN76489, AY-3-8910), the way one tracker instrument is.
const String kChipPluginId = 'com.grooveforge.chip';

/// Whether [pluginId] is one of the native pool instruments, Riff or Chip.
///
/// Both are descriptor plugins that make sound from MIDI through a native
/// pool slot (gfpa_riff.cpp, gfpa_chip.cpp): their channels are in
/// `riffMode`, the rack routes their notes through the same sink, and the
/// host drives them through the same calls.
bool isPoolInstrumentId(String pluginId) =>
    pluginId == kRiffPluginId || pluginId == kChipPluginId;

/// The Jam Mode master that is not a slot but the project's chord grid:
/// stored in [GFpaPluginInstance.masterSlotId], the scale then follows the
/// chords written in the song form as the transport plays them.
const String kJamSongMaster = 'song';

/// A rack slot backed by a GFPA (GrooveForge Plugin API) plugin.
///
/// The plugin is identified by [pluginId] and resolved at runtime from
/// [GFPluginRegistry]. If the plugin is not installed the slot shows a
/// placeholder without crashing — identical to how a missing VST3 path is
/// handled.
///
/// Serialised as `"type": "gfpa"` in `.gf` project files.
class GFpaPluginInstance with AudioSourcePlugin implements PluginInstance {
  /// Returns a descriptor for the GFPA instruments that produce audio
  /// (theremin, stylophone, Riff, Chip). The vocoder is an
  /// effect: it processes the audio cabled into it, or `null` for any other
  /// `pluginId` (effects, MIDI FX, and unrecognised slots). The plan
  /// builder uses `null` as the "skip — this is not a source" signal.
  @override
  AudioSourceDescriptor? describeAudioSource() => switch (pluginId) {
        'com.grooveforge.theremin' =>
          const AudioSourceDescriptor(kind: AudioSourceKind.theremin),
        'com.grooveforge.stylophone' =>
          const AudioSourceDescriptor(kind: AudioSourceKind.stylophone),
        kRiffPluginId =>
          const AudioSourceDescriptor(kind: AudioSourceKind.riff),
        kChipPluginId =>
          const AudioSourceDescriptor(kind: AudioSourceKind.chip),
        _ => null,
      };


  @override
  final String id;

  @override
  String? customName;

  /// MIDI channel (1–16) for instrument slots.
  /// 0 = no MIDI channel (MIDI FX and pure effect slots).
  @override
  int midiChannel;

  /// The plugin identifier, e.g. `"com.grooveforge.vocoder"`.
  final String pluginId;

  /// Plugin-specific state persisted to / restored from `.gf`.
  /// Content is defined by the plugin's own [GFPlugin.getState] /
  /// [GFPlugin.loadState] implementation.
  Map<String, dynamic> state;

  // ─── MIDI FX routing (Phase 3: pre-cable, stored as slot IDs) ─────────────

  /// For [GFMidiFxPlugin] slots: the rack slots whose notes get transformed.
  /// Multiple targets are supported — each target channel has its notes snapped
  /// independently. Becomes MIDI cables in Phase 5.
  ///
  /// For Xen: the slots it both locks to its scale and retunes to its
  /// intonation. One list, not one per half: a maqam played locked but in
  /// equal temperament, or retuned but free to hit any key, is not the
  /// scale, so the two always go to the same slots.
  List<String> targetSlotIds;

  /// For [GFMidiFxPlugin] slots: the rack slot that drives chord / scale
  /// detection. Becomes a MIDI cable in Phase 5.
  String? masterSlotId;

  /// When true, this slot is rendered in a pinned panel below the transport
  /// bar for quick access without scrolling to its rack slot.
  bool pinned;

  /// Text of the `.gfpd` file behind this slot, when it is a user plugin.
  ///
  /// Null for the plugins that ship with the app. Saved with the project so
  /// that the project plays on a machine that never had the file: opening it
  /// registers the plugin from this text (see `RackState.loadFromJson`).
  String? descriptorSource;

  /// Per-slot keyboard display config (key count, height, gestures).
  ///
  /// Only meaningful for GFPA instrument slots that also show a virtual piano
  /// (currently the vocoder).  Null means "use global prefs".
  /// Persisted in the `state` map under the key `'keyboardConfig'`.
  KeyboardDisplayConfig? keyboardConfig;

  GFpaPluginInstance({
    required this.id,
    required this.pluginId,
    this.midiChannel = 0,
    Map<String, dynamic>? state,
    List<String>? targetSlotIds,
    this.masterSlotId,
    this.pinned = false,
    this.keyboardConfig,
    this.descriptorSource,
  })  : state = state ?? {},
        targetSlotIds = targetSlotIds ?? [];

  // ─── PluginInstance ───────────────────────────────────────────────────────

  @override
  String get displayName {
    switch (pluginId) {
      case 'com.grooveforge.keyboard':
        return 'GrooveForge Keyboard';
      case 'com.grooveforge.vocoder':
        return 'Vocoder';
      case 'com.grooveforge.jammode':
        return 'Jam Mode';
      case 'com.grooveforge.xen':
        return 'Xen';
      case 'com.grooveforge.stylophone':
        return 'Stiletto';
      case 'com.grooveforge.theremin':
        return 'Theremin';
      default:
        // Everything else is a descriptor-defined plugin loaded from a .gfpd
        // file, which carries a human-readable `name` ("Harmonizer",
        // "Plate Reverb", "4-Band EQ"…). Use it rather than the plugin id.
        final registered = GFPluginRegistry.instance.findById(pluginId);
        if (registered != null) return registered.name;

        // Not installed: the slot is a placeholder for a plugin this build
        // does not have, so the id's last segment is all we can show.
        final parts = pluginId.split('.');
        return parts.isNotEmpty ? parts.last : pluginId;
    }
  }

  @override
  Map<String, dynamic> toJson() => {
        'id': id,
        'type': 'gfpa',
        'pluginId': pluginId,
        'midiChannel': midiChannel,
        if (targetSlotIds.isNotEmpty) 'targetSlotIds': targetSlotIds,
        if (masterSlotId != null) 'masterSlotId': masterSlotId,
        if (pinned) 'pinned': true,
        if (descriptorSource != null) 'descriptor': descriptorSource,
        'state': {
          ...state,
          // Persist keyboard config inside the state map so it round-trips
          // through project files alongside other plugin state.
          if (keyboardConfig != null)
            'keyboardConfig': keyboardConfig!.toJson(),
        },
      };

  factory GFpaPluginInstance.fromJson(Map<String, dynamic> json) {
    // Backward compat: old files had a single `targetSlotId` string.
    List<String> targetSlotIds;
    final newList = json['targetSlotIds'];
    if (newList is List) {
      targetSlotIds = List<String>.from(newList);
    } else {
      final old = json['targetSlotId'] as String?;
      targetSlotIds = old != null ? [old] : [];
    }

    // Xen used to keep the slots it retunes apart from those it locks. It
    // now always does both to the same slots: a slot in either list joins
    // the one list.
    final tuningList = json['tuningTargetSlotIds'];
    if (tuningList is List) {
      for (final id in tuningList.whereType<String>()) {
        if (!targetSlotIds.contains(id)) targetSlotIds.add(id);
      }
    }

    final stateMap = Map<String, dynamic>.from(
      (json['state'] as Map<String, dynamic>?) ?? {},
    );
    final kbJson = stateMap['keyboardConfig'] as Map<String, dynamic>?;
    // Remove the nested keyboardConfig from the raw state map so it is not
    // duplicated — it is exposed via the typed keyboardConfig field instead.
    stateMap.remove('keyboardConfig');

    return GFpaPluginInstance(
      id: json['id'] as String,
      pluginId: json['pluginId'] as String,
      midiChannel: (json['midiChannel'] as num?)?.toInt() ?? 0,
      state: stateMap,
      targetSlotIds: targetSlotIds,
      masterSlotId: json['masterSlotId'] as String?,
      pinned: (json['pinned'] as bool?) ?? false,
      keyboardConfig:
          kbJson != null ? KeyboardDisplayConfig.fromJson(kbJson) : null,
      descriptorSource: json['descriptor'] as String?,
    );
  }

  GFpaPluginInstance copyWith({
    String? id,
    String? pluginId,
    int? midiChannel,
    Map<String, dynamic>? state,
    List<String>? targetSlotIds,
    String? masterSlotId,
    bool clearMasterSlot = false,
    bool? pinned,
    KeyboardDisplayConfig? keyboardConfig,
    bool clearKeyboardConfig = false,
  }) =>
      GFpaPluginInstance(
        id: id ?? this.id,
        pluginId: pluginId ?? this.pluginId,
        midiChannel: midiChannel ?? this.midiChannel,
        state: state ?? Map.from(this.state),
        targetSlotIds: targetSlotIds ?? List.from(this.targetSlotIds),
        masterSlotId: clearMasterSlot ? null : (masterSlotId ?? this.masterSlotId),
        pinned: pinned ?? this.pinned,
        keyboardConfig: clearKeyboardConfig
            ? null
            : (keyboardConfig ?? this.keyboardConfig),
      );
}
