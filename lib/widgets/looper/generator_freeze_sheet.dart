import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/bass_generator_plugin_instance.dart';
import '../../models/drum_generator_plugin_instance.dart';
import '../../models/loop_track.dart';
import '../../models/plugin_instance.dart';
import '../../models/sequencer.dart';
import '../../models/song_part.dart';
import '../../services/bass_generator_engine.dart';
import '../../services/drum_generator_engine.dart';
import '../../services/looper_engine.dart';
import '../../services/rack_state.dart';
import '../../services/song_structure.dart';
import '../rack/bass_generator_slot_ui.dart' show bassStyleLabel;
import '../rack/looper_labels.dart';
import '../song_form_link.dart';
import 'freeze_help.dart';
import 'looper_dock.dart' show LooperShowSlot;
import 'looper_grid.dart' show partColor, partName;

const Color _kSheetBg = Color(0xFF1C1C26);
const Color _kText = Color(0xFFD6D6E0);
const Color _kMuted = Color(0xFF9D9DB0);

/// Opens the sheet of the generator [slotId]'s line on the looper's grid:
/// what freezing it would write, and the buttons that freeze it, let the
/// generator play again, or deal with the clips kept aside. A bottom sheet
/// on phones, a dialog on wide screens (Rule 1).
Future<void> showGeneratorFreezeSheet(
  BuildContext context, {
  required String slotId,
}) {
  // Taken from the grid's context: the sheet's own route sits above the
  // dock and the scaffold.
  final showSlot = LooperShowSlot.maybeOf(context);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final sheet = GeneratorFreezeSheet(
    slotId: slotId,
    onShowSlot: showSlot,
    messenger: messenger,
  );
  if (MediaQuery.sizeOf(context).width >= 900) {
    return showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: _kSheetBg,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: sheet,
        ),
      ),
    );
  }
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: _kSheetBg,
    builder: (_) => sheet,
  );
}

/// What the generator [plugin] would play in each block of the song form,
/// as notes, or null when it cannot be frozen (no song form, no style).
List<List<ClipNote>>? generatorFreezeBlocks(BuildContext context, PluginInstance plugin) {
  if (plugin is DrumGeneratorPluginInstance) {
    return context.read<DrumGeneratorEngine>().freezeForm(plugin.id);
  }
  if (plugin is BassGeneratorPluginInstance) {
    return context.read<BassGeneratorEngine>().freezeForm(plugin.id);
  }
  return null;
}

/// How many blocks of [blocks] would be detached on freezing: those that
/// play something else than the first block of their part.
int freezeDetachedCount(SongStructure song, List<List<ClipNote>> blocks) {
  final form = song.form;
  var detached = 0;
  for (final (i, block) in form.blocks.indexed) {
    final first = form.blocks.indexWhere((b) => b.part == block.part);
    if (first == i || block.id == null || i >= blocks.length) continue;
    final same = song.blockBars(block) == song.blockBars(form.blocks[first]) &&
        LooperEngine.sameNotes(blocks[i], blocks[first]);
    if (!same) detached++;
  }
  return detached;
}

/// The sheet's content, in one of three states:
/// - the generator plays its line: what freezing writes, and "Freeze";
/// - the line is frozen: "Back to the generator";
/// - the generator plays again over clips kept aside: play them again,
///   freeze again (replacing them) or delete them.
class GeneratorFreezeSheet extends StatelessWidget {
  /// The generator's slot id.
  final String slotId;

  /// Shows the generator's module on the rack, or null outside a dock.
  final ValueChanged<String>? onShowSlot;

  /// Where the "frozen" message and its Undo show.
  final ScaffoldMessengerState? messenger;

