import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart';

import '../models/chord_bar.dart';
import '../models/drum_song_form.dart';
import '../models/gfpa_plugin_instance.dart' show kChipPluginId;
import '../models/library_sound.dart';
import '../models/loop_track.dart';
import '../models/sequencer.dart';
import '../models/song_part.dart';
import '../models/tracker.dart';
import '../models/tracker_effect.dart';
import 'chord_extraction.dart';
import 'song_structure.dart';
import 'transport_engine.dart';

/// Id of the project's MIDI Looper session.
///
/// The looper is not a rack slot any more, but its session, its CC bindings
/// (a slot-parameter CC mapping's slot id) and the project file (`looperSessions`) still
/// name it by id. Rack slot ids are `slot-N`, so this one never clashes.
const String kProjectLooperId = 'looper';

// ── Looper state ──────────────────────────────────────────────────────────────

/// The recording / playback state machine for one looper slot session.
///
/// Transitions:
/// ```
/// idle ──► armed ──► waitingToRecord ──► recording ──► waitingForBar ──► playing
///                                                                            │
///                                          waitingForOverdub ◄──────────────┤
///                                                 │                         │
///                                                 ▼                         │
///                                           overdubbing ────────────────────┘
/// ```
/// • [idle]               — no loop recorded yet; engine is quiescent.
/// • [armed]              — transport is stopped; engine will start recording
///                          as soon as the transport plays.
/// • [waitingToRecord]    — transport is playing but not at a bar-1 downbeat;
///                          engine waits for the next downbeat before starting
///                          to capture MIDI events.  Notes played during this
///                          window are intentionally ignored.
/// • [recording]          — actively accumulating MIDI events.
/// • [waitingForBar]      — first recording done; engine counts beats until
///                          the next bar-1 downbeat before starting playback.
/// • [playing]            — replaying the recorded events in a loop.
/// • [waitingForOverdub]  — playing AND waiting for the loop to wrap back to
///                          phase 0 before starting the next overdub pass.
/// • [overdubbing]        — replaying AND accumulating new events on top.
/// • [waitingForSection]  — playing, and waiting for the next block of the
///                          chosen section of the song form to start.
/// • [recordingSection]   — playing, and recording that whole block; ends
///                          on its own when the block ends.
enum LooperState {
  idle,
  armed,
  waitingToRecord,
  recording,
  waitingForBar,
  playing,
  waitingForOverdub,
  overdubbing,
  waitingForSection,
  recordingSection,
}

// ── Per-slot session ──────────────────────────────────────────────────────────

/// Internal state of the project's MIDI Looper.
///
/// Holds all tracks, the current state-machine phase, timing references, and
/// in-progress recording bookkeeping. [LooperEngine] keeps the project's own
/// session under [kProjectLooperId]; the map stays keyed so that tests (and
/// the code paths written before the looper left the rack) can still name it.
class LooperSession {
  /// Current state-machine phase for this slot.
  LooperState state;

  /// All recorded tracks for this slot (parallel playback layers).
  final List<LoopTrack> tracks;

  /// Transport beat position when the current recording pass started.
  /// Used to compute [TimestampedMidiEvent.beatOffset] for each event.
  double recordingStartBeat;

  /// Previous beat-floor value observed by the playback ticker.
  /// Used to detect transport-downbeat crossings for UI notifications.
  double prevBeatFloor;

  /// Actual transport beat position at the end of the previous tick.
  ///
  /// Used instead of a hardcoded "10 ms ago" estimate so that the playback
  /// phase window is accurate even when the Dart timer fires late (GC pause,
  /// heavy UI frame, etc.).  Initialised to [recordingStartBeat] when
  /// playback begins so the first tick fires from the correct position.
  double prevPlaybackBeat;

  /// Quantize grid applied to every new recording pass for this slot.
  ///
  /// Stored at the slot level so the user can set it once before recording
  /// and have it apply automatically to every subsequent first-pass or overdub
  /// track.  The value is stamped onto each new [LoopTrack] at the start of
  /// the recording pass so that per-track history is preserved in the project
  /// file.
  LoopQuantize quantize;

  /// The bar-1 downbeat that the session is waiting for before starting
  /// recording.  Only meaningful when [state] is [LooperState.waitingToRecord].
  ///
  /// Stored at arm time so that both the 10 ms ticker and [feedMidiEvent] can
  /// detect the transition without a race condition — a MIDI event arriving
  /// between the actual downbeat and the next ticker fire still triggers the
  /// recording start and is captured.
  double pendingRecordDownbeat;

  /// Notes captured during the current recording pass, one list per source
  /// instrument (rack slot id).
  ///
  /// The looper listens to every instrument at once. When the pass ends,
  /// each non-empty list becomes its own [LoopTrack] that replays on the
  /// instrument it came from — two keyboards played together give two
  /// tracks. Empty outside a recording pass.
  final Map<String, List<TimestampedMidiEvent>> passBuffers;

  /// Quantize grid locked at the start of the current recording pass, and
  /// stamped onto every track the pass creates.
  LoopQuantize passQuantize;

  /// Only instrument recorded by the next passes, or null to record every
  /// instrument that plays. Persisted with the project.
  String? recordSourceFilter;

  /// Whether the next passes record a free loop (started and stopped by
  /// hand, playing all along) even when the project has a song form.
  /// Persisted with the project.
  bool recordFree;

  /// The part the next section pass records, or null for whichever block
  /// comes next. Persisted with the project.
  SongPart? recordPart;

  /// The block a section pass waits for, then records; null outside one.
  SongSpot? passBlock;

  /// Only instrument the pending or current pass records, set when the
  /// pass was started from one cell of the grid ([LooperEngine.recordCell]);
  /// null otherwise. Not saved: it lasts one pass, and leaves
  /// [recordSourceFilter] as the user chose it.
  String? passSource;

  /// Set when the last request to record a section found no such block left
  /// before the song's ending. Cleared by the next request.
  bool noBlockAhead;

  /// The Drum and Bass Generators (slot ids) whose line is frozen into
  /// notes: their clips here play, and the generator stays silent. A
  /// generator whose clips are here but which is not in this set plays
  /// again, its clips kept aside, muted ([LooperEngine.unfreezeLine]).
  /// Persisted with the project.
  final Set<String> frozenGenerators;

  /// The project's sound library (spec section 10): the sounds that sound
  /// tracks play, and that a Chip module of the rack can load or save.
  /// Persisted with the project.
  final List<LibrarySound> sounds;

  /// The tracks that play a library sound rather than a module of the
  /// rack, in the order they were added: a grid row each, even before
  /// they have a clip. Persisted with the project.
  final List<SoundTrack> soundTracks;

  LooperSession()
      : state = LooperState.idle,
        tracks = [],
        recordingStartBeat = 0.0,
        prevBeatFloor = 0.0,
        prevPlaybackBeat = 0.0,
        pendingRecordDownbeat = 0.0,
        quantize = LoopQuantize.off,
        passQuantize = LoopQuantize.off,
        passBuffers = {},
        recordFree = false,
        noBlockAhead = false,
        frozenGenerators = {},
        sounds = [],
        soundTracks = [];

  // ── Derived helpers ────────────────────────────────────────────────────

  /// True when the slot is actively accepting MIDI input for a new recording.
  bool get isRecordingActive =>
      state == LooperState.recording ||
      state == LooperState.overdubbing ||
      state == LooperState.recordingSection;

  /// True when the slot should be firing recorded MIDI events.
  bool get isPlayingActive =>
      state == LooperState.playing ||
      state == LooperState.waitingForOverdub ||
      state == LooperState.overdubbing ||
      state == LooperState.waitingForSection ||
      state == LooperState.recordingSection;

  /// The free loops: no section, they play all along.
  Iterable<LoopTrack> get freeTracks =>
      tracks.where((t) => t.section == null && t.lengthInBeats != null);

  /// Whether a free loop exists, which sets the length of the next free
  /// passes (overdubs).
  bool get hasFreeTracks => freeTracks.isNotEmpty;

  /// Whether a track with a known length already exists, i.e. the loop
  /// length is set and new passes are overdubs.
  bool get hasCompletedTracks => tracks.any((t) => t.lengthInBeats != null);

  /// Whether the current recording pass has captured any note yet.
  bool get passHasNotes => passBuffers.values.any((b) => b.isNotEmpty);

  // ── JSON ───────────────────────────────────────────────────────────────

  /// The session in the project file: the recording choices, and the loops
  /// as tracks, clips and layers of notes ([encodeSequencerTracks]).
  Map<String, dynamic> toJson() => {
        'tracks': encodeSequencerTracks(tracks),
        'quantize': quantize.name,
        if (recordSourceFilter != null) 'recordSourceFilter': recordSourceFilter,
        if (recordFree) 'recordFree': true,
        if (recordPart != null) 'recordKind': recordPart!.kind.name,
        if (recordPart?.name != null) 'recordPartName': recordPart!.name,
        if (frozenGenerators.isNotEmpty)
          'frozenGenerators': frozenGenerators.toList()..sort(),
        if (sounds.isNotEmpty) 'sounds': [for (final x in sounds) x.toJson()],
        if (soundTracks.isNotEmpty)
          'soundTracks': [for (final t in soundTracks) t.toJson()],
        // Volatile fields (state, playheads, recording timestamps) are not
        // persisted — the looper always starts in idle after a project load.
      };

  /// Replaces the session's loops and choices with those [toJson] wrote.
  void loadFromJson(Map<String, dynamic> json) {
    tracks
      ..clear()
      ..addAll(decodeSequencerTracks(json['tracks'] as List<dynamic>? ?? []));
    quantize = LoopQuantize.values.firstWhere(
      (q) => q.name == (json['quantize'] as String?),
      orElse: () => LoopQuantize.off,
    );
    recordSourceFilter = json['recordSourceFilter'] as String?;
    recordFree = (json['recordFree'] as bool?) ?? false;
    frozenGenerators
      ..clear()
      ..addAll([
        for (final id in json['frozenGenerators'] as List<dynamic>? ?? const [])
          if (id is String) id,
      ]);
    sounds
      ..clear()
      ..addAll((json['sounds'] as List<dynamic>? ?? const [])
          .map(LibrarySound.fromJson)
          .whereType<LibrarySound>());
    soundTracks
      ..clear()
      ..addAll((json['soundTracks'] as List<dynamic>? ?? const [])
          .map(SoundTrack.fromJson)
          .whereType<SoundTrack>());
    final kindName = json['recordKind'] as String?;
    final kind =
        DrumBlockKind.values.where((k) => k.name == kindName).firstOrNull;
    recordPart = kind == null
        ? null
        : SongPart(kind, json['recordPartName'] as String?);
  }
}

// ── Constants ────────────────────────────────────────────────────────────────

/// Tolerance for "on the beat" detection, in beats.
///
/// A note-on landing within this window before a bar-1 downbeat is considered
/// musically "on the downbeat" and is captured at loop offset 0.  At 120 BPM
/// one beat is 500 ms, so 0.1 beats ≈ 50 ms — well within the margin of human
/// timing imprecision.  Matches the tolerance used by [_isAtBarBoundary].
const double _kBarBoundaryTolerance = 0.1;

// ── Looper engine ─────────────────────────────────────────────────────────────

/// Central service behind the project's MIDI Looper.
///
/// Every project has exactly one looper: it lives under the transport bar,
/// not in the rack, and its session is always there under
/// [kProjectLooperId], whether anything was recorded or not.
///
/// ### Timing model
/// The engine runs a private 10 ms [Timer.periodic] whenever at least one
/// session is actively playing or recording.  On each tick it reads
/// [TransportEngine.positionInBeats] as the authoritative clock and fires any
/// MIDI events whose beat offset has been passed since the last tick.
///
/// This avoids coupling to [TransportEngine.onBeat] (which has only one
/// callback slot) and is self-correcting: if a tick fires late, the next tick
/// catches up all missed events.
///
/// ### Bar-sync on loop end
/// When [stopRecording] is called, the loop length is rounded up to the
/// nearest whole bar boundary.  On the next downbeat the loop begins playing
/// immediately.  If the user stopped recording slightly *after* a downbeat
/// (within [_syncToleranceBeat] beats), the engine treats it as "just missed"
/// and starts playback immediately rather than waiting a full extra bar.
///
class LooperEngine extends ChangeNotifier {
  final TransportEngine _transport;

  /// Sessions by id. The project's own one is [kProjectLooperId] and always
  /// exists; other ids only come from tests.
  final Map<String, LooperSession> _sessions = {};

