import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/drum_song_form.dart';
import '../../models/loop_track.dart';
import '../../models/looper_plugin_instance.dart';
import '../../models/plugin_instance.dart';
import '../../services/cc_labels.dart';
import '../cc_target_labels.dart';
import '../../services/cc_mapping_service.dart';
import '../../services/looper_engine.dart';
import '../../services/rack_state.dart';
import '../song_form_editor.dart' show blockColor;
import '../song_form_link.dart';
import 'looper_labels.dart';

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

/// Front-panel UI body for a [LooperPluginInstance] rack slot.
///
/// Renders hardware-style looper controls:
/// - Transport strip: REC / PLAY / STOP / CLEAR buttons + state LCD.
/// - Record filter: every instrument that plays, or a single one.
/// - Track list: one row per [LoopTrack] with the instrument it plays on,
///   bar strip, mute, reverse, speed.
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

    return Container(
      margin: const EdgeInsets.fromLTRB(8, 0, 8, 10),
      decoration: BoxDecoration(
        color: _kBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _kBorder),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Transport strip (LOOP / STOP / CLEAR + state LCD + Q chip) ───
          _TransportStrip.of(
            widget.plugin.id,
            session,
            engine,
            l10n,
            key: looperFrontStripKey,
          ),

          // ── Record filter: every instrument, or just one ────────────────────
          if (session != null)
            _RecordFilterRow(
              slotId: widget.plugin.id,
              filter: session.recordSourceFilter,
              engine: engine,
              l10n: l10n,
            ),

          // ── Section: free loop, or a section of the song form ──────────────
          if (session != null && engine.sectionsActive)
            _SectionRow(
              slotId: widget.plugin.id,
              session: session,
              engine: engine,
              l10n: l10n,
            ),

          // ── Song form reminder: tap to open the song-form panel ─────────────
          const Padding(
            padding: EdgeInsets.fromLTRB(12, 0, 12, 10),
            child: SongFormLink(),
          ),

          // ── Track list ──────────────────────────────────────────────────────
          if (session != null && session.tracks.isNotEmpty) ...[
            const Divider(height: 1, color: _kBorder),
            _TrackList(
              slotId: widget.plugin.id,
              tracks: _inSongOrder(session.tracks),
              engine: engine,
              l10n: l10n,
            ),
          ],
        ],
      ),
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
            onTap: () => engine.stop(slotId),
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

          const SizedBox(width: 4),

          // CC assign button — binds hardware CCs to looper actions via
          // CcMappingService (visible in the global CC preferences screen).
          _CcAssignButton(l10n: l10n),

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

// ── Track list ────────────────────────────────────────────────────────────────

/// Renders one [_TrackRow] per [LoopTrack] in the session.
class _TrackList extends StatelessWidget {
  final String slotId;
  final List<LoopTrack> tracks;
  final LooperEngine engine;
  final AppLocalizations l10n;

  const _TrackList({
    required this.slotId,
    required this.tracks,
    required this.engine,
    required this.l10n,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (int i = 0; i < tracks.length; i++)
          _TrackRow(
            slotId: slotId,
            track: tracks[i],
            index: i,
            engine: engine,
            l10n: l10n,
          ),
      ],
    );
  }
}

// ── Track row ─────────────────────────────────────────────────────────────────

/// One recorded loop track: label + bar strip + mute/reverse/speed/delete.
class _TrackRow extends StatelessWidget {
  final String slotId;
  final LoopTrack track;
  final int index;
  final LooperEngine engine;
  final AppLocalizations l10n;

  const _TrackRow({
    required this.slotId,
    required this.track,
    required this.index,
    required this.engine,
    required this.l10n,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: _kBorder, width: 0.5)),
      ),
      child: Row(
        children: [
          // The instrument this track plays on; tap to move it.
          _TrackSourceButton(
            slotId: slotId,
            track: track,
            engine: engine,
            l10n: l10n,
          ),

          // Bar strip — scrollable horizontally, one cell per bar.
          Expanded(
            child: _BarStrip(
              track: track,
              barCount: track.barCount(engine.beatsPerBar),
              l10n: l10n,
              currentBar: engine.currentPlaybackBarForTrack(slotId, track),
            ),
          ),

          const SizedBox(width: 6),

          // Volume slider — compact horizontal slider (0–100%).
          _VolumeSlider(
            slotId: slotId,
            track: track,
            engine: engine,
            l10n: l10n,
          ),

          const SizedBox(width: 6),

          // Controls strip: mute · reverse · speed · delete.
          _TrackControls(
            slotId: slotId,
            track: track,
            engine: engine,
            l10n: l10n,
          ),
        ],
      ),
    );
  }
}

