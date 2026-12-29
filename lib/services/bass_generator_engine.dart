import 'dart:math';

import 'package:flutter/foundation.dart';

import '../models/bass_generator_plugin_instance.dart';
import '../models/chord_symbol.dart';
import '../models/sequencer.dart';
import 'bass_arranger.dart';
import 'drum_generator_engine.dart';
import 'song_structure.dart';
import 'transport_engine.dart';

/// How far ahead of a bar its notes are planned, in beats. Short, so an
/// edit to the chords or the style is heard from the next bar; long enough
/// for the drums to have planned their kicks (they plan bars ahead). Off
/// the beat (a quarter past it), so the planning never lands on the tick
/// that starts a beat's notes.
const double _kPlanAheadBeats = 1.75;

/// A planned bass note, in transport beats.
class _Scheduled {
  final double on;
  final double off;
  final int note;
  final int velocity;

  const _Scheduled(this.on, this.off, this.note, this.velocity);
}

/// A note sounding now, waiting for its note-off.
class _Sounding {
  final String slotId;
  final int note;
  final double off;

  const _Sounding(this.slotId, this.note, this.off);
}

/// What the engine keeps for one Bass Generator slot while it plays.
class BassGeneratorSession {
  /// The slot's settings. Replaced when a project is opened: the rack then
  /// holds a new instance with the same slot id.
  BassGeneratorPluginInstance instance;

  /// Bars already planned (from 0 at the song start).
  final Set<int> _plannedBars = {};

  /// Notes planned and not yet started, in start order.
  final List<_Scheduled> _pending = [];

  /// Notes playing, waiting for their end.
  final List<_Sounding> _sounding = [];

  /// The last note planned in each bar, so the next bar's line goes on
  /// from it.
  final Map<int, int> _lastNoteOfBar = {};

  /// Seed of this play's small choices (the walking bass's line). Drawn
  /// again each time the transport starts, so two plays differ, while a
  /// bar planned twice in one play does not change.
  int seed = Random().nextInt(0x7fffffff);

  /// Constructs a session for [instance].
  BassGeneratorSession(this.instance);
}

/// Plays the Bass Generator slots along the transport.
///
/// Every 10 ms while the transport plays, each active slot with an
/// instrument to play on plans its next bar a beat ahead: the chord of
/// each beat comes from the song's chord grid ([SongStructure.chordAt]),
/// the notes from [BassArranger], and with "Follow the kick" the rhythm
/// from the drum generator ([DrumGeneratorEngine.kickBeatsBetween]).
/// Notes are sent through [onNote] to the slot's instrument.
///
/// Bars are counted from the song start, like the song form, so the bass
/// changes chord exactly when the song changes block. Where no chord is
/// written (the drum count-in, a section without a grid) it rests.
class BassGeneratorEngine extends ChangeNotifier {
  final TransportEngine _transport;

  /// The song: its bar grid and its chords.
  final SongStructure song;

  /// The drums, for "Follow the kick"; null without a drum engine.
  final DrumGeneratorEngine? drums;

  /// Plays (status 0x90) or ends (0x80) [note] on the instrument [slotId].
  /// Wired to `RackState.replayLoopNote`, which neither snaps nor records.
  void Function(String slotId, int status, int note, int velocity)? onNote;

  /// The instruments the bass slot [slotId]'s MIDI OUT is cabled into, in
  /// cable order; empty when it is cabled nowhere (the bass is silent).
  /// Wired by bass_rack_bridge.dart to the audio graph.
  List<String> Function(String slotId)? targetsOf;

  /// Called after a setting changes, to autosave the project.
  VoidCallback? onChanged;

  /// Whether the bass slot [slotId]'s line is frozen into notes in the
  /// MIDI Looper (see `LooperEngine.freezeLine`): its clips play there and
  /// the generator stays silent, so the two never play together. Wired by
  /// main.dart.
  bool Function(String slotId)? isFrozen;

  final Map<String, BassGeneratorSession> _sessions = {};
  bool _wasPlaying = false;

  /// Creates the engine, following [_transport] and [song].
  BassGeneratorEngine(this._transport, this.song, {this.drums}) {
    _transport.addListener(_onTransportChanged);
    song.addListener(_onSongChanged);
    _wasPlaying = _transport.isPlaying;
    if (_wasPlaying) _startTicker();
  }

