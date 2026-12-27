import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/drum_song_form.dart';
import '../../models/library_sound.dart';
import '../../models/loop_track.dart';
import '../../models/plugin_instance.dart';
import '../../models/sequencer.dart';
import '../../models/song_part.dart';
import '../../services/looper_engine.dart';
import '../../services/generator_routing.dart';
import '../../services/rack_state.dart';
import '../../services/song_structure.dart';
import '../rack/looper_labels.dart';
import '../song_form_editor.dart' show blockColor, songPartLabel;
import '../song_form_link.dart';
import 'freeze_help.dart' show generatorBandDecoration, kFreezeColor, kGeneratorColor;
import 'generator_freeze_sheet.dart';
import 'piano_roll/piano_roll_page.dart';
import 'sound_library_sheet.dart';
import 'tracker/tracker_page.dart';

// ── Look ──────────────────────────────────────────────────────────────────────

/// Background of a row's head and of the column heads.
const Color _kHeadBg = Color(0xFF16161E);

/// Border of a row's head.
const Color _kHeadBorder = Color(0xFF262631);

/// Dashed outline of an empty cell, and its "+".
const Color _kEmptyBorder = Color(0xFF2E2E3A);
const Color _kEmptyPlus = Color(0xFF6A6A7A);

/// Secondary text: instrument names, hints.
const Color _kMuted = Color(0xFF9D9DB0);

/// Colour of the free column, which no part of the song form owns.
const Color _kFreeColor = Color(0xFF56E39F);

/// Red of a cell being recorded.
const Color _kRec = Color(0xFFE53935);

/// The colours given to the tracks' monograms, in turn, so rows tell apart.
const List<Color> _kTrackColors = [
  Color(0xFF56E39F),
  Color(0xFFFFB74D),
  Color(0xFF90CAF9),
  Color(0xFFF48FB1),
  Color(0xFFCE93D8),
  Color(0xFFFFF176),
  Color(0xFF80CBC4),
  Color(0xFFBCAAA4),
];

/// The [index]th colour of the tracks' palette, wrapping round: for other
/// screens that tell several things apart the way the grid tells rows.
Color looperTrackColor(int index) =>
    _kTrackColors[index % _kTrackColors.length];

/// Width of the row heads (monogram and name).
const double kLooperHeadWidth = 64;

/// Narrowest a column gets before the grid scrolls sideways.
const double _kMinColumn = 92;

/// Space between cells.
const double _kGap = 6;

/// Colour of the column of [part] (null: the free column).
Color partColor(SongPart? part) =>
    part == null ? _kFreeColor : blockColor(part.kind);

/// Name of the column of [part] (null: the free column).
String partName(AppLocalizations l10n, SongPart? part) =>
    part == null ? l10n.looperGridFree : songPartLabel(l10n, part);

/// The name of the block at [index] of [form]: its part, numbered when the
/// part comes back ("Chorus 2").
String looperBlockName(AppLocalizations l10n, DrumSongForm form, int index) {
  final part = form.blocks[index].part;
  final times = form.blocks.where((b) => b.part == part).length;
  final name = partName(l10n, part);
  if (times < 2) return name;
  final number = form.blocks.take(index + 1).where((b) => b.part == part).length;
  return l10n.looperSongBlockName(name, number);
}

/// The indices of the blocks that play the same clip as block [index] on
/// [track]: every block of its part that is not detached, or the block
/// alone when it is detached or plays nothing.
List<int> looperLinkedBlocks(DrumSongForm form, SequencerTrack? track, int index) {
  final clip = track?.clipOfBlock(form.blocks[index]);
  if (clip == null || clip.detached) return [index];
  return [
    for (final (i, b) in form.blocks.indexed)
      if (identical(track!.clipOfBlock(b), clip)) i,
  ];
}

// ── Rows ──────────────────────────────────────────────────────────────────────

