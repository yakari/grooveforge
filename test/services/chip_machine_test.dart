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
