import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import 'song_form_editor.dart';

/// Below this width the panel slides up from the bottom of the screen;
/// above, it opens as a dialog.
const _kSheetBreakpoint = 600.0;

/// Widest the dialog grows, so the blocks wrap on a large desktop window.
const _kDialogMaxWidth = 760.0;

const _kBg = Color(0xFF15151F);

/// Opens the project's song form (intro, verses, choruses… shared by the
/// drum generators and the MIDI Looper) in a panel.
///
/// The song belongs to the project, not to a module, so it opens from the
/// transport bar and stays editable without any drum generator in the rack.
/// Phones get a bottom sheet; wider screens get a dialog.
Future<void> showSongFormPanel(BuildContext context) {
  final narrow = MediaQuery.sizeOf(context).width < _kSheetBreakpoint;
  if (narrow) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _kBg,
      showDragHandle: true,
      builder: (ctx) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(ctx).height * 0.85,
        ),
        child: const _SongFormPanelBody(),
      ),
    );
  }
  return showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: _kBg,
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _kDialogMaxWidth),
        child: const _SongFormPanelBody(showClose: true),
      ),
    ),
  );
}

/// The panel's content: the song-form editor, scrollable when its block
/// settings make it taller than the screen.
class _SongFormPanelBody extends StatelessWidget {
  /// Whether to show a close button (the bottom sheet closes by dragging
  /// or tapping outside instead).
  final bool showClose;

  const _SongFormPanelBody({this.showClose = false});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return SingleChildScrollView(
      // The bottom system inset keeps the last rows clear of Android's
      // 3-button navigation bar: the app runs edge-to-edge and a modal bottom
      // sheet does not pad for it. Inside the dialog the inset is already
      // consumed, so this adds nothing there.
      padding: EdgeInsets.fromLTRB(
        16,
        showClose ? 16 : 0,
        16,
        16 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.songFormPanelHint,
            style: const TextStyle(fontSize: 12, color: Colors.white54),
          ),
          const SizedBox(height: 10),
          const SongFormEditor(),
          if (showClose)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(l10n.songFormClose),
              ),
            ),
        ],
      ),
    );
  }
}
