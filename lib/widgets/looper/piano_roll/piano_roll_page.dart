import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/loop_track.dart';
import '../../../models/plugin_instance.dart';
import '../../../models/sequencer.dart';
import '../../../models/song_part.dart';
import '../../../services/looper_engine.dart';
import '../../../services/rack_state.dart';
import '../../../services/song_structure.dart';
import '../../../services/transport_engine.dart';
import '../../rack/looper_labels.dart';
import '../../song_form_editor.dart' show blockColor;
import '../looper_clip_sheet.dart';
import '../looper_grid.dart' show looperBlockName, partColor, partName;
import '../looper_routes.dart';
import '../../../models/drum_generator_plugin_instance.dart';
import '../../../models/grooveforge_keyboard_plugin.dart';
import 'drum_grid_canvas.dart';
import 'piano_roll_canvas.dart';
import '../tracker/tracker_page.dart';

const Color _kBg = Color(0xFF101016);
const Color _kBar = Color(0xFF16161E);
const Color _kBorder = Color(0xFF2A2A3F);
const Color _kMuted = Color(0xFF9D9DB0);

/// How long a note drawn or moved sounds, so the user hears what they
/// placed.
const Duration _kAuditionLength = Duration(milliseconds: 250);

/// The grids the notes can snap to.
const List<LoopQuantize> _kGrids = [
  LoopQuantize.quarter,
  LoopQuantize.eighth,
  LoopQuantize.sixteenth,
  LoopQuantize.thirtySecond,
];

/// Opens the clip that the instrument [slotId] plays in [part] (null: the
/// free column) on the piano roll, full screen.
///
/// [createdLayerId] names a layer the grid just made empty for the user to
/// write in: if they leave without writing a note, it is taken away again.
/// [blockId] opens the own clip of that detached block instead of its
/// part's.
Future<void> openPianoRoll(
  BuildContext context, {
  required String? slotId,
  required SongPart? part,
  String? createdLayerId,
  String? blockId,
}) {
  return Navigator.of(context).push(MaterialPageRoute<void>(
    settings: const RouteSettings(name: kPianoRollRouteName),
    builder: (_) => PianoRollPage(
      slotId: slotId,
      part: part,
      createdLayerId: createdLayerId,
      blockId: blockId,
    ),
  ));
}

/// The piano roll of one clip: its notes to draw and change, every layer
/// shown in its colour, the song's chords above.
///
/// The header says, before anything is changed, which blocks of the song
/// the clip plays in: a chorus clip is every chorus, and a note drawn here
/// is heard in all of them.
class PianoRollPage extends StatefulWidget {
  /// The clip's instrument (its track).
  final String? slotId;

  /// The clip's part, or null for the free column.
  final SongPart? part;

  /// A layer made for this visit, removed again if left empty.
  final String? createdLayerId;

  /// The detached block whose own clip is edited; null for the part's clip,
  /// which every block of the part that is not detached plays.
  final String? blockId;

  /// Creates the piano roll of a clip.
  const PianoRollPage({
    super.key,
    required this.slotId,
    required this.part,
    this.createdLayerId,
    this.blockId,
  });

  @override
  State<PianoRollPage> createState() => _PianoRollPageState();
}

class _PianoRollPageState extends State<PianoRollPage> {
  late final LooperEngine _engine = context.read<LooperEngine>();
  final GlobalKey<PianoRollCanvasState> _canvas = GlobalKey();

  /// The layer the notes drawn go to; null: the clip's first.
  String? _targetLayerId;

  /// The grid notes snap to.
  LoopQuantize _grid = LoopQuantize.sixteenth;

  /// Whether the layers' panel is open.
  bool _layersOpen = false;

  /// Whether the clip shows as a drum grid rather than a piano roll;
  /// null until the instrument is known, then it starts on the grid for a
  /// drum instrument ([_isDrumInstrument]).
  bool? _drumGrid;

  /// Whether a note is selected, for the Erase button.
  bool _hasSelection = false;

  /// Note-offs waiting to end the notes played to be heard.
  final List<Timer> _auditions = [];

