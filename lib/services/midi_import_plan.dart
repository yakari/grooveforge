/// Turns a MIDI file ([MidiFile]) into what the looper can play: voices
/// (one per instrument of the file), the song cut into blocks of 4 or 8
/// bars, and blocks that play the same notes gathered into parts (A, B,
/// C…), each part one clip per voice.
///
/// Pure: nothing here touches the rack, the looper or the transport. The
/// import screen shows a [MidiImportPlan] and the player's choices, then
/// `applyMidiImport` builds the project from them.
library;

import '../models/chip_model.dart';
import '../models/loop_track.dart';
import '../models/sequencer.dart';
import 'midi_file_reader.dart';

/// One instrument of the file: the notes and controllers of one channel of
/// one track. A format 0 file gives one voice per channel; a format 1 file
/// one per track, split again when a track plays on several channels.
class MidiImportVoice {
  /// The track's name in the file, or null.
  final String? name;

  /// The channel it plays on in the file, 0-15; 9 is the drums (channel 10
  /// of a score).
  final int channel;

  /// The General MIDI program (0-127) its first program change asks for:
  /// which instrument it is (0 piano, 33 bass, 48 strings…). 0 when the
  /// file names none.
  final int program;

  /// Its notes, in beats from the start of the song.
  final List<ClipNote> notes;

  /// Its other events (controllers, pitch bend, pressure), in beats from
  /// the start of the song. Program changes are left out: the instrument
  /// is chosen once, on the import screen.
  final List<TimestampedMidiEvent> others;

  /// Creates a voice.
  const MidiImportVoice({
    required this.name,
    required this.channel,
    required this.program,
    required this.notes,
    required this.others,
  });

  /// Whether this is the drum channel, whose notes are drum sounds rather
  /// than pitches.
  bool get isDrums => channel == 9;

  /// The same voice playing [notes].
  MidiImportVoice withNotes(List<ClipNote> notes) => MidiImportVoice(
        name: name,
        channel: channel,
        program: program,
        notes: notes,
        others: others,
      );
}

/// What a file becomes: its tempo and meter, its voices, and its song form
/// as a list of blocks, each naming its part.
class MidiImportPlan {
  /// Tempo, in beats per minute, a beat being one count of the meter.
  final double bpm;

  /// Beats in a bar (the meter's numerator).
  final int beatsPerBar;

  /// The note value of a beat (4 for a quarter note, 8 for an eighth).
  final int beatUnit;

  /// Whether the file changes tempo later on: only the first tempo is
  /// kept, the notes keeping their place in the bars.
  final bool tempoChanges;

  /// Whether the file changes meter later on: only the first one is kept.
  final bool meterChanges;

  /// The instruments, in file order. Voices with no note are left out.
  final List<MidiImportVoice> voices;

  /// Length of the song, in bars.
  final int totalBars;

  /// Longest block, in bars (4 or 8, as chosen); the last block can be
  /// shorter.
  final int barsPerBlock;

  /// For each block of the song, in order, the index of its part: blocks
  /// where every voice plays the same notes share one.
  final List<int> blockParts;

  /// For each block, its length in bars.
  final List<int> blockBars;

  const MidiImportPlan._({
    required this.bpm,
    required this.beatsPerBar,
    required this.beatUnit,
    required this.tempoChanges,
    required this.meterChanges,
    required this.voices,
    required this.totalBars,
    required this.barsPerBlock,
    required this.blockParts,
    required this.blockBars,
  });

  /// The same plan with [voices] in place of its own (as many, in the same
  /// order): the notes fitted to a machine's voices, the blocks and parts
  /// unchanged.
  MidiImportPlan withVoices(List<MidiImportVoice> voices) => MidiImportPlan._(
        bpm: bpm,
        beatsPerBar: beatsPerBar,
        beatUnit: beatUnit,
        tempoChanges: tempoChanges,
        meterChanges: meterChanges,
        voices: voices,
        totalBars: totalBars,
        barsPerBlock: barsPerBlock,
        blockParts: blockParts,
        blockBars: blockBars,
      );

  /// How many parts the blocks share.
  int get partCount => blockParts.isEmpty ? 0 : blockParts.reduce(_max) + 1;

  /// Length of the whole song, in beats.
  double get totalBeats => (totalBars * beatsPerBar).toDouble();

  /// The first block of part [part]: the one its clips are taken from.
  int firstBlockOf(int part) => blockParts.indexOf(part);

  /// Where block [block] starts, in beats from the start of the song.
  double blockStart(int block) {
    var bars = 0;
    for (var i = 0; i < block; i++) {
      bars += blockBars[i];
    }
    return (bars * beatsPerBar).toDouble();
  }

  /// Length of block [block], in beats.
  double blockLength(int block) => (blockBars[block] * beatsPerBar).toDouble();

  /// What voice [voice] plays in part [part], as loop events from the
  /// part's start: the notes of the part's first block (every block of the
  /// part plays the same ones), a note held past the block's end ending
  /// there.
  List<TimestampedMidiEvent> partEvents(int voice, int part) {
    final block = firstBlockOf(part);
    if (block < 0) return const [];
    return _slice(voices[voice], blockStart(block), blockLength(block));
  }

