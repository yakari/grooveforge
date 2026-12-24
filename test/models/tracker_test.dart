// Tests for the tracker's model: how its effects become MIDI, how notes
// sit in columns, and how typing on a line changes a layer's notes.

import 'package:flutter_test/flutter_test.dart';

import 'package:grooveforge/models/loop_track.dart';
import 'package:grooveforge/models/sequencer.dart';
import 'package:grooveforge/models/tracker.dart';
import 'package:grooveforge/models/tracker_effect.dart';

/// A quarter-beat line: four lines per beat.
const double _line = 0.25;

/// A note of [length] beats at [start].
ClipNote _note(double start, double length, int pitch, {int velocity = 100}) =>
    ClipNote(start: start, length: length, pitch: pitch, velocity: velocity);

/// The effect [command] with [value] on line [line].
TrackerEffect _fx(TrackerCommand command, int value, int line) =>
    TrackerEffect.of(command, value, beat: line * _line, length: _line);

/// The pitches of the note-ons in [events], in order.
List<int> _struck(List<TimestampedMidiEvent> events) => [
      for (final e in events)
        if ((e.status & 0xF0) == 0x90 && e.data2 > 0) e.data1,
    ];

/// The 14-bit values of the pitch bends in [events], in order.
List<int> _bends(List<TimestampedMidiEvent> events) => [
      for (final e in events)
        if ((e.status & 0xF0) == 0xE0) e.data1 | (e.data2 << 7),
    ];

