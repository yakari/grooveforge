import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/drum_song_form.dart';
import '../../models/sequencer.dart';
import '../../services/looper_engine.dart';
import '../../services/rack_state.dart';
import '../../services/song_structure.dart';
import '../../services/transport_engine.dart';
import '../song_form_link.dart';
import 'looper_grid.dart';
import 'piano_roll/piano_roll_page.dart';

// The song view of the MIDI Looper / Sequencer: the same clips as the grid,
// laid out along the song instead of by part. Each block of the song form
// is a tile on every instrument's lane, and the tiles that play the same
// clip light up together when one is picked: changing a chorus changes
// every chorus, and the screen shows it before anything is changed. A
// block can be detached, to play a copy of its own.

/// Space between the lanes, and between the heads and the lanes.
const double _kGap = 6;

/// Height of the bar numbers over the song.
const double _kRulerHeight = 16;

/// Height of the song form's strip under the bar numbers.
const double _kFormHeight = 30;

/// Width of one bar, at least and at most: the song fits the width between
/// the two, and scrolls sideways past that.
const double _kMinBar = 14;
const double _kMaxBar = 44;

/// Background of the text on a part's colour.
const Color _kInk = Color(0xFF0B0B10);

/// Faint text and outlines.
const Color _kMuted = Color(0xFF9D9DB0);
const Color _kLine = Color(0xFF2E2E3A);

/// The block picked on a lane: whose lane ([slotId]) and which block
/// ([block], its index in the song form).
typedef _Pick = ({String? slotId, int block});

/// The song view: one lane per instrument along the song form, a tile per
/// block, and under it what the picked block plays, with "Detach".
class LooperSongView extends StatefulWidget {
  /// Creates the song view of the project's looper.
  const LooperSongView({super.key});

  @override
  State<LooperSongView> createState() => _LooperSongViewState();
}

class _LooperSongViewState extends State<LooperSongView> {
  /// The block picked, if any.
  _Pick? _pick;

  /// Scrolls the song sideways when it is wider than the screen.
  final ScrollController _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final engine = context.watch<LooperEngine>();
    final rack = context.watch<RackState>();
    final song = context.watch<SongStructure>();
    final rows = looperRows(
      rack,
      groupIntoTracks(engine.projectSession.tracks),
      soundTracks: engine.soundTracks,
    );

