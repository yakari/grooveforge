import 'dart:math';

import '../models/bass_generator_plugin_instance.dart';
import '../models/chord_symbol.dart';
import 'bass_arranger.dart';
import 'bass_pitch.dart';

/// The notes of one chord the walking line needs: its bass note, its third
/// and fifth (in semitones above the root), its own notes and its scale.
class _Harmony {
  final ChordSymbol chord;
  final int bassPc;
  final int third;
  final int fifth;
  final Set<int> tones;
  final Set<int> scale;

  _Harmony(this.chord)
      : bassPc = BassPitch.bassPc(chord),
        third = BassPitch.third(chord),
        fifth = BassPitch.fifth(chord),
        tones = BassPitch.chordPcs(chord),
        scale = BassPitch.scalePcs(chord);
}

/// The stretch of notes the line walks in, and the note it gravitates to.
class _Register {
  final int low;
  final int high;
  final int aim;

  const _Register(this.low, this.high, this.aim);

  /// The register of [octave]: about an octave and a half around a note a
  /// little under [BassPitch.center]. Real walking lines sit low: in the
  /// Weimar Jazz Database, 95 % of the bass notes are above B♭1 and most
  /// of them under E3.
  factory _Register.of(int octave) {
    final center = BassPitch.center(octave);
    return _Register(
      max(BassPitch.lowestNote, center - 10),
      min(BassPitch.highestNote, center + 9),
      center - 2,
    );
  }

  /// Whether [note] is inside the register.
  bool has(int note) => note >= low && note <= high;

  /// The note of pitch class [pc] nearest to [reference], inside the
  /// register (the lower one on a tie).
  int near(int pc, int reference) {
    var best = -1;
    for (var n = low; n <= high; n++) {
      if (n % 12 != pc) continue;
      if (best < 0 || (n - reference).abs() < (best - reference).abs()) {
        best = n;
      }
    }
    return best < 0 ? BassPitch.near(pc, reference) : best;
  }

  /// Where a line that just played [before] lands on pitch class [pc].
  ///
  /// Usually the nearest such note. A note a fourth over it and a fifth
  /// under it are both within reach (G leads up a fourth or down a fifth
  /// to C), so between those two the one nearer the middle wins. Both the
  /// bar that writes an approach and the bar that follows it use this, so
  /// the approach always lands where it was aimed.
  int landing(int pc, int before) {
    var best = -1;
    for (var n = low; n <= high; n++) {
      if (n % 12 != pc || (n - before).abs() > 7) continue;
      if (best < 0 || (n - aim).abs() < (best - aim).abs()) best = n;
    }
    return best < 0 ? near(pc, before) : best;
  }
}

/// Writes a walking bass: one note per beat, the way jazz bassists build a
/// line, in "cells" of one chord each.
///
/// The figures come from FiloBass (Riley & Dixon, ISMIR 2023), a corpus of
/// 48 hand-checked jazz bass lines, and the order of the choices from the
/// contour generator of Dias & Guedes (SMC 2013): the target first, then
/// the strong beats, then the weak ones.
///
/// 1. **Target**: the next chord's bass note, near where the line is.
/// 2. **Approach** (the last beat of the chord): a note that leads into
///    the target, drawn with the frequencies real bassists use: a half
///    step above it (27 %), a half step below (21 %), a whole step below
///    (12 %), a fourth below as a V-I (10 %)…
/// 3. **Beat 3**: a note of the triad — mostly the third or the fifth —
///    close to the approach, so the end of the bar moves smoothly.
/// 4. **Beat 2**: a passing note on the way from beat 1 to beat 3: a note
///    of the chord or a step of its scale.
/// 5. The next chord starts on its bass note, where the approach led.
///
/// [BassWalkColor.simple] keeps every note in the chord's scale, so the
/// line never rubs against a piano holding the chord. [BassWalkColor.jazz]
/// lets the approach and the passing notes go chromatic, as in a jazz
/// club.
///
/// A seeded draw picks between the allowed notes, so two plays differ
/// while a bar planned twice in the same play does not.
class WalkingLine {
  WalkingLine._();

  /// Chance that the line adds a "skip": a soft triplet note before the
  /// approach note, as walking bassists often do.
  static const double skipChance = 0.15;

  /// How many draws a bar gets to meet every rule before it falls back to
  /// a plain root, third, fifth and approach.
  static const int _attempts = 200;

  /// The approach into the next chord: (target minus approach note, weight
  /// in %), from FiloBass's intervals into a chord change. +1 means "a half
  /// step under the target", -1 "a half step over it". Repeating the
  /// target (7 % in the corpus) is left out: a repeated note stalls a walk.
  static const List<(int, double)> _approaches = [
    (-1, 26.75),
    (1, 20.97),
    (2, 11.90),
    (5, 9.66),
    (-7, 4.30),
    (-2, 4.06),
  ];

