// The project's sound library (spec section 10).
//
// A *sound* is data: a name, the engine that plays it and that engine's
// parameters, exactly the values its `.gfpd` declares (chip.gfpd for Chip).
// A *sound track* is a sequencer track that plays a library sound instead
// of a module of the rack: the rack runs a hidden engine instance for it,
// which the player never sees.

import 'gfpa_plugin_instance.dart';

/// One sound of the project's library: what a tracker calls an instrument,
/// a sheet a channel picks rather than a box on the table.
class LibrarySound {
  /// Stable id, which sound tracks name the sound by (`snd_…`).
  final String id;

  /// The name the player gave it ("Lead", "Short noise"…).
  String name;

  /// Plugin id of the engine that plays it. Only [kChipPluginId] for now;
  /// Riff, Stiletto and the sampler come later.
  final String engine;

  /// The engine's parameters, under their `.gfpd` ids, plus the slot data
  /// the module keeps next to them (its preset name, `__…` keys). A sound
  /// written by an older version loads with defaults for any parameter
  /// added since, because the engine fills in what is missing.
  final Map<String, dynamic> params;

  /// Creates a sound; [params] is copied.
  LibrarySound({
    required this.id,
    required this.name,
    this.engine = kChipPluginId,
    Map<String, dynamic> params = const {},
  }) : params = Map<String, dynamic>.from(params);

  /// The sound as the project file stores it.
  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'engine': engine,
        'params': params,
      };

  /// Reads a sound [toJson] wrote, or null when [json] is not one.
  static LibrarySound? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    if (id is! String || id.isEmpty) return null;
    final params = json['params'];
    return LibrarySound(
      id: id,
      name: json['name'] as String? ?? '',
      engine: json['engine'] as String? ?? kChipPluginId,
      params: params is Map ? Map<String, dynamic>.from(params) : const {},
    );
  }
}

/// One sound track: the hidden engine instance [voiceId] it plays on (and
/// records into, as the source of its loops) and the library sound
/// [soundId] that instance is set to.
class SoundTrack {
  /// Id of the track's hidden instance, used as the source slot id of its
  /// loops (`sndtrk_…`).
  final String voiceId;

  /// The library sound it plays. A track whose sound is gone plays
  /// nothing, and says so.
  String soundId;

  /// Creates a sound track.
  SoundTrack(this.voiceId, this.soundId);

  /// The track as the project file stores it.
  Map<String, dynamic> toJson() => {'id': voiceId, 'sound': soundId};

  /// Reads a track [toJson] wrote, or null when [json] is not one.
  static SoundTrack? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'];
    final sound = json['sound'];
    if (id is! String || sound is! String) return null;
    return SoundTrack(id, sound);
  }
}

/// Whether [slotId] names a sound track's hidden instance rather than a
/// module of the rack.
bool isSoundVoiceId(String? slotId) =>
    slotId != null && slotId.startsWith(kSoundVoicePrefix);

/// The prefix of every sound track's instance id.
const String kSoundVoicePrefix = 'sndtrk_';