  /// Callback invoked when the looper wants to emit a MIDI event during
  /// playback. It is wired to [RackState.playOnSlot] so the event plays on
  /// [LoopTrack.sourceSlotId], the instrument the track was recorded from.
  ///
  /// Parameters: the track that fires, status, data1, data2.
  void Function(LoopTrack track, int status, int data1, int data2)?
      onMidiPlayback;

  /// How many semitones a full pitch bend reaches on the instrument
  /// [slotId], for the tracker's slides and glides to land in tune; wired
  /// to [RackState.pitchBendRangeOf]. 2 (the General MIDI default) when
  /// unset.
  int Function(String slotId)? bendRangeOf;

  /// The bend range of the instrument [track] plays on.
  int _bendRangeFor(LoopTrack track) {
    final slotId = track.sourceSlotId;
    if (slotId == null) return 2;
    return (bendRangeOf?.call(slotId) ?? 2).clamp(1, 48);
  }

  /// [layer]'s events as it plays them: its notes and other events with
  /// its tracker effects rendered on top ([renderTracker]).
  static List<TimestampedMidiEvent> _renderLayer(LoopTrack layer, int bendRange) {
    final split = splitNotes(layer.events, layer.lengthInBeats);
    return renderTracker(
      notes: split.notes,
      others: split.others,
      effects: layer.effects,
      bendRange: bendRange,
    );
  }

  /// The events [track] plays, its effects included.
  List<TimestampedMidiEvent> _played(LoopTrack track) =>
      track.playbackEvents(_bendRangeFor(track), _renderLayer);

  /// Wall-clock time (ms since epoch) of the last note-on heard from each
  /// instrument, recording or not. Drives the activity lights of the
  /// looper's back panel.
  final Map<String, int> lastNoteOnMsBySource = {};

  /// Bumped when an instrument that was silent starts playing again, so the
  /// activity lights can rebuild without a rebuild on every note.
  final ValueNotifier<int> inputActivity = ValueNotifier(0);

  /// Gap after which an instrument counts as silent again, for
  /// [inputActivity].
  static const int activityGapMs = 300;

  /// Called whenever persistent recorded data changes — specifically after
  /// [stopRecording] completes a pass and after [clearAll].
  ///
  /// Use this to trigger project autosave rather than [addListener], which
  /// fires on every playback tick (every bar boundary) and would cause
  /// excessive writes to disk.
  VoidCallback? onDataChanged;

  /// 10 ms ticker driving beat-accurate playback across all sessions.
  Timer? _ticker;

  /// The project's song form: section loops play during the blocks of their
  /// section. Null in tests that do not need one.
  final SongStructure? song;

  /// Creates the looper, clocked by [_transport]. With [song], loops can be
  /// recorded per section of the song form.
  LooperEngine(this._transport, {this.song}) {
    ensureSession(kProjectLooperId);
    // A frozen generator line plays with the transport, as the generator
    // did: see [_onTransportForFrozenLines].
    _transportWasPlaying = _transport.isPlaying;
    _transport.addListener(_onTransportForFrozenLines);
    // The section choices and the state sentence depend on the form.
    song?.addListener(_onSongChanged);
    song?.addPartRenameListener(_onPartRenamed);
    _seenJumps = song?.jumpCount ?? 0;
  }

  /// The part [from] of the song was renamed to [to]: its loops, and the
  /// part chosen for the next pass, follow it.
  void _onPartRenamed(SongPart from, SongPart to) {
    for (final s in _sessions.values) {
      for (final t in s.tracks) {
        if (t.part == from) t.partName = to.name;
      }
      if (s.recordPart == from) s.recordPart = to;
    }
    onDataChanged?.call();
  }

  /// The song's [SongStructure.jumpCount] last seen, to notice a jump.
  int _seenJumps = 0;

  /// The song changed: after a jump during playback, a section pass that
  /// waits looks for its section again from the new place, and one that
  /// records gives up (its block was cut short).
  void _onSongChanged() {
    final song = this.song;
    if (song != null && song.jumpCount != _seenJumps) {
      _seenJumps = song.jumpCount;
      for (final s in _sessions.values) {
        _followJump(s, song);
      }
    }
    notifyListeners();
  }

  /// Re-aims or drops the section pass of [s] after a jump of [song].
  void _followJump(LooperSession s, SongStructure song) {
    if (s.state == LooperState.recordingSection) {
      s.passBuffers.clear();
      _cancelSectionWait(s);
      return;
    }
    if (s.state != LooperState.waitingForSection) return;
    final target = song.nextBlockStart(
      _transport.positionInBeats,
      part: s.recordPart,
      tolerance: _kBarBoundaryTolerance,
    );
    if (target == null) {
      s.noBlockAhead = true;
      _cancelSectionWait(s);
      return;
    }
    s.passBlock = target;
  }

  /// Whether the project has an active song form, so loops can belong to
  /// its sections.
  bool get sectionsActive => song?.isActive ?? false;

  /// Whether [s]'s next pass records a section (rather than a free loop).
  bool recordsSections(LooperSession s) => sectionsActive && !s.recordFree;

  // ── Chords of the section loops ────────────────────────────────────────

  /// The audible section loops of [part], from every instrument.
  List<LoopTrack> _sectionTracks(SongPart part) => [
        for (final s in _sessions.values)
          for (final t in s.tracks)
            if (t.part == part &&
                t.blockId == null && // a detached block has chords of its part
                !t.muted &&
                (t.lengthInBeats ?? 0) > 0 &&
                t.events.isNotEmpty)
              t,
      ];

  /// Whether a loop of [part] exists to read chords from.
  bool hasSectionLoop(SongPart part) => _sectionTracks(part).isNotEmpty;

  /// A first draft of the chord grid of [part], read from its
  /// loops (see [chordsFromEvents]), or null when there is no such loop.
  ///
  /// The loops of every instrument are heard together, as in the song: the
  /// keyboard's chords and the bass under them make one harmony. A loop
  /// shorter than the longest repeats, as it does when played.
  List<ChordBar>? sectionChords(SongPart part) {
    final tracks = _sectionTracks(part);
    if (tracks.isEmpty) return null;
    final length = tracks
        .map((t) => t.lengthInBeats!)
        .reduce((a, b) => a > b ? a : b);
    final events = <TimestampedMidiEvent>[
      for (final t in tracks) ..._repeated(t, length),
    ];
    return chordsFromEvents(
      events,
      loopBeats: length,
      beatsPerBar: song?.barBeats ?? beatsPerBar.toDouble(),
    );
  }

  /// [track]'s events, repeated to fill [length] beats.
  Iterable<TimestampedMidiEvent> _repeated(LoopTrack track, double length) sync* {
    final own = track.lengthInBeats!;
    for (var start = 0.0; start < length - 1e-6; start += own) {
      for (final e in track.events) {
        final at = start + e.beatOffset;
        if (at >= length) continue;
        yield TimestampedMidiEvent(
          beatOffset: at,
          status: e.status,
          data1: e.data1,
          data2: e.data2,
        );
      }
    }
  }

  // ── Session lifecycle ──────────────────────────────────────────────────

  /// Returns an unmodifiable view of all sessions.
  UnmodifiableMapView<String, LooperSession> get sessions =>
      UnmodifiableMapView(_sessions);

  /// Returns the session for [slotId], or null if not yet initialised.
  LooperSession? session(String slotId) => _sessions[slotId];

  /// The project's own looper session, which always exists.
  LooperSession get projectSession => _sessions[kProjectLooperId]!;

  /// The current time signature numerator from the transport, exposed so the
  /// UI can compute bar counts from [LoopTrack.lengthInBeats].
  int get beatsPerBar => _transport.timeSigNumerator;

  /// Creates a session for [slotId] if one does not already exist.
  void ensureSession(String slotId) {
    _sessions.putIfAbsent(slotId, LooperSession.new);
  }

  /// Removes the session for [slotId] and its associated recordings.
  ///
  /// The project's own looper ([kProjectLooperId]) never goes away: it comes
  /// back empty, which is how a new project clears it.
  void removeSession(String slotId) {
    final s = _sessions.remove(slotId);
    // Release held notes, otherwise they would ring with no way to stop them.
    if (s != null) _silenceAllTracks(s);
    if (slotId == kProjectLooperId) ensureSession(kProjectLooperId);
    _updateTicker();
    notifyListeners();
  }

  // ── Recording control ──────────────────────────────────────────────────

  /// Begins a new recording pass for [slotId].
  ///
  /// If the transport is stopped, starts it automatically — the user pressing
  /// record implies they want to play.  Since [TransportEngine.play] fires
  /// beat 1 immediately (a bar-1 downbeat), recording starts right away.
  ///
  /// If the transport is already playing and the position is at a bar-1
  /// downbeat, recording starts immediately.  If mid-bar, the session enters
  /// [LooperState.waitingToRecord] and waits for the next downbeat — any MIDI
  /// events played during this window are intentionally ignored so the user
  /// can prepare without capturing stray notes.
  void startRecording(String slotId) {
    final s = _requireSession(slotId);
    final alreadyPlaying = s.state == LooperState.playing;

    // Auto-start the transport if it is stopped — the user pressing record
    // implies they want to play.  transport.play() fires beat 1 immediately
    // (positionInBeats = 1.0), which is always a bar-1 downbeat, so recording
    // can start without entering waitingToRecord.
    if (!_transport.isPlaying) {
      _transport.play();
    }

    final pos = _transport.positionInBeats;

    if (alreadyPlaying) {
      // Overdub: start immediately — the loop is already phase-locked, so
      // waiting for a bar boundary would introduce an audible gap.
      _beginRecordingPass(s);
      s.state = LooperState.overdubbing;
    } else if (_isAtBarBoundary(pos)) {
      // Already on a downbeat — start recording now.
      _beginRecordingPass(s);
      s.state = LooperState.recording;
    } else {
      // Mid-bar — wait for the next bar-1 downbeat before capturing events.
      // Pre-compute the target downbeat so both the ticker and feedMidiEvent
      // can detect the crossing without a race condition.
      final beatsPerBar = _transport.timeSigNumerator.toDouble();
      final barIndex = ((pos - 1.0) / beatsPerBar).floor() + 1;
      s.pendingRecordDownbeat = 1.0 + barIndex * beatsPerBar;
      s.prevBeatFloor = pos;
      s.state = LooperState.waitingToRecord;
    }

    _updateTicker();
    notifyListeners();
  }

  /// Ends the current recording pass for [slotId], quantises the loop length
  /// to the nearest bar boundary, and transitions to [LooperState.playing].
  ///
  /// If there are no completed tracks (first recording stopped immediately),
  /// transitions back to [LooperState.idle] instead.
  void stopRecording(String slotId) {
    final s = _requireSession(slotId);
    if (!s.isRecordingActive) return;

    if (s.state == LooperState.recordingSection) {
      _finishSectionPass(s);
      return;
    }
    // Read before the pass adds its tracks: a first recording anchors
    // playback to the start of the loop. An overdub does not, nor a first
    // free loop recorded over section loops that are already playing.
    final isFirstRecording =
        !s.hasFreeTracks && s.state == LooperState.recording;
    _commitPass(s);

    final hasPlayableTracks =
        s.tracks.any((t) => t.lengthInBeats != null && t.events.isNotEmpty);
    s.state = hasPlayableTracks ? LooperState.playing : LooperState.idle;

    if (s.state == LooperState.playing) {
      // For a first recording (not an overdub), anchor prevPlaybackBeat to
      // recordingStartBeat so the first tick's event window starts at loop
      // phase 0 and notes at the very beginning of the loop are not skipped.
      // For overdubs the loop is already playing, so we stay at the current
      // transport position to keep the phase window continuous.
      s.prevPlaybackBeat = isFirstRecording
          ? s.recordingStartBeat
          : _transport.positionInBeats;
    }

    _updateTicker();
    notifyListeners();
    // Notify after state is fully settled so that autosave captures the
    // completed track data.
    onDataChanged?.call();
  }

  /// Turns every non-empty pass buffer of [s] into a new [LoopTrack] that
  /// replays on the instrument it was recorded from.
  ///
  /// All tracks of one pass share the same bar-rounded length. An overdub
  /// keeps the length of the existing loop so the layers stay aligned.
  void _commitPass(LooperSession s) {
    final rawLength = _transport.positionInBeats - s.recordingStartBeat;
    final existing = s.freeTracks.firstOrNull;
    final length = existing?.lengthInBeats ?? _quantiseToBar(rawLength);
    final stamp = DateTime.now().millisecondsSinceEpoch;
    var index = 0;
    for (final entry in s.passBuffers.entries) {
      if (entry.value.isEmpty) continue;
      final track = LoopTrack(
        id: 'track_${stamp}_${index++}',
        sourceSlotId: entry.key,
        lengthInBeats: length,
        events: List.of(entry.value),
        quantize: s.passQuantize,
      );
      _sortTrackEvents(track);
      // Snap every event to the chosen grid now that the length is known.
      if (track.quantize != LoopQuantize.off) _applyQuantization(track);
      s.tracks.add(track);
    }
    s.passBuffers.clear();
    s.passSource = null;
  }

