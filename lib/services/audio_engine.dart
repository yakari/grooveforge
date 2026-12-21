import 'dart:io';
import 'dart:async';
import 'dart:math' show min, pow;
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:flutter_midi_pro/flutter_midi_pro.dart';
import 'package:flutter_midi_command/flutter_midi_command.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:grooveforge/services/cc_mapping_service.dart';
import '../services/sf2_parser.dart';
import 'package:audio_session/audio_session.dart';
import 'package:grooveforge/constants/soundfont_sentinels.dart';
import 'package:grooveforge/models/chord_detector.dart';
import 'package:grooveforge/models/engine_toast.dart';
import 'package:grooveforge/models/gm_instruments.dart';
import 'package:grooveforge/models/keyboard_display_config.dart';
import 'package:grooveforge/models/usb_direct_output_status.dart';
import 'package:grooveforge/services/audio_input_ffi.dart';
import 'package:grooveforge/services/live_input_feedback_guard.dart';
import 'package:grooveforge/plugins/gf_stylophone_plugin.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';
import 'package:permission_handler/permission_handler.dart';

/// File name of the bundled default soundfont, as extracted into the app's
/// soundfont folder on first launch.
const String kDefaultSoundfontFileName = 'default_soundfont.sf2';

/// Legacy [ChannelState.soundfontPath] value of a channel that a Vocoder slot
/// used to occupy. Vocoders now take notes by cable and no longer own a
/// channel; the value is only recognised so old saved state can be migrated.
const String legacyVocoderMode = 'vocoderMode';

/// Sentinel value for [ChannelState.soundfontPath] indicating that this MIDI
/// channel drives the native C Stylophone oscillator (square/saw/sine/triangle)
/// instead of a FluidSynth soundfont.
const String stylophoneMode = 'stylophoneMode';

/// Sentinel value for [ChannelState.soundfontPath] indicating that this MIDI
/// channel drives the native C Theremin oscillator (sine + 3rd harmonic with
/// portamento and vibrato) instead of a FluidSynth soundfont.
const String thereminMode = 'thereminMode';

/// Sentinel value for [ChannelState.soundfontPath] indicating that this MIDI
/// channel plays a native pool instrument instead of a FluidSynth soundfont:
/// a Riff guitar (`com.grooveforge.riff`), a modelled electric guitar, or a
/// Chip (`com.grooveforge.chip`), one channel of a vintage sound chip. The
/// name dates from Riff and is kept because projects save it.
///
/// Both are per rack slot rather than global singletons, so the engine does
/// not call them directly: it hands the events to [AudioEngine.riffSink],
/// which finds the instrument playing on the channel.
const String riffMode = 'riffMode';

/// Receives the MIDI the engine routes to channels in [riffMode].
///
/// Implemented by the rack, which knows which Riff or Chip slot sits on which
/// channel. Called on the hot path: implementations must not block.
abstract class RiffMidiSink {
  /// A note picked on 0-based [channel].
  void riffNoteOn(int channel, int note, int velocity);

  /// A note released on [channel].
  void riffNoteOff(int channel, int note);

  /// Pitch bend in [-1, 1] on [channel].
  void riffPitchBend(int channel, double bend);

  /// A MIDI controller on [channel].
  void riffControlChange(int channel, int controller, int value);

  /// Retunes the guitars on [channel] for a microtonal scale: 128 cents
  /// offsets from equal temperament, or null for equal temperament.
  void riffSetTuning(int channel, Float64List? centsOffsets);
}

/// A step of the startup sequence shown on the splash screen.
///
/// The engine has no [BuildContext], so it reports *which* step it is on and
/// the splash screen turns that into localized text.
enum EngineInitStep {
  /// Audio engine construction, before anything is loaded.
  startingEngine,

  /// Reading saved preferences from disk.
  loadingPreferences,

  /// Asking the OS for the permissions the app needs (Android).
  checkingPermissions,

  /// Launching the FluidSynth synthesizer backend (Linux).
  startingFluidSynth,

  /// Reapplying the saved channel state (soundfonts, patches).
  restoringState,

  /// Making sure the soundfonts bundled with the app are available.
  checkingSoundfonts,

  /// Copying the bundled default soundfont out of the app assets.
  extractingSoundfont,

  /// Rebuilding the rack from the saved project.
  restoringRack,

  /// Loading one VST3 plugin; its name is in [EngineInitStatus.detail].
  loadingPlugin,

  /// Startup finished.
  ready,
}

/// Snapshot of the startup progress published through
/// [AudioEngine.initStatus]: the current [step] plus an optional untranslated
/// [detail] (a plugin name) that the localized message embeds.
class EngineInitStatus {
  /// Which startup step is running.
  final EngineInitStep step;

  /// Extra data for the message, such as the plugin being loaded.
  final String? detail;

  /// Creates a status for [step], with an optional [detail].
  const EngineInitStatus(this.step, [this.detail]);
}

/// A single GFPA-managed jam connection.
///
/// Multiple entries with different
/// [followerCh] values are supported — one per configured (master, target) pair
/// across all active GFPA Jam Mode slots.
class GFpaJamEntry {
  const GFpaJamEntry({
    required this.masterCh,
    required this.followerCh,
    required this.scaleType,
    required this.bassNoteMode,
    this.bpmLockBeats = 0,
    this.fromSong = false,
  });

  /// 0-indexed master MIDI channel (chord/bass detection source); -1 when
  /// the entry follows the song's chord grid ([fromSong]).
  final int masterCh;

  /// Whether the scale follows the chord written in the song's chord grid
  /// at the transport position ([AudioEngine.songChord]) instead of the
  /// chord played on a master channel.
  final bool fromSong;

  /// 0-indexed follower MIDI channel (notes are snapped here).
  final int followerCh;

  final ScaleType scaleType;

  /// When true, uses the lowest active note on [masterCh] as the scale root
  /// instead of the chord-based detection.
  final bool bassNoteMode;

  /// Number of beats per scale-lock window. 0 = off (real-time), 1 = every
  /// beat, 2 = every 2 beats, 4 = every bar (4/4). The scale only updates
  /// when the elapsed wall-clock time since the last update exceeds one window.
  final int bpmLockBeats;
}

enum ScaleType {
  standard,
  jazz,
  blues,
  rock,
  asiatic,
  oriental,
  classical,
  pentatonic,
  dorian,
  mixolydian,
  harmonicMinor,
  melodicMinor,
  wholeTone,
  diminished,
}


enum GestureAction { none, pitchBend, vibrato, glissando }

/// What one Xen slot publishes about one MIDI channel it drives.
///
/// Carries the two halves of the module separately, because the player can
/// patch them separately: a channel may be scale-locked without being
/// retuned, retuned without being locked, or both.
class XenChannelLock {
  /// Keys the scale allows, or empty when nothing is constrained — the snap
  /// stage is off, or the scale covers every key (a temperament, slendro).
  final Set<int> allowedPitchClasses;

  /// Cent deviation of each detuned pitch class, for the piano's markers.
  /// Empty when the tune stage is off or the scale is equal-tempered.
  final Map<int, double> centsByPitchClass;

  /// Tonic of the scale, so the piano can mark it the way Jam Mode does.
  final int rootPitchClass;

  const XenChannelLock({
    required this.allowedPitchClasses,
    required this.centsByPitchClass,
    required this.rootPitchClass,
  });

  @override
  bool operator ==(Object other) =>
      other is XenChannelLock &&
      other.rootPitchClass == rootPitchClass &&
      setEquals(other.allowedPitchClasses, allowedPitchClasses) &&
      mapEquals(other.centsByPitchClass, centsByPitchClass);

  @override
  int get hashCode => Object.hash(
        rootPitchClass,
        Object.hashAllUnordered(allowedPitchClasses),
        Object.hashAllUnordered(centsByPitchClass.keys),
      );
}

/// Represents the current configuration and playback state for a single MIDI channel.
///
/// Holds the selected soundfont, bank, and program, as well as real-time performance
/// data like active notes, the last detected chord, and scale locking settings.
class ChannelState {
  /// Absolute path to the currently assigned Soundfont file. Null if none is loaded.
  String? soundfontPath;

  /// Currently assigned MIDI program (instrument patch), 0-127.
  int program = 0;

  /// Currently assigned MIDI bank (0 for Standard GM).
  int bank = 0;

  /// Set of physical keys currently being held down on this channel.
  final ValueNotifier<Set<int>> activeNotes = ValueNotifier({});

  /// The most recent intelligently identified chord configuration, used to derive scales.
  final ValueNotifier<ChordMatch?> lastChord = ValueNotifier(null);

  /// (Classic Mode) Whether this specific channel is frozen to its current scale.
  final ValueNotifier<bool> isScaleLocked = ValueNotifier(false);

  /// (Classic Mode) The specific scale degree template applied to this channel.
  final ValueNotifier<ScaleType> currentScaleType = ValueNotifier(
    ScaleType.standard,
  );

  /// Tracks shifted notes during snapping (Physical Key pressed -> Logical Note playing).
  /// This ensures that releasing the physical key sends a note-off for the shifted pitch.
  final Map<int, int> activeKeyMappings = {};

  /// Maps Logical Note -> Physical Key currently driving it.
  /// Resolves conflicts if two distinct physical keys snap to the exact same pitch.
  final Map<int, int> snappedKeyOwners = {};

  /// A visual reference set of pitch classes (0-11) allowed in the current active scale.
  final ValueNotifier<Set<int>?> validPitchClasses = ValueNotifier(null);

  /// Whether this channel is currently muted.
  ///
  /// When true, [AudioEngine.playNote] skips audio emission but still tracks
  /// UI state (active notes, chord detection). Note-off always goes through
  /// to prevent stuck notes when unmuting.
  final ValueNotifier<bool> isMuted = ValueNotifier(false);

  ChannelState();

  Map<String, dynamic> toJson() => {
    'soundfontPath': soundfontPath,
    'program': program,
    'bank': bank,
  };

  factory ChannelState.fromJson(Map<String, dynamic> json) =>
      ChannelState()
        ..soundfontPath = json['soundfontPath']
        ..program = json['program'] ?? 0
        ..bank = json['bank'] ?? 0;
}

/// The core service managing MIDI routing, audio synthesis, and intelligent playback features.
///
/// [AudioEngine] acts as the central hub of GrooveForge, initializing the appropriate
/// synthesizer backend (FluidSynth on Linux, flutter_midi_pro on mobile), managing soundfonts,
/// processing incoming MIDI events, and handling advanced features like Smart Jam Mode
/// and scale synchronization across multiple channels.
class AudioEngine extends ChangeNotifier {
  /// Where MIDI for [riffMode] channels goes; set by the rack. Null until a
  /// rack exists (tests, early startup), when Riff channels stay silent.
  RiffMidiSink? riffSink;

  /// The synthesizer library used for rendering audio on Mobile/macOS.
  final MidiPro _midiPro = MidiPro();
  bool _isInitialized = false;

  /// Current startup step, shown (localized) by the splash screen.
  final ValueNotifier<EngineInitStatus> initStatus = ValueNotifier(
    const EngineInitStatus(EngineInitStep.startingEngine),
  );

  final List<String> loadedSoundfonts = [];
  final Map<String, int> _sfPathToIdMobile = {};
  final Map<String, int> _sfPathToIdLinux = {};

  /// Maps MIDI channel (0–15) → dedicated FluidSynth sfId on Android.
  ///
  /// Every channel in [_synthChannels] gets its own FluidSynth instance (see
  /// [setAndroidSynthChannels]). This is what lets GFPA effects be applied
  /// per slot (per bus slot) without bleeding into other slots that share the
  /// same soundfont file.
  final Map<int, int> _channelSlotSfId = {};

  /// Maps MIDI channel (0–15) → the soundfont path that the dedicated synth
  /// in [_channelSlotSfId] was created with.  Used to detect when the user
  /// switches a keyboard slot to a different soundfont — the old synth must be
  /// torn down and a new one created because each FluidSynth instance is bound
  /// to a single .sf2 file.
  final Map<int, String> _channelSlotSfPath = {};

  /// MIDI channels (0–15) the rack wants a dedicated synth on, Android only:
  /// those of every GF Keyboard and Drum Generator slot. Set by
  /// [setAndroidSynthChannels].
  Set<int> _synthChannels = const {};

  /// Tail of the queue that serialises every dedicated-synth change (see
  /// [_enqueueChannelSynthJob]).
  Future<void> _channelSynthQueue = Future<void>.value();

  /// Bumped whenever a channel's dedicated synth is created or released, so
  /// the rack can re-register GFPA insert chains under the new bus slot id.
  final ValueNotifier<int> channelSynthsRevision = ValueNotifier(0);

  final Map<String, Map<int, Map<int, String>>> sf2Presets = {};
  final List<ChannelState> channels = List.generate(16, (i) => ChannelState());

  /// Bumped whenever any channel's held notes change.
  ///
  /// Listen to this rather than to `channels[i].activeNotes` when the listener
  /// outlives a project load. Restoring a project *replaces* the ChannelState
  /// objects (see the assignments in this file), so a listener attached to one
  /// of their notifiers at startup is silently orphaned the moment a project
  /// is opened: the engine goes on writing notes to the new objects and the
  /// listener never hears another one. This notifier belongs to the engine and
  /// is never replaced, so it cannot be orphaned that way.
  final ValueNotifier<int> activeNotesRevision = ValueNotifier(0);

  CcMappingService? ccMappingService;

  /// Android SDK version (e.g. 28 for Pie, 34 for Android 14).
  /// Populated once during [init]; 0 on non-Android platforms.
  /// Used to gate features that require a minimum API level (e.g. AAudio
  /// `setDeviceId()` needs API 28+).
  int androidSdkVersion = 0;

  /// Toast messages for the rack screen to show as snackbars.
  ///
  /// Typed rather than plain text because the engine has no `BuildContext`
  /// to pick the player's language: the rack screen localizes each message
  /// with [EngineToast.localize] when it displays it.
  final ValueNotifier<EngineToast?> toastNotifier = ValueNotifier(null);

  /// Incremented every time Android reports audio devices plugged or
  /// unplugged. Anything showing a device list listens to it to refresh.
  final ValueNotifier<int> audioDevicesRevision = ValueNotifier<int>(0);

  /// True while the microphone chosen in Preferences is unplugged (Android).
  ///
  /// Capture is then stopped and blocked instead of falling back to the phone's
  /// own mic, which would put a live mic next to the phone speaker. The choice
  /// is kept: when the same device comes back it is reselected automatically.
  final ValueNotifier<bool> inputDeviceDisconnected = ValueNotifier<bool>(false);

  /// Identity of the chosen input that survives reconnection: Android gives a
  /// replugged device a new id, but its type and product name stay the same.
  /// Persisted, so the choice also survives a restart. Null for "default".
  String? _inputDeviceKey;
  final ValueNotifier<int> stateNotifier = ValueNotifier(0);

  final ValueNotifier<bool> dragToPlay = ValueNotifier<bool>(true);
  // Gestures
  final verticalGestureAction = ValueNotifier<GestureAction>(
    GestureAction.vibrato,
  );
  final horizontalGestureAction = ValueNotifier<GestureAction>(
    GestureAction.glissando,
  );
  final ValueNotifier<bool> isGestureInProgress = ValueNotifier<bool>(false);
  int _activeGestureCount = 0;

  void updateGestureState(bool interacting) {
    if (interacting) {
      _activeGestureCount++;
    } else {
      _activeGestureCount--;
    }
    isGestureInProgress.value = _activeGestureCount > 0;
  }

  final ValueNotifier<int> aftertouchDestCc = ValueNotifier<int>(1);
  final ValueNotifier<bool> autoScrollEnabled = ValueNotifier<bool>(false);

  /// Whether the rack folds into one row per module while a module is being
  /// moved. Off by default: the held module turns see-through and a purple
  /// zone shows where it will land, with every panel at full size.
  final ValueNotifier<bool> collapseRackWhileDragging = ValueNotifier<bool>(false);

  /// Whether the patch view routes its cables in lanes beside the panels
  /// (a wiring diagram) instead of letting them hang between the jacks.
  /// Off by default: hanging cables read more naturally on a small rack.
  final ValueNotifier<bool> patchCablesInLanes = ValueNotifier<bool>(false);

  final ValueNotifier<int> pianoKeysToShow = ValueNotifier<int>(22); // 22 white keys = 37 total keys (3 octaves)

  /// Velocity of the notes played on the on-screen keys, or 0 to read it
  /// from where the finger lands on the key (see [VirtualPiano]).
  ///
  /// A fixed value suits a phone held in the hand, where the touch position
  /// is not a deliberate gesture; position suits a tablet on a stand.
  final ValueNotifier<int> pianoVelocity = ValueNotifier<int>(0);

  /// White keys the looper's play strip shows at once (15, 22, 29 or 52,
  /// as a GF Keyboard's), or 0 to follow [pianoKeysToShow].
  final ValueNotifier<int> playStripKeysToShow = ValueNotifier<int>(0);