/// One row of the grid: an instrument of the rack, a sound track (a
/// library sound on a hidden Chip, [soundTrack] set), or a track whose
/// instrument was removed (then [plugin] is null).
class LooperRow {
  /// Slot id the row's clips play on; null for loops that never had one.
  final String? slotId;

  /// The instrument, when it is still in the rack.
  final PluginInstance? plugin;

  /// The row's clips, when it has any.
  final SequencerTrack? track;

  /// Colour of the row's monogram.
  final Color color;

  /// The sound track the row is, when it plays a library sound rather
  /// than a module of the rack. Its [plugin] is the hidden instance, null
  /// when its sound is gone.
  final SoundTrack? soundTrack;

  const LooperRow(
    this.slotId,
    this.plugin,
    this.track,
    this.color, {
    this.soundTrack,
  });

  /// Whether the row plays a library sound.
  bool get isSound => soundTrack != null;

  /// Whether the row is a Drum or Bass Generator's line: it plays what the
  /// generator makes up, unless it is frozen into clips.
  bool get isGenerator => isNoteGenerator(plugin);
}

/// The rows of the grid: every instrument of the rack that plays notes and
/// every Drum and Bass Generator, in rack order, then the [soundTracks]
/// (library sounds), then the tracks whose instrument is gone.
List<LooperRow> looperRows(
  RackState rack,
  List<SequencerTrack> tracks, {
  List<SoundTrack> soundTracks = const [],
}) {
  final rows = <LooperRow>[];
  Color next() => _kTrackColors[rows.length % _kTrackColors.length];
  SequencerTrack? trackOf(String id) =>
      tracks.where((t) => t.slotId == id).firstOrNull;
  for (final p in rack.plugins) {
    // A Vocoder takes notes by slot. A Bass Generator has no channel, but
    // its line is a row like the drums'.
    if (p.midiChannel <= 0 && !isNoteGenerator(p)) continue;
    rows.add(LooperRow(p.id, p, trackOf(p.id), next()));
  }
  for (final st in soundTracks) {
    final id = st.voiceId;
    rows.add(LooperRow(id, rack.soundVoice(id), trackOf(id), next(), soundTrack: st));
  }
  final shown = {for (final r in rows) r.slotId};
  for (final track in tracks) {
    if (shown.contains(track.slotId)) continue;
    rows.add(LooperRow(track.slotId, null, track, next()));
  }
  return rows;
}

/// The columns of the grid: each part of the song form once, in the order
/// the song first plays it, then the free column (null), which is always
/// there for loops played live.
List<SongPart?> _columns(SongStructure song, bool sectionsActive) => [
      if (sectionsActive) ...song.parts,
      null,
    ];

/// How many blocks of [part] the song plays (0 for the free column).
int _timesPlayed(SongStructure song, SongPart? part) =>
    part == null ? 0 : song.form.blocks.where((b) => b.part == part).length;

// ── Grid ──────────────────────────────────────────────────────────────────────

