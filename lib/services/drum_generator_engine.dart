import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../models/drum_generator_plugin_instance.dart';
import '../models/drum_pattern_data.dart';
import '../models/drum_song_form.dart';
import '../models/sequencer.dart';
import 'audio_engine.dart';
import 'drum_arranger.dart';
import 'drum_form_arranger.dart';
import 'drum_pattern_parser.dart';
import 'drum_pattern_registry.dart';
import 'song_structure.dart';
import 'transport_engine.dart';

// ── Constants ─────────────────────────────────────────────────────────────────

/// How many bars ahead of the current position to pre-schedule hits.
///
/// 3 bars gives a generous buffer even at very slow BPM values.
const _kLookaheadBars = 3;

// ── ScheduledHit ──────────────────────────────────────────────────────────────

/// One pre-computed, humanised MIDI note event ready to fire.
///
/// Immutable so instances can be freely inserted into sorted lists without
/// defensive copying.  All timing values are in **absolute beats** from
/// the start of transport playback.
@immutable
class ScheduledHit {
  /// Beat timestamp at which to send note-on (transport.positionInBeats).
  final double beatTimestamp;

  /// Beat timestamp at which to send note-off.
  final double noteOffBeat;

  /// GM MIDI note number.
  final int note;

  /// Humanised MIDI velocity (0–127), already clamped.
  final int velocity;

  /// The bar this hit was scheduled for. A hit can sit slightly before its
  /// bar's first beat (a pushed kick, timing jitter), so the bar cannot be
  /// told from the timestamp; [DrumGeneratorSession.refreshSchedule] needs
  /// it to drop exactly the bars it reschedules.
  final int bar;

  /// Whether the hit is a ghost note (`g` in the style's grid): a bass
  /// player following the kick follows its real hits, not its ghosts.
  final bool ghost;

  /// Constructs a [ScheduledHit].
  const ScheduledHit({
    required this.beatTimestamp,
    required this.noteOffBeat,
    required this.note,
    required this.velocity,
    required this.bar,
    this.ghost = false,
  });
}

// ── DrumFormPosition ──────────────────────────────────────────────────────────

/// Where playback is in a song form: block [block], bar [bar] of it (both
/// from 0).
@immutable
class DrumFormPosition {
  /// Index of the block being played.
  final int block;

  /// Bar within [block], from 0.
  final int bar;

  /// Constructs a [DrumFormPosition].
  const DrumFormPosition(this.block, this.bar);

  @override
  bool operator ==(Object other) =>
      other is DrumFormPosition && other.block == block && other.bar == bar;

  @override
  int get hashCode => Object.hash(block, bar);
}

// ── DrumGeneratorSession ──────────────────────────────────────────────────────

/// Runtime scheduling state for one drum generator slot.
///
/// Each [DrumGeneratorPluginInstance] that is added to the rack gets its own
/// session.  The session maintains the pre-computed hit queues and tracks
/// which bars have already been scheduled to avoid double-scheduling.
class DrumGeneratorSession {
  /// The plugin instance this session belongs to. Replaced when a project
  /// is opened: the rack then holds new instances with the same slot ids.
  DrumGeneratorPluginInstance instance;

  /// Resolved pattern data for the current pattern, or null if not yet loaded.
  DrumPatternData? patternData;

  /// Set of absolute bar indices that have already been scheduled.
  final Set<int> _scheduledBars = {};

  /// The hits sounding on cabled instruments: note -> the instruments it
  /// was played on, where its note-off must go.
  final Map<int, List<String>> _routedNotes = {};

  /// Pending note-on events, kept sorted by [ScheduledHit.beatTimestamp].
  final List<ScheduledHit> _noteOns = [];

  /// Pending note-off events, kept sorted by [ScheduledHit.noteOffBeat].
  final List<ScheduledHit> _noteOffs = [];

  /// Transport beats of the kick hits of each scheduled bar, as played
  /// (swing, push and humanisation included): what a bass player locks to.
  /// Bars long past are dropped as the song moves on.
  final Map<int, List<double>> _kickBeats = {};

  /// Seed for the arrangement of this play: which groove variation each
  /// phrase uses, where breaks fall, how long random phrases are. Drawn
  /// again at every [reset], so two takes do not sound identical.
  int seed = Random().nextInt(0x7fffffff);

  /// The transport beat position at the moment this session's playback started.
  ///
  /// All bar timestamps are computed as `grooveEpoch + barIndex * barDuration`
  /// rather than as raw transport-absolute beats.  This prevents count-in hits
  /// from being in the "past" when the transport fires beat 1 immediately at
  /// position 1.0 on startup, which would cause all count-in notes to drain
  /// simultaneously on the very first scheduler tick.
  double grooveEpoch = 0.0;

  /// Where playback is in the song form: the block and the bar within it,
  /// or null when stopped, counting in, past the ending, or without a form.
  /// Changes once per bar at most, so the form editor can light the block
  /// being played without rebuilding anything else.
  final ValueNotifier<DrumFormPosition?> formPosition = ValueNotifier(null);

  /// The bar [formPosition] was last computed for, so it is worked out once
  /// per bar rather than on every 10 ms tick.
  int _positionBar = -1;

  /// Constructs a [DrumGeneratorSession] for [instance].
  DrumGeneratorSession(this.instance);

  /// Resets all scheduling state so the session starts fresh from bar 0.
  void reset() {
    _scheduledBars.clear();
    _noteOns.clear();
    _noteOffs.clear();
    _kickBeats.clear();
    grooveEpoch = 0.0;
    _positionBar = -1;
    formPosition.value = null;
    // A new arrangement for a new play.
    seed = Random().nextInt(0x7fffffff);
  }

  /// Forgets bars [fromBar] and later, so the next lookahead tick schedules
  /// them again with the current settings.
  ///
  /// Unlike [reset], this preserves [grooveEpoch] so the bar clock stays in
  /// sync with the transport. Called by [DrumGeneratorEngine.markDirty] so
  /// that a change (swing, humanisation, structure) is heard from the next
  /// bar instead of after the whole lookahead window.
  ///
  /// The bar being played is left alone. Scheduling it again would fire at
  /// once every hit whose time has already passed: a burst of drums each
  /// time a knob moves. Its note-offs stay too, so no note is left hanging.
  void refreshSchedule(int fromBar) {
    _scheduledBars.removeWhere((b) => b >= fromBar);
    _kickBeats.removeWhere((b, _) => b >= fromBar);
    // Only hits that have not sounded yet are dropped, with their note-offs.
    // A hit that already fired (a kick pushed ahead of the next bar) keeps
    // its note-off, so its note still ends.
    final dropped = _noteOns.where((h) => h.bar >= fromBar).toSet();
    _noteOns.removeWhere(dropped.contains);
    _noteOffs.removeWhere(dropped.contains);
  }
}

// ── DrumGeneratorEngine ───────────────────────────────────────────────────────