    if (!engine.sectionsActive) {
      return _Padded(children: [
        GFHelpText(l10n.looperSongNoForm),
        const SizedBox(height: 10),
        const Align(alignment: Alignment.centerLeft, child: SongFormLink()),
      ]);
    }
    if (rows.isEmpty) {
      return _Padded(children: [GFHelpText(l10n.looperGridNoInstrument)]);
    }
    final pick = _validPick(rows, song.form);
    final compact = GFCompact.of(context);
    return _Padded(children: [
      LayoutBuilder(
        builder: (context, box) => _timeline(box.maxWidth, rows, song, pick, compact),
      ),
      const SizedBox(height: 12),
      if (pick == null)
        GFHelpText(l10n.looperSongPick)
      else
        _BlockPanel(
          row: rows.firstWhere((r) => r.slotId == pick.slotId),
          block: pick.block,
          song: song,
          engine: engine,
        ),
    ]);
  }

  /// [_pick], or null when its lane or block is gone (the form changed).
  _Pick? _validPick(List<LooperRow> rows, DrumSongForm form) {
    final pick = _pick;
    if (pick == null || pick.block >= form.blocks.length) return null;
    if (!rows.any((r) => r.slotId == pick.slotId)) return null;
    return pick;
  }

  /// The heads on the left, then the song: bar numbers, the form, and one
  /// lane per row, scrolling sideways when the song is too long for
  /// [width].
  Widget _timeline(
    double width,
    List<LooperRow> rows,
    SongStructure song,
    _Pick? pick,
    bool compact,
  ) {
    final blocks = song.form.blocks;
    final starts = <int>[]; // first bar of each block
    var total = 0;
    for (final b in blocks) {
      starts.add(total);
      total += song.blockBars(b);
    }
    final laneWidth = width - kLooperHeadWidth - _kGap;
    final bar = (laneWidth / math.max(1, total)).clamp(_kMinBar, _kMaxBar);
    final laneHeight = compact ? 48.0 : 58.0;
    final layout = _SongLayout(starts: starts, bars: total, barWidth: bar);
    final picked = pick == null
        ? const <int>[]
        : looperLinkedBlocks(
            song.form,
            rows.firstWhere((r) => r.slotId == pick.slotId).track,
            pick.block,
          );

    final lanes = SizedBox(
      width: layout.width,
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _Ruler(layout: layout),
              _FormStrip(layout: layout, song: song),
              for (final row in rows)
                Padding(
                  padding: const EdgeInsets.only(top: _kGap),
                  child: SizedBox(
                    height: laneHeight,
                    child: _lane(row, song, layout, pick, picked),
                  ),
                ),
            ],
          ),
          Positioned.fill(child: _Playhead(layout: layout, song: song)),
        ],
      ),
    );

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            const SizedBox(height: _kRulerHeight + _kFormHeight),
            for (final row in rows)
              Padding(
                padding: const EdgeInsets.only(top: _kGap),
                child: SizedBox(height: laneHeight, child: LooperRowHead(row: row)),
              ),
          ],
        ),
        const SizedBox(width: _kGap),
        Expanded(
          child: ListenableBuilder(
            listenable: _scroll,
            builder: (context, child) => Stack(
              children: [
                child!,
                ..._edgeChips(rows, song.form, layout, pick, picked, laneHeight, laneWidth),
              ],
            ),
            child: SingleChildScrollView(
              controller: _scroll,
              scrollDirection: Axis.horizontal,
              child: lanes,
            ),
          ),
        ),
      ],
    );
  }

  /// The tiles of [row]'s lane, one per block of the song.
  Widget _lane(
    LooperRow row,
    SongStructure song,
    _SongLayout layout,
    _Pick? pick,
    List<int> picked,
  ) {
    final l10n = AppLocalizations.of(context)!;
    final form = song.form;
    final onPickedLane = pick != null && pick.slotId == row.slotId;
    return Stack(
      children: [
        for (final (i, block) in form.blocks.indexed)
          Positioned(
            left: layout.xOfBar(layout.starts[i]),
            top: 0,
            bottom: 0,
            width: song.blockBars(block) * layout.barWidth - 3,
            child: _BlockTile(
              block: block,
              clip: row.track?.clipOfBlock(block),
              linkedCount: looperLinkedBlocks(form, row.track, i).length,
              blockBeats: song.blockBars(block) * song.barBeats,
              selected: onPickedLane && pick.block == i,
              sibling: onPickedLane && pick.block != i && picked.contains(i),
              label: '${looperRowName(l10n, row)}, ${looperBlockName(l10n, form, i)}',
              onTap: () => setState(() => _pick = (slotId: row.slotId, block: i)),
            ),
          ),
      ],
    );
  }

  /// Chips at the edges of the song pointing at the linked blocks scrolled
  /// out of sight ("‹ Chorus 1"), on the picked lane: the blocks a change
  /// reaches are always shown, even off screen.
  List<Widget> _edgeChips(
    List<LooperRow> rows,
    DrumSongForm form,
    _SongLayout layout,
    _Pick? pick,
    List<int> picked,
    double laneHeight,
    double viewWidth,
  ) {
    if (pick == null || picked.length < 2 || layout.width <= viewWidth) return const [];
    final l10n = AppLocalizations.of(context)!;
    final offset = _scroll.hasClients ? _scroll.offset : 0.0;
    final left = <int>[], right = <int>[];
    for (final i in picked) {
      final start = layout.xOfBar(layout.starts[i]);
      final end = i + 1 < layout.starts.length
          ? layout.xOfBar(layout.starts[i + 1])
          : layout.width;
      if (end <= offset + 4) left.add(i);
      if (start >= offset + viewWidth - 4) right.add(i);
    }
    final lane = rows.indexWhere((r) => r.slotId == pick.slotId);
    final top = _kRulerHeight + _kFormHeight + _kGap + lane * (laneHeight + _kGap) + laneHeight / 2 - 11;
    final color = partColor(form.blocks[pick.block].part);
    String names(List<int> list) =>
        list.map((i) => looperBlockName(l10n, form, i)).join(', ');
    return [
      if (left.isNotEmpty)
        Positioned(left: 2, top: top, child: _EdgeChip('‹ ${names(left)}', color)),
      if (right.isNotEmpty)
        Positioned(right: 2, top: top, child: _EdgeChip('${names(right)} ›', color)),
    ];
  }
}

/// The view's padding around [children], stacked.
class _Padded extends StatelessWidget {
  final List<Widget> children;
  const _Padded({required this.children});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      );
}

