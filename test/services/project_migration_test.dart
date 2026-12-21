// Tests for opening projects saved in older formats: before the MIDI Looper
// lost its cables (2.0.0), each track must end up on the instrument it was
// heard on; and so on for each later step, down to the looper leaving the
// rack (2.8.0) and its loops becoming clips (2.9.0).

import 'package:flutter_test/flutter_test.dart';

import 'package:grooveforge/models/drum_song_form.dart';
import 'package:grooveforge/models/loop_track.dart';
import 'package:grooveforge/models/sequencer.dart';
import 'package:grooveforge/services/project_migration_service.dart';

/// A raw plugin entry as a .gf file stores it.
Map<String, dynamic> _keyboard(String id, int channel) => {
      'type': 'grooveforge_keyboard',
      'id': id,
      'midiChannel': channel,
      'soundfontPath': 'piano.sf2',
    };

Map<String, dynamic> _looper(String id) =>
    {'type': 'looper', 'id': id, 'midiChannel': 0, 'pinned': false};

/// A MIDI cable from [from]'s MIDI OUT to [to]'s MIDI IN.
Map<String, dynamic> _cable(String from, String to) => {
      'fromSlotId': from,
      'fromPort': 'midiOut',
      'toSlotId': to,
      'toPort': 'midiIn',
    };

/// A track whose notes were recorded on MIDI channel [channel] (1-based).
Map<String, dynamic> _track(String id, {int channel = 1}) => {
      'id': id,
      'lengthInBeats': 4.0,
      'events': [
        {'beatOffset': 0.0, 'status': 0x90 | (channel - 1), 'data1': 60, 'data2': 100},
        {'beatOffset': 1.0, 'status': 0x80 | (channel - 1), 'data1': 60, 'data2': 0},
      ],
    };

/// A 2.0.0 project with [plugins], [cables] and the looper sessions.
Map<String, dynamic> _project(
  List<Map<String, dynamic>> plugins,
  List<Map<String, dynamic>> cables,
  Map<String, List<Map<String, dynamic>>> tracksByLooper,
) =>
    {
      'version': '2.0.0',
      'plugins': plugins,
      'audioGraph': {'connections': cables},
      'looperSessions': {
        for (final e in tracksByLooper.entries)
          e.key: {'tracks': e.value, 'quantize': 'off'},
      },
    };

/// The looper's loops once migrated, written back in the old per-loop form
/// so earlier steps can be checked as they were: since 2.8.0 the looper is
/// not a rack slot, and since 2.9.0 its loops are clips under `sequencer`.
List<Map<String, dynamic>> _tracks(Map<String, dynamic> data) => [
      for (final loop in _loops(data)) loop.toJson(),
    ];

/// The looper's loops once migrated, as the engine loads them.
List<LoopTrack> _loops(Map<String, dynamic> data) => decodeSequencerTracks(
      (data['sequencer'] as Map<String, dynamic>)['tracks'] as List<dynamic>,
    );

List<dynamic> _connections(Map<String, dynamic> data) =>
    data['audioGraph']['connections'] as List<dynamic>;