/// Transport-synchronised drum beat scheduler.
///
/// The engine maintains one [DrumGeneratorSession] per active slot and
/// pre-computes MIDI hits up to [_kLookaheadBars] bars ahead of the current
/// transport position.  The transport's shared 10 ms tick
/// ([TransportEngine.addTickListener]) drains the hit queues and
/// dispatches note-on / note-off events to [AudioEngine].
///
/// All hit scheduling happens on the Dart event loop (single-threaded), so
/// no locks are needed.  The tick method is deliberately allocation-free:
/// all [ScheduledHit] objects are pre-allocated in [_scheduleBar].
class DrumGeneratorEngine extends ChangeNotifier {
  /// Reference to the global transport clock.
  final TransportEngine _transport;

  /// Reference to the audio engine for MIDI dispatch.
  final AudioEngine _engine;

  /// Active sessions, keyed by slot ID.
  final Map<String, DrumGeneratorSession> _sessions = {};

  /// Whether the transport was playing on the last [_onTransportChanged] call.
  /// Used to detect play→stop and stop→play transitions.
  bool _wasPlaying = false;

  /// Optional callback fired (via [Timer.run]) after every mutation that
  /// changes persisted state — pattern selection, soundfont, swing override,
  /// humanisation amount, and structure config.
  ///
  /// Wired by [SplashScreen] to [ProjectService.autosave] so the project file
  /// stays in sync without requiring the user to manually save.
  VoidCallback? onChanged;

  /// Plays one hit on another rack slot, one the drum slot's MIDI OUT is
  /// cabled into: the slot id, a MIDI status (0x90 note on, 0x80 note off),
  /// the note and the velocity. Wired by drum_rack_bridge.dart to
  /// [RackState.replayLoopNote], which neither snaps the hit nor reports it
  /// to the MIDI Looper.
  void Function(String slotId, int status, int note, int velocity)? onNote;

  /// The instruments the drum slot [slotId]'s MIDI OUT is cabled into, in
  /// cable order; empty when the slot plays its own soundfont. Wired by
  /// drum_rack_bridge.dart to the audio graph.
  List<String> Function(String slotId)? targetsOf;

  /// Whether the drum slot [slotId]'s line is frozen into notes in the
  /// MIDI Looper (see `LooperEngine.freezeLine`): its clips play there,
  /// and the generator stays silent so the two never play together. It
  /// still plans its bars, so a Bass Generator following its kick keeps
  /// following it. Wired by main.dart.
  bool Function(String slotId)? isFrozen;

  /// The project's song form, shared with the other modules. Every drum
  /// generator plays along it.
  final SongStructure song;

  /// Constructs a [DrumGeneratorEngine] and subscribes to the transport.
  ///
  /// [song] is the project's shared song structure; without one (tests), the
  /// engine makes its own.
  DrumGeneratorEngine(this._transport, this._engine, [SongStructure? song])
      : song = song ?? SongStructure(_transport) {
    _transport.addListener(_onTransportChanged);
    // The drum style decides how long the count-in and the ending last.
    this.song.timing = _songTiming;
    this.song.addListener(_onSongChanged);
  }

  /// Count-in and ending lengths of the first active drum generator with a
  /// style loaded, for [SongStructure.timing]; null without one.
  ({int countInBars, int endingBars}) _songTiming() {
    final session = _leadSession;
    final pattern = session?.patternData;
    if (session == null || pattern == null) {
      return (countInBars: 0, endingBars: SongStructure.fallbackEndingBars);
    }
    return (
      countInBars:
          DrumArranger.introBarCount(session.instance.structureConfig, pattern),
      endingBars: DrumFormArranger.endingBars(pattern),
    );
  }

  /// The first active drum generator with a style loaded: the one whose
  /// count-in and ending set the song's timing.
  DrumGeneratorSession? get _leadSession {
    for (final session in _sessions.values) {
      if (session.instance.isActive && session.patternData != null) {
        return session;
      }
    }
    return null;
  }

  /// The drum generator that leads the song (see [_leadSession]), or the
  /// first one when none is active, or null without drums. The song-form
  /// panel shows its grooves and play position.
  DrumGeneratorPluginInstance? get leadInstance =>
      (_leadSession ?? _sessions.values.firstOrNull)?.instance;

  /// GM kick drum notes: acoustic bass drum and bass drum 1.
  static bool _isKick(int note) => note == 35 || note == 36;

  /// The transport beats, from [from] (included) to [to] (excluded), on
  /// which the leading drum generator plays its kick, as it will play them.
  ///
  /// Null when no drum generator plays, or when it has not scheduled those
  /// bars yet (it plans a few bars ahead, so a caller asking just ahead of
  /// the music only has to wait a tick). Empty when the drums play no kick
  /// there — a break, or the count-in.
  List<double>? kickBeatsBetween(double from, double to) {
    final session = _leadSession;
    final pattern = session?.patternData;
    if (session == null || pattern == null || !_transport.isPlaying) {
      return null;
    }
    final barDuration =
        pattern.timeSigNumerator * 4.0 / pattern.timeSigDenominator;
    // A kick pushed ahead of its bar sits in the bar it belongs to.
    final first = _barAt(session, from, barDuration);
    final last = _barAt(session, to - 1e-6, barDuration);
    final beats = <double>[];
    for (var bar = first; bar <= last + 1; bar++) {
      if (bar <= last && !session._scheduledBars.contains(bar)) return null;
      for (final beat in session._kickBeats[bar] ?? const <double>[]) {
        if (beat >= from && beat < to) beats.add(beat);
      }
    }
    return beats..sort();
  }

  /// What the drum slot [slotId] plays in each block of the song form, as
  /// notes, for freezing its line (see `LooperEngine.freezeLine`): one list
  /// per block, in form order, each note in beats from its block's start.
  ///
  /// Every bar is planned the way the engine would play it on this play
  /// (same seed, so the same grooves and fills), from the first pass of
  /// the form, without humanisation ([hitsOfBar]). The count-in before the
  /// form belongs to no block and is left out. Null for an unknown slot,
  /// one without a style, or without an active song form.
  List<List<ClipNote>>? freezeForm(String slotId) {
    final session = _sessions[slotId];
    final pattern = session?.patternData;
    final form = song.form;
    if (session == null || pattern == null || !form.isActive) return null;
    final config = session.instance.structureConfig;
    final barBeats = pattern.timeSigNumerator * 4.0 / pattern.timeSigDenominator;
    final intro = DrumArranger.introBarCount(config, pattern);
    final blocks = <List<ClipNote>>[];
    var rel = 0;
    for (final block in form.blocks) {
      final bars = DrumFormArranger.blockBars(block, pattern);
      // The clip is as long as the looper plays the block.
      final length = song.blockBars(block) * song.barBeats;
      final notes = <ClipNote>[];
      for (var b = 0; b < bars; b++) {
        final bar = intro + rel + b;
        final plan = DrumArranger.planBar(
          bar: bar,
          config: config,
          pattern: pattern,
          seed: session.seed,
          form: form,
        );
        final hits = hitsOfBar(
          pattern: pattern,
          instance: session.instance,
          plan: plan,
          bar: bar,
          barStartBeat: b * barBeats,
          seed: session.seed,
          humanize: false,
        );
        for (final hit in hits) {
          final note = _frozenNote(hit, length, session.instance.midiChannel - 1);
          if (note != null) notes.add(note);
        }
      }
      rel += bars;
      notes.sort((x, y) => x.start.compareTo(y.start));
      blocks.add(notes);
    }
    return blocks;
  }

