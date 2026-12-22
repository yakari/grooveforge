import 'package:flutter/foundation.dart';

import '../models/chord_bar.dart';
import '../models/chord_symbol.dart';
import '../models/drum_song_form.dart';
import '../models/song_part.dart';
import 'transport_engine.dart';

/// Where the transport is in the song: one block of the [SongStructure]'s
/// form, with its timing in transport beats.
@immutable
class SongSpot {
  /// Index of the block in the form.
  final int block;

  /// Which kind of block it is (verse, chorus…): what the drums play.
  final DrumBlockKind kind;

  /// Which part of the song the block belongs to: its kind and its part's
  /// name, what the looper and the chord grid follow.
  final SongPart part;

  /// Bar within the block, from 0.
  final int bar;

  /// Length of the block, in bars.
  final int bars;

  /// Transport beat at which the block starts.
  final double startBeat;

  /// Length of one bar, in transport beats.
  final double barBeats;

  /// Constructs a [SongSpot].
  const SongSpot({
    required this.block,
    required this.kind,
    required this.part,
    required this.bar,
    required this.bars,
    required this.startBeat,
    required this.barBeats,
  });

  /// Length of the block, in transport beats.
  double get lengthBeats => bars * barBeats;

  /// Transport beat at which the block ends (the next one starts).
  double get endBeat => startBeat + lengthBeats;

  @override
  bool operator ==(Object other) =>
      other is SongSpot &&
      other.block == block &&
      other.bar == bar &&
      other.startBeat == startBeat;

  @override
  int get hashCode => Object.hash(block, bar, startBeat);
}

/// The shape of the song, shared by every module of the project: intro,
/// verses, choruses, bridge, break, ending, how long each lasts, and the
/// chords of each section.
///
/// The drum generators play their grooves along it, and the MIDI Looper
/// plays the loop of each section when that section comes. There is one
/// per project, saved with it; it is edited from the drum generator's
/// song-form card.
///
/// It also answers "where are we in the song?" for any transport beat.
/// The song starts when the transport starts (beat 1.0), after the drum
/// count-in, whose length — like the ending's — comes from the drum style
/// ([timing]).
class SongStructure extends ChangeNotifier {
  /// The transport clock, for the time signature.
  final TransportEngine _transport;

  /// The song form. Inactive (see [DrumSongForm.isActive]) means the
  /// project has no structure: drums play in phrases, loops play freely.
  DrumSongForm _form = const DrumSongForm();

  /// The chord grid of each part: every chorus plays the chorus grid, and
  /// a verse named "Verse B" plays its own. A grid shorter than its block
  /// repeats; a longer one is cut.
  final Map<SongPart, List<ChordBar>> _chords = {};

  /// Called when a part is renamed ([renamePart]), with its old and new
  /// part, so the modules that keep something per part follow it.
  final List<void Function(SongPart from, SongPart to)> _renameListeners = [];

  /// Count-in and ending lengths, in bars, set by the drum generators
  /// (their style decides them). Without drums: no count-in, and an ending
  /// of [fallbackEndingBars].
  ({int countInBars, int endingBars}) Function()? timing;

  /// Called after the form changes, to autosave the project.
  VoidCallback? onDataChanged;

  /// Length of the ending block when no drum style sets it.
  static const int fallbackEndingBars = 2;

  /// Transport beat at which the song starts: the transport always starts
  /// on beat 1.0.
  static const double songStartBeat = 1.0;

  /// Creates the song structure of a project, following [_transport].
  SongStructure(this._transport) {
    _transport.addListener(_onTransportChanged);
  }

  /// Index of the block the song starts at on the next Play (0: the
  /// beginning). Not saved: it lasts until the transport stops.
  int _startBlock = 0;

  /// How many bars into the form the song is, compared with a song played
  /// from its first block: [_offsetBefore] for the song bars before
  /// [_jumpBar], [_offsetAfter] from it on. Starting at a block sets both;
  /// a jump during playback (see [jumpToBlock]) moves the song from a bar
  /// on, and the bars already played keep the old offset.
  int _offsetBefore = 0;
  int _offsetAfter = 0;
  int _jumpBar = 0;

  /// The block a jump during playback goes to (see [pendingJumpBlock]).
  int _jumpTarget = 0;

