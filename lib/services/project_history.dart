import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'project_history_diff.dart';

/// One state of the project in its history: when it was reached and what
/// changed to reach it.
class HistoryEntry {
  /// Creates the entry [id], reached at [time] by [changes].
  HistoryEntry({required this.id, required this.time, required this.changes});

  /// A unique id, also the name of the snapshot file.
  final int id;

  /// When the state was reached (the last change of a coalesced gesture).
  DateTime time;

  /// What changed from the previous entry.
  List<HistoryChange> changes;

  /// The entry as JSON, for the index file.
  Map<String, dynamic> toJson() => {
        'id': id,
        'time': time.toIso8601String(),
        'changes': [for (final c in changes) c.toJson()],
      };

  /// Reads an entry written by [toJson].
  factory HistoryEntry.fromJson(Map<String, dynamic> json) => HistoryEntry(
        id: (json['id'] as num).toInt(),
        time: DateTime.parse(json['time'] as String),
        changes: [
          for (final c in json['changes'] as List<dynamic>? ?? const [])
            HistoryChange.fromJson(c as Map<String, dynamic>),
        ],
      );
}

/// The project's history: every state the autosave wrote, so a mistake (a
/// loop erased, a module removed) can be undone, or the project brought
/// back to the state it had at a given time.
///
/// The autosave already writes the whole project after each change; the
/// history keeps those documents instead of overwriting the last one. A
/// continuous gesture (a knob turned for two seconds) makes one entry.
///
/// Nothing is ever lost by moving in the history: going back to an earlier
/// state and then changing something first records that earlier state
/// again ([HistoryChangeKind.restored]), then the change, so every state
/// stays reachable.
///
/// The entries live in a directory (an index file and one `.gf` snapshot
/// per entry), so they survive the app being closed or crashing. Without a
/// directory (the web build, tests) they live in memory.
class ProjectHistory extends ChangeNotifier {
  /// Creates an empty history; [open] gives it a directory.
  ProjectHistory({this.maxEntries = 100, this.coalesceWindow = _window});

  /// How many entries the history keeps; the oldest go first.
  final int maxEntries;

  /// How close two changes of the same kind must be to make one entry.
  final Duration coalesceWindow;

  static const Duration _window = Duration(seconds: 4);

  /// The directory of the snapshots, or null to keep them in memory.
  Directory? _dir;

  /// The snapshots kept in memory, by entry id, without a directory.
  final Map<int, String> _memory = {};

  /// The entries, oldest first.
  final List<HistoryEntry> _entries = [];

  /// The index in [_entries] of the state the project is in.
  int _cursor = -1;

  /// The project document of the state the project is in, to compare the
  /// next one with.
  Map<String, dynamic>? _current;

  /// The module names of [_current], by slot id: a removed module is named
  /// from them.
  Map<String, String> _currentNames = const {};

  /// The last id given, so two entries made in the same millisecond differ.
  int _lastId = 0;

  /// The entries, oldest first.
  List<HistoryEntry> get entries => List.unmodifiable(_entries);

  /// The index of the state the project is in, -1 while empty.
  int get cursor => _cursor;

  /// Whether there is an earlier state to go back to.
  bool get canUndo => _cursor > 0;

  /// Whether a later state is ahead, after an undo.
  bool get canRedo => _cursor >= 0 && _cursor < _entries.length - 1;

  /// Gives the history its [directory] and reads the entries kept there.
  Future<void> open(Directory directory) async {
    _dir = directory;
    await directory.create(recursive: true);
    final index = File('${directory.path}/index.json');
    if (!await index.exists()) return;
    try {
      final list = jsonDecode(await index.readAsString()) as List<dynamic>;
      _entries
        ..clear()
        ..addAll([
          for (final e in list) HistoryEntry.fromJson(e as Map<String, dynamic>),
        ]);
      // Keep only the entries whose snapshot is still there.
      _entries.removeWhere(
          (e) => !File('${directory.path}/${e.id}.gf').existsSync());
      _cursor = _entries.length - 1;
      _lastId = _entries.isEmpty ? 0 : _entries.last.id;
    } catch (e) {
      debugPrint('ProjectHistory: index unreadable ($e), starting afresh');
      _entries.clear();
      _cursor = -1;
    }
    notifyListeners();
  }