  /// The kicks the leading drum generator plays in each bar of one pass of
  /// the song form, as [freezeForm] plans them: one list per bar, each kick
  /// in beats from its bar's start, ghost notes left out. A Bass Generator
  /// frozen with "Follow the kick" follows these. Null without a leading
  /// drum generator or an active song form.
  List<List<double>>? formKickBeats() {
    final session = _leadSession;
    final pattern = session?.patternData;
    final form = song.form;
    if (session == null || pattern == null || !form.isActive) return null;
    final config = session.instance.structureConfig;
    final intro = DrumArranger.introBarCount(config, pattern);
    final total = DrumFormArranger.formBars(form, pattern);
    return [
      for (var rel = 0; rel < total; rel++)
        [
          for (final hit in hitsOfBar(
            pattern: pattern,
            instance: session.instance,
            plan: DrumArranger.planBar(
              bar: intro + rel,
              config: config,
              pattern: pattern,
              seed: session.seed,
              form: form,
            ),
            bar: intro + rel,
            barStartBeat: 0,
            seed: session.seed,
            humanize: false,
          ))
            if (_isKick(hit.note) && !hit.ghost) hit.beatTimestamp,
        ]..sort(),
    ];
  }

  /// [hit] as a note of a clip [length] beats long, on [channel]; null when
  /// it falls past the clip's end. A hit pushed ahead of the block's first
  /// beat starts on it.
  static ClipNote? _frozenNote(ScheduledHit hit, double length, int channel) {
    final start = hit.beatTimestamp < 0 ? 0.0 : hit.beatTimestamp;
    if (start >= length) return null;
    final end = hit.noteOffBeat > length ? length : hit.noteOffBeat;
    return ClipNote(
      start: start,
      length: end > start ? end - start : 0.0,
      pitch: hit.note,
      velocity: hit.velocity,
      channel: channel.clamp(0, 15),
    );
  }

  /// The song form changed: replan the coming bars, heard from the next one.
  void _onSongChanged() {
    for (final session in _sessions.values) {
      session._positionBar = -1; // the same bar may now be another block
    }
    markDirty();
  }

  // ── Public API ────────────────────────────────────────────────────────────

  /// Ensures a [DrumGeneratorSession] exists for [slotId] with [instance].
  ///
  /// Called when a slot is added to the rack or restored from a project file.
  /// If a session already exists for [slotId] its instance is updated.
  /// Always initialises the drum MIDI channel with bank 128 (GM percussion).
  void ensureSession(String slotId, DrumGeneratorPluginInstance instance) {
    if (!_sessions.containsKey(slotId)) {
      final session = DrumGeneratorSession(instance);
      _sessions[slotId] = session;
      _resolvePattern(session);
      _initDrumChannel(session);
      // Notify only on first registration — the UI needs to redraw with
      // the newly resolved pattern name and controls.
      notifyListeners();
    } else {
      final existing = _sessions[slotId]!;
      if (!identical(existing.instance, instance)) {
        // A project was opened: the rack holds a new instance under the same
        // slot id. The session must read that one, or the slot's controls
        // would change an object nothing plays any more.
        existing.instance = instance;
        _resolvePattern(existing);
        existing.reset();
        notifyListeners();
      }
      // Re-apply bank 128 in case the channel was reset by another slot.
      // No notifyListeners — this is a silent MIDI-channel housekeeping call.
      _initDrumChannel(existing);
    }
  }

  /// Called when the cables change: a hit still sounding on an instrument
  /// that is no longer cabled is ended there, so nothing hangs on it. The
  /// next hits go where the cables now say.
  void routingChanged() {
    for (final session in _sessions.values) {
      final current = _targets(session).toSet();
      session._routedNotes.forEach((note, targets) {
        for (final t in targets.where((t) => !current.contains(t))) {
          onNote?.call(t, 0x80, note, 0);
        }
        targets.retainWhere(current.contains);
      });
      session._routedNotes.removeWhere((_, targets) => targets.isEmpty);
    }
    notifyListeners();
  }

  /// Whether a hit of slot [slotId] is sounding on a cabled instrument.
  @visibleForTesting
  bool hasRoutedNotes(String slotId) =>
      _sessions[slotId]?._routedNotes.isNotEmpty ?? false;

  /// The instruments [session]'s hits play on; empty for its own soundfont.
  List<String> _targets(DrumGeneratorSession session) =>
      targetsOf?.call(session.instance.id) ?? const [];

  /// Assigns a soundfont to the session's MIDI channel and re-applies the
  /// GM drum bank (128) so the channel keeps playing percussion.
  ///
  /// [path] must already be registered in [AudioEngine.loadedSoundfonts].
  /// Pass `null` to revert to the app-wide default soundfont.
  void setSoundfont(String slotId, String? path) {
    final session = _sessions[slotId];
    if (session == null) return;
    session.instance.soundfontPath = path;
    final channel = session.instance.midiChannel - 1;
    if (path != null) {
      _engine.assignSoundfontToChannel(channel, path);
    }
    // Always re-apply bank 128 after a soundfont change so the drum channel
    // stays mapped to the percussion bank, not the default melodic bank 0,
    // and so the style's kit is checked against the new soundfont.
    _initDrumChannel(session);
    notifyListeners();
    _notifyChanged();
  }

  /// The pattern the slot [slotId] is playing, or null before one loads.
  DrumPatternData? patternFor(String slotId) => _sessions[slotId]?.patternData;

  /// Where slot [slotId] is in its song form while playing (see
  /// [DrumGeneratorSession.formPosition]), or null for an unknown slot.
  ValueListenable<DrumFormPosition?>? formPositionFor(String slotId) =>
      _sessions[slotId]?.formPosition;

  /// Replaces the project's song form (shared by every drum generator and
  /// the looper). Heard from the next bar when playing, like any other
  /// setting.
  void setSongForm(DrumSongForm form) => song.setForm(form);

  /// Removes the session for [slotId].
  ///
  /// Called when the slot is deleted from the rack.  Sends all-notes-off
  /// on the slot's MIDI channel to avoid stuck notes.
  void removeSession(String slotId) {
    final session = _sessions.remove(slotId);
    if (session != null) {
      _sendAllNotesOff(session);
      session.formPosition.dispose();
    }
    notifyListeners();
  }

  /// Notifies all listeners that a slot's configuration has changed, and
  /// forces a lookahead reschedule so the change takes effect immediately.
  ///
  /// Called by the UI when the user modifies properties on
  /// [DrumGeneratorPluginInstance] directly (swing, humanisation, structure
  /// config) without going through a dedicated setter.
  ///
  /// Without the reschedule, bars already queued in the 2-bar lookahead
  /// would play with the old parameters — making the slider feel broken.
  void markDirty() {
    // If transport is playing, flush the lookahead caches so the next ticker
    // tick (≤ 10 ms away) re-schedules upcoming bars with the new parameters.
    if (_wasPlaying) {
      for (final session in _sessions.values) {
        session.refreshSchedule(_currentBar(session) + 1);
      }
    }
    notifyListeners();
    _notifyChanged();
  }