  /// The block a jump goes to while it waits for the next bar, or null
  /// when no jump is waiting.
  int? get pendingJumpBlock {
    if (!_transport.isPlaying || _jumpBar == 0) return null;
    final bar = ((_transport.positionInBeats - songStartBeat) / barBeats + 1e-9)
        .floor();
    return bar < _jumpBar ? _jumpTarget : null;
  }

  /// Counts the jumps made during playback, so a module can tell that the
  /// song moved under it (a looper recording a block gives that take up).
  int get jumpCount => _jumpCount;
  int _jumpCount = 0;

  /// Index of the block the song starts at, after the count-in.
  int get startBlock => _startBlock;

  /// Bars of the blocks before block [block] of the form.
  int barsBefore(int block) {
    var bars = 0;
    for (var i = 0; i < block && i < _form.blocks.length; i++) {
      bars += blockBars(_form.blocks[i]);
    }
    return bars;
  }

  /// How many bars into the form song bar [bar] (count-in included) is
  /// moved by a start at a block or a jump. Drum generators add it to
  /// their own bar count.
  int formOffsetAt(int bar) => bar >= _jumpBar ? _offsetAfter : _offsetBefore;

  /// Where song bar [bar] (count-in included) falls in the form, in bars
  /// from the form's first bar; negative during the count-in.
  int _formBarOf(int bar) => bar - countInBars + formOffsetAt(bar);

  /// Bars into the form at which the next Play starts the song.
  int get startBars => barsBefore(_startBlock);

  /// Makes the next Play start the song at block [block] (after the usual
  /// count-in), so a section deep in the form can be reached at once. Only
  /// while the transport is stopped; it goes back to the beginning when the
  /// transport stops again. Every module reading the form (drums, bass,
  /// chords, the loopers) follows it.
  void startAtBlock(int block) {
    if (_transport.isPlaying) return;
    final clamped =
        block.clamp(0, _form.blocks.isEmpty ? 0 : _form.blocks.length - 1);
    if (clamped == _startBlock && _offsetAfter == startBars) return;
    _startBlock = clamped;
    _offsetBefore = _offsetAfter = barsBefore(clamped);
    _jumpBar = 0;
    notifyListeners();
  }

  /// Moves the song to block [block]: stopped, the next Play starts there
  /// ([startAtBlock]); playing, the song goes on at that block from the
  /// next bar, so the drums never cut a bar in half. During the count-in
  /// the song simply starts at that block.
  void jumpToBlock(int block) {
    if (block < 0 || block >= _form.blocks.length) return;
    if (!_transport.isPlaying) {
      startAtBlock(block);
      return;
    }
    final barBeats = this.barBeats;
    final bar =
        ((_transport.positionInBeats - songStartBeat) / barBeats + 1e-9).floor();
    final next = bar + 1;
    final target = barsBefore(block);
    if (next <= countInBars) {
      // The form has not started yet: it starts at that block.
      _offsetBefore = _offsetAfter = target;
      _jumpBar = 0;
    } else {
      _offsetBefore = formOffsetAt(bar);
      // Song bar [next] lands on the target block's first bar.
      _offsetAfter = target - (next - countInBars);
      _jumpBar = next;
      _jumpTarget = block;
    }
    _jumpCount++;
    notifyListeners();
  }

  /// Back to the beginning once the transport stops.
  void _onTransportChanged() {
    if (_transport.isPlaying) return;
    if (_startBlock == 0 && _offsetBefore == 0 && _offsetAfter == 0) return;
    _startBlock = 0;
    _offsetBefore = _offsetAfter = 0;
    _jumpBar = 0;
    notifyListeners();
  }

  @override
  void dispose() {
    _transport.removeListener(_onTransportChanged);
    super.dispose();
  }

  /// The song form.
  DrumSongForm get form => _form;

  /// Whether the project follows a song form.
  bool get isActive => _form.isActive;

  /// Replaces the song form.
  ///
  /// Every block gets a name of its own if it has none yet
  /// ([DrumSongForm.withIds]): the looper's detached clips are tied to it.
  void setForm(DrumSongForm form) {
    _form = form.withIds();
    if (_startBlock >= form.blocks.length) {
      _startBlock = 0;
      _offsetBefore = _offsetAfter = 0;
      _jumpBar = 0;
    }
    notifyListeners();
    onDataChanged?.call();
  }

  /// The chord grid of [part]; empty when none is written.
  List<ChordBar> chordsFor(SongPart part) =>
      List.unmodifiable(_chords[part] ?? const <ChordBar>[]);