  /// Height of the looper's play strip's keys, as a GF Keyboard's.
  final ValueNotifier<KeyHeightOption> playStripKeyHeight =
      ValueNotifier<KeyHeightOption>(KeyHeightOption.normal);

  /// What sliding a finger up and down a key of the looper's play strip
  /// does (pitch bend, vibrato), or null to follow [verticalGestureAction],
  /// as a GF Keyboard's override.
  final ValueNotifier<GestureAction?> playStripVerticalAction =
      ValueNotifier<GestureAction?>(null);

  /// What sliding a finger across the play strip's keys does (pitch bend,
  /// vibrato, glissando), or null to follow [horizontalGestureAction].
  final ValueNotifier<GestureAction?> playStripHorizontalAction =
      ValueNotifier<GestureAction?>(null);
  final ValueNotifier<String> notationFormat = ValueNotifier<String>('Standard');
  final ValueNotifier<String?> lastSeenVersion = ValueNotifier(null);

  Future<void> markWelcomeAsSeen(String version) async {
    lastSeenVersion.value = version;
    await _saveState();
  }

  /// Callbacks injected by [RackState] so the engine can read transport state
  /// without a hard dependency on [TransportEngine].
  double Function() bpmProvider = () => 120.0;
  bool Function() isPlayingProvider = () => false;

  /// Called by [_handleSystemCommand] when a looper system action CC fires.
  ///
  /// Set by [RackScreen] so that looper engine calls can be dispatched from the
  /// audio MIDI pipeline without creating a hard dependency on [LooperEngine].
  /// Arguments: the system action code (1009-1013) and the CC value (0-127).
  void Function(int actionCode, int ccValue)? onLooperSystemAction;

  /// Called for every note a channel actually sounds, with the pitch heard:
  /// after MIDI FX (the caller already ran them) and after Xen, scale lock
  /// and Jam Mode snapping. Note-offs report the pitch that was released.
  ///
  /// This is where the MIDI Looper listens: [RackState] turns the channel
  /// into the instrument slot that owns it. Every way of playing an
  /// instrument (hardware controller, on-screen keys, theremin, stylophone,
  /// arpeggiator) ends here, so they are all recorded the same way. Calls
  /// made with `recordable: false` (drums, loop playback) are not reported.
  ///
  /// Runs synchronously on the note path: keep the handler allocation-light.
  void Function(int channel, bool isNoteOn, int key, int velocity)?
      onNoteVoiced;

  /// Callback for audio looper CC actions (1015 = loop button, 1016 = stop).
  void Function(int actionCode, int ccValue)? onAudioLooperSystemAction;

  /// Callback for slot-addressed CC parameter control.
  ///
  /// Wired by [RackScreen] to [RackState.handleSlotParamCc]. `directValue`
  /// carries the value a [CcParamMode.direct] mapping should recall (a scale
  /// id, say) and is null for every other mode.
  void Function(
    String slotId,
    String paramKey,
    CcParamMode mode,
    int ccValue,
    String? directValue,
  )? onSlotParamCc;

  /// Callback for channel-swap macro.
  /// Wired by [RackScreen] to [RackState.swapSlots].
  void Function(String slotIdA, String slotIdB, bool swapCables)?
      onSwapSlots;

  /// Callback for transport CC actions (play/stop, tap tempo, metronome).
  /// Wired by [RackScreen] to [TransportEngine].
  void Function(TransportAction action, int ccValue)? onTransportCc;

  /// Callback for global CC actions (system volume).
  void Function(GlobalAction action, int ccValue)? onGlobalCc;

  final ValueNotifier<int> vocoderInputDeviceIndex = ValueNotifier<int>(-1);
  final ValueNotifier<int> vocoderInputAndroidDeviceId = ValueNotifier<int>(-1);
  final ValueNotifier<int> vocoderOutputAndroidDeviceId = ValueNotifier<int>(
    -1,
  );

  /// Whether the optional direct USB output is enabled (Android only).
  ///
  /// Android plays to one USB audio device at a time, so a USB microphone
  /// plugged next to a USB DAC makes Android drop the DAC. When this is on and
  /// Android is not routing to any USB output, GrooveForge streams straight to
  /// such a DAC over USB instead of falling back to the speaker.
  ///
  /// Off by default: for everyone without that setup the normal AAudio path
  /// stays exactly as it is.
  final ValueNotifier<bool> usbDirectOutputEnabled = ValueNotifier<bool>(false);

  /// Output level of the built-in FluidSynth engine (all platforms), as
  /// FluidSynth's own `synth.gain`.
  ///
  /// 1.0 is the calibrated reference: a General MIDI piano played hard peaks
  /// around -6 dBFS and a hard power chord on Riff around -6 dBFS too, so the
  /// soundfonts sit level with GrooveForge's own instruments. FluidSynth's
  /// factory 0.2 is 14 dB quieter, which is why sound was so weak at first;
  /// the old default of 3.0 was 9.5 dB louder, enough to clip a loud chord.
  ///
  /// The range stops at [kFluidSynthGainMax] (+6 dB): enough to bring up a
  /// quiet soundfont, while the master limiter catches whatever peaks remain.
  final ValueNotifier<double> fluidSynthGain =
      ValueNotifier<double>(kFluidSynthGainDefault);

  /// Calibrated reference level for [fluidSynthGain].
  static const double kFluidSynthGainDefault = 1.0;

  /// Highest [fluidSynthGain] the knob and CC mappings can reach (+6 dB).
  static const double kFluidSynthGainMax = 2.0;

  /// Scale of the pre-3.5 `fluidsynth_gain` preference (0-10, default 3.0)
  /// relative to the current one: the old default maps onto the new one.
  static const double _legacyGainDefault = 3.0;

  static const audioConfigChannel = MethodChannel(
    'com.grooveforge.grooveforge/audio_config',
  );

  /// Applies the current [fluidSynthGain] value to all active FluidSynth
  /// instances, regardless of platform.
  ///
  /// - **Linux**: sends a `gain <value>` command to the FluidSynth child
  ///   process via stdin — takes effect on the running engine immediately.
  /// - **Android / other**: calls [MidiPro.setGain] which routes through the
  ///   `flutter_midi_pro` method channel to `fluid_synth_set_gain()` on every
  ///   loaded synth instance.
  void applyFluidSynthGain() {
    debugPrint('AudioEngine: gain changed to ${fluidSynthGain.value.toStringAsFixed(2)}');
    if (!kIsWeb && (Platform.isLinux || Platform.isMacOS || Platform.isWindows)) {
      AudioInputFFI().keyboardSetGain(fluidSynthGain.value);
    } else {
      MidiPro().setGain(fluidSynthGain.value);
    }
  }

  /// Sets the system media volume to [normalized] (0.0–1.0).
  ///
  /// Platform-specific:
  /// - Android: `AudioManager.setStreamVolume(STREAM_MUSIC, …)` via method channel.
  /// - Linux: `pactl set-sink-volume @DEFAULT_SINK@ X%` via `Process.run`.
  /// - macOS: `osascript -e "set volume output volume X"` via `Process.run`.
  /// - iOS / Web: no-op (Apple restricts programmatic volume; web has no system access).
  void setSystemVolume(double normalized) {
    final pct = (normalized * 100).round().clamp(0, 100);
    if (!kIsWeb && Platform.isAndroid) {
      audioConfigChannel.invokeMethod('setSystemVolume', {'percent': pct});
    } else if (!kIsWeb && Platform.isLinux) {
      Process.run('pactl', [
        'set-sink-volume',
        '@DEFAULT_SINK@',
        '$pct%',
      ]);
    } else if (!kIsWeb && Platform.isMacOS) {
      Process.run('osascript', ['-e', 'set volume output volume $pct']);
    }
    // iOS / Web: no-op.
  }

  /// Pushes the chosen capture and output devices to the native mic capture.
  ///
  /// The capture gain is fixed at unity: each Vocoder slot has its own
  /// Sensitivity, and the Live Input passes the mic through untouched.
  void updateCaptureDeviceConfig() {
    AudioInputFFI().setCaptureDeviceConfig(
      vocoderInputDeviceIndex.value,
      1.0,
      vocoderInputAndroidDeviceId.value,
      vocoderOutputAndroidDeviceId.value,
    );
  }

  /// Forwards the current output device selection to the AAudio synth stream.
  ///
  /// On Android, converts the -1 "system default" sentinel to 0
  /// (AAUDIO_UNSPECIFIED) which AAudio expects for "use the default device".
  /// No-op on non-Android platforms.
  void _applySynthOutputDevice() {
    if (kIsWeb || !Platform.isAndroid) return;
    final id = vocoderOutputAndroidDeviceId.value;
    // Dart uses -1 for "default"; AAudio uses 0 (AAUDIO_UNSPECIFIED).
    _midiPro.setOutputDevice(id < 0 ? 0 : id);
  }

  /// Forwards [usbDirectOutputEnabled] to the Android plugin. No-op elsewhere.
  void _applyUsbDirectOutput() {
    if (kIsWeb || !Platform.isAndroid) return;
    _midiPro.setUsbDirectOutputEnabled(usbDirectOutputEnabled.value);
  }

  /// Reads what the direct USB output is doing, for the preferences screen.
  ///
  /// Returns [UsbDirectOutputStatus.unavailable] off Android or when the
  /// plugin cannot be reached.
  Future<UsbDirectOutputStatus> getUsbDirectOutputStatus() async {
    if (kIsWeb || !Platform.isAndroid) return UsbDirectOutputStatus.unavailable;
    try {
      return UsbDirectOutputStatus.fromMap(
        await _midiPro.getUsbDirectOutputStatus(),
      );
    } catch (e) {
      debugPrint('GrooveForge: getUsbDirectOutputStatus failed: $e');
      return UsbDirectOutputStatus.unavailable;
    }
  }

  bool _isRestartingCapture = false;

  /// Restart the audio capture engine (stop + start with a short delay).
  /// This is the Dart-side equivalent of the "Refresh Mic" button.
  /// Guards against re-entrant calls (e.g. due to Fluidsynth Oboe recovery loops).
  Future<void> restartCapture() async {
    if (_isRestartingCapture) {
      debugPrint('GrooveForge: restartCapture skipped — already in progress.');
      return;
    }
    _isRestartingCapture = true;
    try {
      debugPrint('GrooveForge: Restarting audio capture from Dart...');
      AudioInputFFI().stopCapture();
      await Future.delayed(const Duration(milliseconds: 200));
      AudioInputFFI().startCapture();
      debugPrint('GrooveForge: Audio capture restarted.');
      // Cooldown: ignore any further restart requests for 500ms
      await Future.delayed(const Duration(milliseconds: 500));
    } finally {
      _isRestartingCapture = false;
    }
  }

  /// Listens for device plug/unplug events from Android's AudioDeviceCallback
  /// (registered in MainActivity.kt) and auto-resets stale device selections.
  void _setupAudioDeviceChangeListener() {
    audioConfigChannel.setMethodCallHandler((call) async {
      if (call.method == 'audioDevicesChanged') {
        debugPrint(
          'GrooveForge: Audio devices changed — checking for stale selections.',
        );
        // Android may hand a replugged device a new id: stale types would
        // make the feedback guard misjudge the route.
        LiveInputFeedbackGuard.instance.invalidateDeviceTypes();
        await _resetDisconnectedDevices();
        audioDevicesRevision.value++;
        notifyListeners();
      }
    });
  }

  /// Reconciles the saved input and output choices with the devices present.
  ///
  /// Input: a chosen mic that disappeared stops and blocks capture (see
  /// [inputDeviceDisconnected]) rather than falling back to the default, and
  /// is reselected when a device with the same identity reappears.
  /// Output: a vanished device is reset to the system default, as before.
  Future<void> _resetDisconnectedDevices() async {
    try {
      await _reconcileInputDevice(await getAndroidInputDevices());

      final outputs = await getAndroidOutputDevices();
      final outputIds = outputs.map((d) => d['id'] as int).toSet();
      final currentOut = vocoderOutputAndroidDeviceId.value;
      if (currentOut != -1 && !outputIds.contains(currentOut)) {
        debugPrint(
          'GrooveForge: Output device $currentOut gone — resetting to default.',
        );
        vocoderOutputAndroidDeviceId.value = -1;
        toastNotifier.value = OutputDeviceDisconnectedToast();
      }
    } catch (e) {
      debugPrint('GrooveForge: _resetDisconnectedDevices error: $e');
    }
  }

  /// Handles the chosen input appearing or disappearing, see
  /// [_resetDisconnectedDevices].
  Future<void> _reconcileInputDevice(List<Map<String, dynamic>> inputs) async {
    final currentIn = vocoderInputAndroidDeviceId.value;
    if (currentIn == -1) return; // "default" follows Android; nothing to keep

    if (inputs.any((d) => d['id'] == currentIn)) {
      // Still there (or back under the same id). Choices saved before the
      // identity existed get one now, so they survive their first replug.
      if (_inputDeviceKey == null) _rememberInputDeviceKey();
      if (inputDeviceDisconnected.value) {
        _clearInputDisconnected();
        restartCapture();
      }
      return;
    }

    // Gone under this id. The same mic plugged back in comes with a new id:
    // find it by identity and switch to it, which restarts capture.
    final key = _inputDeviceKey;
    final match = key == null
        ? null
        : inputs.cast<Map<String, dynamic>?>().firstWhere(
            (d) => _deviceKeyOf(d!) == key,
            orElse: () => null,
          );
    if (match != null) {
      debugPrint('GrooveForge: Input "$key" is back — reselecting it.');
      vocoderInputAndroidDeviceId.value = match['id'] as int;
      return;
    }

    if (inputDeviceDisconnected.value) return;
    debugPrint(
      'GrooveForge: Input device $currentIn gone — stopping capture instead '
      'of falling back to the phone microphone.',
    );
    inputDeviceDisconnected.value = true;
    AudioInputFFI().setCaptureBlocked(blocked: true);
    AudioInputFFI().stopCapture();
  }

  /// Lifts the disconnected state and the native capture block.
  void _clearInputDisconnected() {
    AudioInputFFI().setCaptureBlocked(blocked: false);
    inputDeviceDisconnected.value = false;
  }

  /// Records the identity of the newly chosen input for reconnection.
  Future<void> _rememberInputDeviceKey() async {
    final id = vocoderInputAndroidDeviceId.value;
    if (id == -1) {
      _inputDeviceKey = null;
      _saveState();
      return;
    }
    final inputs = await getAndroidInputDevices();
    for (final device in inputs) {
      if (device['id'] != id) continue;
      _inputDeviceKey = _deviceKeyOf(device);
      _saveState();
      return;
    }
  }

  /// A device identity stable across replugs: its type and display name.
  static String _deviceKeyOf(Map<String, dynamic> device) =>
      '${device['type']}|${device['name']}';

  Future<List<String>> getAvailableMicrophones() async {
    if (!kIsWeb && Platform.isAndroid) {
      try {
        final List<dynamic>? devices = await audioConfigChannel.invokeMethod(
          'getAudioInputDevices',
        );
        if (devices != null) {
          return devices.map((d) => "${d['name']} (ID: ${d['id']})").toList();
        }
      } catch (e) {
        debugPrint('Error getting Android audio devices: $e');
      }
    }

    final count = AudioInputFFI().getCaptureDeviceCount();
    final List<String> names = [];
    for (int i = 0; i < count; i++) {
      names.add(AudioInputFFI().getCaptureDeviceName(i));
    }
    return names;
  }

  Future<List<Map<String, dynamic>>> getAndroidInputDevices() async {
    if (kIsWeb || !Platform.isAndroid) return [];
    try {
      final List<dynamic>? devices = await audioConfigChannel.invokeMethod(
        'getAudioInputDevices',
      );
      if (devices == null) return [];
      return devices
          .cast<Map<dynamic, dynamic>>()
          .map((d) => d.cast<String, dynamic>())
          .toList();
    } catch (e) {
      debugPrint('GrooveForge: getAndroidInputDevices error: $e');
      return [];
    }
  }

  Future<List<Map<String, dynamic>>> getAndroidOutputDevices() async {
    if (kIsWeb || !Platform.isAndroid) return [];
    try {
      final List<dynamic>? devices = await audioConfigChannel.invokeMethod(
        'getAudioOutputDevices',
      );
      return devices
              ?.cast<Map<dynamic, dynamic>>()
              .map((d) => d.cast<String, dynamic>())
              .toList() ??
          [];
    } catch (e) {
      debugPrint('Error getting Android audio output devices: $e');
      return [];
    }
  }

  /// Returns detailed information about every audio device on the system.
  ///
  /// Used by the USB audio debug screen for the multi-device investigation.
  /// Each entry contains: `id`, `productName`, `type`, `typeString`,
  /// `isSource`, `isSink`, `sampleRates`, `channelCounts`, `encodings`,
  /// and optionally `address` (API 28+).
  Future<List<Map<String, dynamic>>> getAndroidAudioDeviceDetails() async {
    if (kIsWeb || !Platform.isAndroid) return [];
    try {
      final List<dynamic>? devices = await audioConfigChannel.invokeMethod(
        'getAudioDeviceDetails',
      );
      if (devices == null) return [];
      return devices
          .cast<Map<dynamic, dynamic>>()
          .map((d) => d.cast<String, dynamic>())
          .toList();
    } catch (e) {
      debugPrint('GrooveForge: getAndroidAudioDeviceDetails error: $e');
      return [];
    }
  }