  /// Convenience toggle: arms/starts a new recording pass, or stops recording.
  void toggleRecord(String slotId) {
    final s = _requireSession(slotId);
    if (s.isRecordingActive) {
      stopRecording(slotId);
    } else {
      startRecording(slotId);
    }
  }

  // ── Playback control ───────────────────────────────────────────────────

  /// Starts playback for [slotId], quantised to the next bar boundary.
  ///
  /// If the current transport position is already at (or within 0.1 beats of)
  /// a bar-1 downbeat, playback begins immediately.  Otherwise the session
  /// enters [LooperState.waitingForBar]: the 10 ms ticker keeps running, and
  /// [_checkWaitingForBar] fires the actual start when bar 1 arrives.
  ///
  /// This ensures the loop always launches in sync with the metronome —
  /// pressing play mid-bar never causes a phase offset.
  void startPlayback(String slotId) {
    final s = _requireSession(slotId);
    final hasContent =
        s.tracks.any((t) => t.lengthInBeats != null && t.events.isNotEmpty);
    if (!hasContent ||
        s.state == LooperState.playing ||
        s.state == LooperState.waitingForBar) {
      return;
    }

    // Auto-start the transport if stopped — the user pressing play implies
    // they want the loop to sound.  transport.play() lands on beat 1.0
    // (a bar-1 downbeat), so playback starts immediately without waiting.
    if (!_transport.isPlaying) {
      _transport.play();
    }

    final pos = _transport.positionInBeats;

    if (_isAtBarBoundary(pos)) {
      // Already on a bar-1 downbeat — prime prevBeatFloor to just before pos
      // so that _activatePlayback's first _tickTrack window covers any events
      // at the downbeat phase.  A sub-microsecond epsilon is sufficient.
      s.prevBeatFloor = pos - 1e-6;
      _activatePlayback(s, pos);
    } else {
      // Arm the bar-sync wait.  prevBeatFloor is set to the current position
      // so _checkWaitingForBar can detect the NEXT beat crossing correctly.
      s.prevBeatFloor = pos;
      s.state = LooperState.waitingForBar;
      _updateTicker();
      notifyListeners();
    }
  }

  /// Returns true if [pos] is within 0.1 beats of a bar-1 downbeat.
  ///
  /// Downbeat beat-floors satisfy `(floor - 1) % timeSigNumerator == 0`
  /// (the TransportEngine fires beat 1 immediately at start and advances
  /// positionInBeats to 1.0, so downbeats land at 1, 5, 9, … for 4/4).
  bool _isAtBarBoundary(double pos) {
    final floor = pos.floor();
    final frac = pos - floor;
    return frac < 0.1 && (floor - 1) % _transport.timeSigNumerator == 0;
  }

  /// Transitions [s] to [LooperState.playing], anchored to [anchorBeat].
  ///
  /// Called from [startPlayback] (immediate path, already on a downbeat) and
  /// from [_checkWaitingForBar] (deferred path, bar just arrived).
  ///
  /// ### recordingStartBeat realignment
  ///
  /// Each [TimestampedMidiEvent.beatOffset] is `transportBeat - recordingStartBeat`
  /// at record time.  Loop phase 0 corresponds to the moment recording began —
  /// typically the bar downbeat the user armed against.
  ///
  /// We align phase 0 to [anchorBeat] (the bar downbeat) so every event fires
  /// at its natural position within the bar grid:
  /// ```
  ///   recordingStartBeat = anchorBeat
  ///   phase(anchorBeat) = 0
  /// ```
  ///
  /// This preserves pickup notes that were played slightly before the downbeat
  /// (they land at the very end of the loop, firing just before the next bar
  /// boundary — matching the original feel).  It also works after a project
  /// reload where `recordingStartBeat` has been reset to 0.
  ///
  /// ### prevPlaybackBeat initialisation
  ///
  /// [s.prevBeatFloor] holds the transport beat from the last ticker tick
  /// before this downbeat.  Using it as [s.prevPlaybackBeat] makes the first
  /// [_tickTrack] event window straddle [anchorBeat], so events at the
  /// downbeat phase fire immediately rather than one loop iteration later.
  ///
  /// ### Unified code path
  ///
  /// Both the bar-highlight and the audio fire on the **same** tick:
  /// [_detectBeatCrossings] notifies listeners when it sees the beat-floor
  /// advance past [anchorBeat], while [_tickTrack] fires the MIDI events.
  void _activatePlayback(LooperSession s, double anchorBeat) {
    // Align loop phase 0 to the bar downbeat.  Events fire at their recorded
    // beat offsets relative to this anchor — pickup notes that were played
    // before the downbeat (small offsets near 0) will fire right after the
    // anchor, which is musically correct: they land at the start of bar 1.
    s.recordingStartBeat = anchorBeat;
    s.prevPlaybackBeat = s.prevBeatFloor;
    s.state = LooperState.playing;
    _updateTicker();
    notifyListeners();
    debugPrint(
      '[Looper] _activatePlayback: anchorBeat=$anchorBeat  '
      'recordingStartBeat=${s.recordingStartBeat}  '
      'prevPlaybackBeat=${s.prevPlaybackBeat}  '
      'time=${DateTime.now().millisecondsSinceEpoch}',
    );
  }

  /// Pauses playback without clearing recordings.
  void pausePlayback(String slotId) {
    final s = _requireSession(slotId);
    // Accept playing and waitingForOverdub; overdubbing is handled via stop.
    if (s.state != LooperState.playing &&
        s.state != LooperState.waitingForOverdub) {
      return;
    }
    s.state = LooperState.idle;
    // Release any notes that were held during playback so they do not ring
    // indefinitely after the looper stops.
    _silenceAllTracks(s);
    _updateTicker();
    notifyListeners();
  }

  // ── Single-button looper action ────────────────────────────────────────

  /// Hardware-looper–style single-button action.
  ///
  /// Each press advances the state machine one step forward (or cancels the
  /// current pending action):
  ///
  /// | Current state        | Press action                                  |
  /// |----------------------|-----------------------------------------------|
  /// | idle                 | arm / start first recording                   |
  /// | armed                | cancel arm → idle                             |
  /// | recording            | stop recording → waitingForBar (→ playing)    |
  /// | waitingForBar        | cancel → idle                                 |
  /// | playing              | queue overdub at next loop end                |
  /// | waitingForOverdub    | cancel overdub queue → playing                |
  /// | overdubbing          | stop overdub → playing                        |
  void looperButtonPress(String slotId) {
    final s = _requireSession(slotId);
    if (recordsSections(s)) {
      _sectionButtonPress(slotId, s);
      return;
    }
    switch (s.state) {
      case LooperState.idle:
        // If tracks already exist (restored from save, or after stop), resume
        // playback at the next bar boundary.  Only start a new recording when
        // the slot is truly empty.
        final hasContent = s.tracks
            .any((t) => t.lengthInBeats != null && t.events.isNotEmpty);
        if (hasContent) {
          startPlayback(slotId);
        } else {
          startRecording(slotId);
        }
      case LooperState.armed:
        stop(slotId);
      case LooperState.waitingToRecord:
        stop(slotId);
      case LooperState.recording:
        stopRecording(slotId);
      case LooperState.waitingForBar:
        stop(slotId);
      case LooperState.playing:
        // Only section loops play: there is no free loop to wait for the
        // end of, so the first free loop starts recording at once.
        if (s.hasFreeTracks) {
          _queueOverdub(slotId);
        } else {
          startRecording(slotId);
        }
      case LooperState.waitingForOverdub:
        _cancelOverdubQueue(slotId);
      case LooperState.overdubbing:
        stopRecording(slotId);
      case LooperState.waitingForSection:
        _cancelSectionWait(s);
      case LooperState.recordingSection:
        _finishSectionPass(s);
    }
  }

  /// The looper button while the next pass records a section: arm the
  /// section, cancel the wait, or end the pass early.
  void _sectionButtonPress(String slotId, LooperSession s) {
    switch (s.state) {
      case LooperState.waitingForSection:
        _cancelSectionWait(s);
      case LooperState.recordingSection:
        _finishSectionPass(s);
      case LooperState.recording:
      case LooperState.overdubbing:
        stopRecording(slotId); // a free pass started before the choice
      case LooperState.armed:
      case LooperState.waitingToRecord:
      case LooperState.waitingForBar:
        stop(slotId);
      case LooperState.idle:
        // Loops already recorded: play them first, like the free mode.
        final hasContent = s.tracks
            .any((t) => t.lengthInBeats != null && t.events.isNotEmpty);
        if (hasContent) {
          startPlayback(slotId);
        } else {
          recordSection(slotId);
        }
      case LooperState.playing:
      case LooperState.waitingForOverdub:
        recordSection(slotId);
    }
  }

  // ── Section loops ──────────────────────────────────────────────────────

  /// Chooses what the next passes of [slotId] record: a free loop
  /// ([free]), or the [part] of the song form (null: whichever block comes
  /// next).
  void setRecordTarget(String slotId, {required bool free, SongPart? part}) {
    final s = _sessions[slotId];
    if (s == null) return;
    s.recordFree = free;
    s.recordPart = free ? s.recordPart : part;
    s.noBlockAhead = false;
    notifyListeners();
    onDataChanged?.call();
  }

  /// Waits for the next block of the chosen part ([LooperSession.recordPart],
  /// or any block) and records it whole: the loop is as long as the block,
  /// and stops recording on its own when the block ends.
  ///
  /// Starts the transport when it is stopped. The loops already recorded
  /// keep playing meanwhile. Does nothing, and sets
  /// [LooperSession.noBlockAhead], when no such block is left before the
  /// song's ending.
  void recordSection(String slotId) {
    final s = _requireSession(slotId);
    _waitForBlock(s, s.recordPart);
  }

  /// Starts a section pass of [s] on the next block of [part] (null: any
  /// block): see [recordSection].
  void _waitForBlock(LooperSession s, SongPart? part) {
    final song = this.song;
    if (song == null || !song.isActive) return;
    if (!_transport.isPlaying) _transport.play();

    final pos = _transport.positionInBeats;
    final target = song.nextBlockStart(
      pos,
      part: part,
      tolerance: _kBarBoundaryTolerance,
    );
    s.noBlockAhead = target == null;
    if (target == null) {
      s.passSource = null;
      notifyListeners();
      return;
    }
    if (s.state == LooperState.idle) {
      // Playback starts now: free loops start with the block to record.
      s.recordingStartBeat = target.startBeat;
      s.prevPlaybackBeat = pos;
      s.prevBeatFloor = pos;
    }
    s.passBlock = target;
    s.state = LooperState.waitingForSection;
    _updateTicker();
    notifyListeners();
  }

  /// The block a section pass of [s] records, or would record if started
  /// now: the block it waits for or records, otherwise the next block of
  /// the chosen section from where the song is. A stopped transport starts
  /// at the song's first beat, so that is where the search starts. Null
  /// when [s] records free loops or no such block is left.
  SongSpot? sectionPassPreview(LooperSession s) {
    final song = this.song;
    if (song == null || !recordsSections(s)) return null;
    final current = s.passBlock;
    if (current != null) return current;
    return song.nextBlockStart(
      _previewFromBeat,
      part: s.recordPart,
      tolerance: _kBarBoundaryTolerance,
    );
  }

  /// How long a section pass of [s] started now waits before recording:
  /// whole bars (rounded up) and seconds at the current tempo. Null when
  /// there is nothing to wait for (see [sectionPassPreview]).
  ({int bars, double seconds})? sectionPassWait(LooperSession s) {
    final target = sectionPassPreview(s);
    if (target == null) return null;
    final beats = (target.startBeat - _previewFromBeat).clamp(0.0, double.infinity);
    final bpm = _transport.bpm;
    return (
      bars: (beats / target.barBeats - 1e-6).ceil().clamp(0, 1 << 20),
      seconds: bpm <= 0 ? 0.0 : beats * 60.0 / bpm,
    );
  }

  /// Where a section pass started now would look from: the transport's
  /// position, or the song's first beat when it is stopped (Play starts
  /// there).
  double get _previewFromBeat => _transport.isPlaying
      ? _transport.positionInBeats
      : SongStructure.songStartBeat;