  /// What voice [voice] plays over the whole song, from its start: the
  /// clip of the Free column when the import keeps the project's form.
  List<TimestampedMidiEvent> songEvents(int voice) =>
      _slice(voices[voice], 0, totalBeats);
}

/// The larger of two ints, for [List.reduce].
int _max(int a, int b) => a > b ? a : b;

/// The events of [voice] from [start] for [length] beats, moved to start
/// at 0: notes starting in the span (cut at its end), and the other events
/// in it.
List<TimestampedMidiEvent> _slice(
  MidiImportVoice voice,
  double start,
  double length,
) {
  final end = start + length;
  final notes = [
    for (final n in voice.notes)
      if (_inSpan(n.start, start, end))
        ClipNote(
          start: n.start - start,
          length: _cut(n, start, end),
          pitch: n.pitch,
          velocity: n.velocity,
          channel: n.channel,
          offVelocity: n.offVelocity,
        ),
  ];
  final others = [
    for (final e in voice.others)
      if (_inSpan(e.beatOffset, start, end))
        TimestampedMidiEvent(
          beatOffset: e.beatOffset - start,
          status: e.status,
          data1: e.data1,
          data2: e.data2,
        ),
  ];
  return joinNotes(notes, others);
}

/// Half a tick of a 960-per-quarter file: how far a time may stray and
/// still count as being on a boundary (files rounded from other units).
const double _kEdge = 1 / 1920;

/// Whether [beat] falls in the span from [start] to [end] (end left out).
bool _inSpan(double beat, double start, double end) =>
    beat >= start - _kEdge && beat < end - _kEdge;

/// The length of [note] once cut at [end]: the loop silences what is
/// still held when it starts again.
double _cut(ClipNote note, double start, double end) {
  final over = note.end - end;
  return over > 0 ? note.length - over : note.length;
}

/// Reads [file] into a plan whose blocks are [barsPerBlock] bars long.
///
/// Times: a tick is 1/[MidiFile.division] of a quarter note; the plan
/// counts in beats of the file's first meter (a quarter in 4/4, an eighth
/// in 6/8), so the bar lines fall where the file put them. The first
/// tempo is kept for the whole song.
MidiImportPlan planMidiImport(MidiFile file, {int barsPerBlock = 8}) {
  final meter = _firstMeter(file);
  // Beats of the meter in one quarter note: 1 in x/4, 2 in x/8.
  final beatsPerQuarter = meter.denominator / 4;
  final beatsPerTick = beatsPerQuarter / file.division;
  final voices = _readVoices(file, beatsPerTick);
  final totalBars = _barsOf(voices, meter.numerator);
  final blockBars = [
    for (var bar = 0; bar < totalBars; bar += barsPerBlock)
      totalBars - bar < barsPerBlock ? totalBars - bar : barsPerBlock,
  ];
  return MidiImportPlan._(
    bpm: _firstTempo(file).quarterBpm * beatsPerQuarter,
    beatsPerBar: meter.numerator,
    beatUnit: meter.denominator,
    tempoChanges: _changes(file.tempos.map((t) => t.microsPerQuarter)),
    meterChanges:
        _changes(file.meters.map((m) => m.numerator * 100 + m.denominator)),
    voices: voices,
    totalBars: totalBars,
    barsPerBlock: barsPerBlock,
    blockParts: _shareParts(voices, blockBars, meter.numerator),
    blockBars: blockBars,
  );
}

/// The file's first meter, 4/4 when it gives none.
MidiMeter _firstMeter(MidiFile file) =>
    file.meters.isEmpty ? const MidiMeter(0, 4, 4) : file.meters.first;

/// The file's first tempo, 120 BPM when it gives none.
MidiTempo _firstTempo(MidiFile file) =>
    file.tempos.isEmpty ? const MidiTempo(0, 500000) : file.tempos.first;

/// Whether [values] (one per change, in time order) hold more than one
/// distinct value: files often repeat the same tempo at every section.
bool _changes(Iterable<int> values) => values.toSet().length > 1;

/// Length of the song in whole bars: up to the end of the last note or
/// event, at least one bar.
int _barsOf(List<MidiImportVoice> voices, int beatsPerBar) {
  var last = 0.0;
  for (final v in voices) {
    for (final n in v.notes) {
      if (n.end > last) last = n.end;
    }
    for (final e in v.others) {
      if (e.beatOffset > last) last = e.beatOffset;
    }
  }
  final bars = ((last - _kEdge) / beatsPerBar).ceil();
  return bars < 1 ? 1 : bars;
}

// ── Voices ────────────────────────────────────────────────────────────────────

