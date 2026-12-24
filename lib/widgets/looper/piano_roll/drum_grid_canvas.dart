import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/loop_track.dart';
import '../../../models/sequencer.dart';
import 'gm_drum_names.dart';
import 'piano_roll_canvas.dart' show layerColor;

const Color _kNames = Color(0xFF16161E);
const Color _kNamesOn = Color(0xFF2A2A36);
const Color _kLine = Color(0xFF0B0B10);
const Color _kStepA = Color(0xFF20202B);
const Color _kStepB = Color(0xFF1A1A23);
const Color _kRuler = Color(0xFF14141B);
const Color _kMuted = Color(0xFF9D9DB0);
const Color _kPlayhead = Color(0xFF56E39F);

/// The kit's rows shown even when the clip does not play them, top to
/// bottom: crash, ride, open and closed hi-hat, high and low tom, snare,
/// kick (General MIDI note numbers).
const List<int> kDrumGridDefaultRows = [49, 51, 46, 42, 50, 45, 38, 36];

/// The velocities of a strong, a medium and a soft hit.
const List<int> kDrumGridVelocities = [110, 80, 45];

/// The level of a hit of [velocity]: 3 strong, 2 medium, 1 soft.
int drumHitLevel(int velocity) => velocity >= 95 ? 3 : (velocity >= 62 ? 2 : 1);

/// The velocity a tap gives a step whose hit has [velocity] (null: no
/// hit): an empty step gets a strong hit, which then goes medium, soft,
/// and back to empty (null). A drum machine's repeated taps.
int? drumGridNextVelocity(int? velocity) => switch (velocity == null ? 0 : drumHitLevel(velocity)) {
      0 => kDrumGridVelocities[0],
      3 => kDrumGridVelocities[1],
      2 => kDrumGridVelocities[2],
      _ => null,
    };

/// One hit found on the grid: the layer it belongs to and its note.
typedef DrumGridHit = ({String layerId, ClipNote note});

/// The drum grid of one clip: a row per drum of the kit (named after the
/// General MIDI kit), its steps across, a lane under them for the velocity
/// of the row picked. It reads and writes the same notes as the piano roll.
///
/// - A tap on a step puts a strong hit there; tapping it again makes it
///   medium, then soft, then takes it away. A right click takes it away.
/// - The row names pick the row whose velocities show in the lane; a tap
///   or a drag on the lane sets the velocity of the hit above.
/// - On a phone one bar shows at a time, picked on the bar strip above;
///   wider screens show two or four.
class DrumGridCanvas extends StatefulWidget {
  /// The clip's layers, oldest first.
  final List<LoopTrack> layers;

  /// The layer new hits go to.
  final String targetLayerId;

  /// The clip's length, in beats.
  final double length;

  /// Beats in a bar.
  final double barBeats;

  /// The step, in beats (0.25 for sixteenths).
  final double step;

  /// Whether the looper plays, so the playhead runs.
  final bool playing;

  /// Where the clip's playhead is, 0 to 1, or null.
  final double? Function() phase;

  /// Writes the notes of layer [id].
  final void Function(String id, List<ClipNote> notes) onCommit;

  /// Plays a drum for a moment, to hear a hit placed.
  final void Function(int pitch, int velocity) onAudition;

  /// Creates the drum grid of a clip.
  const DrumGridCanvas({
    super.key,
    required this.layers,
    required this.targetLayerId,
    required this.length,
    required this.barBeats,
    required this.step,
    required this.playing,
    required this.phase,
    required this.onCommit,
    required this.onAudition,
  });

  @override
  State<DrumGridCanvas> createState() => DrumGridCanvasState();
}

