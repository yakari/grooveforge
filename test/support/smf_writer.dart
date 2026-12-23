// A small Standard MIDI File writer, for tests of the MIDI import.

import 'dart:typed_data';

/// One event to write: [delta] ticks after the previous one, then its raw
/// bytes (status included, or left out for running status).
typedef SmfEvent = (int delta, List<int> bytes);

/// A variable-length number, as MIDI files store times.
List<int> _varInt(int value) {
  final bytes = [value & 0x7F];
  for (var v = value >> 7; v > 0; v >>= 7) {
    bytes.insert(0, (v & 0x7F) | 0x80);
  }
  return bytes;
}

/// A big-endian number of [size] bytes.
List<int> _be(int value, int size) =>
    [for (var i = size - 1; i >= 0; i--) (value >> (8 * i)) & 0xFF];

/// A track chunk holding [events], closed by an end-of-track event.
List<int> _track(List<SmfEvent> events) {
  final body = <int>[
    for (final (delta, bytes) in events) ...[..._varInt(delta), ...bytes],
    0, 0xFF, 0x2F, 0,
  ];
  return [...'MTrk'.codeUnits, ..._be(body.length, 4), ...body];
}

/// A whole file of [tracks] at [division] ticks per quarter note.
Uint8List smfFile(List<List<SmfEvent>> tracks, {int format = 1, int division = 96}) =>
    Uint8List.fromList([
      ...'MThd'.codeUnits, ..._be(6, 4), ..._be(format, 2),
      ..._be(tracks.length, 2), ..._be(division, 2),
      for (final t in tracks) ..._track(t),
    ]);

/// A tempo meta event, [bpm] quarter notes a minute.
List<int> smfTempo(int bpm) => [0xFF, 0x51, 3, ..._be(60000000 ~/ bpm, 3)];

/// A time signature meta event, [num]/[den].
List<int> smfMeter(int num, int den) =>
    [0xFF, 0x58, 4, num, den == 8 ? 3 : 2, 24, 8];

/// A track name meta event.
List<int> smfName(String name) => [0xFF, 0x03, name.length, ...name.codeUnits];

/// Quarter notes of [pitches], one after the other on [channel], each
/// lasting [length] ticks, at 96 ticks a quarter.
List<SmfEvent> smfQuarters(List<int> pitches, {int channel = 0, int length = 96}) => [
      for (final p in pitches) ...[
        (0, [0x90 | channel, p, 100]),
        (length, [0x80 | channel, p, 0]),
      ],
    ];

/// A bar of four quarter notes on [pitch].
List<int> smfBar(int pitch) => [pitch, pitch, pitch, pitch];