  /// Replaces the chord grid of [part]; an empty list removes it.
  void setChords(SongPart part, List<ChordBar> bars) {
    if (bars.isEmpty) {
      _chords.remove(part);
    } else {
      _chords[part] = [for (final b in bars) b.copy()];
    }
    notifyListeners();
    onDataChanged?.call();
  }

  /// Calls [listener] each time a part is renamed ([renamePart]).
  void addPartRenameListener(
    void Function(SongPart from, SongPart to) listener,
  ) =>
      _renameListeners.add(listener);

  /// Stops calling [listener] on a rename.
  void removePartRenameListener(
    void Function(SongPart from, SongPart to) listener,
  ) =>
      _renameListeners.remove(listener);

  /// Renames the part [from] to [name] (null: back to its kind's own part)
  /// in every block of it, and moves its chords along; the looper moves its
  /// clips (see [addPartRenameListener]). Does nothing when the new name is
  /// another part's that the form already uses: two parts never merge
  /// behind the user's back.
  ///
  /// Returns whether the part was renamed.
  bool renamePart(SongPart from, String? name) {
    final to = from.renamed(name);
    if (to == from) return false;
    if (_form.parts.contains(to)) return false;
    final grid = _chords.remove(from);
    if (grid != null) _chords[to] = grid;
    for (final listener in List.of(_renameListeners)) {
      listener(from, to);
    }
    setForm(_form.withPartRenamed(from, name));
    return true;
  }

  /// Whether any section has a chord written.
  bool get hasChords =>
      _chords.values.any((grid) => grid.any((bar) => !bar.isEmpty));

  /// The chord sounding at transport beat [beat], or null during the
  /// count-in, after the ending, or where the section has no chord.
  ///
  /// An empty slot holds the chord before it, as on a written chart: the
  /// search walks back slot by slot, wrapping round the section's grid,
  /// since the grid repeats within its block. Text that is not a chord
  /// (a typo) is skipped the same way.
  ChordSymbol? chordAt(double beat) {
    final spot = spotAt(beat);
    if (spot == null) return null;
    final grid = _chords[spot.part];
    if (grid == null || grid.isEmpty) return null;
    final barIndex = spot.bar % grid.length;
    // Where in the bar the beat falls, from 0 to just under 1.
    final barStart = spot.startBeat + spot.bar * spot.barBeats;
    final inBar = ((beat - barStart) / spot.barBeats).clamp(0.0, 0.999999);
    return _chordAtOrBefore(grid, barIndex, inBar);
  }

  /// The last valid chord written at or before fraction [inBar] of bar
  /// [barIndex] of [grid], wrapping round the grid once.
  ChordSymbol? _chordAtOrBefore(
    List<ChordBar> grid,
    int barIndex,
    double inBar,
  ) {
    var bar = barIndex;
    var slot = (inBar * grid[bar].division).floor();
    for (var step = 0; step <= grid.length; step++) {
      final slots = grid[bar].slots;
      for (var i = slot.clamp(0, slots.length - 1); i >= 0; i--) {
        final text = slots[i];
        if (text == null || text.isEmpty) continue;
        final chord = ChordSymbol.parse(text);
        if (chord != null) return chord;
      }
      // Nothing written yet in this bar: carry on in the bar before.
      bar = (bar - 1 + grid.length) % grid.length;
      slot = grid[bar].division - 1;
    }
    return null;
  }

  /// Empties the song for a new project: no form, no chords.
  void reset() {
    _form = const DrumSongForm();
    _startBlock = 0;
    _offsetBefore = _offsetAfter = 0;
    _jumpBar = 0;
    _chords.clear();
    notifyListeners();
    onDataChanged?.call();
  }

  /// Bars before the song starts (the drum count-in).
  int get countInBars => timing?.call().countInBars ?? 0;

  /// Bars the ending block lasts.
  int get endingBars => timing?.call().endingBars ?? fallbackEndingBars;

  /// Length of one bar in transport beats, as the drums count it: the
  /// numerator, in quarter notes (4/4 → 4, 3/4 → 3, 6/8 → 3).
  double get barBeats =>
      _transport.timeSigNumerator * 4.0 / _transport.timeSigDenominator;

  /// Bars [block] lasts.
  int blockBars(DrumSongBlock block) =>
      block.kind == DrumBlockKind.ending ? endingBars : block.bars;

