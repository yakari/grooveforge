import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;

import 'package:flutter/material.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart' show GFPanelZone;
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/drum_song_form.dart';
import '../../models/loop_track.dart';
import '../../models/looper_plugin_instance.dart';
import '../../models/plugin_instance.dart';
import '../../services/looper_engine.dart';
import '../../services/rack_state.dart';
import '../../services/song_structure.dart';
import '../../services/transport_engine.dart';
import '../song_form_editor.dart' show blockColor;
import '../song_form_link.dart';
import '../song_form_panel.dart' show showSongFormPanel;
import 'looper_labels.dart';
import 'slot_cc_bindings.dart';

// ── Design tokens ─────────────────────────────────────────────────────────────

const _kBg = Color(0xFF15151F);
const _kPanel = Color(0xFF1C1C2A);
const _kBorder = Color(0xFF2A2A3F);
const _kRecColor = Color(0xFFE53935);       // red — record
const _kPlayColor = Color(0xFF43A047);      // green — play
const _kOdColor = Color(0xFFFF6F00);        // amber — overdub
const _kArmedColor = Color(0xFFFFB300);     // yellow — armed
const _kLcdBg = Color(0xFF0D1117);          // LCD background
const _kLcdText = Color(0xFF56E39F);        // LCD green text

/// Key of the transport strip on the looper's front panel. There is only one
/// looper, so one key is enough: [PinnedLooperBar] uses it to tell whether
/// those controls are on screen.
final GlobalKey looperFrontStripKey = GlobalKey(debugLabel: 'looperFrontStrip');

// ── Main widget ───────────────────────────────────────────────────────────────

/// Front-panel UI body for a [LooperPluginInstance] rack slot, on the cards
/// every module shares ([GFModulePanel]):
///
/// - **Loop** (front): the display (state, sentence, bar and beats) and the
///   pedal (one button that says what it does next, Stop, Clear all). A
///   phone keeps both above its tabs, so the loop is always in reach.
/// - **Recording** (front): which instruments and which section the next
///   take records, and the grid its notes snap to; the song form below.
/// - **Tracks** (front, a row of its own): the loops by section, each with
///   its instrument, bars, volume, mute, reverse and speed.
/// - **MIDI pedal** (fine tuning): the controller buttons bound to the
///   looper, learnt in place.
///
/// The widget creates a looper session on first render (if one does not already
/// exist) so that slots restored from project files are immediately usable.
class LooperSlotUI extends StatefulWidget {
  final LooperPluginInstance plugin;

  const LooperSlotUI({super.key, required this.plugin});

  @override
  State<LooperSlotUI> createState() => _LooperSlotUIState();
}

class _LooperSlotUIState extends State<LooperSlotUI> {
  @override
  void initState() {
    super.initState();
    // Ensure a session exists for this slot (handles project-file restore).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<LooperEngine>().ensureSession(widget.plugin.id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final engine = context.watch<LooperEngine>();
    final session = engine.session(widget.plugin.id);
    final slotId = widget.plugin.id;

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 10),
      child: GFModulePanel(
        memoryKey: widget.plugin,
        fineTuningLabel: l10n.gfpaPanelFineTuning,
        narrowHeader: (_) => _LoopDeck(
          slotId: slotId,
          session: session,
          engine: engine,
          l10n: l10n,
          wide: false,
        ),
        cards: [
          _loopCard(slotId, session, engine, l10n),
          // Tracks before Recording: a phone's first tab is what plays.
          // On a wide screen Tracks takes a row of its own, under the others.
          _tracksCard(slotId, session, engine, l10n),
          if (session != null) _recordCard(slotId, session, engine, l10n),
          _pedalCard(l10n),
        ],
      ),
    );
  }

  /// Loop: the display and the pedal, on a wide screen only (a phone shows
  /// them above its tabs instead).
  GFPanelCard _loopCard(
    String slotId,
    LooperSession? session,
    LooperEngine engine,
    AppLocalizations l10n,
  ) {
    return GFPanelCard(
      id: 'loop',
      title: l10n.looperLoopCard,
      blocks: (m, _) => [
        if (m.wide)
          GFPanelBlock(
            minWidth: _kLoopBlockWidth,
            builder: (context, width) => _LoopDeck(
              slotId: slotId,
              session: session,
              engine: engine,
              l10n: l10n,
              wide: true,
            ),
          ),
      ],
    );
  }

  /// Recording: what the next take records, the grid its notes snap to,
  /// and the song form it follows.
  GFPanelCard _recordCard(
    String slotId,
    LooperSession session,
    LooperEngine engine,
    AppLocalizations l10n,
  ) {
    return GFPanelCard(
      id: 'record',
      title: l10n.looperRecordCard,
      blocks: (m, _) => [
        GFPanelBlock(
          minWidth: _kRecordBlockWidth,
          builder: (context, width) => _RecordSettings(
            slotId: slotId,
            session: session,
            engine: engine,
            metrics: m,
            l10n: l10n,
          ),
        ),
      ],
      // With the song form on, the strip in the display opens its editor;
      // the link stays here only while the form is off, so it can still be
      // switched on from the looper.
      footer: engine.sectionsActive ? null : (_) => const SongFormLink(),
    );
  }

  /// Tracks: a row of its own on a wide screen, as wide as the panel, since
  /// a loop's bars are what a player follows while it plays.
  GFPanelCard _tracksCard(
    String slotId,
    LooperSession? session,
    LooperEngine engine,
    AppLocalizations l10n,
  ) {
    return GFPanelCard(
      id: 'tracks',
      title: l10n.looperBackTracksTitle,
      blocks: (m, panelWidth) => [
        GFPanelBlock(
          // The panel's whole width less the card's padding and border, so
          // the card never shares its row.
          minWidth: m.wide ? panelWidth - 34 : 0,
          builder: (context, width) => _TrackList(
            slotId: slotId,
            tracks: _inSongOrder(session?.tracks ?? const []),
            engine: engine,
            metrics: m,
            width: width,
            l10n: l10n,
          ),
        ),
      ],
    );
  }

  /// MIDI pedal: the controller buttons bound to the looper, this slot's
  /// own or an older binding of the looper's system actions.
  GFPanelCard _pedalCard(AppLocalizations l10n) {
    return GFPanelCard(
      id: 'pedal',
      title: l10n.looperPedalCard,
      zone: GFPanelZone.fine,
      blocks: (m, _) => [
        GFPanelBlock(
          minWidth: _kPedalBlockWidth,
          builder: (context, width) => SlotCcBindings(
            slotId: widget.plugin.id,
            registryId: '_looper',
            slotName: widget.plugin.shownName,
            labels: {
              'loop_button': l10n.looperActionLoop,
              'stop': l10n.looperActionStop,
            },
            legacyActions: const {'loop_button': 1009, 'stop': 1012},
            caption: l10n.looperPedalCaption,
            metrics: m,
          ),
        ),
      ],
    );
  }
}

/// Minimum widths of the cards' blocks on a wide screen: what the display's
/// sentence and the three pedal buttons need, the dropdown table and the
/// quantize segments, the two binding rows.
const double _kLoopBlockWidth = 420;
const double _kRecordBlockWidth = 300;
const double _kPedalBlockWidth = 280;

/// From this width a track row puts everything on one line; below it, a
/// wide screen gives it two (instrument and bars, then the controls) and a
/// phone stacks its parts.
const double _kTrackRowOneLine = 1080;

/// How a track row arranges its parts, by the room it has.
enum _TrackLayout { oneLine, twoLines, stacked }

// ── Loop deck: display + pedal ────────────────────────────────────────────────

/// The display and the pedal, together: the Loop card on a wide screen,
/// the header above the tabs on a phone.
class _LoopDeck extends StatelessWidget {
  final String slotId;
  final LooperSession? session;
  final LooperEngine engine;
  final AppLocalizations l10n;

  /// Whether this is the wide-screen card; a phone's display and pedal are
  /// more compact, so its tracks start higher.
  final bool wide;

  const _LoopDeck({
    required this.slotId,
    required this.session,
    required this.engine,
    required this.l10n,
    required this.wide,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _LoopDisplay(
          slotId: slotId,
          session: session,
          engine: engine,
          l10n: l10n,
          compact: !wide,
        ),
        SizedBox(height: wide ? 10 : 8),
        _PedalRow(
          // The pinned looper bar watches this row to know whether the
          // looper's controls are on screen.
          key: looperFrontStripKey,
          slotId: slotId,
          session: session,
          engine: engine,
          l10n: l10n,
          wide: wide,
        ),
        SizedBox(height: wide ? 8 : 6),
        // Stop silences the loops, not the song: the drum and bass modules
        // follow the same transport, so it keeps running until it is
        // stopped from the transport bar.
        Text(
          l10n.looperTransportCaption,
          style: TextStyle(
            color: const Color(0xFF9D9DB0),
            fontSize: wide ? 12 : 11,
            height: 1.4,
          ),
        ),
      ],
    );
  }
}