  // ── Sessions ────────────────────────────────────────────────────────────

  /// Registers slot [slotId], or points its session at [instance] after a
  /// project was opened.
  void ensureSession(String slotId, BassGeneratorPluginInstance instance) {
    final existing = _sessions[slotId];
    if (existing == null) {
      _sessions[slotId] = BassGeneratorSession(instance);
    } else if (!identical(existing.instance, instance)) {
      _silence(existing);
      existing.instance = instance;
    }
  }

  /// Forgets slot [slotId] (deleted), ending its notes.
  void removeSession(String slotId) {
    final session = _sessions.remove(slotId);
    if (session != null) _silence(session);
    notifyListeners();
  }

  /// The settings of slot [slotId], or null for an unknown slot.
  BassGeneratorPluginInstance? instanceFor(String slotId) =>
      _sessions[slotId]?.instance;

  // ── Settings ────────────────────────────────────────────────────────────

  /// Turns slot [slotId]'s bass on or off.
  void setActive(String slotId, bool active) =>
      _change(slotId, (i) => i.isActive = active);

  /// Called when the cables change: a note still sounding on an instrument
  /// that is no longer cabled is ended there, so nothing hangs on it.
  void routingChanged() {
    for (final session in _sessions.values) {
      final current = _targets(session).toSet();
      final gone =
          session._sounding.where((s) => !current.contains(s.slotId)).toList();
      for (final s in gone) {
        session._sounding.remove(s);
        onNote?.call(s.slotId, 0x80, s.note, 0);
      }
    }
    notifyListeners();
  }

  /// The instruments [session]'s MIDI OUT is cabled into, in cable order.
  List<String> _targets(BassGeneratorSession session) =>
      targetsOf?.call(session.instance.id) ?? const [];

  /// Sets slot [slotId]'s style.
  void setStyle(String slotId, BassStyle style) =>
      _change(slotId, (i) => i.style = style);

  /// Sets the shape of slot [slotId]'s Arpeggio style.
  void setArpPattern(String slotId, BassArpPattern pattern) =>
      _change(slotId, (i) => i.arpPattern = pattern);

  /// Sets how far slot [slotId]'s Walking style strays from the scale.
  void setWalkColor(String slotId, BassWalkColor color) =>
      _change(slotId, (i) => i.walkColor = color);

  /// Sets slot [slotId]'s register (see [BassGeneratorPluginInstance.octave]).
  void setOctave(String slotId, int octave) => _change(
        slotId,
        (i) => i.octave = octave.clamp(
          BassGeneratorPluginInstance.minOctave,
          BassGeneratorPluginInstance.maxOctave,
        ),
      );

  /// Sets whether slot [slotId] follows the kick.
  void setFollowKick(String slotId, bool follow) =>
      _change(slotId, (i) => i.followKick = follow);

  /// Sets slot [slotId]'s velocity.
  void setVelocity(String slotId, int velocity) =>
      _change(slotId, (i) => i.velocity = velocity.clamp(1, 127));

  /// Applies [edit] to slot [slotId] and replans from the next bar. The
  /// notes sounding end first: a note must end on the instrument it began
  /// on, and a style change should not leave the old line ringing.
  void _change(String slotId, void Function(BassGeneratorPluginInstance) edit) {
    final session = _sessions[slotId];
    if (session == null) return;
    _silence(session);
    edit(session.instance);
    notifyListeners();
    onChanged?.call();
  }

  // ── Transport ───────────────────────────────────────────────────────────

  void _onTransportChanged() {
    final playing = _transport.isPlaying;
    if (_wasPlaying && !playing) {
      _stopTicker();
      for (final session in _sessions.values) {
        _silence(session);
      }
    }
    if (!_wasPlaying && playing) {
      for (final session in _sessions.values) {
        _silence(session);
        session.seed = Random().nextInt(0x7fffffff);
      }
      _startTicker();
    }
    _wasPlaying = playing;
  }

  /// The chords or the form changed: replan from the next bar.
  void _onSongChanged() {
    final next = _barAt(_transport.positionInBeats) + 1;
    for (final session in _sessions.values) {
      session._plannedBars.removeWhere((b) => b >= next);
      final from = _barStart(next);
      session._pending.removeWhere((n) => n.on >= from - 1e-6);
    }
  }