/// The MIDI Looper / Sequencer's grid: one row per instrument, one column
/// per part of the song form, plus the free column.
///
/// Each cell is a clip (what that instrument plays in that part), or an
/// empty cell that records the next block of its part when tapped, and is
/// written by hand on the piano roll after a long press. Tapping a clip
/// opens it on the piano roll ([openPianoRoll]).
class LooperGrid extends StatelessWidget {
  /// Creates the grid of the project's looper.
  const LooperGrid({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final engine = context.watch<LooperEngine>();
    final rack = context.watch<RackState>();
    final song = context.watch<SongStructure>();
    final session = engine.projectSession;
    final rows = looperRows(
      rack,
      groupIntoTracks(session.tracks),
      soundTracks: engine.soundTracks,
    );
    final columns = _columns(song, engine.sectionsActive);
    final compact = GFCompact.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (rows.isEmpty)
            _Message(l10n.looperGridNoInstrument)
          else
            LayoutBuilder(
              builder: (context, box) => _table(
                context,
                box.maxWidth,
                rows,
                columns,
                song,
                engine,
                session,
                compact,
              ),
            ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const ValueKey('looper-add-track'),
              onPressed: () => addSoundTrackFromPicker(context),
              icon: const Icon(Icons.add, size: 18),
              label: Text(l10n.soundLibraryNewTrack),
            ),
          ),
          const SizedBox(height: 4),
          GFHelpText(l10n.looperGridHint),
          // The parts' columns come from the song form: without one, offer
          // to make it.
          if (!engine.sectionsActive) ...[
            const SizedBox(height: 10),
            const Align(alignment: Alignment.centerLeft, child: SongFormLink()),
          ],
        ],
      ),
    );
  }

  /// The heads and the rows, scrolling sideways when the columns would be
  /// narrower than [_kMinColumn].
  Widget _table(
    BuildContext context,
    double width,
    List<LooperRow> rows,
    List<SongPart?> columns,
    SongStructure song,
    LooperEngine engine,
    LooperSession session,
    bool compact,
  ) {
    final n = columns.length;
    final fit = (width - kLooperHeadWidth - _kGap * n) / n;
    final column = math.max(_kMinColumn, fit);
    final rowHeight = compact ? 60.0 : 78.0;
    final pass = engine.passCell(session);

    final table = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _headRow(context, columns, column, song),
        for (final row in rows)
          Padding(
            padding: const EdgeInsets.only(top: _kGap),
            child: SizedBox(
              height: rowHeight,
              child: Row(
                children: [
                  LooperRowHead(row: row, frozen: _frozen(engine, row)),
                  if (row.isGenerator && !_frozen(engine, row))
                    Padding(
                      padding: const EdgeInsets.only(left: _kGap),
                      child: SizedBox(
                        width: column * n + _kGap * (n - 1),
                        child: _GeneratorBand(row: row),
                      ),
                    )
                  else
                    for (final part in columns)
                      Padding(
                        padding: const EdgeInsets.only(left: _kGap),
                        child: SizedBox(
                          width: column,
                          child: _cell(row, part, song, engine, session, pass),
                        ),
                      ),
                ],
              ),
            ),
          ),
      ],
    );
    if (fit >= _kMinColumn) return table;
    return SingleChildScrollView(scrollDirection: Axis.horizontal, child: table);
  }

  /// Whether [row] is a generator's line frozen into clips.
  static bool _frozen(LooperEngine engine, LooperRow row) =>
      row.isGenerator && row.slotId != null && engine.isFrozenLine(row.slotId!);

  /// The column heads: each part's name over its colour.
  Widget _headRow(
    BuildContext context,
    List<SongPart?> columns,
    double column,
    SongStructure song,
  ) {
    final l10n = AppLocalizations.of(context)!;
    return Row(
      children: [
        const SizedBox(width: kLooperHeadWidth),
        for (final part in columns)
          Padding(
            padding: const EdgeInsets.only(left: _kGap),
            child: _ColumnHead(
              width: column,
              name: partName(l10n, part),
              color: partColor(part),
              times: _timesPlayed(song, part),
              onTap: () => openTracker(context, part: part),
            ),
          ),
      ],
    );
  }

  /// The cell of [row] in [part]: being recorded, a clip, or empty.
  Widget _cell(
    LooperRow row,
    SongPart? part,
    SongStructure song,
    LooperEngine engine,
    LooperSession session,
    ({SongPart? part, String? source})? pass,
  ) {
    final slotId = row.slotId;
    final recording = pass != null &&
        pass.part == part &&
        row.plugin != null &&
        !row.isGenerator &&
        (pass.source == null || pass.source == slotId);
    if (recording) {
      return _RecCell(
        session: session,
        engine: engine,
        onTap: () => engine.endPass(kProjectLooperId),
      );
    }
    final clip = row.track?.clipFor(part);
    if (clip != null) {
      return _ClipCell(
        row: row,
        clip: clip,
        engine: engine,
        playing: session.isPlayingActive,
      );
    }
    // A cell records only on an instrument still in the rack, and one at a
    // time: while a pass waits or records, the other cells wait too.
    // A generator's frozen line is written, not played in.
    final canRecord = row.plugin != null &&
        !row.isGenerator &&
        !engine.passPending(session) &&
        session.state != LooperState.waitingForBar;
    final playable = row.plugin != null && slotId != null;
    return _EmptyCell(
      label: (l10n) => l10n.looperGridRecordCell(
        looperRowName(l10n, row),
        partName(l10n, part),
      ),
      onTap: canRecord && slotId != null
          ? () => engine.recordCell(kProjectLooperId, slotId, part)
          : null,
      onWrite: !playable
          ? null
          : row.isSound
              // The tracker writes the clip when its first note goes in.
              ? (context) => openTracker(context, part: part, slotId: slotId)
              : (context) => _write(context, engine, slotId, part),
    );
  }

  /// Makes an empty clip in the cell of [slotId] in [part] and opens it on
  /// the piano roll, to be written note by note.
  void _write(
    BuildContext context,
    LooperEngine engine,
    String slotId,
    SongPart? part,
  ) {
    final layer = engine.createClip(kProjectLooperId, slotId, part);
    openPianoRoll(context, slotId: slotId, part: part, createdLayerId: layer.id);
  }
}

