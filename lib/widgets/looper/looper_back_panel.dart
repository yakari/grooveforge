import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/loop_track.dart';
import '../../models/plugin_instance.dart';
import '../../services/looper_engine.dart';
import '../../services/rack_state.dart';
import '../rack/gfpa_label.dart';
import '../rack/looper_labels.dart';

// ── Design tokens (match the patch view's back panels) ───────────────────────

const _kTitle = Color(0xFF8888AA);
const _kText = Color(0xFFCCCCDD);
const _kDim = Color(0xFF66667F);
const _kLedOn = Color(0xFF56E39F);
const _kLedOff = Color(0xFF2A2A44);
const _kWarn = Color(0xFFFFB300);

/// How long an instrument's light stays on after its last note-on.
const _kLedHoldMs = 400;

/// Width from which the panel puts its two lists side by side.
const double _kTwoColumnWidth = 600;

/// The back of the MIDI Looper in the patch view.
///
/// The looper has no jacks: it listens to every instrument on its own. So
/// instead of cables, its back says what it is doing, in words:
/// - **Listens to**: every instrument it can record, each with a light that
///   flashes when the instrument plays (or the one instrument it records
///   alone, when the front panel's "Rec" filter is set);
/// - **Tracks**: which instrument each track replays on, and through which
///   MIDI FX it was recorded ("via Harmonizer");
/// - **State**: what the looper is doing and what comes next;
/// - **Warnings**: what stops it from recording or playing a track.
class LooperBackPanel extends StatefulWidget {
  /// Rack slot id of the looper.
  final String slotId;

  /// Creates the back panel of the looper in rack slot [slotId].
  const LooperBackPanel({super.key, required this.slotId});

  @override
  State<LooperBackPanel> createState() => _LooperBackPanelState();
}

class _LooperBackPanelState extends State<LooperBackPanel> {
  /// Turns the activity lights off again once instruments stop playing.
  /// Runs only while the panel is on screen, a few times a second.
  Timer? _ledTimer;

  /// The looper, kept to remove the activity listener on dispose.
  late final LooperEngine _looper;

  @override
  void initState() {
    super.initState();
    // Light up as soon as an instrument starts playing.
    _looper = context.read<LooperEngine>()
      ..inputActivity.addListener(_onActivity);
    _ledTimer = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (mounted && _anyLedLit()) setState(() {});
    });
  }

  @override
  void dispose() {
    _ledTimer?.cancel();
    _looper.inputActivity.removeListener(_onActivity);
    super.dispose();
  }

  /// An instrument that was silent just played: rebuild to light it.
  void _onActivity() {
    if (mounted) setState(() {});
  }

  /// Whether some instrument played recently enough to have its light on
  /// (or to need it switched off on this tick).
  bool _anyLedLit() {
    final now = DateTime.now().millisecondsSinceEpoch;
    return _looper.lastNoteOnMsBySource.values
        .any((ms) => now - ms < _kLedHoldMs + 250);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final looper = context.watch<LooperEngine>();
    final rack = context.watch<RackState>();
    final session = looper.session(widget.slotId);
    if (session == null) return const SizedBox.shrink();

    final listens = _ListensTo(session: session, rack: rack, looper: looper);
    final tracks = _TrackLines(session: session, rack: rack);
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= _kTwoColumnWidth;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (wide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: listens),
                  const SizedBox(width: 24),
                  Expanded(child: tracks),
                ],
              )
            else ...[
              listens,
              const SizedBox(height: 12),
              tracks,
            ],
            const SizedBox(height: 12),
            _StateAndWarnings(
              session: session,
              rack: rack,
              looper: looper,
              l10n: l10n,
            ),
          ],
        );
      },
    );
  }
}

// ── Sections ─────────────────────────────────────────────────────────────────

/// The instruments the looper hears, each with its activity light.
class _ListensTo extends StatelessWidget {
  final LooperSession session;
  final RackState rack;
  final LooperEngine looper;

  const _ListensTo({
    required this.session,
    required this.rack,
    required this.looper,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final filter = session.recordSourceFilter;
    final instruments = rack.loopableInstruments
        .where((p) => filter == null || p.id == filter)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle(l10n.looperBackRecordsTitle),
        if (instruments.isEmpty)
          _Line(text: l10n.looperBackNoInstrument, color: _kDim),
        for (final p in instruments)
          _InstrumentLine(
            label: looperInstrumentLabel(l10n, p),
            fx: _fxNames(l10n, rack, p),
            lit: _isLit(p.id),
          ),
      ],
    );
  }

  /// Whether instrument [slotId] played a note-on in the last moments.
  bool _isLit(String slotId) {
    final last = looper.lastNoteOnMsBySource[slotId];
    if (last == null) return false;
    return DateTime.now().millisecondsSinceEpoch - last < _kLedHoldMs;
  }
}

/// One line per track: the instrument it replays on and the MIDI FX it
/// was recorded through, or why it is silent.
class _TrackLines extends StatelessWidget {
  final LooperSession session;
  final RackState rack;