/// The looper's state as a word, in its colour, for [state]. A section pass
/// names its section ("REC CHORUS").
(String, Color) _stateWord(
  LooperState state,
  DrumBlockKind? section,
  AppLocalizations l10n,
) {
  String sectionUpper() => looperSectionName(l10n, section).toUpperCase();
  return switch (state) {
    LooperState.idle => (l10n.looperStatusIdle, Colors.white54),
    LooperState.armed => (l10n.looperArmed.toUpperCase(), _kArmedColor),
    LooperState.waitingToRecord =>
      (l10n.looperWaitingForBar.toUpperCase(), _kArmedColor),
    LooperState.recording => (l10n.looperRecord.toUpperCase(), _kRecColor),
    LooperState.waitingForBar =>
      (l10n.looperWaitingForBar.toUpperCase(), _kArmedColor),
    LooperState.playing => (l10n.looperPlay.toUpperCase(), _kLcdText),
    LooperState.waitingForOverdub =>
      (l10n.looperWaitingForOverdub.toUpperCase(), _kOdColor),
    LooperState.overdubbing => (l10n.looperOverdub.toUpperCase(), _kOdColor),
    LooperState.waitingForSection =>
      (l10n.looperLcdWaitSection(sectionUpper()), _kArmedColor),
    LooperState.recordingSection =>
      (l10n.looperLcdRecSection(sectionUpper()), _kRecColor),
  };
}

/// The looper's display: the state in a word, the bar the longest loop is
/// in, the beat of the bar, and a sentence saying what happens next.
class _LoopDisplay extends StatelessWidget {
  final String slotId;
  final LooperSession? session;
  final LooperEngine engine;
  final AppLocalizations l10n;

  /// A phone's display: smaller state word, tighter padding, so the tracks
  /// start higher on the screen.
  final bool compact;

  const _LoopDisplay({
    required this.slotId,
    required this.session,
    required this.engine,
    required this.l10n,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final s = session;
    final (word, color) = _stateWord(
      s?.state ?? LooperState.idle,
      s?.passBlock?.kind,
      l10n,
    );
    final bar = s == null ? null : _barReading(s);
    return Container(
      padding: compact
          ? const EdgeInsets.fromLTRB(12, 6, 12, 7)
          : const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: BoxDecoration(
        color: _kLcdBg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  word,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color,
                    fontSize: compact ? 16 : 20,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.6,
                    fontFamily: 'monospace',
                  ),
                ),
              ),
              const SizedBox(width: 12),
              if (bar != null)
                Text(
                  bar,
                  style: TextStyle(
                    color: color.withValues(alpha: 0.8),
                    fontSize: 13,
                    fontFamily: 'monospace',
                  ),
                ),
              const SizedBox(width: 10),
              _BeatDots(color: color, running: s?.isPlayingActive ?? false),
            ],
          ),
          SizedBox(height: compact ? 2 : 6),
          if (s != null)
            Text(
              looperStateSentence(
                l10n,
                s,
                filterName: _filterName(context, s),
                engine: engine,
              ),
              style: TextStyle(
                color: color.withValues(alpha: 0.75),
                fontSize: 12,
                height: compact ? 1.3 : 1.4,
              ),
            ),
          if (s != null && engine.sectionsActive) ...[
            SizedBox(height: compact ? 0 : 2),
            _SongFormLine(song: engine.song!, session: s, engine: engine),
          ],
        ],
      ),
    );
  }

  /// The instrument the looper records alone, by name, or null.
  String? _filterName(BuildContext context, LooperSession s) {
    final id = s.recordSourceFilter;
    if (id == null) return null;
    final rack = context.watch<RackState>();
    final p = rack.plugins.where((p) => p.id == id).firstOrNull;
    return p == null ? null : looperInstrumentLabel(l10n, p);
  }

  /// "Bar 3 / 8" for the longest loop playing now, or null when none is.
  String? _barReading(LooperSession s) {
    LoopTrack? longest;
    int? current;
    for (final track in s.tracks) {
      if (track.muted) continue;
      final bar = engine.currentPlaybackBarForTrack(slotId, track);
      if (bar == null) continue;
      final bars = track.barCount(engine.beatsPerBar);
      if (longest == null || bars > longest.barCount(engine.beatsPerBar)) {
        longest = track;
        current = bar;
      }
    }
    if (longest == null || current == null) return null;
    return l10n.looperLcdBar(current + 1, longest.barCount(engine.beatsPerBar));
  }
}

/// The song form in one thin line under the display: each block in its
/// section's colour and as wide as its bars, a cursor where the song is,
/// and the block a section pass waits for or records outlined.
/// Rebuilt on each beat of the transport. Tapping it opens the song-form
/// editor, so it doubles as the looper's link to the form.
class _SongFormLine extends StatelessWidget {
  final SongStructure song;
  final LooperSession session;

  /// Says which block a section pass records or would record.
  final LooperEngine engine;

  const _SongFormLine({
    required this.song,
    required this.session,
    required this.engine,
  });

  @override
  Widget build(BuildContext context) {
    final transport = context.read<TransportEngine>();
    return Tooltip(
      message: AppLocalizations.of(context)!.songFormTitle,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          key: const ValueKey('looperSongFormLine'),
          // Opaque with vertical padding: the 10 px strip alone is too thin
          // a target for a finger.
          behavior: HitTestBehavior.opaque,
          onTap: () => showSongFormPanel(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: _strip(transport),
          ),
        ),
      ),
    );
  }

  /// The painted strip, repainted on each beat of [transport] and when it
  /// starts or stops.
  Widget _strip(TransportEngine transport) {
    return ListenableBuilder(
      listenable: Listenable.merge([transport.beatCount, transport]),
      builder: (context, _) => SizedBox(
        height: 10,
        width: double.infinity,
        child: CustomPaint(
          painter: _SongFormPainter(
            blocks: [for (final b in song.form.blocks) song.blockBars(b)],
            colors: [for (final b in song.form.blocks) blockColor(b.kind)],
            kinds: [for (final b in song.form.blocks) b.kind],
            // Every block of the chosen section stays bright; the one a
            // pass records, or would record, is outlined.
            focusKind: engine.recordsSections(session) ? session.recordKind : null,
            // Stopped, the cursor waits where the next Play starts the song.
            cursorBar: transport.isPlaying
                ? _cursorBar(transport.positionInBeats)
                : song.startBars.toDouble(),
            passBlock: engine.sectionPassPreview(session)?.block,
            passColor: session.state == LooperState.recordingSection
                ? _kRecColor
                : _kArmedColor,
          ),
        ),
      ),
    );
  }

  /// Where the song is, in bars from the start of the form (fractional),
  /// or null during the count-in and after the ending. A form without an
  /// ending loops, so the cursor wraps back to its start.
  double? _cursorBar(double beat) {
    final total = song.formBars;
    if (total <= 0) return null;
    final fromStart = (beat - SongStructure.songStartBeat) / song.barBeats -
        song.countInBars;
    if (fromStart < 0) return null;
    // A song started further in (SongStructure.startAtBlock) is that many
    // bars into the form from its first bar.
    final bar = fromStart + song.startBars;
    if (song.form.hasEnding) return bar >= total ? null : bar;
    return bar % total;
  }
}

/// Paints [_SongFormLine]: the blocks as rounded segments, the pass block
/// outlined in [passColor], and a white cursor at [cursorBar].
class _SongFormPainter extends CustomPainter {
  /// Bars of each block, in form order.
  final List<int> blocks;

  /// Colour of each block's section.
  final List<Color> colors;

  /// Section of each block, in form order.
  final List<DrumBlockKind> kinds;

  /// The section a pass records: its blocks are not dimmed. Null: only
  /// [passBlock] stays bright.
  final DrumBlockKind? focusKind;

  /// Cursor position in bars from the form's start, or null to hide it.
  final double? cursorBar;

  /// Index of the block a section pass targets, or null.
  final int? passBlock;
  final Color passColor;

