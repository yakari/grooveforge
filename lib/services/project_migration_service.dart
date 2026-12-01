import 'package:flutter/foundation.dart';

/// Handles migrating legacy .gf project files to the current version.
///
/// Each step runs on the raw JSON, in order, for every file older than the
/// version that introduced it. Keep [currentVersion] equal to
/// `ProjectService._formatVersion`.
class ProjectMigrationService {
  static const String currentVersion = '2.2.0';

  /// Migrates [data] in-place to the latest format if necessary.
  /// Returns true if any migration was applied.
  static bool migrate(Map<String, dynamic> data) {
    final version = data['version'] as String? ?? '1.0.0';

    if (!isOlderThan(version, currentVersion)) return false;

    debugPrint('ProjectMigrationService: Migrating from $version to $currentVersion');

    if (isOlderThan(version, '2.0.0')) _migrateFromV1ToV2(data);
    if (isOlderThan(version, '2.1.0')) _migrateLooperCables(data);
    if (isOlderThan(version, '2.2.0')) _migrateSongForm(data);

    data['version'] = currentVersion;
    return true;
  }

  /// Whether the dotted version [a] comes before [b] ("2.0.0" < "2.1.0").
  /// Missing or unreadable parts count as 0.
  @visibleForTesting
  static bool isOlderThan(String a, String b) {
    final pa = a.split('.').map((x) => int.tryParse(x) ?? 0).toList();
    final pb = b.split('.').map((x) => int.tryParse(x) ?? 0).toList();
    for (var i = 0; i < 3; i++) {
      final x = i < pa.length ? pa[i] : 0;
      final y = i < pb.length ? pb[i] : 0;
      if (x != y) return x < y;
    }
    return false;
  }

  // ── 2.1.0 → 2.2.0: the song form belongs to the project ──────────────────