// ── Record filter ────────────────────────────────────────────────────────────

/// "Rec: Every instrument ▾" — picks whether the next recording takes every
/// instrument that plays (one track each) or a single one.
class _RecordFilterRow extends StatelessWidget {
  final String slotId;

  /// The one instrument recorded, or null for every instrument.
  final String? filter;

  final LooperEngine engine;
  final AppLocalizations l10n;

  const _RecordFilterRow({
    required this.slotId,
    required this.filter,
    required this.engine,
    required this.l10n,
  });

  @override
  Widget build(BuildContext context) {
    final rack = context.watch<RackState>();
    final instruments = rack.loopableInstruments;
    final current = instruments.where((p) => p.id == filter).firstOrNull;
    final label = current == null
        ? l10n.looperRecordAll
        : l10n.looperRecordOnly(looperInstrumentLabel(l10n, current));
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Row(
        children: [
          Text(
            l10n.looperRecordFilterLabel.toUpperCase(),
            style: const TextStyle(
              color: _kRecColor,
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: PopupMenuButton<String>(
              tooltip: l10n.looperRecordFilterTooltip,
              onSelected: (id) => engine.setRecordSourceFilter(
                slotId,
                id.isEmpty ? null : id,
              ),
              itemBuilder: (_) => [
                CheckedPopupMenuItem(
                  value: '',
                  checked: current == null,
                  child: Text(l10n.looperRecordAll),
                ),
                const PopupMenuDivider(),
                for (final p in instruments)
                  CheckedPopupMenuItem(
                    value: p.id,
                    checked: p.id == current?.id,
                    child: Text(looperInstrumentLabel(l10n, p)),
                  ),
              ],
              child: _DropdownChip(label: label),
            ),
          ),
        ],
      ),
    );
  }
}

/// The instrument name at the start of a track row. Tapping it moves the
/// track to another instrument. A track whose instrument was removed shows
/// a warning instead, and stays silent until moved.
class _TrackSourceButton extends StatelessWidget {
  final String slotId;
  final LoopTrack track;
  final LooperEngine engine;
  final AppLocalizations l10n;

  const _TrackSourceButton({
    required this.slotId,
    required this.track,
    required this.engine,
    required this.l10n,
  });

