import 'drum_song_form.dart';

/// A part of the song: what several blocks of the song form share.
///
/// A part is a kind of block (verse, chorus…) and an optional name of its
/// own. Every unnamed verse is the same part, "Verse"; a verse named "B" is
/// another part, so a song with two different verses keeps a clip and a
/// chord grid for each. The drum and bass generators read only the kind,
/// so every verse grooves the same way; the looper and the chord grid read
/// the whole part.
///
/// Parts from an imported file get names such as "A", "B"… The name is
/// shown in place of the kind's label when there is one.
class SongPart {
  /// The kind of the part's blocks: what the drums and the bass play there.
  final DrumBlockKind kind;

  /// The part's own name, or null for the kind's own part (the one every
  /// unnamed block of that kind belongs to). Never empty.
  final String? name;

  /// Constructs a [SongPart]; an empty or blank [name] means no name.
  SongPart(this.kind, [String? name]) : name = normalizeName(name);

  /// The part of a kind with no name of its own, as `const`.
  const SongPart.ofKind(this.kind) : name = null;

  /// The part [block] belongs to.
  factory SongPart.of(DrumSongBlock block) =>
      SongPart(block.kind, block.partName);

  /// [name] trimmed, or null when nothing is left of it.
  static String? normalizeName(String? name) {
    final trimmed = name?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  /// Whether this is the kind's own part, with no name of its own.
  bool get unnamed => name == null;

  /// The part under another [name] (null: the kind's own part).
  SongPart renamed(String? name) => SongPart(kind, name);

  /// Writes the part as one string: the kind's name, then `/` and the
  /// part's own name when it has one ("verse", "verse/B"). A kind's name
  /// never contains `/`, so the first one splits the two.
  String get key => name == null ? kind.name : '${kind.name}/$name';

  /// Reads a part written by [key]; null for an unknown kind (written by a
  /// newer version) or no key.
  static SongPart? fromKey(String? key) {
    if (key == null) return null;
    final slash = key.indexOf('/');
    final kindName = slash < 0 ? key : key.substring(0, slash);
    final name = slash < 0 ? null : key.substring(slash + 1);
    final kind =
        DrumBlockKind.values.where((k) => k.name == kindName).firstOrNull;
    return kind == null ? null : SongPart(kind, name);
  }

  @override
  bool operator ==(Object other) =>
      other is SongPart && other.kind == kind && other.name == name;

  @override
  int get hashCode => Object.hash(kind, name);

  @override
  String toString() => 'SongPart($key)';
}
