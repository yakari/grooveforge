import 'drum_song_form.dart';
import 'loop_track.dart';
import 'song_part.dart';
import 'tracker_effect.dart';

// The MIDI Looper / Sequencer's own vocabulary, laid over the looper's loops.
//
// - A *track* is one instrument of the rack (its slot id).
// - A *clip* is what that track plays in one part of the song form (verse,
//   chorus…), or in the free column, which plays all along.
// - A *layer* is one recording pass inside a clip: the looper's [LoopTrack].
//   Overdubbing on the same cell adds a layer; each one can be muted alone.
// - A *note* is a note-on and its note-off, put together so editors can show
//   and change it as one bar on a piano roll.
//
// While the music plays, the engine still works on [LoopTrack]s and their raw
// MIDI events: the clip structure is a grouping of them, and the project
// file stores it with notes rather than events (see [encodeSequencerTracks]).

// ── Notes ─────────────────────────────────────────────────────────────────────

/// One note of a clip layer: where it starts, how long it lasts, its pitch
/// and how hard it was played. Times are in beats from the start of the loop.
class ClipNote {
  /// Where the note starts, in beats from the start of the loop.
  final double start;

  /// How long the note is held, in beats.
  final double length;

  /// MIDI note number (60 = middle C).
  final int pitch;

  /// Note-on velocity, 1-127: how hard the key was struck.
  final int velocity;

  /// MIDI channel the note was recorded on, 0-15. Kept so the loop replays
  /// exactly what was played; the instrument it plays on picks its own.
  final int channel;

  /// Note-off velocity (how fast the key was released). Almost always 0.
  final int offVelocity;

  const ClipNote({
    required this.start,
    required this.length,
    required this.pitch,
    required this.velocity,
    this.channel = 0,
    this.offVelocity = 0,
  });

  /// Where the note ends, in beats from the start of the loop.
  double get end => _tidy(start + length);

  /// The note in the project file. Channel and release velocity are left
  /// out in the usual case (0) to keep files short.
  Map<String, dynamic> toJson() => {
        'start': start,
        'length': length,
        'pitch': pitch,
        'velocity': velocity,
        if (channel != 0) 'channel': channel,
        if (offVelocity != 0) 'offVelocity': offVelocity,
      };

  /// Reads a note written by [toJson].
  factory ClipNote.fromJson(Map<String, dynamic> json) => ClipNote(
        start: (json['start'] as num).toDouble(),
        length: (json['length'] as num).toDouble(),
        pitch: json['pitch'] as int,
        velocity: json['velocity'] as int,
        channel: (json['channel'] as int?) ?? 0,
        offVelocity: (json['offVelocity'] as int?) ?? 0,
      );
}

/// A layer's MIDI events once split into [notes] and everything else.
///
/// [others] keeps, as raw events, what is not a whole note: controllers
/// (sustain pedal, modulation…), pitch bends, aftertouch, and a note-off
/// whose note-on came before the recording started.
class NoteSplit {
  /// The notes, in the order they start.
  final List<ClipNote> notes;

  /// Every event that is not part of a note, in time order.
  final List<TimestampedMidiEvent> others;

  const NoteSplit(this.notes, this.others);
}

/// Rounds a beat position to a billionth of a beat, so that a note's end
/// computed as `start + length` equals the start of the note it touches.
/// Without it, 0.1 + 0.2 lands just past 0.3 and the note-off would sound
/// after the next note-on of the same key, cutting it short.
double _tidy(double beat) => (beat * 1e9).roundToDouble() / 1e9;

/// Whether [e] starts a note (a note-on with a velocity above 0).
bool _isNoteOn(TimestampedMidiEvent e) =>
    (e.status & 0xF0) == 0x90 && e.data2 > 0;

/// Whether [e] ends a note: a note-off, or a note-on at velocity 0, which
/// MIDI treats as the same thing.
bool _isNoteOff(TimestampedMidiEvent e) =>
    (e.status & 0xF0) == 0x80 || ((e.status & 0xF0) == 0x90 && e.data2 == 0);