  @override
  void initState() {
    super.initState();
    _targetLayerId = widget.createdLayerId;
    final clip = _clip();
    final q = clip?.layers.first.quantize;
    if (q != null && q != LoopQuantize.off) _grid = q;
  }

  @override
  void dispose() {
    for (final t in _auditions) {
      t.cancel();
    }
    _dropEmptyCreatedLayer();
    super.dispose();
  }

  /// Takes away the layer made for this visit when nothing was written in
  /// it: an empty clip would only sit on the grid.
  ///
  /// Called from [dispose], while the framework is tearing the page down
  /// and refuses rebuilds: the removal, which notifies the grid, waits for
  /// that to finish.
  void _dropEmptyCreatedLayer() {
    final id = widget.createdLayerId;
    if (id == null) return;
    final engine = _engine;
    scheduleMicrotask(() {
      final layer =
          engine.projectSession.tracks.where((t) => t.id == id).firstOrNull;
      if (layer != null && layer.events.isEmpty) {
        engine.removeTrack(kProjectLooperId, id);
      }
    });
  }

  /// The track of the clip's instrument, as the looper holds it now.
  SequencerTrack? _track() => groupIntoTracks(_engine.projectSession.tracks)
      .where((t) => t.slotId == widget.slotId)
      .firstOrNull;

  /// The clip being edited, as the looper holds it now.
  SequencerClip? _clip() {
    final blockId = widget.blockId;
    final track = _track();
    return blockId == null ? track?.clipFor(widget.part) : track?.detachedClip(blockId);
  }

  /// Plays [pitch] for a moment on the clip's instrument.
  void _audition(int pitch, int velocity) {
    final slotId = widget.slotId;
    if (slotId == null) return;
    final rack = context.read<RackState>();
    rack.replayLoopNote(slotId, 0x90, pitch, velocity);
    late final Timer timer;
    timer = Timer(_kAuditionLength, () {
      rack.replayLoopNote(slotId, 0x80, pitch, 0);
      _auditions.remove(timer);
    });
    _auditions.add(timer);
  }