  /// Records [project] (a project document as the autosave writes it) as
  /// the state the project is in, its modules named by [names]. Does
  /// nothing when the state did not change.
  Future<void> record(String project, {Map<String, String> names = const {}}) async {
    final doc = jsonDecode(project) as Map<String, dynamic>;
    final previous = _current;
    final previousNames = _currentNames;
    _current = doc;
    _currentNames = names;

    if (previous == null || _entries.isEmpty) {
      // The first state of the session: the project as it opened, unless
      // the history already ends with it.
      if (_entries.isNotEmpty && await _sameAsLast(doc)) {
        _cursor = _entries.length - 1;
        notifyListeners();
        return;
      }
      await _append(project, const [HistoryChange(HistoryChangeKind.start)]);
      return;
    }
    if (historySameState(previous, doc)) return;
    final changes = historyChanges(
      previous,
      doc,
      names: names,
      beforeNames: previousNames,
    );
    if (changes.isEmpty) return;

    // Back in the past and changing something: first record the state
    // being changed again, so the later ones stay reachable.
    if (_cursor < _entries.length - 1) {
      final back = _entries[_cursor];
      final snapshot = await _read(back.id);
      if (snapshot != null) {
        await _append(snapshot, [
          HistoryChange(HistoryChangeKind.restored,
              name: back.time.toIso8601String()),
        ]);
      }
    }

    final last = _entries.last;
    final now = DateTime.now();
    if (listEquals(last.changes, changes) &&
        now.difference(last.time) < coalesceWindow) {
      // The same gesture going on: the entry follows it, keeping where it
      // started from (a tempo's first value).
      last
        ..time = now
        ..changes = [
          for (var i = 0; i < changes.length; i++)
            HistoryChange(
              changes[i].kind,
              name: changes[i].name,
              from: last.changes[i].from,
              to: changes[i].to,
              count: changes[i].count,
            ),
        ];
      await _write(last.id, project);
      await _saveIndex();
      notifyListeners();
      return;
    }
    await _append(project, changes);
  }

  /// The project document of entry [index], or null when it is gone.
  Future<String?> snapshotAt(int index) async {
    if (index < 0 || index >= _entries.length) return null;
    return _read(_entries[index].id);
  }

  /// Marks entry [index] as the state the project is now in, after the
  /// host loaded it. [loaded] is the project document as the host saves it
  /// right after loading, so the autosave that follows a restore is not
  /// taken for a change.
  void moveTo(int index, String loaded, {Map<String, String> names = const {}}) {
    if (index < 0 || index >= _entries.length) return;
    _cursor = index;
    _current = jsonDecode(loaded) as Map<String, dynamic>;
    _currentNames = names;
    notifyListeners();
  }

  /// Whether [doc] is the state of the last entry.
  Future<bool> _sameAsLast(Map<String, dynamic> doc) async {
    final last = await _read(_entries.last.id);
    if (last == null) return false;
    return historySameState(jsonDecode(last) as Map<String, dynamic>, doc);
  }

  /// Adds an entry for [project] reached by [changes], and makes it the
  /// current state.
  Future<void> _append(String project, List<HistoryChange> changes) async {
    final now = DateTime.now();
    var id = now.microsecondsSinceEpoch;
    if (id <= _lastId) id = _lastId + 1;
    _lastId = id;
    final entry = HistoryEntry(id: id, time: now, changes: changes);
    await _write(id, project);
    _entries.add(entry);
    while (_entries.length > maxEntries) {
      await _delete(_entries.removeAt(0).id);
    }
    _cursor = _entries.length - 1;
    await _saveIndex();
    notifyListeners();
  }

  /// Writes the snapshot of entry [id].
  Future<void> _write(int id, String project) async {
    final dir = _dir;
    if (dir == null) {
      _memory[id] = project;
      return;
    }
    await File('${dir.path}/$id.gf').writeAsString(project, flush: true);
  }

  /// Reads the snapshot of entry [id], or null when it is gone.
  Future<String?> _read(int id) async {
    final dir = _dir;
    if (dir == null) return _memory[id];
    final file = File('${dir.path}/$id.gf');
    if (!await file.exists()) return null;
    return file.readAsString();
  }

  /// Deletes the snapshot of entry [id].
  Future<void> _delete(int id) async {
    final dir = _dir;
    if (dir == null) {
      _memory.remove(id);
      return;
    }
    final file = File('${dir.path}/$id.gf');
    if (await file.exists()) await file.delete();
  }

  /// Writes the index of the entries, through a temporary file so a crash
  /// mid-write leaves the previous index whole.
  Future<void> _saveIndex() async {
    final dir = _dir;
    if (dir == null) return;
    final tmp = File('${dir.path}/index.json.tmp');
    await tmp.writeAsString(
      jsonEncode([for (final e in _entries) e.toJson()]),
      flush: true,
    );
    await tmp.rename('${dir.path}/index.json');
  }
}
