import 'dart:math' show log, pow;
import 'dart:typed_data' show Uint8List;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/autotune_pitch.dart' show autotuneNoteName;
import '../../models/audio_port_id.dart';
import '../../models/gfpa_plugin_instance.dart';
import '../../models/plugin_instance.dart';
import '../../plugins/gf_theremin_plugin.dart';
import '../../services/audio_engine.dart';
import '../../services/audio_graph.dart';
import '../../services/audio_input_ffi.dart';
import '../../services/rack_state.dart';
import '../../services/theremin_distance_service.dart';
import '../../services/transport_engine.dart';
import 'slot_cc_bindings.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';

// ─── Input mode ───────────────────────────────────────────────────────────────

/// Whether the theremin is driven by touch or by the camera focal distance.
enum _ThereminInputMode {
  /// Classic touch pad: vertical axis = pitch, horizontal axis = volume.
  touchPad,

  /// Camera mode: hand distance from camera controls pitch at full volume.
  camera,
}

// ─── Slot widget ──────────────────────────────────────────────────────────────

/// Rack-slot body for the GFPA Theremin plugin, on the cards every module
/// shares ([GFModulePanel]).
///
/// The pad is the instrument: a card of its own on a wide screen, above the
/// tabs on a phone. Its octaves are drawn as lines named by their C, and
/// while it sounds it shows the note and pitch played.
///
/// **Touch** (default): vertical axis → pitch (bottom = [_baseNote], top =
/// [_rangeOctaves] higher), horizontal axis → volume.
///
/// **Camera** (Android / iOS / macOS only): the front camera's autofocus
/// distance tracks the hand; closer is higher, at full volume.
///
/// Cards: Pad, Sound (starting octave, range, vibrato), and under fine
/// tuning Input (touch or camera, mute, pad height) and the MIDI controller
/// card. Settings persist in [GFpaPluginInstance.state].
///
/// Audio goes to the native C theremin oscillator (sine + 3rd harmonic,
/// portamento τ ≈ 42 ms, 6.5 Hz vibrato LFO) via [AudioInputFFI].
class GFpaThereminSlotUI extends StatefulWidget {
  const GFpaThereminSlotUI({super.key, required this.plugin});

  final GFpaPluginInstance plugin;

  @override
  State<GFpaThereminSlotUI> createState() => _GFpaThereminSlotUIState();
}

