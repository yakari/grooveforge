import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';
import 'package:grooveforge/services/audio_engine.dart';

bool _isBlack(int note) {
  final n = note % 12;
  return n == 1 || n == 3 || n == 6 || n == 8 || n == 10;
}

String _noteName(int note) {
  const names = ['C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B'];
  return '${names[note % 12]}${(note ~/ 12) - 1}';
}

/// A fully interactive, responsive, multi-touch 88-key virtual piano.
///
/// Rendering uses a [CustomPainter] so active-note repaints are a single canvas
/// pass instead of rebuilding 100+ widgets, keeping glissando and UI smooth.
///
/// - Maps screen touches to MIDI notes accurately (black keys overlay white keys).
/// - Supports expressive gestures: Y-axis (Vibrato/Pitchbend) and X-axis (Glissando).
/// - Adapts to Jam Mode by snapping "wrong" keys to allowed [validPitchClasses].
/// - Shows a Xen slot's microtonal detuning per key via [centsOffsets].
/// - Auto-scrolls to ensure externally played notes remain visible.
/// - Remembers its scroll position per [scrollMemoryKey], so a keyboard
///   scrolled out of the rack and back keeps its place.
class VirtualPiano extends StatefulWidget {
  final Set<int> activeNotes;

  /// Called when a key goes down, with the MIDI note and a velocity (1-127)
  /// read from where the finger landed: near the front edge of the key is
  /// loud, near the back is soft, as on a real key that is struck harder the
  /// further down the finger travels. The caller decides whether to use it
  /// (see [AudioEngine.pianoVelocity]).
  final void Function(int note, int velocity)? onNotePressed;
  final void Function(int note)? onNoteReleased;
  final GestureAction verticalAction;
  final GestureAction horizontalAction;
  final int keysToShow;
  final void Function(int value)? onPitchBend;
  final void Function(int cc, int value)? onControlChange;
  final void Function(bool interacting)? onInteractingChanged;
  final Set<int>? validPitchClasses;
  final int? rootPitchClass;
  final bool showJamModeBorders;
  final bool highlightWrongNotes;

  /// Cent deviation of each retuned pitch class, from a Xen slot's tuning
  /// table. Empty when nothing on this channel is microtonally retuned.
  ///
  /// Drawn as a tinted band and a signed number at the top of each affected
  /// key. Without it a maqam looks exactly like the major scale it borrows its
  /// keys from — the quarter-tones are audible but invisible, which is the
  /// hardest kind of state to reason about while playing.
  final Map<int, double> centsOffsets;

  /// Softest velocity a touch can produce, at the back edge of a key. Not 1:
  /// a note that quiet is inaudible on most soundfonts and reads as a bug.
  static const int minTouchVelocity = 40;

  /// Dead space, in logical pixels, between the keys and the scroll bar.
  ///
  /// A finger playing the bottom edge of a key must not land on the scroll
  /// bar and shift the keyboard. Taken out of the widget's total height.
  final double scrollbarGap;

  /// Identifies this keyboard for scroll-position memory, usually the rack
  /// slot id. Null disables the memory and centres on middle C every time.
  ///
  /// The rack is a lazy list: scrolling a slot off screen disposes its
  /// piano, and the next one built would otherwise start from middle C again.
  final String? scrollMemoryKey;

  /// Horizontal scroll offset of each keyboard, keyed by [scrollMemoryKey].
  ///
  /// Kept in memory only: a position is a playing convenience, not project
  /// content, and saving it would mark the project dirty on every scroll.
  static final Map<String, double> _savedOffsets = {};

  const VirtualPiano({
    super.key,
    required this.activeNotes,
    this.onNotePressed,
    this.onNoteReleased,
    this.verticalAction = GestureAction.vibrato,
    this.horizontalAction = GestureAction.glissando,
    this.keysToShow = 22,
    this.onPitchBend,
    this.onControlChange,
    this.onInteractingChanged,
    this.validPitchClasses,
    this.rootPitchClass,
    this.showJamModeBorders = true,
    this.highlightWrongNotes = true,
    this.centsOffsets = const {},
    this.scrollbarGap = 16.0,
    this.scrollMemoryKey,
  });

