import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../services/audio_engine.dart';
import '../services/audio_graph.dart';
import '../services/looper_engine.dart';
import '../services/project_history.dart';
import '../services/project_history_diff.dart';
import '../services/project_service.dart';
import '../services/rack_state.dart';
import '../services/transport_engine.dart';

/// The time of a history entry, to the second: two changes a few seconds
/// apart must read apart.
String historyTime(BuildContext context, DateTime time) =>
    DateFormat.Hms(Localizations.localeOf(context).toLanguageTag())
        .format(time);

/// One change of a history entry in words.
String historyChangeLabel(
  BuildContext context,
  AppLocalizations l10n,
  HistoryChange change,
) {
  final name = change.name ?? '';
  final from = change.from ?? '';
  final to = change.to ?? '';
  final count = change.count ?? 1;
  return switch (change.kind) {
    HistoryChangeKind.start => l10n.historyStart,
    HistoryChangeKind.tempo => l10n.historyTempo(from, to),
    HistoryChangeKind.timeSignature => l10n.historyTimeSignature(from, to),
    HistoryChangeKind.transport => l10n.historyTransport,
    HistoryChangeKind.moduleAdded => l10n.historyModuleAdded(name),
    HistoryChangeKind.moduleRemoved => l10n.historyModuleRemoved(name),
    HistoryChangeKind.moduleChanged => l10n.historyModuleChanged(name),
    HistoryChangeKind.rackReordered => l10n.historyRackReordered,
    HistoryChangeKind.cables => l10n.historyCables,
    HistoryChangeKind.songForm => l10n.historySongForm,
    HistoryChangeKind.ccMappings => l10n.historyCcMappings,
    HistoryChangeKind.looperTracksAdded => l10n.historyLooperAdded(count),
    HistoryChangeKind.looperTracksRemoved => l10n.historyLooperRemoved(count),
    HistoryChangeKind.looperEdited => l10n.historyLooperEdited,
    HistoryChangeKind.audioLooper => l10n.historyAudioLooper,
    HistoryChangeKind.restored => l10n.historyRestored(
        _restoredTime(context, change.name),
      ),
    HistoryChangeKind.other => l10n.historyOther,
  };
}

/// The time a [HistoryChangeKind.restored] entry went back to.
String _restoredTime(BuildContext context, String? iso) {
  final time = iso == null ? null : DateTime.tryParse(iso);
  return time == null ? '' : historyTime(context, time);
}

/// A history entry's changes in words: the first two, then how many more.
String historyEntryLabel(
  BuildContext context,
  AppLocalizations l10n,
  HistoryEntry entry,
) {
  final labels = [
    for (final c in entry.changes) historyChangeLabel(context, l10n, c),
  ];
  if (labels.isEmpty) return l10n.historyOther;
  final shown = labels.take(2).join(' · ');
  final more = labels.length - 2;
  return more > 0 ? '$shown  ${l10n.historyMore(more)}' : shown;
}

/// Brings the project back to history entry [index], then says so.
Future<void> restoreHistoryEntry(BuildContext context, int index) async {
  final l10n = AppLocalizations.of(context)!;
  final history = context.read<ProjectHistory>();
  if (index < 0 || index >= history.entries.length) return;
  final time = history.entries[index].time;
  final messenger = ScaffoldMessenger.maybeOf(context);
  final ok = await context.read<ProjectService>().restoreHistory(
        index,
        context.read<RackState>(),
        context.read<AudioEngine>(),
        context.read<TransportEngine>(),
        context.read<AudioGraph>(),
        context.read<LooperEngine>(),
      );
  if (!ok || !context.mounted) return;
  messenger?.hideCurrentSnackBar();
  messenger?.showSnackBar(
    SnackBar(content: Text(l10n.historyBackTo(historyTime(context, time)))),
  );
}

/// Goes back one state in the history (Undo).
Future<void> undoProject(BuildContext context) async {
  final history = context.read<ProjectHistory>();
  if (!history.canUndo) return;
  await restoreHistoryEntry(context, history.cursor - 1);
}

/// Goes forward one state in the history (Redo).
Future<void> redoProject(BuildContext context) async {
  final history = context.read<ProjectHistory>();
  if (!history.canRedo) return;
  await restoreHistoryEntry(context, history.cursor + 1);
}

/// Shows the project's history: every state, newest first, the current one
/// tagged; tapping one brings the project back to it.
Future<void> showProjectHistoryDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (_) => const ProjectHistoryDialog(),
  );
}

/// The dialog of [showProjectHistoryDialog].
class ProjectHistoryDialog extends StatelessWidget {
  /// Creates the dialog; it reads the [ProjectHistory] from the tree.
  const ProjectHistoryDialog({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final history = context.watch<ProjectHistory>();
    final entries = history.entries;
    return AlertDialog(
      title: Text(l10n.historyTitle),
      contentPadding: const EdgeInsets.fromLTRB(0, 12, 0, 0),
      content: SizedBox(
        width: 480,
        child: entries.isEmpty
            ? Padding(
                padding: const EdgeInsets.all(24),
                child: Text(l10n.historyEmpty),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
                    child: Text(
                      l10n.historyHint,
                      style: const TextStyle(
                        color: Color(0xFF9D9DB0),
                        fontSize: 12,
                      ),
                    ),
                  ),
                  Flexible(child: _list(context, l10n, history)),
                ],
              ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).closeButtonLabel),
        ),
      ],
    );
  }

  /// The entries, newest first.
  Widget _list(
    BuildContext context,
    AppLocalizations l10n,
    ProjectHistory history,
  ) {
    final entries = history.entries;
    return ListView.builder(
      shrinkWrap: true,
      itemCount: entries.length,
      itemBuilder: (context, i) {
        final index = entries.length - 1 - i;
        final entry = entries[index];
        final current = index == history.cursor;
        return ListTile(
          dense: true,
          selected: current,
          leading: Text(
            historyTime(context, entry.time),
            style: const TextStyle(
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          title: Text(
            historyEntryLabel(context, l10n, entry),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: current ? Text(l10n.historyNow) : null,
          onTap: current ? null : () => restoreHistoryEntry(context, index),
        );
      },
    );
  }
}
