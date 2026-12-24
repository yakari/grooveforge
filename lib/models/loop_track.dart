import 'drum_song_form.dart';
import 'song_part.dart';
import 'tracker_effect.dart';

// ── MIDI event ────────────────────────────────────────────────────────────────

/// A raw MIDI event captured during looper recording, tagged with its beat
/// position inside the loop.
///
/// [beatOffset] is measured in beats from the moment recording started (0.0 =
/// first note at record-start, 1.0 = one beat later, etc.).  This offset is
/// used during playback to schedule events at the correct musical position
/// relative to the loop's phase in the transport timeline.
class TimestampedMidiEvent {
  /// Position within the loop, in beats from loop start.
  final double beatOffset;

  /// MIDI status byte (e.g. 0x90 = note-on ch1, 0x80 = note-off ch1).
  final int status;

  /// First data byte (note number for note-on/off, CC number for CC events).
  final int data1;

  /// Second data byte (velocity for note-on/off, CC value for CC events).
  final int data2;

  const TimestampedMidiEvent({
    required this.beatOffset,
    required this.status,
    required this.data1,
    required this.data2,
  });

  Map<String, dynamic> toJson() => {
        'beatOffset': beatOffset,
        'status': status,
        'data1': data1,
        'data2': data2,
      };

  factory TimestampedMidiEvent.fromJson(Map<String, dynamic> json) =>
      TimestampedMidiEvent(
        beatOffset: (json['beatOffset'] as num).toDouble(),
        status: json['status'] as int,
        data1: json['data1'] as int,
        data2: json['data2'] as int,
      );
}

// ── Speed modifier ────────────────────────────────────────────────────────────

/// Playback speed multiplier applied to the loop's event timeline.
///
/// [half] halves the playback rate (slower, loop sounds longer),
/// [normal] plays at the recorded tempo,
/// [double_] doubles the rate (faster, loop sounds shorter).
enum LoopTrackSpeed {
  half,
  normal,
  double_,
}

// ── Record-stop quantization ──────────────────────────────────────────────────

/// Grid resolution applied to all recorded events when the user stops
/// recording, snapping each event's [TimestampedMidiEvent.beatOffset] to the
/// nearest rhythmic subdivision.
///
/// Quantization is destructive: the snapped offsets are written back into
/// [LoopTrack.events] so they persist in the project file.  The original
/// (loose) timings are not retained after the snap.
///
/// Values represent the note subdivision relative to a beat (quarter note):
/// - [off]          — no snapping; timings are kept exactly as played.
/// - [quarter]      — snap to the nearest quarter note (1 beat).
/// - [eighth]       — snap to the nearest eighth note (½ beat).
/// - [sixteenth]    — snap to the nearest sixteenth note (¼ beat).
/// - [thirtySecond] — snap to the nearest thirty-second note (⅛ beat).
enum LoopQuantize {
  off,
  quarter,
  eighth,
  sixteenth,
  thirtySecond;

  /// Returns the beat distance between adjacent grid lines for this quantize
  /// value, assuming a quarter-note beat unit.
  ///
  /// Returns 0.0 for [off] — callers should check for [off] before dividing.
  double get gridBeats => switch (this) {
        LoopQuantize.off => 0.0,
        LoopQuantize.quarter => 1.0,
        LoopQuantize.eighth => 0.5,
        LoopQuantize.sixteenth => 0.25,
        LoopQuantize.thirtySecond => 0.125,
      };

  /// Short display label used in the looper track controls chip.
  String get label => switch (this) {
        LoopQuantize.off => 'off',
        LoopQuantize.quarter => '1/4',
        LoopQuantize.eighth => '1/8',
        LoopQuantize.sixteenth => '1/16',
        LoopQuantize.thirtySecond => '1/32',
      };

  /// The next value in the cycling sequence for the UI chip toggle.
  LoopQuantize get next => switch (this) {
        LoopQuantize.off => LoopQuantize.quarter,
        LoopQuantize.quarter => LoopQuantize.eighth,
        LoopQuantize.eighth => LoopQuantize.sixteenth,
        LoopQuantize.sixteenth => LoopQuantize.thirtySecond,
        LoopQuantize.thirtySecond => LoopQuantize.off,
      };
}

/// Returns the numeric multiplier for [speed] (how fast beats advance in the
/// loop relative to the transport).
double speedMultiplier(LoopTrackSpeed speed) => switch (speed) {
      LoopTrackSpeed.half => 0.5,
      LoopTrackSpeed.normal => 1.0,
      LoopTrackSpeed.double_ => 2.0,
    };

