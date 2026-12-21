import 'package:flutter/material.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/drum_song_form.dart';
import '../../models/loop_track.dart';
import '../../models/plugin_instance.dart';
import '../../models/sequencer.dart';
import '../../services/looper_engine.dart';
import '../../services/rack_state.dart';
import '../rack/looper_labels.dart';
import 'looper_grid.dart' show partColor, partName;
import 'looper_routes.dart';

/// Background of the sheet.
const Color _kSheetBg = Color(0xFF15151F);

/// Secondary text.
const Color _kMuted = Color(0xFF9D9DB0);

/// Opens the settings of the clip that the instrument [slotId] plays in
/// [part] (null: the free column), from the grid; with [blockId], the
/// clip of that detached block instead.
///
/// The sheet follows the looper as it changes, and closes itself when the
/// clip is gone (its last layer erased).
Future<void> showLooperClipSheet(
  BuildContext context, {
  required String? slotId,
  required DrumBlockKind? part,
  String? blockId,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: _kSheetBg,
    showDragHandle: true,
    builder: (_) => _ClipSheet(slotId: slotId, part: part, blockId: blockId),
  );
}

/// The clip's settings, which apply to all its layers (speed, reverse,
/// mute, volume, the instrument it plays on), then its layers one by one.
class _ClipSheet extends StatelessWidget {
  final String? slotId;
  final DrumBlockKind? part;

  /// The detached block whose own clip this is; null for a part's clip.
  final String? blockId;

  const _ClipSheet({required this.slotId, required this.part, this.blockId});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final engine = context.watch<LooperEngine>();
    final rack = context.watch<RackState>();
    final track = groupIntoTracks(engine.projectSession.tracks)
        .where((t) => t.slotId == slotId)
        .firstOrNull;
    final blockId = this.blockId;
    final clip = blockId == null ? track?.clipFor(part) : track?.detachedClip(blockId);
    if (clip == null) {
      // The clip was erased: nothing left to show.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) closeOwnRoute(context);
      });
      return const SizedBox(height: 80);
    }
    final plugin = rack.plugins.where((p) => p.id == slotId).firstOrNull;
    final controls = _ClipControls(clip: clip, engine: engine);

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _title(l10n, plugin),
            const SizedBox(height: 14),
            controls.firstRow(l10n),
            const SizedBox(height: 10),
            controls.volume(l10n),
            const SizedBox(height: 6),
            // A detached block's clip stays on its instrument's lane.
            if (blockId == null) ...[
              _PlaysOn(clip: clip, engine: engine, current: plugin),
              const SizedBox(height: 16),
            ] else
              const SizedBox(height: 10),
            Text(
              l10n.looperClipLayers,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            for (final (i, layer) in clip.layers.indexed)
              _LayerRow(index: i, layer: layer, engine: engine),
            const SizedBox(height: 12),
            _actions(context, l10n, engine, clip, plugin),
          ],
        ),
      ),
    );
  }

  /// "Instrument · Part", in the part's colour.
  Widget _title(AppLocalizations l10n, PluginInstance? plugin) {
    final name = plugin == null
        ? l10n.looperGridInstrumentGone
        : looperInstrumentLabel(l10n, plugin);
    return Row(
      children: [
        Container(
          width: 6,
          height: 22,
          decoration: BoxDecoration(
            color: partColor(part),
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            '$name · ${partName(l10n, part)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }

  /// Record one more layer on this cell, and erase the whole clip.
  Widget _actions(
    BuildContext context,
    AppLocalizations l10n,
    LooperEngine engine,
    SequencerClip clip,
    PluginInstance? plugin,
  ) {
    final session = engine.projectSession;
    final source = slotId;
    // Recording a pass records the part's clip, from its cell on the grid:
    // a detached block's clip is written on the piano roll.
    final canRecord = blockId == null &&
        plugin != null &&
        source != null &&
        !engine.passPending(session) &&
        session.state != LooperState.waitingForBar &&
        (part == null || engine.sectionsActive);
    return Wrap(
      spacing: 10,
      runSpacing: 8,
      children: [
        FilledButton.icon(
          onPressed: canRecord
              ? () {
                  engine.recordCell(kProjectLooperId, source, part);
                  // The pass is followed on the grid, where its cell
                  // turns red and the play strip is at hand.
                  returnToGrid(context);
                }
              : null,
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFFE53935)),
          icon: const Icon(Icons.fiber_manual_record, size: 18),
          label: Text(l10n.looperClipAddLayer),
        ),
        OutlinedButton.icon(
          onPressed: () {
            for (final layer in [...clip.layers]) {
              engine.removeTrack(kProjectLooperId, layer.id);
            }
          },
          style: OutlinedButton.styleFrom(foregroundColor: const Color(0xFFFF8A80)),
          icon: const Icon(Icons.delete_outline, size: 18),
          label: Text(l10n.looperClipErase),
        ),
      ],
    );
  }
}

/// The clip's own settings, shown from its first layer and set on all of
/// them, so its layers keep playing together.
class _ClipControls {
  final SequencerClip clip;
  final LooperEngine engine;

  const _ClipControls({required this.clip, required this.engine});

  LoopTrack get _first => clip.layers.first;

  /// Speed, reverse and mute, on one line when it fits.
  Widget firstRow(AppLocalizations l10n) {
    final muted = clip.layers.every((l) => l.muted);
    return Wrap(
      spacing: 10,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: 210,
          child: GFSegmentedChoice(
            options: [
              l10n.looperHalfSpeed,
              l10n.looperNormalSpeed,
              l10n.looperDoubleSpeed,
            ],
            selectedIndex: LoopTrackSpeed.values.indexOf(_first.speed),
            onChanged: (i) => _forEach(
              (l) => engine.setSpeed(kProjectLooperId, l.id, LoopTrackSpeed.values[i]),
            ),
          ),
        ),
        GFPadToggle(
          value: _first.reversed,
          label: l10n.looperReverse,
          accent: const Color(0xFFC084FC),
          onChanged: (on) => _forEach((l) {
            if (l.reversed != on) engine.toggleReverse(kProjectLooperId, l.id);
          }),
        ),
        GFPadToggle(
          value: muted,
          label: l10n.looperMute,
          onChanged: (on) => _forEach((l) {
            if (l.muted != on) engine.toggleMute(kProjectLooperId, l.id);
          }),
        ),
      ],
    );
  }

  /// How loud the clip plays.
  Widget volume(AppLocalizations l10n) {
    final pct = (_first.volumeScale * 100).round();
    return Row(
      children: [
        Text(l10n.looperVolume, style: const TextStyle(color: _kMuted, fontSize: 12)),
        Expanded(
          child: Slider(
            value: _first.volumeScale,
            semanticFormatterCallback: (v) => '${(v * 100).round()} %',
            onChanged: (v) =>
                _forEach((l) => engine.setVolume(kProjectLooperId, l.id, v)),
          ),
        ),
        SizedBox(
          width: 44,
          child: Text(
            '$pct %',
            textAlign: TextAlign.right,
            style: const TextStyle(color: Color(0xFFD6D6E0), fontSize: 12),
          ),
        ),
      ],
    );
  }

  /// Applies [change] to every layer of the clip.
  void _forEach(void Function(LoopTrack layer) change) {
    for (final layer in [...clip.layers]) {
      change(layer);
    }
  }
}