  @override
  State<VirtualPiano> createState() => _VirtualPianoState();
}

class _VirtualPianoState extends State<VirtualPiano> {
  /// pointer id → physical note sent to audio engine
  final Map<int, int> _pointerNote = {};
  /// pointer id → visual note highlighted on screen (may differ from physical during glissando)
  final Map<int, int> _pointerVisual = {};
  /// pointer id → touch origin for expressive gesture delta calculation
  final Map<int, Offset> _pointerAnchor = {};

  final ScrollController _scrollCtrl = ScrollController();

  // Cached layout values updated each build — used for auto-scroll outside build().
  double _wkw = 0;
  List<int> _wKeys = const [];
  List<int> _bKeys = const [];

  static const int _minNote = 21; // A0
  static const int _maxNote = 108; // C8

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(_rememberOffset);
    WidgetsBinding.instance.addPostFrameCallback((_) => _restoreOffset());
  }

  /// Records the current scroll offset under [VirtualPiano.scrollMemoryKey].
  void _rememberOffset() {
    final key = widget.scrollMemoryKey;
    if (key == null || !_scrollCtrl.hasClients) return;
    VirtualPiano._savedOffsets[key] = _scrollCtrl.offset;
  }

  /// Puts the keyboard back where it was last left, or centres it on middle
  /// C the first time this keyboard is shown.
  void _restoreOffset() {
    if (!mounted || !_scrollCtrl.hasClients) return;
    final saved = VirtualPiano._savedOffsets[widget.scrollMemoryKey];
    if (saved == null) {
      _scrollToNote(60, center: true);
      return;
    }
    // The key count may have changed since: clamp to the new extent.
    final max = _scrollCtrl.position.maxScrollExtent;
    _scrollCtrl.jumpTo(saved.clamp(0.0, max));
  }

  @override
  void didUpdateWidget(covariant VirtualPiano old) {
    super.didUpdateWidget(old);
    if (widget.activeNotes.isNotEmpty && old.activeNotes != widget.activeNotes) {
      // Only scroll when new notes are added (ignore releases — no need to
      // reposition on note-off).
      final added = widget.activeNotes.difference(old.activeNotes);
      if (added.isEmpty) return;

      // Only follow notes that the user is physically pressing on this widget.
      // Autonomous MIDI FX events — arp steps cycling through octaves, timer-
      // driven chord voices — must NOT steal the viewport.  Scrolling away from
      // the user's hand makes the keyboard unplayable when a wide-range arp is
      // active.  Harmonizer / ChordExpand notes are fine: the root note the user
      // pressed is always among the added set, so it will be found here and used
      // as the scroll target instead of any generated upper voices.
      final userNotes = Set<int>.from(_pointerNote.values);
      final matching = added.where(userNotes.contains);
      if (matching.isNotEmpty) _scrollToNote(matching.first);
    }
  }

  @override
  void dispose() {
    _scrollCtrl.removeListener(_rememberOffset);
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToNote(int note, {bool center = false}) {
    if (!_scrollCtrl.hasClients || _wkw == 0) return;
    final bkw = _wkw * 0.6;
    final noteX = _noteVisualX(note, _wKeys, _bKeys, _wkw, bkw);
    final vp = _scrollCtrl.position.viewportDimension;
    final cur = _scrollCtrl.offset;
    final max = _scrollCtrl.position.maxScrollExtent;
    if (center) {
      _scrollCtrl.jumpTo((noteX - vp / 2 + _wkw / 2).clamp(0.0, max));
    } else if (noteX < cur) {
      _scrollCtrl.animateTo(
        (noteX - vp * 0.2).clamp(0.0, max),
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    } else if (noteX > cur + vp - _wkw) {
      _scrollCtrl.animateTo(
        (noteX - vp * 0.8).clamp(0.0, max),
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
    }
  }

  double _noteVisualX(int note, List<int> wk, List<int> bk, double wkw, double bkw) =>
      _isBlack(note)
          ? (wk.indexOf(note - 1) * wkw) + (wkw - bkw / 2)
          : wk.indexOf(note) * wkw;

  /// Velocity for a touch at [pos] on [note], from [minTouchVelocity] at the
  /// back of the key to 127 at its front edge.
  ///
  /// A black key is shorter than a white one (65% of [h]), so its own length
  /// is the scale: the front edge of a black key is as loud as the front
  /// edge of a white key.
  int _velocityAt(Offset pos, int note, double h) {
    final keyLength = _isBlack(note) ? h * 0.65 : h;
    final depth = (pos.dy / keyLength).clamp(0.0, 1.0);
    return (VirtualPiano.minTouchVelocity +
            depth * (127 - VirtualPiano.minTouchVelocity)).round();
  }

  /// Accurate hit-test: black keys are checked first (they sit on top visually)
  /// in the upper 65% of key height; below that only white keys are hit.
  int? _hitTest(Offset pos, double h, double wkw, double bkw, List<int> wk, List<int> bk) {
    if (pos.dy < h * 0.65) {
      for (final b in bk) {
        final wi = wk.indexOf(b - 1);
        if (wi == -1) continue;
        final bx = wi * wkw + (wkw - bkw / 2);
        if (pos.dx >= bx && pos.dx <= bx + bkw) return b;
      }
    }
    final wi = (pos.dx / wkw).floor();
    return (wi >= 0 && wi < wk.length) ? wk[wi] : null;
  }

  /// Jam Mode snapping: returns the nearest valid pitch class note to [note].
  int _validTarget(int note) {
    if (widget.validPitchClasses == null) return note;
    if (widget.validPitchClasses!.contains(note % 12)) return note;
    int best = 999, bestKey = note;
    for (int d = 1; d <= 12; d++) {
      for (final k in [note - d, note + d]) {
        if (widget.validPitchClasses!.contains(k % 12) && d < best) {
          best = d;
          bestKey = k;
        }
      }
      if (best < 999) break;
    }
    return bestKey;
  }

  void _onDown(PointerEvent e, double h, double wkw, double bkw, List<int> wk, List<int> bk) {
    final note = _hitTest(e.localPosition, h, wkw, bkw, wk, bk);
    if (note == null) return;
    // Snap the logical note to the active scale so individual taps behave the
    // same as glissando — invalid keys are redirected to the nearest valid
    // pitch class. _validTarget returns note unchanged when no scale is set.
    final snapped = _validTarget(note);
    final wasEmpty = _pointerNote.isEmpty;
    _pointerNote[e.pointer] = snapped;  // logical note used for release
    _pointerVisual[e.pointer] = note;   // visual highlight stays on pressed key
    _pointerAnchor[e.pointer] = e.localPosition;
    widget.onNotePressed?.call(snapped, _velocityAt(e.localPosition, note, h));
    if (wasEmpty) widget.onInteractingChanged?.call(true);
    setState(() {});
  }

  void _onMove(PointerEvent e, double h, double wkw, double bkw, List<int> wk, List<int> bk) {
    final note = _hitTest(e.localPosition, h, wkw, bkw, wk, bk);
    final curActive = _pointerNote[e.pointer];
    final curVisual = _pointerVisual[e.pointer];

    if (note != curVisual && widget.horizontalAction == GestureAction.glissando) {
      note != null ? _pointerVisual[e.pointer] = note : _pointerVisual.remove(e.pointer);
      final logNew = note != null ? _validTarget(note) : null;
      final logCur = curActive != null ? _validTarget(curActive) : null;
      if (logNew != logCur) {
        if (curActive != null) widget.onNoteReleased?.call(curActive);
        if (note != null) {
          // Use the snapped note for both storage and the callback so that
          // routes bypassing the engine (e.g. VP→VST3 via cable) also receive
          // the scale-corrected pitch. _validTarget is called again here
          // (rather than reusing logNew) to get a non-nullable int directly.
          // The visual key (_pointerVisual) stays at the raw position so the
          // highlight follows the finger.
          final snapped = _validTarget(note);
          _pointerNote[e.pointer] = snapped;
          _pointerAnchor[e.pointer] = e.localPosition;
          widget.onNotePressed
              ?.call(snapped, _velocityAt(e.localPosition, note, h));
        } else {
          _pointerNote.remove(e.pointer);
          _pointerAnchor.remove(e.pointer);
        }
      }
      setState(() {});
      return;
    }

    // Expressive gestures (pitchbend / vibrato) when not glissando-ing
    if (curActive != null) {
      final a = _pointerAnchor[e.pointer];
      if (a != null) {
        _applyGesture(widget.verticalAction, e.localPosition.dy - a.dy, vert: true);
        _applyGesture(widget.horizontalAction, e.localPosition.dx - a.dx, vert: false);
      }
    }
  }

  void _applyGesture(GestureAction action, double delta, {required bool vert}) {
    if (action == GestureAction.none || action == GestureAction.glissando) return;
    if (action == GestureAction.pitchBend && widget.onPitchBend != null) {
      final pb = (delta / (vert ? -100.0 : 100.0)).clamp(-1.0, 1.0);
      widget.onPitchBend!(8192 + (pb * 8191).toInt());
    } else if (action == GestureAction.vibrato && widget.onControlChange != null) {
      widget.onControlChange!(1, ((delta.abs() / 40.0).clamp(0.0, 1.0) * 127).toInt());
    }
  }

  void _onUp(PointerEvent e) {
    final note = _pointerNote.remove(e.pointer);
    _pointerVisual.remove(e.pointer);
    _pointerAnchor.remove(e.pointer);
    if (_pointerNote.isEmpty) widget.onInteractingChanged?.call(false);
    if (note != null) {
      widget.onNoteReleased?.call(note);
      if (widget.verticalAction == GestureAction.pitchBend ||
          widget.horizontalAction == GestureAction.pitchBend) {
        widget.onPitchBend?.call(8192);
      }
      if (widget.verticalAction == GestureAction.vibrato ||
          widget.horizontalAction == GestureAction.vibrato) {
        widget.onControlChange?.call(1, 0);
      }
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    // Resolve which notes to display (visual note may differ from active note during glissando)
    Set<int> display = widget.activeNotes.toSet();
    for (final p in _pointerNote.keys) {
      final active = _pointerNote[p]!;
      final visual = _pointerVisual[p];
      if (display.contains(active) && visual != null) {
        display.remove(active);
        display.add(visual);
      }
    }

    Set<int> snapped = {}, wrong = {};
    if (widget.validPitchClasses != null) {
      for (final n in display) {
        final t = _validTarget(n);
        snapped.add(t);
        if (t != n) wrong.add(n);
      }
    } else {
      snapped = display;
    }

    final wKeys = <int>[], bKeys = <int>[];
    for (int i = _minNote; i <= _maxNote; i++) {
      (_isBlack(i) ? bKeys : wKeys).add(i);
    }

    return LayoutBuilder(builder: (context, constraints) {
      final show = widget.keysToShow <= 0 ? 88 : widget.keysToShow;
      final maxWK = show > wKeys.length ? wKeys.length : show;
      final wkw = constraints.maxWidth / maxWK;
      final bkw = wkw * 0.6;
      final totalH = constraints.maxHeight == double.infinity ? 100.0 : constraints.maxHeight;
      // Room taken under the keys by the gap and the scroll bar.
      final sbPad = widget.scrollbarGap + _KeyboardScrollBar.height;
      final kh = totalH > sbPad ? totalH - sbPad : totalH;
      final totalW = wkw * wKeys.length;

      // Cache layout for auto-scroll calls outside build()
      _wkw = wkw;
      _wKeys = wKeys;
      _bKeys = bKeys;

      return Column(children: [
        Expanded(
          child: SingleChildScrollView(
            controller: _scrollCtrl,
            scrollDirection: Axis.horizontal,
            physics: widget.horizontalAction == GestureAction.glissando
                ? const NeverScrollableScrollPhysics()
                : const ClampingScrollPhysics(),
            child: SizedBox(
              width: totalW,
              height: kh,
              child: GestureDetector(
                onVerticalDragUpdate: (_) {},
                child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (e) => _onDown(e, kh, wkw, bkw, wKeys, bKeys),
                  onPointerMove: (e) => _onMove(e, kh, wkw, bkw, wKeys, bKeys),
                  onPointerUp: _onUp,
                  onPointerCancel: _onUp,
                  child: Stack(children: [
                    // Single CustomPaint replaces ~104 widget objects
                    RepaintBoundary(
                      child: CustomPaint(
                        size: Size(totalW, kh),
                        painter: _PianoKeysPainter(
                          whiteKeys: wKeys,
                          blackKeys: bKeys,
                          wkw: wkw,
                          bkw: bkw,
                          keyHeight: kh,
                          snappedNotes: snapped,
                          wrongNotes: wrong,
                          validPitchClasses: widget.validPitchClasses,
                          rootPitchClass: widget.rootPitchClass,
                          centsOffsets: widget.centsOffsets,
                        ),
                      ),
                    ),
                    if (widget.validPitchClasses != null && widget.showJamModeBorders)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: CustomPaint(
                            painter: ZoneBorderPainter(
                              validPitchClasses: widget.validPitchClasses!,
                              whiteKeys: wKeys,
                              blackKeys: bKeys,
                              whiteKeyWidth: wkw,
                              blackKeyWidth: bkw,
                              height: kh,
                              targetResolver: _validTarget,
                            ),
                          ),
                        ),
                      ),
                  ]),
                ),
              ),
            ),
          ),
        ),
        // Dead space: a finger slipping off the bottom of a key lands here,
        // not on the scroll bar.
        SizedBox(height: widget.scrollbarGap),
        _KeyboardScrollBar(controller: _scrollCtrl),
      ]);
    });
  }
}

