import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show PointerHoverEvent;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';
import 'package:provider/provider.dart';
import 'package:sensors_plus/sensors_plus.dart';

import '../../l10n/app_localizations.dart';
import '../../models/audio_port_id.dart';
import '../../models/gfpa_plugin_instance.dart';
import '../../models/plugin_instance.dart';
import '../../plugins/gf_stylophone_plugin.dart';
import '../../services/audio_engine.dart';
import '../../services/audio_graph.dart';
import '../../services/audio_input_ffi.dart';
import '../../services/rack_state.dart';
import '../../services/transport_engine.dart';
import 'slot_cc_bindings.dart';
import 'stiletto_strip.dart';

/// Rack-slot body for the Stiletto, a pocket stylus synth (plugin id
/// `com.grooveforge.stylophone`, kept so older projects still open).
///
/// The keyboard ([StilettoStrip]) is the instrument: on a phone it stays
/// above the tabs. Below it, on the cards every module shares:
///
/// * **Sound**: the waveform with a sentence each, the duty cycle (square
///   only), the vibrato depth, and muting the built-in sound.
/// * **8-bit effects** (fine tuning): noise, sub-oscillator and its octave,
///   resolution, and the console-style arpeggio with its chord and rate.
/// * **MIDI controller** (fine tuning): the module's CCs.
///
/// Monophony is enforced here: when the finger slides to the next key the
/// new note replaces the old one; the native oscillator keeps its phase, so
/// the glide is click-free. Every note goes through the MIDI FX this slot
/// feeds, and out of the MIDI OUT jack to the instruments wired there.
///
/// Every setting lives in [GFpaPluginInstance.state] for project saves and
/// is mirrored into the registry's [GFStyloPhonePlugin].
class GFpaStyloPhoneSlotUI extends StatefulWidget {
  const GFpaStyloPhoneSlotUI({super.key, required this.plugin});

  final GFpaPluginInstance plugin;

  /// Widget tests set this: they have neither the native library nor the
  /// sensors plugin, so the panel then only updates the slot's state,
  /// leaves the synth alone and keeps the metal's reflections still.
  @visibleForTesting
  static bool debugNoPlatform = false;

  @override
  State<GFpaStyloPhoneSlotUI> createState() => _GFpaStyloPhoneSlotUIState();
}

