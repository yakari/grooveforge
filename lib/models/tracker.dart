import 'dart:math' as math;

import 'loop_track.dart';
import 'sequencer.dart';
import 'tracker_effect.dart';

// The tracker view's side of a clip layer: how its notes sit on lines and
// columns, how a key typed on a line changes them, and how the effects
// written next to them become the MIDI the instrument hears.
//
// A tracker column plays one note at a time: a note lasts until the next
// note of its column, or until a note-off (shown "==="). A layer recorded
// with chords has several columns, one per note held together.

// ── Rendering the effects ─────────────────────────────────────────────────────

/// Rounds a beat position to a billionth of a beat, so that positions
/// computed by adding ticks meet exactly.
double _tidy(double beat) => (beat * 1e9).roundToDouble() / 1e9;

/// A beat position counts as reached a hair early, so that rounding never
/// leaves a note one billionth of a beat outside its line.
const double _kEpsilon = 1e-7;

/// Whether [n] starts on the line of [e].
bool _startsOn(ClipNote n, TrackerEffect e) =>
    n.start >= e.beat - _kEpsilon && n.start < e.end - _kEpsilon;

/// Whether [n] is sounding at [beat] (struck before, not yet released).
bool _soundsAt(ClipNote n, double beat) =>
    n.start <= beat + _kEpsilon && n.end > beat + _kEpsilon;

/// The note [n] moved to [start] and ending at [end], everything else kept.
ClipNote _span(ClipNote n, double start, double end, {int? pitch}) => ClipNote(
      start: _tidy(start),
      length: _tidy(math.max(0, end - start)),
      pitch: (pitch ?? n.pitch).clamp(0, 127),
      velocity: n.velocity,
      channel: n.channel,
      offVelocity: n.offVelocity,
    );

/// The MIDI a layer plays: its [notes] and [others] events, changed by its
/// tracker [effects].
///
/// The effects that change notes are applied first, in the order a
/// tracker applies them: delays (EDx), glides (3xx, whose note is not
/// struck but reached), cuts (ECx), retriggers (E9x) and arpeggios (0xy).
/// Then the pitch and volume effects become a pitch bend and a volume
/// controller (CC 11, expression) sent on every tick. [bendRange] is how
/// many semitones a full bend reaches on the instrument: a glide further
/// than that stops at the edge.
///
/// A struck note starts in tune and at full volume again, as in a tracker,
/// so a slide never carries over to the next note.
List<TimestampedMidiEvent> renderTracker({
  required List<ClipNote> notes,
  required List<TimestampedMidiEvent> others,
  required List<TrackerEffect> effects,
  int bendRange = 2,
}) {
  if (effects.isEmpty) return joinNotes(notes, others);
  final lines = [...effects]..sort((a, b) => a.beat.compareTo(b.beat));
  var ns = [...notes]..sort((a, b) => a.start.compareTo(b.start));
  final glides = <TrackerEffect, int>{}; // glide line → target, in semitones
  for (final e in lines) {
    final command = e.command;
    if (command == TrackerCommand.noteDelay) ns = _delay(ns, e);
  }
  for (final e in lines) {
    if (e.command == TrackerCommand.glide) ns = _glide(ns, e, glides);
  }
  for (final e in lines) {
    ns = switch (e.command) {
      TrackerCommand.noteCut => _cut(ns, e),
      TrackerCommand.retrigger => _retrigger(ns, e),
      TrackerCommand.arpeggio => _arpeggio(ns, e),
      _ => ns,
    };
  }
  final curves = _Curves(ns, lines, glides, bendRange).render();
  return joinNotes(ns, [...others, ...curves]);
}

/// EDx: the notes struck on the line of [e] start x ticks later; they
/// still end where they did (a tick at least).
List<ClipNote> _delay(List<ClipNote> ns, TrackerEffect e) => [
      for (final n in ns)
        if (_startsOn(n, e))
          _span(n, n.start + e.value * e.tick,
              math.max(n.end, n.start + (e.value + 1) * e.tick))
        else
          n,
    ];

/// 3xx: the notes on the line of [e] are not struck. The note sounding
/// just before holds on until the last of them ends, and [glides] keeps
/// how far (in semitones) its pitch must travel to reach them.
List<ClipNote> _glide(
  List<ClipNote> ns,
  TrackerEffect e,
  Map<TrackerEffect, int> glides,
) {
  final targets = [for (final n in ns) if (_startsOn(n, e)) n];
  if (targets.isEmpty) return ns;
  final held = _heldBefore(ns, e.beat, targets);
  if (held == null) return ns; // nothing to glide from: struck as usual
  final end = targets.map((t) => t.end).fold(held.end, math.max);
  glides[e] = targets.last.pitch - held.pitch;
  return [
    for (final n in ns)
      if (identical(n, held))
        _span(n, n.start, end)
      else if (!targets.contains(n))
        n,
  ];
}