/// Splits a layer's recorded [events] into notes and other events.
///
/// Each note-on is paired with the next note-off of the same key on the
/// same channel (first pressed, first released when a key is struck twice
/// before being let go). A note-on still held when the loop ends lasts until
/// [loopLength], as the looper silences it there; with no known length it
/// ends on the last event of the layer.
NoteSplit splitNotes(
  List<TimestampedMidiEvent> events,
  double? loopLength,
) {
  // List.sort is not stable: events on the same beat keep their order by
  // their position in the recording.
  final ordered = [
    for (final e in (events.indexed.toList()
      ..sort((a, b) {
        final byBeat = a.$2.beatOffset.compareTo(b.$2.beatOffset);
        return byBeat != 0 ? byBeat : a.$1.compareTo(b.$1);
      })))
      e.$2,
  ];
  // Open note-ons by key, each with its rank in [ordered]; notes keep that
  // rank so the ones starting together stay in the order they were played.
  final open = <int, List<(int, TimestampedMidiEvent)>>{};
  final notes = <(int, ClipNote)>[];
  final others = <TimestampedMidiEvent>[];

  for (final (rank, e) in ordered.indexed) {
    final key = ((e.status & 0x0F) << 7) | (e.data1 & 0x7F);
    if (_isNoteOn(e)) {
      (open[key] ??= []).add((rank, e));
      continue;
    }
    final waiting = _isNoteOff(e) ? open[key] : null;
    if (waiting == null || waiting.isEmpty) {
      // A controller, or a note-off whose note-on was never recorded.
      others.add(e);
      continue;
    }
    final (onRank, on) = waiting.removeAt(0);
    notes.add((onRank, _noteFrom(on, e.beatOffset, e.data2)));
  }

  // Notes still held at the end of the loop.
  final lastBeat = ordered.isEmpty ? 0.0 : ordered.last.beatOffset;
  final end = loopLength ?? lastBeat;
  for (final waiting in open.values) {
    for (final (onRank, on) in waiting) {
      final stop = end < on.beatOffset ? on.beatOffset : end;
      notes.add((onRank, _noteFrom(on, stop, 0)));
    }
  }
  // The note-on's rank orders by start time, ties included.
  notes.sort((a, b) => a.$1.compareTo(b.$1));
  return NoteSplit([for (final (_, n) in notes) n], others);
}

/// Builds the note that [on] starts and that ends at [offBeat].
ClipNote _noteFrom(TimestampedMidiEvent on, double offBeat, int offVelocity) =>
    ClipNote(
      start: on.beatOffset,
      length: _tidy(offBeat - on.beatOffset),
      pitch: on.data1,
      velocity: on.data2,
      channel: on.status & 0x0F,
      offVelocity: offVelocity,
    );

/// Turns [notes] and [others] back into the raw events the looper plays,
/// sorted by time.
///
/// When several events fall on the same beat, notes that end there are
/// released first, then the other events, then new notes start, and a note
/// of no length at all ends last: a key played twice in a row is struck
/// again rather than cut.
List<TimestampedMidiEvent> joinNotes(
  List<ClipNote> notes,
  List<TimestampedMidiEvent> others,
) {
  // Each event carries its rank among events on the same beat.
  final ranked = <(TimestampedMidiEvent, int)>[
    for (final e in others) (e, 1),
  ];
  for (final n in notes) {
    final start = _tidy(n.start);
    ranked.add((
      TimestampedMidiEvent(
        beatOffset: start,
        status: 0x90 | n.channel,
        data1: n.pitch,
        data2: n.velocity,
      ),
      2,
    ));
    ranked.add((
      TimestampedMidiEvent(
        beatOffset: n.end,
        status: 0x80 | n.channel,
        data1: n.pitch,
        data2: n.offVelocity,
      ),
      n.end > start ? 0 : 3,
    ));
  }
  // List.sort is not stable: the original position breaks the last ties.
  final indexed = ranked.indexed.toList()
    ..sort((a, b) {
      final byBeat = a.$2.$1.beatOffset.compareTo(b.$2.$1.beatOffset);
      if (byBeat != 0) return byBeat;
      final byRank = a.$2.$2.compareTo(b.$2.$2);
      return byRank != 0 ? byRank : a.$1.compareTo(b.$1);
    });
  return [for (final entry in indexed) entry.$2.$1];
}

