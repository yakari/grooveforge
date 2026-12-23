/// Reads Standard MIDI Files (`.mid`, SMF formats 0 and 1) into plain
/// lists of timed events.
///
/// Written here rather than taken from a package: the format is small and
/// stable (a header chunk, then track chunks of delta-timed events), and
/// the importer only needs channel events plus three meta events (tempo,
/// time signature, track name). Keeping it in-house adds no dependency to
/// the F-Droid build.
library;

import 'dart:typed_data';

/// One channel event of a MIDI file: a note, a controller, a pitch bend…
/// placed at an absolute time in ticks from the start of the song.
class MidiFileEvent {
  /// Time from the start of the song, in ticks (see [MidiFile.division]).
  final int tick;

  /// The status byte: the kind of message in the high nibble (0x90 note-on,
  /// 0x80 note-off, 0xB0 controller, 0xC0 program change, 0xE0 pitch
  /// bend…) and the channel (0-15) in the low one.
  final int status;

  /// First data byte (the note or the controller number).
  final int data1;

  /// Second data byte (the velocity or the controller value); 0 for the
  /// one-byte messages (program change, channel pressure).
  final int data2;

  /// Creates an event.
  const MidiFileEvent(this.tick, this.status, this.data1, this.data2);

  /// The channel of the event, 0-15 (channel 10 of a score is 9 here).
  int get channel => status & 0x0F;

  /// The kind of message, the status without its channel (0x80-0xE0).
  int get type => status & 0xF0;

  /// Whether this starts a note: a note-on with a velocity above 0 (a
  /// note-on at velocity 0 is the usual shorthand for a note-off).
  bool get isNoteOn => type == 0x90 && data2 > 0;

  /// Whether this ends a note: a note-off, or a note-on at velocity 0.
  bool get isNoteOff => type == 0x80 || (type == 0x90 && data2 == 0);
}

/// One track chunk of a MIDI file: its name, when it has one, and its
/// channel events. A format 1 file has one track per instrument (and a
/// first one for the tempo); a format 0 file puts everything in one track,
/// told apart only by channel.
class MidiFileTrack {
  /// The track's name (meta event 0x03), or null.
  final String? name;

  /// The channel events, in time order.
  final List<MidiFileEvent> events;

  /// Creates a track.
  const MidiFileTrack({this.name, required this.events});
}

/// A tempo change: from [tick] on, a quarter note lasts
/// [microsPerQuarter] microseconds.
class MidiTempo {
  /// Where the tempo starts, in ticks.
  final int tick;

  /// Length of a quarter note, in microseconds (500000 = 120 BPM).
  final int microsPerQuarter;

  /// Creates a tempo change.
  const MidiTempo(this.tick, this.microsPerQuarter);

  /// The tempo in quarter notes per minute.
  double get quarterBpm => 60000000 / microsPerQuarter;
}

/// A change of time signature: from [tick] on, a bar holds [numerator]
/// beats of a 1/[denominator] note (6/8: six eighth notes).
class MidiMeter {
  /// Where the signature starts, in ticks.
  final int tick;

  /// Beats in a bar.
  final int numerator;

  /// The note value of a beat: 4 for a quarter, 8 for an eighth.
  final int denominator;

  /// Creates a time signature change.
  const MidiMeter(this.tick, this.numerator, this.denominator);
}

/// A whole MIDI file, as [readMidiFile] reads it.
class MidiFile {
  /// The SMF format: 0 (one track) or 1 (several tracks played together).
  final int format;

  /// Ticks in a quarter note: the file's unit of time.
  final int division;

  /// The track chunks, in file order.
  final List<MidiFileTrack> tracks;

  /// Every tempo change of every track, in time order. Empty means the
  /// default of 120 BPM.
  final List<MidiTempo> tempos;

  /// Every time signature change, in time order. Empty means 4/4.
  final List<MidiMeter> meters;

  /// Creates a file.
  const MidiFile({
    required this.format,
    required this.division,
    required this.tracks,
    required this.tempos,
    required this.meters,
  });
}

