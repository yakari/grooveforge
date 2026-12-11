import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../models/drum_song_form.dart';
import '../services/looper_engine.dart';
import '../services/rack_state.dart';
import '../services/song_structure.dart';
import '../services/transport_engine.dart';
import 'song_form_editor.dart' show blockColor;

/// Outline of the block the MIDI Looper records.
const _kRecColor = Color(0xFFE53935);

/// Outline of the block the MIDI Looper waits for, and of a jump's target.
const _kArmedColor = Color(0xFFFFB300);

/// The song form as one thin strip under the transport bar: each block in
/// its section's colour and as wide as its bars, and a cursor where the
/// song is. Shown only while the project follows a song form.
///
/// Tapping a block moves the song there ([SongStructure.jumpToBlock]):
/// stopped, the next Play counts in and starts at that block; playing, the
/// song goes on at that block from the next bar. The block the MIDI Looper
/// waits for or records is outlined, and the blocks of its section stay
/// bright.
class SongFormStrip extends StatelessWidget {
  const SongFormStrip({super.key});

  @override
  Widget build(BuildContext context) {
    final song = context.watch<SongStructure>();
    if (!song.isActive || song.form.blocks.isEmpty) {
      return const SizedBox.shrink();
    }
    final transport = context.read<TransportEngine>();
    // Compact display mode draws a thin line; the touch area around it
    // stays tall enough for a finger.
    final dense = GFCompact.of(context);
    return Tooltip(
      message: AppLocalizations.of(context)!.songFormStripTooltip,
      waitDuration: const Duration(milliseconds: 600),
      child: LayoutBuilder(
        builder: (context, constraints) => MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            key: const ValueKey('songFormStrip'),
            // Opaque with vertical padding: the strip alone is too thin a
            // target for a finger.
            behavior: HitTestBehavior.opaque,
            onTapUp: (details) => _jump(
              song,
              details.localPosition.dx,
              constraints.maxWidth,
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: dense ? 4 : 6),
              // Repainted on each beat, and when the transport starts or
              // stops (the cursor goes back to where Play starts).
              child: ListenableBuilder(
                listenable: Listenable.merge([
                  transport.beatCount,
                  transport,
                  context.read<LooperEngine>(),
                ]),
                builder: (context, _) => SizedBox(
                  height: dense ? 6 : 12,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _painter(context, song, transport),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Moves the song to the block under [x] of a strip [width] wide.
  void _jump(SongStructure song, double x, double width) {
    final block = _blockAt(song, x, width);
    if (block != null) song.jumpToBlock(block);
  }

  /// Index of the block drawn under [x], or null outside the strip.
  static int? _blockAt(SongStructure song, double x, double width) {
    final total = song.formBars;
    if (total <= 0 || width <= 0) return null;
    final bar = x / width * total;
    var start = 0;
    for (var i = 0; i < song.form.blocks.length; i++) {
      start += song.blockBars(song.form.blocks[i]);
      if (bar < start) return i;
    }
    return song.form.blocks.length - 1;
  }

  /// The painter for the current state of the song and the looper.
  SongFormPainter _painter(
    BuildContext context,
    SongStructure song,
    TransportEngine transport,
  ) {
    final blocks = song.form.blocks;
    final pass = _looperPass(context);
    final pendingJump = song.pendingJumpBlock;
    return SongFormPainter(
      blocks: [for (final b in blocks) song.blockBars(b)],
      colors: [for (final b in blocks) blockColor(b.kind)],
      kinds: [for (final b in blocks) b.kind],
      focusKind: pass?.focusKind,
      // Stopped, the cursor waits where the next Play starts the song.
      cursorBar: transport.isPlaying
          ? cursorBar(song, transport.positionInBeats)
          : song.startBars.toDouble(),
      // A jump waiting for the next bar shows where it goes; otherwise the
      // looper's pass, if any.
      passBlock: pendingJump ?? pass?.block,
      passColor: pendingJump != null || pass == null
          ? _kArmedColor
          : pass.color,
    );
  }

  /// What the MIDI Looper records, or would record, in the song form: the
  /// block, its outline colour and the section whose blocks stay bright.
  /// Null when the rack has no looper or it records free loops.
  static ({int block, Color color, DrumBlockKind? focusKind})? _looperPass(
    BuildContext context,
  ) {
    final slotId = context.read<RackState>().looperSlotId;
    if (slotId == null) return null;
    final looper = context.read<LooperEngine>();
    final session = looper.session(slotId);
    if (session == null || !looper.recordsSections(session)) return null;
    final target = looper.sectionPassPreview(session);
    if (target == null) return null;
    return (
      block: target.block,
      color: session.state == LooperState.recordingSection
          ? _kRecColor
          : _kArmedColor,
      focusKind: session.recordKind,
    );
  }

  /// Where the song is, in bars from the start of the form (fractional),
  /// or null during the count-in and after the ending. A form without an
  /// ending loops, so the cursor wraps back to its start.
  static double? cursorBar(SongStructure song, double beat) {
    final total = song.formBars;
    if (total <= 0) return null;
    final fromStart = (beat - SongStructure.songStartBeat) / song.barBeats -
        song.countInBars;
    if (fromStart < 0) return null;
    // A song started further in, or moved by a jump, is that many bars
    // further into the form.
    final songBar = (fromStart + song.countInBars).floor();
    final bar = fromStart + song.formOffsetAt(songBar);
    if (song.form.hasEnding) return bar >= total ? null : bar;
    return bar % total;
  }
}

/// Paints the song form strip: the blocks as rounded segments, the outlined
/// block in [passColor], and a white cursor at [cursorBar].
class SongFormPainter extends CustomPainter {
  /// Bars of each block, in form order.
  final List<int> blocks;

  /// Colour of each block's section.
  final List<Color> colors;

  /// Section of each block, in form order.
  final List<DrumBlockKind> kinds;

  /// The section whose blocks are not dimmed while a block is outlined.
  /// Null: only [passBlock] stays bright.
  final DrumBlockKind? focusKind;

  /// Cursor position in bars from the form's start, or null to hide it.
  final double? cursorBar;

  /// Index of the outlined block, or null for none.
  final int? passBlock;

  /// Colour of [passBlock]'s outline.
  final Color passColor;

  SongFormPainter({
    required this.blocks,
    required this.colors,
    required this.kinds,
    required this.focusKind,
    required this.cursorBar,
    required this.passBlock,
    required this.passColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final total = blocks.fold<int>(0, (sum, b) => sum + b);
    if (total <= 0) return;
    final perBar = size.width / total;
    // The segments sit in the middle of the line, the cursor spans it.
    const barTop = 2.0;
    final barHeight = size.height - 4;
    var x = 0.0;
    for (var i = 0; i < blocks.length; i++) {
      final w = blocks[i] * perBar;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x + 1, barTop, (w - 2).clamp(1, double.infinity), barHeight),
        const Radius.circular(2),
      );
      final dimmed =
          passBlock != null && i != passBlock && kinds[i] != focusKind;
      canvas.drawRRect(
        rect,
        Paint()..color = colors[i].withValues(alpha: dimmed ? 0.45 : 0.9),
      );
      if (i == passBlock) {
        canvas.drawRRect(
          rect.inflate(1),
          Paint()
            ..color = passColor
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5,
        );
      }
      x += w;
    }
    _paintCursor(canvas, size, perBar);
  }

  /// The white cursor where the song is.
  void _paintCursor(Canvas canvas, Size size, double perBar) {
    final cursor = cursorBar;
    if (cursor == null) return;
    final cx = (cursor * perBar).clamp(1.0, size.width - 1);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(cx - 1, 0, 2, size.height),
        const Radius.circular(1),
      ),
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(SongFormPainter old) =>
      old.cursorBar != cursorBar ||
      old.passBlock != passBlock ||
      old.passColor != passColor ||
      old.focusKind != focusKind ||
      !listEquals(old.blocks, blocks) ||
      !listEquals(old.colors, colors) ||
      !listEquals(old.kinds, kinds);
}