// ── Tracks and clips over the looper's loops ──────────────────────────────────

/// One clip: what one track plays in one part of the song form. Its layers
/// are the looper's recording passes on that cell, oldest first.
class SequencerClip {
  /// The part of the song this clip plays in, or null for the free column.
  final SongPart? part;

  /// The recording passes that make up the clip, oldest first.
  final List<LoopTrack> layers;

  /// The one block of the song this clip plays in, when that block was
  /// detached from its part ([LoopTrack.blockId]); null for the clip of the
  /// whole part, played by every block of it that is not detached.
  final String? blockId;

  SequencerClip(this.part, this.layers, {this.blockId});

  /// Whether this clip belongs to one detached block only.
  bool get detached => blockId != null;
}

/// One track: an instrument of the rack and its clips, one per part.
class SequencerTrack {
  /// Rack slot id of the instrument the track plays on. Null, or the id of
  /// a slot that is gone, for a track that has lost its instrument: it is
  /// kept, silent, until it is given another one.
  final String? slotId;

  /// The track's clips, in the order they were first recorded.
  final List<SequencerClip> clips;

  SequencerTrack(this.slotId, this.clips);

  /// The clip of [part] (null: the free column), if the track has one:
  /// the one its blocks share, never a detached block's.
  SequencerClip? clipFor(SongPart? part) =>
      clips.where((c) => c.part == part && !c.detached).firstOrNull;

  /// The clip of the detached block [blockId], if that block is detached
  /// on this track.
  SequencerClip? detachedClip(String blockId) =>
      clips.where((c) => c.blockId == blockId).firstOrNull;

  /// The clip the block [block] plays on this track: its own when it is
  /// detached, else its part's. Null when neither exists.
  SequencerClip? clipOfBlock(DrumSongBlock block) {
    final id = block.id;
    final own = id == null ? null : detachedClip(id);
    return own ?? clipFor(block.part);
  }
}

/// Groups the looper's [loops] into tracks and clips: one track per
/// instrument, one clip per part, and the passes on the same cell as the
/// layers of its clip. Order of first appearance is kept everywhere.
List<SequencerTrack> groupIntoTracks(List<LoopTrack> loops) {
  final tracks = <SequencerTrack>[];
  for (final loop in loops) {
    var track = tracks.where((t) => t.slotId == loop.sourceSlotId).firstOrNull;
    if (track == null) {
      track = SequencerTrack(loop.sourceSlotId, []);
      tracks.add(track);
    }
    var clip = track.clips
        .where((c) => c.part == loop.part && c.blockId == loop.blockId)
        .firstOrNull;
    if (clip == null) {
      clip = SequencerClip(loop.part, [], blockId: loop.blockId);
      track.clips.add(clip);
    }
    clip.layers.add(loop);
  }
  return tracks;
}

// ── Project file ──────────────────────────────────────────────────────────────

/// Writes the looper's [loops] as tracks, clips and layers of notes, the
/// form the project file keeps them in.
///
/// A clip's settings (length, speed, reverse, quantize, volume) are those of
/// its first layer. A layer that differs keeps its own value next to its
/// notes, so nothing a pass was set to is lost.
List<Map<String, dynamic>> encodeSequencerTracks(List<LoopTrack> loops) => [
      for (final track in groupIntoTracks(loops))
        {
          if (track.slotId != null) 'slotId': track.slotId,
          'clips': [for (final clip in track.clips) _encodeClip(clip)],
        },
    ];

