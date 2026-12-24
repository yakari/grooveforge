import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../../models/loop_track.dart';
import '../../../models/sequencer.dart';

// ── Look ──────────────────────────────────────────────────────────────────────

/// The colours of a clip's layers, in turn: yellow, cyan, pink… chosen not
/// to be mistaken for the parts' colours.
const List<Color> kLayerColors = [
  Color(0xFFFFD166),
  Color(0xFF6FD3FF),
  Color(0xFFF78FB3),
  Color(0xFF9CE37D),
  Color(0xFFC3A6FF),
];

/// The colour of the layer at [index] in its clip.
Color layerColor(int index) => kLayerColors[index % kLayerColors.length];

const Color _kBg = Color(0xFF101016);
const Color _kLaneWhite = Color(0xFF181820);
const Color _kLaneBlack = Color(0xFF131319);
const Color _kLaneLine = Color(0xFF1D1D26);
const Color _kBeatLine = Color(0xFF2E2E3A);
const Color _kBarLine = Color(0xFF5A5A6A);
const Color _kStepLine = Color(0xFF1C1C25);
const Color _kKeyWhite = Color(0xFFD6D6E0);
const Color _kKeyBlack = Color(0xFF0B0B10);
const Color _kChordText = Color(0xFFFFD8A6);
const Color _kGhost = Color(0xFF9D9DB0);
const Color _kOutside = Color(0xCC0B0B10);

/// Width of the keyboard down the left side.
const double kPianoRollKeysWidth = 48;

/// Height of the chords' band above the notes, when the clip has chords.
const double _kChordHeight = 22;

/// Height of the velocity lane under the notes.
const double _kVelocityHeight = 56;

/// From this far inside a note's right end, a drag resizes it rather than
/// moving it, with a mouse; a finger gets [_kResizeGripTouch].
const double _kResizeGripMouse = 8;

/// The same as [_kResizeGripMouse] for a finger, which covers far more
/// than a 14 px row and cannot see what it is on.
const double _kResizeGripTouch = 16;

/// How far past a note's right end a drag still resizes it, with a mouse
/// and with a finger: the end is a line, easier to grab from both sides.
const double _kResizeOutsideMouse = 4;
const double _kResizeOutsideTouch = 10;

/// Width of the handle drawn past the selected note's end, and how far
/// around it a finger still grabs it.
const double _kHandleWidth = 10;
const double _kHandleReachTouch = 22;

/// Highest MIDI note.
const int _kTopPitch = 127;

/// Whether [pitch] is a black key.
bool _isBlack(int pitch) => const {1, 3, 6, 8, 10}.contains(pitch % 12);

// ── Chords ────────────────────────────────────────────────────────────────────

/// A chord of the song drawn over the clip: its symbol, from [start] to
/// [end], in beats from the start of the clip.
typedef ChordSpan = ({String symbol, double start, double end});

// ── Canvas ────────────────────────────────────────────────────────────────────

/// The piano roll's editing surface: a keyboard down the left, time across,
/// a note as a bar on its key's lane, the song's chords in a band above and
/// each note's velocity in a lane below.
///
/// Every layer of the clip is drawn, in its colour; the notes of
/// [targetLayerId] are the ones edited. Tapping a note of another layer
/// picks that layer ([onPickLayer]).
///
/// - Tap an empty spot: a note there, on the grid, as long as the last one
///   drawn or resized.
/// - Drag a note: move it in time and pitch, on the grid. Drag its right
///   end: make it longer or shorter.
/// - Double-tap a note (or Delete with a keyboard): erase it.
/// - Drag a velocity bar: louder or softer.
/// - Drag an empty spot, scroll the wheel: move around. Pinch, or Ctrl and
///   the wheel: zoom in time.
///
/// Each finished gesture hands the layer's new notes to [onCommit].
class PianoRollCanvas extends StatefulWidget {
  /// The clip's layers, oldest first.
  final List<LoopTrack> layers;

  /// The layer the notes drawn go to.
  final String targetLayerId;

  /// Length of the clip, in beats.
  final double length;

  /// Distance between grid lines, in beats: where notes snap.
  final double grid;

  /// Length of a bar, in beats.
  final double barBeats;

  /// The song's chords over the clip, if it plays in a part that has them.
  final List<ChordSpan> chords;

  /// Notes of the other tracks in the same part, drawn faintly.
  final List<ClipNote> ghosts;

  /// Whether the looper plays, so a playhead may show.
  final bool playing;

  /// Where the clip is now, 0 to 1, or null when it is not heard.
  final double? Function() phase;

  /// A layer's notes after an edit.
  final void Function(String layerId, List<ClipNote> notes) onCommit;