  /// Plays the song from the clip's part, or stops it.
  void _togglePlay(SongStructure song, TransportEngine transport) {
    if (transport.isPlaying) {
      _engine.stop(kProjectLooperId);
      transport.stop();
      return;
    }
    final part = widget.part;
    if (part != null) {
      // A detached block's clip is heard in its block; a part's, in the
      // first of its blocks.
      final blockId = widget.blockId;
      final block = blockId == null
          ? song.form.blocks.indexWhere((b) => b.part == part)
          : song.form.blocks.indexWhere((b) => b.id == blockId);
      if (block >= 0) song.startAtBlock(block);
    }
    _engine.startPlayback(kProjectLooperId);
    if (!transport.isPlaying) transport.play();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final engine = context.watch<LooperEngine>();
    final rack = context.watch<RackState>();
    final song = context.watch<SongStructure>();
    final transport = context.watch<TransportEngine>();
    final clip = _clip();
    if (clip == null) {
      // The clip was erased (from its settings): nothing left to edit.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) closeOwnRoute(context);
      });
      return const Scaffold(backgroundColor: _kBg);
    }
    final target = clip.layers
            .where((l) => l.id == _targetLayerId)
            .firstOrNull ??
        clip.layers.first;
    final plugin = rack.plugins.where((p) => p.id == widget.slotId).firstOrNull;
    final length = _clipLength(clip);
    final drumGrid = _drumGrid ??= _isDrumInstrument(plugin);

    return Scaffold(
      backgroundColor: _kBg,
      body: SafeArea(
        child: Column(
          children: [
            _Header(
              title: _title(l10n, plugin),
              part: widget.part,
              song: song,
              track: _track(),
              blockId: widget.blockId,
              playing: transport.isPlaying,
              grid: _grid,
              hasSelection: _hasSelection && !drumGrid,
              layersOpen: _layersOpen,
              drumGrid: drumGrid,
              onDrumGrid: (on) => setState(() => _drumGrid = on),
              onPlay: () => _togglePlay(song, transport),
              onGrid: (g) => setState(() => _grid = g),
              onErase: () => _canvas.currentState?.deleteSelected(),
              onLayers: () => setState(() => _layersOpen = !_layersOpen),
              onTracker: widget.blockId != null
                  ? null
                  : () => openTracker(context, part: widget.part, slotId: widget.slotId),
              onSettings: () => showLooperClipSheet(
                context,
                slotId: widget.slotId,
                part: widget.part,
                blockId: widget.blockId,
              ),
            ),
            Expanded(
              child: Row(
                children: [
                  Expanded(
                    child: drumGrid
                        ? _drums(clip, target, length, engine, transport)
                        : PianoRollCanvas(
                      key: _canvas,
                      layers: clip.layers,
                      targetLayerId: target.id,
                      length: length,
                      grid: _grid.gridBeats,
                      barBeats: transport.timeSigNumerator.toDouble(),
                      chords: _chords(song, length, transport.timeSigNumerator),
                      ghosts: _ghosts(engine),
                      playing: engine.projectSession.isPlayingActive,
                      phase: () => engine.playbackPhase(kProjectLooperId, target),
                      onCommit: (id, notes) =>
                          engine.setLayerNotes(kProjectLooperId, id, notes),
                      onPickLayer: (id) => setState(() => _targetLayerId = id),
                      onAudition: _audition,
                      onSelection: (on) => setState(() => _hasSelection = on),
                    ),
                  ),
                  if (_layersOpen)
                    _LayersPanel(
                      clip: clip,
                      targetId: target.id,
                      engine: engine,
                      onPick: (id) => setState(() => _targetLayerId = id),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Whether [plugin] plays drums: a Drum Generator, or a keyboard on the
  /// soundfont's drum bank (128) or on MIDI channel 10.
  static bool _isDrumInstrument(PluginInstance? plugin) {
    if (plugin is DrumGeneratorPluginInstance) return true;
    if (plugin is GrooveForgeKeyboardPlugin) {
      return plugin.bank == 128 || plugin.midiChannel == 10;
    }
    return false;
  }

  /// The clip as a drum grid: the same layers and notes as the piano roll,
  /// a row per drum, on the grid's step (a sixteenth when the grid is off).
  Widget _drums(SequencerClip clip, LoopTrack target, double length,
      LooperEngine engine, TransportEngine transport) {
    final step = _grid.gridBeats > 0 ? _grid.gridBeats : 0.25;
    return DrumGridCanvas(
      layers: clip.layers,
      targetLayerId: target.id,
      length: length,
      barBeats: transport.timeSigNumerator.toDouble(),
      step: step,
      playing: engine.projectSession.isPlayingActive,
      phase: () => engine.playbackPhase(kProjectLooperId, target),
      onCommit: (id, notes) => engine.setLayerNotes(kProjectLooperId, id, notes),
      onAudition: _audition,
    );
  }

  /// "Instrument · Part".
  String _title(AppLocalizations l10n, PluginInstance? plugin) {
    final name = plugin == null
        ? l10n.looperGridInstrumentGone
        : looperInstrumentName(l10n, plugin);
    final song = context.read<SongStructure>();
    final block = song.form.blocks.indexWhere((b) => b.id == widget.blockId);
    final where = widget.blockId != null && block >= 0
        ? looperBlockName(l10n, song.form, block)
        : partName(l10n, widget.part);
    return '$name · $where';
  }

  /// The clip's length in beats: its longest layer, at least one bar.
  double _clipLength(SequencerClip clip) => clip.layers
      .map((l) => l.lengthInBeats ?? 0)
      .fold(_engine.beatsPerBar.toDouble(), math.max);

  /// The song's chords for the clip's part, bar after bar over the clip: a
  /// grid shorter than the clip repeats. None for a free clip.
  List<ChordSpan> _chords(SongStructure song, double length, int barBeats) {
    final part = widget.part;
    if (part == null) return const [];
    final bars = song.chordsFor(part);
    if (bars.isEmpty) return const [];
    final spans = <ChordSpan>[];
    final count = (length / barBeats).ceil();
    for (var bar = 0; bar < count; bar++) {
      final slots = bars[bar % bars.length].slots;
      final step = barBeats / slots.length;
      for (final (i, symbol) in slots.indexed) {
        if (symbol == null || symbol.isEmpty) continue;
        final start = bar * barBeats + i * step;
        spans.add((symbol: symbol, start: start, end: start + step));
      }
    }
    return spans;
  }

  /// The notes the other tracks play in the same part, heard together
  /// with this clip.
  List<ClipNote> _ghosts(LooperEngine engine) => [
        for (final track in groupIntoTracks(engine.projectSession.tracks))
          if (track.slotId != widget.slotId)
            for (final layer in track.clipFor(widget.part)?.layers ?? const <LoopTrack>[])
              if (!layer.muted)
                ...splitNotes(layer.events, layer.lengthInBeats).notes,
      ];
}

// ── Header ────────────────────────────────────────────────────────────────────

/// The piano roll's top: back, the clip's name, which blocks it plays in,
/// then play, the grid, erase, layers and the clip's settings. Below 900 px
/// the blocks go to a second line.
class _Header extends StatelessWidget {
  final String title;
  final SongPart? part;
  final SongStructure song;
  final SequencerTrack? track;
  final String? blockId;
  final bool playing;
  final LoopQuantize grid;
  final bool hasSelection;
  final bool layersOpen;
  final bool drumGrid;
  final ValueChanged<bool> onDrumGrid;
  final VoidCallback onPlay;
  final ValueChanged<LoopQuantize> onGrid;
  final VoidCallback onErase;
  final VoidCallback onLayers;

  /// Opens the clip's part in the tracker; null for a detached block's
  /// clip, which the tracker does not show.
  final VoidCallback? onTracker;
  final VoidCallback onSettings;

  const _Header({
    required this.title,
    required this.part,
    required this.song,
    required this.track,
    required this.blockId,
    required this.playing,
    required this.grid,
    required this.hasSelection,
    required this.layersOpen,
    required this.drumGrid,
    required this.onDrumGrid,
    required this.onPlay,
    required this.onGrid,
    required this.onErase,
    required this.onLayers,
    required this.onTracker,
    required this.onSettings,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return LayoutBuilder(builder: (context, box) {
      final wide = box.maxWidth >= 900;
      final link = LinkedBlocks(part: part, song: song, track: track, blockId: blockId);
      return DecoratedBox(
        decoration: const BoxDecoration(
          color: _kBar,
          border: Border(bottom: BorderSide(color: _kBorder)),
        ),
        child: Column(
          children: [
            SizedBox(
              height: 48,
              child: Row(
                children: [
                  const BackButton(color: Color(0xFFD6D6E0)),
                  Container(
                    width: 6,
                    height: 22,
                    decoration: BoxDecoration(
                      color: partColor(part),
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  if (wide) ...[
                    const SizedBox(width: 14),
                    Flexible(child: link),
                  ],
                  const Spacer(),
                  if (wide) _modeButton(l10n, label: box.maxWidth >= 1200),
                  ..._actions(l10n, wide: wide),
                ],
              ),
            ),
            if (!wide)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                child: Row(children: [
                  Expanded(
                    child: Align(alignment: Alignment.centerLeft, child: link),
                  ),
                  if (onTracker != null)
                    SizedBox(height: 32, child: _trackerButton(l10n)),
                  SizedBox(height: 32, child: _modeButton(l10n)),
                ]),
              ),
          ],
        ),
      );
    });
  }

  /// Switches between the piano roll and the drum grid, naming the other;
  /// an icon alone when [label] is false (a tablet's header has no room).
  Widget _modeButton(AppLocalizations l10n, {bool label = true}) {
    if (!label) {
      return IconButton(
        tooltip: drumGrid ? l10n.pianoRollModeNotes : l10n.pianoRollModeDrums,
        icon: Icon(drumGrid ? Icons.piano : Icons.grid_view),
        color: const Color(0xFFFFD8A6),
        onPressed: () => onDrumGrid(!drumGrid),
      );
    }
    return TextButton.icon(
        style: TextButton.styleFrom(
          foregroundColor: const Color(0xFFFFD8A6),
          visualDensity: VisualDensity.compact,
        ),
        icon: Icon(drumGrid ? Icons.piano : Icons.grid_view, size: 18),
        label: Text(
          drumGrid ? l10n.pianoRollModeNotes : l10n.pianoRollModeDrums,
          style: const TextStyle(fontSize: 12),
        ),
        onPressed: () => onDrumGrid(!drumGrid),
      );
  }

  /// Opens the clip's part in the tracker.
  Widget _trackerButton(AppLocalizations l10n) => IconButton(
        tooltip: l10n.trackerOpenTooltip,
        icon: const Icon(Icons.view_list),
        color: const Color(0xFFD6D6E0),
        onPressed: onTracker,
      );

  /// The header's buttons; below 900 px ([wide] false) the tracker's goes
  /// to the second line, the first having no room for it.
  List<Widget> _actions(AppLocalizations l10n, {required bool wide}) => [
        IconButton(
          tooltip: playing ? l10n.pianoRollStop : l10n.pianoRollPlay,
          icon: Icon(playing ? Icons.stop : Icons.play_arrow,
              color: playing ? const Color(0xFFFF8A80) : const Color(0xFF56E39F)),
          onPressed: onPlay,
        ),
        PopupMenuButton<LoopQuantize>(
          tooltip: l10n.pianoRollGrid,
          initialValue: grid,
          onSelected: onGrid,
          itemBuilder: (_) => [
            for (final g in _kGrids) PopupMenuItem(value: g, child: Text(g.label)),
          ],
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(children: [
              const Icon(Icons.grid_on, size: 18, color: _kMuted),
              const SizedBox(width: 4),
              Text(grid.label, style: const TextStyle(color: Colors.white, fontSize: 13)),
            ]),
          ),
        ),
        IconButton(
          tooltip: l10n.pianoRollErase,
          icon: const Icon(Icons.delete_outline),
          color: const Color(0xFFD6D6E0),
          onPressed: hasSelection ? onErase : null,
        ),
        IconButton(
          tooltip: l10n.looperClipLayers,
          isSelected: layersOpen,
          icon: const Icon(Icons.layers_outlined),
          selectedIcon: const Icon(Icons.layers),
          color: const Color(0xFFD6D6E0),
          onPressed: onLayers,
        ),
        if (onTracker != null && wide) _trackerButton(l10n),
        IconButton(
          tooltip: l10n.pianoRollClipSettings,
          icon: const Icon(Icons.tune),
          color: const Color(0xFFD6D6E0),
          onPressed: onSettings,
        ),
        Builder(
          builder: (context) => IconButton(
            tooltip: l10n.pianoRollHelpTooltip,
            icon: const Icon(Icons.help_outline, size: 20),
            color: _kMuted,
            onPressed: () => _showHelp(context, l10n, drumGrid),
          ),
        ),
        const SizedBox(width: 4),
      ];

  /// How to draw, move, resize and erase notes, and move around.
  void _showHelp(BuildContext context, AppLocalizations l10n, bool drums) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.pianoRollHelpTooltip),
        content: SingleChildScrollView(
          child: Text(drums ? l10n.drumGridHelp : l10n.pianoRollHelp),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(MaterialLocalizations.of(context).closeButtonLabel),
          ),
        ],
      ),
    );
  }
}

/// Which blocks of the song the clip plays in, said and shown: "Changes
/// all 3 Chorus blocks" beside the song as a strip of blocks, those of the
/// clip's part lit. A free clip plays all along.
class LinkedBlocks extends StatelessWidget {
  final SongPart? part;
  final SongStructure song;

  /// The clip's track, to tell its part's blocks that are detached.
  final SequencerTrack? track;

  /// The detached block edited, or null for the part's clip.
  final String? blockId;

  /// Creates the line for the clip of [track] in [part] ([blockId]: a
  /// detached block's own clip).
  const LinkedBlocks({
    super.key,
    required this.part,
    required this.song,
    required this.track,
    required this.blockId,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final part = this.part;
    if (part == null) {
      return Text(l10n.pianoRollFree,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: _kMuted, fontSize: 12));
    }
    final blocks = song.form.blocks;
    final lit = _reached(part);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(_icon(part, lit), size: 15, color: Colors.white),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            _sentence(l10n, part, lit),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 120,
          height: 14,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              for (final (i, b) in blocks.indexed)
                Expanded(
                  flex: math.max(1, song.blockBars(b)),
                  child: Container(
                    margin: const EdgeInsets.symmetric(horizontal: 0.5),
                    height: lit.contains(i) ? 14 : 6,
                    decoration: BoxDecoration(
                      color: lit.contains(i)
                          ? blockColor(b.kind)
                          : blockColor(b.kind).withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// The blocks an edit here is heard in: the detached block alone, or
  /// every block of [part] that is not detached on this track.
  List<int> _reached(SongPart part) {
    final blocks = song.form.blocks;
    final own = blockId;
    if (own != null) {
      return [
        for (final (i, b) in blocks.indexed)
          if (b.id == own) i,
      ];
    }
    return [
      for (final (i, b) in blocks.indexed)
        if (b.part == part && (b.id == null || track?.detachedClip(b.id!) == null)) i,
    ];
  }

  /// A link when the edit reaches several blocks, a broken one for a
  /// detached block, a square for a block alone.
  IconData _icon(SongPart part, List<int> lit) {
    if (blockId != null) return Icons.link_off;
    return lit.length > 1 ? Icons.link : Icons.crop_square;
  }

  /// Which blocks the edit changes, in words.
  String _sentence(AppLocalizations l10n, SongPart part, List<int> lit) {
    final name = partName(l10n, part);
    final form = song.form;
    if (blockId != null) {
      final where = lit.isEmpty ? name : looperBlockName(l10n, form, lit.first);
      return l10n.pianoRollDetached(where, name);
    }
    final total = form.blocks.where((b) => b.part == part).length;
    if (lit.length < total) return l10n.pianoRollLinkedSome(lit.length, total, name);
    return total > 1 ? l10n.pianoRollLinked(total, name) : l10n.pianoRollOneBlock(name);
  }
}

// ── Layers ────────────────────────────────────────────────────────────────────

/// The clip's layers down the right: pick the one the notes drawn go to,
/// and mute any of them.
class _LayersPanel extends StatelessWidget {
  final SequencerClip clip;
  final String targetId;
  final LooperEngine engine;
  final ValueChanged<String> onPick;

  const _LayersPanel({
    required this.clip,
    required this.targetId,
    required this.engine,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      width: 230,
      decoration: const BoxDecoration(
        color: _kBar,
        border: Border(left: BorderSide(color: _kBorder)),
      ),
      child: ListView(
        padding: const EdgeInsets.all(8),
        children: [
          for (final (i, layer) in clip.layers.indexed)
            _layerTile(l10n, i, layer),
        ],
      ),
    );
  }

  Widget _layerTile(AppLocalizations l10n, int index, LoopTrack layer) {
    final picked = layer.id == targetId;
    final notes = splitNotes(layer.events, layer.lengthInBeats).notes.length;
    final color = layerColor(index);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Material(
        color: const Color(0xFF1C1C2A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: picked ? Colors.white : _kBorder),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => onPick(layer.id),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 0, 4),
            child: Row(
              children: [
                Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: layer.muted ? Colors.transparent : color,
                    border: Border.all(color: color),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l10n.looperClipLayer(index + 1),
                          style: const TextStyle(
                              color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600)),
                      Text(
                        picked ? l10n.pianoRollLayerTarget : l10n.looperClipNotes(notes),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: _kMuted, fontSize: 11),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: layer.muted
                      ? l10n.looperClipLayerUnmute
                      : l10n.looperClipLayerMute,
                  icon: Icon(layer.muted ? Icons.volume_off : Icons.volume_up,
                      size: 20,
                      color: layer.muted ? const Color(0xFFFFB74D) : _kMuted),
                  onPressed: () => engine.toggleMute(kProjectLooperId, layer.id),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
