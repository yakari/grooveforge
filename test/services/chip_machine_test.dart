// Tests of the chiptune import's machines: which track takes which voice,
// what has no room, how chords fit, and what the import then builds.
//
// What is worth pinning down:
//
//   1. **The voices keep their jobs**: the drums on the noise (or the last
//      voice of a machine with none), the bass on the triangle, the tune
//      on the first pulse, the busiest others next; what is left has no
//      room.
//   2. **A chord fits its voices**: on one voice it is the arpeggio (or
//      the top note), on an FM machine it takes up to three voices.
//   3. **The player's changes hold**: a track picked for a voice swaps
//      with the one there, and only drums go on the noise.
//   4. **The import plays what is shown**: one Chip per track placed, one
//      note at a time unless the chord has several voices, the notes cut
//      to fit.
//   5. **No more Chips than the rack plays**: the native pool has eight;
//      a ninth module would stay silent. A machine with more voices (the
//      hedgehogs' ten) keeps the rest empty, never the drums or the bass,
//      and the player cannot fill them either.

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/models/chip_model.dart';
import 'package:grooveforge/models/sequencer.dart';
import 'package:grooveforge/services/chip_machine.dart';
import 'package:grooveforge/services/midi_file_reader.dart';
import 'package:grooveforge/services/midi_import_plan.dart';
import 'package:grooveforge/services/midi_importer.dart';

import '../support/smf_writer.dart';

final AppLocalizations _l10n = lookupAppLocalizations(const Locale('en'));

/// A track named [name] of [count] quarter notes on [pitch] (a chord of
/// [pitch] and the notes [above] it when given), on [channel].
MidiImportVoice _track(
  String name,
  int pitch, {
  int count = 16,
  List<int> above = const [],
  int channel = 0,
  int program = 0,
}) {
  return MidiImportVoice(
    name: name,
    channel: channel,
    program: program,
    others: const [],
    notes: [
      for (var i = 0; i < count; i++)
        for (final p in [pitch, for (final a in above) pitch + a])
          ClipNote(start: i.toDouble(), length: 1, pitch: p, velocity: 100, channel: channel),
    ],
  );
}

/// A band: the drums, a bass, a flute tune, piano chords, a guitar and
/// strings, in that order in the file.
List<MidiImportVoice> _band() => [
      _track('Kit', 36, channel: 9),
      _track('Bass', 40, program: 33),
      _track('Flute', 79, count: 24, program: 73),
      _track('Piano', 60, count: 20, above: [4, 7]),
      _track('Guitar', 64, count: 12, program: 27),
      _track('Strings', 67, count: 8, program: 48),
    ];

/// The track names on each voice of [cast], '-' for an empty one.
List<String> _names(MachineCast cast, List<MidiImportVoice> tracks) => [
      for (final h in cast.holders) h == null ? '-' : tracks[h].name!,
    ];