// ── Loop track ────────────────────────────────────────────────────────────────

/// A single MIDI recording layer of the project's MIDI Looper: what one
/// instrument played during one recording pass.
///
/// Multiple [LoopTrack]s can coexist and play in parallel inside the
/// looper, enabling multi-layer overdubbing.  Each track is independent: it has
/// its own length, speed modifier, mute state, reverse flag, and quantize
/// setting.
///
/// **Beat-based timing model**: all event offsets are stored in *beats* (not
/// wall-clock milliseconds) so the loop remains in sync when the user changes
/// the BPM after recording.
class LoopTrack {
  /// Unique identifier for this track within its looper session.
  final String id;

  /// Rack slot id of the instrument this track was recorded from, and the
  /// one it replays on. The user can move a track to another instrument.
  ///
  /// Null, or the id of a slot that no longer exists, makes the track an
  /// orphan: it is kept but stays silent until it is given an instrument.
  String? sourceSlotId;

  /// The part of the song this loop belongs to (verse, chorus…): it plays
  /// only during the blocks of that kind, restarting at each one. Null for
  /// a free loop, which plays all the time, regardless of the song form.
  final DrumBlockKind? section;

  /// The name of the loop's part when it is not its kind's own part
  /// ([SongPart.name]), such as "Verse B"; null for the kind's own part or
  /// a free loop. Changes when the part is renamed.
  String? partName;

  /// The part of the song this loop plays in ([section] and [partName]),
  /// or null for a free loop.
  SongPart? get part {
    final kind = section;
    return kind == null ? null : SongPart(kind, partName);
  }

  /// The one block of the song form this loop plays in
  /// ([DrumSongBlock.id]), when its block was detached from its part: it
  /// then plays there instead of the part's loops of the same instrument,
  /// and nowhere else. Null for a loop of its whole part ([section]) or a
  /// free loop.
  final String? blockId;

  /// Length of the loop in beats, rounded to the nearest bar boundary when
  /// recording ends.  Null while the track is still being recorded.
  double? lengthInBeats;

  /// Recorded MIDI events, sorted by [TimestampedMidiEvent.beatOffset].
  ///
  /// Always a growable list of the track's own, copied from the one given
  /// to the constructor: recording appends to it and the piano roll
  /// rewrites it in place, which a `const` list would refuse.
  final List<TimestampedMidiEvent> events;

  /// The tracker effects written on the layer (arpeggios, slides, note
  /// cuts…), sorted by beat. They are kept apart from [events], which hold
  /// what was played or drawn, and turned into MIDI only when the layer
  /// plays ([playbackEvents]).
  final List<TrackerEffect> effects;

  /// What the layer plays once its [effects] are rendered, kept until the
  /// layer changes ([markEdited]). Null when not rendered yet.
  List<TimestampedMidiEvent>? _rendered;

  /// The pitch-bend range [_rendered] was made for, in semitones.
  int _renderedBendRange = 0;

  /// The length of [events] when [_rendered] was made: a safety net should
  /// someone change the events without calling [markEdited].
  int _renderedFrom = -1;

  /// Forgets the rendered effects: to call whenever [events] or [effects]
  /// change, so the next playback renders them again.
  void markEdited() => _rendered = null;

  /// The events the layer plays: [events] as they are when it has no
  /// effect, else [render]'s result for [bendRange] semitones of pitch
  /// bend, kept until the layer changes.
  List<TimestampedMidiEvent> playbackEvents(
    int bendRange,
    List<TimestampedMidiEvent> Function(LoopTrack layer, int bendRange) render,
  ) {
    if (effects.isEmpty) return events;
    final cached = _rendered;
    if (cached != null &&
        _renderedBendRange == bendRange &&
        _renderedFrom == events.length) {
      return cached;
    }
    _renderedBendRange = bendRange;
    _renderedFrom = events.length;
    return _rendered = render(this, bendRange);
  }

  /// Whether playback is currently silenced without clearing the recording.
  bool muted;

  /// Whether the loop plays backward (events fire in reverse order).
  bool reversed;

  /// Playback speed relative to the transport tempo.
  LoopTrackSpeed speed;

  /// Grid resolution applied to recorded events when the user presses stop.
  ///
  /// When set to anything other than [LoopQuantize.off], [LooperEngine] snaps
  /// every [TimestampedMidiEvent.beatOffset] in [events] to the nearest grid
  /// line at the end of each recording pass (including overdubs).  The setting
  /// is persisted in the project file and applies independently per track.
  LoopQuantize quantize;