  /// Whole bars left before the block a section pass waits for, rounded
  /// up; null outside a wait.
  int? barsUntilSectionPass(LooperSession s) {
    final block = s.passBlock;
    if (block == null || s.state != LooperState.waitingForSection) return null;
    final beats = block.startBeat - _transport.positionInBeats;
    return (beats / block.barBeats).ceil().clamp(0, 1 << 20);
  }

  /// Bar (from 1) of the block a section pass is recording; null outside
  /// one.
  int? sectionPassBar(LooperSession s) {
    final block = s.passBlock;
    if (block == null || s.state != LooperState.recordingSection) return null;
    final beats = _transport.positionInBeats - block.startBeat;
    return ((beats / block.barBeats).floor() + 1).clamp(1, block.bars);
  }

  /// The block the song is playing now, or null without a song form or
  /// while the transport is stopped.
  SongSpot? get currentSpot =>
      _transport.isPlaying ? song?.spotAt(_transport.positionInBeats) : null;

  /// Gives up waiting for a section: back to playing the loops, or idle
  /// when there are none.
  void _cancelSectionWait(LooperSession s) {
    s.passBlock = null;
    s.passSource = null;
    final hasContent =
        s.tracks.any((t) => t.lengthInBeats != null && t.events.isNotEmpty);
    s.state = hasContent ? LooperState.playing : LooperState.idle;
    if (!hasContent) _silenceAllTracks(s);
    _updateTicker();
    notifyListeners();
  }

  /// The block the section pass waits for has started: record it.
  void _activateSectionPass(LooperSession s) {
    s.passBuffers.clear();
    s.passQuantize = s.quantize;
    s.state = LooperState.recordingSection;
    notifyListeners();
  }

  /// Ends a section pass — at the end of its block, or early on a press —
  /// and keeps one loop per instrument heard, as long as the block. The new
  /// loops play from the next block of that section.
  void _finishSectionPass(LooperSession s) {
    final block = s.passBlock;
    s.passBlock = null;
    if (block != null) _commitSectionPass(s, block);
    s.passBuffers.clear();
    s.passSource = null;
    final hasContent =
        s.tracks.any((t) => t.lengthInBeats != null && t.events.isNotEmpty);
    s.state = hasContent ? LooperState.playing : LooperState.idle;
    _updateTicker();
    notifyListeners();
    onDataChanged?.call();
  }

  /// Turns the buffers of a section pass over [block] into section loops.
  void _commitSectionPass(LooperSession s, SongSpot block) {
    final stamp = DateTime.now().millisecondsSinceEpoch;
    var index = 0;
    for (final entry in s.passBuffers.entries) {
      if (entry.value.isEmpty) continue;
      final track = LoopTrack(
        id: 'track_${stamp}_${index++}',
        sourceSlotId: entry.key,
        section: block.part.kind,
        partName: block.part.name,
        lengthInBeats: block.lengthBeats,
        events: List.of(entry.value),
        quantize: s.passQuantize,
      );
      _sortTrackEvents(track);
      if (track.quantize != LoopQuantize.off) _applyQuantization(track);
      s.tracks.add(track);
    }
  }

  /// Follows a section pass: starts recording when its block starts, ends
  /// it when the block ends. Drops it if the song form was turned off.
  void _followSectionPass(LooperSession s, double currentBeat) {
    final block = s.passBlock;
    if (block == null || !sectionsActive) {
      s.passBuffers.clear();
      _cancelSectionWait(s);
      return;
    }
    if (s.state == LooperState.waitingForSection &&
        currentBeat >= block.startBeat - _kBarBoundaryTolerance) {
      _activateSectionPass(s);
    } else if (s.state == LooperState.recordingSection &&
        currentBeat >= block.endBeat) {
      _finishSectionPass(s);
    }
  }

  // ── Grid cells ─────────────────────────────────────────────────────────

  /// Whether [s] has a pass waiting to start or recording: a new pass
  /// cannot start until it ends.
  bool passPending(LooperSession s) => switch (s.state) {
        LooperState.idle ||
        LooperState.playing ||
        LooperState.waitingForBar =>
          false,
        _ => true,
      };

  /// Records the grid's cell of the instrument [sourceSlotId] in [part]:
  /// the next block of that part, whole, or a free loop when [part] is
  /// null. Only that instrument is recorded, for this pass only.
  ///
  /// A free cell starts recording at the next downbeat and runs until
  /// [endPass]; over free loops already playing, it waits for them to
  /// come round and records one more layer. Does nothing while another
  /// pass is pending ([passPending]), and for a part when the project has
  /// no song form.
  void recordCell(String slotId, String sourceSlotId, SongPart? part) {
    final s = _requireSession(slotId);
    // A first loop just recorded waits for its downbeat to play: let it.
    if (passPending(s) || s.state == LooperState.waitingForBar) return;
    if (part != null && !sectionsActive) return;
    s.passSource = sourceSlotId;
    if (part != null) {
      _waitForBlock(s, part);
    } else if (s.state == LooperState.playing && s.hasFreeTracks) {
      _queueOverdub(slotId);
    } else {
      startRecording(slotId);
    }
  }

  /// Ends the pending or current pass of [slotId], whichever it is: gives
  /// up a wait, or stops a recording and keeps what it took. What the
  /// grid's recording cell does when it is tapped again.
  void endPass(String slotId) {
    final s = _requireSession(slotId);
    switch (s.state) {
      case LooperState.waitingForSection:
        _cancelSectionWait(s);
      case LooperState.recordingSection:
        _finishSectionPass(s);
      case LooperState.recording:
      case LooperState.overdubbing:
        stopRecording(slotId);
      case LooperState.waitingForOverdub:
        _cancelOverdubQueue(slotId);
      case LooperState.armed:
      case LooperState.waitingToRecord:
        stop(slotId);
      case LooperState.idle:
      case LooperState.playing:
      case LooperState.waitingForBar:
        break;
    }
  }

  /// The cell a pending or current pass of [s] records into: its part
  /// (null: the free column) and its only instrument (null: every one).
  /// Null when no pass is pending, or when a section pass does not know
  /// its block yet.
  ({SongPart? part, String? source})? passCell(LooperSession s) {
    if (!passPending(s)) return null;
    final source = s.passSource ?? s.recordSourceFilter;
    final sectionPass = s.state == LooperState.waitingForSection ||
        s.state == LooperState.recordingSection;
    if (!sectionPass) return (part: null, source: source);
    final block = s.passBlock;
    return block == null ? null : (part: block.part, source: source);
  }

  /// How far [track] is through its loop right now, from 0 to 1, or null
  /// when it is not playing (the looper is stopped, or the track's section
  /// is not the one the song is in). Drives the grid's playheads.
  double? playbackPhase(String slotId, LoopTrack track) {
    final s = _sessions[slotId];
    final len = track.lengthInBeats;
    if (s == null || !s.isPlayingActive || len == null || len <= 0) {
      return null;
    }
    final beat = _transport.positionInBeats;
    final anchor = _loopAnchor(s, track, beat);
    if (anchor == null) return null;
    final effectiveLen = len / speedMultiplier(track.speed);
    final phase = ((beat - anchor) % effectiveLen) / effectiveLen;
    return track.reversed ? 1 - phase : phase;
  }

  /// Transitions a [playing] session to [waitingForOverdub].
  ///
  /// The session keeps playing until the loop wraps back to phase 0, at which
  /// point [_checkLoopEnd] automatically starts the overdub recording pass.
  void _queueOverdub(String slotId) {
    final s = _requireSession(slotId);
    if (s.state != LooperState.playing) return;
    s.state = LooperState.waitingForOverdub;
    _updateTicker();
    notifyListeners();
  }

  /// Cancels a pending overdub queue and returns to [playing].
  void _cancelOverdubQueue(String slotId) {
    final s = _requireSession(slotId);
    if (s.state != LooperState.waitingForOverdub) return;
    s.state = LooperState.playing;
    s.passSource = null;
    _updateTicker();
    notifyListeners();
  }

  /// Convenience toggle: starts or pauses playback.
  void togglePlay(String slotId) {
    final s = _requireSession(slotId);
    switch (s.state) {
      case LooperState.playing:
      case LooperState.waitingForOverdub:
        pausePlayback(slotId);
      case LooperState.idle:
        startPlayback(slotId);
      case LooperState.waitingForBar:
        // Second tap cancels the pending bar-sync and returns to idle.
        s.state = LooperState.idle;
        _updateTicker();
        notifyListeners();
      default:
        break;
    }
  }

  /// Stops all activity for [slotId] and returns to [LooperState.idle].
  /// Does NOT erase recorded tracks.
  void stop(String slotId) {
    final s = _requireSession(slotId);
    if (s.state == LooperState.idle) return;
    s.state = LooperState.idle;
    s.passBlock = null;
    s.passBuffers.clear();
    s.passSource = null;
    _silenceAllTracks(s);
    _updateTicker();
    notifyListeners();
  }

  /// The Stop button and pedal: a first press stops the looper's loops
  /// ([stop]); a second one, once the looper is already stopped, stops the
  /// transport too. The transport keeps running after the first press
  /// because the drum and bass modules follow it.
  void stopPressed(String slotId) {
    final s = _requireSession(slotId);
    if (s.state != LooperState.idle) {
      stop(slotId);
      return;
    }
    if (_transport.isPlaying) _transport.stop();
  }

  /// Whether the next press of Stop stops the transport rather than the
  /// loops (see [stopPressed]).
  bool stopsTransportNext(LooperSession s) =>
      s.state == LooperState.idle && _transport.isPlaying;

  /// Queues an overdub pass for [slotId], or stops the current overdub.
  ///
  /// - When playing → transitions to [LooperState.waitingForOverdub].
  ///   The actual overdub starts at the next loop phase-0 downbeat.
  /// - When overdubbing → stops the overdub pass and resumes clean playback.
  /// - Ignored in all other states (idle, armed, recording, waitingForBar,
  ///   waitingForOverdub).
  void queueOverdub(String slotId) {
    final s = _requireSession(slotId);
    switch (s.state) {
      case LooperState.playing:
        s.state = LooperState.waitingForOverdub;
        notifyListeners();
      case LooperState.overdubbing:
        stopRecording(slotId);
      default:
        break;
    }
  }

  /// Erases all recorded tracks for [slotId] and resets to idle.
  void clearAll(String slotId) {
    final s = _requireSession(slotId);
    _silenceAllTracks(s);
    s.tracks.clear();
    s.state = LooperState.idle;
    s.passBlock = null;
    s.passBuffers.clear();
    _updateTicker();
    notifyListeners();
    onDataChanged?.call();
  }

  // ── MIDI input ─────────────────────────────────────────────────────────

  /// Records one note played by the instrument in rack slot [sourceSlotId].
  ///
  /// [RackState.playOnSlot] calls this for every note an instrument plays,
  /// after its MIDI FX and scale snapping, so a loop sounds exactly like what
  /// was heard. Notes replayed by the looper itself never come back here,
  /// which is why the looper needs no cables and cannot feed back.
  ///
  /// Notes are kept only while a pass is recording, and only from
  /// [LooperSession.recordSourceFilter] when one is set.
  ///
  /// When the session is in [LooperState.waitingToRecord], this method also
  /// checks whether the transport has crossed the pending downbeat.  This
  /// eliminates the race condition where a MIDI event arrives between the
  /// actual downbeat and the next 10 ms ticker fire — the event triggers the
  /// recording start and is captured instead of being silently dropped.
  void recordFromSource(String sourceSlotId, int status, int data1, int data2) {
    // CC events are handled globally by CcMappingService → onLooperSystemAction
    // (see rack_screen.dart), not recorded into the loop.
    final isCc = (status & 0xF0) == 0xB0;
    if (isCc) return;

    final isNoteOn = (status & 0xF0) == 0x90 && data2 > 0;
    if (isNoteOn) _markActivity(sourceSlotId);

    for (final s in _sessions.values) {
      _recordInto(s, sourceSlotId, status, data1, data2);
    }
  }

  /// Notes that [sourceSlotId] just played a note, bumping [inputActivity]
  /// only when the instrument had been silent for [activityGapMs].
  void _markActivity(String sourceSlotId) {
    final now = DateTime.now().millisecondsSinceEpoch;
    final last = lastNoteOnMsBySource[sourceSlotId];
    lastNoteOnMsBySource[sourceSlotId] = now;
    if (last == null || now - last > activityGapMs) inputActivity.value++;
  }