  /// How far from the line's current note the target may be looked for, in
  /// semitones, so the line climbs and falls rather than staying put.
  static const List<int> _targetDrift = [-5, -3, 0, 3, 5];

  /// The walking line over [segments] (the chords of one bar, in order),
  /// leading into [nextChord] at the bar's end, in [color].
  ///
  /// [previousNote] is the last note of the bar before, so the line goes
  /// on from where it was. Ghost notes get velocity -1 (the arranger
  /// softens them).
  static List<BassNote> write({
    required List<BassSegment> segments,
    required ChordSymbol? nextChord,
    required int octave,
    required Random rng,
    BassWalkColor color = BassWalkColor.simple,
    int? previousNote,
  }) {
    final register = _Register.of(octave);
    final jazz = color == BassWalkColor.jazz;
    final notes = <BassNote>[];
    var before = previousNote;
    for (var s = 0; s < segments.length; s++) {
      final seg = segments[s];
      final here = _Harmony(seg.chord);
      final next = s + 1 < segments.length ? segments[s + 1].chord : nextChord;
      // Each chord starts on its bass note: where the approach before it
      // led, or near the middle when the line starts here.
      final start = before == null
          ? register.near(here.bassPc, register.aim)
          : register.landing(here.bassPc, before);
      final count = seg.length.round().clamp(1, 64);
      final line = _cell(count, here, next == null ? null : _Harmony(next),
          start, before, register, jazz, rng);
      notes.addAll(_notesOf(seg, line, rng));
      before = line.last;
    }
    return notes;
  }

  // ── One chord ───────────────────────────────────────────────────────────

  /// The [count] notes played over [here], from [start], leading into
  /// [next] when it is known. [before] is the note played just before
  /// [start] (the approach that led here), if any.
  static List<int> _cell(
    int count,
    _Harmony here,
    _Harmony? next,
    int start,
    int? before,
    _Register reg,
    bool jazz,
    Random rng,
  ) {
    for (var attempt = 0; attempt < _attempts; attempt++) {
      final line = _tryCell(count, here, next, start, before, reg, jazz, rng);
      if (line != null) return line;
    }
    return _plainCell(count, here, next, start, reg, jazz);
  }

  /// One draw of the notes over [here]; null when a rule is broken (the
  /// caller then draws again).
  static List<int>? _tryCell(
    int count,
    _Harmony here,
    _Harmony? next,
    int start,
    int? before,
    _Register reg,
    bool jazz,
    Random rng,
  ) {
    if (count == 1) return [start];
    final line = List<int?>.filled(count, null);
    line[0] = start;
    // The last beat leads into the next chord.
    int? target;
    if (next != null) {
      final approach = _drawApproach(here, next, start, reg, jazz, rng);
      if (approach == null) return null;
      line[count - 1] = approach.$1;
      target = approach.$2;
    }
    // Strong beats (3, and 5 in a long bar) play notes of the triad. The
    // one right before the approach is not the target itself: the line
    // would go there, step off and come straight back.
    for (var i = 2; i < count; i += 2) {
      if (line[i] != null) continue;
      final lead = i + 1 < count ? line[i + 1] : null;
      final avoid = lead == null ? null : target;
      final note = _drawTriad(here, start, line, i, lead, avoid, reg, rng);
      if (note == null) return null;
      line[i] = note;
    }
    // Weak beats fill the gaps with passing notes; a weak last beat with
    // nothing after it plays the triad too.
    for (var i = 1; i < count; i += 2) {
      if (line[i] != null) continue;
      final note = i + 1 < count
          ? _drawPassing(here, line, i, before, target, reg, jazz, rng)
          : _drawTriad(here, start, line, i, null, null, reg, rng);
      if (note == null) return null;
      line[i] = note;
    }
    return [for (final n in line) n!];
  }

  /// The approach note into [next], drawn with [_approaches], and the
  /// target it leads to: [next]'s bass, near [start]. Null when the drawn
  /// one is out of the register, repeats [start], is outside both scales in
  /// Simple, or would not land where it aims.
  static (int, int)? _drawApproach(
    _Harmony here,
    _Harmony next,
    int start,
    _Register reg,
    bool jazz,
    Random rng,
  ) {
    final drift = _targetDrift[rng.nextInt(_targetDrift.length)];
    final target = reg.near(next.bassPc, start + drift);
    final note = target - _pick<int>(rng, _approaches);
    if (!reg.has(note) || note == start) return null;
    final pc = note % 12;
    if (!jazz && !here.scale.contains(pc) && !next.scale.contains(pc)) {
      return null;
    }
    // The next bar starts where this approach leads: it must be the target.
    if (reg.landing(next.bassPc, note) != target) return null;
    return (note, target);
  }

