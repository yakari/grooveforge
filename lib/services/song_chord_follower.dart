import '../models/chord_detector.dart';
import '../models/chord_symbol.dart';
import 'audio_engine.dart';
import 'song_structure.dart';
import 'transport_engine.dart';

/// Keeps [AudioEngine.songChord] on the chord the song's chord grid gives
/// at the transport position, so Jam Mode slots whose master is the song
/// change scale with the written chords, as if someone played them.
///
/// It checks on every beat (a chart never changes chord between beats),
/// when the transport starts or stops, and when the song is edited. The
/// engine is only told when the chord actually changes.
class SongChordFollower {
  final TransportEngine _transport;
  final SongStructure _song;
  final AudioEngine _engine;

  /// Text of the chord last published, to skip repeats.
  String? _lastText;

  /// Starts following [_song] along [_transport] into [_engine].
  SongChordFollower(this._transport, this._song, this._engine) {
    _transport.beatCount.addListener(_update);
    _transport.addListener(_update);
    _song.addListener(_update);
  }

  /// Publishes the chord at the transport position, or null when stopped.
  void _update() {
    // A hair past the beat, so a chord written on this beat is the one read
    // even when the clock lands a fraction early.
    final chord = _transport.isPlaying
        ? _song.chordAt(_transport.positionInBeats + 0.01)
        : null;
    final text = chord?.text;
    if (text == _lastText) return;
    _lastText = text;
    _engine.songChord.value = chord == null ? null : chordMatchOf(chord);
  }

  /// Stops listening.
  void dispose() {
    _transport.beatCount.removeListener(_update);
    _transport.removeListener(_update);
    _song.removeListener(_update);
  }
}

/// The natural major scale, as intervals above the root.
const _kIonian = {0, 2, 4, 5, 7, 9, 11};

/// The natural minor scale, as intervals above the root.
const _kAeolian = {0, 2, 3, 5, 7, 8, 10};

/// [chord], written on a chart, as the [ChordMatch] the chord detector
/// would give if it were played: same root, same quality, and the scale it
/// implies, which is what Jam Mode snaps to.
///
/// The chord is voiced (root in the middle of the keyboard, a slash bass
/// below it) and handed to [ChordDetector], so a written chord and a played
/// one give exactly the same scale. Chords the detector does not name (a
/// power chord has only two notes) get the major or minor scale of their
/// triad.
ChordMatch chordMatchOf(ChordSymbol chord) {
  final root = chord.rootPitchClass;
  final notes = <int>{for (final i in chord.intervals) 48 + root + i};
  final bass = chord.bassPitchClass;
  if (bass != null && bass != root) notes.add(36 + bass);
  final detected = ChordDetector.identifyChord(notes);
  if (detected != null) return detected;

  final minor = chord.triad == ChordTriad.minor ||
      chord.triad == ChordTriad.diminished;
  final scale = minor ? _kAeolian : _kIonian;
  return ChordMatch(
    chord.text,
    {for (final i in scale) (root + i) % 12},
    root,
    minor,
    suffix: minor ? 'm' : '',
    chordPitchClasses: {for (final i in chord.intervals) (root + i) % 12},
  );
}
