import 'dart:async';

import 'package:flutter/material.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart' show GFPanelZone;
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/drum_song_form.dart';
import '../../models/loop_track.dart';
import '../../services/looper_engine.dart';
import '../../services/rack_state.dart';
import '../song_form_editor.dart' show blockColor;
import '../song_form_link.dart';
import '../rack/looper_labels.dart';
import '../rack/slot_cc_bindings.dart';

// ── Design tokens ─────────────────────────────────────────────────────────────

const _kPanel = Color(0xFF1C1C2A);
const _kBorder = Color(0xFF2A2A3F);
const _kRecColor = Color(0xFFE53935);       // red — record
const _kPlayColor = Color(0xFF43A047);      // green — play
const _kOdColor = Color(0xFFFF6F00);        // amber — overdub
const _kArmedColor = Color(0xFFFFB300);     // yellow — armed
const _kLcdBg = Color(0xFF0D1117);          // LCD background
const _kLcdText = Color(0xFF56E39F);        // LCD green text

/// What [GFModulePanel] remembers the looper panel's open tab under. There
/// is one looper per project, so one key is enough.
const Object _kPanelMemoryKey = #projectLooperPanel;

// ── Main widget ───────────────────────────────────────────────────────────────

/// The settings of the project's MIDI Looper, in the Settings tab of its
/// page ([LooperDock]), on the cards every module shares ([GFModulePanel]).
/// Its loops are on the grid of the first tab ([LooperGrid]), and its bar
/// holds the display and the pedal.
///
/// - **Recording**: which instruments and which section the next take
///   records, and the grid its notes snap to.
/// - **MIDI pedal** (fine tuning): the controller buttons bound to the
///   looper, learnt in place.
class LooperPanel extends StatelessWidget {
  /// Creates the panel of the project's looper.
  const LooperPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final engine = context.watch<LooperEngine>();
    final LooperSession session = engine.projectSession;
    const slotId = kProjectLooperId;

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 10),
      child: GFModulePanel(
        memoryKey: _kPanelMemoryKey,
        fineTuningLabel: l10n.gfpaPanelFineTuning,
        cards: [
          _recordCard(slotId, session, engine, l10n),
          _pedalCard(l10n),
        ],
      ),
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
      // With the song form on, the strip under the transport bar shows it;
      // the link stays here only while the form is off, so it can still be
      // switched on from the looper.
      footer: engine.sectionsActive ? null : (_) => const SongFormLink(),
    );
  }

  /// MIDI pedal: the controller buttons bound to the looper, this slot's
  /// own or an older binding of the looper's system actions.
  GFPanelCard _pedalCard(AppLocalizations l10n) {
    return GFPanelCard(
      id: 'pedal',
      title: l10n.looperPedalCard,
      zone: GFPanelZone.fine,
      // Compact mode reaches these bindings from the header's CC button.
      blocks: (m, _) => m.compact ? const [] : [
        GFPanelBlock(
          minWidth: _kPedalBlockWidth,
          builder: (context, width) => SlotCcBindings(
            slotId: kProjectLooperId,
            registryId: '_looper',
            slotName: l10n.looperSlotName,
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

/// Minimum widths of the cards' blocks on a wide screen: the dropdown table
/// and the quantize segments, the two binding rows.
const double _kRecordBlockWidth = 300;
const double _kPedalBlockWidth = 280;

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
        GFHelpText(l10n.looperQuantizeCaption, fontSize: m.labelFont),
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

  /// Whether the quantize chip shows. A phone's bar leaves it out, to keep
  /// room for Clear's question; the drawer's Recording card still has it.
  final bool showQuantize;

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
    this.showQuantize = true,
  });

  /// The strip of [slotId]'s looper, read from its [session].
  factory _TransportStrip.of(
    String slotId,
    LooperSession? session,
    LooperEngine engine,
    AppLocalizations l10n, {
    Key? key,
    bool showQuantize = true,
  }) {
    return _TransportStrip(
      key: key,
      showQuantize: showQuantize,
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
      // A phone's bar keeps every pixel for the buttons.
      padding: EdgeInsets.symmetric(
        horizontal: showQuantize ? 12 : 2,
        vertical: 8,
      ),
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

          // CLEAR — erases all tracks and resets to idle, on a second tap
          // only: this strip sits right under the transport bar's Play, and
          // one stray tap used to wipe every loop.
          // Flexible so its question can never push the row off a narrow
          // phone (it shrinks before it overflows). It shares the free room
          // evenly with the LCD: a larger share here would starve the LCD
          // even while the bin, a lone icon, leaves it unused.
          Flexible(
            child: _ConfirmClearButton(
              slotId: slotId,
              engine: engine,
              l10n: l10n,
            ),
          ),

          // Quantize chip — slot-level grid applied to every new recording pass.
          if (showQuantize) ...[
            const SizedBox(width: 10),
            _QuantizeChip(
              slotId: slotId,
              quantize: quantize,
              engine: engine,
              l10n: l10n,
            ),
          ],
          const SizedBox(width: 8),

          // State LCD badge, on the right; on a narrow bar it gives way
          // first (its words end in an ellipsis) so the buttons always fit.
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: _StateLcd(state: state, section: section, l10n: l10n),
            ),
          ),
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
/// The pinned strip's Clear all: the first tap turns it red and asks
/// ("Clear 2 tracks?" as its tooltip), a second tap within 3 seconds
/// erases, and waiting gives up — as the panel's own Clear all does.
class _ConfirmClearButton extends StatefulWidget {
  final String slotId;
  final LooperEngine engine;
  final AppLocalizations l10n;

  const _ConfirmClearButton({
    required this.slotId,
    required this.engine,
    required this.l10n,
  });

  @override
  State<_ConfirmClearButton> createState() => _ConfirmClearButtonState();
}


class _ConfirmClearButtonState extends State<_ConfirmClearButton> {
  /// Whether the button waits for its second tap.
  bool _confirming = false;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// First tap: ask. Second tap in time: erase every track.
  void _onTap(int trackCount) {
    if (trackCount == 0) return;
    if (_confirming) {
      _timer?.cancel();
      setState(() => _confirming = false);
      widget.engine.clearAll(widget.slotId);
      return;
    }
    setState(() => _confirming = true);
    _timer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _confirming = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.engine.session(widget.slotId)?.tracks.length ?? 0;
    if (!_confirming) {
      return _TransportButton(
        icon: Icons.delete_outline,
        color: _kRecColor,
        active: false,
        tooltip: widget.l10n.looperClear,
        onTap: () => _onTap(count),
      );
    }
    // While it waits, the button spells out its question: a tooltip alone
    // never shows on a touch screen.
    return Semantics(
      button: true,
      label: widget.l10n.looperClearConfirm(count),
      excludeSemantics: true,
      child: GestureDetector(
        onTap: () => _onTap(count),
        child: Container(
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: _kRecColor.withValues(alpha: 0.22),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: _kRecColor, width: 1.5),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.delete_outline, size: 18, color: _kRecColor),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  widget.l10n.looperClearConfirm(count),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFFFECACA),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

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
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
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

/// The looper's compact row, always on screen under the transport bar
/// ([LooperDock]), drawer open or closed.
///
/// Shows: name (or the section playing) · LOOP · STOP · CLEAR · Q chip ·
/// state LCD, then [trailing] (the drawer's toggle). A phone leaves out the
/// name and the quantize chip, which its drawer still has.
class LooperBarRow extends StatelessWidget {
  /// Shown at the end of the row: the button that opens the drawer.
  final Widget trailing;

  /// Creates the row, with [trailing] at its end.
  const LooperBarRow({super.key, required this.trailing});

  @override
  Widget build(BuildContext context) {
    final engine = context.watch<LooperEngine>();
    final l10n = AppLocalizations.of(context)!;
    final session = engine.projectSession;
    // The section the song is in, so the looper reads like the song.
    final spot = engine.currentSpot;

    return LayoutBuilder(builder: (context, constraints) {
      // A phone has no room for the name or the quantize chip: the buttons
      // come first.
      final roomy = constraints.maxWidth >= _kBarLabelWidth;
      // Reuse the same button-property logic from _TransportStrip.
      final strip = _TransportStrip.of(
        kProjectLooperId,
        session,
        engine,
        l10n,
        showQuantize: roomy,
      );
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          children: [
            if (roomy) ...[
              _label(l10n, spot?.kind),
              const SizedBox(width: 10),
              const VerticalDivider(width: 1, color: _kBorder),
              const SizedBox(width: 10),
            ],
            // Compact transport controls — the same as the panel's.
            Expanded(child: strip),
            trailing,
          ],
        ),
      );
    });
  }

  /// The looper's short name — or, with a song form, the section playing
  /// ([section]), in its colour.
  Widget _label(AppLocalizations l10n, DrumBlockKind? section) {
    return Text(
      section == null
          ? l10n.looperShortLabel.toUpperCase()
          : looperSectionName(l10n, section).toUpperCase(),
      style: TextStyle(
        color: section == null ? _kLcdText : blockColor(section),
        fontSize: 10,
        fontWeight: FontWeight.bold,
        letterSpacing: 0.8,
      ),
    );
  }
}

/// Width from which the looper's bar shows its name and quantize chip.
const double _kBarLabelWidth = 560;