/// Why a MIDI file could not be read. [reason] is a short English text for
/// the logs; the import screen shows its own translated message.
class MidiFileException implements Exception {
  /// What went wrong.
  final String reason;

  /// Creates the error.
  const MidiFileException(this.reason);

  @override
  String toString() => 'MidiFileException: $reason';
}

/// Reads the Standard MIDI File in [bytes]. Throws [MidiFileException] when
/// the bytes are not one, use SMPTE time (frames per second instead of
/// ticks per quarter, used for film work, not songs) or are format 2
/// (independent patterns, which have no single timeline).
MidiFile readMidiFile(Uint8List bytes) {
  final reader = _ByteReader(bytes);
  final header = _readHeader(reader);
  final tempos = <MidiTempo>[];
  final meters = <MidiMeter>[];
  final tracks = <MidiFileTrack>[];
  for (var i = 0; i < header.trackCount && !reader.atEnd; i++) {
    final track = _readTrackChunk(reader, tempos, meters);
    if (track != null) tracks.add(track);
  }
  // Tempo and meter events may sit in any track: sort them on one line.
  tempos.sort((a, b) => a.tick.compareTo(b.tick));
  meters.sort((a, b) => a.tick.compareTo(b.tick));
  return MidiFile(
    format: header.format,
    division: header.division,
    tracks: tracks,
    tempos: tempos,
    meters: meters,
  );
}

/// The header chunk's three values.
typedef _Header = ({int format, int trackCount, int division});

/// Reads and checks the "MThd" header chunk.
_Header _readHeader(_ByteReader reader) {
  if (reader.remaining < 14 || reader.readTag() != 'MThd') {
    throw const MidiFileException('not a MIDI file');
  }
  final length = reader.readUint32();
  final format = reader.readUint16();
  final trackCount = reader.readUint16();
  final division = reader.readUint16();
  // A header longer than 6 bytes is allowed by the spec: skip the rest.
  reader.skip(length - 6);
  if (format > 1) throw const MidiFileException('format 2 is not supported');
  // Top bit set: SMPTE frames, not ticks per quarter note.
  if (division & 0x8000 != 0 || division == 0) {
    throw const MidiFileException('SMPTE timing is not supported');
  }
  return (format: format, trackCount: trackCount, division: division);
}

/// Reads one chunk. A track chunk ("MTrk") is parsed; any other chunk is
/// skipped, as the spec asks, and gives null.
MidiFileTrack? _readTrackChunk(
  _ByteReader reader,
  List<MidiTempo> tempos,
  List<MidiMeter> meters,
) {
  if (reader.remaining < 8) {
    reader.skip(reader.remaining);
    return null;
  }
  final tag = reader.readTag();
  final length = reader.readUint32();
  // A chunk cut short at the end of a damaged file: read what is there.
  final end = (reader.position + length).clamp(0, reader.length);
  if (tag != 'MTrk') {
    reader.position = end;
    return null;
  }
  final parser = _TrackParser(reader, end, tempos, meters);
  parser.run();
  reader.position = end;
  return MidiFileTrack(name: parser.name, events: parser.events);
}

/// Walks the events of one track chunk, keeping the running time and the
/// running status (a status byte left out repeats the previous one).
class _TrackParser {
  /// The file being read.
  final _ByteReader reader;

  /// Where the chunk ends.
  final int end;

  /// Collects the tempo changes.
  final List<MidiTempo> tempos;

  /// Collects the time signature changes.
  final List<MidiMeter> meters;

  /// The channel events read so far.
  final List<MidiFileEvent> events = [];

  /// The track's name, once read.
  String? name;

  /// Absolute time of the event being read, in ticks.
  int _tick = 0;

  /// The last channel status byte, for running status.
  int _running = 0;

  _TrackParser(this.reader, this.end, this.tempos, this.meters);

  /// Reads every event until the chunk's end or its end-of-track event.
  void run() {
    while (reader.position < end) {
      _tick += reader.readVarInt();
      if (reader.position >= end) return;
      if (!_readEvent()) return;
    }
  }

