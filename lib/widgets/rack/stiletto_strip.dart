import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/autotune_pitch.dart';

/// The Stiletto's playing surface, drawn after the pocket stylus synths of
/// the late 1960s: a black chassis, a chrome grille holding the octave and
/// span controls, a rail with the stylus resting on it, then a silver frame
/// around a two-row metal keyboard.
///
/// The keyboard is polished metal: it mirrors a blurred room (dark zones for
/// the player and the furniture, warm and white ones for a lamp and a
/// window) that slides with [tilt], so the reflection moves when the phone
/// is tilted. Each plate lies a little differently, so neighbours never
/// shine alike.
///
/// The widget only draws and reports the finger: [onBoardDown],
/// [onBoardMove] and [onBoardUp] hand back where it is on the keyboard and
/// which note lies under it (see [StilettoBoardGeometry.noteAt]); the slot
/// UI plays the notes.
class StilettoStrip extends StatefulWidget {
  const StilettoStrip({
    super.key,
    required this.width,
    required this.baseNote,
    required this.keyCount,
    required this.activeNote,
    this.heldNotes = const {},
    required this.penPosition,
    required this.tilt,
    required this.compact,
    required this.solfege,
    required this.span,
    required this.canOctaveDown,
    required this.canOctaveUp,
    required this.onOctave,
    required this.onSpan,
    required this.onBoardDown,
    required this.onBoardMove,
    required this.onBoardUp,
    this.arpTag,
    this.vibratoOn = false,
    this.onVibratoToggle,
  });

  /// The strip's width. Given rather than measured: the panel's wide cards
  /// size themselves by their content's intrinsic height, which a
  /// LayoutBuilder cannot report.
  final double width;

  /// MIDI note of the leftmost key, always a C.
  final int baseNote;

  /// How many chromatic keys the keyboard shows: each octave and the top
  /// C, so 13, 25 or 37.
  final int keyCount;

  /// The sounding note, or -1 when silent: its plate turns orange.
  final int activeNote;

  /// Every key a finger holds down, [activeNote] included: their plates
  /// turn orange too, so a chord held for the arpeggio shows whole.
  final Set<int> heldNotes;

  /// Where the stylus touches the keyboard, in the keyboard's coordinates,
  /// or null when it rests on its rail.
  final Offset? penPosition;

  /// How the device leans, each axis 0 to 1 (0.5 at rest): [Offset.dx]
  /// left to right, [Offset.dy] toward and away from the player. Slides the
  /// reflections both ways.
  final ValueListenable<Offset> tilt;

  /// A phone: smaller chassis and labels, the controls spread across the
  /// grille, sharp names hidden at two octaves.
  final bool compact;

  /// Whether note names read Do Ré Mi rather than C D E.
  final bool solfege;

  /// The span shown, in octaves: 1, 2 or 3.
  final int span;

  /// Whether the octave can still go down or up.
  final bool canOctaveDown;
  final bool canOctaveUp;

  /// Shifts the keyboard by [delta] octaves (-1 or +1).
  final ValueChanged<int> onOctave;

  /// Picks a span of 1, 2 or 3 octaves.
  final ValueChanged<int> onSpan;

  /// A finger lands, moves, or lifts on the keyboard. Each finger has its
  /// own [pointer] id, so several can hold keys at once (a chord for the
  /// "Held notes" arpeggio). Down and move give the position and the note
  /// under it.
  final void Function(int pointer, Offset position, int note) onBoardDown;
  final void Function(int pointer, Offset position, int note) onBoardMove;
  final ValueChanged<int> onBoardUp;

  /// "Arpeggio Major" while the arpeggio runs, shown on a wide grille.
  final String? arpTag;

  /// The VIBRATO slide switch, beside the keyboard on a wide screen: its
  /// position, and what flipping it does. Without [onVibratoToggle] there is
  /// no switch.
  final bool vibratoOn;
  final VoidCallback? onVibratoToggle;

  @override
  State<StilettoStrip> createState() => _StilettoStripState();
}

class _StilettoStripState extends State<StilettoStrip> {
  /// The blurred room the plates mirror, rendered once per keyboard size.
  final _ReflectionCache _reflection = _ReflectionCache();