class _GFpaThereminSlotUIState extends State<GFpaThereminSlotUI>
    with WidgetsBindingObserver {
  // ─── Input mode ─────────────────────────────────────────────────────────

  /// Currently active input mode (defaults to touch-pad).
  _ThereminInputMode _inputMode = _ThereminInputMode.touchPad;

  // ─── Camera service ──────────────────────────────────────────────────────

  /// Service that streams focal-distance readings from the native camera plugin.
  late final ThereminDistanceService _distSvc;

  /// True while [ThereminDistanceService.start] is awaiting the native reply.
  bool _camStarting = false;

  /// Error code returned by [ThereminDistanceService.start], or null if OK.
  ///
  /// Possible values: 'NO_PERMISSION', 'NO_CAMERA', 'FIXED_FOCUS',
  /// 'CONFIG_ERROR', 'PLATFORM_UNSUPPORTED'.  null = camera is running fine.
  String? _camError;

  // ─── Playing state ───────────────────────────────────────────────────────

  /// Orb position in local pad coordinates; null when no note is sounding.
  Offset? _orbPosition;

  /// True while a tone is sounding through the native C theremin oscillator.
  bool _isPlaying = false;

  /// MIDI note number last dispatched to connected MIDI OUT targets, or -1
  /// when silent.  Tracked so we can send a note-off when pitch crosses a
  /// semitone boundary or when the sound stops (finger lift / hand away).
  int _lastMidiNoteOut = -1;

  // ─── Layout (written by LayoutBuilder; read by camera listener) ──────────

  /// Most-recent pad dimensions, updated every time [LayoutBuilder] rebuilds.
  ///
  /// Stored as a plain field (not in state) to avoid triggering a rebuild when
  /// only layout changes.  Safe for the camera listener to read because the
  /// listener is always followed by [setState], which re-queries this field.
  Size _padSize = Size.zero;

  // ─── Silence threshold ───────────────────────────────────────────────────

  /// Distance values below this are treated as "no hand detected" → silence.
  ///
  /// EMA-smoothed readings near 0.0 are very noisy, so we apply a small dead
  /// zone.  0.03 maps to roughly 30 cm away for most device cameras.
  static const double _kSilenceThreshold = 0.03;

  // ─── State helpers ────────────────────────────────────────────────────────

  /// Lowest MIDI note from persistent slot state (defaults to C3 = 48).
  int get _baseNote =>
      (widget.plugin.state['baseNote'] as num?)?.toInt().clamp(36, 72) ?? 48;

  /// Pitch range in octaves from persistent slot state (defaults to 2).
  int get _rangeOctaves =>
      (widget.plugin.state['rangeOctaves'] as num?)?.toInt().clamp(1, 4) ?? 2;

  /// Vibrato depth from persistent slot state (defaults to 0 = no vibrato).
  double get _vibrato =>
      (widget.plugin.state['vibrato'] as num?)?.toDouble().clamp(0.0, 1.0) ??
      0.0;

  /// Pad height index from persistent slot state (0 = S, 1 = M, 2 = L, 3 = XL).
  ///
  /// Defaults to 1 (M = 160 px), which is a touch taller than the original
  /// fixed size and feels comfortable on most screen sizes.
  int get _padHeightIdx =>
      (widget.plugin.state['padHeightIdx'] as num?)?.toInt().clamp(0, 3) ?? 1;

  /// Pixel heights corresponding to [_padHeightIdx] values 0–3.
  static const List<double> _kPadHeights = [120, 160, 210, 270];

  /// Pixel height label shown in the sidebar (S / M / L / XL).
  static const List<String> _kPadHeightLabels = ['S', 'M', 'L', 'XL'];

  /// Returns the current pad height in logical pixels.
  double get _padPixelHeight => _kPadHeights[_padHeightIdx];

  /// Whether the native C synthesiser is muted (MIDI OUT continues to flow).
  bool get _muteSound =>
      (widget.plugin.state['muteSound'] as bool?) ?? false;

  // ─── Lifecycle ────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    _distSvc = ThereminDistanceService();
    // Listen to every distance update so we can drive pitch in camera mode.
    _distSvc.distance.addListener(_onCameraDistance);
    // Listen to preview frame updates to refresh the pad background overlay.
    _distSvc.previewFrame.addListener(_onPreviewFrame);
    // Native oscillator bring-up + Android AAudio bus registration are owned
    // by [NativeInstrumentController], keyed to the slot's presence in the
    // rack — not this widget's mount status. The rack is a lazy
    // [ListView.builder], so tying the native synth to the widget
    // would silence the theremin whenever the slot scrolled off-screen. See
    // [RackState.addPlugin] / [RackState.removePlugin] for the real wiring.
    //
    // Register for app lifecycle events so we can silence the synth when
    // the app is backgrounded or killed (prevents stuck notes).
    WidgetsBinding.instance.addObserver(this);
  }

  /// Silences the theremin when the app moves to the background or is killed.
  ///
  /// Without this, the miniaudio device keeps playing after the app is
  /// backgrounded because the touch/camera callbacks stop firing while
  /// the oscillator volume remains at its last value.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _stopCurrentNote();
      if (_inputMode == _ThereminInputMode.camera) _distSvc.stop();
      setState(() => _orbPosition = null);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    // Remove listeners first so callbacks cannot fire after disposal.
    _distSvc.distance.removeListener(_onCameraDistance);
    _distSvc.previewFrame.removeListener(_onPreviewFrame);
    _stopCurrentNote();
    // Note: we do NOT call thereminStop() / bus-remove here. The native
    // oscillator lifetime belongs to the rack slot (via
    // [NativeInstrumentController]), not to this widget. Stopping on widget
    // dispose would silence the theremin whenever the lazy list scrolled
    // the slot off-screen.
    _distSvc.dispose(); // stops the camera session and disposes the notifier
    super.dispose();
  }

  // ─── Camera distance listener ─────────────────────────────────────────────

  /// Called by [ThereminDistanceService.distance] on every camera frame (~30 fps).
  ///
  /// Ignored when in touch-pad mode.  In camera mode the new distance drives
  /// pitch changes and orb position updates.
  void _onCameraDistance() {
    if (_inputMode != _ThereminInputMode.camera) return;
    if (!mounted) return;
    _processDistanceFrame(_distSvc.distance.value);
  }

  /// Translates a raw [dist] value ∈ [0,1] into a pitch + orb position.
  ///
  /// Values below [_kSilenceThreshold] are treated as silence (no hand).
  /// The mapping is:
  ///   dist = 0  → hand far from camera → lowest note (orb at bottom).
  ///   dist = 1  → hand at minimum focus → highest note (orb at top).
  ///
  /// Note events are routed through any connected MIDI FX chain (arpeggiator,
  /// harmonizer, etc.) at semitone boundaries, same as [_onTouch].
  void _processDistanceFrame(double dist) {
    if (dist < _kSilenceThreshold) {
      _silenceIfActive();
      return;
    }

    // Y position: dist=1 (close hand) → top of pad → high pitch.
    final orbY = _padSize.height * (1.0 - dist);
    final orbX = _padSize.width / 2; // centred horizontally

    final hz = _yToHz(orbY, _padSize.height);

    // Native sound: camera mode uses full volume — pitch only.
    if (!_muteSound) {
      AudioInputFFI().thereminSetPitchHz(hz);
      AudioInputFFI().thereminSetVolume(1.0);
    }

    // Route note changes through MIDI FX chain + MIDI OUT at semitone
    // boundaries — mirrors the logic in [_onTouch].
    final midiNote = _hzToMidiNote(hz);
    if (midiNote != _lastMidiNoteOut) {
      final ch = (widget.plugin.midiChannel - 1).clamp(0, 15);
      final engine = context.read<AudioEngine>();

      if (_lastMidiNoteOut >= 0) {
        for (final e in _applyMidiChain(_lastMidiNoteOut, 0)) {
          if (e.isNoteOff) {
            engine.stopNote(channel: ch, key: e.data1);
          } else if (e.isPitchBend) {
            engine.setPitchBend(channel: ch, value: e.pitchBendValue);
          }
        }
        _dispatchNoteOff(_lastMidiNoteOut);
      }

      for (final e in _applyMidiChain(midiNote, 100)) {
        if (e.isNoteOn) {
          engine.playNote(channel: ch, key: e.data1, velocity: e.data2);
        } else if (e.isPitchBend) {
          engine.setPitchBend(channel: ch, value: e.pitchBendValue);
        }
      }
      _dispatchNoteOn(midiNote, 100);
      _lastMidiNoteOut = midiNote;
    }

    setState(() {
      _isPlaying = true;
      _orbPosition = Offset(orbX, orbY);
    });
  }

  /// Stops the sounding tone and hides the orb when distance falls to silence.
  void _silenceIfActive() {
    // Nothing to do if already silent and orb already hidden.
    if (!_isPlaying && _orbPosition == null) return;

    if (!_muteSound) AudioInputFFI().thereminSetVolume(0.0);
    if (_lastMidiNoteOut >= 0) {
      // Route note-off through MIDI FX chain.
      final ch = (widget.plugin.midiChannel - 1).clamp(0, 15);
      final engine = context.read<AudioEngine>();
      for (final e in _applyMidiChain(_lastMidiNoteOut, 0)) {
        if (e.isNoteOff) {
          engine.stopNote(channel: ch, key: e.data1);
        } else if (e.isPitchBend) {
          engine.setPitchBend(channel: ch, value: e.pitchBendValue);
        }
      }
      _dispatchNoteOff(_lastMidiNoteOut);
      _lastMidiNoteOut = -1;
    }
    setState(() {
      _isPlaying = false;
      _orbPosition = null;
    });
  }

  /// Called when a new preview frame thumbnail arrives from the camera.
  ///
  /// Triggers a rebuild so [_CamStatusOverlay] can display the updated frame.
  void _onPreviewFrame() {
    if (mounted) setState(() {});
  }

  // ─── Mode switching ───────────────────────────────────────────────────────

  /// Switches to camera mode: requests permission, starts the native session.
  ///
  /// Sets [_camStarting] while waiting for the native reply so the UI can show
  /// a loading indicator.  On failure [_camError] is set and the mode stays
  /// as camera so the error message is visible in the pad area.
  Future<void> _switchToCamera() async {
    if (!_distSvc.isPlatformSupported) return;

    // Release any sounding MIDI note before switching modes.
    if (_lastMidiNoteOut >= 0) {
      _dispatchNoteOff(_lastMidiNoteOut);
      _lastMidiNoteOut = -1;
    }
    _stopCurrentNote();
    setState(() {
      _inputMode = _ThereminInputMode.camera;
      _camError = null;
      _camStarting = true;
      _orbPosition = null;
    });

    final error = await _distSvc.start();
    if (!mounted) return;

    setState(() {
      _camStarting = false;
      _camError = error;
    });
  }

  /// Switches back to touch-pad mode and stops the camera session.
  void _switchToPad() {
    // Release any sounding MIDI note before switching modes.
    if (_lastMidiNoteOut >= 0) {
      _dispatchNoteOff(_lastMidiNoteOut);
      _lastMidiNoteOut = -1;
    }
    _stopCurrentNote();
    _distSvc.stop();
    setState(() {
      _inputMode = _ThereminInputMode.touchPad;
      _camError = null;
      _camStarting = false;
      _orbPosition = null;
    });
  }

  // ─── Parameter controls ───────────────────────────────────────────────────

  /// Starts the pad on [note] (C2, C3, C4 or C5).
  void _setBaseNote(int note, RackState rack) {
    widget.plugin.state['baseNote'] = note.clamp(36, 72);
    _persist(rack);
  }

  /// Spans the pad over [octaves] octaves (1 to 4).
  void _setRange(int octaves, RackState rack) {
    widget.plugin.state['rangeOctaves'] = octaves.clamp(1, 4);
    _persist(rack);
  }

  /// Sets the vibrato depth (0–1) and sends it to the native synth, where
  /// it takes effect on the next audio frame.
  void _setVibrato(double depth, RackState rack) {
    final v = depth.clamp(0.0, 1.0);
    widget.plugin.state['vibrato'] = v;
    AudioInputFFI().thereminSetVibrato(v);
    _persist(rack);
  }

  /// Picks one of the four pad heights (S, M, L, XL).
  void _setPadHeight(int index, RackState rack) {
    widget.plugin.state['padHeightIdx'] = index.clamp(0, 3);
    _persist(rack);
  }

  /// After a setting changed: mirror it into the registry, mark the project
  /// changed and redraw.
  void _persist(RackState rack) {
    _syncToRegistry();
    rack.markDirty();
    setState(() {});
  }

  /// Index in [_kBaseNotes] of the octave the pad starts on (a base note
  /// set by a CC between two Cs picks the nearest).
  int get _baseOctaveIndex => ((_baseNote - 36) / 12).round().clamp(0, 3);

  /// Mirrors slot state into the [GFThereminPlugin] registry instance so that
  /// [getParameter] stays consistent with what is shown on screen.
  void _syncToRegistry() {
    final plugin = GFPluginRegistry.instance
        .findById('com.grooveforge.theremin') as GFThereminPlugin?;
    if (plugin == null) return;
    plugin.setParameter(
        GFThereminPlugin.paramBaseNote, (_baseNote - 36) / 36.0);
    plugin.setParameter(
        GFThereminPlugin.paramRange, (_rangeOctaves - 1) / 3.0);
    plugin.setParameter(GFThereminPlugin.paramVibrato, _vibrato);
  }

  // ─── MIDI FX chain ────────────────────────────────────────────────────────

  /// Runs a note through the MIDI FX this slot feeds, in the same order as
  /// every other source (see [RackState.applyMidiFxToNote]).
  ///
  /// A [velocity] of 0 is a note-off. With no MIDI FX the list holds the
  /// original event, so callers never need a special case.
  List<TimestampedMidiEvent> _applyMidiChain(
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

  // ─── MIDI OUT dispatch ────────────────────────────────────────────────────

  /// Converts a frequency in Hz to the nearest MIDI note number [0, 127].
  ///
  /// Inverse of the equal-temperament formula: A4 = 440 Hz = MIDI 69.
  /// Used to determine which MIDI note to emit when pitch crosses a semitone.
  int _hzToMidiNote(double hz) {
    if (hz <= 0) return 0;
    return (12.0 * (log(hz / 440.0) / log(2.0)) + 69.0)
        .round()
        .clamp(0, 127);
  }

  /// Sends a MIDI note-on to every slot connected to this plugin's MIDI OUT
  /// jack.  Mirrors the routing logic of [_RackSlotWidget._dispatchMidiNoteOn]
  /// so VST3 and FluidSynth targets are both handled correctly.
  void _dispatchNoteOn(int note, int velocity) {
    final cables = context
        .read<AudioGraph>()
        .connectionsFrom(widget.plugin.id)
        .where((c) => c.fromPort == AudioPortId.midiOut)
        .toList();
    if (cables.isEmpty) return;

    final engine = context.read<AudioEngine>();

    for (final cable in cables) {
      final target = context
          .read<RackState>()
          .plugins
          .where((p) => p.id == cable.toSlotId)
          .firstOrNull;
      if (target == null) continue;

      // Only instruments play notes; the MIDI Looper hears them itself.
      if (!context.read<RackState>().playsMidiNotes(target)) continue;

      final targetCh = (target.midiChannel - 1).clamp(0, 15);
      if (context.read<RackState>().takesNotesBySlot(target)) {
        context.read<RackState>().slotNoteOn(target.id, note, 127);
      } else {
        engine.playNote(channel: targetCh, key: note, velocity: velocity);
      }
    }
  }

  /// Sends a MIDI note-off to every slot connected to this plugin's MIDI OUT
  /// jack.  Mirrors [_dispatchNoteOn].
  void _dispatchNoteOff(int note) {
    final cables = context
        .read<AudioGraph>()
        .connectionsFrom(widget.plugin.id)
        .where((c) => c.fromPort == AudioPortId.midiOut)
        .toList();
    if (cables.isEmpty) return;

    final engine = context.read<AudioEngine>();

    for (final cable in cables) {
      final target = context
          .read<RackState>()
          .plugins
          .where((p) => p.id == cable.toSlotId)
          .firstOrNull;
      if (target == null) continue;

      // Only instruments play notes; the MIDI Looper hears them itself.
      if (!context.read<RackState>().playsMidiNotes(target)) continue;

      final targetCh = (target.midiChannel - 1).clamp(0, 15);
      if (context.read<RackState>().takesNotesBySlot(target)) {
        context.read<RackState>().slotNoteOff(target.id, note);
      } else {
        engine.stopNote(channel: targetCh, key: note);
      }
    }
  }

  /// Toggles the native synthesiser mute flag.
  ///
  /// When muted the built-in C oscillator stays silent but MIDI OUT events
  /// continue flowing to any connected instruments (GFK, VST3, Looper, etc.).
  void _toggleMute(RackState rack) {
    widget.plugin.state['muteSound'] = !_muteSound;
    // If active and now muted, silence the native oscillator immediately.
    if (_muteSound && _isPlaying) AudioInputFFI().thereminSetVolume(0.0);
    rack.markDirty();
    setState(() {});
  }

  // ─── Pitch / volume mapping ───────────────────────────────────────────────

  /// Converts a vertical pad position to a frequency in Hz.
  ///
  /// Y = 0 (top of pad) → highest note; Y = height → lowest note.
  /// This matches the theremin convention where raising the hand raises pitch.
  /// Uses equal-temperament formula: A4 = 440 Hz, MIDI 69.
  double _yToHz(double y, double height) {
    // t ∈ [0, 1]: 0 = bottom (low pitch), 1 = top (high pitch).
    final t = 1.0 - (y / height).clamp(0.0, 1.0);
    final semitones = t * _rangeOctaves * 12.0;
    return 440.0 *
        pow(2.0, ((_baseNote + semitones) - 69.0) / 12.0).toDouble();
  }

  /// Converts a horizontal pad position to a normalised volume value [0, 1].
  ///
  /// X = 0 (left) → silent; X = width (right) → full volume.
  double _xToVolNorm(double x, double width) =>
      (x / width).clamp(0.0, 1.0);

  // ─── Touch handlers (PAD mode only) ──────────────────────────────────────

  /// Called on every pointer-down/move to update pitch + volume.
  ///
  /// When MIDI FX are connected (arpeggiator, harmonizer, etc.), notes are
  /// routed through the FX chain at semitone boundaries and played via
  /// [AudioEngine.playNote] — which recognises the theremin channel mode and
  /// calls the native FFI.  When no FX are connected, the continuous Hz value
  /// is sent directly to the native C oscillator for smooth, glide-free pitch.
  void _onTouch(Offset position) {
    final hz = _yToHz(position.dy, _padSize.height);
    final vol = _xToVolNorm(position.dx, _padSize.width);
    final midiNote = _hzToMidiNote(hz);
    final velocity = (vol * 127).round().clamp(1, 127);

    // Native sound — skip when muted so the C oscillator stays silent.
    // When MIDI FX are connected, the engine's thereminMode branch handles
    // playback at semitone boundaries instead; continuous pitch is still sent
    // directly for smooth glide between discrete note changes.
    if (!_muteSound) {
      AudioInputFFI().thereminSetPitchHz(hz);
      AudioInputFFI().thereminSetVolume(vol);
    }

    // Route note changes through the MIDI FX chain (if connected) and to
    // MIDI OUT targets whenever the pitch crosses a semitone boundary.
    if (mounted && midiNote != _lastMidiNoteOut) {
      // Release previous note through FX chain.
      if (_lastMidiNoteOut >= 0) {
        final offEvents = _applyMidiChain(_lastMidiNoteOut, 0);
        final engine = context.read<AudioEngine>();
        final ch = (widget.plugin.midiChannel - 1).clamp(0, 15);
        for (final e in offEvents) {
          if (e.isNoteOff) {
            engine.stopNote(channel: ch, key: e.data1);
          } else if (e.isPitchBend) {
            engine.setPitchBend(channel: ch, value: e.pitchBendValue);
          }
        }
        _dispatchNoteOff(_lastMidiNoteOut);
      }

      // Play new note through FX chain.
      final onEvents = _applyMidiChain(midiNote, velocity);
      final engine = context.read<AudioEngine>();
      final ch = (widget.plugin.midiChannel - 1).clamp(0, 15);
      for (final e in onEvents) {
        if (e.isNoteOn) {
          engine.playNote(channel: ch, key: e.data1, velocity: e.data2);
        } else if (e.isPitchBend) {
          engine.setPitchBend(channel: ch, value: e.pitchBendValue);
        }
      }
      _dispatchNoteOn(midiNote, velocity);
      _lastMidiNoteOut = midiNote;
    }

    setState(() {
      _isPlaying = true;
      _orbPosition = position;
    });
  }

  /// Called when the finger lifts: fade native volume to zero and release MIDI.
  void _onRelease() {
    if (!_muteSound) AudioInputFFI().thereminSetVolume(0.0);
    if (mounted && _lastMidiNoteOut >= 0) {
      // Route note-off through MIDI FX chain.
      final offEvents = _applyMidiChain(_lastMidiNoteOut, 0);
      final engine = context.read<AudioEngine>();
      final ch = (widget.plugin.midiChannel - 1).clamp(0, 15);
      for (final e in offEvents) {
        if (e.isNoteOff) {
          engine.stopNote(channel: ch, key: e.data1);
        } else if (e.isPitchBend) {
          engine.setPitchBend(channel: ch, value: e.pitchBendValue);
        }
      }
      _dispatchNoteOff(_lastMidiNoteOut);
      _lastMidiNoteOut = -1;
    }
    setState(() {
      _isPlaying = false;
      _orbPosition = null;
    });
  }

  /// Stops the sounding note without a setState call.  Safe to call from
  /// [dispose] and mode-switch paths where rebuilding is undesirable.
  ///
  /// Does not dispatch MIDI — callers that have context should call
  /// [_dispatchNoteOff] themselves before calling this.
  void _stopCurrentNote() {
    if (!_isPlaying) return;
    AudioInputFFI().thereminSetVolume(0.0);
    _isPlaying = false;
  }

  // ─── Build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final rack = context.read<RackState>();
    final solfege = context.select<AudioEngine, bool>(
      (e) => e.notationFormat.value.toLowerCase() == 'solfege',
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 10),
      child: GFModulePanel(
        memoryKey: widget.plugin,
        fineTuningLabel: l10n.gfpaPanelFineTuning,
        // A phone keeps the pad above its tabs: it is the instrument.
        narrowHeader: (_) => LayoutBuilder(
          builder: (context, c) => _buildPad(c.maxWidth, solfege, l10n),
        ),
        cards: [
          _padCard(solfege, l10n),
          _soundCard(rack, solfege, l10n),
          _inputCard(rack, l10n),
          if (_ccCard(l10n) case final cc?) cc,
        ],
      ),
    );
  }

  // ── Cards ─────────────────────────────────────────────────────────────────

  /// Pad: the playing surface, on a wide screen (a phone shows it above its
  /// tabs instead).
  GFPanelCard _padCard(bool solfege, AppLocalizations l10n) {
    return GFPanelCard(
      id: 'pad',
      title: l10n.thereminPadCard,
      blocks: (m, _) => [
        if (m.wide)
          GFPanelBlock(
            minWidth: _kPadBlockWidth,
            builder: (context, width) => _buildPad(width, solfege, l10n),
          ),
      ],
    );
  }

  /// Sound: where the pad starts, how many octaves it spans, the vibrato.
  GFPanelCard _soundCard(
    RackState rack,
    bool solfege,
    AppLocalizations l10n,
  ) {
    return GFPanelCard(
      id: 'sound',
      title: l10n.thereminSoundCard,
      blocks: (m, _) {
        final start = GFSegmentedChoice(
          label: l10n.thereminLowestOctave,
          options: [
            for (final note in _kBaseNotes)
              autotuneNoteName(note, solfege: solfege),
          ],
          selectedIndex: _baseOctaveIndex,
          segmentHeight: m.segmentHeight,
          onChanged: (i) => _setBaseNote(_kBaseNotes[i], rack),
        );
        final range = GFSegmentedChoice(
          label: l10n.thereminRangeLabel,
          options: [for (var o = 1; o <= 4; o++) l10n.octaveCountShort(o)],
          selectedIndex: _rangeOctaves - 1,
          segmentHeight: m.segmentHeight,
          onChanged: (i) => _setRange(i + 1, rack),
        );
        final vibrato = _vibratoKnob(rack, m, l10n);
        // A phone puts the vibrato beside the range rather than on a row
        // of its own; a wide screen gives it its own block.
        return [
          GFPanelBlock(
            minWidth: 300,
            builder: (context, _) => _parts(m, [
              start,
              if (m.wide)
                range
              else
                Row(
                  children: [
                    Expanded(child: range),
                    const SizedBox(width: 12),
                    vibrato,
                  ],
                ),
            ]),
          ),
          if (m.wide)
            GFPanelBlock(
              index: 1,
              minWidth: m.knobCellWidth + 20,
              builder: (context, _) => Center(child: vibrato),
            ),
        ];
      },
    );
  }

  /// The vibrato depth, Off at zero.
  Widget _vibratoKnob(
    RackState rack,
    GFPanelMetrics m,
    AppLocalizations l10n,
  ) {
    return RotaryKnob(
      value: _vibrato,
      label: l10n.thereminVibratoLabel,
      valueLabel:
          _vibrato <= 0 ? l10n.vocoderOff : '${(_vibrato * 100).round()} %',
      size: m.knob,
      labelFontSize: m.labelFont,
      valueFontSize: m.valueFont,
      zoomOnDrag: false,
      onChanged: (v) => _setVibrato(v, rack),
    );
  }

  /// Input, under fine tuning: touch or camera, the built-in sound on or
  /// off, and the pad's height.
  GFPanelCard _inputCard(RackState rack, AppLocalizations l10n) {
    final isPad = _inputMode == _ThereminInputMode.touchPad;
    final camSupported = _distSvc.isPlatformSupported;
    return GFPanelCard(
      id: 'input',
      title: l10n.thereminInputCard,
      zone: GFPanelZone.fine,
      blocks: (m, _) => [
        GFPanelBlock(
          minWidth: 300,
          builder: (context, _) => _parts(m, [
            if (camSupported) ...[
              GFSegmentedChoice(
                label: '',
                options: [l10n.thereminInputTouch, l10n.thereminInputCamera],
                selectedIndex: isPad ? 0 : 1,
                segmentHeight: m.segmentHeight,
                onChanged: (i) => i == 0 ? _switchToPad() : _switchToCamera(),
              ),
              _caption(
                m,
                isPad
                    ? l10n.thereminInputTouchCaption
                    : l10n.thereminInputCameraCaption,
              ),
            ] else
              _caption(m, l10n.thereminInputTouchCaption),
            GFPadToggle(
              value: _muteSound,
              label: l10n.thereminMuteSound,
              caption: l10n.thereminMuteSoundCaption,
              minHeight: m.padHeight,
              onChanged: (_) => _toggleMute(rack),
            ),
            GFSegmentedChoice(
              label: l10n.thereminPadHeightLabel,
              options: _kPadHeightLabels,
              selectedIndex: _padHeightIdx,
              segmentHeight: m.segmentHeight,
              onChanged: (i) => _setPadHeight(i, rack),
            ),
          ]),
        ),
      ],
    );
  }

  /// MIDI controller: the theremin's CCs, named as the panel names them.
  GFPanelCard? _ccCard(AppLocalizations l10n) => slotCcCard(
        slotId: widget.plugin.id,
        registryId: widget.plugin.pluginId,
        slotName: widget.plugin.shownName,
        title: l10n.ccCardTitle,
        caption: l10n.ccCardCaption,
        labels: {
          'vibrato': l10n.thereminVibratoLabel,
          'base_note': l10n.thereminLowestOctave,
          'range': l10n.thereminRangeLabel,
        },
      );

  // ── The pad ───────────────────────────────────────────────────────────────

  /// The playing surface, [width] wide and as tall as the chosen preset:
  /// pointer events drive pitch (up) and volume (right); in camera mode
  /// the status overlay sits on top.
  Widget _buildPad(double width, bool solfege, AppLocalizations l10n) {
    final engine = context.read<AudioEngine>();
    // Read by the camera listener to place the orb.
    _padSize = Size(width, _padPixelHeight);
    final orb = _orbPosition;
    final readout = orb == null ? null : _readout(orb.dy, solfege, l10n);
    // Raw pointer events: on pointer-down the engine flips the rack list
    // to NeverScrollableScrollPhysics (as the virtual piano does), so the
    // rack does not scroll on Android while the pad is played.
    return SizedBox(
      width: width,
      height: _padPixelHeight,
      child: Listener(
        onPointerDown: (e) {
          engine.updateGestureState(true);
          if (_inputMode == _ThereminInputMode.touchPad) {
            _onTouch(e.localPosition);
          }
        },
        onPointerMove: (e) {
          if (_inputMode == _ThereminInputMode.touchPad) {
            _onTouch(e.localPosition);
          }
        },
        onPointerUp: (_) {
          engine.updateGestureState(false);
          if (_inputMode == _ThereminInputMode.touchPad) _onRelease();
        },
        onPointerCancel: (_) {
          engine.updateGestureState(false);
          if (_inputMode == _ThereminInputMode.touchPad) _onRelease();
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            _ThereminPad(
              orbPosition: orb,
              baseNote: _baseNote,
              rangeOctaves: _rangeOctaves,
              solfege: solfege,
              readout: readout,
            ),
            if (_inputMode == _ThereminInputMode.camera)
              _CamStatusOverlay(
                isStarting: _camStarting,
                errorCode: _camError,
                isPlaying: orb != null,
                previewFrame: _distSvc.previewFrame.value,
                l10n: l10n,
              ),
          ],
        ),
      ),
    );
  }

  /// "A4 · 440 Hz": the note nearest the pitch at height [y], and the
  /// pitch itself.
  String _readout(double y, bool solfege, AppLocalizations l10n) {
    final hz = _yToHz(y, _padSize.height);
    return l10n.thereminNoteReadout(
      autotuneNoteName(_hzToMidiNote(hz), solfege: solfege),
      hz.round(),
    );
  }

  // ── Building blocks ───────────────────────────────────────────────────────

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

