import 'package:flutter/foundation.dart';

import '../models/drum_song_form.dart';
import 'transport_engine.dart';

/// Where the transport is in the song: one block of the [SongStructure]'s
/// form, with its timing in transport beats.
@immutable
class SongSpot {
  /// Index of the block in the form.
  final int block;

  /// Which part of the song the block is (verse, chorus…).
  final DrumBlockKind kind;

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
/// verses, choruses, bridge, break, ending, and how long each lasts.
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
  SongStructure(this._transport);

  /// The song form.
  DrumSongForm get form => _form;

  /// Whether the project follows a song form.
  bool get isActive => _form.isActive;

  /// Replaces the song form.
  void setForm(DrumSongForm form) {
    _form = form;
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
    final rel = bar - countInBars;
    final total = formBars;
    if (rel < 0 || total <= 0) return null;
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

  /// The next block to start at or after transport beat [beat] — of [kind]
  /// when given — or null when none is left before the ending.
  ///
  /// A block starting within [tolerance] beats before [beat] still counts:
  /// pressing a little late on its downbeat records it.
  SongSpot? nextBlockStart(
    double beat, {
    DrumBlockKind? kind,
    double tolerance = 0.1,
  }) {
    if (!isActive) return null;
    final barBeats = this.barBeats;
    final from = ((beat - tolerance - songStartBeat) / barBeats).ceil();
    // Two passes cover every block of a looping form; an ending form has
    // fewer bars than that before it stops.
    final last = countInBars + 2 * formBars;
    for (var bar = from < 0 ? 0 : from; bar <= last; bar++) {
      final spot = _spotOfBar(bar, barBeats);
      if (spot == null) {
        if (_form.hasEnding && bar >= countInBars + formBars) return null;
        continue; // count-in
      }
      if (spot.bar != 0) continue;
      if (kind == null || spot.kind == kind) return spot;
    }
    return null;
  }

  /// The kinds of block the form uses, in their order of first appearance.
  List<DrumBlockKind> get kinds {
    final seen = <DrumBlockKind>[];
    for (final b in _form.blocks) {
      if (!seen.contains(b.kind)) seen.add(b.kind);
    }
    return seen;
  }

  /// Serialises the song to a JSON-compatible map.
  Map<String, dynamic> toJson() => {'form': _form.toJson()};

  /// Restores a song saved by [toJson]; an empty map means no form.
  void loadFromJson(Map<String, dynamic> json) {
    final formJson = json['form'] as Map<String, dynamic>?;
    _form = formJson == null
        ? const DrumSongForm()
        : DrumSongForm.fromJson(formJson);
    notifyListeners();
  }
}