  @override
  void dispose() {
    _reflection.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final compact = widget.compact;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _chassis(l10n),
        SizedBox(height: compact ? 6 : 8),
        Text(
          l10n.stilettoHint,
          style: TextStyle(
            color: const Color(0xFF8E8EA2),
            fontSize: compact ? 12 : 13,
          ),
        ),
      ],
    );
  }

  /// The black plastic body holding the grille, the rail and the frame.
  Widget _chassis(AppLocalizations l10n) {
    final compact = widget.compact;
    return Container(
      padding: EdgeInsets.all(compact ? 6 : 10),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF262626), Color(0xFF111111)],
        ),
        border: Border.all(color: Colors.black),
        borderRadius: BorderRadius.circular(compact ? 10 : 12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _grille(l10n),
          SizedBox(height: compact ? 6 : 8),
          _rail(l10n),
          SizedBox(height: compact ? 6 : 8),
          _frame(l10n),
        ],
      ),
    );
  }

  // ── Grille ────────────────────────────────────────────────────────────────

  /// The chrome speaker grille, with a black plate of controls on it.
  Widget _grille(AppLocalizations l10n) {
    final compact = widget.compact;
    return CustomPaint(
      painter: _GrillePainter(tilt: widget.tilt),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: compact ? 40 : 58),
        child: Padding(
          padding: EdgeInsets.all(compact ? 4 : 6),
          child: Align(
            alignment: Alignment.centerRight,
            widthFactor: 1,
            heightFactor: 1,
            child: _plate(l10n),
          ),
        ),
      ),
    );
  }

  /// Octave steps and range, the span, the arpeggio tag and the note.
  Widget _plate(AppLocalizations l10n) {
    final compact = widget.compact;
    final top = widget.baseNote + widget.keyCount - 1;
    final range = '${_name(widget.baseNote)} – ${_name(top)}';
    final playing = widget.activeNote >= 0;
    final children = <Widget>[
      _step(Icons.remove, l10n.stilettoOctaveDown, widget.canOctaveDown, -1),
      SizedBox(
        width: compact ? 58 : 80,
        child: Text(
          range,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: const Color(0xFFECECEC),
            fontSize: compact ? 12 : 14,
            fontWeight: FontWeight.w600,
            fontFeatures: const [ui.FontFeature.tabularFigures()],
          ),
        ),
      ),
      _step(Icons.add, l10n.stilettoOctaveUp, widget.canOctaveUp, 1),
      SizedBox(width: compact ? 4 : 8),
      _spanChoice(l10n),
      if (!compact && widget.arpTag != null) ...[
        const SizedBox(width: 8),
        _arpTag(widget.arpTag!),
      ],
      // A phone shows the note on the rail, keeping the plate small
      // enough for the grille to show around it.
      if (!compact) ...[
        const SizedBox(width: 8),
        _noteReadout(playing),
      ],
    ];
    return Container(
      padding: compact
          ? const EdgeInsets.symmetric(horizontal: 4, vertical: 2)
          : const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF151515),
        border: Border.all(color: const Color(0xFF3C3C3C)),
        borderRadius: BorderRadius.circular(4),
        boxShadow: const [
          BoxShadow(color: Color(0xCC000000), blurRadius: 3, offset: Offset(0, 1)),
        ],
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: children),
    );
  }

  /// The sounding note's name, orange, or a dash when silent.
  Widget _noteReadout(bool playing) {
    final compact = widget.compact;
    return SizedBox(
      width: compact ? 40 : 46,
      child: Text(
        playing ? _name(widget.activeNote) : '—',
        textAlign: TextAlign.right,
        style: TextStyle(
          color: playing ? const Color(0xFFFFAD42) : const Color(0xFF6A6A6A),
          fontSize: compact ? 13 : 17,
          fontWeight: FontWeight.w700,
          fontFeatures: const [ui.FontFeature.tabularFigures()],
        ),
      ),
    );
  }

  /// An octave −/+ step button.
  Widget _step(IconData icon, String tooltip, bool enabled, int delta) {
    final compact = widget.compact;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        enabled: enabled,
        child: GestureDetector(
          onTap: enabled ? () => widget.onOctave(delta) : null,
          child: Container(
            width: compact ? 28 : 38,
            height: compact ? 26 : 32,
            decoration: BoxDecoration(
              color: const Color(0xFF151515),
              border: Border.all(color: const Color(0xFF3A3A3A)),
              borderRadius: BorderRadius.circular(7),
            ),
            child: Icon(
              icon,
              size: compact ? 14 : 16,
              color: enabled ? const Color(0xFFE2E2EA) : const Color(0xFF5A5A5A),
            ),
          ),
        ),
      ),
    );
  }

  /// The "1 | 2 | 3 oct" span selector, styled for the black plate.
  Widget _spanChoice(AppLocalizations l10n) {
    final compact = widget.compact;
    Widget option(int octaves) {
      final selected = widget.span == octaves;
      return Semantics(
        button: true,
        selected: selected,
        label: '${l10n.stilettoSpan} ${l10n.octaveCountShort(octaves)}',
        child: GestureDetector(
          onTap: selected ? null : () => widget.onSpan(octaves),
          child: Container(
            height: compact ? 26 : 30,
            padding: EdgeInsets.symmetric(horizontal: compact ? 5 : 10),
            alignment: Alignment.center,
            color: selected ? Colors.orange : const Color(0xFF151515),
            child: Text(
              l10n.octaveCountShort(octaves),
              style: TextStyle(
                color: selected
                    ? const Color(0xFF1C1204)
                    : const Color(0xFFA9A9BA),
                fontSize: compact ? 11 : 12,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        border: Border.all(color: const Color(0xFF3A3A3A)),
        borderRadius: BorderRadius.circular(7),
      ),
      clipBehavior: Clip.antiAlias,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [option(1), option(2), option(3)],
      ),
    );
  }

  /// The orange "Arpeggio Major" tag.
  Widget _arpTag(String text) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
          color: const Color(0xFFFF9500),
          borderRadius: BorderRadius.circular(5),
        ),
        child: Text(
          text,
          style: const TextStyle(
            color: Color(0xFF1C1204),
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      );

  // ── Rail ──────────────────────────────────────────────────────────────────

  /// The groove where the stylus rests while nobody plays.
  Widget _rail(AppLocalizations l10n) {
    final compact = widget.compact;
    final length = compact ? 120.0 : 190.0;
    return Container(
      height: compact ? 22 : 28,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: const Color(0xFF0C0C0C),
        border: Border.all(color: const Color(0xFF2A2A2A)),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        children: [
          Text(
            l10n.stilettoRail,
            style: TextStyle(
              color: const Color(0xFF8A8A8A),
              fontSize: compact ? 9 : 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.9,
            ),
          ),
          const SizedBox(width: 6),
          // In someone's hand while a key sounds: only its ghost stays.
          Opacity(
            opacity: widget.activeNote >= 0 ? 0.15 : 1,
            child: CustomPaint(
              size: Size(length, 16),
              painter: _StylusPainter(length: length),
            ),
          ),
          if (compact) ...[const Spacer(), _noteReadout(widget.activeNote >= 0)],
        ],
      ),
    );
  }

  // ── Frame and keyboard ────────────────────────────────────────────────────

  /// The silver frame: note names above and below the keyboard, and the
  /// VIBRATO switch on its left on a wide screen.
  Widget _frame(AppLocalizations l10n) {
    final compact = widget.compact;
    final labelHeight = compact ? 12.0 : 15.0;
    final boardHeight = compact ? (widget.keyCount <= 13 ? 104.0 : 96.0) : 118.0;
    final geometry = StilettoBoardGeometry(
      size: Size(_boardWidth, boardHeight),
      baseNote: widget.baseNote,
      keyCount: widget.keyCount,
    );
    return Container(
      padding: EdgeInsets.all(compact ? 6 : 12),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFE4E5E8), Color(0xFFC5C7CC)],
        ),
        border: Border.all(color: const Color(0xFF8F9196)),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        children: [
          if (widget.onVibratoToggle != null) ...[
            _vibratoSwitch(l10n),
            const SizedBox(width: 12),
          ],
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _labels(geometry, labelHeight, top: true),
              const SizedBox(height: 2),
              _board(geometry),
              const SizedBox(height: 2),
              _labels(geometry, labelHeight, top: false),
            ],
          ),
        ],
      ),
    );
  }

  /// The keyboard's width: the strip's, less the chassis and frame around
  /// it and the VIBRATO switch beside it.
  double get _boardWidth {
    final chassis = 2 * ((widget.compact ? 6 : 10) + 1);
    final frame = 2 * ((widget.compact ? 6 : 12) + 1);
    final vibratoSwitch = widget.onVibratoToggle == null ? 0 : 64 + 12;
    final w = widget.width - chassis - frame - vibratoSwitch;
    return w < 1 ? 1 : w.toDouble();
  }

  /// The note names printed on the frame: sharps above, naturals below.
  Widget _labels(StilettoBoardGeometry g, double height, {required bool top}) {
    // Names only where the plates leave room for them: the sharps' need a
    // wide plate (a phone shows them at one octave only); on very narrow
    // plates (three octaves on a phone) only the Cs keep theirs.
    final showSharps = g.naturalWidth >= 28;
    final onlyCs = g.naturalWidth < 14;
    final List<StilettoKey> keys;
    if (top) {
      keys = showSharps ? g.sharps : const [];
    } else {
      keys = [for (final k in g.naturals) if (!onlyCs || k.note % 12 == 0) k];
    }
    return SizedBox(
      width: g.size.width,
      height: height,
      child: CustomPaint(
        painter: _LabelsPainter(
          keys: keys,
          solfege: widget.solfege,
          fontSize: widget.compact ? 9 : 11,
        ),
      ),
    );
  }

  /// The metal keyboard and the finger on it.
  Widget _board(StilettoBoardGeometry g) {
    return SizedBox(
      // Found by tests that play the keyboard.
      key: const ValueKey('stilettoBoard'),
      width: g.size.width,
      height: g.size.height,
      // Raw pointer events catch both taps and slides without entering the
      // gesture arena; the empty vertical drag keeps the rack from
      // scrolling while a finger slides up or down for vibrato.
      child: GestureDetector(
        onVerticalDragUpdate: (_) {},
        child: Listener(
          onPointerDown: (e) => widget.onBoardDown(
            e.pointer,
            e.localPosition,
            g.noteAt(e.localPosition),
          ),
          onPointerMove: (e) => widget.onBoardMove(
            e.pointer,
            e.localPosition,
            g.noteAt(e.localPosition),
          ),
          onPointerUp: (e) => widget.onBoardUp(e.pointer),
          onPointerCancel: (e) => widget.onBoardUp(e.pointer),
          child: RepaintBoundary(
            child: CustomPaint(
              painter: _BoardPainter(
                geometry: g,
                activeNote: widget.activeNote,
                heldNotes: widget.heldNotes,
                penPosition: widget.penPosition,
                tilt: widget.tilt,
                reflection: _reflection,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The VIBRATO slide switch: down is on.
  Widget _vibratoSwitch(AppLocalizations l10n) {
    final on = widget.vibratoOn;
    return Semantics(
      button: true,
      toggled: on,
      label: l10n.stilettoVibratoSwitch,
      child: GestureDetector(
        onTap: widget.onVibratoToggle,
        child: Container(
          width: 64,
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            border: Border.all(color: const Color(0xFF1D1D1D), width: 2),
            borderRadius: BorderRadius.circular(3),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                l10n.stilettoVibratoSwitch,
                style: const TextStyle(
                  color: Color(0xFF1D1D1D),
                  fontSize: 9,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.6,
                ),
              ),
              const SizedBox(height: 4),
              Container(
                width: 22,
                height: 46,
                decoration: BoxDecoration(
                  color: const Color(0xFF1D1D1D),
                  borderRadius: BorderRadius.circular(3),
                ),
                child: AnimatedAlign(
                  duration: const Duration(milliseconds: 120),
                  alignment: on ? Alignment.bottomCenter : Alignment.topCenter,
                  child: Container(
                    width: 18,
                    height: 22,
                    margin: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(2),
                      gradient: const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Color(0xFF3A3A3A), Color(0xFF0E0E0E)],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The name of [note] in the player's notation, with its octave.
  String _name(int note) => autotuneNoteName(note, solfege: widget.solfege);
}

// ─── Keyboard geometry ──────────────────────────────────────────────────────

/// One plate of the keyboard: its note and outline.
class StilettoKey {
  const StilettoKey(this.note, this.left, this.right, this.path);

  /// The MIDI note it plays.
  final int note;

  /// Its horizontal extent, where its name is centred.
  final double left;
  final double right;

  /// Its outline, in the keyboard's coordinates.
  final Path path;
}

/// Where each plate lies on a keyboard of [size], from [baseNote] up for
/// [keyCount] chromatic notes.
///
/// As on the real instrument, the naturals run full height across the
/// bottom and the sharps are tabs over the top half, each astride the line
/// between the two naturals around it, with chamfered lower corners.
class StilettoBoardGeometry {
  StilettoBoardGeometry({
    required this.size,
    required int baseNote,
    required int keyCount,
  }) {
    final notes = [for (var i = 0; i < keyCount; i++) baseNote + i];
    final naturalNotes = [for (final n in notes) if (!_isSharp(n)) n];
    naturalWidth = size.width / naturalNotes.length;
    sharpHeight = size.height * 0.5;
    final w = naturalWidth;
    final h = size.height;
    final chamfer = math.min(8.0, w * 0.22);
    for (final n in notes.where(_isSharp)) {
      // The sharp sits on the line after the natural just below it.
      final centre = (naturalNotes.indexOf(n - 1) + 1) * w;
      final l = centre - w / 2;
      final r = centre + w / 2;
      final path = Path()
        ..moveTo(l, -2)
        ..lineTo(r, -2)
        ..lineTo(r, sharpHeight - chamfer)
        ..lineTo(r - chamfer, sharpHeight)
        ..lineTo(l + chamfer, sharpHeight)
        ..lineTo(l, sharpHeight - chamfer)
        ..close();
      sharps.add(StilettoKey(n, l, r, path));
    }
    // A natural is its full-height strip less the tabs over it, so its
    // outline follows the sharps' edges instead of running under them.
    var tabs = Path();
    for (final k in sharps) {
      tabs = Path.combine(PathOperation.union, tabs, k.path);
    }
    for (var i = 0; i < naturalNotes.length; i++) {
      final l = i * w;
      final strip = Path()..addRect(Rect.fromLTWH(l, 0, w, h));
      naturals.add(StilettoKey(
        naturalNotes[i],
        l,
        l + w,
        sharps.isEmpty
            ? strip
            : Path.combine(PathOperation.difference, strip, tabs),
      ));
    }
  }

  /// The keyboard's size, in logical pixels.
  final Size size;

  /// The full-height plates, left to right.
  final List<StilettoKey> naturals = [];

  /// The tabs over the top half, left to right.
  final List<StilettoKey> sharps = [];

  /// The width of one natural plate (and of one sharp tab).
  late final double naturalWidth;

  /// How far down the sharp tabs reach.
  late final double sharpHeight;

  /// Whether MIDI [note] is a sharp (a black key on a piano).
  static bool _isSharp(int note) => const {1, 3, 6, 8, 10}.contains(note % 12);

  /// The note under [p]: a sharp in the top half when a tab lies there,
  /// otherwise the natural below. Positions off the keyboard snap to the
  /// nearest plate, so a slide past either end holds the last note.
  int noteAt(Offset p) {
    if (p.dy < sharpHeight) {
      for (final k in sharps) {
        if (p.dx >= k.left && p.dx < k.right) return k.note;
      }
    }
    final i = (p.dx / naturalWidth).floor().clamp(0, naturals.length - 1);
    return naturals[i].note;
  }
}

// ─── Painters ───────────────────────────────────────────────────────────────

/// Deterministic noise in [0, 1) for plate [n] and channel [k], so each
/// plate keeps the same lean and tint from frame to frame.
double _plateNoise(int n, int k) {
  final x = math.sin(n * 12.9898 + k * 78.233) * 43758.5453;
  return x - x.floorToDouble();
}

/// The room the metal mirrors, as soft zones: x and y centres and radii in
/// keyboard widths and heights, colour and opacity. Dark ones are the
/// player and the furniture; warm ones a lamp and wood; white ones a
/// window. Laid out wider and taller than the keyboard so it can slide with
/// the tilt both ways. Kept soft: the shadows are greys rather than
/// near-black and every zone is partly see-through, so the metal never
/// turns into a high-contrast photo.
const List<(double, double, double, double, int, double)> _kRoom = [
  (-0.35, 0.5, 0.22, 0.9, 0xFF4A463F, 0.5),
  (-0.1, 0.15, 0.1, 0.6, 0xFFF4E2B8, 0.55),
  (0.08, 0.85, 0.16, 0.7, 0xFF524C43, 0.45),
  (0.27, 0.35, 0.12, 0.7, 0xFFE8C27A, 0.55),
  (0.38, 0.65, 0.05, 0.9, 0xFFFFFAF0, 0.65),
  (0.55, 0.1, 0.17, 0.7, 0xFF4E4942, 0.45),
  (0.7, 0.45, 0.1, 0.55, 0xFFF0D9A6, 0.5),
  (0.78, 1.0, 0.12, 0.5, 0xFF5A544A, 0.4),
  (0.95, 0.4, 0.06, 0.9, 0xFFFFFFFF, 0.6),
  (1.1, 0.75, 0.16, 0.8, 0xFF4A463F, 0.45),
  (1.3, 0.2, 0.12, 0.7, 0xFFE2BB73, 0.5),
  (1.5, 0.6, 0.2, 0.9, 0xFF4A463F, 0.5),
  (0.2, -0.35, 0.25, 0.5, 0xFFF6EBD2, 0.5),
  (0.9, 1.35, 0.3, 0.5, 0xFF4E4942, 0.45),
];

/// The room's image spans this far left and up of the keyboard, and this
/// many keyboard widths and heights, in keyboard units: enough to cover
/// any tilt and any plate's own offset.
const double _kRoomLeft = -0.6;
const double _kRoomTop = -0.9;
const double _kRoomWidth = 2.35;
const double _kRoomHeight = 2.8;

/// The room is blurred heavily, so half resolution is plenty and keeps the
/// image cheap to draw 25 times a frame.
const double _kRoomScale = 0.5;

/// Holds the blurred room as an image, rendered once per keyboard size:
/// blurring a dozen ellipses for every plate on every tilt step would cost
/// far more than copying one image.
class _ReflectionCache {
  ui.Image? _image;
  Size? _size;

  /// The room for a keyboard of [size], rendering it on first use.
  ui.Image imageFor(Size size) {
    final cached = _image;
    if (cached != null && _size == size) return cached;
    cached?.dispose();
    final image = _render(size);
    _image = image;
    _size = size;
    return image;
  }

  /// Paints the blurred room into an image covering the room's extent.
  static ui.Image _render(Size size) {
    final w = size.width;
    final h = size.height;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.scale(_kRoomScale);
    // Move the origin so the room's left and top edges land at 0.
    canvas.translate(-_kRoomLeft * w, -_kRoomTop * h);
    final blur = MaskFilter.blur(BlurStyle.normal, h * 0.16);
    for (final z in _kRoom) {
      final paint = Paint()
        ..color = Color(z.$5).withValues(alpha: z.$6)
        ..maskFilter = blur;
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(z.$1 * w, z.$2 * h),
          width: 2 * z.$3 * w,
          height: 2 * z.$4 * h,
        ),
        paint,
      );
    }
    final picture = recorder.endRecording();
    final image = picture.toImageSync(
      math.max(1, (_kRoomWidth * w * _kRoomScale).ceil()),
      math.max(1, (_kRoomHeight * h * _kRoomScale).ceil()),
    );
    picture.dispose();
    return image;
  }

  /// Frees the image.
  void dispose() {
    _image?.dispose();
    _image = null;
  }
}

/// Paints the metal keyboard: each plate mirrors the room slid by the tilt
/// plus a small offset of its own and a slight tint, under a fine
/// crosshatch grain; the sounding plate glows orange; the stylus leans on
/// it while a finger plays.
class _BoardPainter extends CustomPainter {
  _BoardPainter({
    required this.geometry,
    required this.activeNote,
    required this.heldNotes,
    required this.penPosition,
    required this.tilt,
    required this.reflection,
  }) : super(repaint: tilt);

  final StilettoBoardGeometry geometry;
  final int activeNote;

  /// Every key a finger holds, lit like [activeNote].
  final Set<int> heldNotes;
  final Offset? penPosition;
  final ValueListenable<Offset> tilt;
  final _ReflectionCache reflection;

  /// Bare metal, slightly darker toward the bottom; the reflections light it.
  static const _metal = [Color(0xFF9C978B), Color(0xFF857F73), Color(0xFF6F6A60)];

  /// A pressed plate.
  static const _pressed = [Color(0xFFFFCF86), Color(0xFFD98A1C)];

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0) return;
    final plate = _platePath(w, h);
    final room = reflection.imageFor(size);
    final t = tilt.value;
    // The whole room slides as the device leans: sideways with a left or
    // right lean, up and down as it tips toward or away from the player.
    final shift = Offset((0.5 - t.dx) * w * 0.9, (0.5 - t.dy) * h * 1.4);

    canvas.save();
    canvas.clipPath(plate);
    canvas.drawRect(Offset.zero & size, _gradientPaint(_metal, h));
    for (final key in geometry.naturals) {
      _paintPlate(canvas, key, size, room, shift);
    }
    // The tabs stand a little proud of the naturals: a soft shadow under
    // each separates it from the plates around it.
    final tabShadow = Paint()
      ..color = const Color(0x59000000)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5);
    for (final key in geometry.sharps) {
      canvas.drawPath(key.path.shift(const Offset(0, 1.5)), tabShadow);
    }
    for (final key in geometry.sharps) {
      _paintPlate(canvas, key, size, room, shift);
    }
    _paintGrain(canvas, size);
    // The engraved line around every plate, darker on the tabs.
    final outline = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.1
      ..color = const Color(0xFF33322D);
    for (final key in geometry.naturals) {
      canvas.drawPath(key.path, outline);
    }
    final tabOutline = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = const Color(0xFF26251F);
    for (final key in geometry.sharps) {
      canvas.drawPath(key.path, tabOutline);
    }
    canvas.restore();

    canvas.drawPath(
      plate,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xFF2A2A26),
    );
    final pen = penPosition;
    if (pen != null && activeNote >= 0) _paintPen(canvas, pen);
  }

  /// The keyboard's outline: a plate with its top-left and right corners
  /// cut, as on the instrument.
  static Path _platePath(double w, double h) => Path()
    ..moveTo(14, 0)
    ..lineTo(w - 10, 0)
    ..lineTo(w, 10)
    ..lineTo(w, h - 10)
    ..lineTo(w - 10, h)
    ..lineTo(0, h)
    ..lineTo(0, 14)
    ..close();

  /// A vertical gradient of [colors] down [height].
  static Paint _gradientPaint(List<Color> colors, double height) => Paint()
    ..shader = ui.Gradient.linear(
      Offset.zero,
      Offset(0, height),
      colors,
      colors.length == 3 ? const [0, 0.5, 1] : null,
    );

  /// One plate: its base, the room it mirrors, and its tint.
  void _paintPlate(
    Canvas canvas,
    StilettoKey key,
    Size size,
    ui.Image room,
    Offset shift,
  ) {
    final w = size.width;
    final h = size.height;
    final pressed = key.note == activeNote || heldNotes.contains(key.note);
    // No two plates lie quite flat alike: each mirrors the room a little
    // offset, and is a little darker or lighter.
    final own = Offset(
      (_plateNoise(key.note, 1) - 0.5) * w * 0.06,
      (_plateNoise(key.note, 2) - 0.5) * h * 0.3,
    );
    final dark = _plateNoise(key.note, 3) < 0.5;
    final tintAlpha = _plateNoise(key.note, 4) * (dark ? 0.1 : 0.08);

    canvas.save();
    canvas.clipPath(key.path);
    canvas.drawRect(
      Offset.zero & size,
      _gradientPaint(pressed ? _pressed : _metal, h),
    );
    final origin = Offset(_kRoomLeft * w, _kRoomTop * h) + shift + own;
    canvas.drawImageRect(
      room,
      Rect.fromLTWH(0, 0, room.width.toDouble(), room.height.toDouble()),
      origin & Size(_kRoomWidth * w, _kRoomHeight * h),
      Paint()
        ..filterQuality = FilterQuality.low
        // A pressed plate glows orange: the room fades on it.
        ..color = Color.fromRGBO(0, 0, 0, pressed ? 0.2 : 0.75),
    );
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..color = (dark ? const Color(0xFF000000) : const Color(0xFFFFF6E0))
            .withValues(alpha: tintAlpha),
    );
    canvas.restore();
  }

  /// The fine crosshatch of brushed metal, every 4 pixels.
  static void _paintGrain(Canvas canvas, Size size) {
    final dark = Paint()
      ..color = const Color(0x17000000)
      ..strokeWidth = 0.6;
    final light = Paint()
      ..color = const Color(0x12FFFFFF)
      ..strokeWidth = 0.6;
    for (var x = 0.5; x < size.width; x += 4) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), dark);
    }
    for (var y = 0.5; y < size.height; y += 4) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), dark);
      canvas.drawLine(Offset(0, y + 2), Offset(size.width, y + 2), light);
    }
  }

  /// The stylus, its tip on [pen], leaning up and to the right with its
  /// shadow on the metal.
  static void _paintPen(Canvas canvas, Offset pen) {
    canvas.save();
    canvas.translate(pen.dx, pen.dy);
    canvas.rotate(-28 * math.pi / 180);
    canvas.translate(0, -8);
    // The shadow first, offset down and right and blurred.
    canvas.save();
    canvas.translate(2, 4);
    _StylusPainter.paintShape(
      canvas,
      150,
      shadow: Paint()
        ..color = const Color(0x80000000)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    canvas.restore();
    _StylusPainter.paintShape(canvas, 150);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BoardPainter old) =>
      old.geometry.size != geometry.size ||
      old.geometry.naturals.first.note != geometry.naturals.first.note ||
      old.geometry.naturals.length != geometry.naturals.length ||
      old.activeNote != activeNote ||
      !setEquals(old.heldNotes, heldNotes) ||
      old.penPosition != penPosition ||
      old.tilt != tilt;
}

