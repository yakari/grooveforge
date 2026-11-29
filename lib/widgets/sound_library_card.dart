import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/app_localizations.dart';
import '../services/audio_engine.dart';
import '../services/sound_library.dart';

/// The sound library: packs too large to ship with the app, each with a
/// Download button. Once downloaded, a pack joins the loaded soundfonts and
/// shows as installed.
///
/// Native platforms only: the web build has no file system to keep them in.
class SoundLibraryCard extends StatelessWidget {
  const SoundLibraryCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Column(
        children: [
          for (final item in kSoundLibrary) SoundLibraryTile(item: item),
        ],
      ),
    );
  }
}

/// One pack: its name, author and licence, and a Download button that turns
/// into a progress bar, then into an "Installed" mark. Used by the sound
/// library card and by [showSoundLibraryDialog].
class SoundLibraryTile extends StatefulWidget {
  final SoundLibraryItem item;
  const SoundLibraryTile({super.key, required this.item});

  @override
  State<SoundLibraryTile> createState() => _SoundLibraryTileState();
}

class _SoundLibraryTileState extends State<SoundLibraryTile> {
  /// Share of the file received, 0-1, while downloading; null otherwise.
  double? _progress;

  /// Why the last download failed, until the next attempt.
  SoundLibraryFailure? _failure;

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final engine = context.watch<AudioEngine>();
    return ValueListenableBuilder<int>(
      valueListenable: engine.stateNotifier,
      builder: (context, _, _) {
        final installed = widget.item.isInstalledIn(engine.loadedSoundfonts);
        return ListTile(
          leading: const Icon(Icons.library_music, color: Colors.deepPurple),
          title: Text(widget.item.title),
          subtitle: _subtitle(loc),
          trailing: _trailing(loc, installed),
        );
      },
    );
  }

  /// Size, author and licence, then the progress bar or the failure.
  Widget _subtitle(AppLocalizations loc) {
    final item = widget.item;
    final megabytes = (item.sizeBytes / 1e6).round();
    final lines = <Widget>[
      Text(loc.soundLibraryDetails(megabytes, item.author, item.licenseName)),
      InkWell(
        onTap:
            () => launchUrl(
              Uri.parse(item.sourceUrl),
              mode: LaunchMode.externalApplication,
            ),
        child: Text(
          loc.soundLibrarySource,
          style: const TextStyle(color: Colors.blueAccent),
        ),
      ),
    ];
    final progress = _progress;
    if (progress != null) {
      lines.add(
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: LinearProgressIndicator(value: progress),
        ),
      );
    }
    final failure = _failure;
    if (failure != null) {
      lines.add(
        Text(
          _failureText(loc, failure),
          style: const TextStyle(color: Colors.redAccent),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: lines,
    );
  }

  /// "Installed", the percentage while downloading, or the Download button.
  Widget _trailing(AppLocalizations loc, bool installed) {
    if (installed) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.check_circle, color: Colors.green),
          const SizedBox(width: 4),
          Text(loc.soundLibraryInstalled),
        ],
      );
    }
    final progress = _progress;
    if (progress != null) return Text('${(progress * 100).round()} %');
    return FilledButton.tonal(
      onPressed: _download,
      child: Text(loc.soundLibraryDownload),
    );
  }

  String _failureText(AppLocalizations loc, SoundLibraryFailure failure) =>
      switch (failure) {
        SoundLibraryFailure.network => loc.soundLibraryNetworkError,
        SoundLibraryFailure.corrupted => loc.soundLibraryCorrupted,
      };

  /// Downloads the pack to a temporary folder, then loads it as any
  /// imported soundfont is (which copies it among the others), and removes
  /// the temporary copy.
  Future<void> _download() async {
    final engine = context.read<AudioEngine>();
    setState(() {
      _progress = 0;
      _failure = null;
    });
    final tmp = await getTemporaryDirectory();
    try {
      final file = await downloadSoundLibraryItem(
        widget.item,
        tmp,
        onProgress: (received, total) {
          if (mounted) setState(() => _progress = received / total);
        },
      );
      await engine.loadSoundfont(file);
      await _deleteQuietly(file);
    } on SoundLibraryException catch (e) {
      if (mounted) setState(() => _failure = e.reason);
    } finally {
      if (mounted) setState(() => _progress = null);
    }
  }

  Future<void> _deleteQuietly(File f) async {
    try {
      await f.delete();
    } on IOException {
      // A leftover in the temporary folder: the system clears it.
    }
  }
}

/// Offers [item] for download in a dialog, under [message] (why it is
/// needed). The dialog closes by itself once the pack is installed. Returns
/// whether it is installed when the dialog closes.
Future<bool> showSoundLibraryDialog(
  BuildContext context,
  SoundLibraryItem item,
  String message,
) async {
  final engine = context.read<AudioEngine>();
  if (item.isInstalledIn(engine.loadedSoundfonts)) return true;
  await showDialog<void>(
    context: context,
    builder: (context) => _SoundLibraryDialog(item: item, message: message),
  );
  return item.isInstalledIn(engine.loadedSoundfonts);
}

/// The dialog of [showSoundLibraryDialog]: the message, the pack's tile,
/// and a button to close it without downloading.
class _SoundLibraryDialog extends StatelessWidget {
  final SoundLibraryItem item;
  final String message;
  const _SoundLibraryDialog({required this.item, required this.message});

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final engine = context.watch<AudioEngine>();
    return ValueListenableBuilder<int>(
      valueListenable: engine.stateNotifier,
      builder: (context, _, _) {
        if (item.isInstalledIn(engine.loadedSoundfonts)) {
          // Installed: nothing left to ask. Closed after this frame, as a
          // route cannot be popped while it builds.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) Navigator.of(context).maybePop();
          });
        }
        return AlertDialog(
          title: Text(loc.soundLibraryTitle),
          content: SizedBox(
            width: 480,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(message),
                const SizedBox(height: 12),
                SoundLibraryTile(item: item),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(loc.soundLibraryNotNow),
            ),
          ],
        );
      },
    );
  }
}