  /// Fires [onChanged] asynchronously (via [Timer.run]) so that the callback
  /// runs after the current frame — the same pattern used by [RackState].
  void _notifyChanged() => Timer.run(() => onChanged?.call());

  /// Activates or deactivates a slot identified by [slotId].
  void setActive(String slotId, bool active) {
    final session = _sessions[slotId];
    if (session == null) return;
    session.instance.isActive = active;
    notifyListeners();
    _notifyChanged();
  }

  /// Loads a bundled pattern by [patternId] for the session at [slotId].
  void loadBuiltinPattern(String slotId, String patternId) {
    final session = _sessions[slotId];
    if (session == null) return;
    session.instance.builtinPatternId = patternId;
    session.instance.customPatternPath = null;
    _resolvePattern(session);
    if (session.patternData != null) {
      _transport.timeSigNumerator = session.patternData!.timeSigNumerator;
      _transport.timeSigDenominator = session.patternData!.timeSigDenominator;
    }
    // Reset the session so the new pattern starts cleanly.
    session.reset();
    notifyListeners();
    _notifyChanged();
  }

  /// Loads a user `.gfdrum` file for the session at [slotId].
  ///
  /// [yaml] is the file's text and [filePath] where it came from. Both are
  /// stored on the instance: the text so the project plays the pattern
  /// wherever it is opened, the path to show where it came from.
  ///
  /// The pattern stays with this slot. It is not added to the shared
  /// registry, where a file named like a bundled pattern (`rock_basic.gfdrum`)
  /// would replace that pattern for every slot.
  ///
  /// Returns false, changing nothing, when [yaml] is not a valid pattern.
  bool loadCustomPattern(String slotId, String yaml, String filePath) {
    final session = _sessions[slotId];
    if (session == null) return false;
    final patternData = parseCustomPattern(yaml, filePath);
    if (patternData == null) return false;

    session.instance.customPatternPath = filePath;
    session.instance.customPatternYaml = yaml;
    session.instance.builtinPatternId = null;
    session.patternData = patternData;

    // Automatically sync the transport to the new pattern's time signature.
    _transport.timeSigNumerator = patternData.timeSigNumerator;
    _transport.timeSigDenominator = patternData.timeSigDenominator;

    session.reset();
    notifyListeners();
    _notifyChanged();
    return true;
  }

  /// Parses a user pattern, giving it an id that cannot collide with a
  /// bundled one (`custom:` followed by the file name without extension).
  static DrumPatternData? parseCustomPattern(String yaml, String filePath) {
    final stem = filePath.split(RegExp(r'[/\\]')).last.replaceAll('.gfdrum', '');
    return DrumPatternParser.parse(yaml, id: 'custom:$stem');
  }

  // ── Transport listener ────────────────────────────────────────────────────

  /// Called whenever [TransportEngine] notifies listeners.
  ///
  /// Detects play/stop transitions and reacts accordingly:
  /// - stop → send all-notes-off and cancel the tick timer.
  /// - play → reset all active sessions and start the tick timer.
  void _onTransportChanged() {
    final isPlaying = _transport.isPlaying;

    if (_wasPlaying && !isPlaying) {
      // Transport just stopped.
      _stopTicker();
      for (final session in _sessions.values) {
        _sendAllNotesOff(session);
        session.reset();
      }
    }

    if (!_wasPlaying && isPlaying) {
      // Transport just started.  Capture the current beat position as the
      // epoch anchor so all scheduled hits are in the future, not the past.
      // The transport fires beat 1 before notifying listeners, so positionInBeats
      // is already 1.0 here — epoch-relative scheduling ensures count-in hits
      // land at grooveEpoch, grooveEpoch+1, …, never at beats < current.
      final epoch = _transport.positionInBeats;
      for (final session in _sessions.values) {
        session.reset();
        session.grooveEpoch = epoch;
      }
      _startTicker();
    }

    _wasPlaying = isPlaying;
  }

  // ── Ticker management ─────────────────────────────────────────────────────

  /// Plays on the transport's shared tick (see
  /// [TransportEngine.addTickListener]), in step with the bass generator.
  void _startTicker() => _transport.addTickListener(_tick);

  /// Leaves the transport's tick.
  void _stopTicker() => _transport.removeTickListener(_tick);

  // ── Main tick ─────────────────────────────────────────────────────────────

  /// Runs on every transport tick (10 ms) while the transport is playing.
  ///
  /// First, for every active session, the hits that are due are played:
  /// note-offs whose [ScheduledHit.noteOffBeat] has passed, then note-ons
  /// whose [ScheduledHit.beatTimestamp] has passed. Only then comes the
  /// slower work, planning the coming bars ([_kLookaheadBars] ahead) and
  /// following the song form: done first, it would hold back the very
  /// notes due in this tick. A second drain plays hits the planning just
  /// put in the past (the first bar, on the first tick after Play).
  void _tick() {
    if (!_transport.isPlaying) return;
    final currentBeat = _transport.positionInBeats;

    for (final session in _sessions.values) {
      if (!_plays(session)) continue;
      _drainNoteOffs(session, currentBeat);
      _drainNoteOns(session, currentBeat);
    }
    for (final session in _sessions.values) {
      if (!_plays(session)) continue;
      _scheduleLookahead(session, currentBeat);
      _drainNoteOns(session, currentBeat);
      if (_followForm(session, currentBeat)) {
        // The song is over and its ending stops the transport. Stopping
        // notifies [_onTransportChanged], which silences every slot.
        _transport.stop();
        return;
      }
    }
  }

  /// Whether [session] plays: switched on and with a style loaded.
  static bool _plays(DrumGeneratorSession session) =>
      session.instance.isActive && session.patternData != null;

  /// Updates [DrumGeneratorSession.formPosition] when a new bar starts, and
  /// returns true once the song form's ending is over and asks for the
  /// transport to stop.
  bool _followForm(DrumGeneratorSession session, double currentBeat) {
    final pattern = session.patternData!;
    final barDuration =
        pattern.timeSigNumerator * 4.0 / pattern.timeSigDenominator;
    final bar = _barAt(session, currentBeat, barDuration);
    if (bar == session._positionBar) return false;
    session._positionBar = bar;

    final form = song.form;
    if (!form.isActive) {
      session.formPosition.value = null;
      return false;
    }
    final rel = bar -
        DrumArranger.introBarCount(session.instance.structureConfig, pattern) +
        song.formOffsetAt(bar);
    final spot = DrumFormArranger.locate(rel, form, pattern);
    session.formPosition.value =
        spot == null ? null : DrumFormPosition(spot.block, spot.bar);
    return form.hasEnding &&
        form.blocks.last.stopTransport &&
        rel >= DrumFormArranger.formBars(form, pattern);
  }

  // ── Lookahead scheduling ──────────────────────────────────────────────────