/// Splits the file's tracks into voices, one per channel of each track,
/// in file order; voices with no note are dropped (a tempo track, a
/// channel that only sets controllers).
List<MidiImportVoice> _readVoices(MidiFile file, double beatsPerTick) {
  final voices = <MidiImportVoice>[];
  for (final track in file.tracks) {
    final channels = <int>{for (final e in track.events) e.channel};
    for (final channel in channels.toList()..sort()) {
      final voice = _voiceOf(track, channel, beatsPerTick);
      if (voice.notes.isNotEmpty) voices.add(voice);
    }
  }
  return voices;
}

/// The voice of [channel] in [track].
MidiImportVoice _voiceOf(MidiFileTrack track, int channel, double beatsPerTick) {
  final events = [
    for (final e in track.events)
      if (e.channel == channel)
        TimestampedMidiEvent(
          beatOffset: e.tick * beatsPerTick,
          status: e.status,
          data1: e.data1,
          data2: e.data2,
        ),
  ];
  final programs = events.where((e) => e.status & 0xF0 == 0xC0);
  // Notes paired with their note-offs as the looper pairs them; program
  // changes taken out of the rest.
  final split = splitNotes(events, null);
  return MidiImportVoice(
    name: track.name?.isEmpty ?? true ? null : track.name,
    channel: channel,
    program: programs.isEmpty ? 0 : programs.first.data1,
    notes: split.notes,
    others: [
      for (final e in split.others)
        if (e.status & 0xF0 != 0xC0) e,
    ],
  );
}

// ── Parts ─────────────────────────────────────────────────────────────────────

/// The part of each block (lengths in [blockBars]): blocks whose every
/// voice plays the same notes (same starts, pitches and lengths) share
/// one, in order of first appearance; any difference, even of one note,
/// makes a part of its own.
List<int> _shareParts(
  List<MidiImportVoice> voices,
  List<int> blockBars,
  int beatsPerBar,
) {
  final partOf = <String, int>{};
  final parts = <int>[];
  var start = 0.0;
  for (final bars in blockBars) {
    final end = start + bars * beatsPerBar;
    final print = _fingerprint(voices, bars, start, end);
    parts.add(partOf.putIfAbsent(print, () => partOf.length));
    start = end;
  }
  return parts;
}

/// What the span from [start] to [end] plays, written as text so two
/// blocks can be compared: its length in [bars], then each voice's notes
/// in order.
String _fingerprint(
  List<MidiImportVoice> voices,
  int bars,
  double start,
  double end,
) {
  final text = StringBuffer('$bars');
  for (final (i, voice) in voices.indexed) {
    text.write('|$i');
    for (final n in voice.notes) {
      if (!_inSpan(n.start, start, end)) continue;
      text.write(';${_grid(n.start - start)},${n.pitch},'
          '${_grid(_cut(n, start, end))}');
    }
  }
  return text.toString();
}

/// [beats] rounded to the nearest 1/480 of a beat, so two blocks played
/// alike compare alike despite the rounding of their times.
int _grid(double beats) => (beats * 480).round();

/// The name of the [index]th part: A to Z, then AA, AB…
String partLetter(int index) {
  final letter = String.fromCharCode(0x41 + index % 26);
  return index < 26 ? letter : '${partLetter(index ~/ 26 - 1)}$letter';
}

// ── Chip-ify ─────────────────────────────────────────────────────────────────

/// A Chip sound for a voice: which chip, and which of its presets.
typedef ChipSound = ({ChipModel model, String presetId});

/// The Chip sound proposed for [voice] by "Chip-ify": the drums go to the
/// 2A03's kit; the other voices by General MIDI family (programs come in
/// families of eight: pianos, basses, strings…). Leads and reeds take the
/// 2A03's pulse lead, basses its triangle, pads and strings the YM2612's
/// FM voices, as the spec lays out.
ChipSound chipSoundFor(MidiImportVoice voice) {
  if (voice.isDrums) return (model: ChipModel.nes2a03, presetId: 'drums');
  const nes = ChipModel.nes2a03;
  const fm = ChipModel.ym2612;
  return switch (voice.program ~/ 8) {
    0 => (model: fm, presetId: 'fm_piano'), // pianos
    1 => (model: fm, presetId: 'fm_vibes'), // bells, mallets
    2 => (model: fm, presetId: 'fm_organ'), // organs
    3 => (model: fm, presetId: 'fm_guitar'), // guitars
    4 => (model: nes, presetId: 'bass'), // basses: the triangle
    5 => (model: fm, presetId: 'fm_strings'), // strings
    6 => (model: fm, presetId: 'fm_strings'), // ensembles, choirs
    7 => (model: fm, presetId: 'fm_brass'), // brass
    8 => (model: nes, presetId: 'lead'), // reeds
    9 => (model: nes, presetId: 'lead_soft'), // pipes, flutes
    10 => (model: nes, presetId: 'lead'), // synth leads
    11 => (model: fm, presetId: 'fm_pad'), // synth pads
    12 => (model: fm, presetId: 'fm_metal'), // synth effects
    13 => (model: fm, presetId: 'fm_guitar'), // plucked folk instruments
    14 => (model: fm, presetId: 'fm_bell'), // tuned percussion
    _ => (model: nes, presetId: 'laser'), // sound effects
  };
}