void main() {
  test('Kb1 → Looper → Kb2: the track plays on Kb2, as it was heard', () {
    final data = _project(
      [_keyboard('kb1', 1), _keyboard('kb2', 2), _looper('loop')],
      [_cable('kb1', 'loop'), _cable('loop', 'kb2')],
      {'loop': [_track('t1')]},
    );
    expect(ProjectMigrationService.migrate(data), isTrue);
    expect(data['version'], ProjectMigrationService.currentVersion);
    expect(_tracks(data).single['sourceSlotId'], 'kb2');
    expect(_connections(data), isEmpty);
  });

  test('a looper replaying into two instruments gives a track for each', () {
    final data = _project(
      [_keyboard('kb1', 1), _keyboard('kb2', 2), _keyboard('kb3', 3), _looper('loop')],
      [_cable('loop', 'kb2'), _cable('loop', 'kb3')],
      {'loop': [_track('t1')]},
    );
    ProjectMigrationService.migrate(data);
    final tracks = _tracks(data);
    expect(tracks.map((t) => t['sourceSlotId']), ['kb2', 'kb3']);
    expect(tracks.map((t) => t['id']).toSet(), hasLength(2));
  });

  test('with only an input, the track plays on the instrument it came from',
      () {
    final data = _project(
      [_keyboard('kb1', 1), _looper('loop')],
      [_cable('kb1', 'loop')],
      {'loop': [_track('t1')]},
    );
    ProjectMigrationService.migrate(data);
    expect(_tracks(data).single['sourceSlotId'], 'kb1');
  });

  test('with several inputs, the channel the notes carry picks the source',
      () {
    final data = _project(
      [_keyboard('kb1', 1), _keyboard('kb2', 2), _looper('loop')],
      [_cable('kb1', 'loop'), _cable('kb2', 'loop')],
      {'loop': [_track('t1', channel: 2)]},
    );
    ProjectMigrationService.migrate(data);
    expect(_tracks(data).single['sourceSlotId'], 'kb2');
  });

  test('a looper cabled to no instrument keeps its tracks, silent', () {
    final data = _project(
      [_looper('loop')],
      [],
      {'loop': [_track('t1')]},
    );
    ProjectMigrationService.migrate(data);
    final track = _tracks(data).single;
    expect(track.containsKey('sourceSlotId'), isFalse);
  });

  test('cables between other modules are kept', () {
    final data = _project(
      [_keyboard('kb1', 1), _keyboard('kb2', 2), _looper('loop')],
      [_cable('kb1', 'kb2'), _cable('loop', 'kb2')],
      {'loop': [_track('t1')]},
    );
    ProjectMigrationService.migrate(data);
    expect(_connections(data).single['toSlotId'], 'kb2');
    expect(_connections(data).single['fromSlotId'], 'kb1');
  });

  test('two loopers are merged into the project\'s one', () {
    final data = _project(
      [_keyboard('kb1', 1), _looper('loopA'), _looper('loopB')],
      [_cable('loopA', 'kb1'), _cable('loopB', 'kb1')],
      {
        'loopA': [_track('a')],
        'loopB': [_track('b')],
      },
    );
    ProjectMigrationService.migrate(data);
    final loopers =
        (data['plugins'] as List).where((p) => p['type'] == 'looper');
    expect(loopers, isEmpty);
    expect(data.containsKey('looperSessions'), isFalse);
    expect(_tracks(data).map((t) => t['id']), ['a', 'b']);
  });

  test('a current project is left alone', () {
    final data = _project([_looper('loop')], [], {'loop': [_track('t1')]})
      ..['version'] = ProjectMigrationService.currentVersion;
    expect(ProjectMigrationService.migrate(data), isFalse);
  });

  test('versions compare part by part', () {
    expect(ProjectMigrationService.isOlderThan('1.0.0', '2.0.0'), isTrue);
    expect(ProjectMigrationService.isOlderThan('2.0.0', '2.1.0'), isTrue);
    expect(ProjectMigrationService.isOlderThan('2.10.0', '2.9.0'), isFalse);
    expect(ProjectMigrationService.isOlderThan('2.1.0', '2.1.0'), isFalse);
  });

  test('the song form moves from the drum generators to the project', () {
    Map<String, dynamic> drums(String id, {required bool enabled}) => {
          'type': 'drum_generator',
          'id': id,
          'midiChannel': 10,
          'songForm': {
            'enabled': enabled,
            'blocks': [
              {'kind': enabled ? 'chorus' : 'verse', 'bars': 4},
            ],
          },
        };
    final data = _project(
      [drums('d1', enabled: false), drums('d2', enabled: true)],
      [],
      {},
    )..['version'] = '2.1.0';
    ProjectMigrationService.migrate(data);

    final form = data['song']['form'] as Map<String, dynamic>;
    expect(form['enabled'], isTrue, reason: 'the form that was on wins');
    expect((form['blocks'] as List).single['kind'], 'chorus');
    for (final p in data['plugins'] as List) {
      expect((p as Map).containsKey('songForm'), isFalse);
    }
  });
  test('MIDI FX fed side by side become a chain, in rack order', () {
    Map<String, dynamic> fx(String id, String pluginId, {List<String>? targets}) => {
          'type': 'gfpa',
          'id': id,
          'pluginId': pluginId,
          'midiChannel': 0,
          if (targets != null) 'targetSlotIds': targets,
        };
    final data = _project([
      _keyboard('kb', 1),
      fx('tr', 'com.grooveforge.transposer'),
      fx('harm', 'com.grooveforge.harmonizer'),
      // Fed the old way, by naming the keyboard.
      fx('arp', 'com.grooveforge.arpeggiator', targets: ['kb']),
      _keyboard('kb2', 2),
    ], [
      // Drawn in another order than the rack's.
      _cable('kb', 'harm'),
      _cable('kb', 'tr'),
      _cable('kb', 'kb2'),
    ], {})
      ..['version'] = '2.2.0';

    ProjectMigrationService.migrate(data);

    final cables = _connections(data)
        .map((c) => '${c['fromSlotId']}>${c['toSlotId']}')
        .toSet();
    // The first FX keeps the keyboard; each next one follows the one
    // before; the last one's MIDI OUT stays free. The instrument cable is
    // left alone.
    expect(cables, {'kb>tr', 'tr>harm', 'harm>arp', 'kb>kb2'});
    final arp = (data['plugins'] as List).firstWhere((p) => p['id'] == 'arp');
    expect(arp['targetSlotIds'], isEmpty);
  });
  test('SEND cables and dead MIDI cables of Jam Mode and Xen are dropped', () {
    final data = _project([
      _keyboard('kb', 1),
      _keyboard('kb2', 2),
      {'type': 'gfpa', 'id': 'xen', 'pluginId': 'com.grooveforge.xen', 'midiChannel': 0},
    ], [
      _cable('kb', 'xen'),
      _cable('xen', 'kb'),
      _cable('kb', 'kb2'),
      {'fromSlotId': 'kb', 'fromPort': 'sendOut', 'toSlotId': 'kb2', 'toPort': 'returnIn'},
    ], {})
      ..['version'] = '2.2.0';

    ProjectMigrationService.migrate(data);

    expect(
      _connections(data).map((c) => '${c['fromSlotId']}>${c['toSlotId']}'),
      ['kb>kb2'],
    );
  });

  group('the Vocoder becomes an effect played by cables (2.4.0)', () {
    /// An old Vocoder on MIDI channel [channel], with piano settings.
    Map<String, dynamic> vocoder(String id, int channel) => {
          'type': 'gfpa',
          'id': id,
          'pluginId': 'com.grooveforge.vocoder',
          'midiChannel': channel,
          'state': {
            'waveform': 2,
            'bandwidth': 0.7,
            'keyboardConfig': {'keyCount': 25},
          },
        };

    /// A 2.3.0 project with [plugins] and [cables].
    Map<String, dynamic> project(
      List<Map<String, dynamic>> plugins,
      List<Map<String, dynamic>> cables,
    ) =>
        _project(plugins, cables, {})..['version'] = '2.3.0';

    List<Map<String, dynamic>> plugins(Map<String, dynamic> data) =>
        (data['plugins'] as List).cast<Map<String, dynamic>>();

    Set<String> cables(Map<String, dynamic> data) => {
          for (final c in _connections(data))
            '${c['fromSlotId']}:${c['fromPort']}>${c['toSlotId']}:${c['toPort']}',
        };

    test('a keyboard on its old channel plays it, the mic feeds it', () {
      final data = project([vocoder('voc', 4)], []);

      ProjectMigrationService.migrate(data);

      final all = plugins(data);
      final live = all.firstWhere((p) => p['type'] == 'live_input_source');
      final kb = all.firstWhere((p) => p['type'] == 'grooveforge_keyboard');
      final voc = all.firstWhere((p) => p['id'] == 'voc');
      // The keyboard relays the channel without a sound of its own, and
      // keeps the Vocoder's piano settings.
      expect(kb['midiChannel'], 4);
      expect(kb['state']['soundfontPath'], 'midiControllerOnly');
      expect(kb['state']['keyboardConfig'], {'keyCount': 25});
      // The Vocoder owns no channel any more; its sound settings stay.
      expect(voc['midiChannel'], 0);
      expect(voc['state'], {'waveform': 2, 'bandwidth': 0.7});
      expect(all.indexOf(kb), lessThan(all.indexOf(voc)));
      expect(cables(data), {
        '${kb['id']}:midiOut>voc:midiIn',
        '${live['id']}:audioOutL>voc:audioInL',
      });
      // New ids clash with nothing.
      expect(all.map((p) => p['id']).toSet(), hasLength(all.length));
    });

    test('the rack\'s Live Input is reused, and feeds every Vocoder', () {
      final data = project([
        {'type': 'live_input_source', 'id': 'mic'},
        vocoder('v1', 2),
        vocoder('v2', 3),
      ], []);

      ProjectMigrationService.migrate(data);

      final all = plugins(data);
      expect(all.where((p) => p['type'] == 'live_input_source'), hasLength(1));
      expect(all.where((p) => p['type'] == 'grooveforge_keyboard'), hasLength(2));
      expect(cables(data), containsAll([
        'mic:audioOutL>v1:audioInL',
        'mic:audioOutL>v2:audioInL',
      ]));
    });

    test('its MIDI OUT, its scale and its places go to the keyboard', () {
      final data = project([
        {
          'type': 'gfpa',
          'id': 'jam',
          'pluginId': 'com.grooveforge.jammode',
          'midiChannel': 0,
          'masterSlotId': 'voc',
          'targetSlotIds': ['voc'],
        },
        vocoder('voc', 2),
        {'type': 'gfpa', 'id': 'arp', 'pluginId': 'com.grooveforge.arpeggiator', 'midiChannel': 0},
        _keyboard('piano', 1),
      ], [
        _cable('jam', 'voc'),
        _cable('voc', 'arp'),
        _cable('arp', 'voc'),
        _cable('voc', 'piano'),
        {'fromSlotId': 'voc', 'fromPort': 'audioOutL', 'toSlotId': 'piano', 'toPort': 'audioInL'},
        // Its old audio inputs did nothing.
        {'fromSlotId': 'piano', 'fromPort': 'audioOutL', 'toSlotId': 'voc', 'toPort': 'audioInL'},
      ]);

      ProjectMigrationService.migrate(data);

      final kb = plugins(data).firstWhere(
          (p) => p['type'] == 'grooveforge_keyboard' && p['id'] != 'piano');
      final k = kb['id'];
      final jam = plugins(data).firstWhere((p) => p['id'] == 'jam');
      expect(jam['masterSlotId'], k);
      expect(jam['targetSlotIds'], [k]);
      final all = cables(data);
      expect(all, containsAll([
        'jam:midiOut>$k:midiIn',
        '$k:midiOut>arp:midiIn',
        // A MIDI FX playing it still does.
        'arp:midiOut>voc:midiIn',
        '$k:midiOut>piano:midiIn',
        '$k:midiOut>voc:midiIn',
        // Its sound still goes where it went.
        'voc:audioOutL>piano:audioInL',
      ]));
      expect(all, isNot(contains('piano:audioOutL>voc:audioInL')));
      expect(all.where((c) => c.startsWith('voc:midiOut')), isEmpty);
    });

    test('a project without a Vocoder is unchanged by this step', () {
      final data = project([_keyboard('kb', 1)], [_cable('kb', 'kb')]);
      ProjectMigrationService.migrate(data);
      expect(plugins(data), hasLength(1));
      expect(data['version'], ProjectMigrationService.currentVersion);
    });
  });

  test('a MIDI Harmonizer saved on the 0..24 range keeps its intervals', () {
    // A major third and a fifth, stored as knob positions over 0..24.
    final data = <String, dynamic>{
      'version': '2.4.0',
      'plugins': [
        {
          'id': 'slot-1',
          'type': 'gfpa',
          'pluginId': 'com.grooveforge.harmonizer',
          'state': {'interval1': 4 / 24, 'interval2': 7 / 24, 'voice_count': 1 / 3},
        },
        {
          'id': 'slot-2',
          'type': 'gfpa',
          'pluginId': 'com.grooveforge.audio_harmonizer',
          'state': {'voice1_semitones': 0.25},
        },
      ],
    };
    expect(ProjectMigrationService.migrate(data), isTrue);
    final plugins = data['plugins'] as List;
    final midi = plugins[0]['state'] as Map<String, dynamic>;
    // Back to semitones on the new -24..+24 range.
    expect(midi['interval1'] * 48 - 24, closeTo(4, 1e-9));
    expect(midi['interval2'] * 48 - 24, closeTo(7, 1e-9));
    expect(midi['voice_count'], 1 / 3, reason: 'not an interval');
    expect(plugins[1]['state']['voice1_semitones'], 0.25,
        reason: 'the Audio Harmonizer always had the wide range');
  });

  group('the audio jacks go stereo (2.6.0)', () {
    /// An audio cable between [from]'s and [to]'s jacks on [side] (L or R).
    Map<String, dynamic> audio(String from, String to, String side,
            {int? color}) =>
        {
          'fromSlotId': from,
          'fromPort': 'audioOut$side',
          'toSlotId': to,
          'toPort': 'audioIn$side',
          if (color != null) 'cableColor': color,
        };

    Map<String, dynamic> gfpa(String id, String pluginId) =>
        {'type': 'gfpa', 'id': id, 'pluginId': pluginId};

    /// Migrates a 2.5.0 project with [plugins] and [cables], and returns its
    /// cables as "from:port>to:port" strings.
    Set<String> migrated(
      List<Map<String, dynamic>> plugins,
      List<Map<String, dynamic>> cables,
    ) {
      final data = <String, dynamic>{
        'version': '2.5.0',
        'plugins': plugins,
        'audioGraph': {'connections': cables},
      };
      expect(ProjectMigrationService.migrate(data), isTrue);
      return {
        for (final c in _connections(data).cast<Map<String, dynamic>>())
          '${c['fromSlotId']}:${c['fromPort']}>${c['toSlotId']}:${c['toPort']}',
      };
    }

    final rack = [
      _keyboard('kb1', 1),
      _keyboard('kb2', 2),
      gfpa('rev', 'com.grooveforge.reverb'),
    ];

    test('a left and right pair becomes the one stereo cable', () {
      expect(
        migrated(rack, [audio('kb1', 'rev', 'L'), audio('kb1', 'rev', 'R')]),
        {'kb1:audioOutL>rev:audioInL'},
      );
    });

    test('a right cable on its own becomes a stereo cable, colour and all',
        () {
      final data = <String, dynamic>{
        'version': '2.5.0',
        'plugins': rack,
        'audioGraph': {
          'connections': [audio('kb1', 'rev', 'R', color: 0xFF00FF00)],
        },
      };
      ProjectMigrationService.migrate(data);
      expect(_connections(data), [
        {
          'fromSlotId': 'kb1',
          'fromPort': 'audioOutL',
          'toSlotId': 'rev',
          'toPort': 'audioInL',
          'cableColor': 0xFF00FF00,
        },
      ]);
    });

    test('a right cable into a module fed by another one goes', () {
      // It never made a sound, and a second source into one effect would
      // be refused.
      expect(
        migrated(rack, [audio('kb1', 'rev', 'L'), audio('kb2', 'rev', 'R')]),
        {'kb1:audioOutL>rev:audioInL'},
      );
    });

    test('a MIDI FX loses its audio cables, not its MIDI ones', () {
      final plugins = [
        ...rack,
        gfpa('vel', 'com.grooveforge.velocity_curve'),
      ];
      expect(
        migrated(plugins, [
          _cable('kb1', 'vel'),
          audio('vel', 'rev', 'L'),
          audio('vel', 'rev', 'R'),
        ]),
        {'kb1:midiOut>vel:midiIn'},
      );
    });
  });

  group('2.7.0: the generators play down a MIDI cable', () {
    Map<String, dynamic> project() => <String, dynamic>{
          'version': '2.6.0',
          'plugins': [
            {'type': 'gfpa', 'id': 'chip', 'pluginId': 'com.grooveforge.chip'},
            {'type': 'gfpa', 'id': 'riff', 'pluginId': 'com.grooveforge.riff'},
            {'type': 'drum_generator', 'id': 'drums', 'targetSlotId': 'chip'},
            {'type': 'bass_generator', 'id': 'bass', 'targetSlotId': 'riff'},
            // Its instrument was removed before the file was saved.
            {'type': 'bass_generator', 'id': 'lost', 'targetSlotId': 'gone'},
            {'type': 'drum_generator', 'id': 'own'},
          ],
          'audioGraph': {'connections': <dynamic>[]},
        };

    List<String> cables(Map<String, dynamic> data) => [
          for (final c in _connections(data))
            '${c['fromSlotId']}:${c['fromPort']}>${c['toSlotId']}:${c['toPort']}',
        ];

    test('"Plays on" becomes a cable from MIDI OUT into the instrument', () {
      final data = project();
      ProjectMigrationService.migrate(data);
      expect(cables(data), [
        'drums:midiOut>chip:midiIn',
        'bass:midiOut>riff:midiIn',
      ]);
      // The field is gone; a lost target gives no cable.
      for (final p in (data['plugins'] as List).cast<Map<String, dynamic>>()) {
        expect(p.containsKey('targetSlotId'), isFalse, reason: '${p['id']}');
      }
    });

    test('a cable already there is not laid twice', () {
      final data = project();
      (data['audioGraph']['connections'] as List).add({
        'fromSlotId': 'drums',
        'fromPort': 'midiOut',
        'toSlotId': 'chip',
        'toPort': 'midiIn',
      });
      ProjectMigrationService.migrate(data);
      expect(cables(data).where((c) => c.startsWith('drums:')), hasLength(1));
    });
  });

  group('2.8.0: the MIDI Looper leaves the rack', () {
    Map<String, dynamic> project() => <String, dynamic>{
          'version': '2.7.0',
          'plugins': [_keyboard('kb1', 1), _looper('slot-3')],
          'audioGraph': {'connections': <dynamic>[]},
          'looperSessions': {
            'slot-3': {
              'tracks': [_track('t1')],
              'quantize': 'eighth',
            },
          },
          'ccMappings': [
            {
              'cc': 20,
              'target': {
                'type': 'slotParam',
                'slotId': 'slot-3',
                'paramKey': 'loop_button',
                'mode': 'toggle',
              },
            },
            {
              'cc': 21,
              'target': {
                'type': 'slotParam',
                'slotId': 'kb1',
                'paramKey': 'octave_up',
                'mode': 'toggle',
              },
            },
          ],
        };

    test('the slot goes, its loops stay, under the project', () {
      final data = project();
      expect(ProjectMigrationService.migrate(data), isTrue);
      expect((data['plugins'] as List).map((p) => p['id']), ['kb1']);
      expect(data.containsKey('looperSessions'), isFalse);
      expect(_tracks(data).single['id'], 't1');
      expect(data['sequencer']['quantize'], 'eighth');
    });

    test('the pedal bound to the slot drives the project\'s looper', () {
      final data = project();
      ProjectMigrationService.migrate(data);
      final targets = [
        for (final m in data['ccMappings'] as List) m['target']['slotId'],
      ];
      expect(targets, ['looper', 'kb1']);
    });

    test('a project without a looper gets no session from the file', () {
      final data = project()
        ..['plugins'] = [_keyboard('kb1', 1)]
        ..['looperSessions'] = <String, dynamic>{};
      ProjectMigrationService.migrate(data);
      expect(data.containsKey('sequencer'), isFalse);
    });
  });

  group('2.9.0: the loops become clips', () {
    /// A note-on or note-off on channel 1 at [beat].
    Map<String, dynamic> ev(double beat, int status, int data1, int data2) =>
        {'beatOffset': beat, 'status': status, 'data1': data1, 'data2': data2};

    /// A 2.8.0 project whose looper holds [loops].
    Map<String, dynamic> project(List<Map<String, dynamic>> loops) => {
          'version': '2.8.0',
          'plugins': [_keyboard('kb1', 1), _keyboard('kb2', 2)],
          'audioGraph': {'connections': <dynamic>[]},
          'looperSessions': {
            'looper': {
              'tracks': loops,
              'quantize': 'sixteenth',
              'recordKind': 'chorus',
            },
          },
        };

    /// A loop recorded from [source] in [section] (null: free).
    Map<String, dynamic> loop(
      String id,
      String? source,
      String? section,
      List<Map<String, dynamic>> events, {
      String speed = 'normal',
    }) =>
        {
          'id': id,
          'sourceSlotId': source,
          if (section != null) 'section': section,
          'lengthInBeats': 8.0,
          'events': events,
          'speed': speed,
        };

    final verse = [ev(0, 0x90, 60, 100), ev(1, 0x80, 60, 0)];

    test('passes on the same cell are the layers of one clip', () {
      final data = project([
        loop('v1', 'kb1', 'verse', verse),
        loop('c1', 'kb1', 'chorus', verse),
        loop('v2', 'kb1', 'verse', verse),
        loop('b1', 'kb2', null, verse),
      ]);
      expect(ProjectMigrationService.migrate(data), isTrue);
      expect(data['version'], '2.9.0');
      final tracks = data['sequencer']['tracks'] as List;
      expect(tracks.map((t) => t['slotId']), ['kb1', 'kb2']);
      final clips = tracks.first['clips'] as List;
      expect(clips.map((c) => c['part']), ['verse', 'chorus']);
      expect((clips.first['layers'] as List).map((l) => l['id']), ['v1', 'v2']);
      expect(tracks.last['clips'].single['part'], isNull);
      // The recording choices come along.
      expect(data['sequencer']['quantize'], 'sixteenth');
      expect(data['sequencer']['recordKind'], 'chorus');
    });

    test('events become notes, and the rest stays beside them', () {
      final data = project([
        loop('v1', 'kb1', 'verse', [
          ev(0.5, 0x80, 64, 0), // released before the recording started
          ev(1, 0x90, 60, 90),
          ev(1, 0xB0, 64, 127), // sustain pedal down
          ev(2, 0x90, 60, 0), // a note-on at 0 ends the note too
          ev(6, 0x91, 67, 80), // still held when the loop ends
        ]),
      ]);
      ProjectMigrationService.migrate(data);
      final layer = data['sequencer']['tracks'][0]['clips'][0]['layers'][0];
      expect(layer['notes'], [
        {'start': 1.0, 'length': 1.0, 'pitch': 60, 'velocity': 90},
        {'start': 6.0, 'length': 2.0, 'pitch': 67, 'velocity': 80, 'channel': 1},
      ]);
      expect((layer['events'] as List).map((e) => e['status']), [0x80, 0xB0]);
    });

    test('a layer set apart from its clip keeps its own setting', () {
      final data = project([
        loop('v1', 'kb1', 'verse', verse),
        loop('v2', 'kb1', 'verse', verse, speed: 'half'),
      ]);
      ProjectMigrationService.migrate(data);
      final clip = data['sequencer']['tracks'][0]['clips'][0];
      expect(clip['speed'], 'normal');
      expect(clip['layers'][0].containsKey('speed'), isFalse);
      expect(clip['layers'][1]['speed'], 'half');
      expect(_loops(data).map((l) => l.speed),
          [LoopTrackSpeed.normal, LoopTrackSpeed.half]);
    });

    test('the loops replay what was recorded', () {
      final data = project([
        loop('v1', 'kb1', 'verse', [
          ev(0, 0x90, 60, 100),
          ev(0.5, 0xE0, 0, 80), // pitch bend
          ev(1, 0x80, 60, 0),
          ev(1, 0x90, 60, 110), // the same key struck again
          ev(2, 0x80, 60, 0),
        ]),
        loop('orphan', null, null, verse),
      ]);
      ProjectMigrationService.migrate(data);
      final loops = _loops(data);
      expect(loops.first.section, DrumBlockKind.verse);
      expect(loops.last.sourceSlotId, isNull);
      expect(
        [for (final e in loops.first.events) (e.beatOffset, e.status, e.data2)],
        [
          (0.0, 0x90, 100),
          (0.5, 0xE0, 80),
          (1.0, 0x80, 0),
          (1.0, 0x90, 110),
          (2.0, 0x80, 0),
        ],
      );
    });
  });
}