  /// Appends one event from [sourceSlotId] to the pass buffer of [s], if [s]
  /// is recording and accepts that instrument.
  void _recordInto(
    LooperSession s,
    String sourceSlotId,
    int status,
    int data1,
    int data2,
  ) {
    final filter = s.passSource ?? s.recordSourceFilter;
    if (filter != null && filter != sourceSlotId) return;

    // If we are waiting for the next bar boundary to start recording, check
    // whether the transport has reached (or is within tolerance of) the target
    // downbeat.  A human playing "on the beat" will often fire a note-on a few
    // milliseconds early; 0.1 beats (~50 ms at 120 BPM) matches the tolerance
    // used by _isAtBarBoundary.  Notes inside this window are captured and
    // snapped to beat offset 0 — they are musically "on the downbeat".
    if (s.state == LooperState.waitingToRecord) {
      final pos = _transport.positionInBeats;
      if (pos < s.pendingRecordDownbeat - _kBarBoundaryTolerance) return;
      _activateRecording(s, s.pendingRecordDownbeat);
    }
    // Same for a section pass: a note right on (or just before) the
    // block's downbeat starts it.
    if (s.state == LooperState.waitingForSection ||
        s.state == LooperState.recordingSection) {
      _followSectionPass(s, _transport.positionInBeats);
    }

    if (!s.isRecordingActive) return;

    // A section pass counts from the start of its block, a free one from
    // the start of the loop. Clamp to 0 so that notes arriving in the
    // pre-downbeat tolerance window are placed at the very start of the
    // loop, not at a negative offset.
    final passStart = s.state == LooperState.recordingSection
        ? s.passBlock!.startBeat
        : s.recordingStartBeat;
    final beatOffset =
        (_transport.positionInBeats - passStart).clamp(0.0, double.infinity);
    s.passBuffers.putIfAbsent(sourceSlotId, () => []).add(TimestampedMidiEvent(
          beatOffset: beatOffset,
          status: status,
          data1: data1,
          data2: data2,
        ));
  }

  /// Forgets the instrument [sourceSlotId], which left the rack: a session
  /// told to record only that instrument goes back to recording every one.
  /// Its tracks stay (silent orphans the user can move to another one).
  void forgetSource(String sourceSlotId) {
    lastNoteOnMsBySource.remove(sourceSlotId);
    var changed = false;
    for (final s in _sessions.values) {
      if (s.recordSourceFilter != sourceSlotId) continue;
      s.recordSourceFilter = null;
      changed = true;
    }
    if (!changed) return;
    notifyListeners();
    onDataChanged?.call();
  }

  /// Sets which instrument the next recording passes listen to; null records
  /// every instrument that plays.
  void setRecordSourceFilter(String slotId, String? sourceSlotId) {
    final s = _sessions[slotId];
    if (s == null) return;
    s.recordSourceFilter = sourceSlotId;
    notifyListeners();
    onDataChanged?.call();
  }

  // ── Track modifiers ────────────────────────────────────────────────────

  /// Toggles the mute state of [trackId] in [slotId].
  void toggleMute(String slotId, String trackId) {
    final track = _findTrack(slotId, trackId);
    if (track == null) return;
    track.muted = !track.muted;
    notifyListeners();
  }

  /// Toggles the reversed flag of [trackId] in [slotId].
  void toggleReverse(String slotId, String trackId) {
    final track = _findTrack(slotId, trackId);
    if (track == null) return;
    track.reversed = !track.reversed;
    notifyListeners();
  }

  /// Sets the volume scale (0.0–1.0) for [trackId] in [slotId].
  void setVolume(String slotId, String trackId, double volume) {
    final track = _findTrack(slotId, trackId);
    if (track == null) return;
    track.volumeScale = volume.clamp(0.0, 1.0);
    notifyListeners();
  }

  /// Sets the [speed] modifier for [trackId] in [slotId].
  void setSpeed(String slotId, String trackId, LoopTrackSpeed speed) {
    final track = _findTrack(slotId, trackId);
    if (track == null) return;
    track.speed = speed;
    notifyListeners();
  }

  /// Moves [trackId] to the instrument in rack slot [sourceSlotId]: the
  /// track replays there from now on (record on a piano, play on a bass).
  void setTrackSource(String slotId, String trackId, String sourceSlotId) {
    final track = _findTrack(slotId, trackId);
    if (track == null) return;
    // Release the notes held on the old instrument before switching.
    _silenceTrack(track);
    track.sourceSlotId = sourceSlotId;
    notifyListeners();
    onDataChanged?.call();
  }

  /// Removes [trackId] from [slotId].
  ///
  /// Triggers [onDataChanged] so the project is autosaved — without this,
  /// a deleted overdub track would reappear after an app restart.
  void removeTrack(String slotId, String trackId) {
    final s = _sessions[slotId];
    if (s == null) return;
    final track = _findTrack(slotId, trackId);
    if (track != null) _silenceTrack(track);
    s.tracks.removeWhere((t) => t.id == trackId);
    // If all tracks are gone, reset to idle so the slot behaves like new.
    if (s.tracks.isEmpty) s.state = LooperState.idle;
    notifyListeners();
    onDataChanged?.call();
  }

  // ── Editing ────────────────────────────────────────────────────────────

  /// Replaces the notes of the layer [layerId] with [notes], as drawn on the
  /// piano roll. The layer's other events (controllers, pitch bends) stay.
  ///
  /// Notes still sounding from the old version are released first, so an
  /// edit made while the loop plays never leaves a key held.
  void setLayerNotes(String slotId, String layerId, List<ClipNote> notes) {
    final layer = _findTrack(slotId, layerId);
    if (layer == null) return;
    _silenceTrack(layer);
    final others = splitNotes(layer.events, layer.lengthInBeats).others;
    layer.events
      ..clear()
      ..addAll(joinNotes(notes, others));
    layer.markEdited();
    notifyListeners();
    onDataChanged?.call();
  }

  /// Replaces the tracker effects of the layer [layerId] with [effects]
  /// (arpeggios, slides, cuts… written on the tracker's lines), heard from
  /// the next pass of the loop.
  void setLayerEffects(String slotId, String layerId, List<TrackerEffect> effects) {
    final layer = _findTrack(slotId, layerId);
    if (layer == null) return;
    _silenceTrack(layer);
    layer.effects
      ..clear()
      ..addAll(effects)
      ..sort((a, b) => a.beat.compareTo(b.beat));
    layer.markEdited();
    notifyListeners();
    onDataChanged?.call();
  }

  /// Makes an empty clip for the instrument [sourceSlotId] in [part] (null:
  /// the free column), to be written on the piano roll, and returns its
  /// only layer.
  ///
  /// A part's clip is as long as the part's first block in the song form.
  /// A free clip is as long as the free loops already there, so they stay
  /// aligned, or [freeBars] bars when there are none.
  LoopTrack createClip(
    String slotId,
    String sourceSlotId,
    SongPart? part, {
    int freeBars = 4,
  }) {
    final s = _requireSession(slotId);
    final layer = LoopTrack(
      id: 'track_${DateTime.now().microsecondsSinceEpoch}',
      sourceSlotId: sourceSlotId,
      section: part?.kind,
      partName: part?.name,
      lengthInBeats: _newClipLength(s, part, freeBars),
      quantize: s.quantize,
    );
    s.tracks.add(layer);
    notifyListeners();
    return layer;
  }

  // ── Sound library ──────────────────────────────────────────────────────

  /// The project's library sounds, in the order they were made.
  List<LibrarySound> get sounds =>
      List.unmodifiable(projectSession.sounds);

  /// The tracks that play a library sound, in the order they were added.
  List<SoundTrack> get soundTracks =>
      List.unmodifiable(projectSession.soundTracks);

  /// The library sound [soundId], or null when there is none.
  LibrarySound? soundById(String? soundId) =>
      projectSession.sounds.where((x) => x.id == soundId).firstOrNull;

  /// The sound track whose instance is [voiceId], or null.
  SoundTrack? soundTrack(String? voiceId) =>
      projectSession.soundTracks.where((t) => t.voiceId == voiceId).firstOrNull;

  /// The library sound the sound track [voiceId] plays, or null when it
  /// is no sound track or its sound is gone.
  LibrarySound? soundOfTrack(String? voiceId) =>
      soundById(soundTrack(voiceId)?.soundId);

  /// How many sound tracks play [soundId].
  int tracksUsing(String soundId) =>
      projectSession.soundTracks.where((t) => t.soundId == soundId).length;

  /// Each sound track's instance id with the sound it plays: what the rack
  /// runs hidden instances for. A track whose sound is gone is left out,
  /// and stays silent.
  Map<String, LibrarySound> get soundVoices => {
        for (final t in projectSession.soundTracks)
          if (soundById(t.soundId) case final sound?) t.voiceId: sound,
      };

  /// Puts a new sound in the library, named [name], with the engine
  /// [engine]'s parameters [params]; returns it.
  LibrarySound addSound(
    String name,
    Map<String, dynamic> params, {
    String engine = kChipPluginId,
  }) {
    final sound = LibrarySound(
      id: 'snd_${_newId()}',
      name: name,
      engine: engine,
      params: params,
    );
    projectSession.sounds.add(sound);
    _soundsChanged();
    return sound;
  }

  /// Sets the parameters of the library sound [soundId] to [params]: every
  /// track that plays it changes with it. Does nothing when they are the
  /// same already, so a module saving its own edit back makes no loop.
  void setSoundParams(String soundId, Map<String, dynamic> params) {
    final sound = soundById(soundId);
    if (sound == null || mapEquals(sound.params, params)) return;
    sound.params
      ..clear()
      ..addAll(params);
    _soundsChanged();
  }

  /// Renames the library sound [soundId].
  void renameSound(String soundId, String name) {
    final sound = soundById(soundId);
    final trimmed = name.trim();
    if (sound == null || trimmed.isEmpty || sound.name == trimmed) return;
    sound.name = trimmed;
    _soundsChanged();
  }

  /// Removes the library sound [soundId], when no track plays it. Returns
  /// whether it was removed.
  bool deleteSound(String soundId) {
    if (tracksUsing(soundId) > 0) return false;
    final before = projectSession.sounds.length;
    projectSession.sounds.removeWhere((x) => x.id == soundId);
    if (projectSession.sounds.length == before) return false;
    _soundsChanged();
    return true;
  }

  /// Adds a track that plays the library sound [soundId]; returns the id of
  /// its instance, which its loops are recorded under.
  String addSoundTrack(String soundId) {
    final voiceId = '$kSoundVoicePrefix${_newId()}';
    projectSession.soundTracks.add(SoundTrack(voiceId, soundId));
    _soundsChanged();
    return voiceId;
  }

  /// Makes the sound track [voiceId] play the library sound [soundId]
  /// instead: its clips stay, and sound with the new sound.
  void setTrackSound(String voiceId, String soundId) {
    final track = soundTrack(voiceId);
    if (track == null || track.soundId == soundId) return;
    track.soundId = soundId;
    _soundsChanged();
  }

  /// Removes the sound track [voiceId] and its clips. Its sound stays in
  /// the library.
  void removeSoundTrack(String voiceId) {
    final s = projectSession;
    final before = s.soundTracks.length;
    s.soundTracks.removeWhere((t) => t.voiceId == voiceId);
    if (s.soundTracks.length == before) return;
    s.tracks.removeWhere((t) => t.sourceSlotId == voiceId);
    if (s.recordSourceFilter == voiceId) s.recordSourceFilter = null;
    _soundsChanged();
  }

  /// A fresh id, unique within the project.
  int _newId() {
    final now = DateTime.now().microsecondsSinceEpoch;
    _lastId = now > _lastId ? now : _lastId + 1;
    return _lastId;
  }

  /// The last id [_newId] gave, so two made in the same microsecond differ.
  int _lastId = 0;

  /// Tells the listeners (the rack's hidden instances, the screens) and the
  /// autosave that the library or its tracks changed.
  void _soundsChanged() {
    notifyListeners();
    onDataChanged?.call();
  }

  /// Adds finished [layers] to the looper of [slotId] in one go, as an
  /// imported file brings them (see `applyMidiImport`): each already
  /// names its instrument, its part or block, its length and its events.
  /// The looper's state is left alone: Play starts them like any clip.
  void addLayers(String slotId, List<LoopTrack> layers) {
    if (layers.isEmpty) return;
    _requireSession(slotId).tracks.addAll(layers);
    notifyListeners();
    onDataChanged?.call();
  }

