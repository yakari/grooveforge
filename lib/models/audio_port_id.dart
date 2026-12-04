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
///   - **Audio** (red/white) — PCM audio signals.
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
  /// Left-channel audio input (effects / VST3 only).
  audioInL,

  /// Right-channel audio input (effects / VST3 only).
  audioInR,

  /// Left-channel audio output.
  audioOutL,

  /// Right-channel audio output.
  audioOutR,
}

/// Extensions providing display, colour, and compatibility metadata for
/// [AudioPortId] values.
extension AudioPortIdX on AudioPortId {
  // ── Colour ─────────────────────────────────────────────────────────────

  /// Visual colour used for cable rendering and jack indicators.
  Color get color {
    switch (this) {
      case AudioPortId.midiIn:
      case AudioPortId.midiOut:
        return const Color(0xFFFFD700); // yellow
      case AudioPortId.audioInL:
      case AudioPortId.audioOutL:
        return const Color(0xFFFF4444); // red  (left channel)
      case AudioPortId.audioInR:
      case AudioPortId.audioOutR:
        return const Color(0xFFF0F0F0); // white (right channel)
    }
  }

  // ── Direction ──────────────────────────────────────────────────────────

  /// True for output ports (the "cable source" side).
  bool get isOutput {
    switch (this) {
      case AudioPortId.midiOut:
      case AudioPortId.audioOutL:
      case AudioPortId.audioOutR:
        return true;
      default:
        return false;
    }
  }

  /// True for input ports (the "cable destination" side).
  bool get isInput => !isOutput;

  /// True for the two MIDI jacks.
  bool get isMidi => this == AudioPortId.midiIn || this == AudioPortId.midiOut;

  // ── Compatibility ──────────────────────────────────────────────────────

  /// Returns true if this output port can connect to [other] input port.
  ///
  /// Connection rules:
  ///   - midiOut    → midiIn
  ///   - audioOutL  → audioInL
  ///   - audioOutR  → audioInR
  bool compatibleWith(AudioPortId other) {
    switch (this) {
      case AudioPortId.midiOut:
        return other == AudioPortId.midiIn;
      case AudioPortId.audioOutL:
        return other == AudioPortId.audioInL;
      case AudioPortId.audioOutR:
        return other == AudioPortId.audioInR;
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
      case AudioPortId.audioInL:
        return l10n.portAudioInL;
      case AudioPortId.audioInR:
        return l10n.portAudioInR;
      case AudioPortId.audioOutL:
        return l10n.portAudioOutL;
      case AudioPortId.audioOutR:
        return l10n.portAudioOutR;
    }
  }

  /// A short label for a folded back panel, where the side of the panel
  /// already says whether a jack is an input or an output: "L" rather than
  /// "AUDIO OUT L".
  String localizedShortLabel(AppLocalizations l10n) {
    switch (this) {
      case AudioPortId.midiIn:
      case AudioPortId.midiOut:
        return l10n.portShortMidi;
      case AudioPortId.audioInL:
      case AudioPortId.audioOutL:
        return l10n.portShortLeft;
      case AudioPortId.audioInR:
      case AudioPortId.audioOutR:
        return l10n.portShortRight;
    }
  }
}