/// The name of [row]'s instrument with its MIDI channel, so two of the
/// same kind tell apart ("GrooveForge Keyboard · channel 2"), or
/// "Instrument removed".
String looperRowName(AppLocalizations l10n, LooperRow row) {
  final plugin = row.plugin;
  if (row.isSound && plugin == null) return l10n.looperGridSoundMissing;
  if (plugin == null) return l10n.looperGridInstrumentGone;
  // A sound track is its sound's name; it has no channel.
  if (row.isSound) return looperInstrumentName(l10n, plugin);
  // A generator has no channel to tell it apart (the bass has none).
  if (row.isGenerator) return looperInstrumentName(l10n, plugin);
  return looperInstrumentLabel(l10n, plugin);
}

/// A line of text in place of the grid, when it has no row to show.
class _Message extends StatelessWidget {
  final String text;
  const _Message(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(color: _kMuted, fontSize: 13),
        ),
      );
}

// ── Heads ─────────────────────────────────────────────────────────────────────

/// The head of a column: the part's name, underlined in its colour, and
/// how many times the song plays it ("×3"), so a change to one clip is
/// read as a change to every block of that part.
class _ColumnHead extends StatelessWidget {
  final double width;
  final String name;
  final Color color;
  final int times;

  /// Opens the part in the tracker.
  final VoidCallback onTap;

  const _ColumnHead({
    required this.width,
    required this.name,
    required this.color,
    required this.times,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Tooltip(
      message: l10n.trackerOpenTooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: _box(l10n),
      ),
    );
  }

  /// The head itself: the part's name over its colour, how many times the
  /// song plays it, and the tracker's icon.
  Widget _box(AppLocalizations l10n) {
    return Container(
      width: width,
      height: 30,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: _kHeadBg,
        borderRadius: BorderRadius.circular(6),
        border: Border(bottom: BorderSide(color: color, width: 3)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (times > 1)
            Text(
              l10n.looperGridTimes(times),
              style: const TextStyle(color: _kMuted, fontSize: 11),
            ),
          const SizedBox(width: 4),
          const Icon(Icons.view_list, size: 14, color: _kMuted),
        ],
      ),
    );
  }
}

/// The head of a row: the instrument's initial in its colour, its name and
/// its MIDI channel. A track whose instrument was removed is greyed and
/// says so.
class LooperRowHead extends StatelessWidget {
  final LooperRow row;

  /// Whether the row is a generator's line frozen into clips: it says so
  /// under the name.
  final bool frozen;