  // --- Jam Mode State ---

  /// GFPA-managed jam entries, updated by [RackState] whenever a Jam Mode slot
  /// is added, removed, enabled, or reconfigured.
  ///
  /// Each GFPA Jam Mode slot has its own enabled flag and scale choice,
  /// applied in [playNote] independently of any global toggle.
  final ValueNotifier<List<GFpaJamEntry>> gfpaJamEntries = ValueNotifier([]);

  /// The chord the song's chord grid gives at the transport position, set
  /// by the song chord follower; null when stopped or where nothing is
  /// written. Jam Mode slots whose master is the song follow it.
  final ValueNotifier<ChordMatch?> songChord = ValueNotifier(null);

  /// What Xen slots publish about the channels they drive, keyed by MIDI
  /// channel.
  ///
  /// Only a *result* is stored here, never the scale logic itself. Which keys
  /// a maqam or a raga allows, and by how many cents each is detuned, is
  /// decided once by [GFScale] and read through [GFXenPlugin] — the engine
  /// merely applies what it is handed. Jam Mode's equivalent went the other
  /// way, with the scale interval tables copied into this file under a comment
  /// asking future readers to keep the two copies in sync by hand; that
  /// duplication is exactly what this avoids.
  ///
  /// An empty map means no channel is driven by a Xen slot.
  final ValueNotifier<Map<int, XenChannelLock>> xenScaleLocks =
      ValueNotifier({});

  /// User preference to display borders around scale-mapped key groups in Jam Mode.
  final ValueNotifier<bool> showJamModeBorders = ValueNotifier(true);

  /// User preference to color physical out-of-scale keys in red when mapped in Jam Mode.
  final ValueNotifier<bool> highlightWrongNotes = ValueNotifier(true);

  // --- Chord Release Logic ---

  /// Holds pending Timers used to apply the 30ms "wait-and-see" anti-flicker delay.
  final List<Timer?> _chordUpdateTimers = List.generate(16, (i) => null);
  final List<int> _lastNoteCounts = List.generate(16, (i) => 0);

  /// Last known bass-root scale pitch-classes per follower channel.
  /// Keyed by follower channel index. Persists after master notes are released
  /// so walking-bass snapping still works between note changes.
  final Map<int, Set<int>> _lastBassScalePcs = {};

  /// BPM-locked scale pitch-classes per follower channel.
  /// Only updated when the beat-window elapsed time has expired.
  /// Used by both shading and snapping when [GFpaJamEntry.bpmLockBeats] > 0.
  final Map<int, Set<int>> _bpmLockedScalePcs = {};

  /// Wall-clock timestamp of the last scale update per follower channel,
  /// used to enforce the beat-window gap in BPM lock mode.
  final Map<int, DateTime> _lastScaleLockTime = {};

  SharedPreferences? _prefs;

  /// Lets a test feed [processMidiPacket] without running [init], which needs
  /// permissions, an audio session and FluidSynth.
  ///
  /// Only paths that stay in Dart (CC mappings routed to slot parameters, for
  /// instance) are safe to drive this way.
  @visibleForTesting
  void markInitializedForTest() => _isInitialized = true;

  Future<void> init() async {
    if (_isInitialized) {
      return;
    }
    initStatus.value = const EngineInitStatus(EngineInitStep.loadingPreferences);
    _prefs = await SharedPreferences.getInstance();
    
    if (!kIsWeb && Platform.isAndroid) {
      initStatus.value =
          const EngineInitStatus(EngineInitStep.checkingPermissions);
      try {
        final status = await Permission.microphone.request();
        if (status != PermissionStatus.granted) {
          debugPrint('GrooveForge: Microphone permission not granted: $status');
        }
      } catch (e) {
        debugPrint('GrooveForge: permission_handler failed on Android: $e');
      }
      // Cache the SDK version so UI can gate features that require a minimum
      // API level (e.g. AAudio setDeviceId needs API 28+).
      try {
        androidSdkVersion =
            await audioConfigChannel.invokeMethod<int>('getAndroidSdkVersion') ??
                0;
      } catch (e) {
        debugPrint('GrooveForge: getAndroidSdkVersion failed: $e');
      }
    }

    if (!kIsWeb) {
      if (Platform.isLinux || Platform.isMacOS || Platform.isWindows) {
        initStatus.value =
            const EngineInitStatus(EngineInitStep.startingFluidSynth);
        // Use libfluidsynth directly (in-process, no audio driver) so that
        // the dart_vst_host audio thread can drive rendering via
        // keyboard_render_block() — same mechanism as Theremin/Stylophone.
        // Works on both Linux (ALSA) and macOS (CoreAudio).
        // keyboard_init() is idempotent: safe to call on re-initialisation.
        final ok = AudioInputFFI().keyboardInit(48000.0);
        if (ok == 1) {
          // Initialise Slot 1 immediately so that _restoreState() can send
          // program changes to both slots.  Without this, channels routed to
          // Slot 1 (odd channels) would have their program changes silently
          // dropped because slot->synth is still NULL at restore time.
          AudioInputFFI().keyboardInitSlot(1, 48000.0);
          AudioInputFFI().keyboardSetGain(fluidSynthGain.value);
          debugPrint('AudioEngine: FluidSynth initialised via FFI (${Platform.operatingSystem})');
        } else {
          debugPrint('AudioEngine: FluidSynth FFI init failed');
        }
      } else {
        try {
          final session = await AudioSession.instance;
          await session.configure(
            AudioSessionConfiguration(
              avAudioSessionCategory: AVAudioSessionCategory.playAndRecord,
              avAudioSessionCategoryOptions:
                  AVAudioSessionCategoryOptions.allowBluetooth |
                  AVAudioSessionCategoryOptions.allowBluetoothA2dp,
              androidAudioAttributes: AndroidAudioAttributes(
                // Use `media` usage — `voiceCommunication` forces the Android
                // voice processing stack (echo canceller, NS, AGC) on the mix
                // side which adds significant latency on some devices.
                contentType: AndroidAudioContentType.music,
                usage: AndroidAudioUsage.media,
              ),
              androidAudioFocusGainType: AndroidAudioFocusGainType.gain,
              androidWillPauseWhenDucked: true,
            ),
          );
        } catch (e) {
          debugPrint('Error configuring audio session for Bluetooth: $e');
        }
      }
    }

    initStatus.value = const EngineInitStatus(EngineInitStep.restoringState);
    await _restoreState();

    initStatus.value =
        const EngineInitStatus(EngineInitStep.checkingSoundfonts);
    await _ensureDefaultSoundfont();

    _isInitialized = true;
    initStatus.value = const EngineInitStatus(EngineInitStep.ready);

    pianoKeysToShow.addListener(_saveState);
    pianoVelocity.addListener(_saveState);
    playStripKeysToShow.addListener(_saveState);
    playStripKeyHeight.addListener(_saveState);
    playStripVerticalAction.addListener(_saveState);
    playStripHorizontalAction.addListener(_saveState);
    gfpaJamEntries.addListener(_propagateJamScaleUpdate);
    songChord.addListener(_onSongChordChanged);
    xenScaleLocks.addListener(_propagateXenScaleUpdate);
    showJamModeBorders.addListener(_saveState);
    highlightWrongNotes.addListener(_saveState);
    dragToPlay.addListener(_saveState);
    verticalGestureAction.addListener(_saveState);
    horizontalGestureAction.addListener(_saveState);
    aftertouchDestCc.addListener(_saveState);
    autoScrollEnabled.addListener(_saveState);
    collapseRackWhileDragging.addListener(_saveState);
    patchCablesInLanes.addListener(_saveState);
    notationFormat.addListener(_saveState);

    fluidSynthGain.addListener(_saveState);
    fluidSynthGain.addListener(applyFluidSynthGain);

    vocoderInputDeviceIndex.addListener(_saveState);
    vocoderInputDeviceIndex.addListener(updateCaptureDeviceConfig);
    vocoderInputDeviceIndex.addListener(restartCapture);

    vocoderInputAndroidDeviceId.addListener(() {
      // Unblock before restarting: a new choice, or the same mic plugged back
      // in, must be allowed to open.
      _clearInputDisconnected();
      updateCaptureDeviceConfig();
      restartCapture();
      _rememberInputDeviceKey();
    });
    vocoderInputAndroidDeviceId.addListener(_saveState);
    vocoderOutputAndroidDeviceId.addListener(_saveState);
    vocoderOutputAndroidDeviceId.addListener(() {
      updateCaptureDeviceConfig();
      restartCapture();
      // Also route the AAudio synth output stream to the selected device.
      // The mic capture (miniaudio) is handled by setCaptureDeviceConfig
      // above; this covers the FluidSynth/instrument bus.
      _applySynthOutputDevice();
    });
    usbDirectOutputEnabled.addListener(_saveState);
    usbDirectOutputEnabled.addListener(_applyUsbDirectOutput);

    // After the listeners above, so a stale saved device that is reselected
    // by name at startup goes through the same path as a user choice.
    if (!kIsWeb && Platform.isAndroid) {
      _setupAudioDeviceChangeListener();
      await _resetDisconnectedDevices();
    }
  }

  Future<void> _ensureDefaultSoundfont() async {
    if (kIsWeb) {
      // Web: AudioContext requires a user gesture before it can run (browser
      // autoplay policy). WorkletSynthesizer initialises its AudioWorklet
      // thread only after the context is running, so awaiting soundfont load
      // here would hang the splash screen forever.
      //
      // Instead: pre-assign the asset path to every channel so the UI is
      // ready, then kick off the load in the background. The first time the
      // user plays a note the context resumes, the worklet initialises, and
      // subsequent notes produce sound. Any notes fired before the load
      // completes are silently dropped (sfId = -1 → no-op).
      const assetPath = 'assets/soundfonts/default.sf2';
      if (!loadedSoundfonts.contains(assetPath)) {
        for (int i = 0; i < 16; i++) {
          if (channels[i].soundfontPath == null ||
              channels[i].soundfontPath!.isEmpty) {
            channels[i].soundfontPath = assetPath;
          }
        }
        // Fire-and-forget: completes after user's first interaction resumes
        // the AudioContext.
        _loadWebSoundfontInBackground(assetPath);
      }
      return;
    }

    try {
      final appSupportDir = await getApplicationSupportDirectory();
      final soundfontsDirPath = p.join(appSupportDir.path, 'soundfonts');
      final soundfontsDir = Directory(soundfontsDirPath);

      if (!soundfontsDir.existsSync()) {
        await soundfontsDir.create(recursive: true);
      }

      final defaultSfPath = p.join(soundfontsDirPath, kDefaultSoundfontFileName);
      final defaultSfFile = File(defaultSfPath);

      if (!defaultSfFile.existsSync()) {
        initStatus.value =
            const EngineInitStatus(EngineInitStep.extractingSoundfont);
        final ByteData data = await rootBundle.load(
          'assets/soundfonts/default.sf2',
        );
        final buffer = data.buffer;
        await defaultSfFile.writeAsBytes(
          buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        );
      }

      if (!loadedSoundfonts.contains(defaultSfFile.path)) {
        await loadSoundfont(defaultSfFile, save: false);
      }

      bool stateChanged = false;
      for (int i = 0; i < 16; i++) {
        if (channels[i].soundfontPath == null ||
            channels[i].soundfontPath!.isEmpty) {
          channels[i].soundfontPath = defaultSfFile.path;
          _applyChannelInstrument(i);
          stateChanged = true;
        }
      }

      if (stateChanged) {
        await _saveState();
        stateNotifier.value++;
      }
    } catch (e) {
      debugPrint('Error unpacking default soundfont: $e');
    }
  }

  /// Loads the web default soundfont in the background.
  ///
  /// Called once during init without awaiting it. The load requires the
  /// AudioContext to be running (user gesture), so it may pend silently
  /// until the user first interacts with the app. Once the sfId is
  /// available the channel instrument assignments are applied and all
  /// queued notes can play.
  Future<void> _loadWebSoundfontInBackground(String assetPath) async {
    try {
      final sfId = await _midiPro.loadSoundfontAsset(assetPath: assetPath);
      if (sfId == -1) {
        debugPrint('GrooveForge Web: soundfont load returned -1 (JS bridge not ready)');
        return;
      }
      _sfPathToIdMobile[assetPath] = sfId;
      loadedSoundfonts.add(assetPath);
      for (int i = 0; i < 16; i++) {
        if (channels[i].soundfontPath == assetPath) {
          _applyChannelInstrument(i);
        }
      }
      // Web JS bridge (Gleitz melodic packs) needs an explicit bank-128 select on
      // MIDI channel 10 so GM percussion notes and the metronome use drum samples
      // instead of the default acoustic piano timbre.
      const int gmDrumChannel = 9;
      channels[gmDrumChannel].bank = 128;
      channels[gmDrumChannel].program = 0;
      _applyChannelInstrument(gmDrumChannel);
      stateNotifier.value++;
      debugPrint('GrooveForge Web: default soundfont loaded (sfId=$sfId)');
    } catch (e) {
      debugPrint('GrooveForge Web: error loading default soundfont: $e');
    }
  }

  /// Saves an optional gesture choice under [key]: its name, or nothing
  /// (the key removed) to follow the app's default.
  Future<void> _saveOptionalAction(String key, GestureAction? action) async {
    if (action == null) {
      await _prefs!.remove(key);
    } else {
      await _prefs!.setString(key, action.name);
    }
  }

  /// Reads a gesture choice saved by [_saveOptionalAction]; null when none
  /// (or an unknown one) was saved.
  GestureAction? _loadOptionalAction(String key) {
    final name = _prefs!.getString(key);
    return GestureAction.values.where((a) => a.name == name).firstOrNull;
  }

  Future<void> _saveState() async {
    if (_prefs == null) {
      return;
    }
    await _prefs!.setStringList('loaded_soundfonts', loadedSoundfonts);

    List<String> channelsJson =
        channels.map((c) => jsonEncode(c.toJson())).toList();
    await _prefs!.setStringList('channels_state', channelsJson);

    await _prefs!.setBool('drag_to_play', dragToPlay.value);
    await _prefs!.setString(
      'verticalGestureAction',
      verticalGestureAction.value.name,
    );
    await _prefs!.setString(
      'horizontalGestureAction',
      horizontalGestureAction.value.name,
    );
    await _prefs!.setInt('aftertouch_dest_cc', aftertouchDestCc.value);
    await _prefs!.setString('notation_format', notationFormat.value);
    await _prefs!.setInt('piano_keys_to_show', pianoKeysToShow.value);
    await _prefs!.setInt('piano_velocity', pianoVelocity.value);
    await _prefs!.setInt('play_strip_keys', playStripKeysToShow.value);
    await _prefs!.setString(
      'play_strip_key_height',
      playStripKeyHeight.value.name,
    );
    await _saveOptionalAction('play_strip_v_action', playStripVerticalAction.value);
    await _saveOptionalAction('play_strip_h_action', playStripHorizontalAction.value);

    // Save Jam State
    await _prefs!.setBool('jam_show_borders', showJamModeBorders.value);
    await _prefs!.setBool('jam_highlight_wrong', highlightWrongNotes.value);
    await _prefs!.setBool('auto_scroll_enabled', autoScrollEnabled.value);
    await _prefs!.setBool(
        'collapse_rack_while_dragging', collapseRackWhileDragging.value);
    await _prefs!.setBool('patch_cables_in_lanes', patchCablesInLanes.value);
    await _prefs!.setString('last_seen_version', lastSeenVersion.value ?? "");

    // FluidSynth output level (all platforms). Saved under a new key: the
    // old 'fluidsynth_gain' used a scale where the default was 3.0.
    await _prefs!.setDouble('fluidsynth_level', fluidSynthGain.value);

    // Capture and output devices (keys keep their historic 'vocoder_'
    // prefix so existing installs keep their choice).
    await _prefs!.setInt(
      'vocoder_input_device_index',
      vocoderInputDeviceIndex.value,
    );
    await _prefs!.setInt(
      'vocoder_input_android_device_id',
      vocoderInputAndroidDeviceId.value,
    );
    final inputKey = _inputDeviceKey;
    if (inputKey == null) {
      await _prefs!.remove('vocoder_input_android_device_key');
    } else {
      await _prefs!.setString('vocoder_input_android_device_key', inputKey);
    }
    await _prefs!.setInt(
      'vocoder_output_android_device_id',
      vocoderOutputAndroidDeviceId.value,
    );
    await _prefs!.setBool(
      'usb_direct_output_enabled',
      usbDirectOutputEnabled.value,
    );
  }

