// The project history keeps every state the autosave wrote, so a mistake
// can be undone: a user lost a whole beat when the MIDI Looper's tracks
// were erased and the autosave overwrote the only copy half a second later.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:grooveforge/services/project_history.dart';
import 'package:grooveforge/services/project_history_diff.dart';

/// A project document with [plugins] (slot ids, each with its [volume]),
/// [tracks] MIDI Looper tracks and the tempo [bpm].
String project({
  List<String> plugins = const ['kb1'],
  Map<String, double> volume = const {},
  int tracks = 0,
  double bpm = 120,
}) =>
    jsonEncode({
      'version': '2.4.0',
      'savedAt': DateTime.now().toIso8601String(),
      'transport': {
        'bpm': bpm,
        'timeSigNumerator': 4,
        'timeSigDenominator': 4,
      },
      'plugins': [
        for (final id in plugins) {'id': id, 'volume': volume[id] ?? 1.0},
      ],
      'sequencer': {
        'tracks': [
          {
            'slotId': 'kb1',
            'clips': [
              {
                'part': null,
                'layers': [
                  for (var i = 0; i < tracks; i++) {'id': 't$i', 'notes': []},
                ],
              },
            ],
          },
        ],
      },
    });

/// The looper's recording passes (the layers of its one clip) in a saved
/// [snapshot] of the project.
List<dynamic> loops(String snapshot) =>
    jsonDecode(snapshot)['sequencer']['tracks'][0]['clips'][0]['layers']
        as List<dynamic>;

/// The kinds of changes of [entry].
List<HistoryChangeKind> kinds(HistoryEntry entry) =>
    [for (final c in entry.changes) c.kind];

void main() {
  test('the first state starts the history; the same state adds nothing',
      () async {
    final history = ProjectHistory();
    await history.record(project());
    await history.record(project()); // only its save time differs
    expect(history.entries, hasLength(1));
    expect(kinds(history.entries.single), [HistoryChangeKind.start]);
    expect(history.canUndo, isFalse);
  });

  test('erased looper tracks make an entry that can be undone', () async {
    final history = ProjectHistory();
    await history.record(project(tracks: 3));
    await history.record(project(tracks: 1));
    final last = history.entries.last;
    expect(kinds(last), [HistoryChangeKind.looperTracksRemoved]);
    expect(last.changes.single.count, 2);
    expect(history.canUndo, isTrue);
    final before = await history.snapshotAt(history.cursor - 1);
    expect(loops(before!), hasLength(3), reason: 'the erased loops are still there');
  });

  test('a module added or removed is named', () async {
    final history = ProjectHistory();
    await history.record(project(), names: {'kb1': 'Keyboard'});
    await history.record(project(plugins: ['kb1', 'rev']),
        names: {'kb1': 'Keyboard', 'rev': 'Reverb'});
    expect(history.entries.last.changes.single.kind,
        HistoryChangeKind.moduleAdded);
    expect(history.entries.last.changes.single.name, 'Reverb');
    await history.record(project(), names: {'kb1': 'Keyboard'});
    expect(history.entries.last.changes.single.kind,
        HistoryChangeKind.moduleRemoved);
    expect(history.entries.last.changes.single.name, 'Reverb',
        reason: 'a removed module is named from the state before');
  });

  test('one gesture makes one entry, keeping where it started', () async {
    final history = ProjectHistory();
    await history.record(project());
    for (final bpm in [121.0, 124.0, 128.0]) {
      await history.record(project(bpm: bpm));
    }
    expect(history.entries, hasLength(2));
    final tempo = history.entries.last.changes.single;
    expect(tempo.kind, HistoryChangeKind.tempo);
    expect(tempo.from, '120');
    expect(tempo.to, '128');
  });

  test('changes far apart make separate entries', () async {
    final history = ProjectHistory(coalesceWindow: Duration.zero);
    await history.record(project());
    await history.record(project(volume: {'kb1': 0.5}));
    await history.record(project(volume: {'kb1': 0.2}));
    expect(history.entries, hasLength(3));
  });

  test('changing a restored state keeps every later state reachable',
      () async {
    final history = ProjectHistory();
    await history.record(project(tracks: 2));
    await history.record(project(tracks: 0)); // the mistake
    // Undo: the host loads entry 0, then tells the history.
    history.moveTo(0, project(tracks: 2));
    expect(history.canRedo, isTrue);
    await history.record(project(tracks: 3)); // a new loop on top
    final all = history.entries;
    expect(all, hasLength(4));
    expect(kinds(all[2]), [HistoryChangeKind.restored]);
    expect(kinds(all[3]), [HistoryChangeKind.looperTracksAdded]);
    expect(history.cursor, 3);
    // The state with the erased tracks is still in the list.
    final mistake = await history.snapshotAt(1);
    expect(loops(mistake!), isEmpty);
  });

  test('the autosave after a restore is not taken for a change', () async {
    final history = ProjectHistory();
    await history.record(project());
    await history.record(project(plugins: ['kb1', 'rev']));
    history.moveTo(0, project());
    await history.record(project());
    expect(history.entries, hasLength(2));
    expect(history.cursor, 0);
  });

  test('the oldest entries go past the limit', () async {
    final history =
        ProjectHistory(maxEntries: 3, coalesceWindow: Duration.zero);
    for (var i = 0; i < 6; i++) {
      await history.record(project(tracks: i));
    }
    expect(history.entries, hasLength(3));
    expect(history.cursor, 2);
    final oldest = await history.snapshotAt(0);
    expect(loops(oldest!), hasLength(3));
  });

  test('the history survives the app closing', () async {
    final dir = await Directory.systemTemp.createTemp('gf_history_');
    addTearDown(() => dir.delete(recursive: true));
    final first = ProjectHistory();
    await first.open(dir);
    await first.record(project(tracks: 2));
    await first.record(project(tracks: 0));

    final next = ProjectHistory();
    await next.open(dir);
    expect(next.entries, hasLength(2));
    expect(next.canUndo, isTrue);
    // Reopened on the same project, the session adds no entry.
    await next.record(project(tracks: 0));
    expect(next.entries, hasLength(2));
    final saved = await next.snapshotAt(0);
    expect(loops(saved!), hasLength(2));
  });
}
