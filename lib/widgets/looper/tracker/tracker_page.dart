import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/loop_track.dart';
import '../../../models/sequencer.dart';
import '../../../models/song_part.dart';
import '../../../models/tracker.dart';
import '../../../models/tracker_effect.dart';
import '../../../services/looper_engine.dart';
import '../../../services/rack_state.dart';
import '../../../services/song_structure.dart';
import '../../../services/transport_engine.dart';
import '../../rack/looper_labels.dart';
import '../looper_grid.dart' show LooperRow, looperRows, partColor, partName;
import '../piano_roll/piano_roll_page.dart' show LinkedBlocks, openPianoRoll;
import 'tracker_effect_editor.dart';
import 'tracker_pad.dart';

const Color _kBg = Color(0xFF101016);
const Color _kBar = Color(0xFF16161E);
const Color _kBorder = Color(0xFF2A2A3F);
const Color _kMuted = Color(0xFF9D9DB0);
const Color _kDim = Color(0xFF4A4A5E);
const Color _kNote = Color(0xFFF2F2F7);
const Color _kVolume = Color(0xFF8FE3B0);
const Color _kEffect = Color(0xFFFF9EC7);
const Color _kCursor = Color(0xFF9FE3FF);
const Color _kPlay = Color(0xFF56E39F);

/// The width of the line numbers on the left.
const double _kNumberWidth = 34;

/// The width of a note column: "C-4 40".
const double _kNoteWidth = 66;

/// The width of an effect column: "308".
const double _kEffectWidth = 42;

/// Lines per beat the view offers.
const List<int> _kLinesPerBeat = [1, 2, 4, 8];

/// How long a note typed sounds, so the user hears what they wrote.
const Duration _kAuditionLength = Duration(milliseconds: 250);

/// The tracks the phone shows side by side: the screen has room for two.
const int _kPhoneTracks = 2;

/// Opens the tracker on [part] (null: the free column), full screen, the
/// cursor on the track of [slotId] when one is given.
Future<void> openTracker(
  BuildContext context, {
  required SongPart? part,
  String? slotId,
}) {
  return Navigator.of(context).push(MaterialPageRoute<void>(
    builder: (_) => TrackerPage(part: part, initialSlotId: slotId),
  ));
}

/// One track as the tracker shows it: its row of the grid, its clip in the
/// part (if it has one yet), the layer written to, and that layer's notes
/// laid out in columns.
class _TrackView {
  final LooperRow row;
  final SequencerClip? clip;
  final LoopTrack? layer;
  final int layerIndex;
  final TrackerLayout layout;

  /// The clip's length in beats, or the length a new clip would have.
  final double length;

  _TrackView(this.row, this.clip, this.layer, this.layerIndex, this.layout, this.length);

  /// The track's slot id.
  String get slotId => row.slotId!;

  /// The effects written on the layer.
  List<TrackerEffect> get effects => layer?.effects ?? const [];

  /// The columns the track takes: its note columns, then its effects.
  int get width => layout.columns.length + 1;
}

/// A column of the tracker: a note column of a track ([voice]) or its
/// effect column ([voice] null).
class _Column {
  final _TrackView track;
  final int? voice;

  _Column(this.track, this.voice);

  /// Whether this is the track's effect column.
  bool get isEffect => voice == null;

  /// The column's width on screen.
  double get width => isEffect ? _kEffectWidth : _kNoteWidth;
}

/// The tracker view of one part of the song (spec section 5.3): its lines
/// scroll down, one column per track, each line of a column holding a note
/// and its volume, and each track an effect column.
///
/// Notes are typed on the pad (touch screens) or on the computer keyboard,
/// two rows of it laid out like a piano. Effects are picked in words, the
/// hexadecimal code written for the user. What is written changes the
/// part's clips, heard in every block of the part, as the line under the
/// title says.
class TrackerPage extends StatefulWidget {
  /// The part shown, or null for the free column.
  final SongPart? part;

  /// The track the cursor starts on, if any.
  final String? initialSlotId;

  /// Creates the tracker of [part].
  const TrackerPage({super.key, required this.part, this.initialSlotId});

  @override
  State<TrackerPage> createState() => _TrackerPageState();
}