  /// Reads the saved FluidSynth level, converting a pre-3.5 setting.
  ///
  /// Before 3.5 the knob ran 0-10 with 3.0 as default, and that default
  /// clipped loud chords. An old value is scaled so its position relative to
  /// the default is kept (3.0 becomes 1.0, 1.5 becomes 0.5), then capped at
  /// [kFluidSynthGainMax].
  @visibleForTesting
  static double fluidSynthGainFromPrefs(SharedPreferences prefs) {
    final level = prefs.getDouble('fluidsynth_level');
    if (level != null) return level.clamp(0.0, kFluidSynthGainMax);
    final legacy = prefs.getDouble('fluidsynth_gain');
    if (legacy == null) return kFluidSynthGainDefault;
    final scaled = legacy / _legacyGainDefault * kFluidSynthGainDefault;
    return scaled.clamp(0.0, kFluidSynthGainMax);
  }

  Future<void> _restoreState() async {
    if (_prefs == null) {
      return;
    }

    // Restore the FluidSynth output level. The saved value is applied by
    // the fluidSynthGain listener (applyFluidSynthGain); it is re-applied
    // after each new FluidSynth instance so per-slot synths on Android
    // inherit it.
    fluidSynthGain.value = fluidSynthGainFromPrefs(_prefs!);

    // Restore the capture devices FIRST so capture starts on the right one.
    vocoderInputDeviceIndex.value =
        _prefs!.getInt('vocoder_input_device_index') ?? -1;
    vocoderInputAndroidDeviceId.value =
        _prefs!.getInt('vocoder_input_android_device_id') ?? -1;
    _inputDeviceKey = _prefs!.getString('vocoder_input_android_device_key');
    vocoderOutputAndroidDeviceId.value =
        _prefs!.getInt('vocoder_output_android_device_id') ?? -1;
    // Apply logic to C engine immediately.
    updateCaptureDeviceConfig();
    // Pre-set the AAudio output device so the stream opens on the right device
    // when the first soundfont is loaded (stream not running yet — the value is
    // stored and used by oboe_stream_start).
    _applySynthOutputDevice();
    // Listeners are attached after this method, so the restored value is
    // pushed to the plugin explicitly.
    usbDirectOutputEnabled.value =
        _prefs!.getBool('usb_direct_output_enabled') ?? false;
    _applyUsbDirectOutput();

    if (!kIsWeb) {
      // Native: reload soundfonts from their saved file paths and apply them.
      final List<String>? savedSfs =
          _prefs!.getStringList('loaded_soundfonts');
      final Map<String, String> migrationMap = {};
      if (savedSfs != null) {
        for (final path in savedSfs) {
          final file = File(path);
          if (file.existsSync()) {
            final migratedPath = await loadSoundfont(file, save: false);
            migrationMap[path] = migratedPath;
          }
        }
      }

      final List<String>? savedChannels =
          _prefs!.getStringList('channels_state');
      if (savedChannels != null && savedChannels.length == 16) {
        if ((Platform.isLinux || Platform.isMacOS || Platform.isWindows) && savedSfs != null && savedSfs.isNotEmpty) {
          await Future.delayed(const Duration(milliseconds: 1500));
        }
        for (int i = 0; i < 16; i++) {
          var state = ChannelState.fromJson(jsonDecode(savedChannels[i]));
          if (state.soundfontPath != null &&
              migrationMap.containsKey(state.soundfontPath)) {
            state.soundfontPath = migrationMap[state.soundfontPath];
          }
          channels[i] = state;
          // A channel a Vocoder used to own keeps relaying its notes as a
          // MIDI-controller-only channel (see `legacyVocoderMode`).
          if (state.soundfontPath == legacyVocoderMode) {
            state.soundfontPath = kMidiControllerOnlySoundfont;
          }
          if (state.soundfontPath != null &&
              loadedSoundfonts.contains(state.soundfontPath)) {
            _applyChannelInstrument(i);
          }
        }
      }
    } else {
      // Web: no writable filesystem — restore only bank/program per channel.
      // The soundfont itself is loaded in _ensureDefaultSoundfont().
      final List<String>? savedChannels =
          _prefs!.getStringList('channels_state');
      if (savedChannels != null && savedChannels.length == 16) {
        for (int i = 0; i < 16; i++) {
          final state = ChannelState.fromJson(jsonDecode(savedChannels[i]));
          channels[i].program = state.program;
          channels[i].bank = state.bank;
        }
      }
    }


    dragToPlay.value = _prefs?.getBool('drag_to_play') ?? true;
    // Gestures
    final vActStr = _prefs!.getString('verticalGestureAction');
    if (vActStr != null) {
      verticalGestureAction.value = GestureAction.values.firstWhere(
        (e) => e.name == vActStr,
        orElse: () => GestureAction.vibrato,
      );
    }
    final hActStr = _prefs!.getString('horizontalGestureAction');
    if (hActStr != null) {
      horizontalGestureAction.value = GestureAction.values.firstWhere(
        (e) => e.name == hActStr,
        orElse: () => GestureAction.glissando,
      );
    }
    aftertouchDestCc.value = _prefs?.getInt('aftertouch_dest_cc') ?? 1;

    String? savedNotationFormat = _prefs!.getString('notation_format');
    if (savedNotationFormat != null) {
      notationFormat.value = savedNotationFormat;
    }

    pianoVelocity.value = _prefs!.getInt('piano_velocity') ?? 0;
    playStripKeysToShow.value = _prefs!.getInt('play_strip_keys') ?? 0;
    final savedStripHeight = _prefs!.getString('play_strip_key_height');
    playStripKeyHeight.value = KeyHeightOption.values
            .where((o) => o.name == savedStripHeight)
            .firstOrNull ??
        KeyHeightOption.normal;
    playStripVerticalAction.value = _loadOptionalAction('play_strip_v_action');
    playStripHorizontalAction.value = _loadOptionalAction('play_strip_h_action');

    int? savedPianoKeysToShow = _prefs!.getInt('piano_keys_to_show');
    if (savedPianoKeysToShow != null) {
      if (savedPianoKeysToShow == 88 || savedPianoKeysToShow == 52) {
        pianoKeysToShow.value = 22;
      } else {
        pianoKeysToShow.value = savedPianoKeysToShow;
      }
    }

    bool? savedShowJamModeBorders = _prefs!.getBool('jam_show_borders');
    if (savedShowJamModeBorders != null) {
      showJamModeBorders.value = savedShowJamModeBorders;
    }

    bool? savedHighlightWrongNotes = _prefs!.getBool('jam_highlight_wrong');
    if (savedHighlightWrongNotes != null) {
      highlightWrongNotes.value = savedHighlightWrongNotes;
    }

    autoScrollEnabled.value = _prefs!.getBool('auto_scroll_enabled') ?? false;
    collapseRackWhileDragging.value =
        _prefs!.getBool('collapse_rack_while_dragging') ?? false;
    patchCablesInLanes.value =
        _prefs!.getBool('patch_cables_in_lanes') ?? false;

    lastSeenVersion.value = _prefs!.getString('last_seen_version');

    stateNotifier.value++;
  }

  Future<String> loadSoundfont(File soundfont, {bool save = true}) async {
    if (kIsWeb) {
      // File-based soundfont loading is not supported on web. Custom soundfonts
      // can be added in a future update via a web-compatible file-bytes path.
      debugPrint(
          'GrooveForge Web: loadSoundfont(File) is not supported on web.');
      return soundfont.path;
    }
    try {
      final appSupportDir = await getApplicationSupportDirectory();
      final soundfontsDirPath = p.join(appSupportDir.path, 'soundfonts');
      final soundfontsDir = Directory(soundfontsDirPath);
      if (!soundfontsDir.existsSync()) {
        await soundfontsDir.create(recursive: true);
      }

      String originalPath = soundfont.path;
      String filename = p.basename(originalPath);
      String targetPath = p.join(soundfontsDirPath, filename);

      if (p.absolute(originalPath) != p.absolute(targetPath)) {
        if (!soundfont.existsSync()) {
          throw Exception('Source file does not exist: $originalPath');
        }
        final targetFile = File(targetPath);
        if (!targetFile.existsSync() ||
            targetFile.lengthSync() != soundfont.lengthSync()) {
          final bytes = await soundfont.readAsBytes();
          await targetFile.writeAsBytes(bytes);
        }
      }

      if (loadedSoundfonts.contains(targetPath)) {
        return targetPath;
      }
      loadedSoundfonts.add(targetPath);

      if (Platform.isLinux || Platform.isMacOS || Platform.isWindows) {
        // keyboard_load_sf() returns the FluidSynth-assigned sfId directly.
        // Works on both Linux (ALSA) and macOS (CoreAudio).
        final sfId = AudioInputFFI().keyboardLoadSf(targetPath);
        if (sfId < 0) {
          throw Exception('Failed to load soundfont via FluidSynth: $targetPath');
        }
        _sfPathToIdLinux[targetPath] = sfId;
        // Loading the first SoundFont resets the synth, which drops any
        // channel tuning assignments with it — reinstall them so a Xen scale
        // does not silently revert to equal temperament.
        reapplyChannelTunings();
      } else if (Platform.isAndroid && !_isDefaultSoundfont(targetPath)) {
        // Android plays every instrument through its own per-channel synth
        // (see setAndroidSynthChannels), loaded on demand with that channel's
        // soundfont. A shared synth per library soundfont would only sit on
        // the audio bus rendering silence — each one used a bus source slot,
        // a full copy of the soundfont in memory, and a 250 ms mute of the
        // media stream while it loaded. Only the default soundfont keeps one,
        // for the metronome and as the fallback of a channel whose own synth
        // is not ready.
        //
        // Channels already set to this soundfont (a project restored before
        // its soundfonts finished loading) get their dedicated synth now.
        if (_synthChannels.isNotEmpty) {
          unawaited(_enqueueChannelSynthJob(_reconcileChannelSynths));
        }
      } else {
        int sfId = await _midiPro.loadSoundfontFile(filePath: targetPath);
        if (sfId == -1) {
          throw Exception('Failed to load soundfont at $targetPath');
        }
        _sfPathToIdMobile[targetPath] = sfId;
        // Apply user gain to the newly created FluidSynth instance — the
        // listener fired during _restoreState before this instance existed.
        applyFluidSynthGain();
        // Same reason as the desktop branch above: a fresh synth starts in
        // equal temperament and has to be told about any active Xen scale.
        reapplyChannelTunings();
      }

      try {
        sf2Presets[targetPath] = await Sf2Parser.parsePresets(targetPath);
      } catch (e) {
        debugPrint('Error parsing SF2 presets: $e');
      }

      if (save) {
        await _saveState();
      }
      toastNotifier.value = SoundfontLoadedToast(filename);
      stateNotifier.value++;
      return targetPath;
    } catch (e) {
      debugPrint('Error loading soundfont: $e');
      toastNotifier.value = SoundfontLoadErrorToast('$e');
      return soundfont.path;
    }
  }

  Future<void> unloadSoundfont(String path) async {
    if (!loadedSoundfonts.contains(path)) {
      return;
    }
    if (!kIsWeb && (Platform.isLinux || Platform.isMacOS || Platform.isWindows)) {
      int? sfId = _sfPathToIdLinux[path];
      if (sfId != null) {
        AudioInputFFI().keyboardUnloadSf(sfId);
      }
      _sfPathToIdLinux.remove(path);
    } else {
      final sfId = _sfPathToIdMobile.remove(path);
      // Free the shared synth too: forgetting its id alone left it loaded and
      // on the audio bus for the rest of the session.
      if (sfId != null) await _midiPro.unloadSoundfont(sfId);
    }
    loadedSoundfonts.remove(path);
    sf2Presets.remove(path);
    for (int i = 0; i < 16; i++) {
      if (channels[i].soundfontPath == path) {
        channels[i].soundfontPath = null;
      }
    }
    // Channels that were playing it no longer have a soundfont: release their
    // dedicated synths (no-op off Android, where the set is empty).
    if (_synthChannels.isNotEmpty) {
      await _enqueueChannelSynthJob(_reconcileChannelSynths);
    }
    await _saveState();
    toastNotifier.value = SoundfontUnloadedToast();
    stateNotifier.value++;
  }

  void assignSoundfontToChannel(int channel, String path) {
    if (channel < 0 || channel > 15) return;
    if (path != stylophoneMode &&
        path != thereminMode &&
        path != riffMode &&
        path != kMidiControllerOnlySoundfont &&
        !loadedSoundfonts.contains(path)) {
      return;
    }

    channels[channel].soundfontPath = path;
    _applyChannelInstrument(channel);
    // A channel with a dedicated synth (Android) must have it reloaded with
    // the new soundfont; queued so it cannot race a load already under way.
    if (_synthChannels.contains(channel)) {
      unawaited(_enqueueChannelSynthJob(() => _provisionChannelSynth(channel)));
    }
    _saveState();
    stateNotifier.value++;
  }

  void assignPatchToChannel(int channel, int program, {int? bank}) {
    if (channel < 0 || channel > 15) {
      return;
    }
    channels[channel].program = program;
    if (bank != null) {
      channels[channel].bank = bank;
    }
    _applyChannelInstrument(channel);
    _saveState();
    stateNotifier.value++;
  }

  void _applyChannelInstrument(int channel) {
    ChannelState state = channels[channel];
    if (state.soundfontPath == null ||
        state.soundfontPath == stylophoneMode ||
        state.soundfontPath == thereminMode ||
        state.soundfontPath == riffMode ||
        state.soundfontPath == kMidiControllerOnlySoundfont) {
      return;
    }
    if (!kIsWeb && (Platform.isLinux || Platform.isMacOS || Platform.isWindows)) {
      int? sfId = _sfPathToIdLinux[state.soundfontPath!];
      if (sfId != null) {
        AudioInputFFI().keyboardProgramSelect(channel, sfId, state.bank, state.program);
      }
    } else {
      // On Android, prefer the channel's dedicated synth. Until it exists
      // (startup, or while a new soundfont loads) fall back to the shared
      // default synth; the dedicated one gets the same bank/program as soon
      // as it is created.
      final int sfId = !kIsWeb && Platform.isAndroid
          ? (_channelSlotSfId[channel] ?? _sharedSfIdFor(state.soundfontPath))
          : (_sfPathToIdMobile[state.soundfontPath!] ?? -1);
      if (sfId != -1) {
        _midiPro.selectInstrument(
          sfId: sfId,
          channel: channel,
          bank: state.bank,
          program: state.program,
        );
      }
    }
  }

  // ─── Synth dispatch (Android, iOS, web) ────────────────────────────────────
  //
  // Desktop drives its in-process FluidSynth through `AudioInputFFI().keyboard*`.
  // Everywhere else a soundfont id addresses the synth, and the transport
  // differs: Android calls libnative-lib.so directly over FFI (a method-channel
  // round-trip per note was the main latency cost there), while the web has no
  // native library and must go through flutter_midi_pro, whose web
  // implementation forwards to the JavaScript audio bridge.
  //
  // Keeping that choice in these four helpers matters: when the Android fast
  // path was added, it replaced the plugin call at each call site, and the
  // web build — which had been sharing that code path — silently lost all
  // keyboard sound, since the FFI stubs are no-ops in the browser.

  /// Note-on for the synth behind [sfId].
  void _synthNoteOn(int sfId, int channel, int key, int velocity) {
    if (kIsWeb) {
      _midiPro.playNote(
        channel: channel,
        key: key,
        velocity: velocity,
        sfId: sfId,
      );
      return;
    }
    AudioInputFFI().gfNativeNoteOn(sfId, channel, key, velocity);
  }

  /// Note-off for the synth behind [sfId].
  void _synthNoteOff(int sfId, int channel, int key) {
    if (kIsWeb) {
      _midiPro.stopNote(channel: channel, key: key, sfId: sfId);
      return;
    }
    AudioInputFFI().gfNativeNoteOff(sfId, channel, key);
  }

  /// MIDI control change for the synth behind [sfId].
  void _synthControlChange(int sfId, int channel, int controller, int value) {
    if (kIsWeb) {
      _midiPro.controlChange(
        controller: controller,
        value: value,
        channel: channel,
        sfId: sfId,
      );
      return;
    }
    AudioInputFFI().gfNativeCc(sfId, channel, controller, value);
  }

  /// Pitch bend (0–16383, centre 8192) for the synth behind [sfId].
  void _synthPitchBend(int sfId, int channel, int value) {
    if (kIsWeb) {
      _midiPro.pitchBend(value: value, channel: channel, sfId: sfId);
      return;
    }
    AudioInputFFI().gfNativePitchBend(sfId, channel, value);
  }

  int _getSfIdForChannel(int channel) {
    String? path = channels[channel].soundfontPath;
    if (path == null || path == kMidiControllerOnlySoundfont) {
      return -1;
    }
    if (!kIsWeb && Platform.isAndroid) {
      // Prefer the channel's dedicated synth so that GFPA effects routed to
      // its bus slot ID only affect this instrument. Without one (startup, a
      // soundfont still loading, a channel no slot plays) fall back to the
      // shared default synth.
      return _channelSlotSfId[channel] ?? _sharedSfIdFor(path);
    }
    return (!kIsWeb && (Platform.isLinux || Platform.isMacOS || Platform.isWindows))
        ? (_sfPathToIdLinux[path] ?? -1)
        : (_sfPathToIdMobile[path] ?? -1);
  }

