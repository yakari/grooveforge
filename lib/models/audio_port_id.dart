import 'package:flutter/material.dart';
import '../l10n/app_localizations.dart';

/// Identifies a typed port on a rack slot's back panel.
///
/// Ports come in two signal families:
///   - **MIDI** (yellow) — notes and controls, and also harmony: a keyboard's
///     MIDI OUT into Jam Mode or Xen gives them its chords, and their MIDI
///     OUT into a keyboard locks it to their scale (and, for Xen, retunes
///     it). What a MIDI cable does depends on the modules at its two ends;
///     see `connectPatchCable`.
///   - **Audio** (red) — stereo PCM audio, both channels on one cable.
///
/// Chord, scale and tuning used to have jacks of their own. They were folded
/// into MIDI so that a module has one pair of jacks for everything that is
/// not sound, and so a patch reads as "this keyboard drives that module".
enum AudioPortId {
  // ── MIDI family ──────────────────────────────────────────────────────────
  /// Receives MIDI events from hardware or another slot's MIDI OUT.
  midiIn,

  /// Sends MIDI events to another slot's MIDI IN.
  midiOut,

  // ── Audio family ─────────────────────────────────────────────────────────
  /// Stereo audio input (effects, loopers, VST3).
  audioIn,

  /// Stereo audio output.
  audioOut;

  /// Reads a port back from its [wireName], as stored in a project file.
  ///
  /// Also takes the enum's own name, so a file written by hand with
  /// "audioOut" opens too. Returns null for a name it does not know, such
  /// as the retired right-channel jacks ("audioOutR"): the caller skips
  /// that cable.
  static AudioPortId? fromWireName(String name) {
    for (final port in values) {
      if (port.wireName == name || port.name == name) return port;
    }
    return null;
  }
}

/// Extensions providing display, colour, and compatibility metadata for
/// [AudioPortId] values.
extension AudioPortIdX on AudioPortId {
  // ── Persistence ────────────────────────────────────────────────────────

  /// The port's name in a project file and in a cable's id.
  ///
  /// The audio jacks used to come in left and right pairs, but only the
  /// left cable ever carried sound, both channels of it; the right one did
  /// nothing. The pair became one stereo jack, which keeps the left jack's
  /// old name on disk, so a project saved now still opens in a version
  /// from before the change.
  String get wireName {
    switch (this) {
      case AudioPortId.midiIn:
        return 'midiIn';
      case AudioPortId.midiOut:
        return 'midiOut';
      case AudioPortId.audioIn:
        return 'audioInL';
      case AudioPortId.audioOut:
        return 'audioOutL';
    }
  }

  // ── Colour ─────────────────────────────────────────────────────────────

  /// Visual colour used for cable rendering and jack indicators.
  Color get color {
    switch (this) {
      case AudioPortId.midiIn:
      case AudioPortId.midiOut:
        return const Color(0xFFFFD700); // yellow
      case AudioPortId.audioIn:
      case AudioPortId.audioOut:
        return const Color(0xFFFF4444); // red
    }
  }

  // ── Direction ──────────────────────────────────────────────────────────

  /// True for output ports (the "cable source" side).
  bool get isOutput =>
      this == AudioPortId.midiOut || this == AudioPortId.audioOut;

  /// True for input ports (the "cable destination" side).
  bool get isInput => !isOutput;

  /// True for the two MIDI jacks.
  bool get isMidi => this == AudioPortId.midiIn || this == AudioPortId.midiOut;

  // ── Compatibility ──────────────────────────────────────────────────────

  /// Returns true if this output port can connect to [other] input port.
  ///
  /// Connection rules:
  ///   - midiOut  → midiIn
  ///   - audioOut → audioIn
  bool compatibleWith(AudioPortId other) {
    switch (this) {
      case AudioPortId.midiOut:
        return other == AudioPortId.midiIn;
      case AudioPortId.audioOut:
        return other == AudioPortId.audioIn;
      default:
        // Input ports cannot be a drag source — never compatible as "from".
        return false;
    }
  }

  // ── Localised label ────────────────────────────────────────────────────

  /// Short localised label displayed below the jack in the patch view.
  String localizedLabel(AppLocalizations l10n) {
    switch (this) {
      case AudioPortId.midiIn:
        return l10n.portMidiIn;
      case AudioPortId.midiOut:
        return l10n.portMidiOut;
      case AudioPortId.audioIn:
        return l10n.portAudioIn;
      case AudioPortId.audioOut:
        return l10n.portAudioOut;
    }
  }

  /// A short label for a folded back panel, where the side of the panel
  /// already says whether a jack is an input or an output: "AUDIO" rather
  /// than "AUDIO OUT".
  String localizedShortLabel(AppLocalizations l10n) =>
      isMidi ? l10n.portShortMidi : l10n.portShortAudio;
}