  _SongFormPainter({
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
      final dimmed = passBlock != null && i != passBlock && kinds[i] != focusKind;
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
  bool shouldRepaint(_SongFormPainter old) =>
      old.cursorBar != cursorBar ||
      old.passBlock != passBlock ||
      old.passColor != passColor ||
      old.focusKind != focusKind ||
      !listEquals(old.blocks, blocks) ||
      !listEquals(old.colors, colors);
}

/// One dot per beat of the bar, the current one lit while the looper plays.
/// Rebuilt on each beat of the transport, and only itself.
class _BeatDots extends StatelessWidget {
  final Color color;
  final bool running;

  const _BeatDots({required this.color, required this.running});

  @override
  Widget build(BuildContext context) {
    final transport = context.read<TransportEngine>();
    return ValueListenableBuilder<int>(
      valueListenable: transport.beatCount,
      builder: (context, _, _) {
        final beats = transport.timeSigNumerator.clamp(1, 8);
        final lit = running && transport.isPlaying
            ? transport.positionInBeats.floor() % beats
            : -1;
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < beats; i++)
              Container(
                width: 8,
                height: 8,
                margin: EdgeInsets.only(left: i == 0 ? 0 : 4),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i == lit ? color : const Color(0xFF24302A),
                  boxShadow: i == lit
                      ? [BoxShadow(color: color.withValues(alpha: 0.7), blurRadius: 6)]
                      : null,
                ),
              ),
          ],
        );
      },
    );
  }
}

/// What pressing the looper's main button does next, as (icon, colour,
/// label): the button names its action rather than the state.
(IconData, Color, String) _pedalAction(
  LooperState state, {
  required bool hasContent,
  required bool sectionMode,
  required String sectionRec,
  required AppLocalizations l10n,
}) {
  return switch (state) {
    LooperState.idle => hasContent
        ? (Icons.play_arrow_rounded, _kPlayColor, l10n.looperPedalPlay)
        : (
            Icons.fiber_manual_record,
            _kRecColor,
            sectionMode ? sectionRec : l10n.looperRecord,
          ),
    LooperState.armed ||
    LooperState.waitingToRecord ||
    LooperState.waitingForSection ||
    LooperState.waitingForOverdub =>
      (Icons.close_rounded, _kArmedColor, l10n.looperPedalCancel),
    LooperState.recording =>
      (Icons.play_arrow_rounded, _kRecColor, l10n.looperPedalPlayLoop),
    LooperState.waitingForBar =>
      (Icons.stop_rounded, _kArmedColor, l10n.looperStop),
    LooperState.playing => sectionMode
        ? (Icons.fiber_manual_record, _kRecColor, sectionRec)
        : (Icons.layers, _kOdColor, l10n.looperPedalOverdub),
    LooperState.overdubbing =>
      (Icons.stop_rounded, _kOdColor, l10n.looperPedalEndLayer),
    LooperState.recordingSection =>
      (Icons.stop_rounded, _kRecColor, l10n.looperPedalEndNow),
  };
}

/// "Rec Chorus": what a section pass of [s] records, short enough for a
/// phone's pedal row. With "Next block" chosen, it names the block that
/// will really be recorded ([LooperEngine.sectionPassPreview]).
String _sectionRecLabel(
  AppLocalizations l10n,
  LooperSession s,
  LooperEngine engine,
) {
  final kind = _sectionPassKind(s, engine);
  return l10n.looperRecSection(
    kind == null ? l10n.looperSectionNextShort : looperSectionName(l10n, kind),
  );
}

/// The section a section pass of [s] records: the chosen one, or the kind
/// of the next block when "Next block" is chosen; null if none is left.
DrumBlockKind? _sectionPassKind(LooperSession s, LooperEngine engine) =>
    s.recordKind ?? engine.sectionPassPreview(s)?.kind;

/// The pedal: the main button, Stop, and Clear all — which asks once more
/// before erasing every track.
class _PedalRow extends StatefulWidget {
  final String slotId;
  final LooperSession? session;
  final LooperEngine engine;
  final AppLocalizations l10n;
  final bool wide;

  const _PedalRow({
    super.key,
    required this.slotId,
    required this.session,
    required this.engine,
    required this.l10n,
    required this.wide,
  });

  @override
  State<_PedalRow> createState() => _PedalRowState();
}

class _PedalRowState extends State<_PedalRow> {
  /// Whether Clear all waits for a second tap; it gives up after a moment.
  bool _confirming = false;
  Timer? _confirmTimer;

  @override
  void dispose() {
    _confirmTimer?.cancel();
    super.dispose();
  }

  /// First tap: ask. Second tap within the delay: clear every track.
  void _onClear(int trackCount) {
    if (_confirming) {
      _confirmTimer?.cancel();
      setState(() => _confirming = false);
      widget.engine.clearAll(widget.slotId);
      return;
    }
    setState(() => _confirming = true);
    _confirmTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _confirming = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    // Rebuilt on each beat: with "Next block" chosen and the song playing,
    // the block a Rec records changes as the song moves on.
    final transport = context.read<TransportEngine>();
    // The transport itself too: when it stops, the next block goes back to
    // the song's first one.
    return ListenableBuilder(
      listenable: Listenable.merge([transport.beatCount, transport]),
      builder: (context, _) => _buildPedal(context),
    );
  }