/// Minimum width of the pad's block on a wide screen.
const double _kPadBlockWidth = 420;

/// The notes the pad can start on: C2 to C5, one octave apart.
const List<int> _kBaseNotes = [36, 48, 60, 72];

// ─── Camera status overlay ────────────────────────────────────────────────────

/// Overlay drawn on top of the theremin pad while in camera mode.
///
/// Three states:
///   • **Starting** — shows a circular progress indicator while the native
///     camera session is starting.
///   • **Error**    — shows a camera-off icon and a localised error message.
///   • **Active**   — shows a small "CAM" badge in the top-right corner.
///     When [isPlaying] is false (hand out of range) an additional hint text
///     is shown in the centre so the user knows what to do.
class _CamStatusOverlay extends StatelessWidget {
  final bool isStarting;
  final String? errorCode;

  /// True when the orb is visible (a note is sounding), false when silent.
  final bool isPlaying;

  /// Latest JPEG thumbnail from the camera preview channel, or null if not yet received.
  final Uint8List? previewFrame;

  final AppLocalizations l10n;

  const _CamStatusOverlay({
    required this.isStarting,
    required this.errorCode,
    required this.isPlaying,
    required this.previewFrame,
    required this.l10n,
  });

  @override
  Widget build(BuildContext context) {
    if (isStarting) return _buildStarting();
    if (errorCode != null) return _buildError();
    return _buildActive();
  }