/// The horizontal scroll bar under the piano keys.
///
/// Only the thumb can be dragged, and it moves the keyboard exactly as far
/// as the finger moves it: tapping the track does nothing and there is no
/// fling. Playing near the bottom of the keys used to brush the old bar,
/// whose whole track was a scrollable surface, and send the keyboard
/// jumping or coasting away mid-phrase.
class _KeyboardScrollBar extends StatefulWidget {
  /// Height of the bar, track and thumb included.
  static const double height = 32.0;

  /// Narrowest the thumb gets, so it stays easy to grab on an 88-key view.
  static const double minThumbWidth = 48.0;

  /// Extra grab margin on each side of the thumb, for imprecise fingers.
  static const double grabSlop = 8.0;

  /// The controller of the key strip this bar scrolls.
  final ScrollController controller;

  const _KeyboardScrollBar({required this.controller});

  @override
  State<_KeyboardScrollBar> createState() => _KeyboardScrollBarState();
}

class _KeyboardScrollBarState extends State<_KeyboardScrollBar> {
  /// Scroll offset when the current thumb drag started, or null when the
  /// finger did not grab the thumb (the drag is then ignored).
  double? _dragStartOffset;

  /// Finger x when the current thumb drag started.
  double _dragStartX = 0;

  @override
  void initState() {
    super.initState();
    // The key strip only knows its extent after its first layout, which
    // comes after this bar's: redraw once that is known.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  /// The scroll position, or null while the key strip is not laid out.
  ScrollPosition? get _position {
    final ctrl = widget.controller;
    if (!ctrl.hasClients) return null;
    final pos = ctrl.position;
    return pos.hasContentDimensions && pos.hasViewportDimension ? pos : null;
  }

  /// Thumb width on a track [trackWidth] wide: the visible share of the
  /// keyboard, never below [_KeyboardScrollBar.minThumbWidth].
  double _thumbWidth(ScrollPosition pos, double trackWidth) {
    final content = pos.maxScrollExtent + pos.viewportDimension;
    if (content <= 0) return trackWidth;
    final share = pos.viewportDimension / content;
    final width = trackWidth * share;
    if (width < _KeyboardScrollBar.minThumbWidth) {
      return _KeyboardScrollBar.minThumbWidth.clamp(0.0, trackWidth);
    }
    return width;
  }

  /// Left edge of the thumb for the current scroll offset.
  double _thumbLeft(ScrollPosition pos, double trackWidth) {
    final travel = trackWidth - _thumbWidth(pos, trackWidth);
    if (pos.maxScrollExtent <= 0 || travel <= 0) return 0;
    return pos.pixels / pos.maxScrollExtent * travel;
  }

  /// Starts a drag only if the finger came down on the thumb (with slop).
  void _onDragStart(DragStartDetails d, double trackWidth) {
    final pos = _position;
    if (pos == null) return;
    final left = _thumbLeft(pos, trackWidth) - _KeyboardScrollBar.grabSlop;
    final right = left +
        _thumbWidth(pos, trackWidth) +
        2 * _KeyboardScrollBar.grabSlop;
    final x = d.localPosition.dx;
    if (x < left || x > right) return; // track touched: ignore the drag
    _dragStartOffset = pos.pixels;
    _dragStartX = x;
  }

  /// Moves the keyboard so the thumb follows the finger one-to-one.
  void _onDragUpdate(DragUpdateDetails d, double trackWidth) {
    final start = _dragStartOffset;
    final pos = _position;
    if (start == null || pos == null) return;
    final travel = trackWidth - _thumbWidth(pos, trackWidth);
    if (travel <= 0) return;
    // Thumb pixels → keyboard pixels: the thumb's travel spans the whole
    // scrollable extent.
    final perPixel = pos.maxScrollExtent / travel;
    final target = start + (d.localPosition.dx - _dragStartX) * perPixel;
    widget.controller.jumpTo(target.clamp(0.0, pos.maxScrollExtent));
  }

  /// Ends the drag; no fling, the keyboard stays where the finger left it.
  void _onDragEnd() => _dragStartOffset = null;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: _KeyboardScrollBar.height,
      color: Colors.black26,
      child: LayoutBuilder(builder: (context, constraints) {
        final trackWidth = constraints.maxWidth;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          dragStartBehavior: DragStartBehavior.down,
          onHorizontalDragStart: (d) => _onDragStart(d, trackWidth),
          onHorizontalDragUpdate: (d) => _onDragUpdate(d, trackWidth),
          onHorizontalDragEnd: (_) => _onDragEnd(),
          onHorizontalDragCancel: _onDragEnd,
          child: ListenableBuilder(
            listenable: widget.controller,
            builder: (context, _) => _buildThumb(trackWidth),
          ),
        );
      }),
    );
  }

  /// Draws the thumb at its current place on the track.
  Widget _buildThumb(double trackWidth) {
    final pos = _position;
    if (pos == null) return const SizedBox.expand();
    return Stack(children: [
      Positioned(
        left: _thumbLeft(pos, trackWidth),
        top: 4,
        bottom: 4,
        width: _thumbWidth(pos, trackWidth),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: Colors.blueAccent.withValues(alpha: 0.8),
            borderRadius: BorderRadius.circular(4),
          ),
        ),
      ),
    ]);
  }
}