class _TrackerPageState extends State<TrackerPage>
    with SingleTickerProviderStateMixin {
  late final LooperEngine _engine = context.read<LooperEngine>();
  final ScrollController _vertical = ScrollController();
  final ScrollController _horizontal = ScrollController();
  final FocusNode _focus = FocusNode(debugLabel: 'tracker');

  /// The line under the playhead, null while nothing plays.
  final ValueNotifier<int?> _playLine = ValueNotifier(null);
  late final Ticker _ticker = createTicker(_onTick);

  /// Whether the lines were scrolled by hand while the looper played: they
  /// then stay put until the playhead comes back on screen, rather than
  /// being taken away from what the user went to look at.
  bool _heldByUser = false;

  /// Lines per beat.
  int _linesPerBeat = 4;

  /// Whether line numbers and volumes read in hexadecimal.
  bool _hex = true;

  /// Lines the cursor moves down after each entry.
  int _step = 1;

  /// The octave the pad and the keyboard's lower row play.
  int _octave = 4;

  /// The cursor: its line, its column, and within a note column its field
  /// (0 the note, 1 the volume).
  int _line = 0;
  int _column = 0;
  int _field = 0;

  /// The digits typed so far into a volume or an effect, on the keyboard.
  String _typed = '';

  /// The volume the pad writes, 0-64.
  int _volume = 64;

  /// The tracks the phone shows, by slot id.
  final List<String> _shown = [];

  /// Note columns added by hand per track, for a chord on an empty line.
  final Map<String, int> _extraColumns = {};

  /// The layer each track writes to, by its index in the clip.
  final Map<String, int> _layerPick = {};

  /// Note-offs waiting to end the notes played to be heard.
  final List<Timer> _auditions = [];

  /// Runs the playhead's ticker while the looper plays, and only then: a
  /// ticker left running would redraw the screen sixty times a second for
  /// nothing.
  void _syncTicker(bool playing) {
    if (playing && !_ticker.isActive) {
      _heldByUser = false;
      _ticker.start();
    } else if (!playing && _ticker.isActive) {
      _ticker.stop();
      _playLine.value = null;
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    for (final t in _auditions) {
      t.cancel();
    }
    _vertical.dispose();
    _horizontal.dispose();
    _focus.dispose();
    _playLine.dispose();
    super.dispose();
  }

  // ── Tracks and columns ────────────────────────────────────────────────────

  /// The tracks the tracker can write to: every instrument row of the
  /// grid, but not a generator's line that still makes up its part.
  List<_TrackView> _tracks(RackState rack, SongStructure song) {
    final rows = looperRows(
      rack,
      groupIntoTracks(_engine.projectSession.tracks),
      soundTracks: _engine.soundTracks,
    );
    final views = <_TrackView>[];
    for (final row in rows) {
      final slotId = row.slotId;
      if (slotId == null) continue;
      if (row.isGenerator && !_engine.isFrozenLine(slotId)) continue;
      views.add(_view(row, song));
    }
    return views;
  }

  /// [row]'s clip in the part, its picked layer and its notes in columns.
  _TrackView _view(LooperRow row, SongStructure song) {
    final clip = row.track?.clipFor(widget.part);
    final layers = clip?.layers ?? const <LoopTrack>[];
    final index = (_layerPick[row.slotId] ?? 0).clamp(0, math.max(0, layers.length - 1)).toInt();
    final layer = layers.isEmpty ? null : layers[index];
    final notes = layer == null
        ? const <ClipNote>[]
        : splitNotes(layer.events, layer.lengthInBeats).notes;
    final extra = _extraColumns[row.slotId] ?? 0;
    final layout = TrackerLayout.of(notes, minColumns: 1 + extra);
    final length = layer?.lengthInBeats ?? _newClipLength(song);
    return _TrackView(row, clip, layer, index, layout, length);
  }

  /// The length a new clip of the part gets, as the looper makes it: the
  /// part's first block, or four bars for the free column.
  double _newClipLength(SongStructure song) {
    final part = widget.part;
    final bar = _engine.beatsPerBar.toDouble();
    if (part == null) return 4 * bar;
    final block = song.form.blocks.where((b) => b.part == part).firstOrNull;
    if (block == null) return 4 * bar;
    return song.blockBars(block) * song.barBeats;
  }

  /// The tracks on screen: all of them, but the two picked on a phone.
  List<_TrackView> _visible(List<_TrackView> tracks, bool phone) {
    if (!phone) return tracks;
    _shown.removeWhere((id) => !tracks.any((t) => t.slotId == id));
    // The track the tracker was opened from comes first, the next ones
    // fill the rest.
    final initial = widget.initialSlotId;
    if (_shown.isEmpty && tracks.any((t) => t.slotId == initial)) _shown.add(initial!);
    for (final t in tracks) {
      if (_shown.length >= _kPhoneTracks) break;
      if (!_shown.contains(t.slotId)) _shown.add(t.slotId);
    }
    return [for (final t in tracks) if (_shown.contains(t.slotId)) t];
  }

  /// Every column of [tracks], left to right.
  static List<_Column> _columnsOf(List<_TrackView> tracks) => [
        for (final t in tracks) ...[
          for (var v = 0; v < t.layout.columns.length; v++) _Column(t, v),
          _Column(t, null),
        ],
      ];

  /// The beats of one line.
  double get _lineBeats => 1 / _linesPerBeat;

  // ── Playhead ──────────────────────────────────────────────────────────────

  /// Follows the playhead: the line the first clip on screen is playing.
  void _onTick(Duration _) {
    if (!mounted) return;
    int? line;
    final session = _engine.projectSession;
    if (session.isPlayingActive) {
      for (final t in session.tracks) {
        if (t.part != widget.part || t.blockId != null) continue;
        final phase = _engine.playbackPhase(kProjectLooperId, t);
        final length = t.lengthInBeats;
        if (phase == null || length == null) continue;
        line = (phase * length * _linesPerBeat).floor();
        break;
      }
    }
    if (_playLine.value == line) return;
    _playLine.value = line;
    if (line != null) _follow(line);
  }

  /// Keeps the line [line] being played in the middle of the screen, the
  /// way trackers scroll the pattern under a fixed play line.
  void _follow(int line) {
    if (!_vertical.hasClients) return;
    final rowHeight = _rowHeight(context);
    final position = _vertical.position;
    final top = line * rowHeight;
    final view = position.viewportDimension;
    final inView = top >= position.pixels && top + rowHeight <= position.pixels + view;
    if (inView) _heldByUser = false; // back on screen: follow again
    if (_heldByUser) return;
    final centred = top - (view - rowHeight) / 2;
    _vertical.jumpTo(centred.clamp(0.0, position.maxScrollExtent));
  }

  /// Notes a scroll of the lines by hand ([_heldByUser]). Scrolls made by
  /// the page itself (following, or showing the cursor) are not the
  /// user's and report no direction.
  bool _onUserScroll(UserScrollNotification n) {
    if (n.direction != ScrollDirection.idle && _ticker.isActive) {
      _heldByUser = true;
    }
    return false;
  }

  // ── Writing ───────────────────────────────────────────────────────────────

  /// The layer [t] writes to, made (an empty clip of the part) when the
  /// track has none yet.
  LoopTrack _layerFor(_TrackView t) =>
      t.layer ?? _engine.createClip(kProjectLooperId, t.slotId, widget.part);

  /// Where the cursor's line starts, in beats.
  double get _cursorBeat => _line * _lineBeats;

  /// Whether the cursor's line is inside [t]'s clip.
  bool _inClip(_TrackView t) => _cursorBeat < t.length - 1e-9;

  /// Writes [pitch] in the cursor's note column, plays it, moves on.
  void _typeNote(_Column c, int pitch) {
    if (c.isEffect || !_inClip(c.track)) return;
    final t = c.track;
    final layer = _layerFor(t);
    final notes = trackerWriteNote(
      t.layout,
      column: c.voice!,
      beat: _cursorBeat,
      length: _lineBeats,
      clipLength: t.length,
      pitch: pitch.clamp(0, 127),
      channel: _channelOf(t),
    );
    _engine.setLayerNotes(kProjectLooperId, layer.id, notes);
    _audition(t.slotId, pitch);
    _advance();
  }

  /// The MIDI channel new notes of [t] are written on: its instrument's.
  int _channelOf(_TrackView t) =>
      ((t.row.plugin?.midiChannel ?? 1) - 1).clamp(0, 15);

  /// Writes a note-off ("===") in the cursor's note column.
  void _typeOff(_Column c) {
    final layer = c.track.layer;
    if (c.isEffect || layer == null) return;
    final notes = trackerWriteOff(c.track.layout,
        column: c.voice!, beat: _cursorBeat, length: _lineBeats);
    _engine.setLayerNotes(kProjectLooperId, layer.id, notes);
    _advance();
  }

  /// Empties the cursor's cell: its note (or note-off), or its effect.
  void _clear(_Column c) {
    final t = c.track;
    final layer = t.layer;
    if (layer == null) return;
    if (c.isEffect) {
      _setEffect(t, null);
    } else {
      final notes = trackerClearNote(t.layout,
          column: c.voice!, beat: _cursorBeat, length: _lineBeats, clipLength: t.length);
      _engine.setLayerNotes(kProjectLooperId, layer.id, notes);
    }
    _advance();
  }

  /// Sets the volume (0-64) of the note on the cursor's line.
  void _writeVolume(_Column c, int volume) {
    final layer = c.track.layer;
    if (c.isEffect || layer == null) return;
    final notes = trackerSetVelocity(c.track.layout,
        column: c.voice!,
        beat: _cursorBeat,
        length: _lineBeats,
        velocity: trackerVolumeToVelocity(volume));
    _engine.setLayerNotes(kProjectLooperId, layer.id, notes);
    _advance();
  }

  /// Writes [effect] on the cursor's line of [t] (null: takes it away).
  void _setEffect(_TrackView t, TrackerEffect? effect) {
    if (effect == null && t.layer == null) return;
    if (!_inClip(t)) return;
    final layer = _layerFor(t);
    final effects = trackerSetEffect(layer.effects,
        beat: _cursorBeat, length: _lineBeats, effect: effect);
    _engine.setLayerEffects(kProjectLooperId, layer.id, effects);
  }

  /// Writes the effect [command] with [value] on the cursor's line.
  void _writeEffect(_TrackView t, TrackerCommand command, int value) {
    _setEffect(
      t,
      TrackerEffect.of(command, value, beat: _cursorBeat, length: _lineBeats),
    );
    _advance();
  }

  /// Moves the cursor down by the step, after an entry.
  void _advance() => _moveLine(_step);

  /// Plays [pitch] for a moment on the track's instrument.
  void _audition(String slotId, int pitch) {
    final rack = context.read<RackState>();
    rack.replayLoopNote(slotId, 0x90, pitch, 100);
    late final Timer timer;
    timer = Timer(_kAuditionLength, () {
      rack.replayLoopNote(slotId, 0x80, pitch, 0);
      _auditions.remove(timer);
    });
    _auditions.add(timer);
  }

  // ── Cursor ────────────────────────────────────────────────────────────────

  /// The number of lines of the longest clip on screen.
  int _lineCount(List<_TrackView> tracks, SongStructure song) {
    final length = tracks.map((t) => t.length).fold(_newClipLength(song), math.max);
    return math.max(1, (length * _linesPerBeat).round());
  }

  /// Lines on screen, kept by [build] for the cursor's moves.
  int _lines = 1;

  /// Columns on screen, kept by [build] for the cursor's moves.
  List<_Column> _columns = const [];

  /// Moves the cursor [by] lines, wrapping round the clip.
  void _moveLine(int by) {
    setState(() {
      _line = (_line + by) % _lines;
      if (_line < 0) _line += _lines;
      _typed = '';
    });
    _reveal();
  }

  /// Moves the cursor one field right ([by] 1) or left (-1): the note, its
  /// volume, the next column.
  void _moveField(int by) {
    setState(() {
      _typed = '';
      final c = _columns[_column];
      final fields = c.isEffect ? 1 : 2;
      final f = _field + by;
      if (f >= 0 && f < fields) {
        _field = f;
        return;
      }
      _column = (_column + by).clamp(0, _columns.length - 1);
      _field = by < 0 && !_columns[_column].isEffect ? 1 : 0;
    });
  }

  /// Puts the cursor on [line] of [column].
  void _pick(int line, int column) {
    setState(() {
      _line = line;
      _column = column;
      _field = 0;
      _typed = '';
    });
    _focus.requestFocus();
  }

  /// Scrolls the cursor's line into view.
  void _reveal() {
    if (!_vertical.hasClients) return;
    final rowHeight = _rowHeight(context);
    final top = _line * rowHeight;
    final view = _vertical.position.viewportDimension;
    final offset = _vertical.offset;
    if (top < offset) {
      _vertical.jumpTo(top);
    } else if (top + rowHeight > offset + view) {
      _vertical.jumpTo(top + rowHeight - view);
    }
  }

  /// The height of a line: a little taller on touch screens.
  static double _rowHeight(BuildContext context) =>
      MediaQuery.of(context).size.width >= 1200 ? 20 : 22;

  // ── Keyboard ──────────────────────────────────────────────────────────────

  /// The physical keys of the computer keyboard laid out as a piano: the
  /// bottom letter row from the octave picked (Z is C), the top letter
  /// row and the digits above it one octave higher (Q is C). Physical keys,
  /// so an AZERTY keyboard plays the same places (W is C there).
  static final Map<PhysicalKeyboardKey, int> _pianoKeys = {
    PhysicalKeyboardKey.keyZ: 0,
    PhysicalKeyboardKey.keyS: 1,
    PhysicalKeyboardKey.keyX: 2,
    PhysicalKeyboardKey.keyD: 3,
    PhysicalKeyboardKey.keyC: 4,
    PhysicalKeyboardKey.keyV: 5,
    PhysicalKeyboardKey.keyG: 6,
    PhysicalKeyboardKey.keyB: 7,
    PhysicalKeyboardKey.keyH: 8,
    PhysicalKeyboardKey.keyN: 9,
    PhysicalKeyboardKey.keyJ: 10,
    PhysicalKeyboardKey.keyM: 11,
    PhysicalKeyboardKey.comma: 12,
    PhysicalKeyboardKey.keyL: 13,
    PhysicalKeyboardKey.period: 14,
    PhysicalKeyboardKey.keyQ: 12,
    PhysicalKeyboardKey.digit2: 13,
    PhysicalKeyboardKey.keyW: 14,
    PhysicalKeyboardKey.digit3: 15,
    PhysicalKeyboardKey.keyE: 16,
    PhysicalKeyboardKey.keyR: 17,
    PhysicalKeyboardKey.digit5: 18,
    PhysicalKeyboardKey.keyT: 19,
    PhysicalKeyboardKey.digit6: 20,
    PhysicalKeyboardKey.keyY: 21,
    PhysicalKeyboardKey.digit7: 22,
    PhysicalKeyboardKey.keyU: 23,
    PhysicalKeyboardKey.keyI: 24,
    PhysicalKeyboardKey.digit9: 25,
    PhysicalKeyboardKey.keyO: 26,
    PhysicalKeyboardKey.digit0: 27,
    PhysicalKeyboardKey.keyP: 28,
  };

  /// The digit physical digit keys stand for, the same on every layout.
  static final Map<PhysicalKeyboardKey, int> _digitKeys = {
    for (final (i, k) in [
      PhysicalKeyboardKey.digit0,
      PhysicalKeyboardKey.digit1,
      PhysicalKeyboardKey.digit2,
      PhysicalKeyboardKey.digit3,
      PhysicalKeyboardKey.digit4,
      PhysicalKeyboardKey.digit5,
      PhysicalKeyboardKey.digit6,
      PhysicalKeyboardKey.digit7,
      PhysicalKeyboardKey.digit8,
      PhysicalKeyboardKey.digit9,
    ].indexed)
      k: i,
    for (final (i, k) in [
      PhysicalKeyboardKey.numpad0,
      PhysicalKeyboardKey.numpad1,
      PhysicalKeyboardKey.numpad2,
      PhysicalKeyboardKey.numpad3,
      PhysicalKeyboardKey.numpad4,
      PhysicalKeyboardKey.numpad5,
      PhysicalKeyboardKey.numpad6,
      PhysicalKeyboardKey.numpad7,
      PhysicalKeyboardKey.numpad8,
      PhysicalKeyboardKey.numpad9,
    ].indexed)
      k: i,
  };

  /// The hex digit (0-15) a key types, or null: digits by their place,
  /// A-F by their label (they move between layouts).
  static int? _hexDigit(KeyEvent event, {required bool letters}) {
    final digit = _digitKeys[event.physicalKey];
    if (digit != null) return digit;
    if (!letters) return null;
    const hex = 'abcdef';
    final label = event.logicalKey.keyLabel.toLowerCase();
    final i = label.length == 1 ? hex.indexOf(label) : -1;
    return i >= 0 ? 10 + i : null;
  }

  /// The computer keyboard: arrows move, the piano rows write notes, 1
  /// writes a note-off, Delete clears, Space plays, digits type a volume or
  /// an effect.
  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent || _columns.isEmpty) return KeyEventResult.ignored;
    final key = event.logicalKey;
    final handled = _moveKey(key) || _actionKey(key);
    if (handled) return KeyEventResult.handled;
    final c = _columns[_column];
    if (c.isEffect) return _effectKey(c, event);
    if (_field == 1) return _volumeKey(c, event);
    return _noteKey(c, event);
  }

  /// Arrows, Tab, Page Up / Down, Home and End.
  bool _moveKey(LogicalKeyboardKey key) {
    final page = _linesPerBeat * 4;
    if (key == LogicalKeyboardKey.arrowUp) {
      _moveLine(-1);
    } else if (key == LogicalKeyboardKey.arrowDown) {
      _moveLine(1);
    } else if (key == LogicalKeyboardKey.arrowLeft) {
      _moveField(-1);
    } else if (key == LogicalKeyboardKey.arrowRight) {
      _moveField(1);
    } else if (key == LogicalKeyboardKey.pageUp) {
      _moveLine(-page);
    } else if (key == LogicalKeyboardKey.pageDown) {
      _moveLine(page);
    } else if (key == LogicalKeyboardKey.home) {
      _moveLine(-_line);
    } else if (key == LogicalKeyboardKey.end) {
      _moveLine(_lines - 1 - _line);
    } else if (key == LogicalKeyboardKey.tab) {
      _nextTrack();
    } else {
      return false;
    }
    return true;
  }

  /// Delete, Space and the octave keys (+ and - of the number pad).
  bool _actionKey(LogicalKeyboardKey key) {
    if (key == LogicalKeyboardKey.delete || key == LogicalKeyboardKey.backspace) {
      _clear(_columns[_column]);
    } else if (key == LogicalKeyboardKey.space) {
      _togglePlay();
    } else if (key == LogicalKeyboardKey.numpadAdd) {
      setState(() => _octave = math.min(8, _octave + 1));
    } else if (key == LogicalKeyboardKey.numpadSubtract) {
      setState(() => _octave = math.max(0, _octave - 1));
    } else {
      return false;
    }
    return true;
  }

  /// Puts the cursor on the next track's first column.
  void _nextTrack() {
    final here = _columns[_column].track;
    var i = _column;
    while (i < _columns.length && identical(_columns[i].track, here)) {
      i++;
    }
    setState(() {
      _column = i < _columns.length ? i : 0;
      _field = 0;
      _typed = '';
    });
  }

  /// A key in a note field: a piano key writes its note, 1 a note-off.
  KeyEventResult _noteKey(_Column c, KeyEvent event) {
    if (event.physicalKey == PhysicalKeyboardKey.digit1) {
      _typeOff(c);
      return KeyEventResult.handled;
    }
    final offset = _pianoKeys[event.physicalKey];
    if (offset == null) return KeyEventResult.ignored;
    _typeNote(c, (_octave + 1) * 12 + offset);
    return KeyEventResult.handled;
  }

  /// A key in a volume field: two digits, hexadecimal or decimal.
  KeyEventResult _volumeKey(_Column c, KeyEvent event) {
    final digit = _hexDigit(event, letters: _hex);
    if (digit == null) return KeyEventResult.ignored;
    final radix = _hex ? 16 : 10;
    if (digit >= radix) return KeyEventResult.ignored;
    final typed = _typed + digit.toRadixString(radix);
    if (typed.length < 2) {
      setState(() => _typed = typed);
    } else {
      _typed = '';
      _writeVolume(c, int.parse(typed, radix: radix).clamp(0, 64));
    }
    return KeyEventResult.handled;
  }

  /// A key in an effect field: three hex digits, the command then its
  /// parameter, as a tracker types them ("308").
  KeyEventResult _effectKey(_Column c, KeyEvent event) {
    final digit = _hexDigit(event, letters: true);
    if (digit == null) return KeyEventResult.ignored;
    final typed = _typed + digit.toRadixString(16);
    if (typed.length < 3) {
      setState(() => _typed = typed);
      return KeyEventResult.handled;
    }
    _typed = '';
    final code = int.parse(typed[0], radix: 16);
    final param = int.parse(typed.substring(1), radix: 16);
    final effect = code == 0 && param == 0
        ? null
        : TrackerEffect(beat: _cursorBeat, length: _lineBeats, code: code, param: param);
    _setEffect(c.track, effect);
    _advance();
    return KeyEventResult.handled;
  }

  // ── Transport ─────────────────────────────────────────────────────────────

  /// Plays the song from the part, or stops it.
  void _togglePlay() {
    final transport = context.read<TransportEngine>();
    final song = context.read<SongStructure>();
    if (transport.isPlaying) {
      _engine.stop(kProjectLooperId);
      transport.stop();
      return;
    }
    final part = widget.part;
    final block = part == null ? -1 : song.form.blocks.indexWhere((b) => b.part == part);
    if (block >= 0) song.startAtBlock(block);
    _engine.startPlayback(kProjectLooperId);
    if (!transport.isPlaying) transport.play();
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final engine = context.watch<LooperEngine>();
    _syncTicker(engine.projectSession.isPlayingActive);
    final rack = context.watch<RackState>();
    final song = context.watch<SongStructure>();
    final transport = context.watch<TransportEngine>();
    final width = MediaQuery.of(context).size.width;
    final wide = width >= 1200;
    final phone = width < 600;
    final tracks = _tracks(rack, song);
    final visible = _visible(tracks, phone);
    _columns = _columnsOf(visible);
    _lines = _lineCount(visible, song);
    _line = _line.clamp(0, _lines - 1);
    _column = _column.clamp(0, math.max(0, _columns.length - 1));
    _placeInitialCursor();

    return Scaffold(
      backgroundColor: _kBg,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(l10n, song, transport, wide),
            if (phone && tracks.length > 1) _trackChips(l10n, tracks),
            Expanded(
              child: _columns.isEmpty
                  ? _empty(l10n)
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: _grid(l10n)),
                        if (wide) _inspector(l10n),
                      ],
                    ),
            ),
            if (_columns.isNotEmpty) _status(l10n),
            if (!wide && _columns.isNotEmpty) _pad(l10n),
          ],
        ),
      ),
    );
  }

  /// Whether the cursor was put on [TrackerPage.initialSlotId] yet.
  bool _placed = false;

  /// Puts the cursor on the track the tracker was opened from, once.
  void _placeInitialCursor() {
    if (_placed) return;
    _placed = true;
    final initial = widget.initialSlotId;
    final i = _columns.indexWhere((c) => c.track.slotId == initial);
    if (i >= 0) _column = i;
  }

  /// No track to write to: says how to get one.
  Widget _empty(AppLocalizations l10n) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(l10n.trackerNoTrack,
              textAlign: TextAlign.center, style: const TextStyle(color: _kMuted)),
        ),
      );

  /// The top: back, "Chorus · tracker", which blocks it changes, play, the
  /// view's settings and help. Below 900 px the blocks go to a second line.
  Widget _header(AppLocalizations l10n, SongStructure song, TransportEngine transport, bool wide) {
    final track = _columns.isEmpty ? null : _columns[_column].track;
    final link = LinkedBlocks(
      part: widget.part,
      song: song,
      track: track?.row.track,
      blockId: null,
    );
    final roomy = MediaQuery.of(context).size.width >= 900;
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: _kBar,
        border: Border(bottom: BorderSide(color: _kBorder)),
      ),
      child: Column(children: [
        SizedBox(
          height: 48,
          child: Row(children: [
            const BackButton(color: Color(0xFFD6D6E0)),
            Container(
              width: 6,
              height: 22,
              decoration: BoxDecoration(
                color: partColor(widget.part),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                l10n.trackerTitle(partName(l10n, widget.part)),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700),
              ),
            ),
            if (roomy) ...[const SizedBox(width: 14), Flexible(child: link)],
            const Spacer(),
            if (wide) ..._wideSettings(l10n),
            IconButton(
              tooltip: transport.isPlaying ? l10n.pianoRollStop : l10n.pianoRollPlay,
              icon: Icon(transport.isPlaying ? Icons.stop : Icons.play_arrow,
                  color: transport.isPlaying ? const Color(0xFFFF8A80) : _kPlay),
              onPressed: _togglePlay,
            ),
            if (!wide) _settingsMenu(l10n),
            IconButton(
              tooltip: l10n.trackerHelpTooltip,
              icon: const Icon(Icons.help_outline, size: 20),
              color: _kMuted,
              onPressed: () => _showHelp(l10n),
            ),
            const SizedBox(width: 4),
          ]),
        ),
        if (!roomy)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
            child: Align(alignment: Alignment.centerLeft, child: link),
          ),
      ]),
    );
  }

  /// The view's settings in the header of a wide screen: lines per beat,
  /// the step, hexadecimal or decimal.
  List<Widget> _wideSettings(AppLocalizations l10n) => [
        PopupMenuButton<int>(
          tooltip: l10n.trackerLinesPerBeatTooltip,
          initialValue: _linesPerBeat,
          onSelected: (v) => setState(() => _linesPerBeat = v),
          itemBuilder: (_) => [
            for (final n in _kLinesPerBeat)
              PopupMenuItem(value: n, child: Text(l10n.trackerLinesPerBeat(n))),
          ],
          child: _settingLabel(l10n.trackerLinesPerBeat(_linesPerBeat)),
        ),
        PopupMenuButton<int>(
          tooltip: l10n.trackerStepTooltip,
          initialValue: _step,
          onSelected: (v) => setState(() => _step = v),
          itemBuilder: (_) => [
            for (var n = 0; n <= 8; n++)
              PopupMenuItem(value: n, child: Text(l10n.trackerStep(n))),
          ],
          child: _settingLabel(l10n.trackerStep(_step)),
        ),
        TextButton(
          onPressed: () => setState(() => _hex = !_hex),
          child: Text(_hex ? l10n.trackerHex : l10n.trackerDecimal,
              style: const TextStyle(fontSize: 12)),
        ),
      ];

  /// A setting's current value, as the header shows it.
  Widget _settingLabel(String text) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Text(text, style: const TextStyle(color: Colors.white, fontSize: 12)),
      );

  /// The view's settings in one menu on a narrower screen.
  Widget _settingsMenu(AppLocalizations l10n) => PopupMenuButton<VoidCallback>(
        tooltip: l10n.trackerSettingsTooltip,
        icon: const Icon(Icons.tune, color: Color(0xFFD6D6E0)),
        onSelected: (action) => setState(action),
        itemBuilder: (_) => [
          for (final n in _kLinesPerBeat)
            CheckedPopupMenuItem(
              checked: n == _linesPerBeat,
              value: () => _linesPerBeat = n,
              child: Text(l10n.trackerLinesPerBeat(n)),
            ),
          const PopupMenuDivider(),
          CheckedPopupMenuItem(
            checked: _hex,
            value: () => _hex = !_hex,
            child: Text(l10n.trackerHex),
          ),
        ],
      );

  /// On a phone, the tracks to show side by side: two at a time.
  Widget _trackChips(AppLocalizations l10n, List<_TrackView> tracks) => SizedBox(
        height: 44,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          children: [
            for (final t in tracks)
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: FilterChip(
                  visualDensity: VisualDensity.compact,
                  selected: _shown.contains(t.slotId),
                  avatar: CircleAvatar(backgroundColor: t.row.color, radius: 5),
                  label: Text(_trackName(l10n, t), style: const TextStyle(fontSize: 12)),
                  onSelected: (_) => _showTrack(t.slotId),
                ),
              ),
          ],
        ),
      );

  /// Shows the track [slotId] on the phone, in place of the one shown the
  /// longest.
  void _showTrack(String slotId) {
    if (_shown.contains(slotId)) return;
    setState(() {
      if (_shown.length >= _kPhoneTracks) _shown.removeAt(0);
      _shown.add(slotId);
      _column = 0;
    });
  }

  /// The instrument's name.
  String _trackName(AppLocalizations l10n, _TrackView t) {
    final plugin = t.row.plugin;
    return plugin == null ? l10n.looperGridInstrumentGone : looperInstrumentName(l10n, plugin);
  }

  // ── Grid ──────────────────────────────────────────────────────────────────

  /// The lines and columns, scrolling down and, when the columns do not
  /// fit, sideways.
  Widget _grid(AppLocalizations l10n) {
    final total = _kNumberWidth + _columns.fold(0.0, (w, c) => w + c.width);
    final rowHeight = _rowHeight(context);
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: LayoutBuilder(
        builder: (context, box) => Scrollbar(
          controller: _horizontal,
          child: SingleChildScrollView(
            controller: _horizontal,
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: math.max(total, box.maxWidth),
              height: box.maxHeight,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _columnHeads(l10n),
                  Expanded(
                    child: ValueListenableBuilder<int?>(
                      valueListenable: _playLine,
                      builder: (context, playing, _) =>
                          NotificationListener<UserScrollNotification>(
                        onNotification: _onUserScroll,
                        child: ListView.builder(
                          controller: _vertical,
                          itemExtent: rowHeight,
                          itemCount: _lines,
                          itemBuilder: (context, line) => _row(line, playing),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The tracks' names over their columns, each with its menu.
  Widget _columnHeads(AppLocalizations l10n) {
    final heads = <Widget>[const SizedBox(width: _kNumberWidth)];
    _TrackView? last;
    for (final c in _columns) {
      if (identical(c.track, last)) continue;
      last = c.track;
      final width = _columns
          .where((o) => identical(o.track, c.track))
          .fold(0.0, (w, o) => w + o.width);
      heads.add(_TrackHead(
        width: width,
        name: _trackName(l10n, c.track),
        color: c.track.row.color,
        layer: c.track.clip == null || c.track.clip!.layers.length < 2
            ? null
            : l10n.trackerLayer(c.track.layerIndex + 1, c.track.clip!.layers.length),
        onPianoRoll: () => openPianoRoll(context, slotId: c.track.slotId, part: widget.part),
        onAddColumn: () => setState(() {
          _extraColumns[c.track.slotId] = (_extraColumns[c.track.slotId] ?? 0) + 1;
        }),
        onNextLayer: c.track.clip == null || c.track.clip!.layers.length < 2
            ? null
            : () => setState(() {
                  _layerPick[c.track.slotId] =
                      (c.track.layerIndex + 1) % c.track.clip!.layers.length;
                }),
      ));
    }
    return SizedBox(height: 28, child: Row(children: heads));
  }

  /// One line: its number, then each column's cell.
  Widget _row(int line, int? playing) {
    final beatLine = line % _linesPerBeat == 0;
    final barLine = line % (_linesPerBeat * _engine.beatsPerBar) == 0;
    final Color background;
    if (line == playing) {
      background = const Color(0xFF173A2A);
    } else if (line == _line) {
      background = const Color(0xFF1E2A3A);
    } else if (barLine) {
      background = const Color(0xFF1F1F2C);
    } else if (beatLine) {
      background = const Color(0xFF191922);
    } else {
      background = _kBg;
    }
    return Container(
      color: background,
      child: Row(children: [
        SizedBox(
          width: _kNumberWidth,
          child: Text(
            _number(line),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: beatLine ? const Color(0xFFD6D6E0) : _kMuted,
              fontSize: 12,
              fontFamily: 'monospace',
            ),
          ),
        ),
        for (final (i, c) in _columns.indexed) _cell(line, i, c),
      ]),
    );
  }

  /// A line number, in hexadecimal or decimal, two digits at least.
  String _number(int line) => _hex
      ? line.toRadixString(16).toUpperCase().padLeft(2, '0')
      : line.toString().padLeft(2, '0');

  /// The cell of [column] (its index [index]) on [line].
  Widget _cell(int line, int index, _Column column) {
    final from = line * _lineBeats;
    final inside = from < column.track.length - 1e-9;
    final cursor = index == _column && line == _line;
    final spans = column.isEffect
        ? _effectSpans(column.track, from, inside)
        : _noteSpans(column, from, inside, cursor);
    return GestureDetector(
      key: ValueKey('tracker-cell-$line-$index'),
      behavior: HitTestBehavior.opaque,
      onTap: () => _pick(line, index),
      child: Container(
        width: column.width,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          border: Border(
            left: BorderSide(
              color: column.voice == 0 ? _kBorder : const Color(0xFF1C1C26),
            ),
          ),
          color: cursor ? const Color(0xFF2C3E55) : null,
        ),
        child: Text.rich(
          TextSpan(children: spans),
          style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
        ),
      ),
    );
  }

  /// A note cell: the note (or "===") and its volume.
  List<TextSpan> _noteSpans(_Column c, double from, bool inside, bool cursor) {
    if (!inside) return const [TextSpan(text: '      ', style: TextStyle(color: _kDim))];
    final layout = c.track.layout;
    final to = from + _lineBeats;
    final i = layout.noteOn(c.voice!, from, to);
    final String note;
    final String volume;
    if (i != null) {
      final n = layout.notes[i];
      note = trackerNoteName(n.pitch);
      volume = _volumeText(trackerVelocityToVolume(n.velocity));
    } else {
      note = layout.releasedOn(c.voice!, from, to, c.track.length) ? '===' : '···';
      volume = '··';
    }
    final volumeShown = cursor && _field == 1 && _typed.isNotEmpty
        ? _typed.toUpperCase().padRight(2, '·')
        : volume;
    return [
      TextSpan(
        text: note,
        style: TextStyle(
          color: i != null || note == '===' ? _kNote : _kDim,
          decoration: cursor && _field == 0 ? TextDecoration.underline : null,
          decorationColor: _kCursor,
        ),
      ),
      const TextSpan(text: ' '),
      TextSpan(
        text: volumeShown,
        style: TextStyle(
          color: i != null ? _kVolume : _kDim,
          decoration: cursor && _field == 1 ? TextDecoration.underline : null,
          decorationColor: _kCursor,
        ),
      ),
    ];
  }

  /// A volume, two digits, in hexadecimal or decimal.
  String _volumeText(int volume) => _hex
      ? volume.toRadixString(16).toUpperCase().padLeft(2, '0')
      : volume.toString().padLeft(2, '0');

  /// An effect cell: its three-character code, or what is being typed.
  List<TextSpan> _effectSpans(_TrackView t, double from, bool inside) {
    if (!inside) return const [TextSpan(text: '   ', style: TextStyle(color: _kDim))];
    final effect = trackerEffectOn(t.effects, from, _lineBeats);
    final here = _columns.isNotEmpty &&
        _columns[_column].isEffect &&
        identical(_columns[_column].track, t) &&
        (from - _cursorBeat).abs() < 1e-9;
    if (here && _typed.isNotEmpty) {
      return [
        TextSpan(text: _typed.toUpperCase().padRight(3, '·'), style: const TextStyle(color: _kCursor)),
      ];
    }
    return [
      TextSpan(
        text: effect == null ? '···' : trackerEffectCode(effect),
        style: TextStyle(color: effect == null ? _kDim : _kEffect),
      ),
    ];
  }

  // ── Status, pad and inspector ─────────────────────────────────────────────

  /// The line under the grid: what the cursor's cell holds, in words.
  Widget _status(AppLocalizations l10n) {
    final c = _columns[_column];
    final effect = trackerEffectOn(c.track.effects, _cursorBeat, _lineBeats);
    final line = l10n.trackerStatusLine(_number(_line));
    final text = effect == null
        ? '$line · ${_trackName(l10n, c.track)}'
        : '$line · ${trackerEffectCode(effect)} ${trackerEffectSentence(l10n, effect)}';
    return Container(
      color: _kBar,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Text(
        text,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: Color(0xFFD6D6E0), fontSize: 12),
      ),
    );
  }

  /// The pad of a touch screen: notes, volume, effects.
  Widget _pad(AppLocalizations l10n) {
    final c = _columns[_column];
    final effect = trackerEffectOn(c.track.effects, _cursorBeat, _lineBeats);
    return TrackerPad(
      octave: _octave,
      volume: _volume,
      step: _step,
      hex: _hex,
      compact: MediaQuery.of(context).size.height < 500,
      onOctave: (o) => setState(() => _octave = o.clamp(0, 8)),
      onVolume: (v) => setState(() => _volume = v),
      onStep: (s) => setState(() => _step = s),
      onNote: (pitch) => _typeNote(_columns[_column], pitch),
      onOff: () => _typeOff(_columns[_column]),
      onClear: () => _clear(_columns[_column]),
      onWriteVolume: () => _writeVolume(_columns[_column], _volume),
      onEffect: () => showTrackerEffectSheet(
        context,
        initial: effect,
        onWrite: (command, value) => _writeEffect(c.track, command, value),
        onRemove: effect == null ? null : () => _setEffect(c.track, null),
      ),
    );
  }

  /// The desktop's side panel: the cursor's line effect, picked in words,
  /// and the keyboard's keys.
  Widget _inspector(AppLocalizations l10n) {
    final c = _columns[_column];
    final effect = trackerEffectOn(c.track.effects, _cursorBeat, _lineBeats);
    return Container(
      width: 360,
      decoration: const BoxDecoration(
        color: _kBar,
        border: Border(left: BorderSide(color: _kBorder)),
      ),
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Text(_trackName(l10n, c.track),
              style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              icon: const Icon(Icons.piano, size: 18),
              label: Text(l10n.trackerOpenPianoRoll),
              onPressed: () => openPianoRoll(context, slotId: c.track.slotId, part: widget.part),
            ),
          ),
          const Divider(color: _kBorder),
          Text(l10n.trackerLineEffect(_number(_line)),
              style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          TrackerEffectEditor(
            initial: effect,
            scrollable: false,
            onWrite: (command, value) => _writeEffect(c.track, command, value),
            onRemove: effect == null ? null : () => _setEffect(c.track, null),
          ),
          const Divider(color: _kBorder),
          Text(l10n.trackerKeysTitle,
              style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Text(l10n.trackerKeysHelp(_octave),
              style: const TextStyle(color: _kMuted, fontSize: 12, height: 1.4)),
        ],
      ),
    );
  }

  /// How the tracker works: lines, columns, notes, effects, the keys.
  void _showHelp(AppLocalizations l10n) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.trackerHelpTooltip),
        content: SingleChildScrollView(
          child: Text('${l10n.trackerHelp}\n\n${l10n.trackerKeysHelp(_octave)}'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(MaterialLocalizations.of(context).closeButtonLabel),
          ),
        ],
      ),
    );
  }
}