  /// Velocity multiplier applied during playback (0.0 = silent, 1.0 = full).
  ///
  /// MIDI note-on velocity is scaled by this factor in
  /// [LooperEngine._fireEventsInRange] before being sent to the output.
  /// Persisted in the project file.
  double volumeScale;

  /// MIDI notes currently "on" during playback, packed as
  /// `(channelNibble << 7) | pitchByte`.  Not persisted — reset on load.
  ///
  /// Updated by [LooperEngine] as playback events fire.  Used to emit
  /// matching note-offs when the loop restarts (wrap-around) or when
  /// playback stops, preventing notes from being held indefinitely.
  final Set<int> activePlaybackNotes;

  /// MIDI channels (0-15) this layer bent, turned down (its tracker
  /// effects) or held with the sustain pedal while playing: put back in
  /// tune, at full volume and pedal up when it stops. Not persisted.
  final Set<int> bentChannels = {};

  LoopTrack({
    required this.id,
    this.sourceSlotId,
    this.section,
    String? partName,
    this.blockId,
    this.lengthInBeats,
    List<TimestampedMidiEvent>? events,
    List<TrackerEffect>? effects,
    this.muted = false,
    this.reversed = false,
    this.speed = LoopTrackSpeed.normal,
    this.quantize = LoopQuantize.off,
    this.volumeScale = 1.0,
  })  : partName = section == null ? null : SongPart.normalizeName(partName),
        events = events == null ? [] : List.of(events),
        effects = effects == null ? [] : List.of(effects),
        activePlaybackNotes = {};

  // ── Helpers ─────────────────────────────────────────────────────────────

  /// Returns the total number of bars in this loop, given [beatsPerBar] from
  /// the transport's time signature numerator.  Returns 0 when the track has
  /// not finished recording yet.
  int barCount(int beatsPerBar) {
    final len = lengthInBeats;
    if (len == null || len <= 0) return 0;
    // Bars are always whole numbers because lengthInBeats is quantised to the
    // nearest bar boundary when recording stops.
    return (len / beatsPerBar).round();
  }

  // ── JSON ─────────────────────────────────────────────────────────────────

  Map<String, dynamic> toJson() => {
        'id': id,
        if (sourceSlotId != null) 'sourceSlotId': sourceSlotId,
        if (section != null) 'section': section!.name,
        if (partName != null) 'partName': partName,
        if (blockId != null) 'blockId': blockId,
        'lengthInBeats': lengthInBeats,
        'events': events.map((e) => e.toJson()).toList(),
        if (effects.isNotEmpty) 'effects': [for (final e in effects) e.toJson()],
        'muted': muted,
        'reversed': reversed,
        'speed': speed.name,
        'quantize': quantize.name,
        'volumeScale': volumeScale,
      };

  /// Deserializes a [LoopTrack] from JSON.
  ///
  /// Backward-compatible: silently ignores the legacy `chordPerBar` field
  /// present in project files saved before the chord-detection removal.
  factory LoopTrack.fromJson(Map<String, dynamic> json) => LoopTrack(
        id: json['id'] as String,
        sourceSlotId: json['sourceSlotId'] as String?,
        section: _sectionFromName(json['section'] as String?),
        partName: json['partName'] as String?,
        blockId: json['blockId'] as String?,
        lengthInBeats: (json['lengthInBeats'] as num?)?.toDouble(),
        events: (json['events'] as List<dynamic>)
            .map((e) => TimestampedMidiEvent.fromJson(e as Map<String, dynamic>))
            .toList(),
        effects: [
          for (final e in (json['effects'] as List<dynamic>? ?? const [])
              .whereType<Map<String, dynamic>>())
            TrackerEffect.fromJson(e),
        ],
        muted: (json['muted'] as bool?) ?? false,
        reversed: (json['reversed'] as bool?) ?? false,
        speed: LoopTrackSpeed.values.firstWhere(
          (s) => s.name == (json['speed'] as String?),
          orElse: () => LoopTrackSpeed.normal,
        ),
        quantize: LoopQuantize.values.firstWhere(
          (q) => q.name == (json['quantize'] as String?),
          orElse: () => LoopQuantize.off,
        ),
        volumeScale: (json['volumeScale'] as num?)?.toDouble() ?? 1.0,
        // Note: 'chordPerBar' is intentionally not read — old files may still
        // contain it but we no longer use per-bar chord detection.
      );
}

/// Reads a saved [LoopTrack.section]; an unknown name (saved by a newer
/// version) reads as a free loop.
DrumBlockKind? _sectionFromName(String? name) {
  if (name == null) return null;
  for (final kind in DrumBlockKind.values) {
    if (kind.name == name) return kind;
  }
  return null;
}