  /// The user picked a note of another layer: that layer becomes the one
  /// edited.
  final ValueChanged<String> onPickLayer;

  /// Plays a note briefly, as it is drawn or moved, so the user hears it.
  final void Function(int pitch, int velocity) onAudition;

  /// Told whether a note is selected, so an Erase button can follow.
  final ValueChanged<bool>? onSelection;

  /// Creates the editing surface of a clip.
  const PianoRollCanvas({
    super.key,
    required this.layers,
    required this.targetLayerId,
    required this.length,
    required this.grid,
    required this.barBeats,
    required this.chords,
    required this.ghosts,
    required this.playing,
    required this.phase,
    required this.onCommit,
    required this.onPickLayer,
    required this.onAudition,
    this.onSelection,
  });

  @override
  State<PianoRollCanvas> createState() => PianoRollCanvasState();
}

/// What a drag in progress does.
enum _Drag { none, scroll, move, resize, velocity, zoom }

/// State of [PianoRollCanvas]: the view (scroll, zoom), the notes being
/// edited and the gesture in progress.
class PianoRollCanvasState extends State<PianoRollCanvas>
    with SingleTickerProviderStateMixin {
  /// The edited layer's notes as shown, ahead of the engine during a drag.
  List<ClipNote> _notes = const [];

  /// The notes of every layer, worked out once per change of the clip
  /// rather than on every frame the playhead moves.
  Map<String, List<ClipNote>> _layerCache = const {};

  /// Index in [_notes] of the selected note, if any.
  int? _selectedIndex;
  int? get _selected => _selectedIndex;
  set _selected(int? value) {
    final had = _selectedIndex != null;
    _selectedIndex = value;
    if (had != (value != null)) {
      // Told after the frame: this can change while the tree builds.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onSelection?.call(_selectedIndex != null);
      });
    }
  }

  /// Width of one beat, in pixels: the time zoom.
  double _beatWidth = 48;

  /// Height of one key's lane, in pixels.
  double _rowHeight = 16;

  /// How far the view is scrolled right and down, in pixels.
  double _scrollX = 0, _scrollY = 0;

  /// Size of the surface at the last layout.
  Size _size = Size.zero;

  /// Whether the view was fitted to the clip yet (on the first layout).
  bool _fitted = false;

  /// Length of the next note drawn: the last one drawn or resized.
  double? _drawLength;

  /// Velocity of the next note drawn: the last one set.
  int _drawVelocity = 100;

  // Gesture in progress.
  _Drag _drag = _Drag.none;

  /// The note tapped last, while a second tap on it would erase it.
  ClipNote? _lastTapped;

  /// Time since [_lastTapped] was tapped.
  final Stopwatch _sinceLastTap = Stopwatch();

  /// Where the last pointer went down.
  ///
  /// A drag is only recognised once the finger has slid some 18 px, and
  /// the gesture reports where it is by then: deciding what was grabbed
  /// from that point would take a press on a note's end for one well past
  /// it. The drag is decided, and measured, from here instead.
  Offset? _downAt;

  /// The mouse cursor: a left-right arrow over a note's end, to show it
  /// can be dragged there.
  MouseCursor _cursor = MouseCursor.defer;
  Offset _dragStart = Offset.zero;
  ClipNote? _dragNote;
  double _dragScrollX = 0, _dragScrollY = 0, _dragBeatWidth = 48;
  bool _dragChanged = false;

  /// Repaints the playhead every frame while the looper plays, and turns
  /// the page when it runs off the view.
  late final Ticker _ticker = createTicker(_onTick);
  final ValueNotifier<double?> _phase = ValueNotifier(null);

  /// Whether the view was moved by hand while the looper played: it then
  /// stays put until the playhead comes back into it, rather than being
  /// taken away from what the user went to look at.
  bool _heldByUser = false;

  final FocusNode _focus = FocusNode(debugLabel: 'pianoRoll');

  /// The beat at the left edge of the view (for tests).
  @visibleForTesting
  double get firstBeatShown => _scrollX / _beatWidth;

  /// The beat at the right edge of the view (for tests).
  @visibleForTesting
  double get lastBeatShown => (_scrollX + _gridWidth) / _beatWidth;

  /// The edited layer's notes as shown (for tests).
  @visibleForTesting
  List<ClipNote> get notes => _notes;

  /// Where [beat] on the key [pitch] is on screen, in the middle of its
  /// lane (for tests).
  @visibleForTesting
  Offset globalPointFor(double beat, int pitch) {
    final box = context.findRenderObject()! as RenderBox;
    return box.localToGlobal(
      Offset(_xOf(beat), _yOf(pitch) + _rowHeight / 2),
    );
  }

  @override
  void initState() {
    super.initState();
    _cacheLayers();
    _notes = _layerNotes(widget.targetLayerId);
    _syncTicker();
  }

  @override
  void didUpdateWidget(PianoRollCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    _cacheLayers();
    // The engine's notes win, except while a drag shows its own.
    if (_drag == _Drag.none) {
      if (oldWidget.targetLayerId != widget.targetLayerId) _selected = null;
      _notes = _layerNotes(widget.targetLayerId);
      if (_selected != null && _selected! >= _notes.length) _selected = null;
    }
    _syncTicker();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _phase.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Runs the playhead's ticker only while the looper plays.
  void _syncTicker() {
    if (widget.playing && !_ticker.isActive) {
      _heldByUser = false;
      _ticker.start();
    }
    if (!widget.playing && _ticker.isActive) {
      _ticker.stop();
      _phase.value = null;
    }
  }

  /// One frame of playback: moves the playhead and keeps it in view.
  void _onTick(Duration _) {
    final phase = widget.phase();
    _phase.value = phase;
    if (phase != null) _follow(phase * widget.length);
  }

  /// Keeps the beat [beat] being played on screen, the way a score's page
  /// is turned: when the playhead runs off the right edge (or wraps back
  /// to the clip's start, off the left one), the view jumps so it starts
  /// just before it. Turning a page at a time, rather than scrolling
  /// every frame, leaves the notes still long enough to be read and
  /// touched.
  void _follow(double beat) {
    if (_drag != _Drag.none || _gridWidth <= 0) return;
    final x = beat * _beatWidth - _scrollX;
    final inView = x >= 0 && x <= _gridWidth;
    if (inView) {
      _heldByUser = false; // back in view: follow again from here
      return;
    }
    if (_heldByUser) return;
    // A little of what was just played stays visible on the left.
    final margin = math.min(_beatWidth / 2, _gridWidth / 8);
    // Back on the clip's first page (it wrapped): show its very start.
    final onFirstPage = beat * _beatWidth < _gridWidth - margin;
    setState(() {
      _scrollX = onFirstPage ? 0 : beat * _beatWidth - margin;
      _clampScroll();
    });
  }

  /// Notes that the user moved the view by hand ([_heldByUser]).
  void _movedByUser() {
    if (widget.playing) _heldByUser = true;
  }

  /// Works out the notes of every layer of the clip.
  void _cacheLayers() {
    _layerCache = {
      for (final l in widget.layers)
        l.id: splitNotes(l.events, l.lengthInBeats).notes,
    };
  }

  /// The notes of the layer [id] of the clip.
  List<ClipNote> _layerNotes(String id) => _layerCache[id] ?? const [];

  // ── Geometry ──────────────────────────────────────────────────────────────

  double get _chordHeight => widget.chords.isEmpty ? 0 : _kChordHeight;
  double get _gridTop => _chordHeight;
  double get _gridBottom => _size.height - _kVelocityHeight;
  double get _gridHeight => math.max(0, _gridBottom - _gridTop);
  double get _gridWidth => math.max(0, _size.width - kPianoRollKeysWidth);

  double _xOf(double beat) => kPianoRollKeysWidth + beat * _beatWidth - _scrollX;
  double _yOf(int pitch) => _gridTop + (_kTopPitch - pitch) * _rowHeight - _scrollY;
  double _beatAt(double x) => (x - kPianoRollKeysWidth + _scrollX) / _beatWidth;
  int _pitchAt(double y) =>
      (_kTopPitch - ((y - _gridTop + _scrollY) / _rowHeight).floor())
          .clamp(0, _kTopPitch);

  bool _inNotes(Offset p) =>
      p.dx >= kPianoRollKeysWidth && p.dy >= _gridTop && p.dy < _gridBottom;
  bool _inVelocity(Offset p) =>
      p.dx >= kPianoRollKeysWidth && p.dy >= _gridBottom;

  /// [beat] snapped down to the grid line before it.
  double _snapDown(double beat) =>
      (beat / widget.grid + 1e-9).floorToDouble() * widget.grid;

  /// [beat] snapped to the nearest grid line.
  double _snapNear(double beat) =>
      (beat / widget.grid).roundToDouble() * widget.grid;

  /// Keeps the view inside the clip and the keyboard.
  void _clampScroll() {
    final maxX = math.max(0.0, widget.length * _beatWidth - _gridWidth);
    final maxY = math.max(0.0, 128 * _rowHeight - _gridHeight);
    _scrollX = _scrollX.clamp(0.0, maxX);
    _scrollY = _scrollY.clamp(0.0, maxY);
  }

  /// On the first layout: the whole clip across when it fits at a usable
  /// zoom, and the notes (or middle C) in the middle, up and down.
  void _fitView(Size size) {
    _size = size;
    _fitted = true;
    final fit = _gridWidth / math.max(1.0, widget.length);
    _beatWidth = fit.clamp(24.0, 160.0);
    _rowHeight = size.height < 420 ? 14 : 16;
    final all = [for (final l in widget.layers) ..._layerNotesOf(l)];
    final middle = all.isEmpty
        ? 60
        : (all.map((n) => n.pitch).reduce(math.min) +
                all.map((n) => n.pitch).reduce(math.max)) ~/
            2;
    _scrollY = (_kTopPitch - middle) * _rowHeight - _gridHeight / 2;
    _clampScroll();
  }

  List<ClipNote> _layerNotesOf(LoopTrack l) => _layerNotes(l.id);

  /// The note of the edited layer under [p], if any, and whether [p] is on
  /// its right end.
  ///
  /// With [touch], the end is wider to grab, inside and past the note, for
  /// a fingertip that hides what it presses. [pastEnd] lets a press just
  /// after the note grab its end (drags); a tap there adds a note instead.
  (int, bool)? _hitNote(Offset p, {bool touch = false, bool pastEnd = true}) {
    final pitch = _pitchAt(p.dy);
    final inside = touch ? _kResizeGripTouch : _kResizeGripMouse;
    final outside = !pastEnd ? 0.0 : (touch ? _kResizeOutsideTouch : _kResizeOutsideMouse);
    for (var i = _notes.length - 1; i >= 0; i--) {
      final n = _notes[i];
      if (n.pitch != pitch) continue;
      final left = _xOf(n.start);
      final right = left + math.max(6.0, _xOf(n.end) - left);
      if (p.dx < left || p.dx > right + outside) continue;
      // A short note keeps at least half of itself for moving.
      final grip = math.min(inside, (right - left) / 2);
      return (i, p.dx >= right - grip);
    }
    return null;
  }

  /// Where the handle of the selected note is drawn, past its right end,
  /// a little taller than its row; null with no selection.
  Rect? get _handleRect {
    final i = _selected;
    if (i == null || i >= _notes.length) return null;
    final n = _notes[i];
    final right = _xOf(n.start) + math.max(4.0, n.length * _beatWidth - 1);
    final top = _yOf(n.pitch);
    return Rect.fromLTWH(right + 1, top - 4, _kHandleWidth, _rowHeight + 8);
  }

  /// Whether [p] grabs the selected note's handle. A finger reaches it from
  /// [_kHandleReachTouch] around, past the neighbouring rows: the handle is
  /// what a phone user aims at to change a note's length.
  bool _onHandle(Offset p, {required bool touch}) {
    final rect = _handleRect;
    if (rect == null) return false;
    final reach = touch ? _kHandleReachTouch : 3.0;
    return rect.inflate(reach).contains(p);
  }

  /// Whether a pointer of [kind] is a finger or a pen rather than a mouse.
  static bool _isTouch(PointerDeviceKind? kind) =>
      kind != PointerDeviceKind.mouse && kind != PointerDeviceKind.trackpad;

  /// The layer of another note under [p], to switch to it.
  String? _hitOtherLayer(Offset p) {
    final pitch = _pitchAt(p.dy);
    final beat = _beatAt(p.dx);
    for (final layer in widget.layers) {
      if (layer.id == widget.targetLayerId || layer.muted) continue;
      for (final n in _layerNotesOf(layer)) {
        if (n.pitch == pitch && beat >= n.start && beat <= n.end) return layer.id;
      }
    }
    return null;
  }

  /// The edited note whose velocity bar is nearest [x] in the lane.
  int? _hitVelocity(double x) {
    int? best;
    var bestDistance = 12.0;
    for (var i = 0; i < _notes.length; i++) {
      final d = (x - (_xOf(_notes[i].start) + 3)).abs();
      if (d < bestDistance) {
        best = i;
        bestDistance = d;
      }
    }
    return best;
  }

  // ── Edits ─────────────────────────────────────────────────────────────────

  /// Hands the edited layer's notes to the engine.
  void _commit() => widget.onCommit(widget.targetLayerId, List.of(_notes));

  /// A note at [p]: on the grid line before it, on its key, as long as the
  /// last note drawn (one grid step to begin with), cut at the clip's end.
  void _addNoteAt(Offset p) {
    final start = _snapDown(_beatAt(p.dx));
    if (start < 0 || start >= widget.length) return;
    final want = _drawLength ?? widget.grid;
    final length = math.min(want, widget.length - start);
    final note = ClipNote(
      start: start,
      length: length,
      pitch: _pitchAt(p.dy),
      velocity: _drawVelocity,
    );
    setState(() {
      _notes = [..._notes, note];
      _selected = _notes.length - 1;
    });
    widget.onAudition(note.pitch, note.velocity);
    _commit();
  }

  /// Erases the selected note.
  void deleteSelected() {
    final i = _selected;
    if (i == null) return;
    setState(() {
      _notes = [..._notes]..removeAt(i);
      _selected = null;
    });
    _commit();
  }

  /// [note] with some of its values changed.
  ClipNote _with(ClipNote note, {double? start, double? length, int? pitch, int? velocity}) =>
      ClipNote(
        start: start ?? note.start,
        length: length ?? note.length,
        pitch: pitch ?? note.pitch,
        velocity: velocity ?? note.velocity,
        channel: note.channel,
        offVelocity: note.offVelocity,
      );

  /// Replaces the selected note with [note] while a drag goes on.
  void _replaceSelected(ClipNote note) {
    final i = _selected;
    if (i == null) return;
    setState(() {
      _notes = [..._notes]..[i] = note;
      _dragChanged = true;
    });
  }

  // ── Gestures ──────────────────────────────────────────────────────────────

  /// Shows the resize cursor while the mouse is over a note's end.
  void _onHover(PointerHoverEvent e) {
    final p = e.localPosition;
    final onEnd = _inNotes(p) &&
        (_onHandle(p, touch: false) || (_hitNote(p)?.$2 ?? false));
    final cursor = onEnd ? SystemMouseCursors.resizeLeftRight : MouseCursor.defer;
    if (cursor != _cursor) setState(() => _cursor = cursor);
  }

  void _onTapUp(TapUpDetails d) {
    _focus.requestFocus();
    final p = d.localPosition;
    if (!_inNotes(p)) return;
    final hit = _hitNote(p, pastEnd: false);
    if (hit != null) {
      _tapNote(hit.$1);
      return;
    }
    _lastTapped = null;
    final other = _hitOtherLayer(p);
    if (other != null) {
      widget.onPickLayer(other);
      return;
    }
    _addNoteAt(p);
  }

  /// A tap on the note at [index]: selects it and plays it, or erases it
  /// when it is the second tap on that same note in a row.
  ///
  /// The double tap is told apart here rather than by a double-tap
  /// recogniser, which would hold every single tap back until it is sure no
  /// second one follows: adding notes would lag. Only a note that was there
  /// before the first tap counts, so tapping twice on an empty spot adds a
  /// note and keeps it.
  void _tapNote(int index) {
    final n = _notes[index];
    final again = identical(n, _lastTapped) &&
        _sinceLastTap.elapsed <= kDoubleTapTimeout;
    if (again) {
      _lastTapped = null;
      HapticFeedback.mediumImpact();
      setState(() => _selected = index);
      deleteSelected();
      return;
    }
    _lastTapped = n;
    _sinceLastTap
      ..reset()
      ..start();
    setState(() => _selected = index);
    widget.onAudition(n.pitch, n.velocity);
  }

  void _onScaleStart(ScaleStartDetails d) {
    final p = d.pointerCount == 1 ? (_downAt ?? d.localFocalPoint) : d.localFocalPoint;
    _dragStart = p;
    _dragScrollX = _scrollX;
    _dragScrollY = _scrollY;
    _dragBeatWidth = _beatWidth;
    _dragChanged = false;
    _dragNote = null;
    if (d.pointerCount > 1) {
      _drag = _Drag.zoom;
      return;
    }
    if (_inVelocity(p)) {
      final i = _hitVelocity(p.dx);
      _startNoteDrag(i, i == null ? _Drag.scroll : _Drag.velocity);
      return;
    }
    final touch = _isTouch(d.kind);
    if (_inNotes(p) && _onHandle(p, touch: touch)) {
      _startNoteDrag(_selected, _Drag.resize);
      return;
    }
    final hit = _inNotes(p) ? _hitNote(p, touch: touch) : null;
    if (hit == null) {
      _drag = _Drag.scroll;
      return;
    }
    _startNoteDrag(hit.$1, hit.$2 ? _Drag.resize : _Drag.move);
  }

  /// Starts dragging the note at [index] (none: scrolls instead).
  void _startNoteDrag(int? index, _Drag kind) {
    if (index == null) {
      _drag = _Drag.scroll;
      return;
    }
    _drag = kind;
    _dragNote = _notes[index];
    setState(() => _selected = index);
  }

  void _onScaleUpdate(ScaleUpdateDetails d) {
    final delta = d.localFocalPoint - _dragStart;
    switch (_drag) {
      case _Drag.none:
        break;
      case _Drag.scroll:
        _movedByUser();
        setState(() {
          _scrollX = _dragScrollX - delta.dx;
          _scrollY = _dragScrollY - delta.dy;
          _clampScroll();
        });
      case _Drag.zoom:
        _movedByUser();
        _zoomAround(_dragStart.dx, _dragBeatWidth * d.horizontalScale, from: _dragScrollX);
      case _Drag.move:
        _dragMove(delta);
      case _Drag.resize:
        _dragResize(delta);
      case _Drag.velocity:
        final n = _dragNote!;
        final v = (n.velocity - delta.dy / (_kVelocityHeight - 8) * 127)
            .round()
            .clamp(1, 127);
        if (v != _notes[_selected!].velocity) _replaceSelected(_with(n, velocity: v));
    }
  }

  /// Moves the dragged note by [delta], on the grid and on whole keys, and
  /// keeps it inside the clip.
  void _dragMove(Offset delta) {
    final n = _dragNote!;
    final double start = _snapNear(n.start + delta.dx / _beatWidth)
        .clamp(0.0, math.max(0.0, widget.length - n.length));
    final pitch = (n.pitch - (delta.dy / _rowHeight).round()).clamp(0, _kTopPitch);
    final now = _notes[_selected!];
    if (now.start == start && now.pitch == pitch) return;
    if (now.pitch != pitch) widget.onAudition(pitch, n.velocity);
    _replaceSelected(_with(n, start: start, pitch: pitch));
  }

  /// Moves the dragged note's end by [delta], on the grid: at least one
  /// grid step long, and never past the clip's end.
  void _dragResize(Offset delta) {
    final n = _dragNote!;
    final end = _snapNear(n.end + delta.dx / _beatWidth)
        .clamp(n.start + widget.grid, widget.length);
    final length = math.max(widget.grid, end - n.start);
    if ((_notes[_selected!].length - length).abs() < 1e-9) return;
    _replaceSelected(_with(n, length: length));
  }

  void _onScaleEnd(ScaleEndDetails d) {
    final kind = _drag;
    _drag = _Drag.none;
    if (!_dragChanged) return;
    final i = _selected;
    if (i != null) {
      if (kind == _Drag.resize) _drawLength = _notes[i].length;
      if (kind == _Drag.velocity) _drawVelocity = _notes[i].velocity;
    }
    _commit();
  }

  /// Zooms time to [beatWidth] keeping the beat under [x] where it is.
  void _zoomAround(double x, double beatWidth, {double? from}) {
    final scroll = from ?? _scrollX;
    final oldWidth = from == null ? _beatWidth : _dragBeatWidth;
    final beat = (x - kPianoRollKeysWidth + scroll) / oldWidth;
    setState(() {
      _beatWidth = beatWidth.clamp(8.0, 400.0);
      _scrollX = beat * _beatWidth - (x - kPianoRollKeysWidth);
      _clampScroll();
    });
  }

  /// The mouse wheel: up and down, sideways with Shift, zoom with Ctrl.
  void _onPointerSignal(PointerSignalEvent e) {
    if (e is! PointerScrollEvent) return;
    final keys = HardwareKeyboard.instance;
    _movedByUser();
    if (keys.isControlPressed || keys.isMetaPressed) {
      final factor = e.scrollDelta.dy > 0 ? 1 / 1.15 : 1.15;
      _zoomAround(e.localPosition.dx, _beatWidth * factor);
      return;
    }
    setState(() {
      if (keys.isShiftPressed) {
        _scrollX += e.scrollDelta.dy;
      } else {
        _scrollX += e.scrollDelta.dx;
        _scrollY += e.scrollDelta.dy;
      }
      _clampScroll();
    });
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    if (e.logicalKey == LogicalKeyboardKey.delete ||
        e.logicalKey == LogicalKeyboardKey.backspace) {
      deleteSelected();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    return Focus(
      focusNode: _focus,
      onKeyEvent: _onKey,
      child: LayoutBuilder(
        builder: (context, box) {
          final size = box.biggest;
          if (!_fitted) {
            _fitView(size);
          } else if (size != _size) {
            _size = size;
            _clampScroll();
          }
          return Listener(
            onPointerSignal: _onPointerSignal,
            onPointerHover: _onHover,
            onPointerDown: (e) => _downAt = e.localPosition,
            child: MouseRegion(
              cursor: _cursor,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: _onTapUp,
                onScaleStart: _onScaleStart,
                onScaleUpdate: _onScaleUpdate,
                onScaleEnd: _onScaleEnd,
                child: CustomPaint(
                  size: size,
                  painter: _RollPainter(state: this, repaint: _phase),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

// ── Painting ──────────────────────────────────────────────────────────────────

/// Paints the whole surface from [state]: lanes, grid, ghosts, notes,
/// playhead, keyboard, chords and velocities.
class _RollPainter extends CustomPainter {
  final PianoRollCanvasState state;
  final ValueNotifier<double?> repaint;

  _RollPainter({required this.state, required this.repaint})
      : super(repaint: repaint);

  PianoRollCanvas get w => state.widget;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = _kBg);
    final grid = Rect.fromLTRB(
      kPianoRollKeysWidth,
      state._gridTop,
      size.width,
      state._gridBottom,
    );
    canvas.save();
    canvas.clipRect(grid);
    _paintLanes(canvas, grid);
    _paintTimeLines(canvas, grid.top, grid.bottom);
    _paintGhosts(canvas);
    _paintLayers(canvas);
    _paintOutside(canvas, grid);
    _paintPlayhead(canvas, grid.top, grid.bottom);
    canvas.restore();
    _paintKeys(canvas, size);
    _paintChords(canvas, size);
    _paintVelocities(canvas, size);
  }

  /// One lane per key, darker for the black keys.
  void _paintLanes(Canvas canvas, Rect grid) {
    final first = state._pitchAt(grid.bottom - 1);
    final last = state._pitchAt(grid.top);
    final line = Paint()..color = _kLaneLine;
    for (var p = first; p <= last; p++) {
      final y = state._yOf(p);
      canvas.drawRect(
        Rect.fromLTWH(grid.left, y, grid.width, state._rowHeight),
        Paint()..color = _isBlack(p) ? _kLaneBlack : _kLaneWhite,
      );
      canvas.drawLine(
        Offset(grid.left, y + state._rowHeight),
        Offset(grid.right, y + state._rowHeight),
        line,
      );
    }
  }

  /// Grid steps, beats and bars across, each line stronger than the last.
  void _paintTimeLines(Canvas canvas, double top, double bottom) {
    final step = w.grid;
    if (step * state._beatWidth < 4) return; // too dense to read
    final count = (w.length / step).ceil();
    for (var i = 0; i <= count; i++) {
      final beat = i * step;
      final x = state._xOf(beat);
      if (x < kPianoRollKeysWidth - 1 || x > state._size.width + 1) continue;
      final onBar = _isMultiple(beat, w.barBeats);
      final onBeat = _isMultiple(beat, 1);
      final color = onBar ? _kBarLine : (onBeat ? _kBeatLine : _kStepLine);
      canvas.drawLine(Offset(x, top), Offset(x, bottom), Paint()..color = color);
    }
  }

  bool _isMultiple(double beat, double unit) {
    final r = beat / unit;
    return (r - r.roundToDouble()).abs() < 1e-6;
  }

  /// The other tracks' notes in the same part, as faint outlines.
  void _paintGhosts(Canvas canvas) {
    final stroke = Paint()
      ..color = _kGhost.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke;
    for (final n in w.ghosts) {
      canvas.drawRRect(_noteRect(n).deflate(2), stroke);
    }
  }

  /// Every layer's notes in its colour: the edited layer's notes bright
  /// and outlined, the others dimmer, a muted layer's hatched.
  void _paintLayers(Canvas canvas) {
    for (final (index, layer) in w.layers.indexed) {
      final color = layerColor(index);
      final edited = layer.id == w.targetLayerId;
      final notes = edited ? state._notes : state._layerNotesOf(layer);
      for (final (i, n) in notes.indexed) {
        _paintNote(canvas, n, color,
            edited: edited, muted: layer.muted, selected: edited && i == state._selected);
      }
    }
    _paintHandle(canvas);
  }

  /// The handle past the selected note's end: a white tab with two grip
  /// lines, the thing to drag to make the note longer or shorter.
  void _paintHandle(Canvas canvas) {
    final rect = state._handleRect;
    if (rect == null) return;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(3)),
      Paint()..color = Colors.white,
    );
    final grip = Paint()
      ..color = const Color(0xFF0B0B10)
      ..strokeWidth = 1;
    for (final dx in const [-1.5, 1.5]) {
      final x = rect.center.dx + dx;
      canvas.drawLine(Offset(x, rect.top + 5), Offset(x, rect.bottom - 5), grip);
    }
  }

  void _paintNote(
    Canvas canvas,
    ClipNote n,
    Color color, {
    required bool edited,
    required bool muted,
    required bool selected,
  }) {
    final rect = _noteRect(n);
    if (muted) {
      canvas.drawRRect(
        rect,
        Paint()
          ..color = color.withValues(alpha: 0.6)
          ..style = PaintingStyle.stroke,
      );
      return;
    }
    // A softer note is drawn a little more transparent.
    final alpha = (edited ? 0.55 : 0.3) + n.velocity / 127 * (edited ? 0.45 : 0.25);
    canvas.drawRRect(rect, Paint()..color = color.withValues(alpha: alpha));
    if (!edited && !selected) return;
    canvas.drawRRect(
      rect,
      Paint()
        ..color = selected ? Colors.white : const Color(0xFF0B0B10)
        ..style = PaintingStyle.stroke
        ..strokeWidth = selected ? 2 : 1,
    );
  }

  RRect _noteRect(ClipNote n) {
    final left = state._xOf(n.start);
    final width = math.max(4.0, n.length * state._beatWidth - 1);
    return RRect.fromRectAndRadius(
      Rect.fromLTWH(left + 0.5, state._yOf(n.pitch) + 1, width, state._rowHeight - 2),
      const Radius.circular(3),
    );
  }

  /// Darkens what lies past the clip's end.
  void _paintOutside(Canvas canvas, Rect grid) {
    final end = state._xOf(w.length);
    if (end >= grid.right) return;
    canvas.drawRect(
      Rect.fromLTRB(math.max(end, grid.left), grid.top, grid.right, grid.bottom),
      Paint()..color = _kOutside,
    );
  }

  void _paintPlayhead(Canvas canvas, double top, double bottom) {
    final p = repaint.value;
    if (p == null) return;
    final x = state._xOf(p * w.length);
    canvas.drawLine(
      Offset(x, top),
      Offset(x, bottom),
      Paint()
        ..color = Colors.white
        ..strokeWidth = 2,
    );
  }

  /// The keyboard down the left, its Cs named (C4 is middle C).
  void _paintKeys(Canvas canvas, Size size) {
    final top = state._gridTop, bottom = state._gridBottom;
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(0, top, kPianoRollKeysWidth, bottom));
    canvas.drawRect(
      Rect.fromLTRB(0, top, kPianoRollKeysWidth, bottom),
      Paint()..color = _kKeyBlack,
    );
    final first = state._pitchAt(bottom - 1);
    final last = state._pitchAt(top);
    for (var p = first; p <= last; p++) {
      final y = state._yOf(p);
      final black = _isBlack(p);
      final rect = Rect.fromLTWH(0, y, black ? kPianoRollKeysWidth * 0.62 : kPianoRollKeysWidth, state._rowHeight - 1);
      canvas.drawRect(rect, Paint()..color = black ? const Color(0xFF26262E) : _kKeyWhite);
      if (p % 12 == 0) _paintLabel(canvas, 'C${p ~/ 12 - 1}', rect, const Color(0xFF16161E));
    }
    canvas.restore();
  }

  void _paintLabel(Canvas canvas, String text, Rect rect, Color color) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(color: color, fontSize: 9, fontWeight: FontWeight.w600),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(rect.right - tp.width - 4, rect.center.dy - tp.height / 2));
  }

  /// The song's chords over the clip, in a band above the notes.
  void _paintChords(Canvas canvas, Size size) {
    if (w.chords.isEmpty) return;
    final band = Rect.fromLTRB(kPianoRollKeysWidth, 0, size.width, _kChordHeight);
    canvas.save();
    canvas.clipRect(band);
    canvas.drawRect(band, Paint()..color = const Color(0xFF16161E));
    for (final c in w.chords) {
      final left = state._xOf(c.start);
      canvas.drawLine(Offset(left, 0), Offset(left, _kChordHeight), Paint()..color = _kBeatLine);
      final tp = TextPainter(
        text: TextSpan(
          text: c.symbol,
          style: const TextStyle(color: _kChordText, fontSize: 12, fontWeight: FontWeight.w700),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: math.max(0.0, (c.end - c.start) * state._beatWidth - 8));
      tp.paint(canvas, Offset(left + 6, (_kChordHeight - tp.height) / 2));
    }
    canvas.restore();
  }

  /// Each note's velocity as a bar in the lane below, in its layer's colour.
  void _paintVelocities(Canvas canvas, Size size) {
    final lane = Rect.fromLTRB(kPianoRollKeysWidth, state._gridBottom, size.width, size.height);
    canvas.drawRect(lane, Paint()..color = const Color(0xFF16161E));
    canvas.drawLine(lane.topLeft, lane.topRight, Paint()..color = _kBeatLine);
    canvas.save();
    canvas.clipRect(lane);
    for (final (index, layer) in w.layers.indexed) {
      final edited = layer.id == w.targetLayerId;
      final notes = edited ? state._notes : state._layerNotesOf(layer);
      final color = layerColor(index).withValues(alpha: edited && !layer.muted ? 1 : 0.35);
      for (final (i, n) in notes.indexed) {
        final h = n.velocity / 127 * (_kVelocityHeight - 8);
        final x = state._xOf(n.start);
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            Rect.fromLTWH(x + 1, lane.bottom - 4 - h, 5, h),
            topLeft: const Radius.circular(2),
            topRight: const Radius.circular(2),
          ),
          Paint()..color = edited && i == state._selected ? Colors.white : color,
        );
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_RollPainter old) => true;
}