/// Paints all piano keys (white then black on top) onto a canvas.
///
/// Using a painter instead of a widget tree eliminates ~104 widget
/// instantiations per repaint, making rapid note changes (glissando) smooth.
class _PianoKeysPainter extends CustomPainter {
  final List<int> whiteKeys;
  final List<int> blackKeys;
  final double wkw;
  final double bkw;
  final double keyHeight;
  final Set<int> snappedNotes;
  final Set<int> wrongNotes;
  final Set<int>? validPitchClasses;
  final int? rootPitchClass;
  final Map<int, double> centsOffsets;

  const _PianoKeysPainter({
    required this.whiteKeys,
    required this.blackKeys,
    required this.wkw,
    required this.bkw,
    required this.keyHeight,
    required this.snappedNotes,
    required this.wrongNotes,
    this.validPitchClasses,
    this.rootPitchClass,
    this.centsOffsets = const {},
  });

  Color _wFill(int note) {
    final valid = validPitchClasses == null || validPitchClasses!.contains(note % 12);
    final base = valid ? Colors.white : Colors.grey.shade400;
    if (snappedNotes.contains(note)) return Color.alphaBlend(Colors.blueAccent.withValues(alpha: 0.8), base);
    if (wrongNotes.contains(note)) return Color.alphaBlend(Colors.redAccent.withValues(alpha: 0.8), base);
    return base;
  }