class _GFpaStyloPhoneSlotUIState extends State<GFpaStyloPhoneSlotUI>
    with SingleTickerProviderStateMixin {
  /// The sounding MIDI note (the one last pressed), or -1 when silent.
  int _activeNote = -1;

  /// The note each finger on the keyboard holds, by pointer id, in the
  /// order the fingers landed.
  final Map<int, int> _fingers = {};

  /// The notes this panel has sent a note-on for and not yet a note-off:
  /// what the oscillator and the MIDI OUT jack are playing.
  final Set<int> _sounding = {};

  /// The finger that landed first: it alone drives the swipe vibrato and
  /// the stylus, so a second finger does not jerk them around.
  int? _leadFinger;

  /// Where each finger last was, so a finger still down can take over the
  /// stylus when the first one lifts.
  final Map<int, Offset> _fingerAt = {};

  /// Where the stylus touches the keyboard while a finger plays.
  Offset? _penPosition;

  /// Vertical finger travel, in logical pixels, that reaches full vibrato
  /// depth. Same scale as the keyboard's vertical vibrato gesture, so both
  /// instruments respond alike under the finger.
  static const double _swipeForFullVibrato = 40.0;

  /// Y position where the finger landed on the keyboard, or null when no
  /// finger is down. Vertical distance from here drives the swipe vibrato.
  double? _swipeAnchorY;

  /// True while the swipe vibrato has pushed a depth to the native
  /// oscillator, so lifting the finger knows to restore the knob's.
  bool _swipeVibratoActive = false;

  /// How the device leans, each axis 0 to 1 (0.5 at rest): x left to
  /// right, y toward and away from the player. Slides the metal's
  /// reflections. Fed by the accelerometer on a phone or tablet, by the
  /// mouse on a desktop.
  final ValueNotifier<Offset> _tilt = ValueNotifier(const Offset(0.5, 0.5));

  /// The player's usual forward lean, as gravity's pull along the screen's
  /// height: followed slowly, so the reflection answers a tip toward or
  /// away from them whatever angle they hold the phone at, and drifts back
  /// to the middle once they settle. Null until the first reading.
  double? _restingLean;

  /// The accelerometer feed, on Android and iOS only.
  StreamSubscription<AccelerometerEvent>? _tiltFeed;

  /// Whether the screen is wider than tall, which swaps the axis that
  /// tilting left and right moves.
  bool _landscape = false;

  // Native-oscillator start/stop is owned by [NativeInstrumentController]
  // and keyed to the slot's presence in the rack, not to this widget: the
  // rack is a lazy list, so scrolling the slot away must not silence it.

  /// Where the accelerometer says the reflections should be; [_tilt]
  /// glides toward it every frame (see [_onTiltFrame]).
  Offset _tiltTarget = const Offset(0.5, 0.5);

  /// Runs while [_tilt] is still catching up with [_tiltTarget].
  late final Ticker _tiltTicker = createTicker(_onTiltFrame);

  /// When the previous frame ran, to ease by elapsed time.
  Duration _lastTiltFrame = Duration.zero;

  @override
  void initState() {
    super.initState();
    _listenToTilt();
  }

  @override
  void dispose() {
    _tiltFeed?.cancel();
    _tiltTicker.dispose();
    _tilt.dispose();
    super.dispose();
  }

  // ─── Tilt ─────────────────────────────────────────────────────────────────

  /// Whether this device has an accelerometer sensors_plus can read. The
  /// web demo and desktops have none; there the mouse leans the metal.
  static bool get _hasAccelerometer =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  /// Starts following the accelerometer, 50 times a second: the "UI" rate
  /// (15 a second) made the reflections step visibly.
  void _listenToTilt() {
    if (!_hasAccelerometer || GFpaStyloPhoneSlotUI.debugNoPlatform) return;
    _tiltFeed = accelerometerEventStream(
      samplingPeriod: SensorInterval.gameInterval,
    ).listen(_onAcceleration, onError: (_) {});
  }

  /// Turns gravity's pull along the screen into a lean of 0 to 1 on each
  /// axis, the target the reflections glide toward.
  void _onAcceleration(AccelerometerEvent e) {
    // Gravity is 9.8 m/s²; a lean of ±6 m/s² (about 40°) covers the range.
    final across = _landscape ? e.y : -e.x;
    final along = _landscape ? e.x : e.y;
    // The forward lean is measured from how the phone is usually held,
    // which changes slowly; the sideways one from flat.
    final rest = _restingLean ?? along;
    _restingLean = rest + (along - rest) * 0.01;
    _tiltTarget = Offset(
      (0.5 + across / 12).clamp(0.0, 1.0),
      (0.5 + (along - rest) / 8).clamp(0.0, 1.0),
    );
    if (!_tiltTicker.isActive) {
      _lastTiltFrame = Duration.zero;
      _tiltTicker.start();
    }
  }

  /// One display frame: moves the reflections part of the way to where the
  /// sensor points, by elapsed time, so they glide at the screen's frame
  /// rate however unevenly the readings arrive. Stops once they are there.
  void _onTiltFrame(Duration elapsed) {
    final dt = (elapsed - _lastTiltFrame).inMicroseconds / 1e6;
    _lastTiltFrame = elapsed;
    final current = _tilt.value;
    final gap = _tiltTarget - current;
    if (gap.distance < 0.001) {
      _tiltTicker.stop();
      return;
    }
    // Close about 90 % of the gap in a fifth of a second: smooth, not laggy.
    final share = (1 - math.exp(-dt / 0.08)).clamp(0.0, 1.0);
    _tilt.value = current + gap * share;
  }

  /// On a desktop, the metal leans gently as the mouse moves over the strip.
  void _onHover(PointerHoverEvent e, Size size) {
    if (_hasAccelerometer || size.isEmpty) return;
    final p = e.localPosition;
    _tilt.value = Offset(
      0.35 + 0.3 * (p.dx / size.width).clamp(0.0, 1.0),
      0.35 + 0.3 * (p.dy / size.height).clamp(0.0, 1.0),
    );
  }

  // ─── State helpers ────────────────────────────────────────────────────────

  /// Octave shift, −2 to +2; 0 starts the keyboard on C3.
  int get _octaveShift =>
      (widget.plugin.state['octaveShift'] as num?)?.toInt().clamp(-2, 2) ?? 0;

  /// How many octaves the keyboard shows: 1, 2 (the default) or 3.
  int get _span =>
      (widget.plugin.state['span'] as num?)?.toInt().clamp(1, 3) ?? 2;

  /// The Volume knob, 0 to 1 (see [GFStyloPhonePlugin.volumeGain]).
  double get _volume =>
      (widget.plugin.state['volume'] as num?)?.toDouble().clamp(0.0, 1.0) ??
      GFStyloPhonePlugin.defaultVolume;

  /// Waveform: 0 square, 1 sawtooth, 2 sine, 3 triangle.
  int get _waveform =>
      (widget.plugin.state['waveform'] as num?)?.toInt().clamp(0, 3) ?? 0;

  /// Vibrato depth, 0 to 1.
  double get _vibrato =>
      (widget.plugin.state['vibrato'] as num?)?.toDouble().clamp(0.0, 1.0) ??
      0.0;

  /// Lowest note on the keyboard: C3 (MIDI 48) moved by the octave shift.
  int get _baseNote => (48 + _octaveShift * 12).clamp(0, 108);

  /// How many keys the keyboard shows: each octave and the top C.
  int get _keyCount => _span * 12 + 1;

  /// Whether the built-in sound is muted (MIDI OUT still flows).
  bool get _muteSound => (widget.plugin.state['muteSound'] as bool?) ?? false;

  /// Square-wave duty cycle, 0.1 to 0.9.
  double get _dutyCycle =>
      (widget.plugin.state['dutyCycle'] as num?)?.toDouble().clamp(0.1, 0.9) ??
      0.5;

  /// Noise blend, 0 to 1.
  double get _noiseMix =>
      (widget.plugin.state['noiseMix'] as num?)?.toDouble().clamp(0.0, 1.0) ??
      0.0;

  /// Resolution in bits, 2 to 16 (16 leaves the sound clean).
  int get _bitDepth =>
      (widget.plugin.state['bitDepth'] as num?)?.toInt().clamp(2, 16) ?? 16;

  /// Sub-oscillator level, 0 to 1.
  double get _subMix =>
      (widget.plugin.state['subMix'] as num?)?.toDouble().clamp(0.0, 1.0) ??
      0.0;

  /// Sub-oscillator octave: 1 (one below) or 2 (two below).
  int get _subOctave =>
      (widget.plugin.state['subOctave'] as num?)?.toInt().clamp(1, 2) ?? 1;

  /// Whether the console-style arpeggio runs.
  bool get _chipArpEnabled =>
      (widget.plugin.state['chipArpEnabled'] as bool?) ?? false;

  /// Arpeggio chord, 1 to 9 as in [GFStyloPhonePlugin.chipArpPatterns]; 9
  /// takes the chord from the notes held on the wired keyboard.
  int get _chipArpChord =>
      (widget.plugin.state['chipArpChord'] as num?)
          ?.toInt()
          .clamp(1, GFStyloPhonePlugin.chipArpCustomIndex) ??
      1;

  /// Arpeggio rate in Hz: 50 (PAL) or 60 (NTSC).
  double get _chipArpRate =>
      (widget.plugin.state['chipArpRate'] as num?)
          ?.toDouble()
          .clamp(20.0, 120.0) ??
      60.0;

  /// The native synth, or null in widget tests (see
  /// [GFpaStyloPhoneSlotUI.debugNoPlatform]).
  static AudioInputFFI? get _ffi =>
      GFpaStyloPhoneSlotUI.debugNoPlatform ? null : AudioInputFFI();

  /// The registry's copy of the plugin, read by the CC and MIDI paths.
  GFStyloPhonePlugin? get _registryPlugin => GFPluginRegistry.instance
      .findById('com.grooveforge.stylophone') as GFStyloPhonePlugin?;

  /// After a setting changed: mirror the state into the registry, mark the
  /// project changed and redraw.
  void _persist(RackState rack) {
    _registryPlugin?.loadState(widget.plugin.state);
    rack.markDirty();
    setState(() {});
  }

  // ─── Settings ─────────────────────────────────────────────────────────────

  /// Shifts the keyboard by [delta] octaves.
  void _changeOctave(int delta, RackState rack) {
    _releaseIfPlaying();
    widget.plugin.state['octaveShift'] = (_octaveShift + delta).clamp(-2, 2);
    _persist(rack);
  }

  /// Shows one, two or three octaves.
  void _setSpan(int octaves, RackState rack) {
    _releaseIfPlaying();
    widget.plugin.state['span'] = octaves.clamp(1, 3);
    _persist(rack);
  }

  /// Sets the output volume.
  void _setVolume(double value, RackState rack) {
    final v = value.clamp(0.0, 1.0);
    widget.plugin.state['volume'] = v;
    _ffi?.styloSetVolume(GFStyloPhonePlugin.volumeGain(v));
    _persist(rack);
  }

  /// Picks the oscillator's waveform.
  void _setWaveform(int waveform, RackState rack) {
    widget.plugin.state['waveform'] = waveform;
    _ffi?.styloSetWaveform(waveform);
    _persist(rack);
  }

  /// Sets the vibrato depth (the knob and the VIBRATO switch).
  void _setVibrato(double depth, RackState rack) {
    final v = depth.clamp(0.0, 1.0);
    widget.plugin.state['vibrato'] = v;
    _ffi?.styloSetVibrato(v);
    _persist(rack);
  }

  /// Mutes or unmutes the built-in sound; MIDI OUT keeps flowing.
  void _toggleMute(RackState rack) {
    widget.plugin.state['muteSound'] = !_muteSound;
    if (_muteSound && _activeNote >= 0) _ffi?.styloNoteOff();
    _persist(rack);
  }

  /// Sets how thin (low) or round (0.5) the square wave sounds.
  void _setDutyCycle(double value, RackState rack) {
    final v = value.clamp(0.1, 0.9);
    widget.plugin.state['dutyCycle'] = v;
    _ffi?.styloSetDutyCycle(v);
    _persist(rack);
  }

  /// Sets how much noise breathes into the sound.
  void _setNoiseMix(double value, RackState rack) {
    final v = value.clamp(0.0, 1.0);
    widget.plugin.state['noiseMix'] = v;
    _ffi?.styloSetNoiseMix(v);
    _persist(rack);
  }

  /// Sets the sub-oscillator's level.
  void _setSubMix(double value, RackState rack) {
    final v = value.clamp(0.0, 1.0);
    widget.plugin.state['subMix'] = v;
    _ffi?.styloSetSubMix(v);
    _persist(rack);
  }

  /// Puts the sub-oscillator one or two octaves below.
  void _setSubOctave(int octaves, RackState rack) {
    widget.plugin.state['subOctave'] = octaves;
    _ffi?.styloSetSubOctave(octaves);
    _persist(rack);
  }

  /// Sets the resolution in bits (16 is clean).
  void _setBitDepth(int bits, RackState rack) {
    widget.plugin.state['bitDepth'] = bits;
    _ffi?.styloSetBitDepth(bits);
    _persist(rack);
  }

  /// Turns the arpeggio on or off, handing the native side its chord and
  /// rate when it starts.
  void _toggleChipArp(RackState rack) {
    final on = !_chipArpEnabled;
    widget.plugin.state['chipArpEnabled'] = on;
    _ffi?.styloSetChipArpEnabled(on);
    if (on) {
      _pushChipArpPattern(_chipArpChord);
      _ffi?.styloSetChipArpRate(_chipArpRate);
    }
    // Keys held while the mode changes join or leave the chord.
    _syncSound(context);
    _persist(rack);
  }

  /// Picks the arpeggio's chord (1 to 9).
  void _setChipArpChord(int chord, RackState rack) {
    widget.plugin.state['chipArpChord'] = chord;
    _pushChipArpPattern(chord);
    _syncSound(context);
    _persist(rack);
  }

  /// Hands the native side the intervals of [chord]. Held notes (9) build
  /// their pattern from the wired keyboard instead.
  static void _pushChipArpPattern(int chord) {
    if (chord == GFStyloPhonePlugin.chipArpCustomIndex) return;
    final pattern = GFStyloPhonePlugin.chipArpPatterns[chord];
    if (pattern.isNotEmpty) _ffi?.styloSetChipArpPattern(pattern);
  }

  /// Steps the arpeggio at 50 Hz (European consoles) or 60 Hz (Japanese
  /// and American ones).
  void _setChipArpRate(double hz, RackState rack) {
    widget.plugin.state['chipArpRate'] = hz;
    _ffi?.styloSetChipArpRate(hz);
    _persist(rack);
  }

  // ─── MIDI OUT dispatch ────────────────────────────────────────────────────

  /// Sends a note-on to every instrument wired to this slot's MIDI OUT.
  void _dispatchNoteOn(BuildContext context, int note) {
    _forEachMidiOutTarget(context, (target, rack, engine) {
      if (rack.takesNotesBySlot(target)) {
        rack.slotNoteOn(target.id, note, 127);
      } else {
        final ch = (target.midiChannel - 1).clamp(0, 15);
        engine.playNote(channel: ch, key: note, velocity: 100);
      }
    });
  }

  /// Sends a note-off to every instrument wired to this slot's MIDI OUT.
  void _dispatchNoteOff(BuildContext context, int note) {
    _forEachMidiOutTarget(context, (target, rack, engine) {
      if (rack.takesNotesBySlot(target)) {
        rack.slotNoteOff(target.id, note);
      } else {
        engine.stopNote(channel: (target.midiChannel - 1).clamp(0, 15), key: note);
      }
    });
  }

  /// Runs [send] for each slot at the end of a MIDI OUT cable that plays
  /// notes (the MIDI Looper hears them on its own).
  void _forEachMidiOutTarget(
    BuildContext context,
    void Function(PluginInstance target, RackState rack, AudioEngine engine)
        send,
  ) {
    final cables = context
        .read<AudioGraph>()
        .connectionsFrom(widget.plugin.id)
        .where((c) => c.fromPort == AudioPortId.midiOut);
    final rack = context.read<RackState>();
    final engine = context.read<AudioEngine>();
    for (final cable in cables) {
      final target =
          rack.plugins.where((p) => p.id == cable.toSlotId).firstOrNull;
      if (target == null || !rack.playsMidiNotes(target)) continue;
      send(target, rack, engine);
    }
  }

  // ─── MIDI FX chain ────────────────────────────────────────────────────────

  /// Runs a note through the MIDI FX this slot feeds, in the same order as
  /// every other source (see [RackState.applyMidiFxToNote]). A [velocity]
  /// of 0 is a note-off. With no MIDI FX the list holds the original event.
  List<TimestampedMidiEvent> _applyMidiChain(
    BuildContext context,
    int note,
    int velocity,
  ) {
    return context.read<RackState>().applyMidiFxToNote(
          sourceSlotId: widget.plugin.id,
          channel: (widget.plugin.midiChannel - 1).clamp(0, 15),
          note: note,
          velocity: velocity,
          transport: context.read<TransportEngine>().toGFTransportContext(),
        );
  }

  /// Plays the events the MIDI FX chain returned on the built-in
  /// oscillator (the engine routes this slot's channel to it).
  void _playChainEvents(BuildContext ctx, List<TimestampedMidiEvent> events) {
    // Tests have no native synth to play (see [debugNoPlatform]).
    if (GFpaStyloPhoneSlotUI.debugNoPlatform) return;
    final engine = ctx.read<AudioEngine>();
    final ch = (widget.plugin.midiChannel - 1).clamp(0, 15);
    for (final e in events) {
      if (e.isNoteOn) {
        engine.playNote(channel: ch, key: e.data1, velocity: e.data2);
      } else if (e.isNoteOff) {
        engine.stopNote(channel: ch, key: e.data1);
      } else if (e.isPitchBend) {
        // A bend an FX prepends (Microtone) must reach the synth before
        // the note-on, so the note starts at the retuned pitch.
        engine.setPitchBend(channel: ch, value: e.pitchBendValue);
      }
    }
  }

  // ─── Notes ────────────────────────────────────────────────────────────────

  /// Whether held fingers make a chord: only with the arpeggio on and its
  /// chord set to "Held notes", where every key held joins the arpeggio.
  /// Otherwise the keyboard stays one note at a time, as on the original.
  bool get _chordMode =>
      _chipArpEnabled &&
      _chipArpChord == GFStyloPhonePlugin.chipArpCustomIndex;

  /// The notes that should sound for the fingers down now.
  ///
  /// In chord mode, every held key. Otherwise only the key pressed last,
  /// like Riff's legato: lift it and the key still held under another
  /// finger sounds again, whether it is higher or lower.
  Set<int> _wantedNotes() {
    if (_fingers.isEmpty) return {};
    if (_chordMode) return _fingers.values.toSet();
    return {_fingers.values.last};
  }

  /// Brings what sounds in line with the fingers: new notes start first,
  /// then the ones no longer wanted stop. In that order the one-voice
  /// oscillator glides from note to note without a gap, as in a legato.
  void _syncSound(BuildContext ctx) {
    final wanted = _wantedNotes();
    for (final note in wanted.difference(_sounding)) {
      _playChainEvents(ctx, _applyMidiChain(ctx, note, 100));
      _dispatchNoteOn(ctx, note);
    }
    for (final note in _sounding.difference(wanted)) {
      _playChainEvents(ctx, _applyMidiChain(ctx, note, 0));
      _dispatchNoteOff(ctx, note);
    }
    _sounding
      ..clear()
      ..addAll(wanted);
    _activeNote = _fingers.isEmpty ? -1 : _fingers.values.last;
  }

  /// Lifts every finger and silences what sounds, before the keyboard
  /// changes under them (an octave or span change).
  void _releaseIfPlaying() {
    _fingers.clear();
    _fingerAt.clear();
    _syncSound(context);
  }

  // ─── Keyboard pointer ─────────────────────────────────────────────────────

  /// A finger lands on the note under it. The first finger also anchors
  /// the swipe vibrato and carries the stylus.
  ///
  /// A finger landing again on the key it holds (re-pressed in place) is
  /// moved to the end, so it becomes the key pressed last.
  void _onBoardDown(int pointer, Offset position, int note) {
    if (_fingers.isEmpty) {
      context.read<AudioEngine>().updateGestureState(true);
      _leadFinger = pointer;
      _swipeAnchorY = position.dy;
    }
    _fingers.remove(pointer);
    _fingers[pointer] = note;
    _fingerAt[pointer] = position;
    _syncSound(context);
    setState(() {
      if (pointer == _leadFinger) _penPosition = position;
    });
  }

  /// A finger moves: sideways it slides its note between keys; the first
  /// finger, moved up or down, wobbles the pitch (see [_applySwipeVibrato]).
  void _onBoardMove(int pointer, Offset position, int note) {
    if (!_fingers.containsKey(pointer)) return;
    _fingerAt[pointer] = position;
    if (_fingers[pointer] != note) {
      // In place, so a slide keeps the finger's turn in the legato.
      _fingers[pointer] = note;
      _syncSound(context);
    }
    if (pointer == _leadFinger) {
      _applySwipeVibrato(position.dy);
      _penPosition = position;
    }
    setState(() {});
  }

  /// A finger lifts. With another finger still down, its key sounds again
  /// (one note at a time) or stays in the chord (held notes). The last
  /// finger up silences the keyboard and hands vibrato back to the knob.
  void _onBoardUp(int pointer) {
    if (_fingers.remove(pointer) == null) return;
    _fingerAt.remove(pointer);
    _syncSound(context);
    if (_fingers.isNotEmpty) {
      if (pointer == _leadFinger) _handOverLead();
      setState(() {});
      return;
    }
    context.read<AudioEngine>().updateGestureState(false);
    _leadFinger = null;
    _swipeAnchorY = null;
    _restoreKnobVibrato();
    setState(() => _penPosition = null);
  }

  /// The first finger lifted while others still hold keys: the earliest of
  /// them takes the stylus, and its swipe vibrato starts from where it is.
  void _handOverLead() {
    final next = _fingers.keys.first;
    _leadFinger = next;
    _swipeAnchorY = _fingerAt[next]?.dy;
    _restoreKnobVibrato();
    _penPosition = _fingerAt[next];
  }

  /// Deepens the vibrato as the finger moves away vertically from where it
  /// landed, like the keyboard's vertical vibrato gesture.
  ///
  /// Follows the global vertical-gesture preference: only active when it is
  /// set to vibrato (there is no pitch bend to offer instead). Never goes
  /// below the knob's depth, so swiping can only add wobble.
  void _applySwipeVibrato(double y) {
    final anchor = _swipeAnchorY;
    if (anchor == null || _activeNote < 0) return;
    final action = context.read<AudioEngine>().verticalGestureAction.value;
    if (action != GestureAction.vibrato) return;

    // Distance travelled up or down, as a 0–1 share of a full-depth swipe.
    final swipeDepth =
        ((y - anchor).abs() / _swipeForFullVibrato).clamp(0.0, 1.0);
    final depth = swipeDepth > _vibrato ? swipeDepth : _vibrato;
    _ffi?.styloSetVibrato(depth);
    _swipeVibratoActive = true;
  }

  /// Puts the native vibrato back to the knob's depth after a swipe.
  void _restoreKnobVibrato() {
    if (!_swipeVibratoActive) return;
    _swipeVibratoActive = false;
    _ffi?.styloSetVibrato(_vibrato);
  }

  // ─── Build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final rack = context.read<RackState>();
    final solfege = context.select<AudioEngine, bool>(
      (e) => e.notationFormat.value.toLowerCase() == 'solfege',
    );
    final size = MediaQuery.sizeOf(context);
    _landscape = size.width > size.height;

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 10),
      child: GFModulePanel(
        memoryKey: widget.plugin,
        fineTuningLabel: l10n.gfpaPanelFineTuning,
        // A phone keeps the keyboard above its tabs: it is the instrument.
        narrowHeader: (_) => LayoutBuilder(
          builder: (context, c) =>
              _strip(rack, solfege, l10n, width: c.maxWidth, compact: true),
        ),
        cards: [
          _keyboardCard(rack, solfege, l10n),
          _soundCard(rack, l10n),
          _effectsCard(rack, l10n),
          if (_ccCard(l10n) case final cc?) cc,
        ],
      ),
    );
  }

  /// The keyboard with its chassis, [width] wide, on a phone ([compact]) or
  /// a wide screen.
  Widget _strip(
    RackState rack,
    bool solfege,
    AppLocalizations l10n, {
    required double width,
    required bool compact,
  }) {
    // The strip's height is only known once laid out: read it from the
    // region's render box when the mouse moves.
    return Builder(
      builder: (region) => MouseRegion(
        onHover: (e) => _onHover(
          e,
          (region.findRenderObject() as RenderBox?)?.size ?? Size.zero,
        ),
        child: StilettoStrip(
          width: width,
          baseNote: _baseNote,
          keyCount: _keyCount,
          activeNote: _activeNote,
          // Lit like the sounding key: a held chord, or the one note.
          heldNotes: Set.of(_sounding),
          penPosition: _penPosition,
          tilt: _tilt,
          compact: compact,
          solfege: solfege,
          span: _span,
          canOctaveDown: _octaveShift > -2,
          canOctaveUp: _octaveShift < 2,
          onOctave: (d) => _changeOctave(d, rack),
          onSpan: (s) => _setSpan(s, rack),
          onBoardDown: _onBoardDown,
          onBoardMove: _onBoardMove,
          onBoardUp: _onBoardUp,
          arpTag: _chipArpEnabled
              ? l10n.stilettoArpTag(_chordNames(l10n)[_chipArpChord - 1])
              : null,
          vibratoOn: _vibrato > 0.005,
          // The slide switch only fits beside a wide keyboard.
          onVibratoToggle: compact
              ? null
              : () => _setVibrato(_vibrato > 0.005 ? 0.0 : 0.7, rack),
        ),
      ),
    );
  }

  // ── Cards ─────────────────────────────────────────────────────────────────

  /// Keyboard: the playing surface across a wide screen (a phone shows it
  /// above its tabs instead).
  GFPanelCard _keyboardCard(
    RackState rack,
    bool solfege,
    AppLocalizations l10n,
  ) {
    return GFPanelCard(
      id: 'keyboard',
      title: l10n.stilettoKeyboardCard,
      blocks: (m, width) => [
        if (m.wide)
          GFPanelBlock(
            // Most of the panel's width: the keyboard always takes a row of
            // its own, the other cards go under it.
            minWidth: width * 0.8,
            builder: (context, width) =>
                _strip(rack, solfege, l10n, width: width, compact: false),
          ),
      ],
    );
  }

  /// Sound: the waveform and its sentence, then the duty cycle (square
  /// only), the vibrato, and muting the built-in sound.
  GFPanelCard _soundCard(RackState rack, AppLocalizations l10n) {
    return GFPanelCard(
      id: 'sound',
      title: l10n.stilettoSoundCard,
      blocks: (m, _) => [
        GFPanelBlock(
          minWidth: 380,
          builder: (context, width) => _parts(m, [
            _ChoiceGrid(
              label: l10n.stilettoWaveform,
              options: [
                for (final name in _waveNames(l10n)) (name, null),
              ],
              selected: _waveform,
              // A phone stacks the four waves two by two: "Sawtooth" would
              // not fit a quarter of its width.
              columns: m.wide ? 4 : 2,
              width: width,
              cellHeight: m.segmentHeight,
              onChanged: (i) => _setWaveform(i, rack),
            ),
            _caption(m, _waveCaptions(l10n)[_waveform]),
          ]),
        ),
        GFPanelBlock(
          index: 1,
          minWidth: 300,
          builder: (context, _) => _parts(m, [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _percentKnob(
                  m,
                  label: l10n.stilettoVolume,
                  value: _volume,
                  offLabel: l10n.vocoderOff,
                  onChanged: (v) => _setVolume(v, rack),
                ),
                if (_waveform == 0) _dutyKnob(rack, m, l10n),
                _percentKnob(
                  m,
                  label: l10n.thereminVibratoLabel,
                  value: _vibrato,
                  offLabel: l10n.vocoderOff,
                  onChanged: (v) => _setVibrato(v, rack),
                ),
              ],
            ),
            GFPadToggle(
              value: _muteSound,
              label: l10n.stilettoMute,
              caption: l10n.stilettoMuteCaption,
              minHeight: m.padHeight,
              onChanged: (_) => _toggleMute(rack),
            ),
          ]),
        ),
      ],
    );
  }

  /// 8-bit effects, under fine tuning: noise and sub-oscillator with the
  /// arpeggio's switch beside them; the sub's octave once it sounds; the
  /// resolution; and, while the arpeggio runs, its chord and rate.
  GFPanelCard _effectsCard(RackState rack, AppLocalizations l10n) {
    return GFPanelCard(
      id: 'effects',
      title: l10n.stiletto8BitCard,
      zone: GFPanelZone.fine,
      blocks: (m, _) => [
        GFPanelBlock(
          minWidth: 380,
          builder: (context, width) => _parts(m, [
            _effectsTopRow(rack, m, l10n),
            if (_subMix > 0.005)
              GFSegmentedChoice(
                label: l10n.stilettoSubOctave,
                options: [l10n.stilettoOctDown(1), l10n.stilettoOctDown(2)],
                selectedIndex: _subOctave - 1,
                segmentHeight: m.segmentHeight,
                onChanged: (i) => _setSubOctave(i + 1, rack),
              ),
            GFSegmentedChoice(
              label: l10n.stilettoResolution,
              options: [
                for (final bits in _kBitDepths)
                  bits == 16 ? l10n.stilettoBits(bits) : '$bits',
              ],
              selectedIndex: _kBitDepths.contains(_bitDepth)
                  ? _kBitDepths.indexOf(_bitDepth)
                  : 0,
              segmentHeight: m.segmentHeight,
              onChanged: (i) => _setBitDepth(_kBitDepths[i], rack),
            ),
            if (_chipArpEnabled) ..._arpParts(rack, m, l10n, width),
            _caption(m, l10n.stiletto8BitCaption),
          ]),
        ),
      ],
    );
  }

  /// The Noise and Sub-oscillator knobs, with the arpeggio's small switch
  /// and its sentence filling the rest of the row.
  Widget _effectsTopRow(
    RackState rack,
    GFPanelMetrics m,
    AppLocalizations l10n,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _percentKnob(
          m,
          label: l10n.stilettoNoise,
          value: _noiseMix,
          offLabel: l10n.vocoderOff,
          onChanged: (v) => _setNoiseMix(v, rack),
        ),
        const SizedBox(width: 8),
        _percentKnob(
          m,
          label: l10n.stilettoSub,
          value: _subMix,
          offLabel: l10n.vocoderOff,
          onChanged: (v) => _setSubMix(v, rack),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: GFPadToggle(
            value: _chipArpEnabled,
            label: l10n.stilettoArp,
            caption: l10n.stilettoArpCaption,
            minHeight: m.padHeight,
            onChanged: (_) => _toggleChipArp(rack),
          ),
        ),
      ],
    );
  }

  /// The arpeggio's chord grid, the held-notes sentence, and its rate.
  List<Widget> _arpParts(
    RackState rack,
    GFPanelMetrics m,
    AppLocalizations l10n,
    double width,
  ) {
    final names = _chordNames(l10n);
    return [
      _ChoiceGrid(
        label: l10n.stilettoArpChord,
        options: [
          for (var i = 0; i < names.length; i++) (names[i], _chordIntervals(i, l10n)),
        ],
        selected: _chipArpChord - 1,
        columns: 3,
        width: width,
        cellHeight: m.padHeight,
        onChanged: (i) => _setChipArpChord(i + 1, rack),
      ),
      if (_chipArpChord == GFStyloPhonePlugin.chipArpCustomIndex)
        _caption(m, l10n.stilettoHeldCaption),
      GFSegmentedChoice(
        label: l10n.stilettoCadence,
        options: [l10n.stilettoCadencePal, l10n.stilettoCadenceNtsc],
        selectedIndex: _chipArpRate < 55 ? 0 : 1,
        segmentHeight: m.segmentHeight,
        onChanged: (i) => _setChipArpRate(i == 0 ? 50.0 : 60.0, rack),
      ),
    ];
  }

  /// MIDI controller: the Stiletto's CCs, named as the panel names them.
  GFPanelCard? _ccCard(AppLocalizations l10n) => slotCcCard(
        slotId: widget.plugin.id,
        registryId: widget.plugin.pluginId,
        slotName: widget.plugin.shownName,
        title: l10n.ccCardTitle,
        caption: l10n.ccCardCaption,
        labels: {
          'chipArpEnabled': l10n.stilettoArp,
          'chipArpChord': l10n.stilettoArpChord,
          'chipArpRate': l10n.stilettoCadence,
          'waveform': l10n.stilettoWaveform,
          'vibrato': l10n.thereminVibratoLabel,
        },
      );

  // ── Building blocks ───────────────────────────────────────────────────────

  /// The duty-cycle knob, shown for the square wave only.
  Widget _dutyKnob(RackState rack, GFPanelMetrics m, AppLocalizations l10n) {
    return RotaryKnob(
      value: _dutyCycle,
      min: 0.1,
      max: 0.9,
      label: l10n.stilettoDuty,
      valueLabel: '${(_dutyCycle * 100).round()} %',
      size: m.knob,
      labelFontSize: m.labelFont,
      valueFontSize: m.valueFont,
      zoomOnDrag: false,
      onChanged: (v) => _setDutyCycle(v, rack),
    );
  }

  /// A 0–1 knob shown as a percentage, [offLabel] at zero.
  static Widget _percentKnob(
    GFPanelMetrics m, {
    required String label,
    required double value,
    required String offLabel,
    required ValueChanged<double> onChanged,
  }) {
    return RotaryKnob(
      value: value,
      label: label,
      valueLabel: value <= 0.005 ? offLabel : '${(value * 100).round()} %',
      size: m.knob,
      labelFontSize: m.labelFont,
      valueFontSize: m.valueFont,
      zoomOnDrag: false,
      onChanged: onChanged,
    );
  }

  /// The four waveforms' names, in [_waveform]'s order.
  static List<String> _waveNames(AppLocalizations l10n) => [
        l10n.stilettoWaveSquare,
        l10n.stilettoWaveSaw,
        l10n.stilettoWaveSine,
        l10n.stilettoWaveTriangle,
      ];

  /// What each waveform sounds like.
  static List<String> _waveCaptions(AppLocalizations l10n) => [
        l10n.stilettoWaveSquareCaption,
        l10n.stilettoWaveSawCaption,
        l10n.stilettoWaveSineCaption,
        l10n.stilettoWaveTriangleCaption,
      ];

  /// The nine arpeggio chords' names, chord 1 first.
  static List<String> _chordNames(AppLocalizations l10n) => [
        l10n.stilettoChordMajor,
        l10n.stilettoChordMinor,
        l10n.stilettoChordDim,
        l10n.stilettoChordMaj7,
        l10n.stilettoChordMin7,
        l10n.stilettoChordDom7,
        l10n.stilettoChordOctave,
        l10n.stilettoChordFifth,
        l10n.stilettoChordHeld,
      ];

  /// The semitones chord [index] (0-based) plays, as "0 4 7"; the held
  /// notes come from the keyboard.
  static String _chordIntervals(int index, AppLocalizations l10n) {
    final chord = index + 1;
    if (chord == GFStyloPhonePlugin.chipArpCustomIndex) {
      return l10n.stilettoChordHeldSub;
    }
    return GFStyloPhonePlugin.chipArpPatterns[chord].join(' ');
  }

  /// A sentence explaining the controls above it.
  static Widget _caption(GFPanelMetrics m, String text) => Text(
        text,
        style: TextStyle(
          color: const Color(0xFF9D9DB0),
          fontSize: m.labelFont,
          height: 1.45,
        ),
      );

  /// A block's parts, one under the other with the panel's gap.
  static Widget _parts(GFPanelMetrics m, List<Widget> children) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) SizedBox(height: m.partGap),
          children[i],
        ],
      ],
    );
  }
}

