// Tests for the MIDI Looper / Sequencer's clip model: the looper's loops
// grouped into tracks, clips and layers, and their MIDI events turned into
// notes and back without changing what plays.

import 'package:flutter_test/flutter_test.dart';

import 'package:grooveforge/models/drum_song_form.dart';
import 'package:grooveforge/models/song_part.dart';
import 'package:grooveforge/models/loop_track.dart';
import 'package:grooveforge/models/sequencer.dart';

/// A MIDI event at [beat].
TimestampedMidiEvent ev(double beat, int status, int data1, int data2) =>
    TimestampedMidiEvent(
      beatOffset: beat,
      status: status,
      data1: data1,
      data2: data2,
    );

/// The events of [events] as (beat, status, data1, data2) records, which
/// compare by value.
List<(double, int, int, int)> flat(List<TimestampedMidiEvent> events) => [
      for (final e in events) (e.beatOffset, e.status, e.data1, e.data2),
    ];

/// A loop recorded from [source] in [section], holding one note.
LoopTrack loop(String id, String? source, DrumBlockKind? section) => LoopTrack(
      id: id,
      sourceSlotId: source,
      section: section,
      lengthInBeats: 4,
      events: [ev(0, 0x90, 60, 100), ev(1, 0x80, 60, 0)],
    );

void main() {
  group('notes', () {
    test('a key struck twice before release ends first pressed, first', () {
      final split = splitNotes([
        ev(0, 0x90, 60, 100),
        ev(1, 0x90, 60, 90),
        ev(2, 0x80, 60, 0),
        ev(3, 0x80, 60, 0),
      ], 4);
      expect([for (final n in split.notes) (n.start, n.length, n.velocity)],
          [(0.0, 2.0, 100), (1.0, 2.0, 90)]);
    });

    test('notes on other channels are told apart', () {
      final split = splitNotes([
        ev(0, 0x90, 60, 100),
        ev(0, 0x91, 60, 100),
        ev(1, 0x81, 60, 0),
        ev(2, 0x80, 60, 0),
      ], 4);
      expect([for (final n in split.notes) (n.channel, n.length)],
          [(0, 2.0), (1, 1.0)]);
    });

    test('a note touching the next one on the same key is not cut', () {
      // 0.1 + 0.2 is not 0.3 in floating point: the first note's end must
      // still come before the second note's start.
      final events = [
        ev(0.1, 0x90, 60, 100),
        ev(0.3, 0x80, 60, 0),
        ev(0.3, 0x90, 60, 100),
        ev(0.6, 0x80, 60, 0),
      ];
      final split = splitNotes(events, 4);
      final notes = [
        ClipNote(
          start: split.notes.first.start,
          length: 0.2,
          pitch: 60,
          velocity: 100,
        ),
        split.notes.last,
      ];
      expect(flat(joinNotes(notes, const [])), flat(events));
    });

    test('a note with no length starts before it ends', () {
      final events = [ev(1, 0x90, 60, 100), ev(1, 0x80, 60, 0)];
      final split = splitNotes(events, 4);
      expect(split.notes.single.length, 0);
      expect(flat(joinNotes(split.notes, split.others)), flat(events));
    });

    test('a note still held at the end of the loop ends there', () {
      final split = splitNotes([ev(3, 0x90, 60, 100)], 4);
      expect(split.notes.single.length, 1);
      // With no length known yet, it ends on the last event.
      expect(splitNotes([ev(3, 0x90, 60, 100)], null).notes.single.length, 0);
    });

    test('controllers and stray note-offs are kept beside the notes', () {
      final split = splitNotes([
        ev(0, 0x80, 62, 0),
        ev(0, 0xB0, 64, 127),
        ev(1, 0x90, 60, 100),
        ev(2, 0x80, 60, 0),
      ], 4);
      expect(split.notes, hasLength(1));
      expect(flat(split.others), [(0.0, 0x80, 62, 0), (0.0, 0xB0, 64, 127)]);
    });
  });

  group('tracks and clips', () {
    test('one track per instrument, one clip per part, passes as layers',
        () {
      final tracks = groupIntoTracks([
        loop('v1', 'kb1', DrumBlockKind.verse),
        loop('free', 'kb2', null),
        loop('v2', 'kb1', DrumBlockKind.verse),
        loop('c1', 'kb1', DrumBlockKind.chorus),
      ]);
      expect(tracks.map((t) => t.slotId), ['kb1', 'kb2']);
      final kb1 = tracks.first;
      expect(kb1.clips.map((c) => c.part),
          [SongPart.ofKind(DrumBlockKind.verse), SongPart.ofKind(DrumBlockKind.chorus)]);
      expect(kb1.clipFor(SongPart.ofKind(DrumBlockKind.verse))!.layers.map((l) => l.id),
          ['v1', 'v2']);
      expect(tracks.last.clipFor(null)!.layers.single.id, 'free');
      expect(kb1.clipFor(SongPart.ofKind(DrumBlockKind.bridge)), isNull);
    });

    test('a loop that lost its instrument keeps a track of its own', () {
      final tracks = groupIntoTracks([loop('lost', null, null)]);
      expect(tracks.single.slotId, isNull);
    });
  });

  group('project file', () {
    test('saving then reading gives the same loops', () {
      final loops = [
        loop('v1', 'kb1', DrumBlockKind.verse)
          ..muted = true
          ..events.insert(1, ev(0.5, 0xE0, 0, 70)),
        loop('v2', 'kb1', DrumBlockKind.verse)
          ..reversed = true
          ..volumeScale = 0.5,
        loop('free', 'kb2', null)..quantize = LoopQuantize.eighth,
      ];
      final read = decodeSequencerTracks(encodeSequencerTracks(loops));
      expect(read.map((l) => l.id), ['v1', 'v2', 'free']);
      for (var i = 0; i < loops.length; i++) {
        final (a, b) = (loops[i], read[i]);
        expect(b.sourceSlotId, a.sourceSlotId);
        expect(b.section, a.section);
        expect(b.lengthInBeats, a.lengthInBeats);
        expect(flat(b.events), flat(a.events));
        expect((b.muted, b.reversed, b.speed, b.quantize, b.volumeScale),
            (a.muted, a.reversed, a.speed, a.quantize, a.volumeScale));
      }
    });

    test('a clip writes its settings once, a layer only what differs', () {
      final json = encodeSequencerTracks([
        loop('v1', 'kb1', DrumBlockKind.verse),
        loop('v2', 'kb1', DrumBlockKind.verse)..speed = LoopTrackSpeed.half,
      ]);
      final clip = json.single['clips'][0] as Map<String, dynamic>;
      expect(clip['speed'], 'normal');
      final layers = clip['layers'] as List;
      expect(layers[0].keys, ['id', 'notes']);
      expect(layers[1]['speed'], 'half');
    });

    test('an unknown part, written by a newer version, reads as free', () {
      final read = decodeSequencerTracks([
        {
          'slotId': 'kb1',
          'clips': [
            {
              'part': 'solo',
              'layers': [
                {'id': 'x', 'notes': <dynamic>[]},
              ],
            },
          ],
        },
      ]);
      expect(read.single.section, isNull);
    });
  });
}