  /// Returns the soundfont ID assigned to [path] by the mobile audio driver
  /// (the integer returned by [loadSoundfont] JNI, 1-based), or -1 if [path]
  /// is not currently loaded.
  ///
  /// Used by [RackState.syncAudioRouting] on Android to route each keyboard's
  /// GFPA effects to the correct per-sfId insert chain so that WAH on keyboard
  /// A cannot bleed into keyboard B's audio path.
  int sfIdForPath(String path) => _sfPathToIdMobile[path] ?? -1;

  /// Returns the dedicated FluidSynth bus sfId for [midiChannel] on Android,
  /// or -1 if that channel has no dedicated instance (yet).
  ///
  /// Call this from [RackState._buildKeyboardSfIds] so that each GF Keyboard
  /// and Drum Generator slot is routed to its own GFPA insert chain,
  /// preventing effects on one instrument from bleeding into another.
  int sfIdForChannel(int midiChannel) =>
      _channelSlotSfId[midiChannel] ?? -1;

  /// Declares which MIDI channels (0–15) need a dedicated synth on Android:
  /// the channels of every GF Keyboard and Drum Generator slot in the rack.
  ///
  /// Each of those channels gets its own FluidSynth instance on the audio bus,
  /// loaded with the channel's current soundfont; channels that left the set
  /// have theirs released. From then on, [assignSoundfontToChannel] keeps the
  /// instance in step with the channel's soundfont on its own, so a caller
  /// only has to call this again when slots are added, removed or moved.
  ///
  /// The returned future completes once every change is in place. No-op on
  /// other platforms, where one synth serves every channel.
  Future<void> setAndroidSynthChannels(Set<int> wanted) {
    if (kIsWeb || !Platform.isAndroid) return Future<void>.value();
    _synthChannels = Set.unmodifiable(wanted);
    return _enqueueChannelSynthJob(_reconcileChannelSynths);
  }

  /// Runs [job] after every dedicated-synth change queued before it.
  ///
  /// Loading a soundfont takes a few hundred milliseconds, and several callers
  /// (project load, slot added, soundfont picked) can ask for the same channel
  /// within that window. Run concurrently, two jobs would both see the old
  /// synth, both load a new one, and leave one orphaned on the audio bus.
  /// Chaining them makes each job start from the state the previous one left.
  Future<void> _enqueueChannelSynthJob(Future<void> Function() job) {
    _channelSynthQueue = _channelSynthQueue.then((_) => job()).catchError(
      (Object e) => debugPrint('AudioEngine: channel synth job failed: $e'),
    );
    return _channelSynthQueue;
  }

  /// Brings the dedicated synths in line with [_synthChannels]: releases the
  /// ones no slot plays through any more, then provisions every wanted one.
  Future<void> _reconcileChannelSynths() async {
    final stale = _channelSlotSfId.keys
        .where((channel) => !_synthChannels.contains(channel))
        .toList();
    for (final channel in stale) {
      await _releaseChannelSynth(channel);
    }
    for (final channel in _synthChannels) {
      await _provisionChannelSynth(channel);
    }
  }

  /// Makes the dedicated synth of [channel] play the channel's current
  /// soundfont: nothing to do when it already does, a fresh instance when the
  /// soundfont changed, none at all when the channel has no soundfont to play
  /// (MIDI-controller-only, vocoder, Riff and other non-FluidSynth modes).
  Future<void> _provisionChannelSynth(int channel) async {
    final path = channels[channel].soundfontPath;
    final playable = path != null && loadedSoundfonts.contains(path);
    if (!playable) {
      await _releaseChannelSynth(channel);
      return;
    }
    if (_channelSlotSfPath[channel] == path) return;

    // Each FluidSynth instance is bound to a single soundfont file, so a
    // soundfont change means tearing the old instance down first.
    await _releaseChannelSynth(channel);
    final sfId = await _loadDedicatedSynth(channel, path);
    if (sfId == -1) return;

    _channelSlotSfId[channel] = sfId;
    _channelSlotSfPath[channel] = path;

    // Select the channel's bank/program on the new instance so it plays the
    // right patch from its first note.
    _applyChannelInstrument(channel);

    // A new instance starts at FluidSynth's internal gain, not the user's.
    applyFluidSynthGain();

    // It also starts in equal temperament: reinstall the channel's Xen scale,
    // otherwise notes still snap to it (that part is pure Dart) but sound in
    // 12-TET, with nothing to indicate why.
    final activeTuning = _channelTunings[channel];
    if (activeTuning != null) _sendTuning(channel, activeTuning);

    debugPrint('AudioEngine: dedicated synth for ch$channel → sfId=$sfId ($path)');
    channelSynthsRevision.value++;
  }

  /// Unloads the dedicated synth of [channel], if it has one.
  ///
  /// The maps are cleared before the unload so no note is sent to an instance
  /// that is going away; until a new one exists, the channel falls back to the
  /// shared default synth (see [_sharedSfIdFor]).
  Future<void> _releaseChannelSynth(int channel) async {
    final sfId = _channelSlotSfId.remove(channel);
    final path = _channelSlotSfPath.remove(channel);
    if (sfId == null) return;
    await _midiPro.unloadSoundfont(sfId);
    debugPrint('AudioEngine: released synth for ch$channel (sfId=$sfId, $path)');
    channelSynthsRevision.value++;
  }

  /// Loads a fresh FluidSynth instance for the dedicated synth of [channel].
  ///
  /// Returns its sfId, or -1 when the native side refused it — most notably
  /// when the audio bus has no free source slot left. The channel then keeps
  /// no dedicated synth and falls back to the shared default synth: it still
  /// sounds, only without its own insert-effect chain.
  Future<int> _loadDedicatedSynth(int channel, String soundfontPath) async {
    try {
      return await _midiPro.loadSoundfontFile(filePath: soundfontPath);
    } on PlatformException catch (e) {
      debugPrint(
        'AudioEngine: no dedicated synth for ch$channel, '
        'falling back to the shared one ($e)',
      );
      return -1;
    }
  }

  /// Whether [path] is the bundled default soundfont.
  ///
  /// On Android it is the only soundfont that keeps a shared synth on the
  /// audio bus (see [loadSoundfont]).
  bool _isDefaultSoundfont(String path) =>
      p.basename(path) == kDefaultSoundfontFileName;

  /// The mobile synth to use for a channel on [path] when the channel has no
  /// dedicated synth: the shared synth of [path] if there is one, the shared
  /// default synth otherwise, or -1 before any soundfont is loaded.
  ///
  /// On Android only the default soundfont has a shared synth, so a channel
  /// whose dedicated synth is still loading — or could not be created — plays
  /// its bank/program on the default soundfont rather than staying silent.
  int _sharedSfIdFor(String? path) {
    final own = path == null ? null : _sfPathToIdMobile[path];
    if (own != null) return own;
    for (final entry in _sfPathToIdMobile.entries) {
      if (_isDefaultSoundfont(entry.key)) return entry.value;
    }
    return -1;
  }

  /// Whether [channel] (0-based) plays through a loaded soundfont, so a
  /// program change on it reaches a synth — not a vocoder, Riff, or a
  /// controller-only channel.
  bool channelPlaysSoundfont(int channel) {
    if (channel < 0 || channel > 15) return false;
    return loadedSoundfonts.contains(channels[channel].soundfontPath);
  }

  /// Puts [channel] (0-based) on the GM drum bank (128, standard kit) unless
  /// it already is, so the metronome's notes sound as percussion.
  ///
  /// Every channel starts on bank 0, where the click's notes are piano notes;
  /// only a Drum Generator used to move a channel to the drum bank.
  void ensureDrumBank(int channel) {
    if (!channelPlaysSoundfont(channel)) return;
    if (channels[channel].bank == 128) return;
    assignPatchToChannel(channel, 0, bank: 128);
  }

  /// Plays a short metronome click on [channel] (0-based), which the caller
  /// keeps on the GM drum bank (see [ensureDrumBank]).
  /// [isDownbeat] selects a louder accent note (side-stick) vs a soft wood-block.
  void playMetronomeClick(bool isDownbeat, {int channel = 9}) {
    final int percChannel = channel;
    // GM drum notes: 37 = side stick (downbeat accent), 76 = high wood block (regular beat).
    final int note = isDownbeat ? 37 : 76;
    final int velocity = isDownbeat ? 100 : 75;
    if (!kIsWeb && (Platform.isLinux || Platform.isMacOS || Platform.isWindows)) {
      AudioInputFFI().keyboardNoteOn(percChannel, note, velocity);
      Future.delayed(const Duration(milliseconds: 40), () {
        AudioInputFFI().keyboardNoteOff(percChannel, note);
      });
    } else {
      // The synth the channel's drum bank was selected on: its dedicated
      // synth on Android when it has one (a Drum Generator's channel),
      // otherwise the shared synth of its soundfont, or the default one.
      final int sfId = !kIsWeb && Platform.isAndroid
          ? (_channelSlotSfId[percChannel] ??
              _sharedSfIdFor(channels[percChannel].soundfontPath))
          : _sharedSfIdFor(channels[percChannel].soundfontPath);
      if (sfId != -1) {
        // Android hot path: direct FFI into libnative-lib.so to bypass the
        // method-channel round-trips. See the `gfNativeNoteOn` doc comment
        // in audio_input_ffi_native.dart for the latency rationale.
        _synthNoteOn(sfId, percChannel, note, velocity);
        Future.delayed(const Duration(milliseconds: 40), () {
          _synthNoteOff(sfId, percChannel, note);
        });
      }
    }
  }

  String? getCustomPatchName(int channelIndex) {
    if (channelIndex < 0 || channelIndex >= 16) {
      return null;
    }
    final state = channels[channelIndex];
    if (state.soundfontPath == null) {
      return null;
    }
    final sfPresets = sf2Presets[state.soundfontPath!];
    if (sfPresets == null) {
      return null;
    }
    final bankPresets = sfPresets[state.bank];
    if (bankPresets == null) {
      return null;
    }
    return bankPresets[state.program];
  }

  /// Program number → patch name for everything playable on [channelIndex]
  /// in its current bank.
  ///
  /// Mirrors what the slot's own patch dropdown shows: a custom .sf2 lists its
  /// own presets (falling back to its first bank when the current bank is
  /// empty), anything else lists the General MIDI instruments.
  Map<int, String> programNamesForChannel(int channelIndex) {
    if (channelIndex < 0 || channelIndex >= 16) return GmInstruments.list;
    final state = channels[channelIndex];
    final sfPresets = sf2Presets[state.soundfontPath];
    if (sfPresets == null || sfPresets.isEmpty) return GmInstruments.list;

    final bankPresets = sfPresets[state.bank] ?? _firstBank(sfPresets);
    if (bankPresets == null || bankPresets.isEmpty) return GmInstruments.list;
    return bankPresets;
  }

  /// The presets of the lowest-numbered bank in [sfPresets].
  Map<int, String>? _firstBank(Map<int, Map<int, String>> sfPresets) {
    final banks = sfPresets.keys.toList()..sort();
    return sfPresets[banks.first];
  }

  /// Interprets raw MIDI packets sent from external controllers or internal virtual keyboards.
  ///
  /// Routes Note On/Off commands to the synthesizer and forwards Control Change (CC)
  /// messages to the [CcMappingService] for potential remapping or app-level system actions.
  void processMidiPacket(MidiPacket packet) {
    if (!_isInitialized || packet.data.isEmpty) {
      return;
    }
    final statusByte = packet.data[0];
    final command = statusByte & 0xF0;
    final channel = statusByte & 0x0F;
    if (packet.data.length >= 2) {
      int data1 = packet.data[1];
      int data2 = packet.data.length >= 3 ? packet.data[2] : 0;
      switch (command) {
        case 0x90:
          // Note On: go straight to audio — no Flutter state updates on the
          // hot path. lastEventNotifier is only updated for CC events because
          // all its consumers (auto-scroll, CC-mapping UI, GFPA bypass dialog)
          // exclusively care about CC messages.
          if (data2 > 0) {
            playNote(channel: channel, key: data1, velocity: data2);
          } else {
            stopNote(channel: channel, key: data1);
          }
          break;
        case 0x80:
          // Note Off: same rationale — no state update, audio only.
          stopNote(channel: channel, key: data1);
          break;
        case 0xB0:
          if (ccMappingService != null) {
            ccMappingService!.updateLastEvent('CC', channel, data1, data2);
            // Fed for every CC, mapped or not, so the detector already knows
            // where a ribbon was when a mapping gets its release value.
            final isRelease = ccMappingService!.releaseDetector
                .observe(channel, data1, data2);
            final mappings = ccMappingService!.getMappings(data1);
            if (mappings.isNotEmpty) {
              for (final mapping in mappings) {
                final value =
                    mapping.effectiveValue(data2, isRelease: isRelease);
                _dispatchCcMapping(mapping.target, channel, value);
              }
              return;
            }
          }
          // Default: send normal CC (no mapping matched).
          setControlChange(channel: channel, controller: data1, value: data2);
          break;
        case 0xE0:
          int pitchValue = (data2 << 7) | data1;
          setPitchBend(channel: channel, value: pitchValue);
          break;
        case 0xD0:
          setControlChange(
            channel: channel,
            controller: aftertouchDestCc.value,
            value: data1,
          );
          break;
      }
    }
  }

  /// Plays a MIDI note, applying Scale Locking or Jam Mode snapping algorithms if active.
  ///
  /// **Snapping Architecture:**
  /// If snapping is required, the input [key] is transposed to the nearest valid note in the scale.
  /// This mapping (`input -> played`) is saved in `activeKeyMappings` so [stopNote]
  /// correctly stops the transposed pitch later even if the scale has moved on.
  /// Updates the active-note set for a channel **without** routing to FluidSynth
  /// or flutter_midi_pro. Use for VST3 slots where audio is handled externally.
  /// Updates [activeNotes] for a channel without emitting audio (VST3 / MIDI-only slots).
  ///
  /// Deferred to the event queue for the same reason as [playNote]: the VST3
  /// audio call happens before this in the caller, and we must not block
  /// pending MIDI bytes with a synchronous [ValueNotifier] rebuild.
  void noteOnUiOnly({required int channel, required int key}) {
    Timer(Duration.zero, () {
      final current = Set<int>.from(channels[channel].activeNotes.value);
      current.add(key);
      channels[channel].activeNotes.value = current;
      activeNotesRevision.value++;
    });
  }

  void noteOffUiOnly({required int channel, required int key}) {
    Timer(Duration.zero, () {
      final current = Set<int>.from(channels[channel].activeNotes.value);
      current.remove(key);
      channels[channel].activeNotes.value = current;
      activeNotesRevision.value++;
    });
  }

  /// Snaps [key] to the Xen scale locked onto [channel], or returns null when
  /// no Xen slot is driving that channel.
  ///
  /// Xen takes priority over both the classic per-channel lock and Jam Mode:
  /// its root is latched by an explicit player gesture, so it is the most
  /// deliberate of the three and should not be overridden by a chord detector.
  int? _snapKeyToXen(int channel, int key) {
    final lock = xenScaleLocks.value[channel];
    final allowed = lock?.allowedPitchClasses;
    // Empty rather than absent when the player has turned the snap stage off,
    // or the scale is one that allows every key (a temperament, slendro).
    if (allowed == null || allowed.isEmpty) return null;
    return _snapKeyToPitchClasses(key, allowed);
  }

  /// Move [key] to the nearest pitch belonging to [allowed].
  ///
  /// Searches outward a semitone at a time, testing downward before upward so
  /// that a tie resolves to the lower note — the same convention
  /// [_snapKeyToScale] and [GFXenPlugin] use, which keeps a snapped melody
  /// from drifting upward over a long run.
  int _snapKeyToPitchClasses(int key, Set<int> allowed) {
    if (allowed.contains(key % 12)) return key;
    for (var distance = 1; distance <= 6; distance++) {
      final down = key - distance;
      if (down >= 0 && allowed.contains(down % 12)) return down;
      final up = key + distance;
      if (up <= 127 && allowed.contains(up % 12)) return up;
    }
    return key;
  }

  /// Returns the scale-snapped note for [channel] and [key] without any
  /// side effects (no audio routed, no UI state changed, no mapping stored).
  ///
  /// Applies, in priority order: a Xen scale lock, the classic per-channel
  /// scale lock, then GFPA Jam Mode. Returns [key] unchanged when no lock is
  /// active.
  ///
  /// Used by external MIDI routing in [RackScreen] to snap notes before they
  /// are forwarded through patch cables — keeping the same pitch correction
  /// that the on-screen piano and [playNote] apply.
  int snapNoteForChannel(int channel, int key) {
    // Xen — the player's own latched scale wins over any detected harmony.
    final xen = _snapKeyToXen(channel, key);
    if (xen != null) return xen;

    // Classic per-channel scale lock (UI toggle on each GFK slot).
    if (channels[channel].isScaleLocked.value &&
        channels[channel].lastChord.value != null) {
      return _snapKeyToScale(
        key,
        channels[channel].lastChord.value!,
        channels[channel].currentScaleType.value,
      );
    }
    // GFPA Jam Mode — snap if this channel is a declared follower.
    for (final entry in gfpaJamEntries.value) {
      if (entry.followerCh == channel) {
        return _snapKeyToGfpaJam(key, entry);
      }
    }
    return key;
  }

