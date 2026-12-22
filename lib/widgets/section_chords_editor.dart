import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../models/chord_bar.dart';
import '../models/drum_song_form.dart';
import '../models/song_part.dart';
import '../services/drum_generator_engine.dart';
import '../services/looper_engine.dart';
import '../services/song_structure.dart';
import '../services/transport_engine.dart';
import 'chord_grid.dart';
import 'song_form_editor.dart';

const _kMuted = Colors.white54;

/// The chord grid of one part of the song (every chorus, every verse…),
/// shown under a block's settings in the song-form editor.
///
/// The grid belongs to the part, not to the block: writing the chords of
/// one chorus writes them for all of them, as the looper's chorus loop
/// plays in every chorus. A verse of another part ("Verse B") has its own. A grid shorter than its block repeats; a longer
/// one is cut at the block's end.
///
/// Before anything is written, the grid shows as many empty bars as the
/// block has, and is only stored once a chord is typed. "Detect from the
/// loop" fills it from the MIDI Looper's loop of that section.
class SectionChordsEditor extends StatelessWidget {
  /// The part whose chords are edited.
  final SongPart part;

  /// Bars of the selected block: the size of a new, empty grid.
  final int blockBars;

  /// Where the song is (block and bar), or null when stopped.
  final ValueListenable<DrumFormPosition?> position;

  const SectionChordsEditor({
    super.key,
    required this.part,
    required this.blockBars,
    required this.position,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final song = context.watch<SongStructure>();
    final looper = context.watch<LooperEngine>();
    final written = song.chordsFor(part);
    final bars = written.isNotEmpty
        ? written
        : [for (var i = 0; i < blockBars; i++) ChordBar()];
    final kindName = songPartLabel(l10n, part);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                l10n.songFormChordsTitle(kindName),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
            Tooltip(
              message: looper.hasSectionLoop(part)
                  ? l10n.songFormChordsDetectTooltip
                  : l10n.songFormChordsNoLoop(kindName),
              child: TextButton.icon(
                onPressed: looper.hasSectionLoop(part)
                    ? () => _detect(context, song, looper, written, kindName)
                    : null,
                icon: const Icon(Icons.auto_fix_high, size: 16),
                label: Text(l10n.songFormChordsDetect),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        ValueListenableBuilder<DrumFormPosition?>(
          valueListenable: position,
          builder: (context, pos, _) => ChordGrid(
            bars: bars,
            beatsPerBar: context.read<TransportEngine>().timeSigNumerator,
            currentBar: _playingBar(pos, song.form, bars.length),
            isRunning: pos != null,
            expanded: true,
            onToggleExpanded: null,
            onChanged: (next) => song.setChords(part, next),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          l10n.songFormChordsHint,
          style: const TextStyle(fontSize: 11.5, color: _kMuted),
        ),
      ],
    );
  }

  /// The grid bar being played (from 1), or 0 when no block of [part] is
  /// playing.
  int _playingBar(DrumFormPosition? pos, DrumSongForm form, int gridBars) {
    if (pos == null || gridBars == 0 || pos.block >= form.blocks.length) {
      return 0;
    }
    if (form.blocks[pos.block].part != part) return 0;
    return pos.bar % gridBars + 1;
  }

  /// Reads the chords of the section's loop into the grid, after asking
  /// before replacing chords already written.
  Future<void> _detect(
    BuildContext context,
    SongStructure song,
    LooperEngine looper,
    List<ChordBar> written,
    String kindName,
  ) async {
    final detected = looper.sectionChords(part);
    if (detected == null) return;
    final hasChords = written.any((b) => !b.isEmpty);
    if (hasChords && !await _confirmReplace(context, kindName)) return;
    song.setChords(part, detected);
  }

  /// Asks whether to replace the chords written for [kindName].
  Future<bool> _confirmReplace(BuildContext context, String kindName) async {
    final l10n = AppLocalizations.of(context)!;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.songFormChordsReplaceTitle),
        content: Text(l10n.songFormChordsReplaceBody(kindName)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.cancelButton),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.songFormChordsReplace),
          ),
        ],
      ),
    );
    return ok ?? false;
  }
}