/// The note that sounds right before [beat], struck the latest: the one a
/// glide starts from. A note that ends exactly on [beat] counts, as a
/// tracker column holds its note until the next one.
ClipNote? _heldBefore(List<ClipNote> ns, double beat, List<ClipNote> skip) {
  ClipNote? best;
  for (final n in ns) {
    if (skip.contains(n) || n.start >= beat - _kEpsilon) continue;
    if (n.end < beat - _kEpsilon) continue;
    if (best == null || n.start >= best.start) best = n;
  }
  return best;
}

/// ECx: the notes sounding x ticks into the line of [e] stop there. EC0
/// silences the notes struck on the line.
List<ClipNote> _cut(List<ClipNote> ns, TrackerEffect e) {
  final at = _tidy(e.beat + e.value * e.tick);
  return [
    for (final n in ns)
      if (e.value == 0 && _startsOn(n, e))
        ...const <ClipNote>[]
      else if (_soundsAt(n, at) && n.start < at - _kEpsilon)
        _span(n, n.start, at)
      else
        n,
  ];
}

/// E9x: the notes sounding on the line of [e] are struck again every x
/// ticks of it.
List<ClipNote> _retrigger(List<ClipNote> ns, TrackerEffect e) {
  final every = e.value;
  if (every <= 0) return ns;
  final cuts = [
    for (var t = every; t < kTrackerTicksPerLine; t += every) _tidy(e.beat + t * e.tick),
  ];
  return [for (final n in ns) ..._splitAt(n, cuts)];
}

/// 0xy: on the line of [e], the notes sounding play their pitch, x
/// semitones above, y above, again and again, one per tick.
List<ClipNote> _arpeggio(List<ClipNote> ns, TrackerEffect e) {
  if (e.param == 0) return ns;
  final steps = [0, e.x, e.y];
  final ticks = [
    for (var t = 0; t <= kTrackerTicksPerLine; t++) _tidy(e.beat + t * e.tick),
  ];
  final out = <ClipNote>[];
  for (final n in ns) {
    if (n.end <= e.beat + _kEpsilon || n.start >= e.end - _kEpsilon) {
      out.add(n);
      continue;
    }
    final pieces = _splitAt(n, ticks);
    for (final p in pieces) {
      final t = ((p.start - e.beat) / e.tick + _kEpsilon).floor();
      final inLine = t >= 0 && t < kTrackerTicksPerLine;
      out.add(inLine ? _span(p, p.start, p.end, pitch: p.pitch + steps[t % 3]) : p);
    }
  }
  return out..sort((a, b) => a.start.compareTo(b.start));
}

/// [n] cut into pieces at each of [cuts] that falls strictly inside it:
/// each piece is a note struck again.
List<ClipNote> _splitAt(ClipNote n, List<double> cuts) {
  final inside = [
    for (final c in cuts)
      if (c > n.start + _kEpsilon && c < n.end - _kEpsilon) c,
  ];
  if (inside.isEmpty) return [n];
  final edges = [n.start, ...inside, n.end];
  return [
    for (var i = 0; i + 1 < edges.length; i++) _span(n, edges[i], edges[i + 1]),
  ];
}

/// The pitch bend and volume the effects of a layer draw over time, tick
/// by tick, as MIDI events.
class _Curves {
  final List<ClipNote> notes;
  final List<TrackerEffect> lines;
  final Map<TrackerEffect, int> glides;
  final int bendRange;

  /// The events made so far.
  final List<TimestampedMidiEvent> out = [];

  /// The channel the layer's notes were played on.
  late final int channel = notes.isEmpty ? 0 : notes.first.channel;

  /// Where the pitch stands, in semitones from the note sounding.
  double bend = 0;

  /// The volume, 0-64 as a tracker counts it.
  int volume = 64;

  /// The bend and volume last sent, so the same value is never sent twice.
  int? sentBend;
  int? sentVolume;

  /// Where a glide goes and how fast, in semitones and semitones per tick.
  double glideTarget = 0;
  double glideSpeed = 0;

  /// The vibrato's speed and depth (kept for a 400) and where its wave is.
  int vibratoSpeed = 0;
  int vibratoDepth = 0;
  int vibratoPhase = 0;

  _Curves(this.notes, this.lines, this.glides, this.bendRange);