/// The resolutions offered, cleanest first.
const List<int> _kBitDepths = [16, 8, 6, 4, 2];

/// A labelled grid of choices, one selected: the waveforms (two by two on a
/// phone) and the arpeggio's chords, each with its intervals under it.
/// Styled like [GFSegmentedChoice], whose single row would squeeze these
/// names.
class _ChoiceGrid extends StatelessWidget {
  const _ChoiceGrid({
    required this.label,
    required this.options,
    required this.selected,
    required this.columns,
    required this.width,
    required this.cellHeight,
    required this.onChanged,
  });

  /// Shown above the grid.
  final String label;

  /// Each choice's name and, optionally, a smaller line under it.
  final List<(String, String?)> options;

  /// The chosen option's index.
  final int selected;

  /// How many choices per row.
  final int columns;

  /// The grid's width, given rather than measured (see
  /// [StilettoStrip.width]).
  final double width;

  /// The height of a cell.
  final double cellHeight;

  /// Picks the option at an index.
  final ValueChanged<int> onChanged;

  static const double _gap = 4;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: const TextStyle(color: Color(0xFF9D9DB0), fontSize: 12),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: _gap,
          runSpacing: _gap,
          children: [
            for (var i = 0; i < options.length; i++)
              SizedBox(width: _cellWidth, child: _cell(i)),
          ],
        ),
      ],
    );
  }

  /// Each cell's width, so [columns] fill a row. Rounded down a hair so
  /// rounding never pushes the last cell of a row onto the next.
  double get _cellWidth =>
      ((width - _gap * (columns - 1)) / columns).floorToDouble();

  /// One choice: orange when chosen, outlined otherwise.
  Widget _cell(int index) {
    final on = index == selected;
    final (name, sub) = options[index];
    final fg = on ? const Color(0xFF1C1204) : const Color(0xFFD6D6E0);
    return Semantics(
      button: true,
      selected: on,
      child: Material(
        color: on ? Colors.orange : const Color(0xFF12121A),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(7),
          side: BorderSide(
            color: on ? Colors.orange : const Color(0xFF2E2E3A),
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(7),
          onTap: on ? null : () => onChanged(index),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: cellHeight),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: fg,
                      fontSize: 12,
                      fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                  if (sub != null)
                    Text(
                      sub,
                      maxLines: 1,
                      style: TextStyle(
                        color: on
                            ? const Color(0xFF3A2A08)
                            : const Color(0xFF8E8EA2),
                        fontSize: 10,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