  Color _bFill(int note) {
    final valid = validPitchClasses == null || validPitchClasses!.contains(note % 12);
    final base = valid ? Colors.black : Colors.grey.shade600;
    if (snappedNotes.contains(note)) return Color.alphaBlend(Colors.blueAccent.withValues(alpha: 0.8), base);
    if (wrongNotes.contains(note)) return Color.alphaBlend(Colors.redAccent.withValues(alpha: 0.8), base);
    return base;
  }

  /// Teal used for every microtonal marking — the same colour as the Xen
  /// module's `tuningOut` jack and its panel accents, so one signal keeps one
  /// colour across the whole app.
  static const Color _kCentsColor = Color(0xFF00E5C0);

  /// Draws the detuning marker on one key: a tinted band and, when the key is
  /// wide enough to hold it, the signed cent value.
  ///
  /// The band carries the information on its own. The number is the detail,
  /// and it is dropped rather than clipped on narrow keys — a truncated "-5"
  /// where the truth is "-50" would be worse than no number at all.
  ///
  /// [top] is where the marker starts. Black keys are marked at their very
  /// top; white keys are marked *below* the black keys' lower edge, because
  /// the black layer is painted over the white one and would otherwise cover
  /// half of every marker — E and B would survive it, C and F would not.
  void _centsMark(
    Canvas canvas,
    int note,
    double x,
    double width,
    double top, {
    required bool onBlackKey,
  }) {
    final cents = centsOffsets[note % 12];
    // Sub-cent deviations are inaudible; drawing them would only add noise.
    if (cents == null || cents.abs() < 1.0) return;

    final band = Paint()
      ..style = PaintingStyle.fill
      ..color = _kCentsColor.withValues(alpha: onBlackKey ? 0.9 : 0.8);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(x + 1.5, top, width - 3, 3),
        const Radius.circular(1.5),
      ),
      band,
    );

    if (width < 17) return;
    final rounded = cents.round();
    final tp = TextPainter(
      text: TextSpan(
        text: rounded > 0 ? '+$rounded' : '$rounded',
        style: TextStyle(
          // Dark teal on a white key, bright teal on a black one — the band
          // is the same colour on both, only the text has to invert.
          color: onBlackKey ? _kCentsColor : const Color(0xFF006B5C),
          fontSize: 8,
          fontWeight: FontWeight.w900,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    if (tp.width > width - 3) return;
    tp.paint(canvas, Offset(x + width / 2 - tp.width / 2, top + 5));
  }

  void _label(Canvas canvas, String text, Color color, double fontSize, double cx, double bottomY) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(color: color, fontSize: fontSize, fontWeight: FontWeight.bold),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, Offset(cx - tp.width / 2, bottomY - tp.height - 4));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final fill = Paint()..style = PaintingStyle.fill;
    final whiteBorder = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Colors.black87;
    final blackBorder = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Colors.black;

    // White keys (base layer)
    for (int i = 0; i < whiteKeys.length; i++) {
      final note = whiteKeys[i];
      final x = i * wkw;
      fill.color = _wFill(note);
      final rr = RRect.fromRectAndCorners(
        Rect.fromLTWH(x + 0.5, 0.5, wkw - 1, keyHeight - 1),
        bottomLeft: const Radius.circular(4),
        bottomRight: const Radius.circular(4),
      );
      canvas.drawRRect(rr, fill);
      canvas.drawRRect(rr, whiteBorder);
      _centsMark(canvas, note, x, wkw, keyHeight * 0.65 + 6,
          onBlackKey: false);
      final isActive = snappedNotes.contains(note);
      final isRoot = rootPitchClass != null && note % 12 == rootPitchClass;
      if (isActive || isRoot) {
        _label(canvas, _noteName(note),
            isActive ? Colors.indigo.shade900 : Colors.blueAccent,
            isActive ? 10 : 9,
            x + wkw / 2, keyHeight);
      }
    }

    // Black keys (top layer)
    for (final note in blackKeys) {
      final wi = whiteKeys.indexOf(note - 1);
      if (wi == -1) continue;
      final x = wi * wkw + (wkw - bkw / 2);
      final bh = keyHeight * 0.65;
      fill.color = _bFill(note);
      final rr = RRect.fromRectAndCorners(
        Rect.fromLTWH(x + 0.5, 0.5, bkw - 1, bh - 1),
        bottomLeft: const Radius.circular(3),
        bottomRight: const Radius.circular(3),
      );
      canvas.drawRRect(rr, fill);
      canvas.drawRRect(rr, blackBorder);
      _centsMark(canvas, note, x, bkw, 4, onBlackKey: true);
      final isActive = snappedNotes.contains(note);
      final isRoot = rootPitchClass != null && note % 12 == rootPitchClass;
      if (isActive || isRoot) {
        _label(canvas, _noteName(note),
            isActive ? Colors.white : Colors.blueAccent,
            8,
            x + bkw / 2, bh);
      }
    }
  }

  @override
  bool shouldRepaint(_PianoKeysPainter old) =>
      old.snappedNotes != snappedNotes ||
      old.wrongNotes != wrongNotes ||
      old.wkw != wkw ||
      old.keyHeight != keyHeight ||
      old.validPitchClasses != validPitchClasses ||
      old.rootPitchClass != rootPitchClass ||
      !mapEquals(old.centsOffsets, centsOffsets);
}