/// The settings a clip shares with its layers, as they are written.
Map<String, dynamic> _settingsOf(LoopTrack loop) => {
      'lengthInBeats': loop.lengthInBeats,
      'speed': loop.speed.name,
      'reversed': loop.reversed,
      'quantize': loop.quantize.name,
      'volume': loop.volumeScale,
    };

/// Writes [clip]: its part, its shared settings, then its layers.
Map<String, dynamic> _encodeClip(SequencerClip clip) {
  final shared = _settingsOf(clip.layers.first);
  return {
    'part': clip.part?.kind.name,
    if (clip.part?.name != null) 'partName': clip.part!.name,
    if (clip.blockId != null) 'block': clip.blockId,
    ...shared,
    'layers': [
      for (final layer in clip.layers) _encodeLayer(layer, shared),
    ],
  };
}

/// Writes one [layer]: its notes, its other events, and any setting that
/// differs from the clip's [shared] ones.
Map<String, dynamic> _encodeLayer(
  LoopTrack layer,
  Map<String, dynamic> shared,
) {
  final split = splitNotes(layer.events, layer.lengthInBeats);
  final own = _settingsOf(layer)
    ..removeWhere((key, value) => shared[key] == value);
  return {
    'id': layer.id,
    if (layer.muted) 'muted': true,
    ...own,
    'notes': [for (final n in split.notes) n.toJson()],
    if (split.others.isNotEmpty)
      'events': [for (final e in split.others) e.toJson()],
    if (layer.effects.isNotEmpty)
      'effects': [for (final e in layer.effects) e.toJson()],
  };
}

/// Reads tracks written by [encodeSequencerTracks] back into the looper's
/// loops, one per layer, in file order.
List<LoopTrack> decodeSequencerTracks(List<dynamic> tracks) => [
      for (final track in tracks.whereType<Map<String, dynamic>>())
        for (final clip
            in (track['clips'] as List<dynamic>? ?? const [])
                .whereType<Map<String, dynamic>>())
          for (final layer
              in (clip['layers'] as List<dynamic>? ?? const [])
                  .whereType<Map<String, dynamic>>())
            _decodeLayer(track['slotId'] as String?, clip, layer),
    ];

/// Rebuilds one loop from a [layer] of [clip] on the track of [slotId]; the
/// layer's own settings win over the clip's.
LoopTrack _decodeLayer(
  String? slotId,
  Map<String, dynamic> clip,
  Map<String, dynamic> layer,
) {
  Object? setting(String key) =>
      layer.containsKey(key) ? layer[key] : clip[key];
  final length = (setting('lengthInBeats') as num?)?.toDouble();
  final notes = [
    for (final n in (layer['notes'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>())
      ClipNote.fromJson(n),
  ];
  final others = [
    for (final e in (layer['events'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>())
      TimestampedMidiEvent.fromJson(e),
  ];
  return LoopTrack(
    id: layer['id'] as String,
    sourceSlotId: slotId,
    section: _partFromName(clip['part'] as String?),
    partName: clip['partName'] as String?,
    blockId: clip['block'] as String?,
    lengthInBeats: length,
    events: joinNotes(notes, others),
    effects: [
      for (final e in (layer['effects'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>())
        TrackerEffect.fromJson(e),
    ],
    muted: (layer['muted'] as bool?) ?? false,
    reversed: (setting('reversed') as bool?) ?? false,
    speed: _byName(LoopTrackSpeed.values, setting('speed'), LoopTrackSpeed.normal),
    quantize: _byName(LoopQuantize.values, setting('quantize'), LoopQuantize.off),
    volumeScale: (setting('volume') as num?)?.toDouble() ?? 1.0,
  );
}

/// The value of [values] called [name], or [fallback] for an unknown one
/// (written by a newer version).
T _byName<T extends Enum>(List<T> values, Object? name, T fallback) =>
    values.where((v) => v.name == name).firstOrNull ?? fallback;

/// Reads a clip's part; an unknown name (written by a newer version) reads
/// as the free column.
DrumBlockKind? _partFromName(String? name) =>
    DrumBlockKind.values.where((k) => k.name == name).firstOrNull;