void main() {
  group('effect codes', () {
    test('extended commands keep their own first digit', () {
      final cut = TrackerEffect.of(TrackerCommand.noteCut, 3, beat: 0, length: _line);
      expect(cut.code, 0xE);
      expect(cut.param, 0xC3);
      expect(cut.command, TrackerCommand.noteCut);
      expect(cut.value, 3);
    });

    test('000 is no effect, and an unknown command is kept but not played', () {
      expect(TrackerCommand.of(0, 0), isNull);
      expect(const TrackerEffect(beat: 0, length: _line, code: 0xF, param: 6).command,
          isNull);
    });

    test('a volume never goes past 64', () {
      expect(_fx(TrackerCommand.setVolume, 200, 0).param, 64);
    });
  });

  group('rendering', () {
    test('no effect plays the notes as they are', () {
      final notes = [_note(0, 1, 60)];
      expect(renderTracker(notes: notes, others: const [], effects: const []).length, 2);
    });

    test('0xy plays the note, x above and y above, one per tick', () {
      final events = renderTracker(
        notes: [_note(0, _line, 60)],
        others: const [],
        effects: [_fx(TrackerCommand.arpeggio, 0x47, 0)],
      );
      expect(_struck(events), [60, 64, 67, 60, 64, 67]);
    });

    test('1xx bends the pitch up on every tick but the first', () {
      final events = renderTracker(
        notes: [_note(0, 1, 60)],
        others: const [],
        effects: [_fx(TrackerCommand.slideUp, 0x10, 0)], // a semitone a tick
        bendRange: 12,
      );
      final bends = _bends(events);
      // Back in tune at the start of the loop, then five steps up.
      expect(bends.first, 8192);
      expect(bends.length, 6);
      expect(bends.last, 8192 + (5 / 12 * 8191).round());
    });

    test('a slide stops at the edge of the bend range', () {
      final events = renderTracker(
        notes: [_note(0, 1, 60)],
        others: const [],
        effects: [_fx(TrackerCommand.slideUp, 0xFF, 0)],
      );
      expect(_bends(events).last, 16383);
    });

    test('3xx glides to its note instead of striking it', () {
      final events = renderTracker(
        notes: [_note(0, _line, 60), _note(_line, _line, 62)],
        others: const [],
        effects: [_fx(TrackerCommand.glide, 0x02, 1)], // 1/8 semitone a tick
        bendRange: 2,
      );
      expect(_struck(events), [60]);
      final bends = _bends(events);
      expect(bends.last, 8192 + (5 * 0.125 / 2 * 8191).round());
      // The held note lasts until the glided-to note would have ended.
      final split = splitNotes(events, 1);
      expect(split.notes.single.end, 0.5);
    });

    test('a struck note starts back in tune after a slide', () {
      final events = renderTracker(
        notes: [_note(0, _line, 60), _note(0.5, _line, 64)],
        others: const [],
        effects: [_fx(TrackerCommand.slideDown, 0x08, 0)],
      );
      final bend = events.lastWhere((e) => (e.status & 0xF0) == 0xE0);
      expect(bend.beatOffset, 0.5);
      expect(bend.data1 | (bend.data2 << 7), 8192);
      // The bend comes before the note-on on the same beat.
      final at = events.where((e) => e.beatOffset == 0.5).toList();
      expect((at.first.status & 0xF0), 0xE0);
    });

    test('ECx cuts the note x ticks into the line', () {
      final events = renderTracker(
        notes: [_note(0, 1, 60)],
        others: const [],
        effects: [_fx(TrackerCommand.noteCut, 3, 0)],
      );
      expect(splitNotes(events, 1).notes.single.end, closeTo(3 * _line / 6, 1e-9));
    });

    test('EDx delays the note by x ticks', () {
      final events = renderTracker(
        notes: [_note(0, 1, 60)],
        others: const [],
        effects: [_fx(TrackerCommand.noteDelay, 2, 0)],
      );
      final note = splitNotes(events, 1).notes.single;
      expect(note.start, closeTo(2 * _line / 6, 1e-9));
      expect(note.end, 1);
    });

    test('E9x strikes the note again every x ticks', () {
      final events = renderTracker(
        notes: [_note(0, 1, 60)],
        others: const [],
        effects: [_fx(TrackerCommand.retrigger, 2, 0)],
      );
      expect(_struck(events), [60, 60, 60]);
    });

    test('Cxx and Axy become the expression controller', () {
      final events = renderTracker(
        notes: [_note(0, 1, 60)],
        others: const [],
        effects: [
          _fx(TrackerCommand.setVolume, 32, 0),
          _fx(TrackerCommand.volumeSlide, 0x02, 1), // down 2 a tick
        ],
      );
      final cc = [
        for (final e in events)
          if ((e.status & 0xF0) == 0xB0 && e.data1 == 11) e.data2,
      ];
      expect(cc.first, 127); // full at the start of the loop
      expect(cc[1], 64); // half
      expect(cc.last, ((32 - 10) * 127 / 64).round());
    });
  });

  group('columns', () {
    test('a melody stays in one column, a chord spreads over several', () {
      final layout = TrackerLayout.of([
        _note(0, 1, 60),
        _note(0, 1, 64),
        _note(1, 1, 62),
      ]);
      expect(layout.columns.length, 2);
      expect(layout.columns[0].map((i) => layout.notes[i].pitch), [60, 62]);
      expect(layout.columns[1].map((i) => layout.notes[i].pitch), [64]);
    });

    test('a note ending before the next one shows a note-off', () {
      final layout = TrackerLayout.of([_note(0, 0.5, 60), _note(1, 1, 62)]);
      expect(layout.releasedOn(0, 0.5, 0.75, 4), isTrue);
      // Released right where the next note is struck: no note-off shown.
      final legato = TrackerLayout.of([_note(0, 1, 60), _note(1, 1, 62)]);
      expect(legato.releasedOn(0, 1, 1.25, 4), isFalse);
    });
  });

  group('editing', () {
    test('a note typed on a silent line rings until the next one', () {
      final layout = TrackerLayout.of([_note(2, 1, 67)]);
      final notes = trackerWriteNote(layout,
          column: 0, beat: 0, length: _line, clipLength: 4, pitch: 60);
      final c = notes.firstWhere((n) => n.pitch == 60);
      expect(c.start, 0);
      expect(c.end, 2);
    });

    test('a note typed while another rings cuts it and takes its place', () {
      final layout = TrackerLayout.of([_note(0, 4, 60)]);
      final notes = trackerWriteNote(layout,
          column: 0, beat: 1, length: _line, clipLength: 4, pitch: 64);
      expect(notes.firstWhere((n) => n.pitch == 60).end, 1);
      expect(notes.firstWhere((n) => n.pitch == 64).end, 4);
    });

    test('a note typed over a note changes its pitch only', () {
      final layout = TrackerLayout.of([_note(1, 0.5, 60, velocity: 40)]);
      final notes = trackerWriteNote(layout,
          column: 0, beat: 1, length: _line, clipLength: 4, pitch: 62);
      expect(notes.single.pitch, 62);
      expect(notes.single.length, 0.5);
      expect(notes.single.velocity, 40);
    });

    test('a note-off stops the ringing note', () {
      final layout = TrackerLayout.of([_note(0, 4, 60)]);
      final notes = trackerWriteOff(layout, column: 0, beat: 2, length: _line);
      expect(notes.single.end, 2);
    });

    test('clearing a note lets the previous one ring on', () {
      final layout = TrackerLayout.of([_note(0, 1, 60), _note(1, 1, 62)]);
      final notes = trackerClearNote(layout,
          column: 0, beat: 1, length: _line, clipLength: 4);
      expect(notes.single.pitch, 60);
      expect(notes.single.end, 2);
    });

    test('clearing a note-off lets the note ring until the next one', () {
      final layout = TrackerLayout.of([_note(0, 0.5, 60), _note(2, 1, 62)]);
      final notes = trackerClearNote(layout,
          column: 0, beat: 0.5, length: _line, clipLength: 4);
      expect(notes.firstWhere((n) => n.pitch == 60).end, 2);
    });

    test('one effect per line', () {
      var effects = trackerSetEffect(const [],
          beat: 0, length: _line, effect: _fx(TrackerCommand.vibrato, 0x44, 0));
      effects = trackerSetEffect(effects,
          beat: 0, length: _line, effect: _fx(TrackerCommand.arpeggio, 0x37, 0));
      expect(effects.single.command, TrackerCommand.arpeggio);
      effects = trackerSetEffect(effects, beat: 0, length: _line, effect: null);
      expect(effects, isEmpty);
    });

    test('a tracker volume maps onto a velocity and back', () {
      expect(trackerVolumeToVelocity(64), 127);
      expect(trackerVelocityToVolume(127), 64);
      expect(trackerVolumeToVelocity(0), 1); // a note is never silent
    });

    test('notes are named the tracker way', () {
      expect(trackerNoteName(60), 'C-4');
      expect(trackerNoteName(66), 'F#4');
    });
  });

  group('saving', () {
    test('effects survive the project file', () {
      final layer = LoopTrack(
        id: 'l1',
        sourceSlotId: 'kb',
        lengthInBeats: 4,
        events: joinNotes([_note(0, 1, 60)], const []),
        effects: [_fx(TrackerCommand.vibrato, 0x48, 2)],
      );
      final back = decodeSequencerTracks(encodeSequencerTracks([layer])).single;
      expect(back.effects.single.param, 0x48);
      expect(back.effects.single.beat, 0.5);
      expect(LoopTrack.fromJson(layer.toJson()).effects.single.code, 4);
    });
  });
}