  /// Plays on the transport's shared tick (see
  /// [TransportEngine.addTickListener]), in the same pass as the drums, so
  /// a bass note and the kick it lands with leave together.
  void _startTicker() => _transport.addTickListener(tick);

  /// Leaves the transport's tick.
  void _stopTicker() => _transport.removeTickListener(tick);

  // ── Playing ─────────────────────────────────────────────────────────────

  /// Plays the notes whose time has come, then plans what is near. Runs on
  /// the transport's tick while it plays; public so tests drive it beat by
  /// beat.
  ///
  /// The notes go first: planning a bar takes a moment, which would hold
  /// back the notes due in this very tick. Notes the planning puts in the
  /// past (the first bar, right after Play) start in the second pass.
  @visibleForTesting
  void tick() {
    if (!_transport.isPlaying) return;
    final now = _transport.positionInBeats;
    for (final session in _sessions.values) {
      _release(session, now);
      _start(session, now);
    }
    for (final session in _sessions.values) {
      _planAhead(session, now);
      _start(session, now);
    }
  }

  /// Plans the bar being played and the next one once it is near.
  void _planAhead(BassGeneratorSession session, double now) {
    final instance = session.instance;
    if (!instance.isActive || _targets(session).isEmpty) return;
    final bar = _barAt(now);
    for (var b = bar < 0 ? 0 : bar; b <= bar + 1; b++) {
      if (session._plannedBars.contains(b)) continue;
      final start = _barStart(b);
      if (now < start - _kPlanAheadBeats) continue;
      final kicks = _kicksFor(instance, start);
      // The drums have not planned that bar yet: ask again next tick,
      // unless the bar has already begun.
      if (kicks == _notYet && now < start) continue;
      session._plannedBars.add(b);
      _plan(session, b, kicks == _notYet ? null : kicks);
    }
  }

  /// Marks "the drums have not planned this bar yet".
  static const List<double> _notYet = [-1];

  /// The kicks of the bar starting at [start], relative to it; null for the
  /// style's own rhythm; [_notYet] when the drums will tell later.
  List<double>? _kicksFor(BassGeneratorPluginInstance instance, double start) {
    final drums = this.drums;
    if (!instance.followKick || drums == null || drums.leadInstance == null) {
      return null;
    }
    final beats = drums.kickBeatsBetween(start - 0.25, start + song.barBeats);
    if (beats == null) return _notYet;
    return [for (final b in beats) b - start];
  }

  /// Writes the notes of bar [bar].
  void _plan(BassGeneratorSession session, int bar, List<double>? kicks) {
    final start = _barStart(bar);
    final barBeats = song.barBeats;
    final beats = barBeats.ceil();
    // The chord of each beat, read a hair after the beat so a chord written
    // on it is the one heard.
    final chords = <ChordSymbol?>[
      for (var i = 0; i < beats; i++) song.chordAt(start + i + 0.01),
    ];
    final notes = BassArranger.planBar(
      chords: chords,
      nextChord: song.chordAt(start + barBeats + 0.01),
      style: session.instance.style,
      octave: session.instance.octave,
      velocity: session.instance.velocity,
      barBeats: barBeats,
      kicks: kicks,
      arpPattern: session.instance.arpPattern,
      walkColor: session.instance.walkColor,
      previousNote: session._lastNoteOfBar[bar - 1],
      // One seed per bar of this play.
      seed: session.seed ^ (bar * 0x9E3779B1),
    );
    if (notes.isNotEmpty) {
      session._lastNoteOfBar[bar] =
          notes.reduce((a, b) => b.start >= a.start ? b : a).note;
    }
    session._lastNoteOfBar.removeWhere((b, _) => b < bar - 2);
    for (final n in notes) {
      session._pending.add(
        _Scheduled(start + n.start, start + n.start + n.length, n.note, n.velocity),
      );
    }
    session._pending.sort((a, b) => a.on.compareTo(b.on));
  }

  /// Starts every note whose time has come.
  void _start(BassGeneratorSession session, double now) {
    final targets = _targets(session);
    // A frozen line plays its clips in the looper: its notes go unheard.
    final frozen = isFrozen?.call(session.instance.id) ?? false;
    while (session._pending.isNotEmpty && session._pending.first.on <= now) {
      final n = session._pending.removeAt(0);
      if (!session.instance.isActive || frozen) continue;
      for (final target in targets) {
        // Two notes on the same key must not overlap: end the old one first.
        _endNote(session, target, n.note);
        onNote?.call(target, 0x90, n.note, n.velocity);
        session._sounding.add(_Sounding(target, n.note, n.off));
      }
    }
  }