  /// The row of buttons, with the wait before a section pass under it.
  Widget _buildPedal(BuildContext context) {
    final row = _buildRow(context);
    final wait = _waitLine();
    if (wait == null) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [row, const SizedBox(height: 6), wait],
    );
  }

  /// "Starts in 16 bars · 34 s": how long a Rec of a section waits, while
  /// one of the buttons offers it. Null otherwise.
  Widget? _waitLine() {
    final s = widget.session;
    if (s == null || !widget.engine.recordsSections(s)) return null;
    final offered = s.state == LooperState.idle || s.state == LooperState.playing;
    if (!offered) return null;
    final wait = widget.engine.sectionPassWait(s);
    if (wait == null) return null;
    final kind = _sectionPassKind(s, widget.engine);
    return Row(
      children: [
        if (kind != null) ...[
          _SectionBadge(color: blockColor(kind)),
          const SizedBox(width: 6),
        ],
        Expanded(
          child: Text(
            wait.bars == 0
                ? widget.l10n.looperSectionWaitNow
                : widget.l10n.looperSectionWait(wait.bars, wait.seconds.round()),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: _kArmedColor, fontSize: 12),
          ),
        ),
        if (widget.engine.canRecordSectionNow(s)) _nowButton(),
      ],
    );
  }

  /// "Start here": skips the song up to the section and records it after
  /// the count-in, instead of waiting through every block before it.
  Widget _nowButton() {
    final l10n = widget.l10n;
    return Tooltip(
      message: l10n.looperRecSectionNowTooltip,
      child: TextButton.icon(
        key: const ValueKey('looperRecSectionNow'),
        onPressed: () => widget.engine.recordSectionNow(widget.slotId),
        icon: const Icon(Icons.skip_next_rounded, size: 18),
        label: Text(l10n.looperRecSectionNow),
        style: TextButton.styleFrom(
          foregroundColor: _kRecColor,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          minimumSize: const Size(0, 32),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  /// The pedal's buttons.
  Widget _buildRow(BuildContext context) {
    final l10n = widget.l10n;
    final s = widget.session;
    final trackCount = s?.tracks.length ?? 0;
    final sectionMode = s != null && widget.engine.recordsSections(s);
    final hasContent = s?.hasCompletedTracks ?? false;
    final sectionRec = s == null ? '' : _sectionRecLabel(l10n, s, widget.engine);
    final sectionKind = sectionMode ? _sectionPassKind(s, widget.engine) : null;
    final sectionColor = sectionKind == null ? null : blockColor(sectionKind);
    final (icon, color, label) = _pedalAction(
      s?.state ?? LooperState.idle,
      hasContent: hasContent,
      sectionMode: sectionMode,
      sectionRec: sectionRec,
      l10n: l10n,
    );
    final height = widget.wide ? 52.0 : 46.0;
    // Play needs no word: its triangle says it, and the room goes to the
    // section Rec beside it.
    final playOnly = label == l10n.looperPedalPlay;
    final main = _PedalButton(
      icon: icon,
      label: label,
      color: color,
      height: height,
      emphasis: true,
      iconOnly: playOnly,
      // The section's colour beside its name, when the main button records it.
      badge: label == sectionRec ? sectionColor : null,
      onTap: s == null ? null : () => widget.engine.looperButtonPress(widget.slotId),
    );
    // A phone keeps Stop to its icon, leaving the main button its whole
    // label. Once the loops are stopped, the next press stops the transport,
    // and Stop says so.
    final stopsTransport = s != null && widget.engine.stopsTransportNext(s);
    final stop = _PedalButton(
      icon: Icons.stop_rounded,
      label: stopsTransport ? l10n.looperStopTransport : l10n.looperStop,
      iconOnly: !widget.wide,
      color: Colors.white70,
      height: height,
      onTap: s == null ? null : () => widget.engine.stopPressed(widget.slotId),
    );
    // Clear is a bin alone; it spells out its question while it asks.
    final clear = _PedalButton(
      icon: Icons.delete_outline,
      label: _confirming
          ? l10n.looperClearConfirm(trackCount)
          : l10n.looperClearAll,
      color: _confirming ? _kRecColor : Colors.white54,
      height: height,
      warning: _confirming,
      iconOnly: !_confirming,
      onTap: trackCount == 0 ? null : () => _onClear(trackCount),
    );
    // Stopped with loops and a section chosen, the main button plays them:
    // a Rec button beside it records the section at once (the loops play
    // meanwhile), with no need to press Play first.
    final showSectionRec =
        sectionMode && hasContent && s.state == LooperState.idle;
    // The main button takes what is left; Clear is capped so its question
    // never pushes the row past the card.
    // Beside a section Rec, the icon-only Play keeps a square's width and
    // the Rec takes the rest.
    final sectionRecButton = _PedalButton(
      icon: Icons.fiber_manual_record,
      label: sectionRec,
      color: _kRecColor,
      height: height,
      badge: sectionColor,
      onTap: () => widget.engine.recordSection(widget.slotId),
    );
    return Row(
      children: [
        if (showSectionRec) ...[
          SizedBox(width: height + 12, child: main),
          const SizedBox(width: 8),
          Expanded(child: sectionRecButton),
        ] else
          Expanded(child: main),
        const SizedBox(width: 8),
        stop,
        const SizedBox(width: 8),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 190),
          child: clear,
        ),
      ],
    );
  }
}

/// One button of the pedal: an icon and its action's name. The main one
/// ([emphasis]) glows in the colour of what it does next.
class _PedalButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final double height;
  final bool emphasis;
  final bool warning;

  /// Whether the button shows its icon alone, its label as a tooltip.
  final bool iconOnly;

  /// Colour of the section the button records, shown as a small square
  /// before its label; null for none.
  final Color? badge;

  final VoidCallback? onTap;

  const _PedalButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.height,
    required this.onTap,
    this.emphasis = false,
    this.warning = false,
    this.iconOnly = false,
    this.badge,
  });

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final lit = emphasis || warning;
    final button = Opacity(
      opacity: enabled ? 1 : 0.4,
      child: Material(
        color: lit ? color.withValues(alpha: 0.16) : const Color(0xFF20202A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(
            color: lit ? color : const Color(0xFF363644),
            width: emphasis ? 1.5 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Container(
            height: height,
            constraints: BoxConstraints(minWidth: iconOnly ? height : 0),
            padding: EdgeInsets.symmetric(
              horizontal: iconOnly ? 0 : (emphasis ? 20 : 14),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: emphasis ? 22 : 20, color: color),
                if (!iconOnly) ...[
                const SizedBox(width: 8),
                if (badge != null) ...[
                  _SectionBadge(color: badge!),
                  const SizedBox(width: 6),
                ],
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: emphasis
                          ? Colors.white
                          : (warning ? const Color(0xFFFECACA) : const Color(0xFFD6D6E0)),
                      fontSize: emphasis ? 15 : 13,
                      fontWeight: emphasis ? FontWeight.bold : FontWeight.w600,
                    ),
                  ),
                ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
    return iconOnly ? Tooltip(message: label, child: button) : button;
  }
}

/// A section's colour as a small rounded square, as in the song form.
class _SectionBadge extends StatelessWidget {
  final Color color;

  const _SectionBadge({required this.color});

  @override
  Widget build(BuildContext context) => Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(2),
        ),
      );
}

// ── Recording settings ────────────────────────────────────────────────────────

/// What the next take records: every instrument or one, a free loop or a
/// section of the song (with a song form), and the grid its notes snap to.
class _RecordSettings extends StatelessWidget {
  final String slotId;
  final LooperSession session;
  final LooperEngine engine;
  final GFPanelMetrics metrics;
  final AppLocalizations l10n;

  const _RecordSettings({
    required this.slotId,
    required this.session,
    required this.engine,
    required this.metrics,
    required this.l10n,
  });