  /// Ensures bars up to [_kLookaheadBars] ahead of [currentBeat] are scheduled.
  ///
  /// The horizon moves on at the middle of each bar, not on its first beat:
  /// planning a bar takes a moment, and on the downbeat it would add to the
  /// work already done there (the song form moves on, the screen follows)
  /// just when the downbeat's notes must leave on time.
  ///
  /// Uses epoch-relative beat arithmetic so bar 0 always starts at
  /// [DrumGeneratorSession.grooveEpoch] rather than at transport beat 0.
  /// This prevents count-in hits from being scheduled in the past at
  /// transport start (where beat position has already advanced to 1.0).
  void _scheduleLookahead(DrumGeneratorSession session, double currentBeat) {
    final pattern = session.patternData!;
    // Correct bar duration in beats: timeSig numerator × (4 ÷ denominator).
    // For 4/4 → 4.0, for 6/8 → 3.0, for 3/4 → 3.0 beats per bar.
    final barDuration =
        pattern.timeSigNumerator * 4.0 / pattern.timeSigDenominator;

    final currentBar = _barAt(session, currentBeat, barDuration);
    session._kickBeats.removeWhere((bar, _) => bar < currentBar - 1);

    final horizon =
        _barAt(session, currentBeat + barDuration / 2, barDuration) +
            _kLookaheadBars;
    for (var bar = currentBar; bar <= horizon; bar++) {
      if (session._scheduledBars.contains(bar)) continue;
      _scheduleBar(session, bar);
    }
  }

  /// The bar (from 0, count-in included) that [session] is playing now.
  int _currentBar(DrumGeneratorSession session) {
    final pattern = session.patternData;
    if (pattern == null) return 0;
    final barDuration =
        pattern.timeSigNumerator * 4.0 / pattern.timeSigDenominator;
    return _barAt(session, _transport.positionInBeats, barDuration);
  }

  /// The bar of [session] that contains transport beat [beat].
  int _barAt(DrumGeneratorSession session, double beat, double barDuration) {
    // Convert absolute beat to epoch-relative beat, then find the bar.
    final relativeBeat = beat - session.grooveEpoch;
    // Clamp to 0: floating-point rounding can give tiny negative values on
    // the very first tick, which would schedule bar -1 unexpectedly.
    return (relativeBeat / barDuration).floor().clamp(0, 0x7fffffff);
  }

  // ── Bar scheduling ────────────────────────────────────────────────────────

  /// Pre-computes and enqueues all [ScheduledHit]s for one absolute bar.
  ///
  /// Steps:
  /// 1. Determine which section to play based on structure config + bar index.
  /// 2. Pick a variation (weighted random or sequence index).
  /// 3. For each non-rest step: compute humanised beat position and velocity.
  /// 4. Insert hits into the sorted [DrumGeneratorSession._noteOns] and
  ///    [DrumGeneratorSession._noteOffs] lists.
  void _scheduleBar(DrumGeneratorSession session, int absoluteBar) {
    session._scheduledBars.add(absoluteBar);

    final pattern = session.patternData!;
    final barDuration =
        pattern.timeSigNumerator * 4.0 / pattern.timeSigDenominator;

    // Beat position of bar start, anchored to the session's groove epoch.
    // Bar 0 starts exactly at grooveEpoch (transport position when play was
    // pressed); subsequent bars step forward by barDuration each.
    final barStartBeat = session.grooveEpoch + absoluteBar * barDuration;

    // The arranger decides what this bar is: groove, fill, break or
    // count-in, which bar of it, and whether a crash lands on it.
    final plan = DrumArranger.planBar(
      bar: absoluteBar,
      config: session.instance.structureConfig,
      pattern: pattern,
      seed: session.seed,
      form: song.form,
      // A song started further in, or moved by a jump: the drum's bars are
      // the song's bars, both counted from Play.
      formOffset: song.formOffsetAt(absoluteBar),
    );
    final hits = hitsOfBar(
      pattern: pattern,
      instance: session.instance,
      plan: plan,
      bar: absoluteBar,
      barStartBeat: barStartBeat,
      seed: session.seed,
    );
    for (final hit in hits) {
      _insertSortedNoteOn(session, hit);
      _insertSortedNoteOff(session, hit);
      // A bass player follows the kick, not its ghost notes.
      if (_isKick(hit.note) && !hit.ghost) {
        session._kickBeats.putIfAbsent(absoluteBar, () => []).add(hit.beatTimestamp);
      }
    }
  }

  /// The hits of one bar planned as [plan], bar [bar] of a play, starting
  /// at transport beat [barStartBeat].
  ///
  /// A pure function, shared by the playing engine and by [freezeForm].
  /// With [humanize] off, every hit is played as the style writes it:
  /// no timing jitter, no velocity spread, no ghost note left out and no
  /// slow rise and fall of the energy, so a part frozen into notes plays
  /// the same in every block. The swing and each instrument's systematic
  /// push or drag stay: they are the style's feel, not its randomness.
  static List<ScheduledHit> hitsOfBar({
    required DrumPatternData pattern,
    required DrumGeneratorPluginInstance instance,
    required DrumBarPlan plan,
    required int bar,
    required double barStartBeat,
    required int seed,
    bool humanize = true,
  }) {
    if (plan.section == DrumBarPlan.silence) return const [];
    // A "drop" bar plays the first step of the crash section: the single
    // hit on beat 1 that starts a break or ends a song.
    final isDrop = plan.section == DrumBarPlan.drop;
    final section = isDrop
        ? pattern.sections['crash']
        : pattern.sections[plan.section] ?? pattern.sections['groove'];
    if (section == null) return const [];

    // Count-in sections use hit-based generation, not step grids.
    if (section.kind == DrumSectionKind.countIn) {
      return _countInHits(pattern, section, barStartBeat, bar);
    }

    final resolved = resolveStepGrid(
      section,
      barInSection: plan.barInSection,
      variationSeed: plan.variationSeed,
      variation: plan.variation,
    );
    if (resolved == null) return const [];
    final main = isDrop ? firstStepOf(resolved) : resolved;

    // The crash lands on top of the groove. Merged into the groove's own
    // grids, a kick both of them play on beat 1 sounds once, not twice.
    final crash = plan.crash ? _crashGrids(pattern) : null;
    final bars = crash == null ? [main] : mergeOverlay(main, crash);

    return [
      for (var i = 0; i < bars.length; i++)
        ..._gridHits(
          pattern,
          instance,
          bars[i],
          bar,
          barStartBeat,
          velocityScale: plan.velocityScale,
          seed: seed,
          humanize: humanize,
          // A second, unmerged grid draws its humanisation apart.
          rngSalt: i * 7919,
        ),
    ];
  }

  /// The grids of the crash section, which always plays its first bar.
  static DrumBarGrid? _crashGrids(DrumPatternData pattern) {
    final crash = pattern.sections['crash'];
    if (crash == null) return null;
    return resolveStepGrid(crash, barInSection: 0, variationSeed: 0);
  }