  /// The events for every note struck and every effect line, in time order.
  List<TimestampedMidiEvent> render() {
    final starts = notes.map((n) => n.start).toSet().toList()..sort();
    var next = 0;
    for (final e in lines) {
      // Notes struck before (or on) this line start in tune and full.
      while (next < starts.length && starts[next] <= e.beat + _kEpsilon) {
        _strike(starts[next++]);
      }
      _line(e);
    }
    while (next < starts.length) {
      _strike(starts[next++]);
    }
    return [..._startInTune(), ...out];
  }

  /// A bend back in tune and the full volume at the start of the clip,
  /// when the effects change either: the loop comes round with whatever
  /// its end left, and its first note must not inherit it.
  List<TimestampedMidiEvent> _startInTune() => [
        if (sentBend != null)
          TimestampedMidiEvent(beatOffset: 0, status: 0xE0 | channel, data1: 0, data2: 64),
        if (sentVolume != null)
          TimestampedMidiEvent(beatOffset: 0, status: 0xB0 | channel, data1: 11, data2: 127),
      ];

  /// A note struck at [beat]: back in tune, at full volume.
  void _strike(double beat) {
    bend = 0;
    volume = 64;
    vibratoPhase = 0;
    _sendBend(beat, 0);
    _sendVolume(beat);
  }

  /// One effect line, tick after tick.
  void _line(TrackerEffect e) {
    final command = e.command;
    if (command == TrackerCommand.glide) _startGlide(e);
    if (command == TrackerCommand.vibrato) _startVibrato(e);
    for (var t = 0; t < kTrackerTicksPerLine; t++) {
      _tick(e, command, t, _tidy(e.beat + t * e.tick));
    }
    // After a vibrato the pitch settles where the slides left it.
    if (command == TrackerCommand.vibrato) _sendBend(_tidy(e.end), bend);
  }

  /// What one tick [t] of the line [e] does at [beat]. As in a tracker,
  /// slides move on every tick but the first; a volume set acts at once.
  void _tick(TrackerEffect e, TrackerCommand? command, int t, double beat) {
    final step = e.value / 16; // sixteenths of a semitone
    switch (command) {
      case TrackerCommand.slideUp when t > 0:
        bend = (bend + step).clamp(-bendRange.toDouble(), bendRange.toDouble());
        _sendBend(beat, bend);
      case TrackerCommand.slideDown when t > 0:
        bend = (bend - step).clamp(-bendRange.toDouble(), bendRange.toDouble());
        _sendBend(beat, bend);
      case TrackerCommand.glide when t > 0:
        bend = _toward(bend, glideTarget, glideSpeed);
        _sendBend(beat, bend);
      case TrackerCommand.vibrato:
        vibratoPhase += vibratoSpeed;
        _sendBend(beat, bend + _vibratoOffset());
      case TrackerCommand.volumeSlide when t > 0:
        volume = (volume + (e.x > 0 ? e.x : -e.y)).clamp(0, 64);
        _sendVolume(beat);
      case TrackerCommand.setVolume when t == 0:
        volume = e.value.clamp(0, 64);
        _sendVolume(beat);
      default:
        break;
    }
  }

  /// A glide line: where to and how fast (00: as fast as the last one).
  void _startGlide(TrackerEffect e) {
    final target = glides[e];
    if (target != null) {
      glideTarget = target.toDouble().clamp(-bendRange.toDouble(), bendRange.toDouble());
    }
    if (e.value > 0) glideSpeed = e.value / 16;
  }

  /// A vibrato line: its speed and depth, each 0 keeping the last one.
  void _startVibrato(TrackerEffect e) {
    if (e.x > 0) vibratoSpeed = e.x;
    if (e.y > 0) vibratoDepth = e.y;
  }

  /// How far the vibrato pulls the pitch now, in semitones: a sine of 64
  /// steps a cycle, whose peak is a depth of 8 for a semitone.
  double _vibratoOffset() =>
      math.sin(2 * math.pi * vibratoPhase / 64) * vibratoDepth / 8;

  /// [from] moved toward [to] by [speed] at most.
  static double _toward(double from, double to, double speed) {
    if (from < to) return math.min(to, from + speed);
    return math.max(to, from - speed);
  }

  /// Sends a pitch bend of [semitones] at [beat], unless it is the one
  /// already sent.
  void _sendBend(double beat, double semitones) {
    final ratio = (semitones / bendRange).clamp(-1.0, 1.0);
    final value = (8192 + (ratio * 8191).round()).clamp(0, 16383);
    if (value == (sentBend ?? 8192)) return; // in tune until a first bend
    sentBend = value;
    out.add(TimestampedMidiEvent(
      beatOffset: beat,
      status: 0xE0 | channel,
      data1: value & 0x7F,
      data2: value >> 7,
    ));
  }