/// State of [DrumGridCanvas]: the bar page shown and the row picked.
class DrumGridCanvasState extends State<DrumGridCanvas>
    with SingleTickerProviderStateMixin {
  /// The first bar shown, from 0.
  int _firstBar = 0;

  /// The first bar shown, from 0 (for tests).
  @visibleForTesting
  int get firstBarShown => _firstBar;

  /// The row whose velocities the lane shows.
  int? _picked;

  /// The playhead, 0 to 1 across the clip, or null.
  final ValueNotifier<double?> _phase = ValueNotifier(null);

  /// The painting of the steps, to find a step on screen.
  final GlobalKey _gridKey = GlobalKey();

  /// The rows and the steps shown at the last layout, for [stepCenter].
  List<int> _shownRows = const [];
  (int, int) _shownSteps = (0, 0);

  /// Moves the playhead every frame while the looper plays, and turns the
  /// bar page to follow it.
  late final Ticker _ticker = createTicker(_onTick);

  /// Bars on one page at the last layout: pages start every this many bars.
  int _perPage = 1;

  /// Whether a bar page was picked by hand while the looper played: it then
  /// stays shown until the playhead comes into it, rather than being
  /// turned away from what the user went to edit.
  bool _heldByUser = false;

  @override
  void initState() {
    super.initState();
    _syncTicker();
  }

  @override
  void didUpdateWidget(DrumGridCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncTicker();
  }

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

  /// One frame of playback: moves the playhead and keeps its bar shown.
  void _onTick(Duration _) {
    final phase = widget.phase();
    _phase.value = phase;
    if (phase != null) _follow(phase * widget.length);
  }

  /// Shows the page holding the bar [beat] is in, the way a score's page is
  /// turned when the music reaches its end.
  void _follow(double beat) {
    final bar = (beat / widget.barBeats).floor().clamp(0, _bars - 1).toInt();
    final page = bar ~/ _perPage * _perPage;
    if (page == _firstBar) {
      _heldByUser = false; // the playhead is on the page: follow again
      return;
    }
    if (_heldByUser) return;
    setState(() => _firstBar = page);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _phase.dispose();
    super.dispose();
  }

  // ── Notes ───────────────────────────────────────────────────────────────

  /// The notes of every layer, with the layer they belong to.
  List<DrumGridHit> _hits() => [
        for (final layer in widget.layers)
          for (final n in splitNotes(layer.events, layer.lengthInBeats).notes)
            (layerId: layer.id, note: n),
      ];

  /// The rows, top to bottom: the kit's usual drums and every drum the
  /// clip plays, highest note first (cymbals on top, kick at the bottom).
  List<int> _rows(List<DrumGridHit> hits) {
    final pitches = {...kDrumGridDefaultRows, for (final h in hits) h.note.pitch};
    return pitches.toList()..sort((a, b) => b.compareTo(a));
  }

  /// Steps in one bar.
  int get _stepsPerBar => math.max(1, (widget.barBeats / widget.step).round());

  /// Bars in the clip.
  int get _bars => math.max(1, (widget.length / widget.barBeats).ceil());

  /// The step a note sits on: the nearest one, so a swung or pushed hit
  /// shows on the step it belongs to.
  int _stepOf(ClipNote n) => (n.start / widget.step).round();

  /// The hit of [pitch] on [step], if any.
  DrumGridHit? _hitAt(List<DrumGridHit> hits, int pitch, int step) {
    for (final h in hits) {
      if (h.note.pitch == pitch && _stepOf(h.note) == step) return h;
    }
    return null;
  }

  /// A tap on [step] of [pitch]: adds a strong hit, or steps its velocity
  /// down, or takes it away ([drumGridNextVelocity]).
  void _tapStep(int pitch, int step) {
    final hits = _hits();
    final hit = _hitAt(hits, pitch, step);
    final next = drumGridNextVelocity(hit?.note.velocity);
    if (hit == null) {
      _addHit(hits, pitch, step, next!);
    } else {
      _setHit(hit, next);
    }
    setState(() => _picked = pitch);
    if (next != null) widget.onAudition(pitch, next);
  }

  /// Takes the hit on [step] of [pitch] away.
  void _eraseStep(int pitch, int step) {
    final hit = _hitAt(_hits(), pitch, step);
    if (hit != null) _setHit(hit, null);
  }

  /// Puts a hit of [velocity] on [step] of [pitch], in the target layer.
  void _addHit(List<DrumGridHit> hits, int pitch, int step, int velocity) {
    final layer = widget.layers.firstWhere((l) => l.id == widget.targetLayerId);
    final notes = splitNotes(layer.events, layer.lengthInBeats).notes;
    // New hits keep the channel the clip's hits were played on.
    final channel = hits.isEmpty ? 9 : hits.first.note.channel;
    widget.onCommit(layer.id, [
      ...notes,
      ClipNote(
        start: step * widget.step,
        length: widget.step / 2,
        pitch: pitch,
        velocity: velocity,
        channel: channel,
      ),
    ]);
  }

  /// Gives [hit] the velocity [velocity], or takes it away when null.
  void _setHit(DrumGridHit hit, int? velocity) {
    final layer = widget.layers.firstWhere((l) => l.id == hit.layerId);
    final notes = splitNotes(layer.events, layer.lengthInBeats).notes;
    final out = <ClipNote>[];
    var done = false;
    for (final n in notes) {
      final same = !done &&
          n.pitch == hit.note.pitch &&
          n.start == hit.note.start &&
          n.length == hit.note.length;
      if (!same) {
        out.add(n);
        continue;
      }
      done = true;
      if (velocity == null) continue;
      out.add(ClipNote(
        start: n.start,
        length: n.length,
        pitch: n.pitch,
        velocity: velocity,
        channel: n.channel,
        offVelocity: n.offVelocity,
      ));
    }
    widget.onCommit(layer.id, out);
  }

  /// Sets the velocity of the picked row's hit on [step] from a touch at
  /// [fraction] of the lane's height (1 at the top).
  void _setVelocity(int step, double fraction) {
    final pitch = _picked;
    if (pitch == null) return;
    final hit = _hitAt(_hits(), pitch, step);
    if (hit == null) return;
    final velocity = (fraction.clamp(0.0, 1.0) * 126 + 1).round();
    if (velocity == hit.note.velocity) return;
    _setHit(hit, velocity);
  }

  /// Where on screen the middle of [step] of the row of [pitch] is, or
  /// null when that step is not shown. For tests, which tap steps.
  @visibleForTesting
  Offset? stepCenter(int pitch, int step) {
    final box = _gridKey.currentContext?.findRenderObject() as RenderBox?;
    final row = _shownRows.indexOf(pitch);
    final (from, to) = _shownSteps;
    if (box == null || row < 0 || step < from || step >= to) return null;
    final w = box.size.width / (to - from);
    final h = box.size.height / _shownRows.length;
    return box.localToGlobal(Offset((step - from + 0.5) * w, (row + 0.5) * h));
  }

  // ── Layout ──────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final hits = _hits();
    final rows = _rows(hits);
    _picked ??= rows.contains(38) ? 38 : rows.first;
    return LayoutBuilder(builder: (context, box) {
      final width = box.maxWidth;
      final perPage = width >= 1200 ? 4 : (width >= 700 ? 2 : 1);
      final shown = math.min(perPage, _bars);
      _perPage = shown;
      // Pages start every [shown] bars; the last one may be shorter.
      final first = _firstBar.clamp(0, _bars - 1).toInt();
      final last = math.min(first + shown, _bars);
      final nameWidth = width >= 900 ? 190.0 : 112.0;
      final lane = box.maxHeight >= 600 ? 110.0 : 64.0;
      final rowHeight = ((box.maxHeight - 30 - lane) / rows.length).clamp(26.0, 40.0);
      final steps = (first * _stepsPerBar, last * _stepsPerBar);
      return Column(
        children: [
          SizedBox(height: 30, child: _ruler(l10n, nameWidth, first, last, shown)),
          Expanded(
            child: SingleChildScrollView(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: nameWidth, child: _names(l10n, rows, rowHeight)),
                  Expanded(child: _grid(hits, rows, rowHeight, steps)),
                ],
              ),
            ),
          ),
          SizedBox(height: lane, child: _lane(l10n, hits, nameWidth, steps)),
        ],
      );
    });
  }

  /// The bar strip: which bars show, and a button per bar page.
  Widget _ruler(AppLocalizations l10n, double nameWidth, int first, int last, int shown) {
    final pages = (_bars / shown).ceil();
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: _kRuler,
        border: Border(bottom: BorderSide(color: Color(0xFF262631))),
      ),
      child: Row(
        children: [
          SizedBox(
            width: nameWidth,
            child: Padding(
              padding: const EdgeInsets.only(left: 10),
              child: Text(
                last - first == 1
                    ? l10n.drumGridBar(first + 1, _bars)
                    : l10n.drumGridBars(first + 1, last, _bars),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: Color(0xFFFFD8A6), fontSize: 11, fontWeight: FontWeight.w700),
              ),
            ),
          ),
          Expanded(
            child: pages <= 1
                ? const SizedBox.shrink()
                : Row(
                    children: [
                      for (var p = 0; p < pages; p++)
                        Expanded(child: _pageButton(l10n, p, shown, first)),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  /// The button of bar page [page].
  Widget _pageButton(AppLocalizations l10n, int page, int shown, int first) {
    final start = page * shown;
    final on = start == first;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 3),
      child: Material(
        color: on ? const Color(0x66FF9F43) : const Color(0xFF1A1A23),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(5),
          side: BorderSide(color: on ? Colors.white : const Color(0xFF2E2E3A)),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(5),
          onTap: () => setState(() {
            _firstBar = start;
            if (widget.playing) _heldByUser = true;
          }),
          child: Center(
            child: Text(
              _pageLabel(start, math.min(start + shown, _bars)),
              semanticsLabel: l10n.drumGridBar(start + 1, _bars),
              style: TextStyle(
                color: on ? Colors.white : _kMuted,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// "3" for a page of one bar, "1–4" for bars 1 to 4.
  String _pageLabel(int start, int end) =>
      end - start == 1 ? '${start + 1}' : '${start + 1}–$end';

  /// The drums' names down the left; a tap picks the row for the lane.
  Widget _names(AppLocalizations l10n, List<int> rows, double rowHeight) {
    return Column(
      children: [
        for (final pitch in rows)
          SizedBox(
            height: rowHeight,
            child: Material(
              color: pitch == _picked ? _kNamesOn : _kNames,
              child: InkWell(
                onTap: () {
                  setState(() => _picked = pitch);
                  widget.onAudition(pitch, kDrumGridVelocities[0]);
                },
                child: Container(
                  alignment: Alignment.centerLeft,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: const BorderSide(color: _kLine),
                      left: BorderSide(
                        color: pitch == _picked ? layerColor(0) : Colors.transparent,
                        width: 3,
                      ),
                    ),
                  ),
                  child: Text(
                    gmDrumName(l10n, pitch),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: pitch == _picked ? Colors.white : const Color(0xFFC9C9D6),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// The steps of every row, as one painting that takes the taps.
  Widget _grid(List<DrumGridHit> hits, List<int> rows, double rowHeight, (int, int) steps) {
    final (from, to) = steps;
    _shownRows = rows;
    _shownSteps = steps;
    return LayoutBuilder(builder: (context, box) {
      final size = Size(box.maxWidth, rowHeight * rows.length);
      (int, int)? cellAt(Offset p) {
        final row = (p.dy / rowHeight).floor();
        final step = from + (p.dx / size.width * (to - from)).floor();
        if (row < 0 || row >= rows.length || step < from || step >= to) return null;
        return (rows[row], step);
      }

      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) {
          final cell = cellAt(d.localPosition);
          if (cell != null) _tapStep(cell.$1, cell.$2);
        },
        onSecondaryTapUp: (d) {
          final cell = cellAt(d.localPosition);
          if (cell != null) _eraseStep(cell.$1, cell.$2);
        },
        child: CustomPaint(
          key: _gridKey,
          size: size,
          painter: _GridPainter(
            hits: hits,
            rows: rows,
            picked: _picked,
            from: from,
            to: to,
            stepsPerBar: _stepsPerBar,
            stepOf: _stepOf,
            layerIndex: {for (final (i, l) in widget.layers.indexed) l.id: i},
            mutedLayers: {for (final l in widget.layers) if (l.muted) l.id},
            totalSteps: (widget.length / widget.step).round(),
            phase: _phase,
          ),
        ),
      );
    });
  }

  /// The lane of the picked row's velocities, one bar per step.
  Widget _lane(AppLocalizations l10n, List<DrumGridHit> hits, double nameWidth, (int, int) steps) {
    final (from, to) = steps;
    final pitch = _picked;
    final velocities = <int, int>{
      for (final h in hits)
        if (h.note.pitch == pitch) _stepOf(h.note): h.note.velocity,
    };
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Color(0xFF121219),
        border: Border(top: BorderSide(color: Color(0xFF262631))),
      ),
      child: Row(
        children: [
          SizedBox(
            width: nameWidth,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                l10n.drumGridVelocity(pitch == null ? '' : gmDrumName(l10n, pitch)),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: _kMuted, fontSize: 10, height: 1.3),
              ),
            ),
          ),
          Expanded(
            child: LayoutBuilder(builder: (context, box) {
              void set(Offset p) {
                final step = from + (p.dx / box.maxWidth * (to - from)).floor();
                if (step < from || step >= to) return;
                _setVelocity(step, 1 - p.dy / box.maxHeight);
              }

              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) => set(d.localPosition),
                onVerticalDragUpdate: (d) => set(d.localPosition),
                child: CustomPaint(
                  size: Size(box.maxWidth, box.maxHeight),
                  painter: _LanePainter(velocities: velocities, from: from, to: to),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}

/// Paints the steps, beats shaded in turn, and the hits as pads whose
/// height tells their velocity.
class _GridPainter extends CustomPainter {
  final List<DrumGridHit> hits;
  final List<int> rows;
  final int? picked;
  final int from;
  final int to;
  final int stepsPerBar;
  final int Function(ClipNote) stepOf;
  final Map<String, int> layerIndex;
  final Set<String> mutedLayers;
  final int totalSteps;
  final ValueNotifier<double?> phase;

  _GridPainter({
    required this.hits,
    required this.rows,
    required this.picked,
    required this.from,
    required this.to,
    required this.stepsPerBar,
    required this.stepOf,
    required this.layerIndex,
    required this.mutedLayers,
    required this.totalSteps,
    required this.phase,
  }) : super(repaint: phase);

  @override
  void paint(Canvas canvas, Size size) {
    final count = to - from;
    if (count <= 0 || rows.isEmpty) return;
    final w = size.width / count;
    final h = size.height / rows.length;
    // A beat is a quarter of a 16-step bar; other grids shade by fours too.
    final beat = math.max(1, stepsPerBar ~/ 4);
    final a = Paint()..color = _kStepA;
    final b = Paint()..color = _kStepB;
    for (var r = 0; r < rows.length; r++) {
      if (rows[r] == picked) {
        canvas.drawRect(Rect.fromLTWH(0, r * h, size.width, h), Paint()..color = const Color(0x08FFFFFF));
      }
      for (var i = 0; i < count; i++) {
        final s = from + i;
        final rect = Rect.fromLTWH(i * w + 1.5, r * h + 2, w - 3, h - 4);
        canvas.drawRRect(RRect.fromRectAndRadius(rect, const Radius.circular(4)),
            (s ~/ beat).isEven ? a : b);
      }
    }
    // A line between bars.
    final bar = Paint()
      ..color = const Color(0xFF5A5A6A)
      ..strokeWidth = 1;
    for (var i = 1; i < count; i++) {
      if ((from + i) % stepsPerBar == 0) {
        canvas.drawLine(Offset(i * w, 0), Offset(i * w, size.height), bar);
      }
    }
    _paintHits(canvas, w, h);
    _paintPlayhead(canvas, size, w);
  }

  /// Each hit as a pad filling its step up to its velocity's level.
  void _paintHits(Canvas canvas, double w, double h) {
    for (final hit in hits) {
      final r = rows.indexOf(hit.note.pitch);
      final s = stepOf(hit.note);
      if (r < 0 || s < from || s >= to) continue;
      final level = drumHitLevel(hit.note.velocity);
      final color = layerColor(layerIndex[hit.layerId] ?? 0);
      final muted = mutedLayers.contains(hit.layerId);
      final full = h - 10;
      final pad = full * const [0.0, 0.34, 0.66, 1.0][level];
      final rect = Rect.fromLTWH((s - from) * w + 4, (r + 1) * h - 5 - pad, w - 8, pad);
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(3)),
        Paint()
          ..color = color.withValues(
              alpha: muted ? 0.3 : const [0.0, 0.55, 0.8, 1.0][level]),
      );
    }
  }

  /// The playhead, where the clip is now.
  void _paintPlayhead(Canvas canvas, Size size, double w) {
    final p = phase.value;
    if (p == null || totalSteps <= 0) return;
    final step = p * totalSteps;
    if (step < from || step >= to) return;
    final x = (step - from) * w;
    canvas.drawLine(
      Offset(x, 0),
      Offset(x, size.height),
      Paint()
        ..color = _kPlayhead
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_GridPainter old) => true;
}

/// Paints one bar per step: the picked row's hit velocity, or a stub.
class _LanePainter extends CustomPainter {
  final Map<int, int> velocities;
  final int from;
  final int to;

  const _LanePainter({required this.velocities, required this.from, required this.to});

  @override
  void paint(Canvas canvas, Size size) {
    final count = to - from;
    if (count <= 0) return;
    final w = size.width / count;
    final room = size.height - 10;
    for (var i = 0; i < count; i++) {
      final v = velocities[from + i];
      final height = v == null ? 2.0 : room * v / 127;
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(i * w + 2, size.height - 4 - height, w - 4, height),
          topLeft: const Radius.circular(3),
          topRight: const Radius.circular(3),
        ),
        Paint()..color = v == null ? const Color(0xFF2E2E3A) : layerColor(0),
      );
    }
  }

  @override
  bool shouldRepaint(_LanePainter old) => true;
}
