import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../services/song_structure.dart';
import 'song_form_editor.dart';
import 'song_form_panel.dart';

const _kBorder = Color(0xFF2A2A3F);

/// A reminder of the project's song form, for every module that follows it
/// (the drum generators, the MIDI Looper…): the song's shape drawn as a
/// strip of coloured blocks, or "Off". Tapping it opens the song-form panel
/// (see [showSongFormPanel]).
///
/// The form itself belongs to the project and is edited in one place; this
/// keeps it one tap away from each module that depends on it.
class SongFormLink extends StatelessWidget {
  const SongFormLink({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final song = context.watch<SongStructure>();
    return OutlinedButton(
      onPressed: () => showSongFormPanel(context),
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.white,
        side: const BorderSide(color: _kBorder),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      ),
      child: Row(
        children: [
          const Icon(Icons.view_week_outlined, size: 18),
          const SizedBox(width: 8),
          Text(l10n.songFormTitle),
          const SizedBox(width: 12),
          Expanded(
            child: song.isActive && song.form.blocks.isNotEmpty
                ? _FormStrip(song: song)
                : Text(
                    l10n.songFormOff,
                    style: const TextStyle(fontSize: 12, color: Colors.white54),
                  ),
          ),
          const Icon(Icons.chevron_right, size: 18),
        ],
      ),
    );
  }
}

/// The song's blocks as a thin strip, each as wide as its bar count and in
/// its kind's colour, so the shape of the song reads at a glance.
class _FormStrip extends StatelessWidget {
  /// The song whose blocks are drawn (the ending's length comes from it).
  final SongStructure song;

  const _FormStrip({required this.song});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 8,
      child: Row(
        children: [
          for (final block in song.form.blocks)
            Expanded(
              flex: song.blockBars(block).clamp(1, 64),
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 1),
                decoration: BoxDecoration(
                  color: blockColor(block.kind),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