  /// Sends the volume as the expression controller (CC 11) at [beat],
  /// unless it is the one already sent.
  void _sendVolume(double beat) {
    final value = (volume * 127 / 64).round().clamp(0, 127);
    if (value == (sentVolume ?? 127)) return; // full until a first change
    sentVolume = value;
    out.add(TimestampedMidiEvent(
      beatOffset: beat,
      status: 0xB0 | channel,
      data1: 11,
      data2: value,
    ));
  }
}

// ── Lines and columns ─────────────────────────────────────────────────────────

/// The notes of a layer laid out in tracker columns: [columns] holds, for
/// each column, the indexes in [notes] of its notes, in time order.
///
/// Each note goes to the first column free when it starts (its last note
/// over), so a melody stays in one column and a chord spreads over as many
/// as it has notes.
class TrackerLayout {
  /// The layer's notes, in time order.
  final List<ClipNote> notes;

  /// Each column's notes, as indexes in [notes].
  final List<List<int>> columns;

  TrackerLayout._(this.notes, this.columns);

  /// Lays out [notes] (in any order); there is always one column at least,
  /// and [minColumns] when more are asked for (a column the user added).
  factory TrackerLayout.of(List<ClipNote> notes, {int minColumns = 1}) {
    final sorted = [...notes]..sort((a, b) {
        final byStart = a.start.compareTo(b.start);
        return byStart != 0 ? byStart : a.pitch.compareTo(b.pitch);
      });
    final columns = <List<int>>[];
    for (final (i, n) in sorted.indexed) {
      final free = columns.indexWhere(
          (c) => sorted[c.last].end <= n.start + _kEpsilon);
      if (free >= 0) {
        columns[free].add(i);
      } else {
        columns.add([i]);
      }
    }
    while (columns.length < math.max(1, minColumns)) {
      columns.add([]);
    }
    return TrackerLayout._(sorted, columns);
  }

  /// The note of [column] struck on the line [from]-[to], if any.
  int? noteOn(int column, double from, double to) {
    for (final i in columns[column]) {
      final s = notes[i].start;
      if (s >= from - _kEpsilon && s < to - _kEpsilon) return i;
    }
    return null;
  }

  /// The note of [column] sounding at [beat] and struck before it.
  int? heldAt(int column, double beat) {
    for (final i in columns[column]) {
      final n = notes[i];
      if (n.start < beat - _kEpsilon && n.end > beat + _kEpsilon) return i;
    }
    return null;
  }

  /// Whether a note of [column] is released on the line [from]-[to] with
  /// no note of the column struck where it ends: the line shows "===".
  /// A note released at the very end of the clip shows nothing.
  bool releasedOn(int column, double from, double to, double clipLength) {
    for (final i in columns[column]) {
      final end = notes[i].end;
      if (end < from - _kEpsilon || end >= to - _kEpsilon) continue;
      if (end >= clipLength - _kEpsilon) continue;
      final struck = columns[column].any(
          (j) => (notes[j].start - end).abs() < _kEpsilon);
      if (!struck) return true;
    }
    return false;
  }

  /// Where the next note of [column] after [beat] starts, or null.
  double? nextStart(int column, double beat) {
    for (final i in columns[column]) {
      if (notes[i].start > beat + _kEpsilon) return notes[i].start;
    }
    return null;
  }
}

/// A note written in [column] on the line starting at [beat] ([length]
/// beats long), with [pitch] and [velocity]; returns the layer's notes
/// after it.
///
/// A note already struck there takes the new pitch (and the velocity, when
/// one is given). Otherwise the new note cuts the one ringing in the
/// column and lasts as long as that one would have, or, on a silent line,
/// until the column's next note or the end of the clip, as a tracker note
/// rings until something stops it.
List<ClipNote> trackerWriteNote(
  TrackerLayout layout, {
  required int column,
  required double beat,
  required double length,
  required double clipLength,
  required int pitch,
  int? velocity,
  int channel = 0,
}) {
  final notes = [...layout.notes];
  final here = layout.noteOn(column, beat, beat + length);
  if (here != null) {
    final n = notes[here];
    notes[here] = ClipNote(
      start: n.start,
      length: n.length,
      pitch: pitch,
      velocity: velocity ?? n.velocity,
      channel: n.channel,
      offVelocity: n.offVelocity,
    );
    return notes;
  }
  final held = layout.heldAt(column, beat);
  final end = held != null
      ? notes[held].end
      : (layout.nextStart(column, beat) ?? clipLength);
  if (held != null) notes[held] = _span(notes[held], notes[held].start, beat);
  notes.add(ClipNote(
    start: _tidy(beat),
    length: _tidy(end - beat),
    pitch: pitch,
    velocity: velocity ?? 100,
    channel: held != null ? notes[held].channel : channel,
  ));
  return notes;
}