  /// Plays a note on [channel], prioritising audio over UI updates.
  ///
  /// **Audio-first design:**
  /// All [ValueNotifier] writes (`activeNotes`, chord detection) are deferred
  /// to `Timer(Duration.zero)`, which places them in the Dart event queue.
  /// Pending [ReceivePort] messages from the MIDI isolate (subsequent chord
  /// bytes) are already in the event queue and are therefore processed —
  /// playing their audio — before any widget rebuild runs.
  ///
  /// This eliminates the per-note widget-rebuild delay that caused simultaneous
  /// chord notes to sound at different times on both MIDI controllers and the
  /// on-screen keyboard (e.g. when a Harmonizer generates multiple voices).
  ///
  /// [snap] false plays [key] as given: loop playback replays pitches that
  /// were already snapped when they were recorded. [recordable] false keeps
  /// the note away from [onNoteVoiced] (drums, loop playback).
  void playNote({
    required int channel,
    required int key,
    required int velocity,
    bool snap = true,
    bool recordable = true,
  }) {
    final midiControllerOnly = channels[channel].soundfontPath ==
        kMidiControllerOnlySoundfont;

    // (Historical) Pre-emptively reset pitch bend and modulation CC to
    // neutral before the note-on, so a new voice never inherits stale
    // expressive state from a previous gesture. Dropped in v2.12.6 because
    // the two extra synchronous calls per note were the single biggest
    // latency contributor on Android (method-channel serialisation) and
    // couldn't explain any observed bug on Linux/macOS either. If note-on
    // voices ever start playing with unexpected bend/mod carry-over,
    // restore these two lines:
    //
    //     if (!midiControllerOnly) {
    //       setPitchBend(channel: channel, value: 8192);
    //       setControlChange(channel: channel, controller: 1, value: 0);
    //     }
    //
    // Alternative if restoration is needed: track last-sent pitch-bend /
    // CC values in ChannelState and only fire the reset when the tracked
    // value is non-neutral — gives the same correctness with near-zero
    // latency cost on the common case.

    // Compute the pitch to actually play (Xen / scale lock / Jam Mode snapping).
    // Pure arithmetic — no ValueNotifier reads that could trigger rebuilds.
    //
    // Skip snapping for native-oscillator instruments (stylophone / theremin):
    // their pitch is determined by the user's finger position or by MIDI FX
    // output — double-snapping would shift the note a second time.
    final sfPath = channels[channel].soundfontPath;
    final isNativeOsc = sfPath == stylophoneMode || sfPath == thereminMode;
    final skipSnap = isNativeOsc || !snap;
    int keyToPlay = key;
    final xenSnapped = skipSnap ? null : _snapKeyToXen(channel, key);
    if (xenSnapped != null) {
      keyToPlay = xenSnapped;
    } else if (!skipSnap &&
        channels[channel].isScaleLocked.value &&
        channels[channel].lastChord.value != null) {
      keyToPlay = _snapKeyToScale(
        key,
        channels[channel].lastChord.value!,
        channels[channel].currentScaleType.value,
      );
    } else if (!skipSnap) {
      for (final entry in gfpaJamEntries.value) {
        if (entry.followerCh == channel) {
          keyToPlay = _snapKeyToGfpaJam(key, entry);
          break;
        }
      }
    }

    if (keyToPlay != key) {
      // Plain Map write — no ValueNotifier, no rebuild.
      channels[channel].activeKeyMappings[key] = keyToPlay;
    }

    // If another key already owns the snapped pitch, release it first so the
    // synth doesn't double-voice the same note.
    // Skipped for monophonic native-oscillator instruments (stylophone /
    // theremin) — they inherently play one note at a time and have no
    // FluidSynth voices to release.
    final currentOwner = channels[channel].snappedKeyOwners[keyToPlay];
    if (currentOwner != null && currentOwner != key && !midiControllerOnly && !isNativeOsc) {
      if (sfPath == riffMode) {
        riffSink?.riffNoteOff(channel, keyToPlay);
      } else if (!kIsWeb && (Platform.isLinux || Platform.isMacOS || Platform.isWindows)) {
        AudioInputFFI().keyboardNoteOff(channel, keyToPlay);
      } else {
        // Android hot path: direct FFI (see `playNote` branch below for
        // the latency rationale).
        final sfId = _getSfIdForChannel(channel);
        if (sfId != -1) {
          _synthNoteOff(sfId, channel, keyToPlay);
        }
      }
    }
    // Plain Map write — no ValueNotifier, no rebuild.
    channels[channel].snappedKeyOwners[keyToPlay] = key;

    // ── AUDIO FIRST ────────────────────────────────────────────────────────
    // Emit sound before touching any Flutter state. Reading isMuted.value is
    // a cheap read (no side-effects); audio is skipped when the channel is
    // muted, but UI tracking (activeNotes) still runs in the deferred block.
    if (!channels[channel].isMuted.value && !midiControllerOnly) {
      if (sfPath == stylophoneMode) {
        // Convert MIDI note → Hz (A4 = 440 Hz = MIDI 69, equal temperament).
        final hz = 440.0 * pow(2.0, (keyToPlay - 69.0) / 12.0);
        AudioInputFFI().styloNoteOn(hz);
        // When the chiptune arp is active, also update the base note so
        // the C-side arp engine knows where to apply semitone offsets.
        AudioInputFFI().styloSetChipArpBaseNote(keyToPlay);
        // Track the held note (for polyphonic held-note set on a mono synth).
        final styloPlugin = GFPluginRegistry.instance
            .findById('com.grooveforge.stylophone') as GFStyloPhonePlugin?;
        styloPlugin?.trackNoteOn(keyToPlay);
      } else if (sfPath == riffMode) {
        // Polyphonic and snapped like a keyboard; the guitar itself decides
        // which string plays the note.
        riffSink?.riffNoteOn(channel, keyToPlay, velocity);
      } else if (sfPath == thereminMode) {
        // Convert MIDI note → Hz and velocity → volume [0, 1].
        final hz = 440.0 * pow(2.0, (keyToPlay - 69.0) / 12.0);
        AudioInputFFI().thereminSetPitchHz(hz);
        AudioInputFFI().thereminSetVolume(velocity / 127.0);
      } else if (!kIsWeb && (Platform.isLinux || Platform.isMacOS || Platform.isWindows)) {
        AudioInputFFI().keyboardNoteOn(channel, keyToPlay, velocity);
      } else {
        // Android hot path: direct FFI into libnative-lib.so's
        // `gf_native_note_on` wrapper, bypassing the flutter_midi_pro
        // method channel → Kotlin audioExecutor → JNI chain that added
        // ~1–3ms of serialisation per call. Per-note latency drops from
        // ~9ms (when the two pre-emptive resets below were still firing
        // before we dropped them) to ~0.3ms. Chord notes no longer
        // stagger because every note reaches `fluid_synth_noteon`
        // synchronously inside the same Dart microtask.
        final sfId = _getSfIdForChannel(channel);
        if (sfId != -1) {
          _synthNoteOn(sfId, channel, keyToPlay, velocity);
        }
      }
    }

    // Report the pitch actually played to the looper (after the audio call,
    // so recording never delays the sound).
    if (recordable && !midiControllerOnly) {
      onNoteVoiced?.call(channel, true, keyToPlay, velocity);
    }

    // ── UI STATE DEFERRED ──────────────────────────────────────────────────
    // Timer(Duration.zero) goes into the event queue — after any already-queued
    // ReceivePort messages (remaining MIDI bytes for simultaneous chord notes
    // or additional Harmonizer voices). Each note reschedules this work; the
    // last one in a burst wins and the rebuild happens once, after all audio.
    Timer(Duration.zero, () {
      final updated = Set<int>.from(channels[channel].activeNotes.value);
      updated.add(key);
      channels[channel].activeNotes.value = updated;
      activeNotesRevision.value++;
      // Chord detection is gated by mute (same semantics as before).
      if (!channels[channel].isMuted.value) {
        _updateChordState(channel, isNoteOn: true);
      }
    });
  }

  /// Stops a note on [channel], prioritising audio over UI updates.
  ///
  /// Audio (note-off FFI/method-channel call) happens synchronously.
  /// [activeNotes] and chord detection are deferred to the event queue for
  /// the same reason as in [playNote].
  ///
  /// [snap] false stops [key] as given, without consuming the snap mapping
  /// of a live note on the same key (loop playback). [recordable] false
  /// keeps the note-off away from [onNoteVoiced].
  void stopNote({
    required int channel,
    required int key,
    bool snap = true,
    bool recordable = true,
  }) {
    int keyToStop = key;
    if (snap && channels[channel].activeKeyMappings.containsKey(key)) {
      keyToStop = channels[channel].activeKeyMappings.remove(key)!;
    }

    // ── AUDIO FIRST ────────────────────────────────────────────────────────
    final sfPath = channels[channel].soundfontPath;

    // Monophonic native-oscillator instruments (stylophone / theremin) have
    // exactly one voice — always silence it unconditionally. The polyphonic
    // snappedKeyOwners gate is meaningless for them and can cause stuck notes
    // when the arpeggiator's autonomous tick() and the UI's cleanup note-off
    // disagree about which pitch currently owns the snappedKeyOwners entry.
    if (sfPath == stylophoneMode) {
      channels[channel].snappedKeyOwners.remove(keyToStop);
      // Track the note-off.  Only silence the oscillator when the LAST
      // held note is released — otherwise the mono synth should keep
      // sounding (the chiptune arp or the most-recent note stays active).
      final styloPlugin = GFPluginRegistry.instance
          .findById('com.grooveforge.stylophone') as GFStyloPhonePlugin?;
      final isLastNote = styloPlugin?.trackNoteOff(keyToStop) ?? true;
      if (isLastNote) AudioInputFFI().styloNoteOff();
    } else if (sfPath == thereminMode) {
      channels[channel].snappedKeyOwners.remove(keyToStop);
      AudioInputFFI().thereminSetVolume(0.0);
    } else {
      final currentOwner = channels[channel].snappedKeyOwners[keyToStop];
      if (currentOwner == key) {
        channels[channel].snappedKeyOwners.remove(keyToStop);
        final midiOnly = sfPath == kMidiControllerOnlySoundfont;
        if (!midiOnly) {
          if (sfPath == riffMode) {
            riffSink?.riffNoteOff(channel, keyToStop);
          } else if (!kIsWeb && (Platform.isLinux || Platform.isMacOS || Platform.isWindows)) {
            AudioInputFFI().keyboardNoteOff(channel, keyToStop);
          } else {
            // Android hot path — see `playNote` for the latency rationale.
            final sfId = _getSfIdForChannel(channel);
            if (sfId != -1) {
              _synthNoteOff(sfId, channel, keyToStop);
            }
          }
        }
      }
    }

    if (recordable && sfPath != kMidiControllerOnlySoundfont) {
      onNoteVoiced?.call(channel, false, keyToStop, 0);
    }

    // ── UI STATE DEFERRED ──────────────────────────────────────────────────
    Timer(Duration.zero, () {
      final updated = Set<int>.from(channels[channel].activeNotes.value);
      updated.remove(key);
      channels[channel].activeNotes.value = updated;
      activeNotesRevision.value++;
      _updateChordState(channel, isNoteOn: false);
    });
  }

  /// Schedules a deferred chord-state update for [channel].
  ///
  /// **Why timers only — never direct calls to [_performChordUpdate]:**
  ///
  /// MIDI bytes from a hardware controller arrive one at a time from a
  /// secondary Dart isolate via [ReceivePort] messages. These messages queue
  /// in the main-isolate event loop. A note-on from that path calls [playNote]
  /// which calls this method. If we ran [_performChordUpdate] synchronously
  /// (or via `Future.microtask`, which also runs before the next event-queue
  /// item), the chord analysis and its [ValueNotifier] updates would execute
  /// between the bytes of a chord — blocking notes 2, 3, 4 from being heard
  /// on time.
  ///
  /// Instead, this method only cancels any pending timer and reschedules one.
  /// `Timer(Duration.zero, …)` places the callback in the event queue, after
  /// already-pending [ReceivePort] messages (the remaining chord bytes). Each
  /// subsequent note cancels the previous timer, so [_performChordUpdate] runs
  /// exactly once — after the full chord has been processed and all notes are
  /// in [activeNotes].
  ///
  /// **Stabilization delays:**
  /// - Note On  → `Duration.zero` (fires after all pending MIDI bytes, so the
  ///   full chord is visible when the callback runs).
  /// - Note Off → 50 ms grace period so the chord identity is preserved while
  ///   fingers lift at slightly different times (human timing imperfection).
  void _updateChordState(int channel, {required bool isNoteOn}) {
    if (channels[channel].isScaleLocked.value) return;

    // Cancel any in-flight update — we will reschedule below.
    _chordUpdateTimers[channel]?.cancel();

    final delay = isNoteOn
        ? Duration.zero                       // event-queue; after MIDI bytes
        : const Duration(milliseconds: 50);   // grace period for finger release

    _chordUpdateTimers[channel] = Timer(delay, () {
      _chordUpdateTimers[channel] = null;
      final notes = channels[channel].activeNotes.value;
      if (notes.isNotEmpty) {
        _performChordUpdate(channel, notes);
      } else if (!isNoteOn) {
        // Total release: keep peak-chord identity (no update), reset count.
        _lastNoteCounts[channel] = 0;
      }
    });
  }

  /// Physically runs the [ChordDetector] algorithm on the active notes and caches the result.
  ///
  /// If Jam Mode is active and this channel is the Master, it immediately calculates the
  /// new allowed pitch classes for the deduced scale and propagates them to all Slave channels.
  void _performChordUpdate(int channel, Set<int> notes) {
    final format =
        notationFormat.value.toLowerCase() == 'solfege'
            ? NotationFormat.solfege
            : NotationFormat.standard;
    final match = ChordDetector.identifyChord(notes, format: format);
    if (match != null) {
      channels[channel].lastChord.value = match;
    }
    _lastNoteCounts[channel] = notes.length;

    // Classic per-channel scale lock: update this channel's own validPitchClasses.
    if (match != null && channels[channel].isScaleLocked.value) {
      final info = _getScaleInfo(
        match,
        channels[channel].currentScaleType.value,
      );
      final root = match.rootPc;
      final allowedPcs = info.intervals.map((i) => (root + i) % 12).toSet();
      channels[channel].validPitchClasses.value = allowedPcs;
    }

    // Propagate validPitchClasses to GFPA Jam Mode followers watching this channel
    for (final entry in gfpaJamEntries.value.where((e) => e.masterCh == channel)) {
      final followerCh = entry.followerCh;
      if (followerCh < 0 || followerCh >= 16) continue;
      if (entry.bassNoteMode) {
        // Bass note: root is the lowest currently active note
        if (notes.isNotEmpty) {
          final rootPc = notes.reduce(min) % 12;
          final intervals = _gfpaBassNoteIntervals(entry.scaleType);
          final pcs = intervals.map((i) => (rootPc + i) % 12).toSet();
          _lastBassScalePcs[followerCh] = pcs;
          if (_shouldUpdateLockedScale(entry, followerCh)) {
            channels[followerCh].validPitchClasses.value = pcs;
            _bpmLockedScalePcs[followerCh] = pcs;
          }
        }
        // When notes are empty keep the previous scale so the piano stays highlighted
      } else {
        // Chord mode: use the detected chord root
        final effectiveMatch = match ?? channels[channel].lastChord.value;
        if (effectiveMatch != null) {
          final info = _getScaleInfo(effectiveMatch, entry.scaleType);
          final allowedPcs =
              info.intervals.map((i) => (effectiveMatch.rootPc + i) % 12).toSet();
          if (_shouldUpdateLockedScale(entry, followerCh)) {
            channels[followerCh].validPitchClasses.value = allowedPcs;
            _bpmLockedScalePcs[followerCh] = allowedPcs;
          }
        }
      }
    }
  }

  /// Mirrors Xen's scale locks into the per-channel [validPitchClasses] that
  /// the virtual piano greys its out-of-scale keys from.
  ///
  /// Channels that a Xen slot has stopped driving are only cleared when no
  /// other lock owns them — [_propagateJamScaleUpdate] then decides what they
  /// should show, exactly as it would have without Xen.
  void _propagateXenScaleUpdate() {
    final locks = xenScaleLocks.value;
    for (var ch = 0; ch < 16; ch++) {
      final allowed = locks[ch]?.allowedPitchClasses;
      if (allowed != null && allowed.isNotEmpty) {
        channels[ch].validPitchClasses.value = allowed;
      } else if (_lastXenLockedChannels.contains(ch)) {
        channels[ch].validPitchClasses.value = null;
      }
    }
    _lastXenLockedChannels
      ..clear()
      ..addAll(locks.keys);
    // Hand the channels Xen just released back to Jam Mode's bookkeeping.
    _propagateJamScaleUpdate();
  }