  const LooperRowHead({super.key, required this.row, this.frozen = false});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final head = _head(context, l10n);
    final slotId = row.slotId;
    // A sound track's head opens its sheet: edit, change or remove.
    if (row.isSound && slotId != null) {
      return _tappable(
        label: looperRowName(l10n, row),
        onTap: () => showSoundTrackSheet(context, slotId),
        child: head,
      );
    }
    // A generator's head opens its sheet: freeze, or back to the generator.
    if (!row.isGenerator || slotId == null) return head;
    return Semantics(
      button: true,
      label: frozen
          ? l10n.looperFreezeHeadFrozen(looperRowName(l10n, row))
          : l10n.looperFreezeHead(looperRowName(l10n, row)),
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => showGeneratorFreezeSheet(context, slotId: slotId),
          child: head,
        ),
      ),
    );
  }

  /// A head the player can tap, read as one button.
  Widget _tappable({
    required String label,
    required VoidCallback onTap,
    required Widget child,
  }) =>
      Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: onTap,
            child: child,
          ),
        ),
      );

  /// The head's look: monogram, name, and the channel or the frozen mark.
  Widget _head(BuildContext context, AppLocalizations l10n) {
    final plugin = row.plugin;
    final gone = plugin == null;
    final name = gone
        ? (row.isSound ? l10n.looperGridSoundMissing : l10n.looperGridInstrumentGone)
        : looperInstrumentName(l10n, plugin);
    final color = gone ? _kMuted : row.color;
    return Tooltip(
      message: looperRowName(l10n, row),
      child: Container(
        width: kLooperHeadWidth,
        decoration: BoxDecoration(
          color: _kHeadBg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: _kHeadBorder),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(7),
              ),
              child: gone
                  ? const Icon(Icons.link_off, size: 16, color: Color(0xFF0B0B10))
                  : Text(
                      name.characters.firstOrNull?.toUpperCase() ?? '?',
                      style: const TextStyle(
                        color: Color(0xFF0B0B10),
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
            const SizedBox(height: 3),
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: gone ? _kMuted : const Color(0xFFB9B9C8),
                fontSize: 10,
                fontStyle: gone ? FontStyle.italic : null,
              ),
            ),
            if (frozen)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.ac_unit, size: 10, color: kFreezeColor),
                  const SizedBox(width: 2),
                  Flexible(
                    child: Text(
                      l10n.looperFreezeFrozen,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: kFreezeColor,
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              )
            else if (row.isGenerator)
              Text(
                l10n.looperFreezeGenerator,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: _kMuted, fontSize: 9),
              )
            else if (row.isSound)
              _soundMark(context, l10n)
            else if (!gone)
              Text(
                l10n.looperGridChannel(plugin.midiChannel),
                maxLines: 1,
                style: const TextStyle(color: _kMuted, fontSize: 9),
              ),
          ],
        ),
      ),
    );
  }

  /// Under a sound track's name: "Sound", or "Silent" when it has no room
  /// in the pool of Chips.
  Widget _soundMark(BuildContext context, AppLocalizations l10n) {
    final id = row.slotId;
    final silent = id != null && context.watch<RackState>().isSoundVoiceSilent(id);
    return Text(
      silent ? l10n.looperGridSoundSilent : l10n.looperGridSoundRow,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        color: silent ? const Color(0xFFFFB86B) : _kMuted,
        fontSize: 9,
        fontWeight: silent ? FontWeight.w700 : null,
      ),
    );
  }
}

// ── Cells ─────────────────────────────────────────────────────────────────────

