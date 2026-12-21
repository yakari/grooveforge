import 'dart:convert';

/// What kind of change one history entry records. Each kind is described in
/// words by the history dialog, translated at display time.
enum HistoryChangeKind {
  /// The project as it was when the session started (or a project opened).
  start,

  /// The tempo changed from [HistoryChange.from] to [HistoryChange.to].
  tempo,

  /// The time signature changed.
  timeSignature,

  /// Swing or the metronome changed.
  transport,

  /// A module was added; [HistoryChange.name] is its name.
  moduleAdded,

  /// A module was removed.
  moduleRemoved,

  /// A module's settings changed.
  moduleChanged,

  /// The modules were put in another order.
  rackReordered,

  /// Cables were plugged or unplugged.
  cables,

  /// The song form was edited.
  songForm,

  /// MIDI controller mappings changed.
  ccMappings,

  /// MIDI Looper tracks were recorded; [HistoryChange.count] of them.
  looperTracksAdded,

  /// MIDI Looper tracks were erased.
  looperTracksRemoved,

  /// MIDI Looper tracks were edited (mute, speed, volume…).
  looperEdited,

  /// An Audio Looper take changed.
  audioLooper,

  /// The project went back to an earlier state, [HistoryChange.name] being
  /// the time of that state.
  restored,

  /// Something else changed.
  other,
}

/// One change between two states of the project.
class HistoryChange {
  /// Creates a change of [kind].
  const HistoryChange(this.kind, {this.name, this.from, this.to, this.count});

  /// What changed.
  final HistoryChangeKind kind;

  /// The module concerned, or the time restored to.
  final String? name;

  /// The value before (a tempo, a time signature).
  final String? from;

  /// The value after.
  final String? to;

  /// How many things (tracks) changed.
  final int? count;

  /// The change as JSON, for the history's index file.
  Map<String, dynamic> toJson() => {
        'kind': kind.name,
        if (name != null) 'name': name,
        if (from != null) 'from': from,
        if (to != null) 'to': to,
        if (count != null) 'count': count,
      };