/// A note-off ("===") written in [column] on the line starting at [beat]:
/// a note struck there is taken away, and the note ringing in the column
/// stops at the line.
List<ClipNote> trackerWriteOff(
  TrackerLayout layout, {
  required int column,
  required double beat,
  required double length,
}) {
  final notes = [...layout.notes];
  final here = layout.noteOn(column, beat, beat + length);
  final held = layout.heldAt(column, beat);
  if (held != null) notes[held] = _span(notes[held], notes[held].start, beat);
  if (here != null) notes.removeAt(here);
  return notes;
}

/// Empties the note part of [column] on the line starting at [beat]:
/// - a note struck there goes, and the note before it in the column, if it
///   ran up to it, rings on in its place;
/// - a note-off there goes, and the note it stopped rings on until the
///   column's next note or the end of the clip.
List<ClipNote> trackerClearNote(
  TrackerLayout layout, {
  required int column,
  required double beat,
  required double length,
  required double clipLength,
}) {
  final notes = [...layout.notes];
  final here = layout.noteOn(column, beat, beat + length);
  if (here != null) {
    final gone = notes[here];
    for (final i in layout.columns[column]) {
      if (i == here || (notes[i].end - gone.start).abs() > _kEpsilon) continue;
      notes[i] = _span(notes[i], notes[i].start, gone.end);
    }
    notes.removeAt(here);
    return notes;
  }
  for (final i in layout.columns[column]) {
    final end = notes[i].end;
    if (end < beat - _kEpsilon || end >= beat + length - _kEpsilon) continue;
    final next = layout.nextStart(column, notes[i].start) ?? clipLength;
    notes[i] = _span(notes[i], notes[i].start, next);
  }
  return notes;
}

/// The velocity of the note struck in [column] on the line starting at
/// [beat] set to [velocity]; nothing changes on a line with no note.
List<ClipNote> trackerSetVelocity(
  TrackerLayout layout, {
  required int column,
  required double beat,
  required double length,
  required int velocity,
}) {
  final notes = [...layout.notes];
  final here = layout.noteOn(column, beat, beat + length);
  if (here == null) return notes;
  final n = notes[here];
  notes[here] = ClipNote(
    start: n.start,
    length: n.length,
    pitch: n.pitch,
    velocity: velocity.clamp(1, 127),
    channel: n.channel,
    offVelocity: n.offVelocity,
  );
  return notes;
}

/// The effect written on the line starting at [beat], if any.
TrackerEffect? trackerEffectOn(List<TrackerEffect> effects, double beat, double length) {
  for (final e in effects) {
    if (e.beat >= beat - _kEpsilon && e.beat < beat + length - _kEpsilon) return e;
  }
  return null;
}

/// [effects] with the line starting at [beat] set to [effect] (null: the
/// line's effect taken away), sorted by beat.
List<TrackerEffect> trackerSetEffect(
  List<TrackerEffect> effects, {
  required double beat,
  required double length,
  required TrackerEffect? effect,
}) {
  final kept = [
    for (final e in effects)
      if (e.beat < beat - _kEpsilon || e.beat >= beat + length - _kEpsilon) e,
  ];
  if (effect != null) kept.add(effect);
  return kept..sort((a, b) => a.beat.compareTo(b.beat));
}

/// Converts a tracker volume (0-64, hex 00-40) to a MIDI velocity and back.
int trackerVolumeToVelocity(int volume) => (volume.clamp(0, 64) * 127 / 64).round().clamp(1, 127);

/// The tracker volume (0-64) a MIDI [velocity] shows as.
int trackerVelocityToVolume(int velocity) => (velocity.clamp(0, 127) * 64 / 127).round();

/// The name of [pitch] as a tracker writes it: three characters, the
/// note, a dash or a sharp, the octave ("C-4", "F#3"), middle C being C-4.
String trackerNoteName(int pitch) {
  const names = ['C-', 'C#', 'D-', 'D#', 'E-', 'F-', 'F#', 'G-', 'G#', 'A-', 'A#', 'B-'];
  final octave = pitch ~/ 12 - 1;
  return '${names[pitch % 12]}${octave < 0 ? '-' : octave}';
}
