import '../models/chord_bar.dart';
import '../models/chord_detector.dart';
import '../models/chord_symbol.dart';
import '../models/loop_track.dart';

/// Share of a half bar a note must sound for to count as part of the chord.
/// Shorter notes are passing notes, melody or ornaments, not harmony.
const double kChordNoteMinShare = 0.25;

/// One note of a loop, from its note-on to its note-off, in loop beats.
class _NoteSpan {
  final int note;
  final double start;
  final double end;

  const _NoteSpan(this.note, this.start, this.end);
}

/// Reads the chords a loop plays, as a chord grid of whole bars.
///
/// Each bar is looked at in two halves. In each half, the notes that sound
/// long enough (see [kChordNoteMinShare]) are named as a chord by
/// [ChordDetector]. When both halves give the same chord the bar holds one
/// chord, otherwise two. A half with no recognisable chord is left empty,
/// which a chart reads as "hold the chord before".
///
/// [events] are the loop's MIDI events (beat offsets from the loop start),
/// [loopBeats] its length and [beatsPerBar] the length of a bar in beats.
/// This is a first draft for the user to correct, never a final answer:
/// voicings are ambiguous, and a bass note under a chord may change its
/// name.
List<ChordBar> chordsFromEvents(
  List<TimestampedMidiEvent> events, {
  required double loopBeats,
  required double beatsPerBar,
}) {
  if (loopBeats <= 0 || beatsPerBar <= 0) return const [];
  final spans = _noteSpans(events, loopBeats);
  final barCount = (loopBeats / beatsPerBar).round().clamp(1, 1024);
  final half = beatsPerBar / 2;
  return [
    for (var bar = 0; bar < barCount; bar++)
      _barOf(
        _chordIn(spans, bar * beatsPerBar, half),
        _chordIn(spans, bar * beatsPerBar + half, half),
      ),
  ];
}

/// A bar holding [first] then [second]: one slot when they are the same.
ChordBar _barOf(String? first, String? second) {
  if (first == second || second == null) return ChordBar(slots: [first]);
  return ChordBar(slots: [first, second]);
}

/// Pairs each note-on with its note-off. A note still held at the loop's
/// end lasts to the end.
List<_NoteSpan> _noteSpans(List<TimestampedMidiEvent> events, double end) {
  final sorted = [...events]
    ..sort((a, b) => a.beatOffset.compareTo(b.beatOffset));
  final open = <int, double>{}; // note → start beat
  final spans = <_NoteSpan>[];
  for (final e in sorted) {
    final type = e.status & 0xF0;
    final isOn = type == 0x90 && e.data2 > 0;
    final isOff = type == 0x80 || (type == 0x90 && e.data2 == 0);
    if (isOn) {
      open[e.data1] ??= e.beatOffset;
    } else if (isOff) {
      final start = open.remove(e.data1);
      if (start != null) spans.add(_NoteSpan(e.data1, start, e.beatOffset));
    }
  }
  open.forEach((note, start) => spans.add(_NoteSpan(note, start, end)));
  return spans;
}

/// The chord the notes of [spans] make between [from] and [from] + [length],
/// as chord-chart text, or null.
String? _chordIn(List<_NoteSpan> spans, double from, double length) {
  final to = from + length;
  // How long each pitch class sounds in the window; the lowest note played
  // of each pitch class is kept, so the bass of the chord is preserved.
  final heard = <int, double>{};
  final lowest = <int, int>{};
  for (final s in spans) {
    final overlap = (s.end < to ? s.end : to) - (s.start > from ? s.start : from);
    if (overlap <= 0) continue;
    final pc = s.note % 12;
    heard[pc] = (heard[pc] ?? 0) + overlap;
    final low = lowest[pc];
    if (low == null || s.note < low) lowest[pc] = s.note;
  }
  final notes = <int>{
    for (final e in heard.entries)
      if (e.value >= length * kChordNoteMinShare) lowest[e.key]!,
  };
  final match = ChordDetector.identifyChord(notes);
  return match == null ? null : chordTextOf(match);
}

/// [match]'s name as chord-chart text that [ChordSymbol] reads.
///
/// The detector writes extensions in brackets, comma-separated
/// (`C(add9)/G`, `G7(b9,#11)`). When the chart parser does not accept that
/// spelling, the extensions are dropped and the plain chord is kept: a
/// simpler chord the user can enrich beats an unreadable one.
String chordTextOf(ChordMatch match) {
  final name = match.name;
  if (ChordSymbol.isValid(name)) return name;
  final slash = name.indexOf('/');
  final bass = slash < 0 ? '' : name.substring(slash);
  final bracket = name.indexOf('(');
  final core = bracket < 0
      ? (slash < 0 ? name : name.substring(0, slash))
      : name.substring(0, bracket);
  // The detector's own spelling of the core triad/seventh (`mMaj7`) may not
  // be a chart spelling either: fall back to the triad alone.
  for (final candidate in ['$core$bass', core, _triadOf(match)]) {
    if (ChordSymbol.isValid(candidate)) return candidate;
  }
  return _triadOf(match);
}

/// The plain major or minor triad on [match]'s root.
String _triadOf(ChordMatch match) {
  const names = ['C', 'C#', 'D', 'Eb', 'E', 'F', 'F#', 'G', 'Ab', 'A', 'Bb', 'B'];
  return '${names[match.rootPc]}${match.isMinor ? 'm' : ''}';
}