/// A generator's line, not frozen: a striped band across every column,
/// with the generator's name and style. The generator makes up what it
/// plays as the song goes, so there is no clip to show. Tapping it opens
/// its sheet, to freeze it into notes. When clips frozen earlier are kept
/// aside, muted, the band says so.
class _GeneratorBand extends StatelessWidget {
  final LooperRow row;
  const _GeneratorBand({required this.row});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final plugin = row.plugin!;
    final slotId = row.slotId!;
    final kept = context.watch<LooperEngine>().lineLayers(slotId).length;
    final style = generatorStyleLabel(context, plugin);
    final name = looperInstrumentName(l10n, plugin);
    final title = style.isEmpty ? name : l10n.looperFreezeBand(name, style);
    final hint = kept > 0 ? l10n.looperFreezeBandKept(kept) : l10n.looperFreezeBandHint;
    return Semantics(
      button: true,
      label: '$title. $hint',
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => showGeneratorFreezeSheet(context, slotId: slotId),
          child: Ink(
            decoration: generatorBandDecoration(
              border: kept > 0 ? const Color(0xFF4A6A80) : const Color(0xFF2F3A35),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.auto_awesome, size: 14, color: kGeneratorColor),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: kGeneratorColor,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const Icon(Icons.expand_more, size: 16, color: kGeneratorColor),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    hint,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: kept > 0 ? kFreezeColor : const Color(0xFF9FD8BD),
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// An empty cell: a dashed "+" that records this instrument in this part
/// the next time the part comes ([onTap]), inert while it cannot record. A
/// long press (or a right click) writes it by hand instead ([onWrite]).
class _EmptyCell extends StatelessWidget {
  final String Function(AppLocalizations) label;
  final VoidCallback? onTap;
  final void Function(BuildContext context)? onWrite;

  const _EmptyCell({
    required this.label,
    required this.onTap,
    required this.onWrite,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final enabled = onTap != null;
    final write = onWrite;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label(l10n),
      onLongPressHint: write == null ? null : l10n.looperGridWriteCell,
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          onLongPress: write == null ? null : () => write(context),
          onSecondaryTap: write == null ? null : () => write(context),
          borderRadius: BorderRadius.circular(8),
          child: CustomPaint(
            painter: const _DashedBorderPainter(_kEmptyBorder),
            child: Center(
              child: Icon(
                Icons.add,
                size: 20,
                color: enabled ? _kEmptyPlus : _kEmptyBorder,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The cell being recorded, or waiting for its block: red, with how long
/// is left to wait or which bar is being taken. Tapping it ends the pass.
class _RecCell extends StatelessWidget {
  final LooperSession session;
  final LooperEngine engine;
  final VoidCallback onTap;

  const _RecCell({
    required this.session,
    required this.engine,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final detail = _detail(l10n);
    final waiting = !session.isRecordingActive;
    return Semantics(
      button: true,
      label: '${l10n.looperGridRec} · $detail. ${l10n.looperGridStopPass}',
      excludeSemantics: true,
      child: Material(
        color: _kRec.withValues(alpha: waiting ? 0.10 : 0.22),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: _kRec, width: waiting ? 1 : 2),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: waiting ? Colors.transparent : _kRec,
                        shape: BoxShape.circle,
                        border: Border.all(color: _kRec, width: 2),
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      l10n.looperGridRec,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  detail,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Color(0xFFFFCDD2), fontSize: 11),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// What the pass is doing: the bars left before its block, the bar it
  /// is taking, or, for a free loop, waiting for the downbeat or recording.
  String _detail(AppLocalizations l10n) {
    final wait = engine.barsUntilSectionPass(session);
    if (wait != null) return l10n.looperGridInBars(wait);
    final bar = engine.sectionPassBar(session);
    final block = session.passBlock;
    if (bar != null && block != null) {
      return l10n.looperGridBarOf(bar, block.bars);
    }
    return session.isRecordingActive
        ? l10n.looperGridRecordingFree
        : l10n.looperGridWaiting;
  }
}

/// A clip: its part's colour, how many layers it has, a sketch of its
/// notes, and a playhead while it plays. Tapping it opens its settings.
class _ClipCell extends StatelessWidget {
  final LooperRow row;
  final SequencerClip clip;
  final LooperEngine engine;

  /// Whether the looper is playing, so the clip may have a playhead.
  final bool playing;

  const _ClipCell({
    required this.row,
    required this.clip,
    required this.engine,
    required this.playing,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final color = partColor(clip.part);
    final muted = clip.layers.every((l) => l.muted);
    final layers = clip.layers.length;
    final name = partName(l10n, clip.part);
    final detached = _detachedBlocks(context.read<SongStructure>());
    final label = l10n.looperGridOpenClip(looperRowName(l10n, row), name, layers);
    return Semantics(
      button: true,
      label: detached == 0 ? label : '$label, ${l10n.looperGridDetached(detached)}',
      excludeSemantics: true,
      child: Material(
        color: color.withValues(alpha: muted ? 0.08 : 0.25),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          // A sound track is a tracker's channel: it opens on the
          // tracker; a module of the rack opens on the piano roll.
          onTap: () => row.isSound
              ? openTracker(context, part: clip.part, slotId: row.slotId)
              : openPianoRoll(context, slotId: row.slotId, part: clip.part),
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: color, width: 3)),
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(7, 4, 7, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _clipTitle(name, layers, muted, detached),
                  const SizedBox(height: 4),
                  Expanded(
                    child: _ClipSketch(
                      clip: clip,
                      engine: engine,
                      playing: playing,
                      faded: muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// How many blocks of the clip's part, still in the song, play a clip
  /// of their own on this row instead: the grid's clip is not heard there.
  int _detachedBlocks(SongStructure song) {
    final track = row.track;
    if (track == null || clip.part == null) return 0;
    return song.form.blocks
        .where((b) => b.part == clip.part && b.id != null && track.detachedClip(b.id!) != null)
        .length;
  }

  /// The clip's top line: its part, then how many of its blocks are
  /// detached, then the mute sign or its layer count.
  Widget _clipTitle(String name, int layers, bool muted, int detached) {
    return Row(
      children: [
        Expanded(
          child: Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: muted ? _kMuted : Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (detached > 0) ...[
          const Icon(Icons.link_off, size: 12, color: Color(0xCCFFFFFF)),
          Text(
            '$detached',
            style: const TextStyle(
              color: Color(0xCCFFFFFF),
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 4),
        ],
        if (muted)
          const Icon(Icons.volume_off, size: 13, color: _kMuted)
        else if (layers > 1) ...[
          const Icon(Icons.layers, size: 12, color: Color(0xCCFFFFFF)),
          Text(
            '$layers',
            style: const TextStyle(
              color: Color(0xCCFFFFFF),
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ],
    );
  }
}

// ── Clip sketch ───────────────────────────────────────────────────────────────

/// The notes of a clip, all layers together, drawn as small bars in the
/// clip's time (left to right) and pitch range (low to high), with a
/// playhead sweeping across while the clip plays.
class _ClipSketch extends StatefulWidget {
  final SequencerClip clip;
  final LooperEngine engine;
  final bool playing;
  final bool faded;

  const _ClipSketch({
    required this.clip,
    required this.engine,
    required this.playing,
    required this.faded,
  });

  @override
  State<_ClipSketch> createState() => _ClipSketchState();
}

class _ClipSketchState extends State<_ClipSketch>
    with SingleTickerProviderStateMixin {
  /// Repaints the playhead every frame while the looper plays.
  late final Ticker _ticker = createTicker((_) => _phase.value = _readPhase());

  /// Where the playhead is, 0 to 1, or null when the clip is not heard now.
  final ValueNotifier<double?> _phase = ValueNotifier(null);

  @override
  void initState() {
    super.initState();
    _syncTicker();
  }

  @override
  void didUpdateWidget(_ClipSketch old) {
    super.didUpdateWidget(old);
    _syncTicker();
  }

  /// Runs the ticker only while the looper plays: a stopped grid costs
  /// nothing per frame.
  void _syncTicker() {
    if (widget.playing && !_ticker.isActive) _ticker.start();
    if (!widget.playing && _ticker.isActive) {
      _ticker.stop();
      _phase.value = null;
    }
  }

  /// The phase of the clip's first layer: its layers share its length.
  double? _readPhase() => widget.engine.playbackPhase(
        kProjectLooperId,
        widget.clip.layers.first,
      );

  @override
  void dispose() {
    _ticker.dispose();
    _phase.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        painter: _SketchPainter(
          notes: _clipNotes(widget.clip),
          length: _clipLength(widget.clip),
          faded: widget.faded,
          phase: _phase,
        ),
        size: Size.infinite,
      ),
    );
  }
}

/// A clip's notes with how loud each layer is drawn: a muted layer faint.
List<(ClipNote, bool)> _clipNotes(SequencerClip clip) => [
      for (final layer in clip.layers)
        for (final note in looperLayerNotes(layer)) (note, layer.muted),
    ];

/// The clip's length in beats: its longest layer.
double _clipLength(SequencerClip clip) => clip.layers
    .map((l) => l.lengthInBeats ?? 0)
    .fold(0.0, (a, b) => math.max(a, b));

/// The notes of [layer], worked out once per version of it: a grid rebuilt
/// while the music plays must not pair every event again.
///
/// The version is a hash of the events, not their count: a note moved on
/// the piano roll keeps the count the same.
List<ClipNote> looperLayerNotes(LoopTrack layer) {
  final key = (_eventsHash(layer.events), layer.lengthInBeats);
  final cached = _notesCache[layer];
  if (cached != null && cached.$1 == key) return cached.$2;
  final notes = splitNotes(layer.events, layer.lengthInBeats).notes;
  _notesCache[layer] = (key, notes);
  return notes;
}

/// A hash of [events]: when and what each one is.
int _eventsHash(List<TimestampedMidiEvent> events) => Object.hashAll([
      for (final e in events) Object.hash(e.beatOffset, e.status, e.data1, e.data2),
    ]);

/// Notes already worked out, kept with the layer they came from.
final Expando<((int, double?), List<ClipNote>)> _notesCache = Expando();

/// Paints a clip's notes and its playhead.
class _SketchPainter extends CustomPainter {
  final List<(ClipNote, bool)> notes;
  final double length;
  final bool faded;
  final ValueNotifier<double?> phase;

  _SketchPainter({
    required this.notes,
    required this.length,
    required this.faded,
    required this.phase,
  }) : super(repaint: phase);

  @override
  void paint(Canvas canvas, Size size) {
    if (length > 0 && notes.isNotEmpty) _paintNotes(canvas, size);
    final p = phase.value;
    if (p == null) return;
    final x = p * size.width;
    canvas.drawLine(
      Offset(x, -2),
      Offset(x, size.height + 2),
      Paint()
        ..color = Colors.white
        ..strokeWidth = 2,
    );
  }

  /// One bar per note: across, where it starts and how long it lasts; up,
  /// its pitch within the clip's lowest and highest notes.
  void _paintNotes(Canvas canvas, Size size) {
    var low = 127, high = 0;
    for (final (n, _) in notes) {
      low = math.min(low, n.pitch);
      high = math.max(high, n.pitch);
    }
    final span = math.max(1, high - low);
    const barHeight = 3.0;
    final room = math.max(0.0, size.height - barHeight);
    final loud = Paint()..color = Colors.white.withValues(alpha: faded ? 0.35 : 0.85);
    final soft = Paint()..color = Colors.white.withValues(alpha: 0.25);
    for (final (n, muted) in notes) {
      final left = n.start / length * size.width;
      final width = math.max(2.0, n.length / length * size.width - 1);
      final top = room - (n.pitch - low) / span * room;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, top, width, barHeight),
          const Radius.circular(1),
        ),
        muted ? soft : loud,
      );
    }
  }

  @override
  bool shouldRepaint(_SketchPainter old) =>
      old.notes != notes || old.length != length || old.faded != faded;
}

/// A rounded dashed outline, for the empty cells.
class _DashedBorderPainter extends CustomPainter {
  final Color color;
  const _DashedBorderPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(
        Offset.zero & size,
        const Radius.circular(8),
      ));
    for (final metric in path.computeMetrics()) {
      for (var d = 0.0; d < metric.length; d += 8) {
        canvas.drawPath(metric.extractPath(d, d + 4), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorderPainter old) => old.color != color;
}