/// Where the song's bars fall across the timeline.
class _SongLayout {
  /// The first bar of each block of the form.
  final List<int> starts;

  /// The song's length in bars.
  final int bars;

  /// Width of one bar, in pixels.
  final double barWidth;

  const _SongLayout({required this.starts, required this.bars, required this.barWidth});

  /// The song's width.
  double get width => bars * barWidth;

  /// Where bar [bar] (from 0) starts.
  double xOfBar(num bar) => bar * barWidth;
}

// ── Ruler and form ────────────────────────────────────────────────────────────

/// The bar numbers over the song, every four bars (from 1).
class _Ruler extends StatelessWidget {
  final _SongLayout layout;
  const _Ruler({required this.layout});

  @override
  Widget build(BuildContext context) => SizedBox(
        height: _kRulerHeight,
        width: layout.width,
        child: Stack(
          children: [
            for (var bar = 0; bar < layout.bars; bar += 4)
              Positioned(
                left: layout.xOfBar(bar),
                top: 0,
                child: Container(
                  padding: const EdgeInsets.only(left: 3),
                  decoration: const BoxDecoration(
                    border: Border(left: BorderSide(color: _kLine)),
                  ),
                  child: Text(
                    '${bar + 1}',
                    style: const TextStyle(color: _kMuted, fontSize: 10, height: 1.2),
                  ),
                ),
              ),
          ],
        ),
      );
}