typedef TargetResolver = int Function(int note);

/// Outlines groups of physical keys that map to the same logical note in Jam Mode.
class ZoneBorderPainter extends CustomPainter {
  final Set<int> validPitchClasses;
  final List<int> whiteKeys;
  final List<int> blackKeys;
  final double whiteKeyWidth;
  final double blackKeyWidth;
  final double height;
  final TargetResolver targetResolver;

  ZoneBorderPainter({
    required this.validPitchClasses,
    required this.whiteKeys,
    required this.blackKeys,
    required this.whiteKeyWidth,
    required this.blackKeyWidth,
    required this.height,
    required this.targetResolver,
  });

  Path _blackKeyRect(int n) {
    final wi = whiteKeys.indexOf(n - 1);
    if (wi == -1) return Path();
    final x = wi * whiteKeyWidth + (whiteKeyWidth - blackKeyWidth / 2);
    return Path()..addRect(Rect.fromLTWH(x, 0, blackKeyWidth, height * 0.65));
  }

  Path _whiteKeyVisiblePath(int n) {
    final wi = whiteKeys.indexOf(n);
    if (wi == -1) return Path();
    Path p = Path()..addRect(Rect.fromLTWH(wi * whiteKeyWidth, 0, whiteKeyWidth, height));
    if (blackKeys.contains(n - 1)) {
      p = Path.combine(PathOperation.difference, p, _blackKeyRect(n - 1));
    }
    if (blackKeys.contains(n + 1)) {
      p = Path.combine(PathOperation.difference, p, _blackKeyRect(n + 1));
    }
    return p;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (validPitchClasses.isEmpty) return;

    final Map<int, List<int>> groups = {};
    for (final w in whiteKeys) {
      groups.putIfAbsent(targetResolver(w), () => []).add(w);
    }
    for (final b in blackKeys) {
      groups.putIfAbsent(targetResolver(b), () => []).add(b);
    }

    final stroke = Paint()
      ..color = Colors.indigoAccent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeJoin = StrokeJoin.round;
    final glow = Paint()
      ..color = Colors.indigoAccent.withValues(alpha: 0.6)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5.0
      ..strokeJoin = StrokeJoin.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.solid, 2.0);

    for (final entry in groups.entries) {
      Path zone = Path();
      bool first = true;
      for (final note in entry.value) {
        final part = blackKeys.contains(note) ? _blackKeyRect(note) : _whiteKeyVisiblePath(note);
        zone = first ? part : Path.combine(PathOperation.union, zone, part);
        first = false;
      }
      canvas.drawPath(zone, glow);
      canvas.drawPath(zone, stroke);
    }
  }

  @override
  bool shouldRepaint(covariant ZoneBorderPainter old) =>
      old.validPitchClasses != validPitchClasses ||
      old.whiteKeyWidth != whiteKeyWidth ||
      old.blackKeyWidth != blackKeyWidth ||
      old.height != height;
}