  /// Detaches the block [blockId] of the song form from its part on the
  /// instrument [sourceSlotId]: the block gets a clip of its own, a copy of
  /// its part's clip (every layer), which can then change without touching
  /// the other blocks of that part. Returns the new clip's layers; when the
  /// part had no clip there, one empty layer, as long as the block, to be
  /// written.
  List<LoopTrack> detachBlock(String slotId, String sourceSlotId, String blockId) {
    final s = _requireSession(slotId);
    final song = this.song;
    final block = song?.form.blocks.where((b) => b.id == blockId).firstOrNull;
    if (song == null || block == null) return const [];
    if (_isDetached(s, sourceSlotId, blockId)) {
      return [
        for (final t in s.tracks)
          if (t.blockId == blockId && t.sourceSlotId == sourceSlotId) t,
      ];
    }
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final part = [
      for (final t in s.tracks)
        if (t.part == block.part &&
            t.blockId == null &&
            t.sourceSlotId == sourceSlotId)
          t,
    ];
    final copies = [
      for (final (i, t) in part.indexed) _copyIntoBlock(t, blockId, 'track_${stamp}_$i'),
    ];
    if (copies.isEmpty) {
      copies.add(LoopTrack(
        id: 'track_${stamp}_0',
        sourceSlotId: sourceSlotId,
        section: block.kind,
        partName: block.partName,
        blockId: blockId,
        lengthInBeats: song.blockBars(block) * song.barBeats,
        quantize: s.quantize,
      ));
    }
    // The part's loops step aside in that block from now on: let go of
    // what they hold so nothing hangs when the copy takes over.
    for (final t in part) {
      _silenceTrack(t);
    }
    s.tracks.addAll(copies);
    notifyListeners();
    onDataChanged?.call();
    return copies;
  }

  /// A copy of the loop [t] that plays in the block [blockId] only, under
  /// the name [id].
  LoopTrack _copyIntoBlock(LoopTrack t, String blockId, String id) => LoopTrack(
        id: id,
        sourceSlotId: t.sourceSlotId,
        section: t.section,
        partName: t.partName,
        blockId: blockId,
        lengthInBeats: t.lengthInBeats,
        events: t.events,
        effects: t.effects,
        muted: t.muted,
        reversed: t.reversed,
        speed: t.speed,
        quantize: t.quantize,
        volumeScale: t.volumeScale,
      );

  /// Ties the block [blockId] back to its part on the instrument
  /// [sourceSlotId]: its own clip is erased and the block plays its part's
  /// clip again, like the other blocks of that part.
  void reattachBlock(String slotId, String sourceSlotId, String blockId) {
    final s = _requireSession(slotId);
    final own = [
      for (final t in s.tracks)
        if (t.blockId == blockId && t.sourceSlotId == sourceSlotId) t,
    ];
    if (own.isEmpty) return;
    for (final t in own) {
      _silenceTrack(t);
      s.tracks.remove(t);
    }
    notifyListeners();
    onDataChanged?.call();
  }

  /// Length in beats of a new clip of [part] in [s]: see [createClip].
  double _newClipLength(LooperSession s, SongPart? part, int freeBars) {
    final barBeats = _transport.timeSigNumerator.toDouble();
    if (part == null) {
      return s.freeTracks.firstOrNull?.lengthInBeats ?? freeBars * barBeats;
    }
    final song = this.song;
    final block = song?.form.blocks.where((b) => b.part == part).firstOrNull;
    if (song == null || block == null) return freeBars * barBeats;
    return song.blockBars(block) * song.barBeats;
  }

  // ── Frozen generator lines ─────────────────────────────────────────────

  /// Whether the transport was playing at its last change, to catch Play.
  bool _transportWasPlaying = false;

  /// The transport changed. On Play, a looper with a frozen generator line
  /// starts with it: the drums played with the transport before they were
  /// frozen, and their clips must too, without a second press on the
  /// looper's own Play. The other clips then play along, as on that press.
  void _onTransportForFrozenLines() {
    final playing = _transport.isPlaying;
    final started = playing && !_transportWasPlaying;
    _transportWasPlaying = playing;
    if (started) _startForFrozenLines();
  }

  /// Starts the project's looper when it is idle and a frozen line has
  /// notes to play.
  void _startForFrozenLines() {
    final s = projectSession;
    if (s.state != LooperState.idle) return;
    final frozen = s.tracks.any((t) =>
        s.frozenGenerators.contains(t.sourceSlotId) &&
        !t.muted &&
        t.events.isNotEmpty);
    if (frozen) startPlayback(kProjectLooperId);
  }

  /// Whether the line of the generator [generatorId] is frozen into notes.
  bool isFrozenLine(String generatorId) =>
      projectSession.frozenGenerators.contains(generatorId);

  /// The layers that play, or played, the line of [generatorId]: its
  /// frozen clips, or, after [unfreezeLine], those kept aside.
  List<LoopTrack> lineLayers(String generatorId) => [
        for (final t in projectSession.tracks)
          if (t.sourceSlotId == generatorId) t,
      ];

  /// Freezes the line of the generator [generatorId] into notes: [blocks]
  /// holds what it plays in each block of the song form, in form order
  /// (from `DrumGeneratorEngine.freezeForm` or
  /// `BassGeneratorEngine.freezeForm`), each note in beats from its
  /// block's start.
  ///
  /// Each part gets one clip, what its first block plays. A later block of
  /// that part that plays something else (another fill, another groove)
  /// gets a clip of its own, a detached block, so the song plays exactly
  /// what the generator did. Clips already there for that generator (kept
  /// aside after [unfreezeLine]) are replaced. From now on the generator
  /// stays silent and its clips play; when the transport is playing, the
  /// looper starts so the line goes on without a gap.
  ///
  /// Returns what was made, and what [undoFreeze] needs to take it back;
  /// null when the song form does not match [blocks].
  FreezeOutcome? freezeLine(String generatorId, List<List<ClipNote>> blocks) {
    final song = this.song;
    final s = projectSession;
    if (song == null || blocks.length != song.form.blocks.length) return null;
    final replaced = lineLayers(generatorId);
    final wasFrozen = s.frozenGenerators.contains(generatorId);
    for (final t in replaced) {
      _silenceTrack(t);
      s.tracks.remove(t);
    }
    final made = _frozenLayers(song, generatorId, blocks);
    s.tracks.addAll(made);
    s.frozenGenerators.add(generatorId);
    if (_transport.isPlaying) _startForFrozenLines();
    notifyListeners();
    onDataChanged?.call();
    return FreezeOutcome(
      generatorId: generatorId,
      clips: made.where((t) => t.blockId == null).length,
      detached: made.where((t) => t.blockId != null).length,
      made: [for (final t in made) t.id],
      replaced: replaced,
      wasFrozen: wasFrozen,
    );
  }

  /// The layers of a frozen line, one per part and one per block of a part
  /// that plays something else than the part's first block.
  List<LoopTrack> _frozenLayers(
    SongStructure song,
    String generatorId,
    List<List<ClipNote>> blocks,
  ) {
    final form = song.form;
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final made = <LoopTrack>[];
    LoopTrack layer(int i, {String? blockId}) {
      final block = form.blocks[i];
      return LoopTrack(
        id: 'track_${stamp}_${made.length}',
        sourceSlotId: generatorId,
        section: block.kind,
        partName: block.partName,
        blockId: blockId,
        lengthInBeats: song.blockBars(block) * song.barBeats,
        events: joinNotes(blocks[i], const []),
      );
    }

    for (final part in form.parts) {
      final first = form.blocks.indexWhere((b) => b.part == part);
      if (first < 0) continue;
      made.add(layer(first));
      for (var i = first + 1; i < form.blocks.length; i++) {
        final block = form.blocks[i];
        if (block.part != part || block.id == null) continue;
        final same = song.blockBars(block) == song.blockBars(form.blocks[first]) &&
            sameNotes(blocks[i], blocks[first]);
        if (!same) made.add(layer(i, blockId: block.id));
      }
    }
    return made;
  }

  /// Whether [a] and [b] are the same notes, at the same places, a
  /// hair of rounding aside. The freeze sheet uses it to say beforehand
  /// how many blocks will be detached.
  static bool sameNotes(List<ClipNote> a, List<ClipNote> b) {
    if (a.length != b.length) return false;
    String key(ClipNote n) =>
        '${(n.start * 960).round()}:${(n.length * 960).round()}:${n.pitch}:${n.velocity}';
    final ka = a.map(key).toList()..sort();
    final kb = b.map(key).toList()..sort();
    for (var i = 0; i < ka.length; i++) {
      if (ka[i] != kb[i]) return false;
    }
    return true;
  }

  /// Takes back a [freezeLine]: its clips go, the clips it replaced come
  /// back, and the line is frozen again only if it was before.
  void undoFreeze(FreezeOutcome outcome) {
    final s = projectSession;
    final made = outcome.made.toSet();
    for (final t in s.tracks.where((t) => made.contains(t.id)).toList()) {
      _silenceTrack(t);
      s.tracks.remove(t);
    }
    s.tracks.addAll(outcome.replaced);
    if (!outcome.wasFrozen) s.frozenGenerators.remove(outcome.generatorId);
    notifyListeners();
    onDataChanged?.call();
  }

  /// Lets the generator [generatorId] play its line again. Its clips are
  /// kept aside, muted, until [replayKeptLine] plays them again or
  /// [deleteKeptLine] erases them.
  void unfreezeLine(String generatorId) {
    final s = projectSession;
    if (!s.frozenGenerators.remove(generatorId)) return;
    for (final t in lineLayers(generatorId)) {
      _silenceTrack(t);
      t.muted = true;
    }
    notifyListeners();
    onDataChanged?.call();
  }

  /// Freezes the line of [generatorId] again on the clips kept aside by
  /// [unfreezeLine], as they were: they play and the generator is silent.
  void replayKeptLine(String generatorId) {
    final kept = lineLayers(generatorId);
    if (kept.isEmpty) return;
    for (final t in kept) {
      t.muted = false;
    }
    projectSession.frozenGenerators.add(generatorId);
    if (_transport.isPlaying) _startForFrozenLines();
    notifyListeners();
    onDataChanged?.call();
  }

  /// Erases the clips of [generatorId] kept aside by [unfreezeLine].
  void deleteKeptLine(String generatorId) {
    final s = projectSession;
    if (s.frozenGenerators.contains(generatorId)) return;
    final kept = lineLayers(generatorId);
    if (kept.isEmpty) return;
    for (final t in kept) {
      _silenceTrack(t);
      s.tracks.remove(t);
    }
    notifyListeners();
    onDataChanged?.call();
  }

  // ── Transport-arm bridge ───────────────────────────────────────────────

  /// Called by the rack screen when the global transport starts playing.
  ///
  /// Any [armed] session transitions immediately to [recording] so that
  /// recording starts in sync with the beat.
  void onTransportPlay() {
    bool changed = false;
    for (final entry in _sessions.entries) {
      if (entry.value.state == LooperState.armed) {
        _beginRecordingPass(entry.value);
        entry.value.state = LooperState.recording;
        changed = true;
      }
    }
    if (changed) {
      _updateTicker();
      notifyListeners();
    }
  }

  // ── Playback position queries ──────────────────────────────────────────

  /// Returns the 0-based bar index currently being replayed for [track] inside
  /// [slotId]'s session, or null when the session is not playing.
  ///
  /// Accounts for the track's [LoopTrackSpeed] so a ½× track that spans 2 bars
  /// of the transport clock still reports the correct bar within its own
  /// loop-beat space.
  int? currentPlaybackBarForTrack(String slotId, LoopTrack track) {
    final s = _sessions[slotId];
    if (s == null || !s.isPlayingActive) return null;
    if (track.lengthInBeats == null) return null;

    final loopLen = track.lengthInBeats!;
    final mul = speedMultiplier(track.speed);

    // Effective length in transport-clock beats.
    final effectiveLen = loopLen / mul;

    // A section loop runs from the start of its block, and only in it.
    final anchor = _loopAnchor(s, track, _transport.positionInBeats);
    if (anchor == null) return null;

    // Current phase within the loop in loop-beat space (0 → loopLen).
    final rawPhase =
        (_transport.positionInBeats - anchor) % effectiveLen;
    final loopPhase = rawPhase * mul;

    return (loopPhase / _transport.timeSigNumerator).floor();
  }

  /// The beat [track]'s loop counts from at [beat]: the start of the loop
  /// for a free loop, the start of the current block for a section loop —
  /// or null when that section is not playing.
  double? _loopAnchor(LooperSession s, LoopTrack track, double beat) {
    final section = track.section;
    if (section == null) return s.recordingStartBeat;
    final spot = song?.spotAt(beat);
    if (spot == null || !_playsInBlock(s, track, spot)) return null;
    return spot.startBeat;
  }