  /// Reads a change written by [toJson]; an unknown kind reads as [other].
  factory HistoryChange.fromJson(Map<String, dynamic> json) {
    final kind = HistoryChangeKind.values.firstWhere(
      (k) => k.name == json['kind'],
      orElse: () => HistoryChangeKind.other,
    );
    return HistoryChange(
      kind,
      name: json['name'] as String?,
      from: json['from'] as String?,
      to: json['to'] as String?,
      count: (json['count'] as num?)?.toInt(),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is HistoryChange &&
      other.kind == kind &&
      other.name == name &&
      other.count == count;

  @override
  int get hashCode => Object.hash(kind, name, count);
}

/// The project document without the fields that change on every save
/// (its save time), so two saves of the same state compare equal.
Map<String, dynamic> historyComparable(Map<String, dynamic> project) =>
    Map.of(project)..remove('savedAt');

/// Whether two project documents hold the same state.
bool historySameState(Map<String, dynamic> a, Map<String, dynamic> b) =>
    jsonEncode(historyComparable(a)) == jsonEncode(historyComparable(b));

/// The changes that lead from project [before] to project [after], most
/// telling first. [names] gives a module's name by its slot id, for the
/// modules of [after]; [beforeNames] for those of [before] (removed ones).
List<HistoryChange> historyChanges(
  Map<String, dynamic> before,
  Map<String, dynamic> after, {
  Map<String, String> names = const {},
  Map<String, String> beforeNames = const {},
}) {
  final changes = <HistoryChange>[
    ..._modules(before, after, names, beforeNames),
    ..._looper(before, after),
    ..._transport(before, after),
  ];
  // The other sections only say that they changed.
  void section(String key, HistoryChangeKind kind) {
    if (!_same(before[key], after[key])) changes.add(HistoryChange(kind));
  }

  section('audioGraph', HistoryChangeKind.cables);
  section('song', HistoryChangeKind.songForm);
  section('ccMappings', HistoryChangeKind.ccMappings);
  section('audioLooperSessions', HistoryChangeKind.audioLooper);
  return changes;
}

/// Whether two JSON values are equal.
bool _same(Object? a, Object? b) => jsonEncode(a) == jsonEncode(b);

/// The modules added, removed, reordered or changed.
List<HistoryChange> _modules(
  Map<String, dynamic> before,
  Map<String, dynamic> after,
  Map<String, String> names,
  Map<String, String> beforeNames,
) {
  final old = _pluginsById(before);
  final now = _pluginsById(after);
  String nameOf(String id) => names[id] ?? beforeNames[id] ?? id;
  final changes = <HistoryChange>[
    for (final id in now.keys)
      if (!old.containsKey(id))
        HistoryChange(HistoryChangeKind.moduleAdded, name: nameOf(id)),
    for (final id in old.keys)
      if (!now.containsKey(id))
        HistoryChange(HistoryChangeKind.moduleRemoved, name: nameOf(id)),
    for (final id in now.keys)
      if (old.containsKey(id) && !_same(old[id], now[id]))
        HistoryChange(HistoryChangeKind.moduleChanged, name: nameOf(id)),
  ];
  // The same modules in another order.
  final kept = [for (final id in old.keys) if (now.containsKey(id)) id];
  final keptNow = [for (final id in now.keys) if (old.containsKey(id)) id];
  if (!_same(kept, keptNow)) {
    changes.add(const HistoryChange(HistoryChangeKind.rackReordered));
  }
  return changes;
}

/// A project's modules by their slot id, in rack order.
Map<String, Object?> _pluginsById(Map<String, dynamic> project) {
  final list = project['plugins'] as List<dynamic>? ?? const [];
  return {
    for (final p in list)
      if (p is Map<String, dynamic>) '${p['id']}': p,
  };
}

/// MIDI Looper tracks recorded, erased or edited.
List<HistoryChange> _looper(
  Map<String, dynamic> before,
  Map<String, dynamic> after,
) {
  final old = before['sequencer'];
  final now = after['sequencer'];
  if (_same(old, now)) return const [];
  final oldCount = _trackCount(old);
  final newCount = _trackCount(now);
  if (newCount > oldCount) {
    return [
      HistoryChange(HistoryChangeKind.looperTracksAdded,
          count: newCount - oldCount),
    ];
  }
  if (newCount < oldCount) {
    return [
      HistoryChange(HistoryChangeKind.looperTracksRemoved,
          count: oldCount - newCount),
    ];
  }
  return const [HistoryChange(HistoryChangeKind.looperEdited)];
}

/// How many recording passes (the layers of its clips) the MIDI Looper
/// holds in all: what the looper's panel calls its tracks.
int _trackCount(Object? sequencer) {
  if (sequencer is! Map) return 0;
  var count = 0;
  for (final track in _maps(sequencer['tracks'])) {
    for (final clip in _maps(track['clips'])) {
      count += _maps(clip['layers']).length;
    }
  }
  return count;
}

/// The maps in [list], or none when it is not a list.
Iterable<Map> _maps(Object? list) =>
    list is List ? list.whereType<Map>() : const [];

/// Tempo, time signature, swing and metronome.
List<HistoryChange> _transport(
  Map<String, dynamic> before,
  Map<String, dynamic> after,
) {
  final old = before['transport'] as Map<String, dynamic>? ?? const {};
  final now = after['transport'] as Map<String, dynamic>? ?? const {};
  if (_same(old, now)) return const [];
  final changes = <HistoryChange>[];
  if (!_same(old['bpm'], now['bpm'])) {
    changes.add(HistoryChange(
      HistoryChangeKind.tempo,
      from: _bpm(old['bpm']),
      to: _bpm(now['bpm']),
    ));
  }
  String sig(Map<String, dynamic> t) =>
      '${t['timeSigNumerator']}/${t['timeSigDenominator']}';
  if (sig(old) != sig(now)) {
    changes.add(HistoryChange(
      HistoryChangeKind.timeSignature,
      from: sig(old),
      to: sig(now),
    ));
  }
  if (changes.isEmpty) {
    changes.add(const HistoryChange(HistoryChangeKind.transport));
  }
  return changes;
}

/// A tempo as written in the history: whole when it is.
String _bpm(Object? value) {
  final bpm = (value as num?)?.toDouble() ?? 0;
  return bpm == bpm.roundToDouble()
      ? bpm.toInt().toString()
      : bpm.toStringAsFixed(1);
}
