import 'plugin_instance.dart';

/// How the Bass Generator walks through each chord.
enum BassStyle {
  /// The chord's root (or its slash bass), held until the chord changes.
  root,

  /// Root, then the fifth, a half bar each: the country / folk bass.
  rootFifth,

  /// Root and its octave above, in eighth notes: disco and pop.
  octaves,

  /// One note per beat, as a jazz bassist walks: the root on the
  /// downbeat, a note of the triad on beat 3, a passing note on beat 2,
  /// and an approach note that leads into the next chord, drawn with the
  /// frequencies real bassists use (see `WalkingLine`).
  walking,

  /// The chord's notes in eighth notes, in the shape of [BassArpPattern],
  /// leading into the next chord on the last eighth.
  arpeggio,
}

/// The shape of the Arpeggio style, written in notes of the chord (root,
/// third, fifth, seventh, octave) so one shape fits every chord.
enum BassArpPattern {
  /// Root, third, fifth, seventh (or octave), and back down.
  upDown,

  /// Root, fifth, third, fifth: the Alberti bass of classical piano.
  alberti,

  /// Root, fifth, octave, fifth: the rolling pop and ballad bass.
  rolling,

  /// Root, fifth, octave, tenth: a wide rising spread.
  rising,
}

/// How far the Walking style strays from the chord's scale.
enum BassWalkColor {
  /// Every note in the chord's scale: the line never rubs against a piano
  /// or a pad holding the chord. The default, for pop and school bands.
  simple,

  /// Chromatic approaches and passing notes, as jazz bassists play them.
  jazz,
}

/// A rack slot that plays a bass line by itself, following the chords
/// written in the project's song form (see `SongStructure.chordAt`).
///
/// It has no sound of its own: it plays on the instruments its MIDI OUT is
/// cabled into, on their channels (see generator_routing.dart; the panel's
/// "Plays on" menu lays that cable). Like the MIDI Looper, its notes are
/// neither snapped nor recorded.
///
/// With [followKick], the bass plays when the drum generator's kick plays,
/// as a bass player locking with the drummer.
class BassGeneratorPluginInstance extends PluginInstance {
  @override
  final String id;

  @override
  String? customName;

  /// Always 0: the bass plays on its instruments' channels, not its own.
  @override
  int midiChannel;

  /// Whether the bass plays.
  bool isActive;

  /// How the bass walks through each chord.
  BassStyle style;

  /// The shape of the Arpeggio style.
  BassArpPattern arpPattern;

  /// How far the Walking style strays from the chord's scale.
  BassWalkColor walkColor;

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
    this.style = BassStyle.root,
    this.arpPattern = BassArpPattern.upDown,
    this.walkColor = BassWalkColor.simple,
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
        'style': style.name,
        'arpPattern': arpPattern.name,
        'walkColor': walkColor.name,
        'octave': octave,
        'followKick': followKick,
        'velocity': velocity,
      };

  /// Restores a [BassGeneratorPluginInstance] saved by [toJson].
  factory BassGeneratorPluginInstance.fromJson(Map<String, dynamic> json) {
    final styleName = json['style'] as String?;
    final patternName = json['arpPattern'] as String?;
    final colorName = json['walkColor'] as String?;
    return BassGeneratorPluginInstance(
      id: json['id'] as String,
      isActive: (json['isActive'] as bool?) ?? true,
      style: BassStyle.values.where((s) => s.name == styleName).firstOrNull ??
          BassStyle.root,
      arpPattern: BassArpPattern.values
              .where((p) => p.name == patternName)
              .firstOrNull ??
          BassArpPattern.upDown,
      walkColor: BassWalkColor.values
              .where((c) => c.name == colorName)
              .firstOrNull ??
          BassWalkColor.simple,
      octave: ((json['octave'] as num?)?.toInt() ?? 2)
          .clamp(minOctave, maxOctave),
      followKick: (json['followKick'] as bool?) ?? false,
      velocity: ((json['velocity'] as num?)?.toInt() ?? 96).clamp(1, 127),
    );
  }
}