/// Paints the stylus: a black plastic body with a sheen, and a brass tip
/// pointing left.
class _StylusPainter extends CustomPainter {
  const _StylusPainter({required this.length});

  /// From the tip to the end of the body.
  final double length;

  @override
  void paint(Canvas canvas, Size size) => paintShape(canvas, length);

  /// Draws the stylus [length] long and 16 high from the origin. With
  /// [shadow], draws its silhouette in that paint instead.
  static void paintShape(Canvas canvas, double length, {Paint? shadow}) {
    final tip = Path()
      ..moveTo(0, 8)
      ..lineTo(17, 3)
      ..lineTo(17, 13)
      ..close();
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(17, 2, length - 18, 12),
      const Radius.circular(6),
    );
    if (shadow != null) {
      canvas.drawPath(tip, shadow);
      canvas.drawRRect(body, shadow);
      return;
    }
    canvas.drawPath(
      tip,
      Paint()
        ..shader = ui.Gradient.linear(
          const Offset(0, 3),
          const Offset(0, 13),
          const [Color(0xFFF6E3A1), Color(0xFFB8892E), Color(0xFF6E4F14)],
          const [0, 0.5, 1],
        ),
    );
    canvas.drawRRect(body, Paint()..color = const Color(0xFF141414));
    canvas.drawRRect(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = const Color(0xFF3A3A3A),
    );
    // The light catching the top of the plastic.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(24, 4, length - 40, 2),
        const Radius.circular(1),
      ),
      Paint()..color = const Color(0x33FFFFFF),
    );
  }

  @override
  bool shouldRepaint(_StylusPainter old) => old.length != length;
}