  /// A note of [here]'s triad for beat [i] of [line], placed from the
  /// chord's [start]: mostly its third or its fifth, above or below.
  ///
  /// When [lead] (the next beat's note) is known, the note sits within a
  /// fourth of it, so the bar ends smoothly. It is never [avoid], never
  /// repeats the note one or two beats before, and never leaps more than a
  /// fifth from the beat right before when that one is already written.
  static int? _drawTriad(
    _Harmony here,
    int start,
    List<int?> line,
    int i,
    int? lead,
    int? avoid,
    _Register reg,
    Random rng,
  ) {
    final offsets = <(int, double)>[
      (here.third, 35),
      (here.fifth, 40),
      (12, 10),
      (-12, 5),
      (here.third - 12, 15),
      (here.fifth - 12, 25),
    ];
    final before = line[i - 1];
    final twoBefore = i >= 2 ? line[i - 2] : null;
    final options = <(int, double)>[];
    for (final (offset, weight) in offsets) {
      final note = start + offset;
      if (!reg.has(note) || note == avoid) continue;
      if (note == twoBefore || note == before) continue;
      if (before != null && (note - before).abs() > 7) continue;
      if (lead != null) {
        final gap = (note - lead).abs();
        if (gap < 1 || gap > 5) continue;
      }
      options.add((note, weight));
    }
    return options.isEmpty ? null : _pick(rng, options);
  }

  /// A passing note for beat [i] of [line], on the way from the note before
  /// to the note after.
  ///
  /// A chord note in between is the usual choice; a scale step in between
  /// comes next, likelier when it is a step from the note before; a chord
  /// note just outside the gap is rare. In Jazz, a chromatic note between
  /// two notes a few half steps apart is allowed too. The note never leaps
  /// more than a fifth either side and never repeats a note two beats away
  /// — [before], the note before the chord, counts for the second beat, and
  /// [target], the note after it, for the beat before the approach.
  static int? _drawPassing(
    _Harmony here,
    List<int?> line,
    int i,
    int? before,
    int? target,
    _Register reg,
    bool jazz,
    Random rng,
  ) {
    final from = line[i - 1]!;
    final to = line[i + 1]!;
    final options = <(int, double)>[];
    for (var note = min(from, to) - 2; note <= max(from, to) + 2; note++) {
      if (note == from || note == to || !reg.has(note)) continue;
      if ((note - from).abs() > 7 || (to - note).abs() > 7) continue;
      if (_repeatsAround(line, i, note)) continue;
      if (i == 1 && note == before) continue;
      if (i + 2 == line.length && note == target) continue;
      final weight = _passingWeight(here, note, from, to, jazz);
      if (weight > 0) options.add((note, weight));
    }
    return options.isEmpty ? null : _pick(rng, options);
  }

  /// Whether [note] is the note two beats before or after beat [i]: going
  /// there and straight back sounds stuck.
  static bool _repeatsAround(List<int?> line, int i, int note) {
    if (i >= 2 && line[i - 2] == note) return true;
    return i + 2 < line.length && line[i + 2] == note;
  }

  /// How likely [note] is as a passing note from [from] to [to] (0: not
  /// allowed).
  static double _passingWeight(
    _Harmony here,
    int note,
    int from,
    int to,
    bool jazz,
  ) {
    final between = note > min(from, to) && note < max(from, to);
    final pc = note % 12;
    if (here.tones.contains(pc)) return between ? 30 : 6;
    if (!between) return 0;
    if (here.scale.contains(pc)) return (note - from).abs() <= 2 ? 20 : 8;
    // A chromatic passing note fills a gap of a minor third or less.
    if (jazz && (to - from).abs() <= 3) return 14;
    return 0;
  }

  /// The bar when no draw met the rules: root, third and fifth in turn,
  /// then a step into the next chord.
  static List<int> _plainCell(
    int count,
    _Harmony here,
    _Harmony? next,
    int start,
    _Register reg,
    bool jazz,
  ) {
    final root = here.chord.rootPitchClass;
    final pcs = [here.bassPc, (root + here.third) % 12, (root + here.fifth) % 12];
    final line = <int>[start];
    for (var i = 1; i < count; i++) {
      line.add(reg.near(pcs[i % pcs.length], line.last));
    }
    if (next == null || count < 2) return line;
    final target = reg.landing(next.bassPc, line[count - 2]);
    for (final step in const [-1, 1, -2, 2]) {
      final note = target + step;
      final pc = note % 12;
      final allowed =
          jazz || here.scale.contains(pc) || next.scale.contains(pc);
      if (!reg.has(note) || note == line[count - 2] || !allowed) continue;
      if (reg.landing(next.bassPc, note) != target) continue;
      line[count - 1] = note;
      break;
    }
    return line;
  }

  /// One of [items], each as likely as its weight.
  static T _pick<T>(Random rng, List<(T, double)> items) {
    var total = 0.0;
    for (final (_, weight) in items) {
      total += weight;
    }
    var r = rng.nextDouble() * total;
    for (final (item, weight) in items) {
      r -= weight;
      if (r <= 0) return item;
    }
    return items.last.$1;
  }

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