  /// The hits of one bar's [grids].
  static List<ScheduledHit> _gridHits(
    DrumPatternData pattern,
    DrumGeneratorPluginInstance instance,
    DrumBarGrid grids,
    int bar,
    double barStartBeat, {
    required double velocityScale,
    required int seed,
    required bool humanize,
    required int rngSalt,
  }) {
    // Step duration in beats: bar duration divided by the number of steps.
    // For 4/4 at 16 steps: 4.0/16 = 0.25 beats.  For 6/8 at 12 steps:
    // 3.0/12 = 0.25 beats (each step = a 16th note in both cases). A
    // triplet grid in 4/4 has 12 steps of a third of a beat.
    final stepDuration =
        pattern.barBeats / pattern.stepsPerBar(grids.subdivision);

    // Swing ratio: the slot's swing knob when set, or the style's feel.
    // Only a grid that splits the beat in two, four or eight swings: a
    // triplet grid (or a 3/4 written in triplets) is already ternary.
    final swingRatio = _isBinary(stepDuration)
        ? instance.swingOverride ?? pattern.feel.defaultSwingRatio
        : 0.5;

    // Humanisation, from the slot's Human feel knob: 0 plays every hit
    // exactly, 50 % plays the file's own timing and velocity spread, 100 %
    // doubles it. Frozen notes leave it out altogether.
    final humanFactor =
        humanize ? humanFactorOf(instance.humanizationAmount) : 0.0;

    // The drummer's energy rises and falls slowly over the bars, by the
    // file's velocity_drift, scaled by the same knob.
    final drift = driftScale(
      bar: bar,
      drift: pattern.humanization.velocityDrift * humanFactor,
      seed: seed,
    );

    // Per-bar seeded random ensures same bar always produces same humanisation,
    // preventing flicker when the lookahead re-schedules the same bar.
    final rng = Random(bar * 31 + rngSalt);

    final hits = <ScheduledHit>[];
    for (final entry in grids.entries) {
      final instrDef = pattern.instruments[entry.key];
      if (instrDef == null) continue;
      _instrumentHits(
        out: hits,
        bar: bar,
        velocityScale: velocityScale * drift,
        instrDef: instrDef,
        grid: entry.value,
        barStartBeat: barStartBeat,
        stepDuration: stepDuration,
        swingRatio: swingRatio,
        swingPairBeats: pattern.swingUnit.pairBeats,
        humanFactor: humanFactor,
        rng: rng,
      );
    }
    return hits;
  }

  /// Multiplier on the file's timing and velocity spread for a Human feel
  /// knob at [amount] (0 to 1): 0 at the left, 1 (the file as written) in
  /// the middle, 2 at the right.
  static double humanFactorOf(double amount) => amount.clamp(0.0, 1.0) * 2.0;

  /// Bars in one rise and fall of the drummer's energy.
  static const int driftPeriodBars = 8;

  /// Velocity multiplier of bar [bar] for an energy drift of [drift] (0.05
  /// = up to 5 % softer or louder). A slow wave over [driftPeriodBars]
  /// bars, starting at a point that [seed] picks, so two plays differ.
  static double driftScale({
    required int bar,
    required double drift,
    required int seed,
  }) {
    if (drift <= 0) return 1.0;
    final phase = (seed % 1000) / 1000 * 2 * pi;
    return 1.0 + drift * sin(2 * pi * bar / driftPeriodBars + phase);
  }

  /// Chance that a ghost note is left out at a [humanFactor] above 1: none
  /// up to the file's own feel, one in four at the knob's far right. A
  /// drummer never plays every ghost note the same way twice.
  static double ghostSkipChance(double humanFactor) =>
      humanFactor <= 1.0 ? 0.0 : 0.25 * (humanFactor - 1.0);

  /// Whether steps of [stepDuration] beats split the beat in two, four or
  /// eight: the grids a swing can bend.
  static bool _isBinary(double stepDuration) {
    final perBeat = 1 / stepDuration;
    return [2, 4, 8].any((n) => (perBeat - n).abs() < 1e-6);
  }

  /// Resolves the grids to play for one bar of [section].
  ///
  /// For `sequence` sections: the bar at [barInSection], so a two-bar
  /// pattern starts on its first bar whatever came before (a count-in, a
  /// break).
  /// For `loop` sections: a weighted random variation drawn with
  /// [variationSeed]. The arranger keeps the seed for a whole phrase, so the
  /// same variation plays until the next fill. A [variation] name, chosen by
  /// a song-form block, wins over the draw when the section has it. A
  /// variation of several bars plays bar [barInSection] of itself, so a
  /// two-bar clave always starts on its first bar with the phrase or block.
  @visibleForTesting
  static DrumBarGrid? resolveStepGrid(
    DrumSection section, {
    required int barInSection,
    required int variationSeed,
    String? variation,
  }) {
    if (section.variations.isEmpty) return null;

    if (section.kind == DrumSectionKind.sequence) {
      final barSeq = section.variations.first.barSequence;
      if (barSeq == null || barSeq.isEmpty) return null;
      return barSeq[barInSection.abs() % barSeq.length];
    }

    final chosen = _drawVariation(section, variationSeed, variation);
    return barOf(chosen, barInSection);
  }

  /// The variation of a loop [section] to play: the one named [name] when
  /// the section has it, or else a weighted draw with [seed].
  static DrumVariation _drawVariation(
    DrumSection section,
    int seed,
    String? name,
  ) {
    for (final v in section.variations) {
      if (v.name == name) return v;
    }
    final totalWeight =
        section.variations.fold(0, (sum, v) => sum + v.weight);
    if (totalWeight == 0) return section.variations.first;

    var roll = Random(seed).nextInt(totalWeight);
    for (final v in section.variations) {
      roll -= v.weight;
      if (roll < 0) return v;
    }
    return section.variations.last;
  }

  /// The grids of bar [barInSection] of [variation], one bar long each.
  ///
  /// A grid of one bar plays in every bar; a longer grid plays its slice
  /// for this bar, looping when it is shorter than the variation.
  @visibleForTesting
  static DrumBarGrid barOf(DrumVariation variation, int barInSection) {
    final grids = variation.stepGrids;
    if (variation.bars <= 1) {
      return DrumBarGrid(grids, subdivision: variation.subdivision);
    }
    // Every grid of a multi-bar variation splits into bars of equal
    // length: the variation's total divided by its bar count.
    final longest = grids.values.fold(0, (a, g) => g.length > a ? g.length : a);
    final steps = longest ~/ variation.bars;
    final bar = barInSection.abs() % variation.bars;
    return DrumBarGrid(
      {
        for (final e in grids.entries) e.key: _sliceBar(e.value, steps, bar),
      },
      subdivision: variation.subdivision,
    );
  }

  /// Bar [bar] of [grid], [steps] long, looping a grid shorter than that.
  static String _sliceBar(String grid, int steps, int bar) {
    final gridBars = (grid.length / steps).ceil();
    if (gridBars <= 1) return grid;
    final start = (bar % gridBars) * steps;
    final end = start + steps;
    return grid.substring(start, end > grid.length ? grid.length : end);
  }

