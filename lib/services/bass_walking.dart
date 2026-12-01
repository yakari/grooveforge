import 'dart:math';

import '../models/chord_symbol.dart';
import 'bass_arranger.dart';
import 'bass_pitch.dart';

/// A note the walking line may play on a beat, and how much it costs to
/// choose it there (low = what a bassist would usually play).
class _Candidate {
  final int note;
  final double cost;

  const _Candidate(this.note, this.cost);
}

/// One state of the line search: a candidate reached on a beat, coming in
/// a given direction, at a total cost, and where it came from.
class _State {
  final int candidate;
  final int direction;
  final double cost;
  final _State? previous;

  const _State(this.candidate, this.direction, this.cost, this.previous);
}

/// Writes a jazz walking bass: one note per beat, chosen the way bassists
/// are taught to build a line.
///
/// Each beat has a role. The downbeat of a chord plays one of its notes —
/// the root, unless the chord carries on from the bar before, when the
/// third or the fifth keep the line moving. The beats in between play
/// notes of the chord or of its scale (dorian over a minor seventh,
/// mixolydian over a dominant…). The last beat before a chord change is an
/// approach note that leads into the next chord's bass: a half step under
/// or over it, the scale step next to it, or its fifth.
///
/// Among every line those roles allow, the smoothest wins: steps rather
/// than leaps, no repeated notes, long runs in one direction rather than
/// zigzags, and a line that stays near the middle of its register (which
/// makes it turn back at the edges, as a real line does). A little
/// randomness, drawn from a seed, picks between lines of nearly equal cost,
/// so two plays differ while a bar planned twice in the same play does not.
class WalkingLine {
  WalkingLine._();

  /// Chance that the line adds a "skip": a soft triplet note before the
  /// approach note, as walking bassists often do.
  static const double skipChance = 0.2;

  /// The walking line over [segments] (the chords of one bar, in order),
  /// leading into [nextChord] at the bar's end.
  ///
  /// [previousNote] is the last note of the bar before, so the line goes
  /// on from where it was; [previousChord] the chord it was on, to tell a
  /// new chord from one that carries on. Ghost notes get velocity -1 (the
  /// arranger softens them).
  static List<BassNote> write({
    required List<BassSegment> segments,
    required ChordSymbol? nextChord,
    required int octave,
    required Random rng,
    int? previousNote,
    ChordSymbol? previousChord,
  }) {
    final center = BassPitch.center(octave);
    final low = max(BassPitch.lowestNote, center - 12);
    final high = min(BassPitch.highestNote, center + 12);
    final notes = <BassNote>[];
    var from = previousNote;
    var fromChord = previousChord;
    for (var s = 0; s < segments.length; s++) {
      final seg = segments[s];
      final target = s + 1 < segments.length ? segments[s + 1].chord : nextChord;
      final carriesOn = fromChord?.text == seg.chord.text;
      final beats = _candidates(seg, target, carriesOn, low, high, rng);
      // With nothing before, the line opens on the register's own bass
      // note rather than wherever its middle happens to be.
      final aim = from == null
          ? BassPitch.inRange(12 * (octave + 1) + BassPitch.bassPc(seg.chord))
          : null;
      final line = _bestLine(beats, from, center, openOn: aim);
      notes.addAll(_notesOf(seg, line, rng));
      from = line.last;
      fromChord = seg.chord;
    }
    return notes;
  }

  // ── What each beat may play ─────────────────────────────────────────────

  /// The candidates of each beat of [seg].
  static List<List<_Candidate>> _candidates(
    BassSegment seg,
    ChordSymbol? target,
    bool carriesOn,
    int low,
    int high,
    Random rng,
  ) {
    final count = seg.length.round().clamp(1, 64);
    return [
      for (var b = 0; b < count; b++)
        _jittered(
          b == 0
              ? _downbeat(seg.chord, carriesOn)
              : (b == count - 1 && target != null)
                  ? _approach(target)
                  : _passing(seg.chord, strong: b.isEven),
          low,
          high,
          rng,
        ),
    ];
  }

  /// Downbeat: the bass note of the chord, or — when the chord carries on
  /// from the bar before — its third or fifth just as well.
  static Map<int, double> _downbeat(ChordSymbol chord, bool carriesOn) {
    final root = chord.rootPitchClass;
    return {
      (root + BassPitch.third(chord)) % 12: carriesOn ? 0.1 : 1.6,
      (root + BassPitch.fifth(chord)) % 12: carriesOn ? 0.1 : 1.6,
      BassPitch.bassPc(chord): carriesOn ? 0.5 : 0,
    };
  }

  /// Beats in between: the chord's notes, then the other notes of its
  /// scale. On a [strong] beat (the third of a 4/4 bar) the chord's notes
  /// matter more, as the ear checks the harmony there.
  static Map<int, double> _passing(ChordSymbol chord, {required bool strong}) {
    final chordPcs = BassPitch.chordPcs(chord);
    return {
      for (final pc in BassPitch.scalePcs(chord))
        pc: chordPcs.contains(pc) ? 0.1 : (strong ? 0.9 : 0.45),
    };
  }