  /// Ends every note whose time is up.
  void _release(BassGeneratorSession session, double now) {
    final due = session._sounding.where((s) => s.off <= now).toList();
    for (final s in due) {
      session._sounding.remove(s);
      onNote?.call(s.slotId, 0x80, s.note, 0);
    }
  }

  /// Ends [note] on [slotId] if it is still sounding.
  void _endNote(BassGeneratorSession session, String slotId, int note) {
    final same = session._sounding
        .where((s) => s.slotId == slotId && s.note == note)
        .toList();
    for (final s in same) {
      session._sounding.remove(s);
      onNote?.call(slotId, 0x80, note, 0);
    }
  }

  /// Ends the notes sounding and forgets everything planned.
  void _silence(BassGeneratorSession session) {
    for (final s in session._sounding) {
      onNote?.call(s.slotId, 0x80, s.note, 0);
    }
    session._sounding.clear();
    session._pending.clear();
    session._plannedBars.clear();
    session._lastNoteOfBar.clear();
  }

  // ── Freezing ────────────────────────────────────────────────────────────

  /// What the bass slot [slotId] plays in each block of the song form, as
  /// notes, for freezing its line (see `LooperEngine.freezeLine`): one list
  /// per block, in form order, each note in beats from its block's start.
  ///
  /// Each bar is planned as the engine plans it on this play (same seed,
  /// same chords), the line running on from block to block; with "Follow
  /// the kick" it follows the drums' kicks as they would freeze
  /// ([DrumGeneratorEngine.formKickBeats]). Null for an unknown slot or
  /// without an active song form.
  List<List<ClipNote>>? freezeForm(String slotId) {
    final session = _sessions[slotId];
    final form = song.form;
    if (session == null || !form.isActive) return null;
    final instance = session.instance;
    final kicks = instance.followKick ? drums?.formKickBeats() : null;
    final barBeats = song.barBeats;
    final beats = barBeats.ceil();
    final blocks = <List<ClipNote>>[];
    int? last;
    var rel = 0;
    for (final block in form.blocks) {
      final bars = song.blockBars(block);
      final length = bars * barBeats;
      final notes = <ClipNote>[];
      for (var b = 0; b < bars; b++) {
        final songBar = song.countInBars + rel + b;
        final start = _barStart(songBar);
        final planned = BassArranger.planBar(
          chords: [
            for (var i = 0; i < beats; i++) song.chordAt(start + i + 0.01),
          ],
          nextChord: song.chordAt(start + barBeats + 0.01),
          style: instance.style,
          octave: instance.octave,
          velocity: instance.velocity,
          barBeats: barBeats,
          kicks: kicks == null || rel + b >= kicks.length ? null : kicks[rel + b],
          arpPattern: instance.arpPattern,
          walkColor: instance.walkColor,
          previousNote: last,
          seed: session.seed ^ (songBar * 0x9E3779B1),
        );
        if (planned.isNotEmpty) {
          last = planned.reduce((x, y) => y.start >= x.start ? y : x).note;
        }
        for (final n in planned) {
          final on = b * barBeats + n.start;
          if (on >= length) continue;
          final off = on + n.length > length ? length : on + n.length;
          notes.add(ClipNote(start: on, length: off - on, pitch: n.note, velocity: n.velocity));
        }
      }
      rel += bars;
      notes.sort((x, y) => x.start.compareTo(y.start));
      blocks.add(notes);
    }
    return blocks;
  }

  // ── Bar grid ────────────────────────────────────────────────────────────

  /// The bar (from 0 at the song start) holding transport beat [beat].
  int _barAt(double beat) =>
      ((beat - SongStructure.songStartBeat) / song.barBeats + 1e-9).floor();

  /// Transport beat at which bar [bar] starts.
  double _barStart(int bar) =>
      SongStructure.songStartBeat + bar * song.barBeats;

  @override
  void dispose() {
    _stopTicker();
    _transport.removeListener(_onTransportChanged);
    song.removeListener(_onSongChanged);
    for (final session in _sessions.values) {
      _silence(session);
    }
    super.dispose();
  }
}
