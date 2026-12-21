import 'package:flutter/foundation.dart';

import '../models/loop_track.dart';
import '../models/sequencer.dart';

/// Handles migrating legacy .gf project files to the current version.
///
/// Each step runs on the raw JSON, in order, for every file older than the
/// version that introduced it. Keep [currentVersion] equal to
/// `ProjectService._formatVersion`.
class ProjectMigrationService {
  static const String currentVersion = '2.9.0';

  /// Migrates [data] in-place to the latest format if necessary.
  /// Returns true if any migration was applied.
  static bool migrate(Map<String, dynamic> data) {
    final version = data['version'] as String? ?? '1.0.0';

    if (!isOlderThan(version, currentVersion)) return false;

    debugPrint('ProjectMigrationService: Migrating from $version to $currentVersion');

    if (isOlderThan(version, '2.0.0')) _migrateFromV1ToV2(data);
    if (isOlderThan(version, '2.1.0')) _migrateLooperCables(data);
    if (isOlderThan(version, '2.2.0')) _migrateSongForm(data);
    if (isOlderThan(version, '2.3.0')) {
      _migrateMidiFxChains(data);
      _dropRetiredCables(data);
    }
    if (isOlderThan(version, '2.4.0')) _migrateVocoders(data);
    if (isOlderThan(version, '2.5.0')) _migrateMidiHarmonizerIntervals(data);
    if (isOlderThan(version, '2.6.0')) _migrateStereoJacks(data);
    if (isOlderThan(version, '2.7.0')) _migrateGeneratorTargets(data);
    if (isOlderThan(version, '2.8.0')) _migrateProjectLooper(data);
    if (isOlderThan(version, '2.9.0')) _migrateLoopsToClips(data);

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

  // ── 2.8.0 → 2.9.0: the looper's loops become clips ───────────────────────

  /// Rewrites the project's looper session as the MIDI Looper / Sequencer
  /// keeps it: `looperSessions` gives way to `sequencer`, and its loops,
  /// once a flat list of recording passes with raw MIDI events, become
  /// tracks (one per instrument), clips (one per part of the song form, or
  /// the free column) and layers (the passes on that cell) of notes.
  ///
  /// Each note-on is paired with its note-off; a note still held at the end
  /// of a loop ends there. Controllers and stray note-offs are kept as
  /// events beside the notes, so the loops replay the same events.
  static void _migrateLoopsToClips(Map<String, dynamic> data) {
    final sessions = data.remove('looperSessions') as Map<String, dynamic>?;
    final session = sessions?[_projectLooperId] as Map<String, dynamic>?;
    if (session == null) return;
    final loops = [
      for (final t in (session['tracks'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>())
        LoopTrack.fromJson(t),
    ];
    data['sequencer'] = {
      ...session,
      'tracks': encodeSequencerTracks(loops),
    };
  }

  // ── 2.7.0 → 2.8.0: the MIDI Looper leaves the rack ──────────────────────

  /// Id of the project's looper session; equal to the engine's
  /// `kProjectLooperId`, written out so this file stays free of services.
  static const _projectLooperId = 'looper';

  /// Moves the MIDI Looper out of the rack, into the project.
  ///
  /// The looper used to be a rack slot (one at most, since 2.1.0). Every
  /// project now has one, under the transport bar, so:
  /// - the `looper` slot leaves `plugins`;
  /// - its session in `looperSessions` takes the project's id; a project
  ///   without a looper slot keeps no session (the engine makes an empty
  ///   one);
  /// - the CC mappings bound to the slot's own buttons (loop, stop) follow
  ///   it to the project's id. The system actions 1009 and 1012 needed no
  ///   change: they always drove "the" looper.
  static void _migrateProjectLooper(Map<String, dynamic> data) {
    final plugins = (data['plugins'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .toList();
    final looperIds = {
      for (final p in plugins)
        if (p['type'] == 'looper') p['id'] as String,
    };
    plugins.removeWhere((p) => p['type'] == 'looper');
    data['plugins'] = plugins;

    final sessions = data['looperSessions'] as Map<String, dynamic>? ?? {};
    final kept = looperIds.map((id) => sessions[id]).nonNulls.firstOrNull;
    data['looperSessions'] = {if (kept != null) _projectLooperId: kept};

    for (final mapping in (data['ccMappings'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()) {
      _retargetLooperMapping(mapping, looperIds);
    }
  }

  /// Points a slot-parameter CC [mapping] that drove one of [looperIds]
  /// at the project's looper instead.
  static void _retargetLooperMapping(
    Map<String, dynamic> mapping,
    Set<String> looperIds,
  ) {
    final target = mapping['target'];
    if (target is! Map<String, dynamic>) return;
    if (target['type'] != 'slotParam') return;
    if (!looperIds.contains(target['slotId'])) return;
    target['slotId'] = _projectLooperId;
  }

  // ── 2.6.0 → 2.7.0: the generators' "Plays on" becomes a MIDI cable ─────

  /// Turns the Drum and Bass Generators' `targetSlotId` ("Plays on") into a
  /// cable from the generator's MIDI OUT into that instrument's MIDI IN:
  /// the cable is now the only record of where they play.
  ///
  /// A target no longer in the rack gives no cable: the generator played
  /// nowhere already (the drums on their own soundfont now, as they would
  /// have after picking it again). The field goes either way.
  static void _migrateGeneratorTargets(Map<String, dynamic> data) {
    final plugins = (data['plugins'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .toList();
    final ids = {for (final p in plugins) p['id']};
    final graph = (data['audioGraph'] as Map<String, dynamic>?) ??
        (data['audioGraph'] = <String, dynamic>{});
    final cables = (graph['connections'] as List<dynamic>? ?? []).toList();
    for (final p in plugins) {
      if (p['type'] != 'drum_generator' && p['type'] != 'bass_generator') {
        continue;
      }
      final target = p.remove('targetSlotId');
      if (target == null || !ids.contains(target)) continue;
      final already = cables.whereType<Map<String, dynamic>>().any((c) =>
          c['fromSlotId'] == p['id'] &&
          c['fromPort'] == 'midiOut' &&
          c['toSlotId'] == target);
      if (!already) cables.add(_cable(p['id'], 'midiOut', target, 'midiIn'));
    }
    graph['connections'] = cables;
  }

  // ── 2.5.0 → 2.6.0: one stereo audio jack instead of L and R ────────────

  /// The MIDI FX descriptors as of 2.6.0: they make no sound, and lose the
  /// audio outputs they used to show.
  static const _midiFxPluginIds = {
    'com.grooveforge.arpeggiator',
    'com.grooveforge.chord',
    'com.grooveforge.gate',
    'com.grooveforge.harmonizer',
    'com.grooveforge.microtone',
    'com.grooveforge.transposer',
    'com.grooveforge.velocity_curve',
  };

  /// Turns the left and right audio cables into the one stereo cable that
  /// now does their job.
  ///
  /// Only the left cable ever carried sound, both channels of it; a right
  /// cable did nothing. So:
  /// - a left cable stays as it is: it is the stereo cable (it keeps its
  ///   name on disk, see `AudioPortIdX.wireName`);
  /// - a right cable beside a left one between the same two modules goes;
  /// - a right cable on its own becomes a stereo cable, which is what it
  ///   looked like it did, unless the module it goes into already takes
  ///   audio from another one: an effect can take only one source (on
  ///   Android, or when the other one is an effect), and the cable never
  ///   made a sound, so it goes rather than risk a refused patch;
  /// - an audio cable out of a MIDI FX goes: a MIDI FX makes no sound, its
  ///   audio jacks were a mistake and are gone.
  static void _migrateStereoJacks(Map<String, dynamic> data) {
    final graph = data['audioGraph'] as Map<String, dynamic>?;
    if (graph == null) return;
    final midiFx = {
      for (final p in (data['plugins'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>())
        if (_midiFxPluginIds.contains(p['pluginId'])) p['id'],
    };
    final cables = [
      for (final c in (graph['connections'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>())
        if (!_isAudioOutOf(c, midiFx)) c,
    ];
    final kept = [
      for (final c in cables)
        if (c['fromPort'] != 'audioOutR') c,
    ];
    for (final right in cables.where((c) => c['fromPort'] == 'audioOutR')) {
      if (_alreadyFedByAnother(right, kept)) continue;
      if (_hasLeftTwin(right, kept)) continue;
      kept.add(_cable(
          right['fromSlotId'], 'audioOutL', right['toSlotId'], 'audioInL')
        ..addAll({
          if (right['cableColor'] != null) 'cableColor': right['cableColor'],
        }));
    }
    graph['connections'] = kept;
  }

  /// Whether [cable] carries audio out of one of the [midiFx] slots.
  static bool _isAudioOutOf(Map<String, dynamic> cable, Set<Object?> midiFx) =>
      midiFx.contains(cable['fromSlotId']) &&
      (cable['fromPort'] == 'audioOutL' || cable['fromPort'] == 'audioOutR');

  /// Whether a left cable in [cables] already joins the two modules
  /// [right] joins.
  static bool _hasLeftTwin(
    Map<String, dynamic> right,
    List<Map<String, dynamic>> cables,
  ) =>
      cables.any((c) =>
          c['fromPort'] == 'audioOutL' &&
          c['fromSlotId'] == right['fromSlotId'] &&
          c['toSlotId'] == right['toSlotId']);

  /// Whether the module [right] goes into already takes audio, through a
  /// left cable in [cables], from another module than [right]'s.
  static bool _alreadyFedByAnother(
    Map<String, dynamic> right,
    List<Map<String, dynamic>> cables,
  ) =>
      cables.any((c) =>
          c['toPort'] == 'audioInL' &&
          c['toSlotId'] == right['toSlotId'] &&
          c['fromSlotId'] != right['fromSlotId']);

  // ── 2.4.0 → 2.5.0: the MIDI Harmonizer goes below the note too ─────────

  /// The MIDI Harmonizer's interval parameters.
  static const _midiHarmonizerIntervals = [
    'interval1',
    'interval2',
    'interval3',
    'interval4',
  ];

  /// Keeps each MIDI Harmonizer voice on the interval it was saved with.
  ///
  /// A project stores a knob's position from 0 to 1, not its value. The
  /// intervals used to span 0..+24 semitones and now span -24..+24, so the
  /// same position would mean another interval: a major third (+4, stored
  /// as 4/24) would reopen 16 semitones below the note. Each position is
  /// moved to where that interval sits on the wider range.
  static void _migrateMidiHarmonizerIntervals(Map<String, dynamic> data) {
    final plugins = data['plugins'];
    if (plugins is! List) return;
    for (final p in plugins.whereType<Map<String, dynamic>>()) {
      if (p['pluginId'] != 'com.grooveforge.harmonizer') continue;
      final state = p['state'];
      if (state is! Map<String, dynamic>) continue;
      for (final key in _midiHarmonizerIntervals) {
        final old = state[key];
        if (old is! num) continue;
        // Old semitones = old * 24; new position = (semitones + 24) / 48.
        state[key] = 0.5 + old.toDouble().clamp(0.0, 1.0) / 2;
      }
    }
  }

  // ── 2.3.0 → 2.4.0: the Vocoder is an effect played by cables ────────────

  /// Rebuilds each old Vocoder as the cables that now do its job.
  ///
  /// A Vocoder used to own a MIDI channel, a keyboard of its own and the
  /// mic. Now its voice comes in on its audio inputs and its notes on its
  /// MIDI IN. For each one, this:
  /// - adds a keyboard on its old channel, relaying notes only (no sound of
  ///   its own), so a hardware controller playing that channel still plays
  ///   the Vocoder; it takes the Vocoder's piano display settings;
  /// - cables that keyboard into the Vocoder's MIDI IN, and moves to it what
  ///   the Vocoder used to give or take on its MIDI jacks: its MIDI OUT
  ///   cables, and the scale cables from Jam Mode and Xen;
  /// - hands the keyboard the Vocoder's place as a Jam Mode master or a
  ///   scale, tuning or MIDI FX target;
  /// - cables the rack's Live Input into it, adding one if there is none.
  ///   Its old audio cables are dropped: a Vocoder ignored its inputs.
  ///
  /// Its settings stay in its slot.
  static void _migrateVocoders(Map<String, dynamic> data) {
    final plugins = data['plugins'];
    if (plugins is! List) return;
    final vocoders = [
      for (final p in plugins.whereType<Map<String, dynamic>>())
        if (p['pluginId'] == 'com.grooveforge.vocoder') p,
    ];
    if (vocoders.isEmpty) return;
    final graph = (data['audioGraph'] as Map<String, dynamic>?) ??
        (data['audioGraph'] = <String, dynamic>{});
    final cables = [
      ...(graph['connections'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>(),
    ];
    graph['connections'] = cables;
    final liveInputId = _liveInputFor(plugins);
    for (final vocoder in vocoders) {
      final keyboard = _keyboardFor(vocoder, plugins);
      plugins.insert(plugins.indexOf(vocoder), keyboard);
      _handOver(vocoder['id'], keyboard['id'], plugins, cables);
      cables.add(_cable(keyboard['id'], 'midiOut', vocoder['id'], 'midiIn'));
      cables.removeWhere(
          (c) => c['toSlotId'] == vocoder['id'] && c['toPort'] != 'midiIn');
      cables.add(_cable(liveInputId, 'audioOutL', vocoder['id'], 'audioInL'));
      cables.add(_cable(liveInputId, 'audioOutR', vocoder['id'], 'audioInR'));
      vocoder['midiChannel'] = 0;
    }
  }

  /// The id of the rack's first Live Input, adding one at the top of the
  /// rack when there is none.
  static String _liveInputFor(List<dynamic> plugins) {
    for (final p in plugins.whereType<Map<String, dynamic>>()) {
      if (p['type'] == 'live_input_source') return p['id'] as String;
    }
    final id = _freeSlotId(plugins);
    plugins.insert(0, {'type': 'live_input_source', 'id': id});
    return id;
  }

  /// A keyboard on [vocoder]'s channel that relays its notes without a
  /// sound of its own, with the Vocoder's piano display settings.
  static Map<String, dynamic> _keyboardFor(
    Map<String, dynamic> vocoder,
    List<dynamic> plugins,
  ) {
    final state = vocoder['state'];
    final config = state is Map ? state.remove('keyboardConfig') : null;
    return {
      'id': _freeSlotId(plugins),
      'type': 'grooveforge_keyboard',
      'midiChannel': vocoder['midiChannel'] ?? 1,
      'state': {
        'soundfontPath': 'midiControllerOnly',
        'bank': 0,
        'program': 0,
        if (config != null) 'keyboardConfig': config,
      },
    };
  }

  /// Gives the keyboard [keyboardId] what the Vocoder [vocoderId] used to
  /// give or take on its MIDI jacks, and its place in other modules' lists.
  static void _handOver(
    Object? vocoderId,
    Object? keyboardId,
    List<dynamic> plugins,
    List<Map<String, dynamic>> cables,
  ) {
    final scaleSources = {
      for (final p in plugins.whereType<Map<String, dynamic>>())
        if (p['pluginId'] == 'com.grooveforge.jammode' ||
            p['pluginId'] == 'com.grooveforge.xen')
          p['id'],
    };
    for (var i = 0; i < cables.length; i++) {
      final c = cables[i];
      final fromVocoder =
          c['fromSlotId'] == vocoderId && c['fromPort'] == 'midiOut';
      final scaleIn = c['toSlotId'] == vocoderId &&
          c['toPort'] == 'midiIn' &&
          scaleSources.contains(c['fromSlotId']);
      if (fromVocoder) cables[i] = {...c, 'fromSlotId': keyboardId};
      if (scaleIn) cables[i] = {...c, 'toSlotId': keyboardId};
    }
    for (final p in plugins.whereType<Map<String, dynamic>>()) {
      if (p['masterSlotId'] == vocoderId) p['masterSlotId'] = keyboardId;
      final targets = p['targetSlotIds'];
      if (targets is! List) continue;
      for (var i = 0; i < targets.length; i++) {
        if (targets[i] == vocoderId) targets[i] = keyboardId;
      }
    }
  }

  /// A raw cable from [fromId]'s [fromPort] to [toId]'s [toPort].
  static Map<String, dynamic> _cable(
    Object? fromId,
    String fromPort,
    Object? toId,
    String toPort,
  ) =>
      {
        'fromSlotId': fromId,
        'fromPort': fromPort,
        'toSlotId': toId,
        'toPort': toPort,
      };

  /// A slot id no plugin of [plugins] has, in the rack's `slot-N` form.
  static String _freeSlotId(List<dynamic> plugins) {
    final taken = {
      for (final p in plugins.whereType<Map<String, dynamic>>()) p['id'],
    };
    var n = plugins.length;
    while (taken.contains('slot-$n')) {
      n++;
    }
    return 'slot-$n';
  }

  // ── 2.2.0 → 2.3.0: MIDI FX chains are drawn with cables ─────────────────

  /// The bundled MIDI FX. A user's own MIDI FX is recognised by the
  /// descriptor text the project carries ([_isMidiFxEntry]).
  static const _bundledMidiFx = {
    'com.grooveforge.arpeggiator',
    'com.grooveforge.chord',
    'com.grooveforge.gate',
    'com.grooveforge.harmonizer',
    'com.grooveforge.microtone',
    'com.grooveforge.transposer',
    'com.grooveforge.velocity_curve',
  };

  /// Turns the MIDI FX that one instrument fed side by side into a chain of
  /// cables, in the order they ran.
  ///
  /// MIDI FX had no MIDI OUT: every FX fed by an instrument ran on its
  /// notes one after the other, in rack order, and the result came back to
  /// the instrument. Now each FX's output follows its MIDI OUT cable, and
  /// two FX fed by the same instrument run side by side. So for each
  /// instrument feeding several FX, the first keeps its cable from the
  /// instrument, and each next one is fed by the one before instead. The
  /// last one's MIDI OUT stays free, so its output still comes back to the
  /// instrument: the project sounds as it did.
  static void _migrateMidiFxChains(Map<String, dynamic> data) {
    final plugins =
        (data['plugins'] as List<dynamic>? ?? [])
            .whereType<Map<String, dynamic>>()
            .toList();
    final graph = data['audioGraph'] as Map<String, dynamic>?;
    if (graph == null) return;
    final cables =
        (graph['connections'] as List<dynamic>? ?? [])
            .whereType<Map<String, dynamic>>()
            .toList();
    final fx = plugins.where(_isMidiFxEntry).toList();
    if (fx.length < 2) return;
    for (final source in plugins) {
      final fed = fx.where((f) => _feeds(source, f, cables)).toList();
      for (var i = 1; i < fed.length; i++) {
        _chainAfter(source, fed[i - 1], fed[i], cables);
      }
    }
    graph['connections'] = cables;
  }

  /// Removes the cables that the 2.3.0 jacks no longer have a place for.
  ///
  /// - SEND and RETURN: the jacks are gone. Nothing ever read those cables:
  ///   they were drawn and did nothing.
  /// - MIDI cables into or out of Jam Mode and Xen: their MIDI jacks used to
  ///   do nothing either, next to the CHORD and SCALE jacks that worked.
  ///   Those jacks now carry the chords and the scale, from the modules'
  ///   own fields, so an old dead cable would show up as a second one.
  static void _dropRetiredCables(Map<String, dynamic> data) {
    final graph = data['audioGraph'] as Map<String, dynamic>?;
    if (graph == null) return;
    final harmonyModules = {
      for (final p in (data['plugins'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>())
        if (p['pluginId'] == 'com.grooveforge.jammode' ||
            p['pluginId'] == 'com.grooveforge.xen')
          p['id'],
    };
    bool retired(Map<String, dynamic> c) {
      const gone = {'sendOut', 'returnIn'};
      if (gone.contains(c['fromPort']) || gone.contains(c['toPort'])) {
        return true;
      }
      return c['fromPort'] == 'midiOut' &&
          (harmonyModules.contains(c['fromSlotId']) ||
              harmonyModules.contains(c['toSlotId']));
    }

    graph['connections'] = (graph['connections'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .where((c) => !retired(c))
        .toList();
  }

  /// Whether the raw plugin entry [p] is a MIDI FX.
  static bool _isMidiFxEntry(Map<String, dynamic> p) {
    if (p['type'] != 'gfpa') return false;
    if (_bundledMidiFx.contains(p['pluginId'])) return true;
    final source = p['descriptor'];
    return source is String &&
        RegExp(r'^type:\s*"?midi_?fx"?\s*$', multiLine: true).hasMatch(source);
  }

  /// Whether [source] fed the MIDI FX [fx]: by a MIDI cable, or by being
  /// named in the FX's `targetSlotIds` (the setup from before cables).
  static bool _feeds(
    Map<String, dynamic> source,
    Map<String, dynamic> fx,
    List<Map<String, dynamic>> cables,
  ) {
    final id = source['id'];
    if (id == fx['id']) return false;
    final targets = fx['targetSlotIds'];
    if (targets is List && targets.contains(id)) return true;
    return cables.any((c) => _isMidiCable(c, id, fx['id']));
  }

  /// Moves [next] from [source]'s MIDI OUT to [previous]'s: [next] now runs
  /// on what [previous] puts out.
  static void _chainAfter(
    Map<String, dynamic> source,
    Map<String, dynamic> previous,
    Map<String, dynamic> next,
    List<Map<String, dynamic>> cables,
  ) {
    cables.removeWhere((c) => _isMidiCable(c, source['id'], next['id']));
    final targets = next['targetSlotIds'];
    if (targets is List) targets.remove(source['id']);
    if (cables.any((c) => _isMidiCable(c, previous['id'], next['id']))) return;
    cables.add({
      'fromSlotId': previous['id'],
      'fromPort': 'midiOut',
      'toSlotId': next['id'],
      'toPort': 'midiIn',
    });
  }

  /// Whether the raw cable [c] runs from [fromId]'s MIDI OUT to [toId]'s
  /// MIDI IN.
  static bool _isMidiCable(
    Map<String, dynamic> c,
    Object? fromId,
    Object? toId,
  ) =>
      c['fromSlotId'] == fromId &&
      c['fromPort'] == 'midiOut' &&
      c['toSlotId'] == toId &&
      c['toPort'] == 'midiIn';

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