/// A track's name over its columns, with a menu: open it on the piano
/// roll, add a note column, write to its next layer.
class _TrackHead extends StatelessWidget {
  final double width;
  final String name;
  final Color color;

  /// "Layer 1/2" when the clip has several, null otherwise.
  final String? layer;
  final VoidCallback onPianoRoll;
  final VoidCallback onAddColumn;

  /// Writes to the next layer; null when there is only one.
  final VoidCallback? onNextLayer;

  const _TrackHead({
    required this.width,
    required this.name,
    required this.color,
    required this.layer,
    required this.onPianoRoll,
    required this.onAddColumn,
    required this.onNextLayer,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      width: width,
      padding: const EdgeInsets.only(left: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A24),
        border: Border(
          left: const BorderSide(color: _kBorder),
          bottom: BorderSide(color: color, width: 2),
        ),
      ),
      child: Row(children: [
        Expanded(
          child: Text(
            layer == null ? name : '$name · $layer',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w600),
          ),
        ),
        PopupMenuButton<VoidCallback>(
          tooltip: l10n.trackerTrackMenu,
          padding: EdgeInsets.zero,
          iconSize: 16,
          icon: const Icon(Icons.more_vert, color: _kMuted),
          onSelected: (action) => action(),
          itemBuilder: (_) => [
            PopupMenuItem(value: onPianoRoll, child: Text(l10n.trackerOpenPianoRoll)),
            PopupMenuItem(value: onAddColumn, child: Text(l10n.trackerAddColumn)),
            if (onNextLayer != null)
              PopupMenuItem(value: onNextLayer!, child: Text(l10n.trackerNextLayer)),
          ],
        ),
      ]),
    );
  }
}