  /// Whether the section loop [track] of [s] plays in the block at [spot].
  ///
  /// A detached block's loop plays in that block only. A part's loop plays
  /// in every block of its part, except where this instrument has a
  /// detached clip of its own: that block plays its clip instead.
  bool _playsInBlock(LooperSession s, LoopTrack track, SongSpot? spot) {
    final blocks = song?.form.blocks;
    if (spot == null || blocks == null || spot.block >= blocks.length) {
      return false;
    }
    final blockId = blocks[spot.block].id;
    final own = track.blockId;
    if (own != null) return own == blockId;
    if (spot.part != track.part) return false;
    return !_isDetached(s, track.sourceSlotId, blockId);
  }

  /// Whether the block [blockId] has a detached clip on the instrument
  /// [sourceSlotId] in [s].
  bool _isDetached(LooperSession s, String? sourceSlotId, String? blockId) =>
      blockId != null &&
      s.tracks.any((t) => t.blockId == blockId && t.sourceSlotId == sourceSlotId);

  // ── JSON persistence ───────────────────────────────────────────────────

  /// The project's looper as the project file keeps it (`sequencer`): its
  /// loops and recording choices; playing state is never saved.
  Map<String, dynamic> toJson() => projectSession.toJson();

  /// Loads the project's looper from [json], written by [toJson]. Other
  /// sessions (tests only) are dropped; an empty [json] gives an empty
  /// looper, which a project always has.
  void loadFromJson(Map<String, dynamic> json) {
    _sessions.clear();
    ensureSession(kProjectLooperId);
    projectSession.loadFromJson(json);
    _updateTicker();
    notifyListeners();
  }

  // ── Internal helpers ───────────────────────────────────────────────────

  /// Returns the session for [slotId], throwing if it does not exist.
  LooperSession _requireSession(String slotId) {
    final s = _sessions[slotId];
    if (s == null) throw StateError('No looper session for slot $slotId');
    return s;
  }

  /// Initialises a new recording pass on [session]: empties the per-source
  /// buffers and snaps [recordingStartBeat] to the preceding bar-1 downbeat.
  /// The tracks themselves are created when the pass ends ([_commitPass]).
  ///
  /// Snapping to the bar boundary (rather than using the exact transport
  /// position) ensures that event offsets are bar-relative from the start.
  /// This makes playback alignment independent of the volatile
  /// [recordingStartBeat] value: [_activatePlayback] can set
  /// `recordingStartBeat = anchorBeat` (any downbeat) and every event fires
  /// at the correct position within the bar grid — whether it is the first
  /// play, a stop/restart, or a project reload.
  void _beginRecordingPass(LooperSession session) {
    // Lock the slot-level quantize setting at recording start; it is stamped
    // onto every track the pass creates and persisted in the project.
    session.passBuffers.clear();
    session.passQuantize = session.quantize;

    // Snap to the bar-1 downbeat at or before the current transport position.
    // Transport downbeats are at beats 1, 5, 9, … → floor in bar-space then
    // convert back to beat-space.
    final pos = _transport.positionInBeats;
    final beatsPerBar = _transport.timeSigNumerator.toDouble();
    final barIndex = ((pos - 1.0) / beatsPerBar).floor();
    session.recordingStartBeat = 1.0 + barIndex * beatsPerBar;

    session.prevBeatFloor = pos;
  }

  /// Quantises [rawBeats] to the nearest whole-bar boundary.
  ///
  /// A bar is [_transport.timeSigNumerator] beats long.  The result is always
  /// at least one full bar so that very short recordings are still usable.
  ///
  /// Uses `round()` instead of `ceil()` so that pressing stop a few beats
  /// past a bar boundary snaps back to that boundary rather than adding a
  /// full extra bar of silence before the loop restarts.
  double _quantiseToBar(double rawBeats) {
    final beatsPerBar = _transport.timeSigNumerator.toDouble();
    final bars = (rawBeats / beatsPerBar).round().clamp(1, 1 << 20);
    return bars * beatsPerBar;
  }

  /// Sorts [track.events] by beat offset so playback iteration is O(scan).
  void _sortTrackEvents(LoopTrack track) {
    track.events.sort((a, b) => a.beatOffset.compareTo(b.beatOffset));
    track.markEdited();
  }

  // ── Record-stop quantization ────────────────────────────────────────────

  /// Sets the [LoopQuantize] grid for [slotId].
  ///
  /// The value is slot-level: it is stamped onto every new [LoopTrack] created
  /// by a subsequent recording pass (first-pass or overdub), then applied at
  /// record-stop time.  Existing completed tracks are not retroactively snapped.
  void setQuantize(String slotId, LoopQuantize quantize) {
    final s = _sessions[slotId];
    if (s == null) return;
    s.quantize = quantize;
    notifyListeners();
    onDataChanged?.call();
  }

  /// Snaps all [LoopTrack.events] offsets to the nearest grid line defined by
  /// [track.quantize], keeping every offset inside `[0, lengthInBeats)`.
  ///
  /// After snapping the list is re-sorted because snapping can change the
  /// relative order of closely spaced events (e.g. a note-on at beat 0.9 and
  /// a note-off at beat 1.05 may both snap to beat 1.0, and ordering matters
  /// for correct note-on/off pairing during playback).
  ///
  /// A minimum 1-grid-step gap between a note-on and its matching note-off is
  /// enforced: if they snap to the same offset, the note-off is pushed one
  /// grid step forward.  This prevents zero-duration notes that would silently
  /// be dropped by some synthesisers.
  void _applyQuantization(LoopTrack track) {
    final loopLen = track.lengthInBeats;
    if (loopLen == null || loopLen <= 0) return;

    final grid = track.quantize.gridBeats;

    // First pass: snap every offset to the nearest grid line, clamped to the
    // loop boundary so no event can land exactly at or beyond loopLen.
    final snapped = track.events.map((e) {
      final raw = _snapBeat(e.beatOffset, grid).clamp(0.0, loopLen - grid);
      return TimestampedMidiEvent(
        beatOffset: raw,
        status: e.status,
        data1: e.data1,
        data2: e.data2,
      );
    }).toList();

    // Second pass: ensure note-off events are at least one grid step after
    // their paired note-on to avoid zero-duration notes.
    //
    // We track each note's last seen note-on beat (keyed by data1 = pitch) and
    // push a note-off that landed on the same beat one grid step forward.
    final Map<int, double> lastNoteOnBeat = {};
    final adjusted = snapped.map((e) {
      // Note-on: status high nibble = 0x9, velocity > 0.
      final isNoteOn = (e.status & 0xF0) == 0x90 && e.data2 > 0;
      // Note-off: status high nibble = 0x8, or note-on with velocity = 0.
      final isNoteOff =
          (e.status & 0xF0) == 0x80 || ((e.status & 0xF0) == 0x90 && e.data2 == 0);

      if (isNoteOn) {
        lastNoteOnBeat[e.data1] = e.beatOffset;
        return e;
      }

      if (isNoteOff) {
        final onBeat = lastNoteOnBeat[e.data1];
        if (onBeat != null && e.beatOffset <= onBeat) {
          // Push the note-off one grid step forward, staying inside the loop.
          final pushed = (onBeat + grid).clamp(0.0, loopLen);
          return TimestampedMidiEvent(
            beatOffset: pushed,
            status: e.status,
            data1: e.data1,
            data2: e.data2,
          );
        }
      }

      return e;
    }).toList();

    track.events
      ..clear()
      ..addAll(adjusted);
    _sortTrackEvents(track);
  }

  /// Snaps [beat] to the nearest multiple of [grid].
  double _snapBeat(double beat, double grid) =>
      (beat / grid).round() * grid;

  LoopTrack? _findTrack(String slotId, String trackId) =>
      _sessions[slotId]
          ?.tracks
          .where((t) => t.id == trackId)
          .firstOrNull;

  // ── Ticker management ──────────────────────────────────────────────────

  /// Starts or stops the 10 ms playback ticker based on whether any session
  /// is actively recording or playing.
  void _updateTicker() {
    // isPlayingActive already covers waitingForOverdub.
    final needsTicker = _sessions.values.any(
      (s) =>
          s.isPlayingActive ||
          s.isRecordingActive ||
          s.state == LooperState.waitingForBar ||
          s.state == LooperState.waitingToRecord,
    );
    if (needsTicker && _ticker == null) {
      _ticker = Timer.periodic(const Duration(milliseconds: 10), _tick);
    } else if (!needsTicker && _ticker != null) {
      _ticker!.cancel();
      _ticker = null;
    }
  }

  // ── Playback tick ──────────────────────────────────────────────────────

  /// Fires on every 10 ms timer tick.
  ///
  /// For each playing session, advances per-track playheads and emits any
  /// MIDI events that have become due since the last tick.  Also handles:
  /// - Beat-crossing detection for bar-strip highlight updates.
  /// - "Just missed a downbeat" snap-to-start for loop phase alignment.
  /// - Transport stop detection (pauses all active sessions).
  void _tick(Timer _) {
    if (!_transport.isPlaying) {
      _handleTransportStopped();
      return;
    }

    final currentBeat = _transport.positionInBeats;

    for (final session in _sessions.values) {
      _tickSession(session, currentBeat);
    }
  }

  void _handleTransportStopped() {
    bool changed = false;
    for (final entry in _sessions.entries) {
      final s = entry.value;
      if (s.isPlayingActive ||
          s.isRecordingActive ||
          s.state == LooperState.waitingForBar ||
          s.state == LooperState.waitingToRecord) {
        // isPlayingActive already covers waitingForOverdub.
        s.state = LooperState.idle;
        s.passBlock = null;
        s.passBuffers.clear();
        _silenceAllTracks(s);
        changed = true;
      }
    }
    if (changed) {
      _updateTicker();
      notifyListeners();
    }
  }

  void _tickSession(LooperSession session, double currentBeat) {
    // If we are waiting for a bar boundary to start recording, check for the
    // downbeat and return early — no events are captured until the bar fires.
    if (session.state == LooperState.waitingToRecord) {
      _checkWaitingToRecord(session, currentBeat);
      return;
    }

    // If we are waiting for a bar boundary to start playback, check for it
    // and return early — no MIDI playback until the bar fires.
    if (session.state == LooperState.waitingForBar) {
      _checkWaitingForBar(session, currentBeat);
      return;
    }

    // Start or end a section pass on its block's boundaries.
    if (session.state == LooperState.waitingForSection ||
        session.state == LooperState.recordingSection) {
      _followSectionPass(session, currentBeat);
    }

    // Detect bar-boundary crossings to update the bar-strip highlight.
    _detectBeatCrossings(session, currentBeat);

    if (session.isPlayingActive) {
      final slotId = _slotIdFor(session);
      // Where the song is, once per tick, for the section loops.
      final spot = song?.spotAt(currentBeat);
      for (final track in session.tracks) {
        if (track.muted || track.lengthInBeats == null) continue;
        if (track.section == null) {
          _tickTrack(session, track, currentBeat);
        } else {
          _tickSectionTrack(session, track, spot, currentBeat);
        }
      }

      // Check for loop-boundary transitions.  Must run AFTER _tickTrack so
      // prevPlaybackBeat still holds the pre-tick value needed for wrap
      // detection (session.prevPlaybackBeat is updated at the end of this
      // method, after this block).
      if (session.state == LooperState.waitingForOverdub) {
        _checkLoopEnd(session, currentBeat);
      } else if (session.state == LooperState.overdubbing && slotId != null) {
        _checkOverdubEnd(session, currentBeat, slotId);
      }
    }

    // Advance the stored beat so the next tick has an accurate previous
    // position.  Updated even when not playing so it is fresh when playback
    // resumes (avoids a large catch-up window on the very first playing tick).
    session.prevPlaybackBeat = currentBeat;
  }

  /// Returns true if the loop phase wrapped between the previous tick and now.
  ///
  /// Uses the first completed track's length as the canonical loop length.
  /// The same wrap-detection logic as [_tickTrack]: prevPhase > currentPhase
  /// means the phase counter rolled over from near [loopLen] back to 0.
  bool _loopJustWrapped(LooperSession session, double currentBeat) {
    // Overdubs follow the free loops; section loops have their own blocks.
    final ref = session.freeTracks.firstOrNull;
    if (ref == null) return false;

    final effectiveLen = ref.lengthInBeats! / speedMultiplier(ref.speed);
    final prevPhase =
        (session.prevPlaybackBeat - session.recordingStartBeat) % effectiveLen;
    final currentPhase =
        (currentBeat - session.recordingStartBeat) % effectiveLen;
    return prevPhase > currentPhase;
  }