  @override
  Widget build(BuildContext context) {
    final rack = context.watch<RackState>();
    final instruments = rack.loopableInstruments;
    final slot = rack.plugins
        .where((p) => p.id == track.sourceSlotId)
        .firstOrNull;
    final orphan = slot == null;
    // Narrow screens keep more room for the bar strip.
    final width = MediaQuery.sizeOf(context).width < 600 ? 72.0 : 104.0;
    return SizedBox(
      width: width,
      child: PopupMenuButton<String>(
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
        child: Row(
          children: [
            _SectionStripe(section: track.section, l10n: l10n),
            const SizedBox(width: 5),
            if (orphan) ...[
              const Icon(Icons.warning_amber_rounded,
                  size: 13, color: _kArmedColor),
              const SizedBox(width: 3),
            ],
            Expanded(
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
                      color: orphan
                          ? _kArmedColor
                          : (track.muted ? Colors.white38 : Colors.white70),
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.5,
                    ),
                  ),
                  _SectionCaption(section: track.section, l10n: l10n),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A compact chip with a label and a drop-down arrow.
/// "Section: Free loop / Next block / Verse / Chorus… ▾" — picks what the
/// next recording is: a free loop, or a whole block of a section of the
/// song form. Shown only when the project has a song form.
class _SectionRow extends StatelessWidget {
  final String slotId;
  final LooperSession session;
  final LooperEngine engine;
  final AppLocalizations l10n;

  const _SectionRow({
    required this.slotId,
    required this.session,
    required this.engine,
    required this.l10n,
  });

  /// Menu value of the free loop and of "next block"; a kind uses its name.
  static const _free = 'free';
  static const _next = 'next';

  @override
  Widget build(BuildContext context) {
    final kinds = engine.song?.kinds ?? const <DrumBlockKind>[];
    final label = session.recordFree
        ? l10n.looperSectionFree
        : session.recordKind == null
            ? l10n.looperSectionNext
            : looperSectionName(l10n, session.recordKind);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Row(
        children: [
          Text(
            l10n.looperSectionLabel.toUpperCase(),
            style: const TextStyle(
              color: _kRecColor,
              fontSize: 10,
              fontWeight: FontWeight.bold,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: PopupMenuButton<String>(
              tooltip: l10n.looperSectionTooltip,
              onSelected: _select,
              itemBuilder: (_) => [
                CheckedPopupMenuItem(
                  value: _free,
                  checked: session.recordFree,
                  child: Text(l10n.looperSectionFree),
                ),
                const PopupMenuDivider(),
                CheckedPopupMenuItem(
                  value: _next,
                  checked: !session.recordFree && session.recordKind == null,
                  child: Text(l10n.looperSectionNext),
                ),
                for (final kind in kinds)
                  CheckedPopupMenuItem(
                    value: kind.name,
                    checked: !session.recordFree && session.recordKind == kind,
                    child: Text(looperSectionName(l10n, kind)),
                  ),
              ],
              child: _DropdownChip(label: label),
            ),
          ),
          if (session.noBlockAhead) ...[
            const SizedBox(width: 8),
            Tooltip(
              message: l10n.looperWarnNoBlockAhead,
              child: const Icon(Icons.warning_amber_rounded,
                  size: 14, color: _kArmedColor),
            ),
          ],
        ],
      ),
    );
  }

  /// Applies the menu choice [value].
  void _select(String value) {
    if (value == _free) {
      engine.setRecordTarget(slotId, free: true);
      return;
    }
    final kind = DrumBlockKind.values.where((k) => k.name == value).firstOrNull;
    engine.setRecordTarget(slotId, free: false, kind: kind);
  }
}

/// A thin bar in the colour of a loop's section (as in the song-form
/// card), or a hollow one for a free loop, with the section as tooltip.
class _SectionStripe extends StatelessWidget {
  final DrumBlockKind? section;
  final AppLocalizations l10n;

  const _SectionStripe({required this.section, required this.l10n});

  @override
  Widget build(BuildContext context) {
    final kind = section;
    return Tooltip(
      message: kind == null
          ? l10n.looperTrackFree
          : looperSectionName(l10n, kind),
      child: Container(
        width: 4,
        height: 26,
        decoration: BoxDecoration(
          color: kind == null ? null : blockColor(kind),
          border: kind == null ? Border.all(color: Colors.white38) : null,
          borderRadius: BorderRadius.circular(2),
        ),
      ),
    );
  }
}

/// The section a loop plays in ("Chorus", "Verse"…), written small under
/// its instrument in the section's colour, or "Free loop" in grey.
class _SectionCaption extends StatelessWidget {
  final DrumBlockKind? section;
  final AppLocalizations l10n;

  const _SectionCaption({required this.section, required this.l10n});

  @override
  Widget build(BuildContext context) {
    final kind = section;
    return Text(
      kind == null ? l10n.looperSectionFree : looperSectionName(l10n, kind),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: kind == null ? Colors.white38 : blockColor(kind),
        fontSize: 9,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.4,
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

class _DropdownChip extends StatelessWidget {
  final String label;

  const _DropdownChip({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: _kPanel,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: _kBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white70, fontSize: 11),
            ),
          ),
          const Icon(Icons.arrow_drop_down, size: 16, color: Colors.white54),
        ],
      ),
    );
  }
}

// ── Bar strip ────────────────────────────────────────────────────────────────

/// A horizontally scrollable row of bar-number cells, one per bar in the loop.
///
/// When [currentBar] is non-null the matching cell is highlighted with a green
/// glow to indicate the loop's current playback position.
class _BarStrip extends StatelessWidget {
  final LoopTrack track;

  /// Total number of bars in this track (derived from loop length and time
  /// signature).
  final int barCount;

  final AppLocalizations l10n;

  /// 0-based index of the bar currently being played back, or null when not
  /// playing (idle / recording without playback).
  final int? currentBar;

  const _BarStrip({
    required this.track,
    required this.barCount,
    required this.l10n,
    this.currentBar,
  });

  @override
  Widget build(BuildContext context) {
    // During recording the track has no length yet. Show a placeholder.
    if (barCount == 0) {
      return Text(
        track.lengthInBeats == null ? '…' : '—',
        style: const TextStyle(color: Colors.white38, fontSize: 10),
      );
    }

    return SizedBox(
      height: 22,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: barCount,
        separatorBuilder: (_, _) => const SizedBox(width: 2),
        itemBuilder: (ctx, bar) {
          return _BarCell(
            barIndex: bar,
            l10n: l10n,
            isPlaying: bar == currentBar,
          );
        },
      ),
    );
  }
}

/// A single bar-number cell in the bar strip.
///
/// Displays the 1-based bar number.  When [isPlaying] is true the cell is
/// highlighted with a green glow to indicate the loop's current playback
/// position.
class _BarCell extends StatelessWidget {
  final int barIndex;
  final AppLocalizations l10n;

  /// Whether the looper's playhead is currently inside this bar.
  final bool isPlaying;

  const _BarCell({
    required this.barIndex,
    required this.l10n,
    this.isPlaying = false,
  });

  @override
  Widget build(BuildContext context) {
    final borderColor = isPlaying ? _kLcdText : _kBorder;
    final bgColor = isPlaying
        ? _kLcdText.withValues(alpha: 0.18)
        : Colors.white.withValues(alpha: 0.03);
    final textColor = isPlaying ? _kLcdText : Colors.white38;

    return Tooltip(
      message: l10n.looperBar(barIndex + 1),
      child: Container(
        constraints: const BoxConstraints(minWidth: 32),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: borderColor, width: isPlaying ? 1.5 : 1.0),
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
        child: Center(
          child: Text(
            '${barIndex + 1}',
            style: TextStyle(
              color: textColor,
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }
}

// ── Track controls ────────────────────────────────────────────────────────────

/// Compact horizontal volume slider for a single loop track.
///
/// Displays a narrow slider (0–100%) with a percentage tooltip.  The value
/// maps to [LoopTrack.volumeScale] (0.0–1.0) and is applied as a velocity
/// multiplier during playback.
class _VolumeSlider extends StatelessWidget {
  final String slotId;
  final LoopTrack track;
  final LooperEngine engine;
  final AppLocalizations l10n;

  const _VolumeSlider({
    required this.slotId,
    required this.track,
    required this.engine,
    required this.l10n,
  });

  @override
  Widget build(BuildContext context) {
    final pct = (track.volumeScale * 100).round();
    return Tooltip(
      message: '${l10n.looperVolume}: $pct %',
      child: SizedBox(
        width: 56,
        height: 20,
        child: SliderTheme(
          data: SliderThemeData(
            trackHeight: 3,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 10),
            activeTrackColor: _kLcdText.withValues(alpha: 0.7),
            inactiveTrackColor: _kBorder,
            thumbColor: _kLcdText,
            overlayColor: _kLcdText.withValues(alpha: 0.15),
          ),
          child: Slider(
            value: track.volumeScale,
            onChanged: (v) => engine.setVolume(slotId, track.id, v),
          ),
        ),
      ),
    );
  }
}

/// Compact strip: mute toggle, reverse toggle, speed chips, delete.
class _TrackControls extends StatelessWidget {
  final String slotId;
  final LoopTrack track;
  final LooperEngine engine;
  final AppLocalizations l10n;

  const _TrackControls({
    required this.slotId,
    required this.track,
    required this.engine,
    required this.l10n,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Mute.
        _MiniToggle(
          label: 'M',
          active: track.muted,
          activeColor: Colors.orangeAccent,
          tooltip: l10n.looperMute,
          onTap: () => engine.toggleMute(slotId, track.id),
        ),
        const SizedBox(width: 3),

        // Reverse.
        _MiniToggle(
          label: 'R',
          active: track.reversed,
          activeColor: Colors.purpleAccent,
          tooltip: l10n.looperReverse,
          onTap: () => engine.toggleReverse(slotId, track.id),
        ),
        const SizedBox(width: 6),

        // Speed chips.
        _SpeedChips(slotId: slotId, track: track, engine: engine, l10n: l10n),
        const SizedBox(width: 6),

        // Delete track.
        GestureDetector(
          onTap: () => engine.removeTrack(slotId, track.id),
          child: const Icon(Icons.close, size: 14, color: Colors.white38),
        ),
      ],
    );
  }
}

/// A tiny square toggle chip labelled with a single letter (M or R).
class _MiniToggle extends StatelessWidget {
  final String label;
  final bool active;
  final Color activeColor;
  final String tooltip;
  final VoidCallback onTap;

  const _MiniToggle({
    required this.label,
    required this.active,
    required this.activeColor,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 20,
          height: 20,
          decoration: BoxDecoration(
            color: active ? activeColor.withValues(alpha: 0.2) : _kPanel,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(
              color: active ? activeColor : _kBorder,
            ),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                color: active ? activeColor : Colors.white54,
                fontSize: 10,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Three speed chips: ½× / 1× / 2×. Highlights the active one.
class _SpeedChips extends StatelessWidget {
  final String slotId;
  final LoopTrack track;
  final LooperEngine engine;
  final AppLocalizations l10n;

  const _SpeedChips({
    required this.slotId,
    required this.track,
    required this.engine,
    required this.l10n,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _SpeedChip(
          label: l10n.looperHalfSpeed,
          speed: LoopTrackSpeed.half,
          current: track.speed,
          onTap: () => engine.setSpeed(slotId, track.id, LoopTrackSpeed.half),
        ),
        _SpeedChip(
          label: l10n.looperNormalSpeed,
          speed: LoopTrackSpeed.normal,
          current: track.speed,
          onTap: () =>
              engine.setSpeed(slotId, track.id, LoopTrackSpeed.normal),
        ),
        _SpeedChip(
          label: l10n.looperDoubleSpeed,
          speed: LoopTrackSpeed.double_,
          current: track.speed,
          onTap: () =>
              engine.setSpeed(slotId, track.id, LoopTrackSpeed.double_),
        ),
      ],
    );
  }
}

class _SpeedChip extends StatelessWidget {
  final String label;
  final LoopTrackSpeed speed;
  final LoopTrackSpeed current;
  final VoidCallback onTap;

  const _SpeedChip({
    required this.label,
    required this.speed,
    required this.current,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final active = speed == current;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
        margin: const EdgeInsets.only(right: 2),
        decoration: BoxDecoration(
          color: active ? _kLcdText.withValues(alpha: 0.15) : _kPanel,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: active ? _kLcdText.withValues(alpha: 0.6) : _kBorder,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? _kLcdText : Colors.white54,
            fontSize: 10,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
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

// ── CC assign button ─────────────────────────────────────────────────────────

/// The two looper system-action codes used by [CcMappingService].
const int _kLooperButtonAction = 1009;
const int _kLooperStopAction = 1012;

/// Maps a looper system-action code to a user-facing label.
String _looperActionLabel(int actionCode, AppLocalizations l10n) =>
    switch (actionCode) {
      _kLooperButtonAction => l10n.looperActionLoop,
      _kLooperStopAction => l10n.looperActionStop,
      _ => '?',
    };

/// A compact CC-assign button placed in the transport strip header.
///
/// Finds the incoming CC number mapped to a looper [targetAction], or null.
///
/// Shared between [_CcAssignButton] and [_CcAssignDialogState].
int? _findLooperCcFor(List<CcMapping> mappings, int targetAction) {
  for (final m in mappings) {
    final t = m.target;
    if (t is SystemTarget && t.actionCode == targetAction) {
      return m.incomingCc;
    }
  }
  return null;
}

/// Reads the current looper CC bindings from [CcMappingService] and opens a
/// two-step dialog (pick action → learn CC) to create or modify them.
/// Bindings are stored as project-scoped [CcMapping] entries — they appear in
/// the CC preferences screen automatically.
class _CcAssignButton extends StatelessWidget {
  final AppLocalizations l10n;

  const _CcAssignButton({required this.l10n});

  @override
  Widget build(BuildContext context) {
    final ccService = context.read<CcMappingService>();

    return ValueListenableBuilder<List<CcMapping>>(
      valueListenable: ccService.mappingsNotifier,
      builder: (context, mappings, _) {
        // Find existing looper bindings.
        final ccLooper = _findCcFor(mappings, _kLooperButtonAction);
        final ccStop = _findCcFor(mappings, _kLooperStopAction);
        final hasAny = ccLooper != null || ccStop != null;

        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (ccLooper != null)
              _ccChip('CC $ccLooper', l10n.looperActionLoop),
            if (ccStop != null) ...[
              if (ccLooper != null) const SizedBox(width: 4),
              _ccChip('CC $ccStop', l10n.looperActionStop),
            ],
            Tooltip(
              message: l10n.looperCcAssign,
              child: IconButton(
                iconSize: 18,
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                icon: Icon(
                  Icons.settings_remote_outlined,
                  color: hasAny ? _kLcdText : Colors.white38,
                ),
                onPressed: () => _showAssignDialog(context, ccService),
              ),
            ),
          ],
        );
      },
    );
  }

  int? _findCcFor(List<CcMapping> mappings, int targetAction) =>
      _findLooperCcFor(mappings, targetAction);

  /// A tiny chip showing "CC N → Action".
  Widget _ccChip(String ccLabel, String actionLabel) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: _kLcdText.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: _kLcdText.withValues(alpha: 0.3)),
      ),
      child: Text(
        '$ccLabel → $actionLabel',
        style: const TextStyle(
          color: _kLcdText,
          fontSize: 9,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }

  void _showAssignDialog(BuildContext context, CcMappingService ccService) {
    showDialog<void>(
      context: context,
      builder: (_) => _CcAssignDialog(ccService: ccService, l10n: l10n),
    );
  }
}

/// Two-step CC assign dialog backed by [CcMappingService]:
/// 1. Pick an action (Loop button or Stop) — shows current binding if any.
/// 2. Move a CC knob/fader to bind it.
///
/// If the learned CC is already mapped to something else, the user is warned
/// and given the option to overwrite.
class _CcAssignDialog extends StatefulWidget {
  final CcMappingService ccService;
  final AppLocalizations l10n;

  const _CcAssignDialog({
    required this.ccService,
    required this.l10n,
  });

  @override
  State<_CcAssignDialog> createState() => _CcAssignDialogState();
}

class _CcAssignDialogState extends State<_CcAssignDialog> {
  /// The target action code the user picked in step 1.  Null = still picking.
  int? _selectedAction;

  /// Subscription to the MIDI event notifier for learn mode.
  void Function()? _learnListener;

  @override
  void dispose() {
    _stopLearn();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = widget.l10n;

    return AlertDialog(
      backgroundColor: _kBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: _kBorder),
      ),
      title: Text(
        l10n.looperCcAssignTitle,
        style: const TextStyle(color: Colors.white, fontSize: 14),
      ),
      content: _selectedAction == null
          ? _buildActionPicker(l10n)
          : _buildLearnPrompt(l10n),
    );
  }

  /// Step 1: pick which action to bind.
  Widget _buildActionPicker(AppLocalizations l10n) {
    final mappings = widget.ccService.mappingsNotifier.value;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final actionCode in [_kLooperButtonAction, _kLooperStopAction])
          _buildActionRow(actionCode, mappings, l10n),
      ],
    );
  }

  /// One row per action: label, current CC (if bound), assign / remove.
  Widget _buildActionRow(
    int actionCode,
    List<CcMapping> mappings,
    AppLocalizations l10n,
  ) {
    // Find the incoming CC currently mapped to this action.
    final currentCc = _findLooperCcFor(mappings, actionCode);

    return ListTile(
      dense: true,
      title: Text(
        _looperActionLabel(actionCode, l10n),
        style: const TextStyle(color: Colors.white70, fontSize: 13),
      ),
      trailing: currentCc != null
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'CC $currentCc',
                  style: const TextStyle(color: _kLcdText, fontSize: 12),
                ),
                const SizedBox(width: 4),
                GestureDetector(
                  onTap: () {
                    widget.ccService.removeAllForCc(currentCc);
                    Navigator.of(context).pop();
                  },
                  child: Icon(
                    Icons.close,
                    size: 16,
                    color: _kRecColor.withValues(alpha: 0.8),
                  ),
                ),
              ],
            )
          : null,
      onTap: () {
        setState(() => _selectedAction = actionCode);
        _startLearn(actionCode);
      },
    );
  }