  const _TrackLines({required this.session, required this.rack});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tracks = session.tracks;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle(l10n.looperBackTracksTitle),
        if (tracks.isEmpty) _Line(text: l10n.looperBackNoTracks, color: _kDim),
        for (var i = 0; i < tracks.length; i++)
          _trackLine(l10n, tracks[i], i + 1),
      ],
    );
  }

  /// The line of track number [n].
  Widget _trackLine(AppLocalizations l10n, LoopTrack track, int n) {
    final slot = _slotOf(track);
    if (slot == null) {
      return _Line(
        text: l10n.looperBackOrphan(n),
        color: _kWarn,
        icon: Icons.warning_amber_rounded,
      );
    }
    final name = looperInstrumentLabel(l10n, slot);
    final muted = track.muted ? ' · ${l10n.looperBackMuted}' : '';
    // A section loop says where it plays; a free loop plays all along.
    final section = track.section == null
        ? ''
        : ' · ${l10n.looperBackSection(looperSectionName(l10n, track.section))}';
    return _InstrumentLine(
      label: '${l10n.looperBackTrackLine(n, name)}$section$muted',
      fx: _fxNames(l10n, rack, slot),
      lit: null,
      dim: track.muted,
    );
  }

  /// The instrument [track] replays on, or null when it no longer exists.
  PluginInstance? _slotOf(LoopTrack track) {
    final id = track.sourceSlotId;
    if (id == null) return null;
    return rack.plugins.where((p) => p.id == id).firstOrNull;
  }
}

/// What the looper is doing, and what may be wrong.
class _StateAndWarnings extends StatelessWidget {
  final LooperSession session;
  final RackState rack;
  final LooperEngine looper;
  final AppLocalizations l10n;

  const _StateAndWarnings({
    required this.session,
    required this.rack,
    required this.looper,
    required this.l10n,
  });

  @override
  Widget build(BuildContext context) {
    final filterId = session.recordSourceFilter;
    final filterSlot = filterId == null
        ? null
        : rack.plugins.where((p) => p.id == filterId).firstOrNull;
    final filterName =
        filterSlot == null ? null : looperInstrumentName(l10n, filterSlot);
    // Recording, but no note has come in yet: say how to fix it.
    final nothingHeard = session.isRecordingActive && !session.passHasNotes;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionTitle(l10n.looperBackStateTitle),
        _Line(
          text: looperStateSentence(
            l10n,
            session,
            filterName: filterName,
            engine: looper,
          ),
          color: _kText,
        ),
        if (nothingHeard)
          _Line(
            text: l10n.looperWarnNothingHeard,
            color: _kWarn,
            icon: Icons.warning_amber_rounded,
          ),
        if (session.noBlockAhead)
          _Line(
            text: l10n.looperWarnNoBlockAhead,
            color: _kWarn,
            icon: Icons.warning_amber_rounded,
          ),
      ],
    );
  }
}

/// The names of the MIDI FX that transform what [slot] plays, joined, as
/// "via Harmonizer, Arpeggiator"; null when there are none.
String? _fxNames(AppLocalizations l10n, RackState rack, PluginInstance slot) {
  final fx = rack.midiFxFeeding(slot.id);
  if (fx.isEmpty) return null;
  return l10n.looperBackViaFx(
    fx.map((f) => gfpaSlotHeaderName(l10n, f)).join(', '),
  );
}

// ── Small building blocks ────────────────────────────────────────────────────

/// A small upper-case section title, like the jack family titles.
class _SectionTitle extends StatelessWidget {
  final String text;

  const _SectionTitle(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        text.toUpperCase(),
        style: const TextStyle(
          color: _kTitle,
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.2,
        ),
      ),
    );
  }
}

/// One line of text, with an optional leading icon.
class _Line extends StatelessWidget {
  final String text;
  final Color color;
  final IconData? icon;

  const _Line({required this.text, required this.color, this.icon});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 6),
          ],
          Expanded(
            child: Text(text, style: TextStyle(color: color, fontSize: 12)),
          ),
        ],
      ),
    );
  }
}

/// An instrument (or track) line: optional activity light, the label, and
/// the MIDI FX it goes through underneath.
class _InstrumentLine extends StatelessWidget {
  final String label;
  final String? fx;

  /// Light state; null shows no light (track lines).
  final bool? lit;

  /// Greys the line out (muted track).
  final bool dim;

  const _InstrumentLine({
    required this.label,
    required this.fx,
    required this.lit,
    this.dim = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = dim ? _kDim : _kText;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (lit != null) ...[
            Padding(padding: const EdgeInsets.only(top: 3), child: _Led(lit!)),
            const SizedBox(width: 8),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(color: color, fontSize: 12)),
                if (fx != null)
                  Text(fx!, style: const TextStyle(color: _kDim, fontSize: 11)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A small round activity light.
class _Led extends StatelessWidget {
  final bool on;

  const _Led(this.on);

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: on ? _kLedOn : _kLedOff,
        boxShadow: on
            ? [BoxShadow(color: _kLedOn.withValues(alpha: 0.6), blurRadius: 6)]
            : null,
      ),
    );
  }
}