  /// Bars of one pass through the form.
  int get formBars => _form.blocks.fold(0, (sum, b) => sum + blockBars(b));

  /// The block playing at transport beat [beat], or null when the form is
  /// off, during the count-in, or after the ending.
  SongSpot? spotAt(double beat) {
    if (!isActive) return null;
    final barBeats = this.barBeats;
    final bar = ((beat - songStartBeat) / barBeats + 1e-9).floor();
    return _spotOfBar(bar, barBeats);
  }

  /// The block at song bar [bar] (count-in included), or null.
  SongSpot? _spotOfBar(int bar, double barBeats) {
    if (bar < countInBars) return null;
    // Bars into the form, counting a start further in or a jump.
    final rel = _formBarOf(bar);
    final total = formBars;
    if (rel < 0) return null;
    if (total <= 0) return null;
    if (_form.hasEnding && rel >= total) return null;
    // A form without an ending loops: find the bar within one pass.
    var pos = rel % total;
    for (var i = 0; i < _form.blocks.length; i++) {
      final block = _form.blocks[i];
      final length = blockBars(block);
      if (pos < length) {
        return SongSpot(
          block: i,
          kind: block.kind,
          part: block.part,
          bar: pos,
          bars: length,
          startBeat: songStartBeat + (bar - pos) * barBeats,
          barBeats: barBeats,
        );
      }
      pos -= length;
    }
    return null; // unreachable: pos < total
  }

  /// The next block to start at or after transport beat [beat] — of [part]
  /// or of [kind] when given — or null when none is left before the ending.
  ///
  /// A block starting within [tolerance] beats before [beat] still counts:
  /// pressing a little late on its downbeat records it.
  SongSpot? nextBlockStart(
    double beat, {
    DrumBlockKind? kind,
    SongPart? part,
    double tolerance = 0.1,
  }) {
    if (!isActive) return null;
    final barBeats = this.barBeats;
    final from = ((beat - tolerance - songStartBeat) / barBeats).ceil();
    // Two passes cover every block of a looping form; an ending form has
    // fewer bars than that before it stops.
    final first = from < 0 ? 0 : from;
    final last = first + countInBars + 2 * formBars;
    for (var bar = first; bar <= last; bar++) {
      final spot = _spotOfBar(bar, barBeats);
      if (spot == null) {
        if (_form.hasEnding && _formBarOf(bar) >= formBars) return null;
        continue; // count-in
      }
      if (spot.bar != 0) continue;
      if (kind != null && spot.kind != kind) continue;
      if (part == null || spot.part == part) return spot;
    }
    return null;
  }

  /// The parts the form uses, in their order of first appearance.
  List<SongPart> get parts => _form.parts;

  /// The kinds of block the form uses, in their order of first appearance.
  List<DrumBlockKind> get kinds {
    final seen = <DrumBlockKind>[];
    for (final b in _form.blocks) {
      if (!seen.contains(b.kind)) seen.add(b.kind);
    }
    return seen;
  }

  /// Serialises the song to a JSON-compatible map.
  Map<String, dynamic> toJson() => {
        'form': _form.toJson(),
        if (_chords.isNotEmpty)
          'chords': {
            for (final e in _chords.entries)
              e.key.key: [for (final b in e.value) b.toJson()],
          },
      };

  /// Restores a song saved by [toJson]; an empty map means no form.
  void loadFromJson(Map<String, dynamic> json) {
    final formJson = json['form'] as Map<String, dynamic>?;
    _form = formJson == null
        ? const DrumSongForm()
        : DrumSongForm.fromJson(formJson).withIds();
    _chords
      ..clear()
      ..addAll(_chordsFromJson(json['chords']));
    notifyListeners();
  }

  /// Reads the chord grids saved by [toJson], one per part
  /// ([SongPart.key]); unknown kinds are dropped.
  static Map<SongPart, List<ChordBar>> _chordsFromJson(Object? json) {
    if (json is! Map<String, dynamic>) return {};
    final grids = <SongPart, List<ChordBar>>{};
    for (final entry in json.entries) {
      final part = SongPart.fromKey(entry.key);
      final bars = entry.value;
      if (part == null || bars is! List) continue;
      grids[part] = [
        for (final b in bars) ChordBar.fromJson(b as Map<String, dynamic>),
      ];
    }
    return grids;
  }
}