/// The instrument the clip plays on, which the user can change: the clip
/// then moves to that instrument's row (its layers join a clip already
/// there in the same part).
class _PlaysOn extends StatelessWidget {
  final SequencerClip clip;
  final LooperEngine engine;
  final PluginInstance? current;

  const _PlaysOn({
    required this.clip,
    required this.engine,
    required this.current,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final rack = context.read<RackState>();
    final instruments = [
      for (final p in rack.plugins)
        if (p.midiChannel > 0) p,
    ];
    return Row(
      children: [
        Text(l10n.looperClipPlaysOn, style: const TextStyle(color: _kMuted, fontSize: 12)),
        const SizedBox(width: 10),
        Flexible(
          child: DropdownButton<String>(
            value: current?.id,
            isExpanded: true,
            hint: Text(l10n.looperGridInstrumentGone),
            dropdownColor: const Color(0xFF1C1C2A),
            items: [
              for (final p in instruments)
                DropdownMenuItem(
                  value: p.id,
                  child: Text(
                    looperInstrumentLabel(l10n, p),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (id) {
              if (id == null || id == current?.id) return;
              for (final layer in [...clip.layers]) {
                engine.setTrackSource(kProjectLooperId, layer.id, id);
              }
              // The clip left this row: its sheet has nothing left to show.
              Navigator.of(context).pop();
            },
          ),
        ),
      ],
    );
  }
}

/// One layer (recording pass) of the clip: its number and notes, mute, and
/// erase.
class _LayerRow extends StatelessWidget {
  final int index;
  final LoopTrack layer;
  final LooperEngine engine;

  const _LayerRow({
    required this.index,
    required this.layer,
    required this.engine,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final notes = splitNotes(layer.events, layer.lengthInBeats).notes.length;
    return Row(
      children: [
        Expanded(
          child: Text(
            '${l10n.looperClipLayer(index + 1)} · ${l10n.looperClipNotes(notes)}',
            style: TextStyle(
              color: layer.muted ? _kMuted : const Color(0xFFD6D6E0),
              fontSize: 13,
            ),
          ),
        ),
        IconButton(
          tooltip: layer.muted ? l10n.looperClipLayerUnmute : l10n.looperClipLayerMute,
          icon: Icon(
            layer.muted ? Icons.volume_off : Icons.volume_up,
            color: layer.muted ? const Color(0xFFFFB74D) : _kMuted,
          ),
          onPressed: () => engine.toggleMute(kProjectLooperId, layer.id),
        ),
        IconButton(
          tooltip: l10n.looperClipEraseLayer,
          icon: const Icon(Icons.delete_outline, color: _kMuted),
          onPressed: () => engine.removeTrack(kProjectLooperId, layer.id),
        ),
      ],
    );
  }
}