  /// Step 2: waiting for a CC knob/fader move.
  Widget _buildLearnPrompt(AppLocalizations l10n) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.sensors, size: 36, color: _kOdColor),
        const SizedBox(height: 12),
        Text(
          l10n.looperCcLearn,
          style: const TextStyle(color: Colors.white70, fontSize: 13),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  /// Listens to [CcMappingService.lastEventNotifier] for the next CC event.
  void _startLearn(int actionCode) {
    _learnListener = () {
      final event = widget.ccService.lastEventNotifier.value;
      if (event == null || event.type != 'CC') return;
      final cc = event.data1;

      _stopLearn();

      // Check for conflict: is this CC already mapped to something else?
      final existingMappings = widget.ccService.getMappings(cc);
      final hasConflict = existingMappings.any((m) {
        final t = m.target;
        return !(t is SystemTarget && t.actionCode == actionCode);
      });
      if (hasConflict && existingMappings.isNotEmpty) {
        _showConflictDialog(cc, existingMappings.first, actionCode);
      } else {
        _saveAndClose(cc, actionCode);
      }
    };
    widget.ccService.lastEventNotifier.addListener(_learnListener!);
  }

  void _stopLearn() {
    if (_learnListener != null) {
      widget.ccService.lastEventNotifier.removeListener(_learnListener!);
      _learnListener = null;
    }
  }

  /// Saves the mapping and closes the dialog.
  void _saveAndClose(int cc, int actionCode) {
    // Remove any existing mapping for this CC first (replace semantics).
    widget.ccService.removeAllForCc(cc);
    widget.ccService.addMapping(CcMapping(
      incomingCc: cc,
      target: SystemTarget(
        actionCode: actionCode,
        targetChannel: -2,
      ),
    ));
    if (mounted) Navigator.of(context).pop();
  }

  /// Localized description of what [target] currently drives, quoted in the
  /// conflict warning so the user knows which mapping they would overwrite.
  String _conflictTargetName(CcMappingTarget target) {
    final l10n = widget.l10n;
    final plugins = context.read<RackState>().plugins;
    return switch (target) {
      GmCcTarget(:final targetCc) =>
        gmCcLabel(l10n, targetCc) ?? l10n.ccUnknownSequence(targetCc),
      SystemTarget(:final actionCode) =>
        gmCcLabel(l10n, actionCode) ?? l10n.looperCcTargetAction(actionCode),
      SlotParamTarget(:final paramKey, :final slotId) =>
        l10n.looperCcTargetSlotParam(
          ccSlotParamName(l10n, plugins, slotId, paramKey),
          ccSlotName(l10n, plugins, slotId),
        ),
      SwapTarget(:final slotIdA, :final slotIdB) => l10n.ccSwapDisplayLabel(
          ccSlotName(l10n, plugins, slotIdA),
          ccSlotName(l10n, plugins, slotIdB),
        ),
      TransportTarget(:final action) => l10n.looperCcTargetCategory(
          l10n.ccCategoryTransport, _transportActionLabel(action)),
      GlobalTarget(:final action) => l10n.looperCcTargetCategory(
          l10n.ccCategoryGlobal, _globalActionLabel(action)),
    };
  }

  /// Localized name of a transport [action] (play/stop, tap tempo, click).
  String _transportActionLabel(TransportAction action) => switch (action) {
        TransportAction.playStop => widget.l10n.ccTransportPlayStop,
        TransportAction.tapTempo => widget.l10n.ccTransportTapTempo,
        TransportAction.metronomeToggle =>
          widget.l10n.ccTransportMetronomeToggle,
      };

  /// Localized name of an app-wide [action] (system volume).
  String _globalActionLabel(GlobalAction action) => switch (action) {
        GlobalAction.systemVolume => widget.l10n.ccGlobalSystemVolume,
      };

  /// Shows a conflict warning and offers to overwrite.
  void _showConflictDialog(int cc, CcMapping existing, int actionCode) {
    final targetName = _conflictTargetName(existing.target);

    showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _kBg,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: _kBorder),
        ),
        title: Text(
          widget.l10n.looperCcConflictTitle,
          style: const TextStyle(color: Colors.white, fontSize: 14),
        ),
        content: Text(
          widget.l10n.looperCcConflictBody(cc, targetName),
          style: const TextStyle(color: Colors.white70, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(
              MaterialLocalizations.of(ctx).cancelButtonLabel,
              style: const TextStyle(color: Colors.white54),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              widget.l10n.looperCcConflictOverwrite,
              style: const TextStyle(color: _kOdColor),
            ),
          ),
        ],
      ),
    ).then((overwrite) {
      if (overwrite == true) {
        _saveAndClose(cc, actionCode);
      } else if (mounted) {
        Navigator.of(context).pop();
      }
    });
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