  /// Lays the crash [overlay] over the bar's [main] grids.
  ///
  /// When both divide the bar the same way they merge into one grid set:
  /// where the two hit the same instrument on the same step, the stronger
  /// hit plays, once. Beat 1 is the first step of a straight and of a
  /// triplet grid alike, so an overlay that only plays beat 1 (as a crash
  /// section does) is re-cut to the main grid's length and merges too.
  /// Any other mix of straight and triplet is returned apart, both playing.
  @visibleForTesting
  static List<DrumBarGrid> mergeOverlay(DrumBarGrid main, DrumBarGrid overlay) {
    if (main.subdivision != overlay.subdivision) {
      final steps = main.values.fold(0, (a, g) => g.length > a ? g.length : a);
      final onBeatOne = overlay.values
          .every((g) => g.length < 2 || g.substring(1).replaceAll('.', '').isEmpty);
      if (!onBeatOne || steps == 0) return [main, overlay];
      overlay = DrumBarGrid(
        {
          for (final e in overlay.entries)
            if (e.value.isNotEmpty) e.key: e.value[0] + '.' * (steps - 1),
        },
        subdivision: main.subdivision,
      );
    }
    final merged = Map<String, String>.of(main);
    for (final e in overlay.entries) {
      final under = merged[e.key];
      merged[e.key] = under == null ? e.value : _strongest(under, e.value);
    }
    return [DrumBarGrid(merged, subdivision: main.subdivision)];
  }

  /// Step by step, the stronger of the hits of [a] and [b].
  static String _strongest(String a, String b) {
    final length = a.length > b.length ? a.length : b.length;
    final out = StringBuffer();
    for (var i = 0; i < length; i++) {
      final ca = i < a.length ? a[i] : '.';
      final cb = i < b.length ? b[i] : '.';
      out.write(DrumPatternParser.velocityScale(cb) >
              DrumPatternParser.velocityScale(ca)
          ? cb
          : ca);
    }
    return out.toString();
  }

  /// Keeps only the first step of every grid in [grids]: what a drummer
  /// plays on beat 1 of the crash bar (the cymbal and the bass drum, or the
  /// style's own low drum and gong), and nothing after it.
  @visibleForTesting
  static DrumBarGrid firstStepOf(DrumBarGrid grids) => DrumBarGrid(
        {
          for (final e in grids.entries)
            if (e.value.isNotEmpty && e.value[0] != '.')
              e.key: e.value[0] + '.' * (e.value.length - 1),
        },
        subdivision: grids.subdivision,
      );

  /// Where a note written at [beat] beats into the bar is played under a
  /// swing of [ratio], for pairs [pairBeats] long.
  ///
  /// Each pair (an eighth-note pair is one beat, a sixteenth pair half a
  /// beat) is bent so its middle lands at [ratio] of the pair: 0.5 leaves
  /// the grid straight, 0.67 puts the second note on the last third, a
  /// triplet swing. Notes inside the pair move in proportion, so under an
  /// eighth swing the "e" and the "a" of a beat keep their order around
  /// the swung "and".
  @visibleForTesting
  static double swungBeat(double beat, double ratio, double pairBeats) {
    if (ratio <= 0.5) return beat;
    // Tolerance for steps such as 1/3 beat that floating point cannot hold
    // exactly; without it a pair's start could fall into the pair before.
    final pairStart = ((beat + 1e-9) / pairBeats).floor() * pairBeats;
    final t = (beat - pairStart) / pairBeats;
    final bent = t < 0.5 ? t * 2 * ratio : ratio + (t - 0.5) * 2 * (1 - ratio);
    return pairStart + bent * pairBeats;
  }

  /// Evenly-spaced hits for a count-in section: [DrumSection.countInHits]
  /// notes spread across the bar.
  static List<ScheduledHit> _countInHits(
    DrumPatternData pattern,
    DrumSection section,
    double barStartBeat,
    int bar,
  ) {
    final hits = section.countInHits ?? 4;
    final note = section.countInNote ?? 37;
    final barDuration =
        pattern.timeSigNumerator * 4.0 / pattern.timeSigDenominator;
    final beatInterval = barDuration / hits;
    const durationBeats = 0.08;
    return [
      for (var i = 0; i < hits; i++)
        ScheduledHit(
          beatTimestamp: barStartBeat + i * beatInterval,
          noteOffBeat: barStartBeat + i * beatInterval + durationBeats,
          note: note,
          velocity: 90,
          bar: bar,
        ),
    ];
  }

  /// Adds to [out] the hits of one instrument's step grid.
  ///
  /// Iterates through each character in [grid]:
  /// - Rests (`.`) are skipped.
  /// - Each hit is moved by the swing (see [swungBeat]).
  /// - Timing jitter and velocity randomisation are applied from [rng].
  static void _instrumentHits({
    required List<ScheduledHit> out,
    required int bar,
    required double velocityScale,
    required DrumInstrumentDef instrDef,
    required String grid,
    required double barStartBeat,
    required double stepDuration,
    required double swingRatio,
    required double swingPairBeats,
    required double humanFactor,
    required Random rng,
  }) {
    for (var step = 0; step < grid.length; step++) {
      final char = grid[step];
      final velScale = DrumPatternParser.velocityScale(char);
      if (velScale == 0.0) continue; // rest — skip

      // A loose drummer leaves some ghost notes out.
      final skipChance = ghostSkipChance(humanFactor);
      if (char == 'g' && skipChance > 0 && rng.nextDouble() < skipChance) {
        continue;
      }

      // Position on the step grid, bent by the swing. Bars start on a
      // beat, so the swing pairs are counted from the start of the bar.
      var beat = barStartBeat +
          swungBeat(step * stepDuration, swingRatio, swingPairBeats);

      // Apply the instrument's systematic offset, in beats: negative plays
      // ahead of the beat (a pushed kick), positive behind it (a lazy snare).
      beat += instrDef.rush;

      // Apply random timing jitter scaled by humanisation amount.
      final maxJitter = instrDef.timingJitter * humanFactor;
      if (maxJitter > 0) {
        final jitter = (rng.nextDouble() * 2.0 - 1.0) * maxJitter;
        beat += jitter;
      }

      // Compute humanised velocity. [velocityScale] is the phrase's dynamic
      // build: a little softer at its start, full at its end.
      final baseVel =
          (instrDef.baseVelocity * velScale * velocityScale).round();
      final maxVelJitter =
          (instrDef.velocityRange * humanFactor).round();
      final velJitter = maxVelJitter > 0
          ? rng.nextInt(maxVelJitter * 2 + 1) - maxVelJitter
          : 0;
      final velocity = (baseVel + velJitter).clamp(1, 127);

      out.add(ScheduledHit(
        beatTimestamp: beat,
        noteOffBeat: beat + instrDef.durationBeats,
        note: instrDef.note,
        velocity: velocity,
        bar: bar,
        ghost: char == 'g',
      ));
    }
  }

  // ── Queue drain ───────────────────────────────────────────────────────────