  /// Reads one event after its delta time. False at the end of the track.
  bool _readEvent() {
    final first = reader.peekByte();
    if (first == 0xFF) {
      reader.readByte();
      return _readMeta();
    }
    if (first == 0xF0 || first == 0xF7) {
      // System exclusive: a length, then data the importer does not use.
      reader.readByte();
      reader.skip(reader.readVarInt());
      return true;
    }
    _readChannelEvent();
    return true;
  }

  /// Reads a meta event (after its 0xFF). False on end of track.
  bool _readMeta() {
    final type = reader.readByte();
    final length = reader.readVarInt();
    final start = reader.position;
    switch (type) {
      case 0x2F: // end of track
        return false;
      case 0x03: // sequence or track name
        name ??= _text(reader.readBytes(length));
      case 0x51 when length >= 3: // tempo: microseconds per quarter note
        tempos.add(MidiTempo(_tick, reader.readUint24()));
      case 0x58 when length >= 2: // time signature: numerator, log2(denominator)
        final numerator = reader.readByte();
        final power = reader.readByte();
        if (numerator > 0 && power <= 6) {
          meters.add(MidiMeter(_tick, numerator, 1 << power));
        }
    }
    reader.position = start + length;
    return true;
  }

  /// Reads a channel event, its status written out or carried over.
  void _readChannelEvent() {
    var status = reader.peekByte();
    if (status & 0x80 != 0) {
      reader.readByte();
      _running = status;
    } else {
      // Running status: this byte is already the first data byte.
      status = _running;
      if (status == 0) {
        // Data with no status ever seen: a damaged file. Skip the byte.
        reader.readByte();
        return;
      }
    }
    final type = status & 0xF0;
    final data1 = reader.readByte() & 0x7F;
    // Program change and channel pressure carry a single data byte.
    final oneByte = type == 0xC0 || type == 0xD0;
    final data2 = oneByte ? 0 : reader.readByte() & 0x7F;
    events.add(MidiFileEvent(_tick, status, data1, data2));
  }

  /// A track name's text. Files often hold Latin-1, not UTF-8: each byte
  /// is read as its own character, so no name is ever refused.
  static String _text(List<int> bytes) =>
      String.fromCharCodes(bytes.where((b) => b >= 0x20)).trim();
}

/// Reads big-endian numbers and MIDI variable-length numbers from bytes,
/// giving zeros past the end instead of throwing, so a damaged file reads
/// as far as it goes.
class _ByteReader {
  /// The whole file.
  final Uint8List bytes;

  /// The next byte to read.
  int position = 0;

  _ByteReader(this.bytes);

  /// Size of the file.
  int get length => bytes.length;

  /// Bytes left after [position].
  int get remaining => (length - position).clamp(0, length);

  /// Whether every byte was read.
  bool get atEnd => position >= length;

  /// The next byte, not consumed.
  int peekByte() => position < length ? bytes[position] : 0;

  /// The next byte.
  int readByte() => position < length ? bytes[position++] : (position++ & 0);

  /// The next [count] bytes.
  List<int> readBytes(int count) => [for (var i = 0; i < count; i++) readByte()];

  /// A four-letter chunk tag ("MThd", "MTrk").
  String readTag() => String.fromCharCodes(readBytes(4));

  /// A 16-bit big-endian number.
  int readUint16() => (readByte() << 8) | readByte();

  /// A 24-bit big-endian number.
  int readUint24() => (readByte() << 16) | (readByte() << 8) | readByte();

  /// A 32-bit big-endian number.
  int readUint32() => (readUint16() << 16) | readUint16();

  /// A variable-length number: seven bits per byte, the top bit set on
  /// every byte but the last. Four bytes at most, as the spec allows.
  int readVarInt() {
    var value = 0;
    for (var i = 0; i < 4; i++) {
      final byte = readByte();
      value = (value << 7) | (byte & 0x7F);
      if (byte & 0x80 == 0) break;
    }
    return value;
  }

  /// Moves [count] bytes on.
  void skip(int count) => position += count < 0 ? 0 : count;
}
