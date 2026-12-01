/// One bar of a chord grid: the rehearsal chart and each section of the
/// project's song form.
///
/// A fixed-size list of slots, each holding a chord or nothing. Fixed rather
/// than a list of chords with positions, because that is how a chart is read:
/// a bar of four with the second slot empty means the first chord holds
/// through beat two. Positions would let a chord land between beats, which no
/// chart notates and no player could read.
class ChordBar {
  ChordBar({List<String?>? slots}) : slots = slots ?? <String?>[null];

  /// One entry per division of the bar. Length 1, 2 or the bar's beat count.
  ///
  /// Chord symbols as typed, not parsed — see [ChordSymbol], which turns them
  /// into notes when something needs to draw them.
  final List<String?> slots;

  /// How many divisions this bar is written in.
  int get division => slots.length;

  /// Whether anything is written here at all.
  bool get isEmpty => slots.every((c) => c == null || c.isEmpty);

  /// Re-divides the bar, keeping what still fits.
  ///
  /// Chords keep their position in the bar rather than their index: going from
  /// four slots to two should leave the chord on beat three in the second half,
  /// which is where it was played.
  ChordBar withDivision(int division) {
    if (division == slots.length) return this;
    final next = List<String?>.filled(division, null);
    for (var i = 0; i < slots.length; i++) {
      final chord = slots[i];
      if (chord == null || chord.isEmpty) continue;
      final at = (i * division) ~/ slots.length;
      next[at] ??= chord;
    }
    return ChordBar(slots: next);
  }

  Map<String, dynamic> toJson() => {'slots': slots};

  factory ChordBar.fromJson(Map<String, dynamic> json) => ChordBar(
        slots: (json['slots'] as List<dynamic>? ?? [null])
            .map((e) => e as String?)
            .toList(),
      );

  ChordBar copy() => ChordBar(slots: List<String?>.from(slots));
}