  /// The beat before a chord change: notes that lead into [target]'s bass.
  static Map<int, double> _approach(ChordSymbol target) {
    final landing = BassPitch.bassPc(target);
    final scale = BassPitch.scalePcs(target)..remove(landing);
    final costs = <int, double>{};
    void offer(int pc, double cost) {
      final existing = costs[pc];
      if (existing == null || cost < existing) costs[pc] = cost;
    }

    offer((landing + 11) % 12, 0.25); // chromatic, from below
    offer((landing + 1) % 12, 0.35); // chromatic, from above
    // The scale steps right next to the landing note.
    for (var step = 1; step <= 2; step++) {
      final up = (landing + step) % 12;
      final down = (landing - step + 12) % 12;
      if (scale.contains(up)) offer(up, 0.45);
      if (scale.contains(down)) offer(down, 0.45);
    }
    offer((landing + 7) % 12, 0.6); // its fifth: the dominant approach
    return costs;
  }

  /// [pcCosts] as notes of the register, each cost blurred a little by
  /// [rng] so near-equal lines are picked in turn.
  static List<_Candidate> _jittered(
    Map<int, double> pcCosts,
    int low,
    int high,
    Random rng,
  ) {
    return [
      for (final e in pcCosts.entries)
        for (final note in BassPitch.notesOf(e.key, low, high))
          _Candidate(note, e.value + rng.nextDouble() * 0.9),
    ];
  }

  // ── Choosing the line ───────────────────────────────────────────────────

  /// The cheapest line through [beats], starting from [from] (the note
  /// before, if any), or near [openOn] when there is none. Dynamic
  /// programming: for every candidate of a beat, keep the cheapest way to
  /// reach it in each direction.
  static List<int> _bestLine(
    List<List<_Candidate>> beats,
    int? from,
    int center, {
    int? openOn,
  }) {
    var states = <_State>[
      for (var j = 0; j < beats[0].length; j++)
        _State(
          j,
          from == null ? 0 : (beats[0][j].note - from).sign,
          beats[0][j].cost +
              (from == null ? 0 : _leap(from, beats[0][j].note)) +
              (openOn == null
                  ? _pull(beats[0][j].note, center)
                  : 0.2 * (beats[0][j].note - openOn).abs()),
          null,
        ),
    ];
    for (var b = 1; b < beats.length; b++) {
      final best = <(int, int), _State>{};
      for (final s in states) {
        final prevNote = beats[b - 1][s.candidate].note;
        for (var j = 0; j < beats[b].length; j++) {
          final cand = beats[b][j];
          final dir = (cand.note - prevNote).sign;
          final turn = s.direction != 0 && dir != 0 && dir != s.direction;
          final cost = s.cost +
              cand.cost +
              _leap(prevNote, cand.note) +
              (turn ? 0.35 : 0) +
              _pull(cand.note, center);
          final key = (j, dir);
          final current = best[key];
          if (current == null || cost < current.cost) {
            best[key] = _State(j, dir, cost, s);
          }
        }
      }
      states = best.values.toList();
    }
    var end = states.first;
    for (final s in states) {
      if (s.cost < end.cost) end = s;
    }
    // Walk back from the cheapest end to read the line.
    final line = List<int>.filled(beats.length, 0);
    _State? s = end;
    for (var b = beats.length - 1; b >= 0; b--) {
      line[b] = beats[b][s!.candidate].note;
      s = s.previous;
    }
    return line;
  }

  /// What a move from [a] to [b] costs: steps and thirds (the walk and the
  /// arpeggio) are nearly free, a repeated note or a wide leap is not.
  static double _leap(int a, int b) {
    final i = (a - b).abs();
    if (i == 0) return 2.5;
    if (i <= 2) return 0.05;
    if (i <= 4) return 0.15;
    if (i == 5) return 0.5;
    if (i == 7) return 0.9;
    if (i == 6) return 1.4;
    if (i <= 9) return 1.8;
    if (i <= 12) return 2.4;
    return 8;
  }

  /// A gentle pull back to the middle of the register.
  static double _pull(int note, int center) => 0.04 * (note - center).abs();

  // ── Rhythm ──────────────────────────────────────────────────────────────

  /// [line] as notes on the beats of [seg], sometimes with a skip: a soft
  /// triplet note on the last third of the beat before the approach.
  static List<BassNote> _notesOf(BassSegment seg, List<int> line, Random rng) {
    final count = line.length;
    final skipAt =
        count >= 3 && rng.nextDouble() < skipChance ? count - 2 : -1;
    final notes = <BassNote>[];
    for (var b = 0; b < count; b++) {
      final start = seg.start + b;
      final length = b == count - 1 ? seg.end - start : 1.0;
      if (b == skipAt) {
        notes.add(BassNote(start, 0.6, line[b], 0));
        notes.add(BassNote(start + 2 / 3, 0.28, line[b], -1));
      } else {
        notes.add(BassNote(start, length - 0.05, line[b], 0));
      }
    }
    return notes;
  }
}