  /// Centred spinner shown while [ThereminDistanceService.start] is awaiting.
  Widget _buildStarting() {
    return const Center(
      child: SizedBox(
        width: 24,
        height: 24,
        child: CircularProgressIndicator(
          strokeWidth: 2,
          color: Colors.purpleAccent,
        ),
      ),
    );
  }

  /// Semi-transparent overlay with a camera-off icon and a localised message.
  Widget _buildError() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.videocam_off, color: Colors.white38, size: 24),
              const SizedBox(height: 8),
              Text(
                _errorMessage(),
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white54, fontSize: 10),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Small CAM badge in the top-right, plus a centre hint when silent.
  Widget _buildActive() {
    return Stack(
      children: [
        // Semi-transparent camera preview (updated at ≈ 5 fps).
        // Opacity 0.35 so the glowing orb remains the visual focus.
        if (previewFrame != null)
          Positioned.fill(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(7),
              child: Opacity(
                opacity: 0.35,
                child: Image.memory(
                  previewFrame!,
                  fit: BoxFit.cover,
                  gaplessPlayback: true, // prevents flicker between frames
                ),
              ),
            ),
          ),

        // "CAM" badge — always visible so users know which mode is active.
        Positioned(
          top: 6,
          right: 6,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.purpleAccent.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                color: Colors.purpleAccent.withValues(alpha: 0.45),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.videocam,
                  size: 9,
                  color: Colors.purpleAccent.withValues(alpha: 0.8),
                ),
                const SizedBox(width: 3),
                Text(
                  l10n.thereminModeCam,
                  style: TextStyle(
                    fontSize: 8,
                    letterSpacing: 1,
                    fontWeight: FontWeight.bold,
                    color: Colors.purpleAccent.withValues(alpha: 0.8),
                  ),
                ),
              ],
            ),
          ),
        ),

        // Hint text: visible only when no note is sounding.
        if (!isPlaying)
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text(
                l10n.thereminCamHint,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Color(0x33FFFFFF),
                  fontSize: 10,
                ),
              ),
            ),
          ),
      ],
    );
  }

  /// Maps an error code returned by [ThereminDistanceService.start] to a
  /// localised message string.
  String _errorMessage() {
    switch (errorCode) {
      case 'NO_PERMISSION':
        return l10n.thereminCamErrNoPermission;
      case 'NO_CAMERA':
        return l10n.thereminCamErrNoCamera;
      case 'FIXED_FOCUS':
        return l10n.thereminCamErrFixedFocus;
      case 'CONFIG_ERROR':
        return l10n.thereminCamErrConfigError;
      case 'PLATFORM_UNSUPPORTED':
        return l10n.thereminCamErrUnsupported;
      default:
        return l10n.thereminCamErrConfigError;
    }
  }
}