  /// Fires note-ons from the queue whose timestamp has arrived.
  void _drainNoteOns(DrumGeneratorSession session, double currentBeat) {
    // A frozen line plays its clips in the looper instead: its hits are
    // let go unheard, and their note-offs then end nothing.
    final frozen = isFrozen?.call(session.instance.id) ?? false;
    while (session._noteOns.isNotEmpty &&
        session._noteOns.first.beatTimestamp <= currentBeat) {
      final hit = session._noteOns.removeAt(0);
      if (frozen) continue;
      _hitOn(session, hit.note, hit.velocity);
    }
  }

  /// Plays [note] for [session]: on the instruments its MIDI OUT is cabled
  /// into, when there are any, else on its own channel. Where it played is
  /// kept, so its note-off goes there even if the cables change meanwhile.
  void _hitOn(DrumGeneratorSession session, int note, int velocity) {
    final targets = _targets(session);
    if (targets.isNotEmpty && onNote != null) {
      // The same drum hit again before its end: end the first one.
      _hitOff(session, note);
      for (final t in targets) {
        onNote!(t, 0x90, note, velocity);
      }
      session._routedNotes[note] = List.of(targets);
      return;
    }
    _engine.playNote(
      channel: session.instance.midiChannel - 1, // 0-indexed
      key: note,
      velocity: velocity,
      // The drums keep their own pattern; the MIDI Looper does not take them.
      recordable: false,
    );
  }

  /// Ends [note] for [session], where [_hitOn] played it.
  void _hitOff(DrumGeneratorSession session, int note) {
    final routed = session._routedNotes.remove(note);
    if (routed != null) {
      for (final t in routed) {
        onNote?.call(t, 0x80, note, 0);
      }
      return;
    }
    _engine.stopNote(
      channel: session.instance.midiChannel - 1,
      key: note,
      recordable: false,
    );
  }

  /// Fires note-offs from the queue whose timestamp has arrived.
  void _drainNoteOffs(DrumGeneratorSession session, double currentBeat) {
    while (session._noteOffs.isNotEmpty &&
        session._noteOffs.first.noteOffBeat <= currentBeat) {
      final hit = session._noteOffs.removeAt(0);
      _hitOff(session, hit.note);
    }
  }

  // ── Sorted list insertion ─────────────────────────────────────────────────

  /// Inserts [hit] into [session._noteOns] maintaining sort by beatTimestamp.
  void _insertSortedNoteOn(DrumGeneratorSession session, ScheduledHit hit) {
    final list = session._noteOns;
    var lo = 0;
    var hi = list.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (list[mid].beatTimestamp <= hit.beatTimestamp) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    list.insert(lo, hit);
  }

  /// Inserts [hit] into [session._noteOffs] maintaining sort by noteOffBeat.
  void _insertSortedNoteOff(DrumGeneratorSession session, ScheduledHit hit) {
    final list = session._noteOffs;
    var lo = 0;
    var hi = list.length;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      if (list[mid].noteOffBeat <= hit.noteOffBeat) {
        lo = mid + 1;
      } else {
        hi = mid;
      }
    }
    list.insert(lo, hit);
  }

  // ── Channel initialisation ────────────────────────────────────────────────

  /// Sets the session's MIDI channel to GM drum bank 128, on the drum kit
  /// the style asks for (see [kitProgram]).
  ///
  /// This is required because the default AudioEngine state uses bank 0
  /// (melodic instruments) for all channels.  Without this call, notes
  /// 35–81 on a melodic channel produce piano / string sounds instead of
  /// kick drums and cymbals.
  void _initDrumChannel(DrumGeneratorSession session) {
    final channel = session.instance.midiChannel - 1; // 0-indexed
    final kit = session.patternData?.kit ?? DrumKit.standard;
    _engine.assignPatchToChannel(channel, kitProgram(channel, kit), bank: 128);
  }

  /// The bank-128 program to play [kit] with on [channel]: the kit's own
  /// when the channel's soundfont has it, the standard kit (0) otherwise.
  /// A soundfont whose presets are unknown also gets 0, since selecting a
  /// program the soundfont lacks can leave the channel silent.
  int kitProgram(int channel, DrumKit kit) {
    if (kit == DrumKit.standard || channel < 0 || channel > 15) return 0;
    final path = _engine.channels[channel].soundfontPath;
    final drums = _engine.sf2Presets[path]?[128];
    return drums != null && drums.containsKey(kit.program) ? kit.program : 0;
  }

  // ── Pattern resolution ────────────────────────────────────────────────────

  /// Resolves the pattern data for [session] from the registry.
  ///
  /// After resolution, propagates the pattern's time signature to the
  /// transport (when not playing) so the metronome LED and bar counter
  /// reflect the drum pattern's metre — e.g. 6/8 for Bossa Nova.
  void _resolvePattern(DrumGeneratorSession session) {
    final builtinId = session.instance.builtinPatternId;
    final customPath = session.instance.customPatternPath;

    if (builtinId != null) {
      session.patternData = DrumPatternRegistry.instance.find(builtinId);
    } else if (customPath != null) {
      // A user pattern is read back from the text saved with the project.
      // Projects saved before that only have the path, which cannot be read
      // here; such a slot stays silent until the file is loaded again.
      final yaml = session.instance.customPatternYaml;
      session.patternData =
          yaml == null ? null : parseCustomPattern(yaml, customPath);
    } else {
      // Fall back to the first available pattern.
      final all = DrumPatternRegistry.instance.all;
      if (all.isNotEmpty) {
        session.patternData = all.first;
        session.instance.builtinPatternId = all.first.id;
      }
    }

    // Propagate the pattern's time signature to the transport so the
    // metronome and bar display stay in sync with the drum pattern metre.
    if (session.patternData != null) {
      _syncTransportTimeSignature(session.patternData!);
    }
    // A new style may ask for another drum kit.
    _initDrumChannel(session);
  }

  /// Applies [pattern]'s time signature to the transport when not playing.
  ///
  /// Changing time signature during playback would desync all scheduled hits,
  /// so we only apply when the transport is stopped.  The user can always
  /// override the transport time sig manually from the transport bar.
  void _syncTransportTimeSignature(DrumPatternData pattern) {
    if (_transport.isPlaying) return;
    _transport.timeSigNumerator = pattern.timeSigNumerator;
    _transport.timeSigDenominator = pattern.timeSigDenominator;
  }

  // ── MIDI helpers ──────────────────────────────────────────────────────────

  /// Ends every drum note of [session], on its channel or its target.
  ///
  /// Called when transport stops or a slot is removed, to prevent stuck notes.
  void _sendAllNotesOff(DrumGeneratorSession session) {
    // The hits on cabled instruments first, wherever they are.
    for (final note in session._routedNotes.keys.toList()) {
      _hitOff(session, note);
    }
    // GM drum notes range 35–81; send individual note-offs for robustness.
    for (var note = 35; note <= 81; note++) {
      _hitOff(session, note);
    }
  }

  // ── Lifecycle ─────────────────────────────────────────────────────────────

  @override
  void dispose() {
    _transport.removeListener(_onTransportChanged);
    song.removeListener(_onSongChanged);
    _stopTicker();
    super.dispose();
  }
}