  @override
  Widget build(BuildContext context) {
    final rack = context.watch<RackState>();
    final m = metrics;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Table(
          columnWidths: const {
            0: IntrinsicColumnWidth(),
            1: FlexColumnWidth(),
          },
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          children: [
            _menuRow(l10n.looperInstrumentsLabel, _instrumentMenu(rack)),
            if (engine.sectionsActive)
              _menuRow(l10n.looperSectionLabel, _sectionMenu()),
          ],
        ),
        if (engine.sectionsActive && session.noBlockAhead) ...[
          const SizedBox(height: 6),
          Text(
            l10n.looperWarnNoBlockAhead,
            style: const TextStyle(color: _kArmedColor, fontSize: 12),
          ),
        ],
        SizedBox(height: m.partGap),
        GFSegmentedChoice(
          label: l10n.looperQuantizeLabel,
          options: [
            for (final q in LoopQuantize.values)
              q == LoopQuantize.off ? l10n.looperQuantizeNone : q.label,
          ],
          selectedIndex: session.quantize.index,
          segmentHeight: m.segmentHeight,
          onChanged: (i) => engine.setQuantize(slotId, LoopQuantize.values[i]),
        ),
        const SizedBox(height: 6),
        Text(
          l10n.looperQuantizeCaption,
          style: TextStyle(
            color: const Color(0xFF9D9DB0),
            fontSize: m.labelFont,
            height: 1.45,
          ),
        ),
      ],
    );
  }

  /// One line of the table: the label on the left, right-aligned, then its
  /// menu — so two menus line up, as in every module.
  TableRow _menuRow(String label, Widget menu) {
    return TableRow(
      children: [
        Padding(
          padding: const EdgeInsets.only(right: 10, top: 4, bottom: 4),
          child: Text(
            label,
            textAlign: TextAlign.right,
            style: TextStyle(
              color: const Color(0xFFB9B9C8),
              fontSize: metrics.labelFont,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: menu,
        ),
      ],
    );
  }

  /// Every instrument, or one alone.
  Widget _instrumentMenu(RackState rack) {
    final instruments = rack.loopableInstruments;
    final index =
        instruments.indexWhere((p) => p.id == session.recordSourceFilter);
    return GFDropdownSelector(
      label: '',
      options: [
        l10n.looperRecordAll,
        for (final p in instruments) looperInstrumentLabel(l10n, p),
      ],
      selectedIndex: index + 1,
      onChanged: (i) => engine.setRecordSourceFilter(
        slotId,
        i == 0 ? null : instruments[i - 1].id,
      ),
    );
  }

  /// A free loop, whichever block comes next, or one section of the song.
  Widget _sectionMenu() {
    final kinds = engine.song?.kinds ?? const <DrumBlockKind>[];
    final selected = session.recordFree
        ? 0
        : session.recordKind == null
            ? 1
            : 2 + kinds.indexOf(session.recordKind!);
    return GFDropdownSelector(
      label: '',
      options: [
        l10n.looperSectionFree,
        l10n.looperSectionNext,
        for (final kind in kinds) looperSectionName(l10n, kind),
      ],
      selectedIndex: selected.clamp(0, kinds.length + 1),
      onChanged: (i) {
        if (i == 0) {
          engine.setRecordTarget(slotId, free: true);
        } else {
          engine.setRecordTarget(
            slotId,
            free: false,
            kind: i == 1 ? null : kinds[i - 2],
          );
        }
      },
    );
  }
}

// ── Track list ────────────────────────────────────────────────────────────────

/// The tracks, grouped by section in the song's order, each group under a
/// heading in its colour saying when it plays.
class _TrackList extends StatefulWidget {
  final String slotId;
  final List<LoopTrack> tracks;
  final LooperEngine engine;
  final GFPanelMetrics metrics;
  final double width;
  final AppLocalizations l10n;

  const _TrackList({
    required this.slotId,
    required this.tracks,
    required this.engine,
    required this.metrics,
    required this.width,
    required this.l10n,
  });

  @override
  State<_TrackList> createState() => _TrackListState();
}

/// Remembers which track a phone shows unfolded: one at a time, so a long
/// list stays short.
class _TrackListState extends State<_TrackList> {
  /// Id of the track whose settings a phone shows, or null when all are
  /// folded.
  String? _unfolded;

  /// Unfolds [trackId], or folds it when it already is.
  void _toggle(String trackId) =>
      setState(() => _unfolded = _unfolded == trackId ? null : trackId);

  @override
  Widget build(BuildContext context) {
    final tracks = widget.tracks;
    final metrics = widget.metrics;
    final l10n = widget.l10n;
    if (tracks.isEmpty) {
      return Text(
        l10n.looperBackNoTracks,
        style: TextStyle(
          color: const Color(0xFF8E8EA2),
          fontSize: metrics.labelFont,
          height: 1.45,
        ),
      );
    }
    final children = <Widget>[];
    DrumBlockKind? group;
    var first = true;
    for (final track in tracks) {
      if (first || track.section != group) {
        if (!first) children.add(const SizedBox(height: 6));
        children.add(_GroupHeading(section: track.section, l10n: l10n));
        group = track.section;
        first = false;
      }
      children.add(const SizedBox(height: 6));
      children.add(_TrackRow(
        slotId: widget.slotId,
        track: track,
        engine: widget.engine,
        metrics: metrics,
        layout: !metrics.wide
            ? _TrackLayout.stacked
            : widget.width >= _kTrackRowOneLine
                ? _TrackLayout.oneLine
                : _TrackLayout.twoLines,
        unfolded: _unfolded == track.id,
        onToggleUnfolded: () => _toggle(track.id),
        l10n: l10n,
      ));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: children,
    );
  }
}

/// A group's heading: its section's colour and name, and when it plays.
class _GroupHeading extends StatelessWidget {
  final DrumBlockKind? section;
  final AppLocalizations l10n;

  const _GroupHeading({required this.section, required this.l10n});

  @override
  Widget build(BuildContext context) {
    final kind = section;
    final color = kind == null ? const Color(0xFFB9B9C8) : blockColor(kind);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: kind == null ? null : color,
              border: kind == null
                  ? Border.all(color: const Color(0xFF8E8EA2), width: 1.5)
                  : null,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            looperSectionName(l10n, kind),
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              kind == null
                  ? l10n.looperGroupFree
                  : l10n.looperGroupSection(
                      looperSectionName(l10n, kind).toLowerCase()),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Color(0xFF6E6E82), fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}

/// One recorded loop: its instrument, its bars with the one playing lit,
/// and its controls, arranged by [layout].
class _TrackRow extends StatelessWidget {
  final String slotId;
  final LoopTrack track;
  final LooperEngine engine;
  final GFPanelMetrics metrics;
  final _TrackLayout layout;

  /// On a phone, whether the row shows reverse, speed, volume and delete
  /// under its summary line.
  final bool unfolded;

  /// Folds or unfolds the row on a phone.
  final VoidCallback onToggleUnfolded;

  final AppLocalizations l10n;

  const _TrackRow({
    required this.slotId,
    required this.track,
    required this.engine,
    required this.metrics,
    required this.layout,
    required this.unfolded,
    required this.onToggleUnfolded,
    required this.l10n,
  });

  @override
  Widget build(BuildContext context) {
    final source = _TrackSourceButton(
      slotId: slotId,
      track: track,
      engine: engine,
      l10n: l10n,
      showChannel: layout != _TrackLayout.stacked || unfolded,
    );
    final bars = _BarStrip(
      track: track,
      barCount: track.barCount(engine.beatsPerBar),
      currentBar: engine.currentPlaybackBarForTrack(slotId, track),
      l10n: l10n,
    );
    final volume = _VolumeControl(
      slotId: slotId,
      track: track,
      engine: engine,
      l10n: l10n,
      expand: layout == _TrackLayout.stacked,
    );
    final delete = IconButton(
      tooltip: l10n.looperTrackDelete,
      onPressed: () => engine.removeTrack(slotId, track.id),
      icon: const Icon(Icons.delete_outline, size: 20, color: Color(0xFF9D9DB0)),
    );
    return Opacity(
      opacity: track.muted ? 0.6 : 1,
      child: Container(
        padding: switch (layout) {
          _TrackLayout.oneLine => const EdgeInsets.fromLTRB(10, 6, 4, 6),
          _TrackLayout.twoLines => const EdgeInsets.fromLTRB(10, 8, 4, 10),
          _TrackLayout.stacked => const EdgeInsets.fromLTRB(10, 6, 4, 8),
        },
        decoration: BoxDecoration(
          color: const Color(0xFF1A1A22),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFF2A2A36)),
        ),
        child: switch (layout) {
          _TrackLayout.oneLine => Row(
              children: [
                SizedBox(width: 190, child: source),
                const SizedBox(width: 14),
                Expanded(child: bars),
                const SizedBox(width: 14),
                volume,
                const SizedBox(width: 10),
                ..._toggles(),
                delete,
              ],
            ),
          _TrackLayout.twoLines => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    SizedBox(width: 190, child: source),
                    const SizedBox(width: 14),
                    Expanded(child: bars),
                    delete,
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    ..._toggles(),
                    const Spacer(),
                    volume,
                    const SizedBox(width: 8),
                  ],
                ),
              ],
            ),
          _TrackLayout.stacked => _phoneLayout(source, bars, volume, delete),
        },
      ),
    );
  }

  /// A phone's row: the instrument, Mute and the fold arrow, then the bars
  /// and what differs from the defaults; unfolded, reverse, speed, delete
  /// and volume under them.
  Widget _phoneLayout(
    Widget source,
    Widget bars,
    Widget volume,
    Widget delete,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(child: source),
            const SizedBox(width: 8),
            SizedBox(width: 84, child: _muteToggle(36)),
            IconButton(
              tooltip: unfolded ? l10n.looperTrackFold : l10n.looperTrackUnfold,
              onPressed: onToggleUnfolded,
              // As tall as the Mute pad, not Material's 48 px, so the row
              // stays one pad high.
              constraints: const BoxConstraints.tightFor(width: 40, height: 36),
              padding: EdgeInsets.zero,
              icon: Icon(
                unfolded ? Icons.expand_less : Icons.expand_more,
                color: const Color(0xFF9D9DB0),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        // Indented past the section stripe, under the instrument's name.
        Padding(
          padding: const EdgeInsets.only(left: 14, right: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: bars),
              if (!unfolded) ..._summary(),
            ],
          ),
        ),
        if (unfolded) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _reverseToggle(40)),
              const SizedBox(width: 8),
              SizedBox(width: 132, child: _speedChoice(40)),
              delete,
            ],
          ),
          const SizedBox(height: 4),
          volume,
        ],
      ],
    );
  }

  /// What a folded phone row would otherwise hide, shown only when it
  /// differs from a fresh track: reversed, its speed, its volume.
  List<Widget> _summary() {
    final chips = <Widget>[
      if (track.reversed)
        Tooltip(
          message: l10n.looperReverse,
          child: const Icon(Icons.swap_horiz, size: 16, color: Color(0xFFC084FC)),
        ),
      if (track.speed != LoopTrackSpeed.normal)
        _SummaryText(
          track.speed == LoopTrackSpeed.half
              ? l10n.looperHalfSpeed
              : l10n.looperDoubleSpeed,
        ),
      if (track.volumeScale < 0.995)
        _SummaryText('${(track.volumeScale * 100).round()} %'),
    ];
    return [
      for (final chip in chips) ...[const SizedBox(width: 10), chip],
    ];
  }

  /// Mute, reverse and speed, each at a fixed width so the rows line up.
  List<Widget> _toggles() {
    final h = metrics.segmentHeight;
    return [
      SizedBox(width: 96, child: _muteToggle(h)),
      const SizedBox(width: 6),
      SizedBox(width: 122, child: _reverseToggle(h)),
      const SizedBox(width: 8),
      SizedBox(width: 120, child: _speedChoice(h)),
    ];
  }

  /// Silences the track, keeping it in its place.
  Widget _muteToggle(double height) => GFPadToggle(
        value: track.muted,
        label: l10n.looperMute,
        minHeight: height,
        onChanged: (_) => engine.toggleMute(slotId, track.id),
      );

  /// Plays the track backwards.
  Widget _reverseToggle(double height) => GFPadToggle(
        value: track.reversed,
        label: l10n.looperReverse,
        minHeight: height,
        accent: const Color(0xFFC084FC),
        onChanged: (_) => engine.toggleReverse(slotId, track.id),
      );

  /// Half, normal or double speed.
  Widget _speedChoice(double height) => GFSegmentedChoice(
        options: [
          l10n.looperHalfSpeed,
          l10n.looperNormalSpeed,
          l10n.looperDoubleSpeed,
        ],
        selectedIndex: LoopTrackSpeed.values.indexOf(track.speed),
        segmentHeight: height,
        onChanged: (i) =>
            engine.setSpeed(slotId, track.id, LoopTrackSpeed.values[i]),
      );
}