// ─── Touch pad ────────────────────────────────────────────────────────────────

/// The main theremin playing surface: a dark gradient pad with a floating
/// glowing orb at the active position (touch or camera-driven).
class _ThereminPad extends StatelessWidget {
  final Offset? orbPosition;
  final int baseNote;
  final int rangeOctaves;

  /// Whether the octave lines are named in solfège (Do3) or letters (C4).
  final bool solfege;

  /// The note and pitch being played ("A4 · 440 Hz"), or null in silence.
  final String? readout;

  const _ThereminPad({
    required this.orbPosition,
    required this.baseNote,
    required this.rangeOctaves,
    required this.solfege,
    required this.readout,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          // ── Background gradient ──────────────────────────────────────────
          // Deep blue at the bottom (low pitch) → violet at the top (high pitch),
          // evoking the electromagnetic field around a real theremin antenna.
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [
                  Color(0xFF050510),
                  Color(0xFF120A22),
                  Color(0xFF1E083A),
                ],
              ),
              border: Border.fromBorderSide(
                BorderSide(color: Color(0xFF3A1A5A), width: 1),
              ),
              borderRadius: BorderRadius.all(Radius.circular(8)),
            ),
          ),

          // ── Octave lines: where each C sits, so a player can aim ───────
          Positioned.fill(
            child: CustomPaint(
              painter: _OctaveLinesPainter(octaves: rangeOctaves),
            ),
          ),
          for (var o = 0; o <= rangeOctaves; o++)
            Align(
              // Octave o sits o/range of the way up the pad.
              alignment: Alignment(-1, 1 - 2 * o / rangeOctaves),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  6,
                  o == rangeOctaves ? 3 : 0,
                  0,
                  o == 0 ? 3 : 0,
                ),
                child: Text(
                  autotuneNoteName(baseNote + 12 * o, solfege: solfege),
                  style: const TextStyle(
                    color: Color(0x66FFFFFF),
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          Positioned(
            right: 8,
            bottom: 4,
            child: Text(
              l10n.thereminPadVolume,
              style: const TextStyle(color: Color(0x44FFFFFF), fontSize: 10),
            ),
          ),
          // ── What is sounding ───────────────────────────────────────────
          if (readout != null)
            Positioned(
              right: 8,
              top: 6,
              child: Text(
                readout!,
                style: const TextStyle(
                  color: Color(0xDDE9D5FF),
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ),

          // ── Glowing orb ──────────────────────────────────────────────────
          // Appears while a note is sounding (in both PAD and CAM modes).
          if (orbPosition != null)
            Positioned(
              // Centre the 48 × 48 orb on the active position.
              left: orbPosition!.dx - 24,
              top: orbPosition!.dy - 24,
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  // Inner core: bright white-purple.
                  gradient: RadialGradient(
                    colors: [
                      Colors.white.withValues(alpha: 0.9),
                      Colors.purpleAccent.withValues(alpha: 0.7),
                      Colors.purpleAccent.withValues(alpha: 0.0),
                    ],
                    stops: const [0.0, 0.4, 1.0],
                  ),
                  boxShadow: [
                    // Outer glow — wide spread for the theremin field effect.
                    BoxShadow(
                      color: Colors.purpleAccent.withValues(alpha: 0.6),
                      blurRadius: 32,
                      spreadRadius: 12,
                    ),
                    // Inner sharp glow for a bright core.
                    BoxShadow(
                      color: Colors.white.withValues(alpha: 0.5),
                      blurRadius: 8,
                      spreadRadius: 2,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Thin horizontal lines across the pad, one per octave of its range.
class _OctaveLinesPainter extends CustomPainter {
  /// Octaves the pad spans: [octaves] + 1 lines, bottom and top included
  /// (those two are hidden by the pad's border).
  final int octaves;

  _OctaveLinesPainter({required this.octaves});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0x22FFFFFF)
      ..strokeWidth = 1;
    for (var o = 1; o < octaves; o++) {
      final y = size.height * (1 - o / octaves);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(_OctaveLinesPainter old) => old.octaves != octaves;
}