/// The song form along the top: each block in its part's colour, named.
class _FormStrip extends StatelessWidget {
  final _SongLayout layout;
  final SongStructure song;
  const _FormStrip({required this.layout, required this.song});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final form = song.form;
    return SizedBox(
      height: _kFormHeight,
      width: layout.width,
      child: Stack(
        children: [
          for (final (i, block) in form.blocks.indexed)
            Positioned(
              left: layout.xOfBar(layout.starts[i]),
              top: 2,
              height: 26,
              width: song.blockBars(block) * layout.barWidth - 3,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                alignment: Alignment.centerLeft,
                decoration: BoxDecoration(
                  color: partColor(block.part),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  looperBlockName(l10n, form, i),
                  maxLines: 1,
                  overflow: TextOverflow.clip,
                  softWrap: false,
                  style: const TextStyle(color: _kInk, fontSize: 11, fontWeight: FontWeight.w700),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ── Tiles ─────────────────────────────────────────────────────────────────────

/// One block on one lane: the clip it plays, in its part's colour.
///
/// A tile of a part's clip is tinted with a solid top edge, and carries a
/// link when other blocks play the same clip. A detached block's tile is
/// hatched with a dashed edge: its clip is its own. A block that plays
/// nothing is an outline. The picked tile is outlined in white, and so,
/// more faintly, are the tiles a change to it would reach.
class _BlockTile extends StatelessWidget {
  final DrumSongBlock block;
  final SequencerClip? clip;
  final int linkedCount;
  final double blockBeats;
  final bool selected;
  final bool sibling;
  final String label;
  final VoidCallback onTap;

  const _BlockTile({
    required this.block,
    required this.clip,
    required this.linkedCount,
    required this.blockBeats,
    required this.selected,
    required this.sibling,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final color = partColor(block.part);
    final clip = this.clip;
    final detached = clip?.detached ?? false;
    final outline = selected
        ? Border.all(color: Colors.white, width: 2.5)
        : sibling
            ? Border.all(color: Colors.white.withValues(alpha: 0.7), width: 2)
            : null;
    final semantics = detached ? '$label, ${l10n.looperSongDetachedTag}' : label;
    return Semantics(
      button: true,
      selected: selected,
      label: semantics,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        child: CustomPaint(
          painter: detached ? _HatchPainter(color) : null,
          child: Container(
            padding: const EdgeInsets.fromLTRB(4, 3, 4, 3),
            decoration: _decoration(color, clip, detached),
            foregroundDecoration: outline == null
                ? null
                : BoxDecoration(border: outline, borderRadius: BorderRadius.circular(6)),
            child: clip == null
                ? const SizedBox.expand()
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _tag(l10n, detached),
                      const SizedBox(height: 3),
                      Expanded(
                        child: CustomPaint(
                          painter: _BlockNotesPainter(clip: clip, blockBeats: blockBeats),
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  /// The tile's fill and edge: tinted with a top edge for a part's clip,
  /// clear (the hatching shows) for a detached one, an outline when empty.
  BoxDecoration _decoration(Color color, SequencerClip? clip, bool detached) {
    final radius = BorderRadius.circular(6);
    if (clip == null) {
      return BoxDecoration(
        borderRadius: radius,
        border: Border.all(color: color.withValues(alpha: 0.25)),
      );
    }
    if (detached) return BoxDecoration(borderRadius: radius);
    return BoxDecoration(
      color: color.withValues(alpha: 0.30),
      borderRadius: radius,
      border: Border(top: BorderSide(color: color, width: 3)),
    );
  }

  /// The line over the notes: a link when other blocks share the clip, a
  /// broken link and "own" for a detached block.
  Widget _tag(AppLocalizations l10n, bool detached) {
    final linked = !detached && linkedCount > 1;
    return SizedBox(
      height: 13,
      child: Row(
        children: [
          if (linked) const Icon(Icons.link, size: 12, color: Colors.white),
          if (detached) const Icon(Icons.link_off, size: 12, color: Colors.white),
          if (linked || detached) const SizedBox(width: 3),
          Flexible(
            child: Text(
              detached ? l10n.looperSongOwn : partName(l10n, block.part),
              maxLines: 1,
              overflow: TextOverflow.clip,
              softWrap: false,
              style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}

/// The hatching and dashed edge of a detached block's tile.
class _HatchPainter extends CustomPainter {
  final Color color;
  const _HatchPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final shape = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(6));
    canvas.save();
    canvas.clipRRect(shape);
    final stripe = Paint()
      ..color = color.withValues(alpha: 0.40)
      ..strokeWidth = 4;
    // Diagonal stripes, 8 px apart, across the whole tile.
    for (var x = -size.height; x < size.width; x += 8) {
      canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), stripe);
    }
    canvas.restore();
    _dashedEdge(canvas, shape);
  }

  /// The tile's edge, in dashes of 5 px.
  void _dashedEdge(Canvas canvas, RRect shape) {
    final edge = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final path = Path()..addRRect(shape.deflate(0.75));
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 9) {
        canvas.drawPath(metric.extractPath(d, math.min(d + 5, metric.length)), edge);
      }
    }
  }

  @override
  bool shouldRepaint(_HatchPainter old) => old.color != color;
}

/// A clip's notes over its block: a clip shorter than the block repeats,
/// as it does when it plays.
class _BlockNotesPainter extends CustomPainter {
  final SequencerClip clip;
  final double blockBeats;
  const _BlockNotesPainter({required this.clip, required this.blockBeats});

  @override
  void paint(Canvas canvas, Size size) {
    final notes = [
      for (final layer in clip.layers)
        if (!layer.muted) ...looperLayerNotes(layer),
    ];
    final length = clip.layers.map((l) => l.lengthInBeats ?? 0).fold(0.0, math.max);
    if (notes.isEmpty || length <= 0 || blockBeats <= 0) return;
    var low = 127, high = 0;
    for (final n in notes) {
      low = math.min(low, n.pitch);
      high = math.max(high, n.pitch);
    }
    final span = math.max(1, high - low);
    final room = math.max(0.0, size.height - 2.5);
    final paint = Paint()..color = Colors.white.withValues(alpha: 0.85);
    // One pass of the clip after another, until the block is over.
    for (var from = 0.0; from < blockBeats; from += length) {
      for (final n in notes) {
        final start = from + n.start;
        if (start >= blockBeats) continue;
        final left = start / blockBeats * size.width;
        final width = math.max(1.0, n.length / blockBeats * size.width - 0.5);
        final top = room - (n.pitch - low) / span * room;
        canvas.drawRect(Rect.fromLTWH(left, top, width, 2.5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_BlockNotesPainter old) => true;
}

/// A chip at the edge of the song naming linked blocks out of sight.
class _EdgeChip extends StatelessWidget {
  final String text;
  final Color color;
  const _EdgeChip(this.text, this.color);

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white, width: 2),
            boxShadow: [BoxShadow(color: color, blurRadius: 10)],
          ),
          child: Text(
            text,
            style: const TextStyle(color: _kInk, fontSize: 11, fontWeight: FontWeight.w700),
          ),
        ),
      );
}

// ── Playhead ──────────────────────────────────────────────────────────────────

/// A line over the whole song where it is playing, moving every frame
/// while the transport runs.
class _Playhead extends StatefulWidget {
  final _SongLayout layout;
  final SongStructure song;
  const _Playhead({required this.layout, required this.song});

  @override
  State<_Playhead> createState() => _PlayheadState();
}

class _PlayheadState extends State<_Playhead> with SingleTickerProviderStateMixin {
  /// Where the line is, in pixels, or null when the song is not playing.
  final ValueNotifier<double?> _x = ValueNotifier(null);

  late final Ticker _ticker = createTicker((_) => _x.value = _where());

  late final TransportEngine _transport = context.read<TransportEngine>();

  @override
  void initState() {
    super.initState();
    _transport.addListener(_sync);
    _sync();
  }

  /// Runs the ticker only while the transport plays.
  void _sync() {
    if (_transport.isPlaying && !_ticker.isActive) _ticker.start();
    if (!_transport.isPlaying && _ticker.isActive) {
      _ticker.stop();
      _x.value = null;
    }
  }

  /// The line's place: the block the song is in, and how far into it.
  double? _where() {
    final spot = widget.song.spotAt(_transport.positionInBeats);
    final starts = widget.layout.starts;
    if (spot == null || spot.block >= starts.length) return null;
    final into = (_transport.positionInBeats - spot.startBeat) / spot.barBeats;
    return widget.layout.xOfBar(starts[spot.block] + into.clamp(0, spot.bars));
  }

  @override
  void dispose() {
    _transport.removeListener(_sync);
    _ticker.dispose();
    _x.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(painter: _PlayheadPainter(_x)),
        ),
      );
}

/// Paints the playhead at [x].
class _PlayheadPainter extends CustomPainter {
  final ValueNotifier<double?> x;
  _PlayheadPainter(this.x) : super(repaint: x);

  @override
  void paint(Canvas canvas, Size size) {
    final at = x.value;
    if (at == null) return;
    canvas.drawLine(
      Offset(at, 0),
      Offset(at, size.height),
      Paint()
        ..color = const Color(0xFF56E39F)
        ..strokeWidth = 2,
    );
  }

  @override
  bool shouldRepaint(_PlayheadPainter old) => false;
}

// ── Picked block ──────────────────────────────────────────────────────────────

/// What the picked block plays, said in words: which other blocks share
/// its clip (a change here changes them too), or that it is detached; the
/// whole song with those blocks lit; and the buttons to edit its notes,
/// detach it, or tie it back to its part.
class _BlockPanel extends StatelessWidget {
  final LooperRow row;
  final int block;
  final SongStructure song;
  final LooperEngine engine;

  const _BlockPanel({
    required this.row,
    required this.block,
    required this.song,
    required this.engine,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final form = song.form;
    final b = form.blocks[block];
    final clip = row.track?.clipOfBlock(b);
    final detached = clip?.detached ?? false;
    final group = looperLinkedBlocks(form, row.track, block);
    final color = partColor(b.part);
    final first = form.blocks.take(block).fold(0, (a, x) => a + song.blockBars(x)) + 1;
    final last = first + song.blockBars(b) - 1;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A22),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF363644)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Container(
              width: 14,
              height: 14,
              decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${looperRowName(l10n, row)} · ${looperBlockName(l10n, form, block)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700),
              ),
            ),
            Text(l10n.looperSongBars(first, last), style: const TextStyle(color: _kMuted, fontSize: 12)),
          ]),
          const SizedBox(height: 10),
          _Sentence(
            color: color,
            detached: detached,
            linked: !detached && group.length > 1,
            text: _sentence(l10n, form, clip, detached, group),
          ),
          const SizedBox(height: 10),
          _SongMap(form: form, song: song, block: block, group: group),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: _buttons(context, l10n, form, b, clip, detached, group)),
        ],
      ),
    );
  }

  /// What the block plays, in one sentence.
  String _sentence(
    AppLocalizations l10n,
    DrumSongForm form,
    SequencerClip? clip,
    bool detached,
    List<int> group,
  ) {
    final part = partName(l10n, form.blocks[block].part);
    if (clip == null) return l10n.looperSongEmpty;
    if (detached) return l10n.looperSongDetachedSentence(part);
    final others = [
      for (final i in group)
        if (i != block) looperBlockName(l10n, form, i),
    ];
    if (others.isEmpty) return l10n.looperSongOnlyHere;
    return l10n.looperSongLinked(_list(l10n, others));
  }

  /// "A", "A and B", "A, B and C".
  String _list(AppLocalizations l10n, List<String> names) {
    if (names.length == 1) return names.single;
    final head = names.sublist(0, names.length - 1).join(', ');
    return l10n.looperSongAnd(head, names.last);
  }

  List<Widget> _buttons(
    BuildContext context,
    AppLocalizations l10n,
    DrumSongForm form,
    DrumSongBlock b,
    SequencerClip? clip,
    bool detached,
    List<int> group,
  ) {
    final slotId = row.slotId;
    final playable = row.plugin != null && slotId != null;
    final part = partName(l10n, b.part);
    final sameKind = form.blocks.where((x) => x.part == b.part).length;
    if (clip == null) {
      return [
        if (playable)
          FilledButton.icon(
            onPressed: () => _write(context, slotId),
            icon: const Icon(Icons.edit, size: 18),
            label: Text(l10n.looperSongWrite),
          ),
      ];
    }
    return [
      FilledButton(
        onPressed: () => openPianoRoll(
          context,
          slotId: slotId,
          part: b.part,
          blockId: detached ? b.id : null,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(l10n.looperSongEdit, style: const TextStyle(fontWeight: FontWeight.w700)),
            Text(
              detached || group.length < 2
                  ? l10n.looperSongEditOnly(looperBlockName(l10n, form, block))
                  : l10n.looperSongEditAll(group.length, part),
              style: const TextStyle(fontSize: 11),
            ),
          ]),
        ),
      ),
      if (!detached && sameKind > 1 && slotId != null && b.id != null)
        OutlinedButton.icon(
          onPressed: () => engine.detachBlock(kProjectLooperId, slotId, b.id!),
          icon: const Icon(Icons.link_off, size: 18),
          label: Text(l10n.looperSongDetach),
        ),
      if (detached && slotId != null)
        OutlinedButton.icon(
          onPressed: () => _reattach(context, l10n, slotId, b, part),
          icon: const Icon(Icons.link, size: 18),
          label: Text(l10n.looperSongReattach(part)),
        ),
    ];
  }

  /// Makes the part's clip, empty, and opens it to be written.
  void _write(BuildContext context, String slotId) {
    final part = song.form.blocks[block].part;
    final layer = engine.createClip(kProjectLooperId, slotId, part);
    openPianoRoll(context, slotId: slotId, part: part, createdLayerId: layer.id);
  }

  /// Asks first, since the block's own notes are erased, then ties the
  /// block back to its part.
  Future<void> _reattach(
    BuildContext context,
    AppLocalizations l10n,
    String slotId,
    DrumSongBlock b,
    String part,
  ) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(l10n.looperSongReattachConfirm(part)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.looperSongReattach(part)),
          ),
        ],
      ),
    );
    if (ok == true) engine.reattachBlock(kProjectLooperId, slotId, b.id!);
  }
}