  /// Creates the sheet of the generator [slotId].
  const GeneratorFreezeSheet({
    super.key,
    required this.slotId,
    this.onShowSlot,
    this.messenger,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final engine = context.watch<LooperEngine>();
    final rack = context.watch<RackState>();
    final song = context.watch<SongStructure>();
    final plugin = rack.plugins.where((p) => p.id == slotId).firstOrNull;
    if (plugin == null) return const SizedBox.shrink();
    final frozen = engine.isFrozenLine(slotId);
    final kept = frozen ? const <LoopTrack>[] : engine.lineLayers(slotId);
    final blocks = frozen ? null : generatorFreezeBlocks(context, plugin);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(context, l10n, plugin, frozen),
          const SizedBox(height: 14),
          ..._body(context, l10n, engine, song, plugin, frozen, kept, blocks),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => showFreezeHelp(context),
              child: Text(l10n.looperFreezeHowTo,
                  style: const TextStyle(color: kFreezeColor, fontWeight: FontWeight.w600)),
            ),
          ),
        ],
      ),
    );
  }

  /// The generator's monogram, name and style, and the help button.
  Widget _header(
    BuildContext context,
    AppLocalizations l10n,
    PluginInstance plugin,
    bool frozen,
  ) {
    final name = looperInstrumentName(l10n, plugin);
    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: frozen ? kFreezeColor : kGeneratorColor,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            frozen ? Icons.ac_unit : Icons.auto_awesome,
            color: const Color(0xFF0B0B10),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                frozen ? l10n.looperFreezeFrozenTitle(name) : name,
                style: const TextStyle(
                    color: Colors.white, fontSize: 17, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 2),
              Text(
                frozen ? l10n.looperFreezeFrozenSubtitle : generatorStyleLabel(context, plugin),
                style: const TextStyle(color: _kMuted, fontSize: 12),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: l10n.looperFreezeHowTo,
          icon: const Icon(Icons.help_outline, color: _kText),
          onPressed: () => showFreezeHelp(context),
        ),
      ],
    );
  }

  /// The state's preview, words and buttons.
  List<Widget> _body(
    BuildContext context,
    AppLocalizations l10n,
    LooperEngine engine,
    SongStructure song,
    PluginInstance plugin,
    bool frozen,
    List<LoopTrack> kept,
    List<List<ClipNote>>? blocks,
  ) {
    if (frozen) {
      return [
        _preview(l10n, l10n.looperFreezeFrozenPreview, song),
        _text(l10n.looperFreezeFrozenText),
        _secondary(l10n.looperFreezeBack, kGeneratorColor, () {
          engine.unfreezeLine(slotId);
          Navigator.of(context).pop();
        }),
      ];
    }
    if (!song.form.isActive) {
      return [
        _text(l10n.looperFreezeNoForm),
        const Align(alignment: Alignment.centerLeft, child: SongFormLink()),
      ];
    }
    final canFreeze = blocks != null && blocks.length == song.form.blocks.length;
    final detached = canFreeze ? freezeDetachedCount(song, blocks) : 0;
    return [
      _preview(
        l10n,
        kept.isEmpty ? l10n.looperFreezePreview : l10n.looperFreezeKeptPreview,
        song,
      ),
      _text(_explanation(l10n, kept.isNotEmpty, canFreeze, detached)),
      _primary(
        kept.isEmpty ? l10n.looperFreezeGo : l10n.looperFreezeAgain,
        canFreeze ? () => _freeze(context, l10n, engine, plugin, blocks) : null,
      ),
      if (kept.isNotEmpty) ...[
        _secondary(l10n.looperFreezeReplayKept(kept.length), kFreezeColor, () {
          engine.replayKeptLine(slotId);
          Navigator.of(context).pop();
        }),
        _secondary(l10n.looperFreezeDeleteKept, const Color(0xFFFF8A80), () {
          engine.deleteKeptLine(slotId);
          Navigator.of(context).pop();
        }),
      ],
      if (onShowSlot != null)
        _secondary(l10n.looperFreezeSettings, _kText, () {
          Navigator.of(context).pop();
          onShowSlot!(slotId);
        }),
    ];
  }

  /// What freezing will do, in words, with the detached blocks it makes.
  String _explanation(AppLocalizations l10n, bool kept, bool canFreeze, int detached) {
    if (!canFreeze) return l10n.looperFreezeNothing;
    final base = kept ? l10n.looperFreezeKeptText : l10n.looperFreezeText;
    return detached == 0 ? base : '$base ${l10n.looperFreezeTextDetached(detached)}';
  }

  /// Freezes the line, closes the sheet and says what was made, with Undo.
  void _freeze(
    BuildContext context,
    AppLocalizations l10n,
    LooperEngine engine,
    PluginInstance plugin,
    List<List<ClipNote>> blocks,
  ) {
    final outcome = engine.freezeLine(slotId, blocks);
    Navigator.of(context).pop();
    if (outcome == null) return;
    final name = looperInstrumentName(l10n, plugin);
    final what = outcome.detached == 0
        ? l10n.looperFreezeClips(outcome.clips)
        : '${l10n.looperFreezeClips(outcome.clips)}, ${l10n.looperFreezeDetachedCount(outcome.detached)}';
    messenger?.showSnackBar(SnackBar(
      content: Text(l10n.looperFreezeDone(name, what)),
      action: SnackBarAction(
        label: l10n.looperFreezeUndo,
        onPressed: () => engine.undoFreeze(outcome),
      ),
    ));
  }

  /// The song form's parts as small tiles: name, length, how many blocks.
  Widget _preview(AppLocalizations l10n, String label, SongStructure song) {
    final form = song.form;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label.toUpperCase(),
              style: const TextStyle(
                  color: _kMuted, fontSize: 11, letterSpacing: 0.8, fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final part in form.parts) _partTile(l10n, song, part),
            ],
          ),
        ],
      ),
    );
  }

  /// One part's tile.
  Widget _partTile(AppLocalizations l10n, SongStructure song, SongPart part) {
    final blocks = song.form.blocks.where((b) => b.part == part).toList();
    final bars = blocks.isEmpty ? 0 : song.blockBars(blocks.first);
    final color = partColor(part);
    final times = blocks.length > 1 ? ' ${l10n.looperGridTimes(blocks.length)}' : '';
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 5, 8, 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(7),
        border: Border(top: BorderSide(color: color, width: 3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(partName(l10n, part),
              style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
          Text('${l10n.looperFreezeBars(bars)}$times',
              style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 10)),
        ],
      ),
    );
  }

  Widget _text(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Text(text, style: const TextStyle(color: _kText, fontSize: 13, height: 1.5)),
      );

  /// The main button, light blue with a snowflake.
  Widget _primary(String label, VoidCallback? onPressed) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: kFreezeColor,
            foregroundColor: const Color(0xFF0B0B10),
            minimumSize: const Size.fromHeight(48),
            textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          icon: const Icon(Icons.ac_unit, size: 18),
          label: Text(label),
          onPressed: onPressed,
        ),
      );

  /// An outlined button in [color].
  Widget _secondary(String label, Color color, VoidCallback onPressed) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(
            foregroundColor: color,
            minimumSize: const Size.fromHeight(44),
            side: BorderSide(color: color.withValues(alpha: 0.7)),
            textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          onPressed: onPressed,
          child: Text(label),
        ),
      );
}

/// The style a generator plays: the drum style's name, or the bass's
/// style; empty when it has none loaded.
String generatorStyleLabel(BuildContext context, PluginInstance plugin) {
  final l10n = AppLocalizations.of(context)!;
  if (plugin is BassGeneratorPluginInstance) return bassStyleLabel(l10n, plugin.style);
  if (plugin is DrumGeneratorPluginInstance) {
    try {
      return context.read<DrumGeneratorEngine>().patternFor(plugin.id)?.name ?? '';
    } on ProviderNotFoundException {
      return '';
    }
  }
  return '';
}