  /// Moves the song form out of the drum generators, to the project's
  /// shared song (`data['song']`).
  ///
  /// Each drum generator used to have its own form. The project keeps the
  /// one of the first drum generator whose form is on, or else of the first
  /// that has one; the others are dropped, since every drum generator now
  /// follows the shared form. Loops recorded so far stay free loops.
  static void _migrateSongForm(Map<String, dynamic> data) {
    final drums = (data['plugins'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .where((p) => p['type'] == 'drum_generator')
        .toList();
    final forms = [
      for (final d in drums)
        if (d.remove('songForm') case final Map<String, dynamic> form) form,
    ];
    if (forms.isEmpty || data.containsKey('song')) return;
    final kept = forms.firstWhere(
      (f) => f['enabled'] == true,
      orElse: () => forms.first,
    );
    data['song'] = {'form': kept};
  }

  // ── 2.0.0 → 2.1.0: the MIDI Looper loses its cables ──────────────────────

  /// Plugin types that never play notes, so a loop cannot replay on them.
  static const _notInstruments = {
    'looper',
    'drum_generator',
    'audio_looper',
    'live_input_source',
  };

  /// Turns the old looper cables into the instrument each track replays on.
  ///
  /// Before 2.1.0 the looper recorded what came into its MIDI IN cable and
  /// replayed into whatever its MIDI OUT cable reached. A keyboard could
  /// not be cabled both ways (the patch view refused the loop), so the
  /// usual setup was `Keyboard 1 → Looper → Keyboard 2`: the loop was
  /// heard on Keyboard 2. Each track therefore takes:
  /// 1. the instrument on the MIDI OUT cable (one copy of the track per
  ///    instrument when there were several, as all of them sounded);
  /// 2. otherwise the instrument on the MIDI IN cable; with several, the
  ///    one whose channel the track's notes carry most;
  /// 3. otherwise none: the track is kept, silent, for the user to move.
  ///
  /// Every cable touching a looper is removed, and extra loopers (only one
  /// is allowed now) are merged into the first one.
  static void _migrateLooperCables(Map<String, dynamic> data) {
    final plugins = (data['plugins'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .toList();
    final looperIds = [
      for (final p in plugins)
        if (p['type'] == 'looper') p['id'] as String,
    ];
    if (looperIds.isEmpty) return;

    final graph = data['audioGraph'] as Map<String, dynamic>?;
    final cables = (graph?['connections'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .toList();
    final sessions = data['looperSessions'] as Map<String, dynamic>? ?? {};

    final merged = <Map<String, dynamic>>[];
    for (final looperId in looperIds) {
      final session = sessions[looperId] as Map<String, dynamic>?;
      final tracks = (session?['tracks'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>();
      final outputs = _cabledInstruments(plugins, cables, looperId, out: true);
      final inputs = _cabledInstruments(plugins, cables, looperId, out: false);
      for (final track in tracks) {
        merged.addAll(_tracksWithSource(track, outputs, inputs));
      }
    }

    // One looper, holding every track.
    final keep = looperIds.first;
    final keptSession =
        (sessions[keep] as Map<String, dynamic>?) ?? <String, dynamic>{};
    keptSession['tracks'] = merged;
    data['looperSessions'] = {keep: keptSession};
    plugins.removeWhere(
      (p) => p['type'] == 'looper' && p['id'] != keep,
    );
    data['plugins'] = plugins;

    // No cable may touch a looper any more.
    if (graph != null) {
      graph['connections'] = cables
          .where((c) =>
              !looperIds.contains(c['fromSlotId']) &&
              !looperIds.contains(c['toSlotId']))
          .toList();
    }
  }

  /// The instrument entries cabled to the looper [looperId]: those its MIDI
  /// OUT reached when [out], else those feeding its MIDI IN. Cable order.
  static List<Map<String, dynamic>> _cabledInstruments(
    List<Map<String, dynamic>> plugins,
    List<Map<String, dynamic>> cables,
    String looperId, {
    required bool out,
  }) {
    final result = <Map<String, dynamic>>[];
    for (final c in cables) {
      final otherId = out
          ? (c['fromSlotId'] == looperId && c['fromPort'] == 'midiOut'
              ? c['toSlotId']
              : null)
          : (c['toSlotId'] == looperId && c['toPort'] == 'midiIn'
              ? c['fromSlotId']
              : null);
      if (otherId == null) continue;
      final plugin = plugins.where((p) => p['id'] == otherId).firstOrNull;
      if (plugin == null || !_isInstrument(plugin)) continue;
      result.add(plugin);
    }
    return result;
  }

  /// Whether the raw plugin entry [p] plays notes on a MIDI channel.
  static bool _isInstrument(Map<String, dynamic> p) {
    if (_notInstruments.contains(p['type'])) return false;
    return ((p['midiChannel'] as int?) ?? 0) > 0;
  }

  /// [track] with its `sourceSlotId` set by the rules of
  /// [_migrateLooperCables]; one copy per output instrument.
  static List<Map<String, dynamic>> _tracksWithSource(
    Map<String, dynamic> track,
    List<Map<String, dynamic>> outputs,
    List<Map<String, dynamic>> inputs,
  ) {
    if (outputs.isNotEmpty) {
      return [
        for (var i = 0; i < outputs.length; i++)
          {
            ...track,
            if (i > 0) 'id': '${track['id']}_$i',
            'sourceSlotId': outputs[i]['id'],
          },
      ];
    }
    final input = inputs.length <= 1
        ? inputs.firstOrNull
        : _inputMatchingChannel(track, inputs);
    return [
      {...track, if (input != null) 'sourceSlotId': input['id']},
    ];
  }

  /// Of several [inputs], the one whose MIDI channel most of [track]'s
  /// note events were recorded on (the status byte's low nibble).
  static Map<String, dynamic> _inputMatchingChannel(
    Map<String, dynamic> track,
    List<Map<String, dynamic>> inputs,
  ) {
    final counts = <int, int>{};
    for (final e in (track['events'] as List<dynamic>? ?? [])) {
      final status = (e as Map<String, dynamic>)['status'] as int? ?? 0;
      final channel = (status & 0x0F) + 1;
      counts[channel] = (counts[channel] ?? 0) + 1;
    }
    var best = inputs.first;
    var bestCount = -1;
    for (final input in inputs) {
      final count = counts[input['midiChannel'] as int? ?? 0] ?? 0;
      if (count > bestCount) {
        best = input;
        bestCount = count;
      }
    }
    return best;
  }

  static void _migrateFromV1ToV2(Map<String, dynamic> data) {
    // Port old global jam settings to the new GFPA jam slot if missing.
    // In v1, we had "jamMode": { "enabled": ..., "scaleType": ... }
    final oldJam = data['jamMode'] as Map<String, dynamic>?;
    final plugins = data['plugins'] as List<dynamic>? ?? [];

    if (oldJam != null && !plugins.any((p) => (p as Map)['pluginId'] == 'com.grooveforge.jammode')) {
      debugPrint('ProjectMigrationService: Porting legacy global jam state to new GFPA slot');
      
      // Create a new Jam Mode slot based on old global settings
      final jamSlot = {
        'id': 'slot-jam-migrated',
        'type': 'gfpa',
        'pluginId': 'com.grooveforge.jammode',
        'midiChannel': 0, // Global
        'masterSlotId': 'slot-1', // Reasonable guess for v1
        'targetSlotIds': ['slot-0'], // Reasonable guess for v1
        'state': {
          'enabled': oldJam['enabled'] ?? false,
          'scaleType': oldJam['scaleType'] ?? 'standard',
          'detectionMode': 'chord',
          'bpmLockBeats': 0,
        }
      };
      plugins.add(jamSlot);
      data['plugins'] = plugins;
    }
    
    // Cleanup old keys
    data.remove('jamMode');
  }
}