  /// Starts the queued overdub pass when the loop wraps back to phase 0.
  ///
  /// Called from [_tickSession] when [LooperState.waitingForOverdub].
  void _checkLoopEnd(LooperSession session, double currentBeat) {
    if (!_loopJustWrapped(session, currentBeat)) return;
    _beginRecordingPass(session);
    session.state = LooperState.overdubbing;
    notifyListeners();
  }

  /// Auto-stops the current overdub pass when the loop completes one full
  /// cycle, returning to [LooperState.playing].
  ///
  /// Called from [_tickSession] when [LooperState.overdubbing].  This mirrors
  /// real hardware loopers where an overdub automatically ends at the same
  /// loop boundary it started on — no manual button press required.
  void _checkOverdubEnd(
      LooperSession session, double currentBeat, String slotId) {
    if (!_loopJustWrapped(session, currentBeat)) return;
    stopRecording(slotId);
  }

  /// Transitions a [waitingToRecord] session to [recording], anchored to
  /// [downbeat].
  ///
  /// Called from both [_checkWaitingToRecord] (timer path) and [feedMidiEvent]
  /// (MIDI-event path) so that whichever fires first after the downbeat wins
  /// — no race condition between the 10 ms ticker and real-time MIDI input.
  void _activateRecording(LooperSession session, double downbeat) {
    _beginRecordingPass(session);
    // Override the auto-snapped recordingStartBeat with the exact downbeat
    // so that event offsets are perfectly bar-aligned.
    session.recordingStartBeat = downbeat;
    session.state = LooperState.recording;
    notifyListeners();
  }

  /// Checks whether the transport has reached the pending downbeat while the
  /// session is in [LooperState.waitingToRecord].
  ///
  /// This is the timer-driven path.  The MIDI-event-driven path lives in
  /// [feedMidiEvent] — whichever detects the crossing first triggers
  /// [_activateRecording].
  void _checkWaitingToRecord(LooperSession session, double currentBeat) {
    if (currentBeat >= session.pendingRecordDownbeat) {
      _activateRecording(session, session.pendingRecordDownbeat);
      return;
    }

    // No downbeat yet — advance the cursor and keep waiting.
    session.prevBeatFloor = currentBeat;
  }

  /// Checks whether a bar-1 downbeat has arrived while the session is in
  /// [LooperState.waitingForBar].  When it does, calls [_activatePlayback]
  /// with the exact integer beat of the downbeat so the loop phase is
  /// perfectly aligned to the bar grid.
  void _checkWaitingForBar(LooperSession session, double currentBeat) {
    final currFloor = currentBeat.floor();
    final prevFloor = session.prevBeatFloor.floor();

    if (currFloor > prevFloor) {
      for (int b = prevFloor + 1; b <= currFloor; b++) {
        // Same downbeat formula as TransportEngine: beat 1 was fired at start
        // then positionInBeats was set to 1.0, so bar 1 lands at b=1, 5, 9…
        if ((b - 1) % _transport.timeSigNumerator == 0) {
          // Snap anchor to the exact integer beat rather than currentBeat to
          // eliminate sub-10 ms jitter from the timer firing slightly late.
          _activatePlayback(session, b.toDouble());
          return;
        }
      }
    }

    // No downbeat yet — just advance the cursor.
    session.prevBeatFloor = currentBeat;
  }

  /// Checks whether the playback has crossed a bar boundary since the last
  /// tick and notifies listeners so the bar-strip highlight advances.
  ///
  /// Uses the transport-level beat-floor to detect downbeats (same formula as
  /// [TransportEngine.onBeat]).
  void _detectBeatCrossings(LooperSession session, double currentBeat) {
    bool needsNotify = false;

    if (session.isPlayingActive) {
      // Detect transport-level downbeats for the bar-highlight UI pulse.
      final currFloor = currentBeat.floor();
      final prevFloor = session.prevBeatFloor.floor();
      if (currFloor > prevFloor) {
        for (int b = prevFloor + 1; b <= currFloor; b++) {
          // TransportEngine fires beat 1 immediately then sets positionInBeats
          // = 1.0, so downbeats hit at b=5, 9, 13, … → (b-1) % N == 0.
          if ((b - 1) % _transport.timeSigNumerator == 0) {
            needsNotify = true;
            break;
          }
        }
      }
    }

    // Always advance the beat-floor cursor (used for both branches above).
    session.prevBeatFloor = currentBeat;

    if (needsNotify) notifyListeners();
  }

  /// Advances a single track's playhead and emits any due events.
  ///
  /// Uses [LooperSession.prevPlaybackBeat] — the actual transport beat at
  /// the end of the previous tick — to define the event window.  This avoids
  /// the inaccuracy of a hardcoded "10 ms ago" estimate: if the timer fires
  /// late (GC pause, heavy UI frame) no events are silently skipped.
  ///
  /// At loop wrap-around, any notes still held from the previous iteration are
  /// silenced before the new iteration's events are fired.  This prevents notes
  /// whose note-off falls beyond the loop boundary from ringing indefinitely.
  void _tickTrack(
    LooperSession session,
    LoopTrack track,
    double currentBeat,
  ) {
    final loopLen = track.lengthInBeats!;
    final mul = speedMultiplier(track.speed);

    // Effective loop length in transport-clock beats (adjusted for speed).
    final effectiveLen = loopLen / mul;

    // Current phase in loop-beat space (0 → loopLen, then wraps).
    final rawPhase = (currentBeat - session.recordingStartBeat) % effectiveLen;
    final loopPhase = rawPhase * mul;

    // Previous phase using the actual stored beat (not a hardcoded estimate).
    final prevRaw =
        (session.prevPlaybackBeat - session.recordingStartBeat) % effectiveLen;
    final prevLoopPhase = prevRaw * mul;

    // Detect wrap-around: the previous phase was near loopLen and the current
    // phase is near 0.  Silence any notes still held from the previous
    // iteration before the new iteration begins.
    final didWrap = prevLoopPhase > loopPhase;
    if (didWrap) _silenceTrack(track);

    _fireEventsBetween(track, prevLoopPhase, loopPhase, loopLen);
  }

  /// Advances a section loop: it plays only during the blocks of its
  /// section ([spot] is where the song is now), from the start of each.
  ///
  /// A loop shorter than its block repeats within it; a longer one is cut
  /// when the block ends. Leaving the block silences its held notes.
  void _tickSectionTrack(
    LooperSession session,
    LoopTrack track,
    SongSpot? spot,
    double currentBeat,
  ) {
    if (spot == null || !_playsInBlock(session, track, spot)) {
      if (track.activePlaybackNotes.isNotEmpty) _silenceTrack(track);
      return;
    }
    final loopLen = track.lengthInBeats!;
    final mul = speedMultiplier(track.speed);
    final effectiveLen = loopLen / mul;
    final loopPhase = ((currentBeat - spot.startBeat) % effectiveLen) * mul;
    final sinceStart = session.prevPlaybackBeat - spot.startBeat;

    if (sinceStart < 0) {
      // The block has just started: play from its very first beat. The
      // window starts just below 0 so events right on the downbeat fire.
      _silenceTrack(track);
      _fireEventsInRange(track, -1e-9, loopPhase);
      return;
    }
    final prevLoopPhase = (sinceStart % effectiveLen) * mul;
    if (prevLoopPhase > loopPhase) _silenceTrack(track);
    _fireEventsBetween(track, prevLoopPhase, loopPhase, loopLen);
  }

  /// Emits all events whose beat offset falls within (prevPhase, currentPhase].
  ///
  /// Handles the wrap-around case: if [prevPhase] > [currentPhase] the loop
  /// just restarted, so events from [prevPhase] → [loopLen] and 0 →
  /// [currentPhase] are both fired.
  void _fireEventsBetween(
    LoopTrack track,
    double prevPhase,
    double currentPhase,
    double loopLen,
  ) {
    if (prevPhase <= currentPhase) {
      _fireEventsInRange(track, prevPhase, currentPhase);
    } else {
      // Loop wrapped: fire tail then head.
      _fireEventsInRange(track, prevPhase, loopLen);
      _fireEventsInRange(track, 0.0, currentPhase);
    }
  }

  /// Emits the events of [track] whose (possibly reversed) offset falls in
  /// (from, to], scaling note-on velocity by the track volume.
  void _fireEventsInRange(
    LoopTrack track,
    double from,
    double to,
  ) {
    final played = _played(track);
    final events = track.reversed ? played.reversed : played;
    for (final event in events) {
      final offset = track.reversed
          ? (track.lengthInBeats! - event.beatOffset)
          : event.beatOffset;
      if (offset > from && offset <= to) {
        // Scale note-on velocity by the track's volume setting.
        var vel = event.data2;
        final isNoteOn = (event.status & 0xF0) == 0x90 && vel > 0;
        if (isNoteOn) {
          vel = (vel * track.volumeScale).round().clamp(1, 127);
        }
        onMidiPlayback?.call(track, event.status, event.data1, vel);
        // Track which notes are currently "on" so we can silence them at loop
        // wrap-around or when playback stops.
        _updateActiveNotes(track, event.status, event.data1, vel);
      }
    }
  }

  /// Updates [track.activePlaybackNotes] as a MIDI event fires during playback.
  ///
  /// Notes are packed as `(channelNibble << 7) | pitch` for compact storage.
  void _updateActiveNotes(LoopTrack track, int status, int data1, int data2) {
    final cmd = status & 0xF0;
    final key = ((status & 0x0F) << 7) | (data1 & 0x7F);
    if (cmd == 0xE0 || (cmd == 0xB0 && (data1 == 11 || data1 == 64))) {
      // A bend, an expression (the tracker's effects) or a sustain pedal
      // the loop played: undone when it stops, so the instrument is not
      // left out of tune, quiet, or holding its notes.
      track.bentChannels.add(status & 0x0F);
      return;
    }
    if (cmd == 0x90 && data2 > 0) {
      track.activePlaybackNotes.add(key);
    } else if (cmd == 0x80 || (cmd == 0x90 && data2 == 0)) {
      track.activePlaybackNotes.remove(key);
    }
  }

  /// Emits note-off for every note currently held by [track] during playback,
  /// then clears the active-note set.
  ///
  /// Called at loop wrap-around (to prevent notes from bleeding into the next
  /// iteration) and when playback stops (to prevent stuck notes).
  void _silenceTrack(LoopTrack track) {
    for (final key in List<int>.from(track.activePlaybackNotes)) {
      final ch = key >> 7;
      final note = key & 0x7F;
      onMidiPlayback?.call(track, 0x80 | ch, note, 0);
    }
    track.activePlaybackNotes.clear();
    for (final ch in track.bentChannels) {
      onMidiPlayback?.call(track, 0xE0 | ch, 0, 64); // pitch bend centred
      onMidiPlayback?.call(track, 0xB0 | ch, 11, 127); // full expression
      onMidiPlayback?.call(track, 0xB0 | ch, 64, 0); // sustain pedal up
    }
    track.bentChannels.clear();
  }

  /// Silences all tracks in [session] — convenience wrapper for stop/pause.
  void _silenceAllTracks(LooperSession session) {
    for (final track in session.tracks) {
      _silenceTrack(track);
    }
  }

  /// Looks up the slot ID that owns [session] by scanning [_sessions].
  /// O(n) on session count — acceptable since the rack is small (< 20 slots).
  String? _slotIdFor(LooperSession session) {
    for (final entry in _sessions.entries) {
      if (identical(entry.value, session)) return entry.key;
    }
    return null;
  }

  // ── Dispose ────────────────────────────────────────────────────────────

  @override
  void dispose() {
    _ticker?.cancel();
    _transport.removeListener(_onTransportForFrozenLines);
    song?.removeListener(_onSongChanged);
    song?.removePartRenameListener(_onPartRenamed);
    inputActivity.dispose();
    super.dispose();
  }
}

/// What [LooperEngine.freezeLine] made: how many part clips and detached
/// blocks, for the message that says so, and what
/// [LooperEngine.undoFreeze] needs to take it all back.
class FreezeOutcome {
  /// The generator whose line was frozen.
  final String generatorId;

  /// Clips made for the song form's parts, one each.
  final int clips;

  /// Blocks given a clip of their own because they play something else
  /// than the rest of their part (a different fill, say).
  final int detached;

  /// Ids of the layers made.
  final List<String> made;

  /// The layers of that generator that were there before, now replaced.
  final List<LoopTrack> replaced;

  /// Whether the line was already frozen before.
  final bool wasFrozen;

  /// Creates the outcome of one freeze.
  const FreezeOutcome({
    required this.generatorId,
    required this.clips,
    required this.detached,
    required this.made,
    required this.replaced,
    required this.wasFrozen,
  });
}