/// Paints the chrome grille: fine horizontal slats with brighter ribs every
/// 32 pixels, washed by warm and dark reflections that slide with [tilt].
class _GrillePainter extends CustomPainter {
  _GrillePainter({required this.tilt}) : super(repaint: tilt);

  final ValueListenable<Offset> tilt;

  /// One slat, top to bottom: a bright edge, chrome, its shadow, the gap.
  static const _slat = [
    (1.0, Color(0xFFFAFAFA)),
    (2.0, Color(0xFFC8C8C8)),
    (1.0, Color(0xFF6A6A6A)),
    (4.0, Color(0xFF0B0B0B)),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final box = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(4));
    canvas.save();
    canvas.clipRRect(box);
    // The slats, 8 pixels apart.
    for (var y = 0.0; y < size.height; y += 8) {
      var top = y;
      for (final (height, color) in _slat) {
        canvas.drawRect(
          Rect.fromLTWH(0, top, size.width, height),
          Paint()..color = color,
        );
        top += height;
      }
    }
    // The ribs.
    final rib = Paint()..color = const Color(0xE6D2D2D2);
    for (var x = 26.0; x < size.width; x += 32) {
      canvas.drawRect(Rect.fromLTWH(x, 0, 3, size.height), rib);
    }
    // The room's tint, sliding with the lean.
    final t = tilt.value.dx;
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(size.width, size.height * 0.18),
          const [
            Color(0x7328221A),
            Color(0x47E6BE78),
            Color(0x00FFFFFF),
            Color(0x6614120F),
          ],
          [0.1 + 0.4 * t, 0.3 + 0.4 * t, 0.45 + 0.4 * t, 0.7 + 0.3 * t],
        ),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GrillePainter old) => old.tilt != tilt;
}

/// Paints the note names printed on the frame, centred on their plates: a
/// C carries its octave number in bold, the others only their letter.
class _LabelsPainter extends CustomPainter {
  _LabelsPainter({
    required this.keys,
    required this.solfege,
    required this.fontSize,
  });

  final List<StilettoKey> keys;
  final bool solfege;
  final double fontSize;

  @override
  void paint(Canvas canvas, Size size) {
    for (final key in keys) {
      final isC = key.note % 12 == 0;
      final full = autotuneNoteName(key.note, solfege: solfege);
      final text = isC ? full : full.replaceAll(RegExp(r'-?\d+$'), '');
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            color: const Color(0xFF2B2B2B),
            fontSize: fontSize,
            fontWeight: isC ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final centre = (key.left + key.right) / 2;
      painter.paint(
        canvas,
        Offset(centre - painter.width / 2, (size.height - painter.height) / 2),
      );
      painter.dispose();
    }
  }

  @override
  bool shouldRepaint(_LabelsPainter old) =>
      old.solfege != solfege ||
      old.fontSize != fontSize ||
      old.keys.length != keys.length ||
      (keys.isNotEmpty && old.keys.first.note != keys.first.note) ||
      (keys.isNotEmpty && old.keys.first.right != keys.first.right);
}
