// The tracker's effects: the small set of ProTracker commands the
// sequencer's tracker view writes next to the notes (spec section 5.3).
//
// A tracker plays its song line after line. Each line is cut into *ticks*
// (six by default, the "speed" of a MOD file), and an effect acts on those
// ticks: an arpeggio changes the note's pitch on every tick, a slide moves it
// a little on each one, a note cut silences it on a given tick. The
// sequencer keeps the effect where it was written (a beat and a length) and
// turns it into plain MIDI when the clip plays: see `renderTracker`.

/// Ticks in one tracker line: the "speed" of a ProTracker module, 6 unless
/// the module says otherwise. Every effect below is paced by it.
const int kTrackerTicksPerLine = 6;

/// The effect commands the tracker offers, with the code a tracker shows.
///
/// The extended commands (E9x, ECx, EDx) share the code E in a MOD file
/// and tell themselves apart by the parameter's first digit; here each is a
/// command of its own, so the list of effects can name them one by one.
enum TrackerCommand {
  /// 0xy: the note, then x semitones above, then y above, one per tick:
  /// a chord played so fast it sounds like one rich note.
  arpeggio(0x0, null),

  /// 1xx: the pitch slides up by xx sixteenths of a semitone per tick.
  slideUp(0x1, null),

  /// 2xx: the pitch slides down by xx sixteenths of a semitone per tick.
  slideDown(0x2, null),

  /// 3xx: the note on this line is not struck: the note already sounding
  /// glides to it, xx sixteenths of a semitone per tick (00: as fast as
  /// the last glide).
  glide(0x3, null),

  /// 4xy: vibrato, the pitch wavering at speed x with depth y (00: as the
  /// last vibrato).
  vibrato(0x4, null),

  /// Axy: the volume rises by x (or falls by y) on each tick, on a scale
  /// of 0-64.
  volumeSlide(0xA, null),

  /// Cxx: sets the volume to xx, 0-64 (hex 00-40).
  setVolume(0xC, null),

  /// E9x: strikes the note again every x ticks.
  retrigger(0xE, 0x9),

  /// ECx: cuts the note x ticks into the line.
  noteCut(0xE, 0xC),

  /// EDx: holds the note back x ticks before striking it.
  noteDelay(0xE, 0xD);

  /// The command's digit in a MOD file.
  final int code;

  /// The parameter's first digit for an extended (E) command, null for the
  /// others.
  final int? sub;

  const TrackerCommand(this.code, this.sub);

  /// Whether the parameter is one value of 0-15 rather than two digits or
  /// one byte: the extended commands keep their first digit for [sub].
  bool get singleDigit => sub != null;

  /// The largest parameter the command takes: 15 for an extended command,
  /// 64 for a volume, 255 otherwise.
  int get maxValue => switch (this) {
        TrackerCommand.retrigger ||
        TrackerCommand.noteCut ||
        TrackerCommand.noteDelay =>
          15,
        TrackerCommand.setVolume => 64,
        _ => 255,
      };

  /// Whether the parameter reads as two digits x and y, each with its own
  /// meaning (arpeggio, vibrato, volume slide) rather than one number.
  bool get twoDigits =>
      this == TrackerCommand.arpeggio ||
      this == TrackerCommand.vibrato ||
      this == TrackerCommand.volumeSlide;

  /// The command a MOD [code] and parameter [param] stand for, or null for
  /// one the tracker does not play (an empty 000 included).
  static TrackerCommand? of(int code, int param) {
    if (code == 0x0 && param == 0) return null; // 000: no effect at all
    for (final c in values) {
      if (c.code != code) continue;
      if (c.sub == null || c.sub == param >> 4) return c;
    }
    return null;
  }
}

/// One effect written on a tracker line: what it does ([code] and
/// [param], as a MOD file has them), where it starts and how long its line
/// lasts.
///
/// The length is kept with the effect rather than taken from the view, so
/// that showing the clip with more or fewer lines per beat never changes
/// what it plays.
class TrackerEffect {
  /// Where the effect's line starts, in beats from the start of the clip.
  final double beat;

  /// How long the line lasts, in beats (a quarter beat at four lines per
  /// beat). The effect's ticks share it ([kTrackerTicksPerLine]).
  final double length;

  /// The effect's command digit, 0-15 (0x0 arpeggio … 0xE extended).
  final int code;

  /// The effect's parameter, 0-255. For an extended command its first
  /// digit names the command (9 retrigger, C cut, D delay).
  final int param;

  /// Creates an effect from its MOD [code] and [param].
  const TrackerEffect({
    required this.beat,
    required this.length,
    required this.code,
    required this.param,
  });

  /// Creates the effect [command] with the value [value] (for a two-digit
  /// effect, `x * 16 + y`).
  factory TrackerEffect.of(
    TrackerCommand command,
    int value, {
    required double beat,
    required double length,
  }) {
    final v = value.clamp(0, command.maxValue);
    final sub = command.sub;
    return TrackerEffect(
      beat: beat,
      length: length,
      code: command.code,
      param: sub == null ? v : (sub << 4) | (v & 0xF),
    );
  }

  /// The command this effect plays, or null for one the tracker does not
  /// know (kept and written back untouched).
  TrackerCommand? get command => TrackerCommand.of(code, param);

  /// The parameter's value as [command] reads it: the low digit for an
  /// extended command, the whole byte otherwise.
  int get value => command?.singleDigit == true ? param & 0xF : param;

  /// The parameter's first digit.
  int get x => param >> 4;

  /// The parameter's second digit.
  int get y => param & 0xF;

  /// The length of one tick of the effect's line, in beats.
  double get tick => length / kTrackerTicksPerLine;

  /// Where the effect's line ends, in beats.
  double get end => beat + length;

  /// The effect in the project file.
  Map<String, dynamic> toJson() => {
        'beat': beat,
        'length': length,
        'code': code,
        'param': param,
      };

  /// Reads an effect written by [toJson].
  factory TrackerEffect.fromJson(Map<String, dynamic> json) => TrackerEffect(
        beat: (json['beat'] as num).toDouble(),
        length: (json['length'] as num).toDouble(),
        code: (json['code'] as int) & 0xF,
        param: (json['param'] as int) & 0xFF,
      );
}