/// The sentence of the picked block in a tinted box, with a link (shared
/// clip) or a broken link (detached) before it.
class _Sentence extends StatelessWidget {
  final Color color;
  final bool detached;
  final bool linked;
  final String text;

  const _Sentence({
    required this.color,
    required this.detached,
    required this.linked,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    final box = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: detached ? null : color.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(10),
        border: detached ? null : Border.all(color: color, width: 1.5),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (linked || detached) ...[
            Icon(detached ? Icons.link_off : Icons.link, size: 18, color: Colors.white),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Text(
              text,
              style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600, height: 1.35),
            ),
          ),
        ],
      ),
    );
    if (!detached) return box;
    return CustomPaint(painter: _HatchPainter(color), child: box);
  }
}

/// The whole song in a line: the picked block tallest and white, the blocks
/// that share its clip in their colour and numbered, the rest faint.
class _SongMap extends StatelessWidget {
  final DrumSongForm form;
  final SongStructure song;
  final int block;
  final List<int> group;

  const _SongMap({
    required this.form,
    required this.song,
    required this.block,
    required this.group,
  });

  @override
  Widget build(BuildContext context) {
    final part = form.blocks[block].part;
    return SizedBox(
      height: 26,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final (i, b) in form.blocks.indexed)
            Expanded(
              flex: math.max(1, song.blockBars(b)),
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 1),
                height: i == block ? 26 : group.contains(i) ? 22 : 8,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: i == block
                      ? Colors.white
                      : group.contains(i)
                          ? partColor(b.part)
                          : partColor(b.part).withValues(alpha: 0.27),
                  borderRadius: BorderRadius.circular(3),
                ),
                child: group.contains(i) && b.part == part
                    ? Text(
                        '${form.blocks.take(i + 1).where((x) => x.part == part).length}',
                        style: const TextStyle(color: _kInk, fontSize: 11, fontWeight: FontWeight.w700),
                      )
                    : null,
              ),
            ),
        ],
      ),
    );
  }
}