/// A short value in a folded phone row's summary, such as a speed or a
/// volume.
class _SummaryText extends StatelessWidget {
  final String text;

  const _SummaryText(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Text(
        text,
        style: const TextStyle(
          color: Color(0xFFB9B9C8),
          fontSize: 12,
          fontWeight: FontWeight.w600,
          fontFeatures: [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

/// The instrument a track plays on, by name and channel, with its section's
/// stripe. Tapping it moves the track to another instrument. A track whose
/// instrument was removed says so, and stays silent until moved.
class _TrackSourceButton extends StatelessWidget {
  final String slotId;
  final LoopTrack track;
  final LooperEngine engine;
  final AppLocalizations l10n;

  /// Whether the channel shows under the name; a folded phone row leaves
  /// it out to stay on one line.
  final bool showChannel;

  const _TrackSourceButton({
    required this.slotId,
    required this.track,
    required this.engine,
    required this.l10n,
    this.showChannel = true,
  });

  @override
  Widget build(BuildContext context) {
    final rack = context.watch<RackState>();
    final instruments = rack.loopableInstruments;
    final slot = rack.plugins
        .where((p) => p.id == track.sourceSlotId)
        .firstOrNull;
    final orphan = slot == null;
    return PopupMenuButton<String>(
      tooltip: l10n.looperTrackPlaysOnTooltip,
      onSelected: (id) => engine.setTrackSource(slotId, track.id, id),
      itemBuilder: (_) => [
        for (final p in instruments)
          CheckedPopupMenuItem(
            value: p.id,
            checked: p.id == slot?.id,
            child: Text(looperInstrumentLabel(l10n, p)),
          ),
      ],
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: showChannel ? 40 : 36),
        child: Row(
          children: [
            _SectionStripe(
              section: track.section,
              l10n: l10n,
              height: showChannel ? 32 : 20,
            ),
            const SizedBox(width: 10),
            if (orphan) ...[
              const Icon(Icons.warning_amber_rounded,
                  size: 16, color: _kArmedColor),
              const SizedBox(width: 6),
            ],
            Flexible(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    orphan
                        ? l10n.looperNoInstrument
                        : looperInstrumentName(l10n, slot),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: orphan ? _kArmedColor : const Color(0xFFECECF3),
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (!orphan && showChannel)
                    Text(
                      l10n.looperChannelCaption(slot.midiChannel),
                      style: const TextStyle(
                        color: Color(0xFF8E8EA2),
                        fontSize: 11,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.arrow_drop_down, size: 18, color: Color(0xFF8E8EA2)),
          ],
        ),
      ),
    );
  }
}

/// A thin bar in the colour of a loop's section (as in the song-form
/// card), or a hollow one for a free loop, with the section as tooltip.
class _SectionStripe extends StatelessWidget {
  final DrumBlockKind? section;
  final AppLocalizations l10n;

  /// As tall as the name it stands beside: one line or two.
  final double height;

  const _SectionStripe({
    required this.section,
    required this.l10n,
    this.height = 32,
  });

  @override
  Widget build(BuildContext context) {
    final kind = section;
    return Tooltip(
      message: kind == null
          ? l10n.looperTrackFree
          : looperSectionName(l10n, kind),
      child: Container(
        width: 4,
        height: height,
        decoration: BoxDecoration(
          color: kind == null ? null : blockColor(kind),
          border: kind == null ? Border.all(color: Colors.white38) : null,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}

/// [tracks] in the order of the song: free loops first, then each section
/// in the order of [DrumBlockKind]; recording order within each.
List<LoopTrack> _inSongOrder(List<LoopTrack> tracks) {
  int rank(LoopTrack t) => t.section == null ? -1 : t.section!.index;
  // List.sort is not stable: the recording index breaks ties.
  final indexed = [for (var i = 0; i < tracks.length; i++) (i, tracks[i])];
  indexed.sort((a, b) {
    final bySection = rank(a.$2).compareTo(rank(b.$2));
    return bySection != 0 ? bySection : a.$1.compareTo(b.$1);
  });
  return [for (final e in indexed) e.$2];
}

// ── Bar strip ────────────────────────────────────────────────────────────────

/// A loop's bars as numbered cells, wrapping onto more lines when there are
/// many, the one playing lit. Not a scrolling list: card rows measure their
/// content's height, which a list cannot give.
class _BarStrip extends StatelessWidget {
  final LoopTrack track;

  /// Total number of bars in this track (derived from loop length and time
  /// signature).
  final int barCount;

  /// 0-based index of the bar currently being played back, or null when not
  /// playing (idle / recording without playback).
  final int? currentBar;

  final AppLocalizations l10n;

  const _BarStrip({
    required this.track,
    required this.barCount,
    required this.currentBar,
    required this.l10n,
  });

  @override
  Widget build(BuildContext context) {
    // During recording the track has no length yet. Show a placeholder.
    if (barCount == 0) {
      return Text(
        track.lengthInBeats == null ? '…' : '—',
        style: const TextStyle(color: Colors.white38, fontSize: 12),
      );
    }
    return Wrap(
      spacing: 3,
      runSpacing: 3,
      children: [
        for (var bar = 0; bar < barCount; bar++)
          _BarCell(
            barIndex: bar,
            isPlaying: bar == currentBar,
            l10n: l10n,
          ),
      ],
    );
  }
}

/// A single bar-number cell in the bar strip, lit green while the looper's
/// playhead is inside it.
class _BarCell extends StatelessWidget {
  final int barIndex;
  final bool isPlaying;
  final AppLocalizations l10n;

  const _BarCell({
    required this.barIndex,
    required this.isPlaying,
    required this.l10n,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: l10n.looperBar(barIndex + 1),
      child: Container(
        width: 30,
        height: 24,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isPlaying
              ? _kLcdText.withValues(alpha: 0.18)
              : Colors.white.withValues(alpha: 0.03),
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: isPlaying ? _kLcdText : const Color(0xFF2E2E3A),
            width: isPlaying ? 1.5 : 1.0,
          ),
          boxShadow: isPlaying
              ? [
                  BoxShadow(
                    color: _kLcdText.withValues(alpha: 0.35),
                    blurRadius: 6,
                    spreadRadius: 1,
                  ),
                ]
              : null,
        ),
        child: Text(
          '${barIndex + 1}',
          style: TextStyle(
            color: isPlaying ? _kLcdText : const Color(0xFF6E6E82),
            fontSize: 11,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}

// ── Track volume ──────────────────────────────────────────────────────────────

/// A track's volume: a slider and its value in percent. The value maps to
/// [LoopTrack.volumeScale] (0.0–1.0), applied as a velocity multiplier
/// during playback.
class _VolumeControl extends StatelessWidget {
  final String slotId;
  final LoopTrack track;
  final LooperEngine engine;
  final AppLocalizations l10n;

  /// Whether the slider takes the row's whole width (phone).
  final bool expand;

  const _VolumeControl({
    required this.slotId,
    required this.track,
    required this.engine,
    required this.l10n,
    this.expand = false,
  });

  @override
  Widget build(BuildContext context) {
    final pct = (track.volumeScale * 100).round();
    final slider = SliderTheme(
      data: SliderThemeData(
        trackHeight: 4,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
        activeTrackColor: _kLcdText,
        inactiveTrackColor: const Color(0xFF2E2E3A),
        thumbColor: _kLcdText,
        overlayColor: _kLcdText.withValues(alpha: 0.15),
      ),
      child: Slider(
        value: track.volumeScale,
        semanticFormatterCallback: (v) => '${(v * 100).round()} %',
        onChanged: (v) => engine.setVolume(slotId, track.id, v),
      ),
    );
    return Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      children: [
        Text(
          l10n.looperVolume,
          style: const TextStyle(color: Color(0xFF9D9DB0), fontSize: 12),
        ),
        if (expand)
          Expanded(child: slider)
        else
          SizedBox(width: 110, height: 32, child: slider),
        SizedBox(
          width: 40,
          child: Text(
            '$pct %',
            textAlign: TextAlign.right,
            style: const TextStyle(
              color: Color(0xFFD6D6E0),
              fontSize: 12,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }
}

// ── Transport strip ───────────────────────────────────────────────────────────

/// The main control row: LOOP button · STOP · CLEAR + state LCD.
///
/// The LOOP button is the single-action control, mirroring a hardware looper
/// pedal.  Its icon and colour reflect the *next* action:
///
/// | State              | Icon         | Colour  | Press effect          |
/// |--------------------|--------------|---------|------------------------|
/// | idle               | ● record     | red     | arm / start recording  |
/// | armed              | ● record     | yellow  | cancel arm             |
/// | recording          | ■ stop       | red     | stop → waitingForBar   |
/// | waitingForBar      | ■ stop       | yellow  | cancel → idle          |
/// | playing            | ◎ layers     | amber   | queue overdub          |
/// | waitingForOverdub  | ◎ layers     | amber   | cancel overdub queue   |
/// | overdubbing        | ■ stop       | amber   | stop overdub → playing |
class _TransportStrip extends StatelessWidget {
  final String slotId;
  final LooperState state;

  /// True when the session has at least one completed, non-empty track.
  /// Used to show a play button instead of a record button when idle with
  /// existing content (e.g. after stop or after a project reload).
  final bool hasContent;

  /// Slot-level quantize grid: applies to every new recording pass.
  final LoopQuantize quantize;

  /// Whether the next pass records a section of the song form, which
  /// changes what pressing the button while playing does.
  final bool sectionMode;

  /// The section a section pass waits for or records, for the LCD.
  final DrumBlockKind? section;

  final LooperEngine engine;
  final AppLocalizations l10n;

  const _TransportStrip({
    super.key,
    required this.slotId,
    required this.state,
    required this.hasContent,
    required this.quantize,
    required this.engine,
    required this.l10n,
    this.sectionMode = false,
    this.section,
  });

  /// The strip of [slotId]'s looper, read from its [session].
  factory _TransportStrip.of(
    String slotId,
    LooperSession? session,
    LooperEngine engine,
    AppLocalizations l10n, {
    Key? key,
  }) {
    return _TransportStrip(
      key: key,
      slotId: slotId,
      state: session?.state ?? LooperState.idle,
      hasContent: session?.tracks
              .any((t) => t.lengthInBeats != null && t.events.isNotEmpty) ??
          false,
      quantize: session?.quantize ?? LoopQuantize.off,
      engine: engine,
      l10n: l10n,
      sectionMode: session != null && engine.recordsSections(session),
      section: session?.passBlock?.kind,
    );
  }

  @override
  Widget build(BuildContext context) {
    final (loopIcon, loopColor, loopActive, loopTooltip) = _loopButtonProps();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          // Single LOOP button — the only recording/playback control.
          _TransportButton(
            icon: loopIcon,
            color: loopColor,
            active: loopActive,
            tooltip: loopTooltip,
            onTap: () => engine.looperButtonPress(slotId),
          ),
          const SizedBox(width: 6),

          // STOP — always available; stops playback without clearing tracks.
          _TransportButton(
            icon: Icons.stop,
            color: Colors.white70,
            active: false,
            tooltip: l10n.looperStop,
            onTap: () => engine.stopPressed(slotId),
          ),
          const SizedBox(width: 6),

          // CLEAR — erases all tracks and resets to idle.
          _TransportButton(
            icon: Icons.delete_outline,
            color: Colors.white54,
            active: false,
            tooltip: l10n.looperClear,
            onTap: () => engine.clearAll(slotId),
          ),
          const SizedBox(width: 10),

          // Quantize chip — slot-level grid applied to every new recording pass.
          _QuantizeChip(
            slotId: slotId,
            quantize: quantize,
            engine: engine,
            l10n: l10n,
          ),


          const Spacer(),

          // State LCD badge.
          _StateLcd(state: state, section: section, l10n: l10n),
        ],
      ),
    );
  }

  /// Returns (icon, color, active, tooltip) for the LOOP button given [state].
  ///
  /// Icon intent: shows what pressing the button will DO next.
  ///   ● record     — press to start recording
  ///   ► play       — press to stop recording and begin playback
  ///   ◎ overdub    — press to queue (or cancel) an overdub layer
  ///   ■ stop       — press to abort the current overdub early
  (IconData, Color, bool, String) _loopButtonProps() => switch (state) {
        // Idle: two sub-cases based on whether tracks exist.
        //   • No tracks → record button (red): press to start recording.
        //   • Has tracks → play button (green): press to resume at bar 1.
        LooperState.idle => hasContent
            ? (Icons.play_circle, _kPlayColor, false, l10n.looperPlay)
            : (
                Icons.fiber_manual_record,
                _kRecColor,
                false,
                l10n.looperRecord,
              ),
        // Armed, waiting for transport — press to cancel.
        LooperState.armed => (
            Icons.fiber_manual_record,
            _kArmedColor,
            true,
            l10n.looperRecord,
          ),
        // Waiting for the next bar-1 downbeat to start recording — press to
        // cancel.  Same visual as armed (pulsing record icon, armed colour).
        LooperState.waitingToRecord => (
            Icons.fiber_manual_record,
            _kArmedColor,
            true,
            l10n.looperRecord,
          ),
        // Recording — press to stop recording and start playback.
        // play_circle communicates the outcome (playback will begin).
        LooperState.recording => (
            Icons.play_circle,
            _kRecColor,
            true,
            l10n.looperPlay,
          ),
        // First recording done; syncing to bar 1 — same icon, armed colour.
        LooperState.waitingForBar => (
            Icons.play_circle,
            _kArmedColor,
            true,
            l10n.looperPlay,
          ),
        // Playing cleanly. Free mode: press to queue an overdub at the next
        // loop end. Section mode: press to record the next chosen section.
        LooperState.playing => sectionMode
            ? (Icons.fiber_manual_record, _kRecColor, false, l10n.looperRecord)
            : (Icons.layers, _kOdColor, false, l10n.looperOverdub),
        // Overdub queued, still playing — press to cancel the queue.
        LooperState.waitingForOverdub => (
            Icons.layers,
            _kOdColor,
            true,
            l10n.looperOverdub,
          ),
        // Overdubbing — press to abort early (auto-stops at loop end anyway).
        LooperState.overdubbing => (
            Icons.stop,
            _kOdColor,
            true,
            l10n.looperStop,
          ),
        // Waiting for the section's next block — press to cancel.
        LooperState.waitingForSection => (
            Icons.fiber_manual_record,
            _kArmedColor,
            true,
            l10n.looperRecord,
          ),
        // Recording a whole block — ends on its own; press to end it now.
        LooperState.recordingSection => (
            Icons.stop,
            _kRecColor,
            true,
            l10n.looperStop,
          ),
      };
}

// ── Transport button ──────────────────────────────────────────────────────────

/// A single square transport button with glow when active.
class _TransportButton extends StatelessWidget {
  final IconData icon;
  final Color color;
  final bool active;
  final String tooltip;
  final VoidCallback onTap;

  const _TransportButton({
    required this.icon,
    required this.color,
    required this.active,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: active
                ? color.withValues(alpha: 0.22)
                : _kPanel,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: active ? color : _kBorder,
              width: active ? 1.5 : 1,
            ),
            boxShadow: active
                ? [
                    BoxShadow(
                      color: color.withValues(alpha: 0.4),
                      blurRadius: 8,
                      spreadRadius: 1,
                    )
                  ]
                : null,
          ),
          child: Icon(icon, size: 18, color: active ? color : Colors.white60),
        ),
      ),
    );
  }
}

// ── State LCD ─────────────────────────────────────────────────────────────────

/// LCD-style badge showing the current looper state text.
class _StateLcd extends StatelessWidget {
  final LooperState state;

  /// The section a section pass waits for or records.
  final DrumBlockKind? section;

  final AppLocalizations l10n;

  const _StateLcd({required this.state, required this.l10n, this.section});

  @override
  Widget build(BuildContext context) {
    final (label, color) = _labelAndColor(state, l10n);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: _kLcdBg,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.2,
          fontFamily: 'monospace',
        ),
      ),
    );
  }

  /// Maps [LooperState] to a display label and accent colour.
  (String, Color) _labelAndColor(LooperState state, AppLocalizations l10n) =>
      switch (state) {
        LooperState.idle => (l10n.looperStatusIdle, Colors.white54),
        LooperState.armed => (l10n.looperArmed.toUpperCase(), _kArmedColor),
        LooperState.waitingToRecord =>
          (l10n.looperWaitingForBar.toUpperCase(), _kArmedColor),
        LooperState.recording => (l10n.looperRecord.toUpperCase(), _kRecColor),
        LooperState.waitingForBar =>
          (l10n.looperWaitingForBar.toUpperCase(), _kArmedColor),
        LooperState.playing => (l10n.looperPlay.toUpperCase(), _kPlayColor),
        LooperState.waitingForOverdub =>
          (l10n.looperWaitingForOverdub.toUpperCase(), _kOdColor),
        LooperState.overdubbing =>
          (l10n.looperOverdub.toUpperCase(), _kOdColor),
        LooperState.waitingForSection =>
          (l10n.looperLcdWaitSection(_sectionUpper(l10n)), _kArmedColor),
        LooperState.recordingSection =>
          (l10n.looperLcdRecSection(_sectionUpper(l10n)), _kRecColor),
      };

  /// The section's name in capitals, as LCD text.
  String _sectionUpper(AppLocalizations l10n) =>
      looperSectionName(l10n, section).toUpperCase();
}

// ── Quantize chip ─────────────────────────────────────────────────────────────

/// Slot-level quantize chip shown in the transport strip.
///
/// Tapping cycles the slot's recording-quantize grid through the
/// [LoopQuantize] sequence: off → 1/4 → 1/8 → 1/16 → 1/32 → off → …
///
/// The selected grid is applied to **every new recording pass** for this slot
/// (first-pass and overdubs).  Snapping happens at record-stop time, so the
/// user sets this once before recording and the notes are committed to the
/// nearest grid line when they press stop.
///
/// When [LoopQuantize.off] the chip is dimmed (no snapping).  Otherwise it
/// glows amber to indicate that the next recording pass will be quantized.
class _QuantizeChip extends StatelessWidget {
  final String slotId;
  final LoopQuantize quantize;
  final LooperEngine engine;
  final AppLocalizations l10n;

  const _QuantizeChip({
    required this.slotId,
    required this.quantize,
    required this.engine,
    required this.l10n,
  });

  /// The quantize setting as shown on the chip: the grid ("1/8"), or the
  /// translated word for off.
  String _quantizeLabel() =>
      quantize == LoopQuantize.off ? l10n.looperQuantizeOff : quantize.label;

  @override
  Widget build(BuildContext context) {
    final active = quantize != LoopQuantize.off;
    const activeColor = _kOdColor;

    return Tooltip(
      message: '${l10n.looperQuantize}: ${_quantizeLabel()}',
      child: GestureDetector(
        onTap: () => engine.setQuantize(slotId, quantize.next),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          decoration: BoxDecoration(
            color: active ? activeColor.withValues(alpha: 0.18) : _kPanel,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color: active ? activeColor.withValues(alpha: 0.7) : _kBorder,
            ),
          ),
          child: Text(
            'Q:${_quantizeLabel()}',
            style: TextStyle(
              color: active ? activeColor : Colors.white60,
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }
}

// ── Pinned looper bar ─────────────────────────────────────────────────────────

/// A compact one-liner control strip rendered just below the transport bar.
///
/// It surfaces the looper's LOOP / STOP / CLEAR actions, the quantize chip
/// and the state LCD on a single row, so the looper stays in reach anywhere
/// in the rack. It shows up on its own whenever the looper's front-panel
/// controls are not on screen: scrolled past (the looper sits at the top of
/// the rack, so that is as soon as the rack scrolls down), or not built at
/// all (patch view, module drag). There is nothing to switch on.
///
/// Place this widget between [TransportBar] and the rack list in the screen
/// scaffold.
class PinnedLooperBar extends StatefulWidget {
  /// The rack's scroll controller: the bar re-checks on every scroll.
  final ScrollController scrollController;

  /// Fires when the rack flips between front and patch view, which builds
  /// or removes the looper's front panel.
  final Listenable viewChanges;

  /// Creates the bar, following [scrollController] and [viewChanges].
  const PinnedLooperBar({
    super.key,
    required this.scrollController,
    required this.viewChanges,
  });

  @override
  State<PinnedLooperBar> createState() => _PinnedLooperBarState();
}

class _PinnedLooperBarState extends State<PinnedLooperBar> {
  /// Whether the looper's own front-panel controls are visible right now.
  bool _frontStripVisible = true;

  /// Scrolls and view flips, merged: both can hide or reveal the strip.
  late Listenable _triggers;

  @override
  void initState() {
    super.initState();
    _listen();
  }

  @override
  void didUpdateWidget(PinnedLooperBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scrollController == widget.scrollController &&
        oldWidget.viewChanges == widget.viewChanges) {
      return;
    }
    _triggers.removeListener(_scheduleCheck);
    _listen();
  }

  @override
  void dispose() {
    _triggers.removeListener(_scheduleCheck);
    super.dispose();
  }

  /// Starts following scrolls and view flips.
  void _listen() {
    _triggers = Listenable.merge([widget.scrollController, widget.viewChanges])
      ..addListener(_scheduleCheck);
  }

  /// Checks after the frame, once the rack has laid out its new position.
  void _scheduleCheck() {
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
  }

  /// Updates [_frontStripVisible] from where the strip is drawn.
  void _check() {
    if (!mounted) return;
    final visible = _isFrontStripOnScreen();
    if (visible != _frontStripVisible) {
      setState(() => _frontStripVisible = visible);
    }
  }

  /// Whether the looper's front transport strip is built and at least partly
  /// inside the rack's visible area.
  ///
  /// Measured against the scroll view itself, not the screen: showing this
  /// bar pushes the rack down, and both move together, so the answer does
  /// not flip back and forth when the bar appears.
  bool _isFrontStripOnScreen() {
    final stripContext = looperFrontStripKey.currentContext;
    final strip = stripContext?.findRenderObject();
    if (stripContext == null || strip is! RenderBox || !strip.attached) {
      return false; // not built: patch view, drag, or scrolled far away
    }
    final viewport = Scrollable.maybeOf(stripContext)?.context.findRenderObject();
    if (viewport is! RenderBox) return true;
    final top = strip.localToGlobal(Offset.zero, ancestor: viewport).dy;
    final bottom = top + strip.size.height;
    // Hidden once it is entirely above (or below) the visible area.
    return bottom > 0 && top < viewport.size.height;
  }

  @override
  Widget build(BuildContext context) {
    final rack = context.watch<RackState>();
    final engine = context.watch<LooperEngine>();
    final l10n = AppLocalizations.of(context)!;
    // A rack change (looper added, removed, panel resized) can move the
    // strip without a scroll.
    _scheduleCheck();

    final looper = rack.plugins.whereType<LooperPluginInstance>().firstOrNull;
    final show = looper != null && !_frontStripVisible;
    return AnimatedSize(
      duration: const Duration(milliseconds: 150),
      curve: Curves.easeOut,
      child: show
          ? Container(
              color: _kBg,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Divider(height: 1, color: _kBorder),
                  _PinnedLooperRow(plugin: looper, engine: engine, l10n: l10n),
                ],
              ),
            )
          : const SizedBox(width: double.infinity),
    );
  }
}

/// One compact row inside [PinnedLooperBar] for a single looper slot.
///
/// Shows: slot name · LOOP · STOP · CLEAR · Q chip · state LCD.
class _PinnedLooperRow extends StatelessWidget {
  final LooperPluginInstance plugin;
  final LooperEngine engine;
  final AppLocalizations l10n;

  const _PinnedLooperRow({
    required this.plugin,
    required this.engine,
    required this.l10n,
  });

  @override
  Widget build(BuildContext context) {
    final session = engine.session(plugin.id);

    // Reuse the same button-property logic from _TransportStrip.
    final strip = _TransportStrip.of(plugin.id, session, engine, l10n);
    // The section the song is in, so the looper reads like the song.
    final spot = engine.currentSpot;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        children: [
          // Slot name label — or, with a song form, the section playing.
          Text(
            spot == null
                ? plugin.shownName
                : looperSectionName(l10n, spot.kind).toUpperCase(),
            style: TextStyle(
              color: spot == null ? _kLcdText : blockColor(spot.kind),
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(width: 10),
          const VerticalDivider(width: 1, color: _kBorder),
          const SizedBox(width: 10),

          // Compact transport controls — identical behaviour to the full slot.
          Expanded(child: strip),
        ],
      ),
    );
  }
}
