import 'plugin_instance.dart';

/// How the Bass Generator walks through each chord.
enum BassStyle {
  /// The chord's root (or its slash bass), held until the chord changes.
  root,

  /// Root, then the fifth, a half bar each: the country / folk bass.
  rootFifth,

  /// Root and its octave above, in eighth notes: disco and pop.
  octaves,

  /// One note per beat: chord tones, then a note a half step from the next
  /// chord's root that leads into it — the jazz walking bass.
  walking,

  /// The chord's notes up and down in eighth notes.
  arpeggio,
}

/// A rack slot that plays a bass line by itself, following the chords
/// written in the project's song form (see `SongStructure.chordAt`).
///
/// It has no sound of its own and no cables: it plays on the instrument
/// chosen in [targetSlotId] ("Plays on"), on that instrument's channel.
/// Like the MIDI Looper, its notes are neither snapped nor recorded.
///
/// With [followKick], the bass plays when the drum generator's kick plays,
/// as a bass player locking with the drummer.
class BassGeneratorPluginInstance extends PluginInstance {
  @override
  final String id;

  @override
  String? customName;

  /// Always 0: the bass plays on its target's channel, not its own.
  @override
  int midiChannel;

  /// Whether the bass plays.
  bool isActive;

  /// The instrument the bass plays on, or null when none is chosen yet.
  String? targetSlotId;

  /// How the bass walks through each chord.
  BassStyle style;

  /// Register: 1 (deep, around C1), 2 (a bass guitar's, around C2) or 3
  /// (around C3, for a lighter sound or a small speaker).
  int octave;

  /// Whether the rhythm follows the drum generator's kick.
  bool followKick;

  /// How hard the notes are played (1–127).
  int velocity;

  /// Lowest and highest [octave].
  static const int minOctave = 1;
  static const int maxOctave = 3;

  /// Constructs a [BassGeneratorPluginInstance].
  BassGeneratorPluginInstance({
    required this.id,
    this.midiChannel = 0,
    this.isActive = true,
    this.targetSlotId,
    this.style = BassStyle.root,
    this.octave = 2,
    this.followKick = false,
    this.velocity = 96,
  });

  @override
  // Localised label resolved at widget layer; this fallback covers contexts
  // without a BuildContext (e.g. JSON log messages).
  String get displayName => 'Bass Generator';

  @override
  Map<String, dynamic> toJson() => {
        'type': 'bass_generator',
        'id': id,
        'midiChannel': 0,
        'isActive': isActive,
        if (targetSlotId != null) 'targetSlotId': targetSlotId,
        'style': style.name,
        'octave': octave,
        'followKick': followKick,
        'velocity': velocity,
      };

  /// Restores a [BassGeneratorPluginInstance] saved by [toJson].
  factory BassGeneratorPluginInstance.fromJson(Map<String, dynamic> json) {
    final styleName = json['style'] as String?;
    return BassGeneratorPluginInstance(
      id: json['id'] as String,
      isActive: (json['isActive'] as bool?) ?? true,
      targetSlotId: json['targetSlotId'] as String?,
      style: BassStyle.values.where((s) => s.name == styleName).firstOrNull ??
          BassStyle.root,
      octave: ((json['octave'] as num?)?.toInt() ?? 2)
          .clamp(minOctave, maxOctave),
      followKick: (json['followKick'] as bool?) ?? false,
      velocity: ((json['velocity'] as num?)?.toInt() ?? 96).clamp(1, 127),
    );
  }
}