  /// Channels the previous [xenScaleLocks] value covered, so a channel that
  /// drops out of the map can be cleared exactly once.
  final Set<int> _lastXenLockedChannels = {};

  /// Whether something keeps channel [channel] (0-15) in a scale: a Xen slot,
  /// Jam Mode following it, or the keyboard's own scale lock.
  ///
  /// This is about the patch, not the moment: a Jam Mode follower counts
  /// even before its master has played a chord. A MIDI FX locks its notes
  /// to a channel's scale only when this says there is one.
  bool channelHasScaleLock(int channel) {
    if (channel < 0 || channel >= 16) return false;
    if (xenScaleLocks.value.containsKey(channel)) return true;
    if (gfpaJamEntries.value.any((e) => e.followerCh == channel)) return true;
    return channels[channel].isScaleLocked.value;
  }

  /// Forces a resynchronization of valid pitch classes across all channels.
  ///
  /// Called when GFPA jam entries change (follower map, scale type, etc.).
  /// Clears non-follower channel constraints, then propagates scales to GFPA followers.
  void _propagateJamScaleUpdate() {
    final gfpaFollowers = gfpaJamEntries.value.map((e) => e.followerCh).toSet();
    // Clear per-follower caches for channels that are no longer followers.
    _lastBassScalePcs.removeWhere((ch, _) => !gfpaFollowers.contains(ch));
    _bpmLockedScalePcs.removeWhere((ch, _) => !gfpaFollowers.contains(ch));
    _lastScaleLockTime.removeWhere((ch, _) => !gfpaFollowers.contains(ch));

    // ── Clear non-GFPA-follower channels ──────────────────────────────────
    for (int i = 0; i < 16; i++) {
      if (gfpaFollowers.contains(i)) continue;
      // A Xen slot owns this channel's highlighting — clearing it here would
      // make the greyed-out keys flicker off whenever any jam entry changed.
      if (xenScaleLocks.value.containsKey(i)) continue;
      if (!channels[i].isScaleLocked.value) {
        channels[i].validPitchClasses.value = null;
      } else {
        final match = channels[i].lastChord.value;
        if (match != null) {
          final info = _getScaleInfo(match, channels[i].currentScaleType.value);
          final root = match.rootPc;
          channels[i].validPitchClasses.value =
              info.intervals.map((interv) => (root + interv) % 12).toSet();
        }
      }
    }

    if (gfpaJamEntries.value.isEmpty) {
      stateNotifier.value++;
      return;
    }

    // ── GFPA Jam: propagate scale to GFPA follower channels ──────────────
    for (final entry in gfpaJamEntries.value) {
      _applyJamEntry(entry);
    }

    stateNotifier.value++;
  }

  /// Sets the scale of [entry]'s follower channel from its master's chord
  /// (or its bass note, in bass-note mode).
  void _applyJamEntry(GFpaJamEntry entry) {
    final followerCh = entry.followerCh;
    if (followerCh < 0 || followerCh >= 16) return;
    if (entry.bassNoteMode) {
      final rootPc = _jamBassPc(entry);
      if (rootPc != null) {
        final intervals = _gfpaBassNoteIntervals(entry.scaleType);
        final pcs = intervals.map((i) => (rootPc + i) % 12).toSet();
        channels[followerCh].validPitchClasses.value = pcs;
        _lastBassScalePcs[followerCh] = pcs;
      } else {
        channels[followerCh].validPitchClasses.value = null;
      }
    } else {
      final masterChord = _jamChord(entry);
      if (masterChord != null) {
        final info = _getScaleInfo(masterChord, entry.scaleType);
        channels[followerCh].validPitchClasses.value =
            info.intervals.map((i) => (masterChord.rootPc + i) % 12).toSet();
      } else {
        channels[followerCh].validPitchClasses.value = null;
      }
    }
  }

  /// The song's chord changed (see [songChord]): only the followers of the
  /// song grid change scale.
  ///
  /// Unlike [_propagateJamScaleUpdate], nothing else is touched and
  /// [stateNotifier] is not bumped: the chord usually changes on a
  /// downbeat, and a bump there rebuilt every keyboard of the rack at the
  /// very moment the drum and bass notes of the downbeat had to leave,
  /// delaying them. The follower keyboards redraw from their own
  /// `validPitchClasses`.
  void _onSongChordChanged() {
    for (final entry in gfpaJamEntries.value) {
      if (entry.fromSong) _applyJamEntry(entry);
    }
  }

  /// Returns a descriptive name for the effective scale being used.
  String getDescriptiveScaleName(ChordMatch? chord, ScaleType type) {
    if (chord == null) {
      return type.name.toUpperCase();
    }
    return _getScaleInfo(chord, type).name;
  }

  /// Returns the name of the dominant note (typically the 5th) of the current scale.
  String? getDominantNoteName(ChordMatch? chord) {
    if (chord == null) {
      return null;
    }
    // Dominant is 7 semitones (perfect 5th) from root in most western scales used here
    final dominantPc = (chord.rootPc + 7) % 12;
    return _getNoteName(dominantPc);
  }

  String _getNoteName(int midiNote) {
    const noteNames = [
      'C',
      'C#',
      'D',
      'D#',
      'E',
      'F',
      'F#',
      'G',
      'G#',
      'A',
      'A#',
      'B',
    ];
    return noteNames[midiNote % 12];
  }

  /// Constructs a [_ScaleInfo] object containing intervals and a descriptive name for a given [ScaleType].
  ///
  /// This mapping dynamically adjusts based on the chord's quality (Major vs. Minor)
  /// and upper extensions. For example, a "Jazz" scale applied to a m7b5 chord
  /// will automatically yield a Locrian #2 scale instead of a standard Dorian or Aeolian.
  _ScaleInfo _getScaleInfo(ChordMatch chord, ScaleType scaleType) {
    if (scaleType == ScaleType.standard) {
      // The detector's scale is in absolute pitch classes (C = 0), while
      // every caller adds the chord's root to these intervals: measure them
      // from the root first, or an F chord would snap to F + (F major's
      // pitch classes), which is F Mixolydian.
      final root = chord.rootPc;
      final intervals = chord.scalePitchClasses
          .map((pc) => (pc - root) % 12)
          .toSet()
          .toList()
        ..sort();
      String name = 'Standard';

      // Try to match specific mode names for the standard scale
      final modeMap = {
        '0,2,4,5,7,9,11': 'Ionian',
        '0,2,3,5,7,9,10': 'Dorian',
        '0,1,3,5,7,8,10': 'Phrygian',
        '0,2,4,6,7,9,11': 'Lydian',
        '0,2,4,5,7,9,10': 'Mixolydian',
        '0,2,3,5,7,8,10': 'Aeolian',
        '0,1,3,5,6,8,10': 'Locrian',
      };

      final key = intervals.join(',');
      if (modeMap.containsKey(key)) {
        name = modeMap[key]!;
      }

      return _ScaleInfo(intervals: intervals, name: name);
    }

    List<int> intervals;
    String name;

    switch (scaleType) {
      case ScaleType.pentatonic:
        intervals = chord.isMinor ? [0, 3, 5, 7, 10] : [0, 2, 4, 7, 9];
        name = chord.isMinor ? 'Minor Pentatonic' : 'Major Pentatonic';
        break;
      case ScaleType.blues:
        intervals = chord.isMinor ? [0, 3, 5, 6, 7, 10] : [0, 2, 3, 4, 7, 9];
        name = chord.isMinor ? 'Minor Blues' : 'Major Blues';
        break;
      case ScaleType.dorian:
        intervals = [0, 2, 3, 5, 7, 9, 10];
        name = 'Dorian';
        break;
      case ScaleType.mixolydian:
        intervals = [0, 2, 4, 5, 7, 9, 10];
        name = 'Mixolydian';
        break;
      case ScaleType.harmonicMinor:
        intervals = [0, 2, 3, 5, 7, 8, 11];
        name = 'Harmonic Minor';
        break;
      case ScaleType.melodicMinor:
        intervals = [0, 2, 3, 5, 7, 9, 11];
        name = 'Melodic Minor';
        break;
      case ScaleType.wholeTone:
        intervals = [0, 2, 4, 6, 8, 10];
        name = 'Whole Tone';
        break;
      case ScaleType.diminished:
        intervals = [0, 1, 3, 4, 6, 7, 9, 10];
        name = 'Diminished';
        break;
      case ScaleType.jazz:
        if (chord.isMinor) {
          if (chord.suffix == 'm7b5' || chord.suffix.contains('dim')) {
            intervals = [0, 2, 3, 5, 6, 8, 10];
            name = 'Locrian #2';
          } else if (chord.suffix.contains('7') ||
              (chord.extensionsMask & (1 << 9)) != 0) {
            intervals = [0, 2, 3, 5, 7, 9, 10];
            name = 'Dorian';
          } else {
            intervals = [0, 2, 3, 5, 7, 8, 10];
            name = 'Aeolian';
          }
        } else if (chord.suffix.contains('7') &&
            !chord.suffix.contains('maj7')) {
          bool isAltered = (chord.extensionsMask & 0x10A) != 0;
          if (isAltered) {
            intervals = [0, 1, 3, 4, 6, 8, 10];
            name = 'Altered Scale';
          } else if ((chord.extensionsMask & (1 << 6)) != 0) {
            intervals = [0, 2, 4, 6, 7, 9, 10];
            name = 'Lydian Dominant';
          } else {
            intervals = [0, 2, 4, 5, 7, 9, 10];
            name = 'Mixolydian';
          }
        } else {
          if ((chord.extensionsMask & (1 << 6)) != 0) {
            intervals = [0, 2, 4, 6, 7, 9, 11];
            name = 'Lydian';
          } else {
            intervals = [0, 2, 4, 5, 7, 9, 11];
            name = 'Ionian';
          }
        }
        break;
      case ScaleType.rock:
        intervals = [0, 2, 3, 4, 7, 9];
        name = 'Rock Hexatonic';
        break;
      case ScaleType.classical:
        intervals =
            chord.isMinor ? [0, 2, 3, 5, 7, 8, 11] : [0, 2, 4, 5, 7, 9, 11];
        name = chord.isMinor ? 'Harmonic Minor' : 'Natural Major';
        break;
      case ScaleType.asiatic:
        intervals = [0, 2, 4, 7, 9];
        name = 'Major Pentatonic';
        break;
      case ScaleType.oriental:
        intervals = [0, 1, 4, 5, 7, 8, 10];
        name = 'Phrygian Dominant';
        break;
      default:
        intervals = [0, 2, 4, 5, 7, 9, 11];
        name = 'Major';
    }

    return _ScaleInfo(intervals: intervals, name: name);
  }

  /// The core algorithm for quantizing "wrong" notes to harmony-correct notes.
  ///
  /// Given an [originalKey] that the user physically pressed, it calculates the closest
  /// mathematically valid MIDI note within the allowed [scaleType] built upon the [chord]'s root.
  /// It searches bidirectionally (up and down) semitone by semitone until a match is found.
  int _snapKeyToScale(int originalKey, ChordMatch chord, ScaleType scaleType) {
    final info = _getScaleInfo(chord, scaleType);
    final root = chord.rootPc;
    final allowedPcs = info.intervals.map((i) => (root + i) % 12).toSet();
    int bestDistance = 999;
    int bestKey = originalKey;
    for (int offset = 0; offset <= 12; offset++) {
      int downKey = originalKey - offset;
      if (allowedPcs.contains(downKey % 12)) {
        if (offset < bestDistance) {
          bestDistance = offset;
          bestKey = downKey;
        }
      }
      int upKey = originalKey + offset;
      if (allowedPcs.contains(upKey % 12)) {
        if (offset < bestDistance) {
          bestDistance = offset;
          bestKey = upKey;
        }
      }
      if (bestDistance < 999) {
        break;
      }
    }
    return bestKey;
  }

  /// Returns true when it is safe to update the locked scale for [followerCh].
  ///
  /// When [entry.bpmLockBeats] > 0 and the transport is playing, the scale is
  /// frozen for one beat-window (measured by wall-clock). The window duration
  /// is `bpmLockBeats * 60 / bpm` seconds. Outside that window (or when the
  /// transport is stopped, or lock is off) this always returns true.
  bool _shouldUpdateLockedScale(GFpaJamEntry entry, int followerCh) {
    if (entry.bpmLockBeats <= 0 || !isPlayingProvider()) return true;
    final bpm = bpmProvider();
    if (bpm <= 0) return true;
    final windowMs = (entry.bpmLockBeats * 60000.0 / bpm).round();
    final last = _lastScaleLockTime[followerCh];
    if (last == null) {
      _lastScaleLockTime[followerCh] = DateTime.now();
      return true;
    }
    if (DateTime.now().difference(last).inMilliseconds >= windowMs) {
      _lastScaleLockTime[followerCh] = DateTime.now();
      return true;
    }
    return false;
  }

  /// Snaps [key] to the nearest in-scale pitch for a GFPA jam [entry].
  ///
  /// In chord mode the scale is derived from the chord detected on [entry.masterCh].
  /// In bass-note mode the lowest active note on [entry.masterCh] becomes the root.
  /// Returns the note that [key] would be snapped to on [channel] if it is a
  int _snapKeyToGfpaJam(int key, GFpaJamEntry entry) {
    final followerCh = entry.followerCh;
    Set<int> scalePcs;

    // BPM lock: when the transport is playing and a lock window is active,
    // snap to the last committed locked scale so snapping stays in sync with
    // the visual shading — both only update on beat-window boundaries.
    if (entry.bpmLockBeats > 0 && isPlayingProvider()) {
      final locked = _bpmLockedScalePcs[followerCh];
      if (locked != null && locked.isNotEmpty) {
        scalePcs = locked;
        // skip real-time computation, jump straight to snapping
        if (scalePcs.isEmpty) return key;
        int bestDistance = 999;
        int bestKey = key;
        for (int offset = 0; offset <= 12; offset++) {
          final down = key - offset;
          if (scalePcs.contains(down % 12) && offset < bestDistance) {
            bestDistance = offset;
            bestKey = down;
          }
          final up = key + offset;
          if (scalePcs.contains(up % 12) && offset < bestDistance) {
            bestDistance = offset;
            bestKey = up;
          }
          if (bestDistance < 999) break;
        }
        return bestKey;
      }
    }

    if (entry.bassNoteMode) {
      final rootPc = _jamBassPc(entry);
      if (rootPc == null) {
        // When no master notes are held, use the last known bass scale so
        // notes can still be snapped to the most recently played root.
        final lastPcs = _lastBassScalePcs[followerCh];
        if (lastPcs == null || lastPcs.isEmpty) return key;
        scalePcs = lastPcs;
      } else {
        scalePcs = _gfpaBassNoteIntervals(entry.scaleType)
            .map((i) => (rootPc + i) % 12)
            .toSet();
      }
    } else {
      final masterChord = _jamChord(entry);
      if (masterChord == null) return key;
      final info = _getScaleInfo(masterChord, entry.scaleType);
      scalePcs = info.intervals
          .map((i) => (masterChord.rootPc + i) % 12)
          .toSet();
    }

    if (scalePcs.isEmpty) return key;

    // Snap to the nearest in-scale pitch class (same bidirectional search as
    // _snapKeyToScale but operating directly on pitch-class sets).
    int bestDistance = 999;
    int bestKey = key;
    for (int offset = 0; offset <= 12; offset++) {
      final down = key - offset;
      if (scalePcs.contains(down % 12) && offset < bestDistance) {
        bestDistance = offset;
        bestKey = down;
      }
      final up = key + offset;
      if (scalePcs.contains(up % 12) && offset < bestDistance) {
        bestDistance = offset;
        bestKey = up;
      }
      if (bestDistance < 999) break;
    }
    return bestKey;
  }

  /// Scale intervals for bass-note detection mode (no chord quality context).
  /// Mirrors GFJamModePlugin._intervalsFor — kept in sync manually.
  /// The chord a Jam entry follows: the song's chord grid, or the chord
  /// detected on its master channel.
  ChordMatch? _jamChord(GFpaJamEntry entry) => entry.fromSong
      ? songChord.value
      : channels[entry.masterCh].lastChord.value;

  /// The root of a Jam entry in bass-note mode: the lowest note held on the
  /// master channel, or the root of the song's chord; null when none.
  int? _jamBassPc(GFpaJamEntry entry) {
    if (entry.fromSong) return songChord.value?.rootPc;
    final active = channels[entry.masterCh].activeNotes.value;
    return active.isEmpty ? null : active.reduce(min) % 12;
  }