void main() {
  group('the plumbers\' console', () {
    test('puts the drums on the noise, the bass on the triangle, the tune first',
        () {
      final band = _band();
      final cast = assignToMachine(_l10n, ChipMachine.plumbers, band);
      expect(_names(cast, band), ['Flute', 'Piano', 'Bass', 'Kit']);
      expect([for (final t in cast.leftOut(band.length)) band[t].name], ['Guitar', 'Strings']);
      expect(cast.used, 4);
    });

    test('plays the chords on one pulse as the arpeggio', () {
      final band = _band();
      final cast = assignToMachine(_l10n, ChipMachine.plumbers, band);
      expect(cast.chordModes[3], ChordMode.arpeggio);
      expect(cast.presets[1], 'bass', reason: 'the triangle plays the bass');
      expect(cast.presets[0], 'drums');
    });

    test('a track picked for a voice swaps with the one there', () {
      final band = _band();
      var cast = assignToMachine(_l10n, ChipMachine.plumbers, band);
      cast = cast.put(_l10n, 1, 4, band); // the guitar instead of the piano
      expect(_names(cast, band), ['Flute', 'Guitar', 'Bass', 'Kit']);
      expect(cast.leftOut(band.length), contains(3));
      // Swapping two placed tracks moves both.
      cast = cast.put(_l10n, 0, 4, band);
      expect(_names(cast, band), ['Guitar', 'Flute', 'Bass', 'Kit']);
    });

    test('only the drums go on the noise', () {
      final band = _band();
      final cast = assignToMachine(_l10n, ChipMachine.plumbers, band);
      expect(cast.put(_l10n, 3, 4, band).holders, cast.holders);
      expect(cast.fits(3, band[0]), isTrue);
      expect(cast.fits(0, band[0]), isFalse, reason: 'the plumbers keep a noise');
    });
  });

  test('with no noise, the drums take the third voice of three', () {
    final band = _band();
    final cast = assignToMachine(_l10n, ChipMachine.tapes, band);
    expect(_names(cast, band), ['Flute', 'Bass', 'Kit']);
    expect(cast.presets[0], 'drums');
  });

  test('on the hedgehogs\' console the chords take three FM voices', () {
    // The drums, the bass, the tune and the piano: FM voices to spare.
    final band = _band().take(4).toList();
    final cast = assignToMachine(_l10n, ChipMachine.hedgehogs, band);
    expect(cast.voicesOf(3), hasLength(3));
    expect(cast.chordModes[3], ChordMode.voices);
    expect(cast.machine.voices[cast.voicesOf(0).single].channel, ChipChannel.noise);
    expect(cast.leftOut(band.length), isEmpty);

    // The arpeggio gives two voices back.
    final arp = cast.withChordMode(_l10n, 3, ChordMode.arpeggio, band);
    expect(arp.voicesOf(3), hasLength(1));
    expect(arp.used, cast.used - 2);
  });

  group('the rack\'s Chips', () {
    /// Eleven tracks, as a full General MIDI song: the drums last in the
    /// file, so a cast that filled voices in file order would drop them.
    List<MidiImportVoice> eleven() => [
          for (var i = 0; i < 10; i++)
            _track('Part $i', 60 + i, count: 20 - i, program: i * 8),
          _track('Kit', 36, channel: 9),
        ]..insert(1, _track('Bass', 38, program: 33));

    test('the hedgehogs place eight tracks, the drums and the bass among them',
        () {
      final tracks = eleven();
      final cast = assignToMachine(_l10n, ChipMachine.hedgehogs, tracks);
      expect(cast.placed, hasLength(8));
      expect(cast.full, isTrue);
      final names = [for (final t in cast.placed) tracks[t].name];
      expect(names, containsAll(['Kit', 'Bass']));
    });

    test('a rack with Chips already leaves fewer to place', () {
      final tracks = eleven();
      final cast = assignToMachine(_l10n, ChipMachine.hedgehogs, tracks, slots: 3);
      expect(cast.placed, hasLength(3));
      expect([for (final t in cast.placed) tracks[t].name], contains('Kit'));
    });

    test('a full cast lets a track swap in, never fill an empty voice', () {
      final tracks = eleven();
      final cast = assignToMachine(_l10n, ChipMachine.hedgehogs, tracks);
      final empty = cast.holders.indexWhere((h) => h == null);
      final held = cast.holders.indexWhere((h) => h != null && !tracks[h].isDrums);
      final out = cast.leftOut(tracks.length).first;
      expect(empty, isNot(-1));
      expect(cast.canPut(empty, out, tracks[out]), isFalse);
      expect(cast.put(_l10n, empty, out, tracks).placed, cast.placed);
      final swapped = cast.put(_l10n, held, out, tracks);
      expect(swapped.placed, contains(out));
      expect(swapped.placed, hasLength(8));
    });
  });

  group('merging what has no room', () {
    /// The band plus a trumpet lead and a pad: on the plumbers' four voices,
    /// four tracks wait.
    List<MidiImportVoice> crowd() => [
          ..._band(),
          _track('Trumpet', 72, count: 10, program: 56),
          _track('Pad', 62, count: 6, program: 89),
        ];

    test('each track waits for nothing: it plays with a placed one of its kind', () {
      final tracks = crowd();
      final cast = assignToMachine(_l10n, ChipMachine.plumbers, tracks).withMerge(_l10n, true, tracks);
      String hostOf(String name) => switch (cast.merges[tracks.indexWhere((t) => t.name == name)]) {
            null => 'out',
            final h => tracks[h].name!,
          };
      // One guest a voice, the busiest first: the guitar joins the piano,
      // the trumpet (a lead) the flute; the strings and the pad find no
      // voice with room.
      expect(hostOf('Guitar'), 'Piano');
      expect(hostOf('Trumpet'), 'Flute');
      expect(hostOf('Strings'), 'out');
      expect(hostOf('Pad'), 'out');
      // Nobody joins the bass, which keeps its line clean.
      final bass = tracks.indexWhere((t) => t.name == 'Bass');
      expect(cast.mergedInto(bass), isEmpty);
    });

    test('the host plays its notes and its guests\' as one arpeggio', () {
      final file = readMidiFile(smfFile([
        [(0, smfTempo(120))],
        [(0, smfName('Bass')), ...smfQuarters([for (var i = 0; i < 8; i++) 40])],
        [(0, smfName('Tune')), ...smfQuarters([for (var i = 0; i < 8; i++) 76])],
        [(0, smfName('Kit')), ...smfQuarters([for (var i = 0; i < 8; i++) 36], channel: 9)],
        [(0, smfName('Pad')), ...smfQuarters([for (var i = 0; i < 4; i++) 67], channel: 3)],
      ]));
      final plan = planMidiImport(file, barsPerBlock: 4);
      final names = [for (final v in plan.voices) v.name];
      final pad = names.indexOf('Pad');
      final tune = names.indexOf('Tune');
      final cast = assignToMachine(_l10n, ChipMachine.singing, plan.voices)
          .withMerge(_l10n, true, plan.voices);
      expect(cast.merges[pad], tune);
      final (fitted, targets) = machineImport(plan, cast);
      final notes = fitted.voices[tune].notes;
      expect(notes.length, plan.voices[tune].notes.length + plan.voices[pad].notes.length);
      expect(notes.every((n) => n.channel == plan.voices[tune].channel), isTrue);
      expect(targets[tune].arpeggio, isTrue);
      expect(targets[pad].kind, MidiTargetKind.skip);
    });

    test('a track kept out stays out, and a moved host is replaced', () {
      final tracks = crowd();
      var cast = assignToMachine(_l10n, ChipMachine.plumbers, tracks).withMerge(_l10n, true, tracks);
      final pad = tracks.indexWhere((t) => t.name == 'Pad');
      final guitar = tracks.indexWhere((t) => t.name == 'Guitar');
      final piano = tracks.indexWhere((t) => t.name == 'Piano');
      // The pad takes the piano: the guitar, pushed out, has nowhere to go.
      cast = cast.withHost(pad, piano, tracks);
      expect(cast.mergedInto(piano), [pad]);
      expect(cast.merges[guitar], kKeptOut);
      cast = cast.withHost(pad, null, tracks);
      expect(cast.merges[pad], kKeptOut);
      expect(cast.mergedInto(piano), isEmpty);
      // The trumpet takes the flute's voice: the flute, out now, merges.
      final trumpet = tracks.indexWhere((t) => t.name == 'Trumpet');
      final flute = tracks.indexWhere((t) => t.name == 'Flute');
      cast = cast.put(_l10n, cast.voicesOf(flute).first, trumpet, tracks);
      expect(cast.merges[flute], isNotNull);
      expect(cast.merges[flute], isNot(kKeptOut));
      expect(cast.merges[pad], kKeptOut, reason: 'the choice holds');
    });

    test('off, nothing merges', () {
      final tracks = crowd();
      final cast = assignToMachine(_l10n, ChipMachine.plumbers, tracks)
          .withMerge(_l10n, true, tracks)
          .withMerge(_l10n, false, tracks);
      expect(cast.merges, isEmpty);
    });
  });

  test('every machine has a sound for every voice', () {
    for (final m in ChipMachine.values) {
      for (final v in m.voices) {
        expect(voicePresets(_l10n, v), isNotEmpty, reason: '$m ${v.channel}');
      }
    }
  });

  group('fitting the notes', () {
    final chord = _track('Piano', 60, count: 2, above: [4, 7, 12]).notes;

    test('the top note keeps the highest of each chord', () {
      final top = fitNotes(chord, ChordMode.topNote, 1);
      expect(top.map((n) => n.pitch), [72, 72]);
    });

    test('three voices keep the three highest notes', () {
      final three = fitNotes(chord, ChordMode.voices, 3);
      expect(three.map((n) => n.pitch).toSet(), {64, 67, 72});
      expect(three, hasLength(6));
    });

    test('a line on one voice ends each note where the next starts', () {
      const legato = [
        ClipNote(start: 0, length: 2, pitch: 60, velocity: 100),
        ClipNote(start: 1, length: 2, pitch: 62, velocity: 100),
      ];
      final line = fitNotes(legato, null, 1);
      expect(line.first.length, 1);
      expect(line.last.length, 2);
    });

    test('the drums keep the kick under the hats, then the snare', () {
      ClipNote hit(double at, int key) =>
          ClipNote(start: at, length: 0.1, pitch: key, velocity: 100, channel: 9);
      final kept = fitDrums([
        hit(0, 42), hit(0, 36), hit(0, 52), // hat, kick and China together
        hit(1, 42), hit(1, 38), // hat and snare
        hit(2, 42), // the hat alone
      ]);
      expect(kept.map((n) => n.pitch), [36, 38, 42]);
    });

    test('the arpeggio keeps every note: the Chip plays the held ones', () {
      expect(fitNotes(chord, ChordMode.arpeggio, 1), chord);
    });
  });

  test('the import builds one Chip per track placed, as the cast says', () {
    final file = readMidiFile(smfFile([
      [(0, smfTempo(120))],
      [(0, smfName('Bass')), ...smfQuarters([for (var i = 0; i < 8; i++) 40])],
      [(0, smfName('Tune')), ...smfQuarters([for (var i = 0; i < 8; i++) 76])],
      [(0, smfName('Kit')), ...smfQuarters([for (var i = 0; i < 8; i++) 36], channel: 9)],
      [(0, smfName('Pad')), ...smfQuarters([for (var i = 0; i < 4; i++) 60])],
      [(0, smfName('Bell')), ...smfQuarters([for (var i = 0; i < 2; i++) 84])],
    ]));
    final plan = planMidiImport(file, barsPerBlock: 4);
    final cast = assignToMachine(_l10n, ChipMachine.singing, plan.voices);
    final (fitted, targets) = machineImport(plan, cast);
    final names = [for (final v in plan.voices) v.name];
    final chips = [
      for (final (i, t) in targets.indexed)
        if (t.kind == MidiTargetKind.chip) names[i],
    ];
    // Three voices: the tune, the bass, the drums; the pad and bell wait.
    expect(chips, unorderedEquals(['Bass', 'Tune', 'Kit']));
    expect(targets.every((t) => !t.poly), isTrue, reason: 'one note at a time');
    expect(targets.where((t) => t.kind == MidiTargetKind.chip).map((t) => t.sound!.model).toSet(),
        {ChipModel.sid6581});
    expect(fitted.voices, hasLength(plan.voices.length));
  });
}