  static List<int> _gfpaBassNoteIntervals(ScaleType type) {
    switch (type) {
      case ScaleType.standard:
      case ScaleType.classical:
      case ScaleType.jazz:
        return [0, 2, 4, 5, 7, 9, 11];
      case ScaleType.pentatonic:
      case ScaleType.asiatic:
        return [0, 2, 4, 7, 9];
      case ScaleType.blues:
      case ScaleType.rock:
        return [0, 2, 3, 4, 7, 9];
      case ScaleType.oriental:
        return [0, 1, 4, 5, 7, 8, 10];
      case ScaleType.dorian:
        return [0, 2, 3, 5, 7, 9, 10];
      case ScaleType.mixolydian:
        return [0, 2, 4, 5, 7, 9, 10];
      case ScaleType.harmonicMinor:
        return [0, 2, 3, 5, 7, 8, 11];
      case ScaleType.melodicMinor:
        return [0, 2, 3, 5, 7, 9, 11];
      case ScaleType.wholeTone:
        return [0, 2, 4, 6, 8, 10];
      case ScaleType.diminished:
        return [0, 1, 3, 4, 6, 7, 9, 10];
    }
  }

  /// Executes high-level application actions triggered by mapped hardware CC commands.
  ///
  /// Includes a 250ms debounce for toggle/cycle actions to prevent hardware
  /// drum pads from double-triggering continuous events. Actions include
  /// starting Jam Mode (1007), cycling scales (1008), or sweeping patches (1005).
  /// Dispatches a resolved system action coming from a CC mapping.
  ///
  /// [targetAction] is the system action code (1001-1014).
  /// Routes a single CC mapping target to the appropriate handler.
  ///
  /// Called once per mapping when an incoming CC matches. Multiple mappings
  /// can share the same incoming CC, so this may be called several times
  /// for a single hardware event.
  void _dispatchCcMapping(CcMappingTarget target, int channel, int ccValue) {
    switch (target) {
      case GmCcTarget(:final targetCc, :final targetChannel):
        // Standard GM CC remapping — route by channel mode.
        _sendRemappedCc(targetCc, targetChannel, channel, ccValue);

      case SystemTarget(:final actionCode, :final targetChannel,
            :final muteChannels):
        // Legacy system actions (1001-1014).
        if (actionCode >= 1009) {
          // Looper and mute actions are channel-agnostic.
          _handleSystemCommand(actionCode, channel, ccValue,
              muteChannels: muteChannels);
        } else if (targetChannel == -1) {
          for (int i = 0; i < 16; i++) {
            _handleSystemCommand(actionCode, i, ccValue);
          }
        } else if (targetChannel >= 0 && targetChannel <= 15) {
          _handleSystemCommand(actionCode, targetChannel, ccValue);
        } else {
          _handleSystemCommand(actionCode, channel, ccValue);
        }

      case SlotParamTarget(
          :final slotId,
          :final paramKey,
          :final mode,
          :final directValue
        ):
        onSlotParamCc?.call(slotId, paramKey, mode, ccValue, directValue);

      case SwapTarget(:final slotIdA, :final slotIdB, :final swapCables):
        // Fire on every CC event — some controllers send value=0 on press.
        // The RackScreen debounce (250ms) prevents double-fire from
        // press+release pairs.
        onSwapSlots?.call(slotIdA, slotIdB, swapCables);

      case TransportTarget(:final action):
        onTransportCc?.call(action, ccValue);

      case GlobalTarget(:final action):
        onGlobalCc?.call(action, ccValue);
    }
  }

  /// Sends a remapped GM CC to the target channel(s).
  ///
  /// [targetChannel] routing: -1 = all 16, -2 = same as incoming, 0-15 = specific.
  void _sendRemappedCc(int targetCc, int targetChannel, int incomingChannel,
      int value) {
    if (targetChannel == -1) {
      for (int i = 0; i < 16; i++) {
        _applyRemappedCc(targetCc, i, value);
      }
    } else if (targetChannel == -2) {
      _applyRemappedCc(targetCc, incomingChannel, value);
    } else {
      _applyRemappedCc(targetCc, targetChannel, value);
    }
  }

  /// Applies one resolved [targetCc] to a single [channel].
  ///
  /// Pitch bend is not a CC, so it takes the [setPitchBend] path with the
  /// 7-bit value widened to 14 bits; everything else is a plain CC send.
  void _applyRemappedCc(int targetCc, int channel, int value) {
    if (CcMappingService.isPitchBendTarget(targetCc)) {
      setPitchBend(
          channel: channel, value: CcMappingService.ccToPitchBend(value));
    } else {
      setControlChange(channel: channel, controller: targetCc, value: value);
    }
  }

  /// [incomingChannel] is the MIDI channel on which the original CC arrived (0-15).
  /// [value] is the raw CC value (0-127).
  /// [muteChannels] carries the set of channels to toggle for action 1014;
  /// ignored for all other action codes.
  void _handleSystemCommand(
    int targetAction,
    int incomingChannel,
    int value, {
    Set<int>? muteChannels,
  }) {
    // ── MIDI Looper actions (1009-1013): delegate to LooperEngine ──
    if (targetAction >= 1009 && targetAction <= 1013) {
      onLooperSystemAction?.call(targetAction, value);
      return;
    }

    // ── Audio Looper actions (1015-1016): delegate to AudioLooperEngine ──
    if (targetAction == 1015 || targetAction == 1016) {
      onAudioLooperSystemAction?.call(targetAction, value);
      return;
    }

    // ── Channel mute/unmute action (1014) ───────────────────────────────────
    if (targetAction == 1014) {
      // Toggle the muted state for every channel listed in the mapping.
      for (final ch in muteChannels ?? <int>{}) {
        if (ch >= 0 && ch < channels.length) {
          channels[ch].isMuted.value = !channels[ch].isMuted.value;
        }
      }
      return;
    }

    if ([1001, 1002, 1003, 1004, 1007, 1008].contains(targetAction)) {
      String debounceKey = '${targetAction}_$incomingChannel';
      int now = DateTime.now().millisecondsSinceEpoch;
      int lastTime = (_prefs?.getInt('last_sys_cmd_$debounceKey')) ?? 0;
      if (now - lastTime < 250) {
        return;
      }
      _prefs?.setInt('last_sys_cmd_$debounceKey', now);

      if (targetAction == 1007) {
        channels[incomingChannel].isScaleLocked.value =
            !channels[incomingChannel].isScaleLocked.value;
        // Toasts count channels 1-16 like the player does; the index is 0-15.
        toastNotifier.value = ScaleLockToggledToast(
          channel: incomingChannel + 1,
          locked: channels[incomingChannel].isScaleLocked.value,
        );
        _saveState();
      } else if (targetAction == 1001) {
        cycleChannelSoundfont(incomingChannel, 1);
      } else if (targetAction == 1002) {
        cycleChannelSoundfont(incomingChannel, -1);
      } else if (targetAction == 1003) {
        changePatchIndex(incomingChannel, 1);
      } else if (targetAction == 1004) {
        changePatchIndex(incomingChannel, -1);
      } else if (targetAction == 1008) {
        final currentTypes = ScaleType.values;
        int nextIndex =
            (channels[incomingChannel].currentScaleType.value.index + 1) %
            currentTypes.length;
        channels[incomingChannel].currentScaleType.value =
            currentTypes[nextIndex];
        toastNotifier.value = ScaleTypeChangedToast(
          channel: incomingChannel + 1,
          scaleType: currentTypes[nextIndex],
        );
        _saveState();
      }
    } else if (targetAction == 1005) {
      assignPatchToChannel(incomingChannel, value);
      toastNotifier.value =
          PatchSweepToast(channel: incomingChannel + 1, program: value);
    } else if (targetAction == 1006) {
      assignPatchToChannel(
        incomingChannel,
        channels[incomingChannel].program,
        bank: value,
      );
      toastNotifier.value =
          BankSweepToast(channel: incomingChannel + 1, bank: value);
    }
  }

  /// Cycles to the next/previous loaded soundfont on [channel].
  ///
  /// [delta] is +1 for next, -1 for previous.
  void cycleChannelSoundfont(int channel, int delta) {
    if (loadedSoundfonts.isEmpty) {
      return;
    }
    String? current = channels[channel].soundfontPath;
    int currentIndex = current != null ? loadedSoundfonts.indexOf(current) : -1;
    int nextIndex = (currentIndex + delta) % loadedSoundfonts.length;
    if (nextIndex < 0) {
      nextIndex = loadedSoundfonts.length - 1;
    }
    assignSoundfontToChannel(channel, loadedSoundfonts[nextIndex]);
  }

  /// Changes the MIDI program number on [channel] by [delta] (+1 or -1).
  void changePatchIndex(int channel, int delta) {
    int nextProgram = (channels[channel].program + delta) % 128;
    if (nextProgram < 0) {
      nextProgram = 127;
    }
    assignPatchToChannel(channel, nextProgram);
  }

  void setControlChange({
    required int channel,
    required int controller,
    required int value,
  }) {
    final ccPath = channels[channel].soundfontPath;
    if (ccPath == riffMode) {
      // The guitar takes the mod wheel as vibrato and the sustain pedal.
      riffSink?.riffControlChange(channel, controller, value);
    } else if (ccPath == kMidiControllerOnlySoundfont ||
        ccPath == stylophoneMode ||
        ccPath == thereminMode) {
      // MIDI-controller-only and native-oscillator slots don't use FluidSynth.
      // Stylophone / theremin CC handling could be added here in the future
      // (e.g. CC#1 → vibrato depth).
    } else {
      _sendControlChange(channel: channel, controller: controller, value: value);
    }
  }

  void setPitchBend({required int channel, required int value}) {
    final pbPath = channels[channel].soundfontPath;
    if (pbPath == riffMode) {
      // 14-bit bend, centre 8192, to [-1, 1].
      riffSink?.riffPitchBend(channel, ((value - 8192) / 8192).clamp(-1.0, 1.0));
    } else if (pbPath == kMidiControllerOnlySoundfont ||
        pbPath == stylophoneMode ||
        pbPath == thereminMode) {
      // See [setControlChange] — no internal synth on this channel.
    } else {
      _sendPitchBend(channel: channel, value: value);
    }
  }

  void _sendControlChange({
    required int channel,
    required int controller,
    required int value,
  }) {
    if (channels[channel].soundfontPath == kMidiControllerOnlySoundfont) {
      return;
    }
    if (!kIsWeb && (Platform.isLinux || Platform.isMacOS || Platform.isWindows)) {
      AudioInputFFI().keyboardControlChange(channel, controller, value);
    } else {
      // Android hot path — direct FFI, same latency rationale as playNote.
      int sfId = _getSfIdForChannel(channel);
      if (sfId == -1) sfId = 1;
      _synthControlChange(sfId, channel, controller, value);
    }
  }

  // ─── Microtonal tuning ────────────────────────────────────────────────────

  /// Cent-deviation table currently installed on each channel, keyed by
  /// channel index. Absent means the channel is in plain equal temperament.
  ///
  /// Kept because loading a SoundFont can reset FluidSynth's tuning
  /// assignments, and a scale that silently reverted to equal temperament
  /// would be a very confusing bug to chase — see [reapplyChannelTunings].
  final Map<int, Float64List> _channelTunings = {};

  /// Retune [channel] with a microtonal scale, or return it to equal
  /// temperament when [centsOffsets] is null.
  ///
  /// [centsOffsets] holds 128 deviations in cents from 12-TET, one per MIDI
  /// key — the output of [GFScale.tuningOffsetsFor]. Voices already sounding
  /// are retuned in place, so a scale change under a held chord is audible at
  /// once rather than on the next note.
  ///
  /// Only channels backed by FluidSynth can be retuned this way. VST3
  /// instruments have no equivalent, and channels running a native oscillator
  /// (stylophone, theremin) derive their pitch in Hz before ever reaching a
  /// synth — both are skipped rather than silently ignored downstream.
  ///
  /// A keyboard set to "MIDI controller only" has no synth to retune, but its
  /// table is still kept: the instruments it plays by cable, such as the
  /// Vocoder, take their tuning from the keyboard that plays them
  /// ([channelTuning], [channelTuningRevision]).
  void applyChannelTuning(int channel, Float64List? centsOffsets) {
    if (channel < 0 || channel >= 16) return;

    final path = channels[channel].soundfontPath;
    if (path == stylophoneMode || path == thereminMode) return;
    final hasSynth = path != kMidiControllerOnlySoundfont;

    if (centsOffsets == null) {
      // Only reach for the synth when there is something to undo. Selecting an
      // equal-tempered scale clears the tuning, and doing that unconditionally
      // fired a native call on every such change — and on a freshly built rack,
      // before any audio library was even needed.
      if (_channelTunings.remove(channel) == null) return;
      if (hasSynth) _clearTuning(channel);
      channelTuningRevision.value++;
      return;
    }
    if (centsOffsets.length != 128) return;
    _channelTunings[channel] = centsOffsets;
    if (hasSynth) _sendTuning(channel, centsOffsets);
    channelTuningRevision.value++;
  }

  /// The tuning table of [channel] (128 cents offsets from equal
  /// temperament), or null when it plays in equal temperament.
  Float64List? channelTuning(int channel) => _channelTunings[channel];

  /// Bumped whenever a channel's tuning table changes, so the instruments
  /// that borrow a keyboard's tuning can follow it.
  final ValueNotifier<int> channelTuningRevision = ValueNotifier(0);

  /// Reinstall every tuning table this engine believes is active.
  ///
  /// Loading a SoundFont with FluidSynth's reset flag clears channel tuning
  /// assignments, which would leave a maqam playing back as equal temperament
  /// with nothing to indicate why. Call this after any SoundFont load.
  void reapplyChannelTunings() {
    _channelTunings.forEach((channel, table) {
      if (channels[channel].soundfontPath == kMidiControllerOnlySoundfont) {
        return; // nothing to retune: the table is only kept for cables
      }
      _sendTuning(channel, table);
    });
  }

  /// Reinstall the tuning table of [channel] alone, if it has one — for an
  /// instrument whose engine was just created on a channel already retuned,
  /// such as a Riff guitar, which starts in equal temperament.
  void reapplyChannelTuning(int channel) {
    final table = _channelTunings[channel];
    if (table == null) return;
    if (channels[channel].soundfontPath == kMidiControllerOnlySoundfont) return;
    _sendTuning(channel, table);
  }

  void _sendTuning(int channel, Float64List centsOffsets) {
    // A Riff guitar is not FluidSynth: it takes the table through the rack,
    // which knows which guitar sits on the channel.
    if (channels[channel].soundfontPath == riffMode) {
      riffSink?.riffSetTuning(channel, centsOffsets);
      return;
    }
    if (!kIsWeb && (Platform.isLinux || Platform.isMacOS || Platform.isWindows)) {
      AudioInputFFI().keyboardSetKeyTuning(channel, centsOffsets);
    } else {
      final sfId = _getSfIdForChannel(channel);
      if (sfId == -1) return;
      AudioInputFFI().gfNativeSetKeyTuning(sfId, channel, centsOffsets);
    }
  }

  void _clearTuning(int channel) {
    if (channels[channel].soundfontPath == riffMode) {
      riffSink?.riffSetTuning(channel, null);
      return;
    }
    if (!kIsWeb && (Platform.isLinux || Platform.isMacOS || Platform.isWindows)) {
      AudioInputFFI().keyboardClearTuning(channel);
    } else {
      final sfId = _getSfIdForChannel(channel);
      if (sfId == -1) return;
      AudioInputFFI().gfNativeClearTuning(sfId, channel);
    }
  }

  void _sendPitchBend({required int channel, required int value}) {
    if (channels[channel].soundfontPath == kMidiControllerOnlySoundfont) {
      return;
    }
    if (!kIsWeb && (Platform.isLinux || Platform.isMacOS || Platform.isWindows)) {
      AudioInputFFI().keyboardPitchBend(channel, value);
    } else {
      // Android hot path — direct FFI, same latency rationale as playNote.
      int sfId = _getSfIdForChannel(channel);
      if (sfId == -1) sfId = 1;
      _synthPitchBend(sfId, channel, value);
    }
  }

  Future<void> resetAllPreferences() async {
    if (_prefs == null) {
      return;
    }
    await _prefs!.clear();
    loadedSoundfonts.clear();
    _sfPathToIdMobile.clear();
    _sfPathToIdLinux.clear();
    _channelSlotSfId.clear();
    _channelSlotSfPath.clear();
    _synthChannels = const {};
    sf2Presets.clear();
    for (int i = 0; i < 16; i++) {
      channels[i] = ChannelState();
    }
    dragToPlay.value = true;
    verticalGestureAction.value = GestureAction.vibrato;
    horizontalGestureAction.value = GestureAction.glissando;
    aftertouchDestCc.value = 1;
    notationFormat.value = 'Standard';
    pianoKeysToShow.value = 22;
    pianoVelocity.value = 0;
    playStripKeysToShow.value = 0;
    playStripKeyHeight.value = KeyHeightOption.normal;
    playStripVerticalAction.value = null;
    playStripHorizontalAction.value = null;
    vocoderInputDeviceIndex.value = -1;
    vocoderInputAndroidDeviceId.value = -1;
    _isInitialized = false;
    await init();
    stateNotifier.value++;
    toastNotifier.value = PreferencesResetToast();
  }
}

class _ScaleInfo {
  final List<int> intervals;
  final String name;
  _ScaleInfo({required this.intervals, required this.name});
}
