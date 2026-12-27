import 'dart:convert';
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../models/engine_toast.dart';
import '../models/cabinet_ir.dart';
import '../models/chip_model.dart';
import '../models/bass_generator_plugin_instance.dart';
import '../models/drum_generator_plugin_instance.dart';
import '../models/gfpa_plugin_instance.dart';
import '../models/harmonizer_voicing.dart';
import '../models/vocoder_settings.dart';
import '../models/keyboard_display_config.dart';
import '../models/audio_looper_plugin_instance.dart';
import '../models/live_input_source_plugin_instance.dart';
import '../models/plugin_instance.dart';
import '../models/grooveforge_keyboard_plugin.dart';
import '../constants/soundfont_sentinels.dart';
import '../models/vst3_plugin_instance.dart';
import '../plugins/gf_stylophone_plugin.dart';
import '../plugins/gf_xen_plugin.dart';
import 'audio_engine.dart';
import 'gfpa_android_bindings.dart' show kMaxChips;
import '../models/library_sound.dart';
import 'looper_engine.dart' show kProjectLooperId;
import 'audio_input_ffi.dart';
import '../models/audio_port_id.dart';
import 'audio_graph.dart';
import 'sound_library.dart';
import 'cc_mapping_service.dart';
import 'cc_param_registry.dart';
import 'custom_plugin_library.dart';
import 'drum_pattern_registry.dart';
import 'native_instrument_controller.dart';
import 'transport_engine.dart';
import 'vst_host_service.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';

/// Manages the ordered list of plugin slots in the GrooveForge rack.
///
/// Each [PluginInstance] in [plugins] corresponds to one synthesizer lane
/// with its own MIDI channel and sound source. Per-slot Jam Mode configuration
/// (enabled flag + chosen master slot) is stored on [GFpaPluginInstance]
/// and synced to [AudioEngine.jamFollowerMap] after every mutation.
///
/// When a slot is deleted, [RackState] also notifies [AudioGraph] so that any
/// dangling MIDI/Audio cables connected to the removed slot are cleaned up.
///
/// Persistence is handled externally by [ProjectService], which calls
/// [toJson] / [loadFromJson] and manages .gf file I/O. [RackState] itself
/// notifies an optional [onChanged] callback after every mutation so that
/// the project service can trigger an autosave.
class RackState extends ChangeNotifier {
  final AudioEngine _engine;
  final TransportEngine _transport;
  final AudioGraph _audioGraph;

  final List<PluginInstance> _plugins = [];

  /// Ids of the modules folded down to their header. Purely visual: a folded
  /// module keeps playing and processing. Saved with the project as a
  /// `collapsed` key in each module's JSON, which every module's own
  /// `fromJson` ignores, so older projects load unchanged.
  final Set<String> _collapsed = {};

  /// JSON key that marks a folded module in a saved project.
  static const String collapsedJsonKey = 'collapsed';

  /// JSON key of a module's user-given name in a saved project. Like
  /// [collapsedJsonKey], added by the rack and ignored by every module's own
  /// `fromJson`, so older projects load unchanged.
  static const String customNameJsonKey = 'customName';

  /// Longest name a module can be given.
  static const int maxCustomNameLength = 40;

  /// Initialized [GFMidiDescriptorPlugin] instances keyed by rack slot ID.
  ///
  /// Populated by [GFpaDescriptorSlotUI] via [registerMidiFxPlugin] when a
  /// MIDI FX slot mounts, and cleared by [unregisterMidiFxPlugin] when it
  /// unmounts. The apply method [applyMidiFxForChannel] reads from this map
  /// to transform events before dispatch.
  final Map<String, GFMidiDescriptorPlugin> _midiFxInstances = {};

  /// Initialized [GFDescriptorPlugin] instances for descriptor-backed **audio
  /// effects** (reverb, delay, EQ, compressor, chorus, wah, …), keyed by rack
  /// slot ID.
  ///
  /// The rack is a lazy [ListView.builder] — off-screen slot
  /// widgets never mount, so any audio-critical work done in their
  /// `initState` (creating the Dart plugin, initialising the native DSP,
  /// syncing saved parameters) would silently skip. We therefore own the
  /// audio-effect plugin lifetime here in [RackState] and populate this map
  /// eagerly at project-load and add-plugin time.
  final Map<String, GFDescriptorPlugin> _audioEffectInstances = {};

  /// User `.gfpd` effect slots whose graph could not be built natively, so
  /// they show a panel but leave the sound unchanged. Their panel says so.
  final Set<String> _silentEffectSlots = {};

  /// Param-change notifier per audio-effect slot.
  ///
  /// Shared ownership: [RackState] creates the notifier alongside the plugin
  /// and subscribes [_onAudioEffectParamChanged]; the slot widget reads it
  /// out and hands it to [GFDescriptorPluginUI] so knob turns increment it
  /// exactly as before. The listener writes `plugin.getState()` back into the
  /// model, pushes the changes to the native DSP, and schedules an autosave.
  final Map<String, ValueNotifier<int>> _audioEffectParamNotifiers = {};

  /// Called after every mutation; use to trigger autosave.
  VoidCallback? onChanged;

  // Tracks transport settings to detect user-driven changes and trigger
  // autosave (TransportEngine.notifyListeners is not otherwise wired into
  // RackState.onChanged).
  bool _lastMetronomeEnabled = false;
  double _lastBpm = 120.0;
  int _lastTimeSigNumerator = 4;
  int _lastTimeSigDenominator = 4;

  // Debounce timer for BPM saves — nudge fires every 80 ms so we wait until
  // the user stops adjusting before persisting.
  Timer? _bpmSaveDebounce;

  /// Periodic timer that drives arpeggiator ticks on all instrument channels.
  ///
  /// Arpeggiators generate notes autonomously based on wall-clock time, but
  /// [GFMidiGraph.processMidi] is only called when there are incoming user
  /// events. When the user holds a chord and no new events arrive, this timer
  /// fires every ~10 ms and injects an empty event list into each active
  /// MIDI-FX chain so that [ArpeggiateNode.tick()] is invoked, advancing the
  /// step sequence in real time.
  ///
  /// 10 ms corresponds to ±5 ms step-timing jitter — acceptable for musical
  /// use since even 1/32 at 240 BPM is ~31 ms.
  Timer? _midiFxTicker;

  RackState(this._engine, this._transport, this._audioGraph) {
    _audioGraph.endsSignal = _cableEndsSignal;
    _engine.riffSink = _RiffRouter(this);
    // Every note an instrument sounds is reported here, then handed to the
    // MIDI Looper under the slot that plays it.
    _engine.onNoteVoiced = _onEngineNoteVoiced;
    // Riff plays the recorded noises of the FG460s pack once it is loaded.
    _engine.stateNotifier.addListener(_loadRiffNoiseBank);
    _engine.bpmProvider = () => _transport.bpm;
    _engine.isPlayingProvider = () => _transport.isPlaying;
    _transport.onBeat = (bool isDownbeat) {
      if (_transport.metronomeEnabled) {
        _engine.playMetronomeClick(isDownbeat, channel: metronomeChannel());
      }
    };
    _lastMetronomeEnabled = _transport.metronomeEnabled;
    _lastBpm = _transport.bpm;
    _lastTimeSigNumerator = _transport.timeSigNumerator;
    _lastTimeSigDenominator = _transport.timeSigDenominator;
    _transport.addListener(_onTransportChanged);
    // Phase 5.4: whenever the audio graph changes, push the new topological
    // order and routing rules to the native ALSA/CoreAudio processing loop.
    _audioGraph.addListener(_onAudioGraphChanged);
    // Android: a channel's dedicated synth gets a new bus slot id each time it
    // is (re)created, so the GFPA insert chains must be re-registered.
    _engine.channelSynthsRevision.addListener(_onChannelSynthsChanged);

    // Follow scale changes so the Audio Harmonizer's Scale Lock tracks the
    // Xen module (or Jam Mode) live rather than only at slot creation.
    for (final channel in _engine.channels) {
      channel.validPitchClasses.addListener(_onScaleChanged);
    }

    // Held keys, not the identified chord: a harmonizer needs the notes
    // themselves, and ChordDetector reports nothing for shapes it cannot name
    // — two-note chords among them — which would leave those doing nothing.
    //
    // Attached to the engine's own notifier rather than to each channel's.
    // Loading a project replaces the ChannelState objects, which orphans any
    // listener attached to one of them at startup: the notes kept arriving and
    // nothing heard them, so the chord jack did nothing on any real project
    // while working perfectly on a fresh rack.
    _engine.activeNotesRevision.addListener(_onChordChanged);
    // A Vocoder, a Riff or a Chip plays in the tuning of the keyboard cabled
    // into it.
    _engine.channelTuningRevision.addListener(_refreshCabledTunings);

    // Drive arpeggiators with an independent 10 ms tick so they advance even
    // when the user is holding notes and no fresh MIDI events are arriving.
    _midiFxTicker = Timer.periodic(
      const Duration(milliseconds: 10),
      (_) => _tickMidiFx(),
    );
  }

  /// Builds a map of keyboard slot plugin ID → per-slot FluidSynth sfId for
  /// Android GFPA routing — maps rack slot ID → Oboe bus slot sfId.
  ///
  /// Each GF Keyboard slot gets its own FluidSynth instance on Android
  /// (provisioned by [initAndroidKeyboardSlots]).  This map tells
  /// [VstHostService] which bus slot sfId to register each GFPA insert under,
  /// so that an effect connected to keyboard A's output cannot affect keyboard
  /// B's audio path.
  ///
  /// **Drum generators** are also included: they render MIDI events through
  /// the FluidSynth instance associated with their MIDI channel (typically
  /// channel 10 = percussion slot), so the same `sfIdForChannel` lookup
  /// returns the right bus ID for "cable the drum generator to a looper" or
  /// "cable the drum generator to an effect chain".
  ///
  /// Returns an empty map on all non-Android platforms.
  ///
  /// Public alias: [buildKeyboardSfIds] — exposed so `SplashScreen` and any
  /// other external caller of [VstHostService.syncAudioRouting] can pass the
  /// correct map without reimplementing the channel → sfId lookup.
  Map<String, int> buildKeyboardSfIds() => _buildKeyboardSfIds();

  Map<String, int> _buildKeyboardSfIds() {
    final result = <String, int>{};
    for (final plugin in _plugins) {
      // Use the per-slot dedicated sfId (set by initAndroidKeyboardSlots).
      // If the dedicated synth has not been created yet, sfIdForChannel returns
      // -1 and this slot is omitted from the routing map — GFPA inserts simply
      // have no effect until the next syncAudioRouting after init completes.
      if (plugin is GrooveForgeKeyboardPlugin) {
        final sfId = _engine.sfIdForChannel(plugin.midiChannel - 1);
        if (sfId >= 1) result[plugin.id] = sfId;
      } else if (plugin is DrumGeneratorPluginInstance) {
        // Drum generator MIDI events feed the keyboard FluidSynth on their
        // channel — it rides the same AAudio bus slot.
        final sfId = _engine.sfIdForChannel(plugin.midiChannel - 1);
        if (sfId >= 1) result[plugin.id] = sfId;
      }
    }
    return result;
  }

  /// The MIDI channels (0–15) whose slots play through FluidSynth: every GF
  /// Keyboard and Drum Generator in the rack.
  Set<int> _fluidSynthChannels() => {
        for (final plugin in _plugins)
          if (plugin is GrooveForgeKeyboardPlugin ||
              plugin is DrumGeneratorPluginInstance)
            if (plugin.midiChannel >= 1 && plugin.midiChannel <= 16)
              plugin.midiChannel - 1,
      };

  /// Tells the engine which channels need a dedicated synth on Android (see
  /// [AudioEngine.setAndroidSynthChannels]). Call after any change to which
  /// FluidSynth slots exist or which channels they sit on; soundfont changes
  /// are followed by the engine on its own.
  Future<void> _syncAndroidChannelSynths() =>
      _engine.setAndroidSynthChannels(_fluidSynthChannels());

  /// Whether a routing resync for [_onChannelSynthsChanged] is already queued.
  bool _channelSynthResyncPending = false;

  /// Re-registers the GFPA insert chains after a dedicated synth was created
  /// or released, since its bus slot id changed.
  ///
  /// A project load creates several synths in a row; the resync is deferred
  /// to the next event-loop turn so that burst costs a single rebuild.
  void _onChannelSynthsChanged() {
    if (_channelSynthResyncPending) return;
    _channelSynthResyncPending = true;
    Timer.run(() {
      _channelSynthResyncPending = false;
      VstHostService.instance.syncAudioRouting(
        _audioGraph,
        routedPlugins,
        keyboardSfIds: _buildKeyboardSfIds(),
      );
      _syncBypassStatesToNative();
    });
  }

  /// Creates a dedicated FluidSynth instance on the AAudio bus for every GF
  /// Keyboard and Drum Generator slot in the current rack, on Android only,
  /// and releases the ones the previous project left behind.
  ///
  /// Must be called once after [loadFromJson] or [initDefaults], when the full
  /// plugin list is known.  After this completes, each slot has its own bus
  /// slot ID so GFPA effects can be applied per-slot without bleeding into
  /// other instruments that share the same soundfont file.
  ///
  /// No-op on iOS, desktop, and web.
  Future<void> initAndroidKeyboardSlots() async {
    if (kIsWeb || !Platform.isAndroid) return;
    await _syncAndroidChannelSynths();
    // Push updated sfId map to the native routing layer.
    VstHostService.instance.syncAudioRouting(
      _audioGraph,
      routedPlugins,
      keyboardSfIds: _buildKeyboardSfIds(),
    );
    // Restore bypass states from the project file so the native DSP layer
    // matches the persisted state after a fresh routing rebuild.
    _syncBypassStatesToNative();
  }

  /// Pushes the bypass state of every GFPA effect slot to the native DSP layer.
  ///
  /// Called after [syncAudioRouting] which clears and re-registers all inserts —
  /// the native handles are fresh and default to non-bypassed, so any slots that
  /// were bypassed in the project need their state re-applied.
  void _syncBypassStatesToNative() {
    for (final plugin in _plugins) {
      if (plugin is! GFpaPluginInstance) continue;
      if (plugin.state['__bypass'] == true) {
        VstHostService.instance.setGfpaDspBypass(plugin.id, true);
      }
    }
  }

  /// Called whenever the [AudioGraph] changes (connection added/removed).
  ///
  /// Pushes the updated topological processing order and routing table to the
  /// native audio loop so audio flows through the new cable configuration
  /// immediately without restarting the ALSA/CoreAudio thread.
  void _onAudioGraphChanged() {
    VstHostService.instance.syncAudioRouting(
      _audioGraph,
      routedPlugins,
      keyboardSfIds: _buildKeyboardSfIds(),
    );
    // Re-apply bypass states after a full routing rebuild (inserts are fresh).
    _syncBypassStatesToNative();
    // A cable into a Vocoder decides where its voice and its tuning come from.
    _syncVocoderInputs();
    _refreshCabledTunings();
  }

  void _onTransportChanged() {
    bool saveNow = false;

    // Metronome toggle — save immediately.
    if (_transport.metronomeEnabled != _lastMetronomeEnabled) {
      _lastMetronomeEnabled = _transport.metronomeEnabled;
      saveNow = true;
    }

    // Time signature — save immediately.
    if (_transport.timeSigNumerator != _lastTimeSigNumerator ||
        _transport.timeSigDenominator != _lastTimeSigDenominator) {
      _lastTimeSigNumerator = _transport.timeSigNumerator;
      _lastTimeSigDenominator = _transport.timeSigDenominator;
      saveNow = true;
    }

    if (saveNow) Timer.run(() => onChanged?.call());

    // BPM — debounced: save 1.5 s after the user stops nudging/typing.
    if (_transport.bpm != _lastBpm) {
      _lastBpm = _transport.bpm;
      _bpmSaveDebounce?.cancel();
      _bpmSaveDebounce = Timer(
        const Duration(milliseconds: 1500),
        () => onChanged?.call(),
      );
    }
  }

  /// Called every ~10 ms to drive time-based MIDI FX nodes (e.g. arpeggiators).
  ///
  /// Pipes an empty event list through every registered MIDI FX plugin.
  /// [GFMidiGraph.processMidi] calls [GFMidiNode.tick()] before
  /// [GFMidiNode.processMidi], so arp nodes advance their step sequence and
  /// emit note events even when no user events arrive (e.g. while holding a
  /// chord with no new key presses).
  ///
  /// This covers both connection styles:
  /// - **MIDI cable**: arpeggiator slot reached from a keyboard via
  ///   `_applyMidiChain` in `rack_slot_widget.dart` (no `targetSlotIds` set).
  /// - **targetSlotIds**: arpeggiator configured with explicit target slots
  ///   (used by MIDI-controller-only channels without a cable).
  ///
  /// Arp-generated events carry the correct MIDI channel in their status byte
  /// (inherited from the original user note-on), so `e.midiChannel` is used
  /// directly to route them to the engine rather than looking up slot channels.
  /// That is for the notes that come back to their source; those sent down
  /// the FX's MIDI OUT cables play on the channel of the instrument there.
  void _tickMidiFx() {
    final transport = GFTransportContext(
      bpm: _transport.bpm,
      timeSigNumerator: _transport.timeSigNumerator,
      timeSigDenominator: _transport.timeSigDenominator,
      isPlaying: _transport.isPlaying,
      positionInBeats: _transport.positionInBeats,
    );

    // Tick every registered MIDI FX instance. For non-arp plugins (harmonizer,
    // chord expand) tick() returns [] and processMidi([]) returns [] — no cost.
    for (final entry in _midiFxInstances.entries) {
      // Skip bypassed slots so they don't generate arp output while inactive.
      final slot = _findGfpaById(entry.key);
      if (slot != null && slot.state['__bypass'] == true) continue;
      final plugin = entry.value;
      final events = plugin.processMidi(const [], transport);
      if (events.isEmpty) continue;
      // The generated notes follow the FX's MIDI OUT cables, as played notes
      // do ([_sendMidiFxOutput]); only what reaches the end of a chain comes
      // back here, to the channel it was played on.
      final back = <TimestampedMidiEvent>[];
      _sendMidiFxOutput(entry.key, events, transport, back);
      for (final e in back) {
        // e.midiChannel is the 0-based channel nibble from the status byte.
        final ch = e.midiChannel;
        if (e.isNoteOn) {
          _engine.playNote(channel: ch, key: e.data1, velocity: e.data2);
        } else if (e.isNoteOff) {
          _engine.stopNote(channel: ch, key: e.data1);
        } else if (e.isPitchBend) {
          // Microtone and any future bend-driven FX rely on this path —
          // without it, pitch-bend events generated by tick() are silently
          // dropped and the downstream synth never receives the retuning.
          _engine.setPitchBend(channel: ch, value: e.pitchBendValue);
        }
      }
    }
  }

  @override
  void dispose() {
    _engine.stateNotifier.removeListener(_loadRiffNoiseBank);
    _bpmSaveDebounce?.cancel();
    _midiFxTicker?.cancel();
    _transport.removeListener(_onTransportChanged);
    _audioGraph.removeListener(_onAudioGraphChanged);
    // The graph can outlive this rack: leave it no rule of a gone rack.
    if (_audioGraph.endsSignal == _cableEndsSignal) {
      _audioGraph.endsSignal = null;
    }
    _engine.channelSynthsRevision.removeListener(_onChannelSynthsChanged);
    _engine.activeNotesRevision.removeListener(_onChordChanged);
    _engine.channelTuningRevision.removeListener(_refreshCabledTunings);
    for (final channel in _engine.channels) {
      channel.validPitchClasses.removeListener(_onScaleChanged);
    }
    for (final plugin in _midiFxInstances.values) {
      plugin.dispose();
    }
    _midiFxInstances.clear();
    for (final timer in _pendingVoiceMutes.values) {
      timer.cancel();
    }
    _pendingVoiceMutes.clear();
    for (final slotId in _audioEffectInstances.keys.toList()) {
      _disposeAudioEffectPlugin(slotId);
    }
    super.dispose();
  }

  /// Read-only view of the current plugin list (in display order).
  List<PluginInstance> get plugins => List.unmodifiable(_plugins);

  int get pluginCount => _plugins.length;

  // ─── Initialisation ───────────────────────────────────────────────────────

  /// Populates the rack from a JSON list (e.g., loaded from a .gf file).
  void loadFromJson(List<dynamic> pluginsJson) {
    // Dispose any existing MIDI FX instances before loading new ones.
    for (final plugin in _midiFxInstances.values) {
      plugin.dispose();
    }
    _midiFxInstances.clear();
    // Dispose any existing audio-effect plugin instances too.
    // The sound tracks' hidden instances belong to the looper, which
    // loads its own part of the project: they are kept.
    for (final slotId in _audioEffectInstances.keys.toList()) {
      if (_soundVoices.containsKey(slotId)) continue;
      _disposeAudioEffectPlugin(slotId);
    }

    _plugins.clear();
    _collapsed.clear();
    for (final entry in pluginsJson) {
      try {
        final json = entry as Map<String, dynamic>;
        final plugin = PluginInstance.fromJson(json);
        _plugins.add(plugin);
        if (json[collapsedJsonKey] == true) _collapsed.add(plugin.id);
        final name = json[customNameJsonKey];
        if (name is String && name.trim().isNotEmpty) {
          plugin.customName = name.trim();
        }
      } catch (e) {
        debugPrint('RackState: skipping unknown plugin entry — $e');
      }
    }
    // Fix keyboards with null soundfontPath — assign the default soundfont
    // so they aren't silent.  This handles corrupt/old .gf files.
    final defaultSf =
        _engine.loadedSoundfonts.isNotEmpty
            ? _engine.loadedSoundfonts.first
            : null;
    if (defaultSf != null) {
      for (final p in _plugins) {
        if (p is GrooveForgeKeyboardPlugin && p.soundfontPath == null) {
          p.soundfontPath = defaultSf;
        }
      }
    }

    _registerEmbeddedDescriptors();
    _applyAllPluginsToEngine();
    _syncJamFollowerMapToEngine();
    _syncXenInstances();

    // Eagerly initialise all MIDI FX slots so they are ready for routing even
    // when their slot widget is scrolled off screen (lazy list rendering).
    for (final plugin in _plugins) {
      if (plugin is GFpaPluginInstance) {
        _initMidiFxPlugin(plugin); // fire-and-forget; errors are caught inside
      }
    }
    // The loaded rack may hold another number of Chips: the room the sound
    // tracks have in the pool changes with it.
    _resyncSoundVoices();

    notifyListeners();
    _notifyChanged();
  }

  /// Registers the user plugins that the loaded project carries.
  ///
  /// A slot built from a user's `.gfpd` file saves the file's text
  /// ([GFpaPluginInstance.descriptorSource]). When that plugin is not
  /// installed here (another machine, or removed from the menu), the text is
  /// enough to bring it back, so the project plays as it was saved. An
  /// installed version is left in place. Ids reserved for the bundled
  /// plugins are never taken from a project.
  void _registerEmbeddedDescriptors() {
    final registry = GFPluginRegistry.instance;
    for (final slot in _plugins.whereType<GFpaPluginInstance>()) {
      final source = slot.descriptorSource;
      if (source == null || registry.findById(slot.pluginId) != null) continue;
      if (CustomPluginLibrary.isReserved(slot.pluginId)) continue;
      GFDescriptorLoader.loadAndRegister(source);
    }
  }

  /// Copies the `.gfpd` text of a user plugin into [slot], so a project that
  /// uses it carries it (see [_registerEmbeddedDescriptors]). Bundled
  /// plugins ship with the app and are left out.
  void _embedDescriptorSource(GFpaPluginInstance slot) {
    if (CustomPluginLibrary.isReserved(slot.pluginId)) return;
    final source = _descriptorOf(slot.pluginId)?.source;
    if (source != null) slot.descriptorSource = source;
  }

  /// The descriptor of the registered plugin [pluginId], if it has one.
  GFPluginDescriptor? _descriptorOf(String pluginId) {
    final plugin = GFPluginRegistry.instance.findById(pluginId);
    if (plugin is GFDescriptorPlugin) return plugin.descriptor;
    if (plugin is GFMidiDescriptorPlugin) return plugin.descriptor;
    return null;
  }

  /// Rebuilds every slot that uses [pluginId], after a new version of the
  /// plugin was installed.
  ///
  /// Each slot holds its own instance of the plugin, built from the version
  /// registered when the slot was created; without this, the rack would keep
  /// playing and showing the old version until the next restart. Knob
  /// positions are kept for the parameters that still exist.
  void reloadDescriptorSlots(String pluginId) {
    for (final slot in _plugins.whereType<GFpaPluginInstance>()) {
      if (slot.pluginId != pluginId) continue;
      slot.descriptorSource = null;
      _embedDescriptorSource(slot);
      _midiFxInstances.remove(slot.id)?.dispose();
      _initMidiFxPlugin(slot); // fire-and-forget
      if (_audioEffectInstances.containsKey(slot.id)) {
        _disposeAudioEffectPlugin(slot.id);
      }
      _initAudioEffectPlugin(slot); // fire-and-forget
    }
    notifyListeners();
    _notifyChanged();
  }

  /// Creates the factory defaults: one GrooveForge Keyboard and one Xen module
  /// driving it, both cables patched and the module switched off.
  ///
  /// This replaced a two-keyboard Jam Mode rack. That layout asked a new user
  /// to grasp a master/follower relationship, enable a module that started
  /// inactive, and play chords on one on-screen keyboard while soloing on
  /// another — a lot of understanding before anything happens. Xen needs no
  /// second keyboard: hold a note on the one keyboard, tap a scale, done.
  ///
  /// Three choices here are deliberate:
  ///
  /// - **Both cables are patched**, not just the scale lock. With only
  ///   `scaleOut` connected, the first tap on a maqam would play back in equal
  ///   temperament and the module would look broken. On the default C major
  ///   scale the tuning cable does nothing audible — it is simply ready.
  /// - **The module starts off.** It used to start on, and a new user's first
  ///   notes were silently corrected to C major by a module they had not
  ///   chosen — the keyboard looked broken rather than explained. The slot is
  ///   in the rack and patched, so one tap on its ON button is all it takes.
  ///   This is only the factory default: a project saves the on/off state
  ///   along with the scale, root, snap and tune, and restores all of them.
  /// - **C major, root C**, so the keyboard behaves ordinarily until the
  ///   player chooses otherwise.
  ///
  /// Jam Mode is still available from the plugin sheet, and existing projects
  /// are untouched: this only runs for a new one.
  void initDefaults() {
    _plugins.clear();
    _collapsed.clear();

    // Use the first loaded soundfont as the default for new keyboards.
    // Reading from _engine.channels[] is unreliable — the channel state may
    // be null if _restoreState hasn't populated it yet or if SharedPreferences
    // are missing.
    final defaultSf =
        _engine.loadedSoundfonts.isNotEmpty
            ? _engine.loadedSoundfonts.first
            : null;

    _plugins.add(
      GrooveForgeKeyboardPlugin(
        id: 'slot-0',
        midiChannel: 1,
        soundfontPath: defaultSf,
        bank: 0,
        program: 0,
      ),
    );

    // Xen drives that single keyboard: scale lock and retuning both patched.
    _plugins.add(
      GFpaPluginInstance(
        id: 'slot-xen-0',
        pluginId: 'com.grooveforge.xen',
        midiChannel: 0,
        targetSlotIds: ['slot-0'],
        state: {
          // Off until the player asks for it — see the doc comment above.
          'enabled': false,
          'scaleId': GFScaleLibrary.fallback.id,
          'rootPc': 0,
          'snapEnabled': true,
          'tuneEnabled': true,
        },
      ),
    );

    _syncJamFollowerMapToEngine();
    _syncXenInstances();
    notifyListeners();
    _notifyChanged();
  }

  // ─── Mutations ────────────────────────────────────────────────────────────

  /// Adds [plugin] at the end of the rack, or at [index] when given (a
  /// duplicate goes right under its original).
  void addPlugin(PluginInstance plugin, {int? index}) {
    if (index != null) {
      _plugins.insert(index.clamp(0, _plugins.length), plugin);
    } else {
      _plugins.add(plugin);
    }
    if (plugin is GrooveForgeKeyboardPlugin) {
      _applyPluginToEngine(plugin);
    } else if (plugin is GFpaPluginInstance) {
      _embedDescriptorSource(plugin);
      _applyGfpaPluginToEngine(plugin);
      // Eagerly init so the MIDI FX is available immediately, even before the
      // slot widget scrolls into view.
      _initMidiFxPlugin(plugin); // fire-and-forget; errors caught inside
      // Same rationale for descriptor-backed audio effects — see
      // [_initAudioEffectPlugin] for the full explanation.
      _initAudioEffectPlugin(plugin); // fire-and-forget
      // Global-singleton monophonic instruments (stylophone, theremin) and
      // the vocoder have their native lifetime managed by
      // [NativeInstrumentController] so the Oboe-bus registration stays
      // active while the slot is in the rack — independent of whether the
      // widget is currently mounted by the lazy list builder. On Android
      // this also lets the audio looper and GFPA effects cable into them.
      switch (plugin.pluginId) {
        case 'com.grooveforge.stylophone':
          NativeInstrumentController.instance.onStylophoneAdded(plugin);
        case 'com.grooveforge.theremin':
          NativeInstrumentController.instance.onThereminAdded(plugin);
        case kVocoderPluginId:
          _initVocoderDsp(plugin);
      }
    } else if (plugin is LiveInputSourcePluginInstance) {
      // The Live Input slot has its own rack-lifetime lifecycle so the
      // Oboe bus registration (Android) and shared capture device stay
      // active while the slot is in the rack — independent of whether
      // the widget is currently mounted by the lazy list builder.
      NativeInstrumentController.instance.onLiveInputAdded();
    }
    // A new keyboard or drum generator gets its own synth on Android.
    // Fire-and-forget: the synth is ready before the user can cable a GFPA
    // effect to it, and the routing resyncs on its own once it exists.
    unawaited(_syncAndroidChannelSynths());
    _syncJamFollowerMapToEngine();
    _syncXenInstances();
    // Sync native routing: new slot may alter the topological sort order.
    VstHostService.instance.syncAudioRouting(
      _audioGraph,
      routedPlugins,
      keyboardSfIds: _buildKeyboardSfIds(),
    );
    notifyListeners();
    _notifyChanged();
  }

  void removePlugin(String id) {
    _collapsed.remove(id);
    // Dispose and remove any eagerly-initialised MIDI FX plugin for this slot.
    _midiFxInstances.remove(id)?.dispose();
    // Same for eagerly-initialised audio-effect plugins (also unregisters
    // the native DSP handle).
    _disposeAudioEffectPlugin(id);
    _pendingVoiceMutes.remove(id)?.cancel();
    _mutedHarmonizers.remove(id);
    _chordPeakCount.remove(id);
    // Global-singleton monophonic instruments — decrement ref count and, on
    // the last slot removed, stop the native oscillator and unregister the
    // Oboe bus source. See [NativeInstrumentController] for rationale.
    final removed = _findById(id);
    if (removed is GFpaPluginInstance) {
      switch (removed.pluginId) {
        case 'com.grooveforge.stylophone':
          NativeInstrumentController.instance.onStylophoneRemoved();
        case 'com.grooveforge.theremin':
          NativeInstrumentController.instance.onThereminRemoved();
        case kVocoderPluginId:
          VstHostService.instance.vocoderAllNotesOff(id);
          VstHostService.instance.unregisterGfpaDsp(id);
      }
    } else if (removed is LiveInputSourcePluginInstance) {
      NativeInstrumentController.instance.onLiveInputRemoved();
    }
    // Lets the MIDI Looper drop its session (looper removed) or forget an
    // instrument it was told to record alone. Tracks of a removed
    // instrument are kept, silent, until the user gives them another one.
    if (removed != null) onPluginRemoved?.call(removed);

    // Clear references to the removed slot on all dependent plugins.
    // A Xen retuning target has to be unpatched *before* the slot goes: the
    // channel must be handed back to equal temperament while its slot can
    // still be resolved to a MIDI channel.
    for (final p in _plugins) {
      if (p is GFpaPluginInstance) {
        if (p.masterSlotId == id) p.masterSlotId = null;
        final wasTarget = p.targetSlotIds.remove(id);
        if (wasTarget && p.pluginId == 'com.grooveforge.xen') {
          final ch = _midiChannelForSlot(id);
          if (ch != null) _engine.applyChannelTuning(ch, null);
        }
      }
    }
    _plugins.removeWhere((p) => p.id == id);
    // A Chip that leaves gives its room in the pool to a waiting sound track.
    if (removed is GFpaPluginInstance && removed.pluginId == kChipPluginId) {
      _resyncSoundVoices();
    }
    // Frees the removed instrument's dedicated synth on Android, so removed
    // slots no longer hold a source slot on the audio bus.
    unawaited(_syncAndroidChannelSynths());
    // Inform the AudioGraph so any MIDI/Audio cables connected to the
    // removed slot are automatically cleaned up (fires _onAudioGraphChanged
    // if any connections were removed).
    _audioGraph.onSlotRemoved(id);
    // Remove any CC mappings that target the deleted slot (SlotParamTarget
    // or SwapTarget referencing this slot ID).
    _engine.ccMappingService?.removeOrphanedSlotMappings(id);
    _syncJamFollowerMapToEngine();
    _syncXenInstances();
    // Sync native routing even if no cables pointed to the removed slot.
    VstHostService.instance.syncAudioRouting(
      _audioGraph,
      routedPlugins,
      keyboardSfIds: _buildKeyboardSfIds(),
    );
    notifyListeners();
    _notifyChanged();
  }

  // ─── Duplication ──────────────────────────────────────────────────────────

  /// Plugin ids of modules that exist only once: a copy would fight the
  /// original. Jam Mode is one per rack; the Theremin can play from the
  /// camera, which only one can hold; the Stiletto has a single native
  /// synth until it gets one per slot (planned for 4.1.0).
  static const Set<String> _singleInstancePluginIds = {
    'com.grooveforge.jammode',
    'com.grooveforge.stylophone',
    'com.grooveforge.theremin',
  };

  /// Whether the rack holds a GFPA module [pluginId] (the add menu keeps
  /// the Stiletto and the Theremin to one each).
  bool hasPlugin(String pluginId) => _plugins
      .whereType<GFpaPluginInstance>()
      .any((p) => p.pluginId == pluginId);

  /// Whether [plugin] offers "Duplicate".
  ///
  /// Not for the Live Input (one capture device), the single-instance modules above, or VST3 plugins,
  /// whose host keeps state the project file does not hold.
  static bool canDuplicate(PluginInstance plugin) {
    if (plugin is LiveInputSourcePluginInstance) return false;
    if (plugin is Vst3PluginInstance) return false;
    if (plugin is GFpaPluginInstance) {
      return !_singleInstancePluginIds.contains(plugin.pluginId);
    }
    return true;
  }

  /// Adds a copy of module [id] right under it, with all its settings, and
  /// returns the copy, or why there is none.
  ///
  /// The copy goes through the same JSON a project file holds, so it keeps
  /// exactly what a save and a reload would. It does not take:
  /// - the cables: wired like the original it would double what is played;
  /// - the CC mappings, which belong to the slot id: one controller button
  ///   would drive both modules.
  ///
  /// An instrument gets the first free MIDI channel. [copyName] names the
  /// copy of a module the user had renamed ("Lead (copy)").
  ({DuplicateOutcome outcome, PluginInstance? copy}) duplicatePlugin(
    String id, {
    String Function(String name)? copyName,
  }) {
    final original = _findById(id);
    if (original == null || !canDuplicate(original)) {
      return (outcome: DuplicateOutcome.notDuplicable, copy: null);
    }
    var channel = 0;
    if (original.midiChannel > 0) {
      channel = nextAvailableMidiChannel();
      if (channel == -1) {
        return (outcome: DuplicateOutcome.noFreeChannel, copy: null);
      }
    }

    // A deep copy, so the two modules never share a settings map.
    final json = jsonDecode(jsonEncode(original.toJson()))
        as Map<String, dynamic>;
    json['id'] = generateSlotId();
    final copy = PluginInstance.fromJson(json);
    if (channel > 0) copy.midiChannel = channel;
    final name = original.customName;
    if (name != null && name.isNotEmpty) {
      copy.customName = copyName?.call(name) ?? name;
    }
    if (_collapsed.contains(id)) _collapsed.add(copy.id);

    addPlugin(copy, index: _plugins.indexOf(original) + 1);
    return (outcome: DuplicateOutcome.done, copy: copy);
  }

  /// Called by the rack reorder view, in [ReorderableListView]'s
  /// convention: the new index still counts the item in its old place.
  void reorderPlugins(int oldIndex, int newIndex) {
    if (oldIndex < newIndex) newIndex--;
    final item = _plugins[oldIndex];
    _plugins.removeAt(oldIndex);
    _plugins.insert(newIndex.clamp(0, _plugins.length), item);
    notifyListeners();
    _notifyChanged();
  }

  /// Update the MIDI channel of a slot.
  ///
  /// Both [GrooveForgeKeyboardPlugin] and [GFpaPluginInstance] need their
  /// engine state re-applied after a channel change — otherwise the audio
  /// engine's per-channel mapping (`AudioEngine.channels[].soundfontPath`)
  /// stays pointed at the old channel and notes on the new channel fall
  /// through to whatever was there before. For the Vocoder plugin in
  /// particular this means notes get dispatched to FluidSynth instead of
  /// the vocoder DSP, which can sound like a stray piano voice on the new
  /// channel (because FluidSynth slot allocation collapses every odd-
  /// indexed channel into slot 0).
  void setPluginMidiChannel(String id, int midiChannel) {
    final plugin = _findById(id);
    if (plugin == null) return;
    final oldChannel = plugin.midiChannel;
    plugin.midiChannel = midiChannel;
    // The dedicated synth follows the slot to its new channel (Android).
    unawaited(_syncAndroidChannelSynths());
    if (plugin is GrooveForgeKeyboardPlugin) {
      _applyPluginToEngine(plugin);
    } else if (plugin is GFpaPluginInstance) {
      // Clear the old channel's mode marker if this plugin owned it.
      // Without this, a vocoder/stylophone/theremin that moved from
      // channel A to channel B would leave channel A's soundfontPath
      // stuck at the sentinel and any future plugin landing on channel A
      // would see that stale state.
      if (oldChannel > 0 && oldChannel <= _engine.channels.length) {
        final oldIdx = oldChannel - 1;
        final oldPath = _engine.channels[oldIdx].soundfontPath;
        final shouldClear =
            (plugin.pluginId == 'com.grooveforge.stylophone' &&
                oldPath == stylophoneMode) ||
            (plugin.pluginId == 'com.grooveforge.theremin' &&
                oldPath == thereminMode) ||
            (isPoolInstrumentId(plugin.pluginId) && oldPath == riffMode);
        if (shouldClear) {
          _engine.channels[oldIdx].soundfontPath = null;
        }
      }
      _applyGfpaPluginToEngine(plugin);
    }
    _syncJamFollowerMapToEngine();
    _syncXenInstances();
    // On its new channel, a Riff or Chip may now differ from the keyboard
    // cabled into it, or no longer.
    _refreshPoolInstrumentTunings();
    notifyListeners();
    _notifyChanged();
  }

  /// Swaps two instrument slots' MIDI channels and optionally their entire
  /// signal chains (audio cables, Jam Mode references, CC mappings).
  ///
  /// **Channels-only** (`swapCables == false`):
  ///   1. Validate both slots exist and are instrument-type (midiChannel > 0).
  ///   2. Swap MIDI channels between the two plugins.
  ///   3. Re-apply keyboard engine state for both (re-routes FluidSynth).
  ///   4. Re-sync Jam Mode follower map.
  ///   5. Rebuild native audio routing.
  ///
  /// **Full swap** (`swapCables == true`): does everything above, plus:
  ///   6. Rewrites AudioGraph connections referencing either slot.
  ///   7. Swaps Jam Mode slot references (masterSlotId, targetSlotIds).
  ///   8. Rewrites CC mappings targeting either slot.
  void swapSlots(String slotIdA, String slotIdB, {bool swapCables = true}) {
    final pluginA = _findById(slotIdA);
    final pluginB = _findById(slotIdB);
    if (pluginA == null || pluginB == null) return;

    // Both must be instrument-type slots (midiChannel > 0).
    if (pluginA.midiChannel <= 0 || pluginB.midiChannel <= 0) return;

    // 1–2. Swap MIDI channels on the plugin instances.
    final chA = pluginA.midiChannel - 1; // 0-based index into engine.channels
    final chB = pluginB.midiChannel - 1;
    final tmpChannel = pluginA.midiChannel;
    pluginA.midiChannel = pluginB.midiChannel;
    pluginB.midiChannel = tmpChannel;

    // 3. Swap the AudioEngine channel-level state (soundfontPath, program,
    // bank) so each MIDI channel retains the correct instrument config for
    // its new owner. Without this, a keyboard swapping with a vocoder would
    // leave the keyboard's soundfont on the vocoder's new channel.
    if (chA >= 0 && chA < 16 && chB >= 0 && chB < 16) {
      final stateA = _engine.channels[chA];
      final stateB = _engine.channels[chB];
      // Swap the serializable fields (soundfontPath, program, bank).
      final tmpPath = stateA.soundfontPath;
      final tmpProg = stateA.program;
      final tmpBank = stateA.bank;
      stateA.soundfontPath = stateB.soundfontPath;
      stateA.program = stateB.program;
      stateA.bank = stateB.bank;
      stateB.soundfontPath = tmpPath;
      stateB.program = tmpProg;
      stateB.bank = tmpBank;
    }

    // 4. Re-apply all keyboard engine states to push the swapped
    // soundfont/patch to FluidSynth on the correct channels, and reload the
    // dedicated synths whose channel now holds another soundfont (Android).
    for (final p in _plugins) {
      if (p is GrooveForgeKeyboardPlugin) _applyPluginToEngine(p);
    }
    unawaited(_syncAndroidChannelSynths());

    // 4–8. Full signal-chain swap.
    if (swapCables) {
      // 6. Rewire AudioGraph connections.
      _audioGraph.swapSlotReferences(slotIdA, slotIdB);

      // 7. Swap Jam Mode references on all GFPA plugins.
      for (final p in _plugins) {
        if (p is GFpaPluginInstance) {
          if (p.masterSlotId == slotIdA) {
            p.masterSlotId = slotIdB;
          } else if (p.masterSlotId == slotIdB) {
            p.masterSlotId = slotIdA;
          }
          _swapInList(p.targetSlotIds, slotIdA, slotIdB);
        }
      }

      // 8. Rewrite CC mappings targeting either slot.
      _engine.ccMappingService?.swapSlotReferences(slotIdA, slotIdB);
    }

    // Re-sync Jam Mode follower map (channels changed).
    _syncJamFollowerMapToEngine();
    _syncXenInstances();

    // Rebuild native audio routing to reflect all changes.
    VstHostService.instance.syncAudioRouting(
      _audioGraph,
      routedPlugins,
      keyboardSfIds: _buildKeyboardSfIds(),
    );

    notifyListeners();
    _notifyChanged();
  }

  /// Swaps two values in a [List] in-place: every occurrence of [a] becomes
  /// [b] and vice versa. Used by [swapSlots] to rewrite Jam Mode target lists.
  static void _swapInList(List<String> list, String a, String b) {
    for (int i = 0; i < list.length; i++) {
      if (list[i] == a) {
        list[i] = b;
      } else if (list[i] == b) {
        list[i] = a;
      }
    }
  }

  /// Update the soundfont, bank, and patch for a GrooveForge Keyboard slot.
  void setPluginSoundfont(String id, String? soundfontPath) {
    final plugin = _findGKById(id);
    if (plugin == null) return;
    plugin.soundfontPath = soundfontPath;
    _applyPluginToEngine(plugin);
    notifyListeners();
    _notifyChanged();
  }

  void setPluginPatch(String id, int program, {int? bank}) {
    final plugin = _findGKById(id);
    if (plugin == null) return;
    plugin.program = program;
    if (bank != null) plugin.bank = bank;
    _engine.assignPatchToChannel(plugin.midiChannel - 1, program, bank: bank);
    notifyListeners();
    _notifyChanged();
  }

  /// Update the per-slot keyboard display and expression config.
  ///
  /// Pass `null` as [config] to clear all overrides and revert to global prefs.
  /// Changes are persisted immediately via the autosave callback.
  void setKeyboardConfig(String id, KeyboardDisplayConfig? config) {
    final plugin = _findById(id);
    if (plugin is GrooveForgeKeyboardPlugin) {
      plugin.keyboardConfig = config;
    } else if (plugin is GFpaPluginInstance) {
      // Only vocoder GFPA slots have an embedded piano that can be configured.
      plugin.keyboardConfig = config;
    } else {
      return;
    }
    notifyListeners();
    _notifyChanged();
  }

  /// Persist a VST3 parameter value change in the rack model for .gf saving.
  void setVst3Parameter(String id, int paramId, double value) {
    final plugin = _findById(id);
    if (plugin is! Vst3PluginInstance) return;
    plugin.parameters[paramId] = value;
    _notifyChanged();
  }

  /// Update the master slot for a Jam Mode GFPA slot.
  void setJamModeMaster(String id, String? masterSlotId) {
    final plugin = _findGfpaById(id);
    if (plugin == null || plugin.pluginId != 'com.grooveforge.jammode') return;
    plugin.masterSlotId = masterSlotId;
    _syncJamFollowerMapToEngine();
    _syncXenInstances();
    notifyListeners();
    _notifyChanged();
  }

  /// Add a target slot to a Jam Mode GFPA slot (multi-target support).
  void addJamModeTarget(String id, String targetSlotId) {
    final plugin = _findGfpaById(id);
    if (plugin == null || plugin.pluginId != 'com.grooveforge.jammode') return;
    if (!plugin.targetSlotIds.contains(targetSlotId)) {
      plugin.targetSlotIds.add(targetSlotId);
    }
    _syncJamFollowerMapToEngine();
    _syncXenInstances();
    notifyListeners();
    _notifyChanged();
  }

  /// Remove a target slot from a Jam Mode GFPA slot.
  void removeJamModeTarget(String id, String targetSlotId) {
    final plugin = _findGfpaById(id);
    if (plugin == null || plugin.pluginId != 'com.grooveforge.jammode') return;
    plugin.targetSlotIds.remove(targetSlotId);
    _syncJamFollowerMapToEngine();
    _syncXenInstances();
    notifyListeners();
    _notifyChanged();
  }

  // ─── Xen (microtonal scale lock) ──────────────────────────────────────────
  //
  // Unlike Jam Mode — whose scale tables were copied into AudioEngine and are
  // kept in sync by hand — Xen keeps one live [GFXenPlugin] per slot and the
  // engine only ever receives the *result*: a set of allowed pitch classes per
  // channel, plus a tuning table per retuned channel. All the musical
  // knowledge stays in GFScale.

  /// Live Xen plugin instances, keyed by rack slot id.
  final Map<String, GFXenPlugin> _xenPlugins = {};

  /// The live Xen plugin for [slotId], or null when that slot is not a Xen.
  ///
  /// The slot UI drives the module through this object, so the plugin is the
  /// single source of truth for the selected scale and latched root; the
  /// slot's `state` map is only its persisted shadow.
  GFXenPlugin? xenPluginFor(String slotId) => _xenPlugins[slotId];

  /// Create, remove and refresh the live Xen plugins so they match the rack.
  ///
  /// Idempotent — safe to call after any mutation that could add or remove a
  /// slot, and cheap when nothing changed.
  void _syncXenInstances() {
    final xenSlotIds =
        _plugins
            .whereType<GFpaPluginInstance>()
            .where((p) => p.pluginId == 'com.grooveforge.xen')
            .map((p) => p.id)
            .toSet();

    // Slots that are gone: clear their tuning before dropping the plugin, or
    // the target channel would keep a tuning nothing owns any more.
    for (final id in _xenPlugins.keys.toList()) {
      if (xenSlotIds.contains(id)) continue;
      _clearXenTuning(id);
      _xenPlugins.remove(id);
    }

    for (final id in xenSlotIds) {
      if (_xenPlugins.containsKey(id)) continue;
      final plugin = GFXenPlugin(
        heldNotesProvider: () => _heldNotesForXen(id),
        tuningSink: (table) => _applyXenTuning(id, table),
      );
      // Restore whatever the project saved for this slot before the plugin
      // starts publishing — loadState pushes the tuning as its last step.
      final instance = _findGfpaById(id);
      if (instance != null) {
        // A project carries its own copy of any custom scale it uses, so it
        // plays correctly on a machine that has never seen that scale.
        // Register it *before* loadState, or the id lookup would miss and the
        // slot would silently fall back to the default scale.
        _registerEmbeddedScale(instance);
        plugin.loadState(instance.state);
      }
      _xenPlugins[id] = plugin;
    }

    _syncXenLocksToEngine();
  }

  /// Notes the player is currently holding, as seen by the Xen slot [slotId].
  ///
  /// Normally the targets themselves: the whole point of the module is that
  /// you hold a note on the very keyboard you are about to lock, with no
  /// second controller involved. When a chord cable is patched into the
  /// module's `chordIn`, that master slot wins instead — the player has said
  /// explicitly where the harmony comes from.
  Set<int> _heldNotesForXen(String slotId) {
    final instance = _findGfpaById(slotId);
    if (instance == null) return const {};

    final masterId = instance.masterSlotId;
    if (masterId != null) {
      return _activeNotesOnSlot(masterId);
    }

    final held = <int>{};
    for (final targetId in instance.targetSlotIds) {
      held.addAll(_activeNotesOnSlot(targetId));
    }
    return held;
  }

  Set<int> _activeNotesOnSlot(String slotId) {
    final slot = _findById(slotId);
    if (slot == null) return const {};
    final ch = slot.midiChannel - 1;
    if (ch < 0 || ch >= 16) return const {};
    return _engine.channels[ch].activeNotes.value;
  }

  /// Push [table] (or a clear, when null) to every channel this Xen retunes.
  void _applyXenTuning(String slotId, Float64List? table) {
    final instance = _findGfpaById(slotId);
    if (instance == null) return;
    for (final targetId in instance.targetSlotIds) {
      final ch = _midiChannelForSlot(targetId);
      if (ch == null) continue;
      _engine.applyChannelTuning(ch, table);
    }
  }

  /// Return every channel this Xen retunes to equal temperament.
  void _clearXenTuning(String slotId) => _applyXenTuning(slotId, null);

  /// 0-indexed MIDI channel of [slotId], or null when it has none.
  int? _midiChannelForSlot(String slotId) {
    final slot = _findById(slotId);
    if (slot == null) return null;
    final ch = slot.midiChannel - 1;
    return (ch < 0 || ch >= 16) ? null : ch;
  }

  /// True when a Xen slot should be affecting anything.
  ///
  /// Two independent switches can turn it off, and both must silence it or the
  /// panel and the sound disagree: the module's own LED (`enabled`), and the
  /// generic MIDI FX bypass (`__bypass`) that the slot header and any mapped
  /// CC use. Only `enabled` was consulted, so bypassing a Xen slot left it
  /// snapping and retuning while reporting itself off.
  bool _isXenActive(GFpaPluginInstance instance) =>
      instance.state['enabled'] != false && instance.state['__bypass'] != true;

  /// Publish what every Xen slot knows about the channels it drives.
  ///
  /// The engine snaps, greys and annotates keys from this map; it never sees a
  /// scale. A channel appears here if it is a scale-lock target, a retuning
  /// target, or both — the two cables are patched independently, so a channel
  /// can carry either half of the module on its own.
  void _syncXenLocksToEngine() {
    final locks = <int, XenChannelLock>{};
    for (final entry in _xenPlugins.entries) {
      final instance = _findGfpaById(entry.key);
      if (instance == null) continue;
      final plugin = entry.value;

      if (!_isXenActive(instance)) {
        // Switching the module off must also hand the target channel back to
        // equal temperament. Leaving a maqam's tuning installed would keep the
        // keyboard detuned while the panel reads OFF.
        _applyXenTuning(entry.key, null);
        continue;
      }
      _applyXenTuning(entry.key, plugin.tuningTable);

      for (final ch in _channelsForSlots(instance.targetSlotIds)) {
        // Two Xen slots on one channel would fight; the first wins, which is
        // at least stable. The patch view makes the double cable visible.
        locks.putIfAbsent(
          ch,
          () => XenChannelLock(
            allowedPitchClasses: plugin.validPitchClasses ?? const {},
            centsByPitchClass: plugin.centsByPitchClass,
            rootPitchClass: plugin.rootPc,
          ),
        );
      }
    }
    _engine.xenScaleLocks.value = locks;
    // A scale cable to an audio effect never touches a channel, so the
    // per-channel listener would not fire for it.
    _onScaleChanged();
  }

  /// The MIDI channels behind a list of slot ids, skipping slots with none.
  Set<int> _channelsForSlots(List<String> slotIds) {
    final channels = <int>{};
    for (final id in slotIds) {
      final ch = _midiChannelForSlot(id);
      if (ch != null) channels.add(ch);
    }
    return channels;
  }

  /// Name the slot a Xen module takes its tonic from (the `chordOut → chordIn`
  /// cable). Passing null returns the module to the held-note gesture.
  ///
  /// A no-op on any slot that is not a Xen, so the patch view can offer the
  /// same cable to Jam Mode and Xen without knowing which it hit.
  void setXenMaster(String id, String? masterSlotId) {
    final plugin = _findGfpaById(id);
    if (plugin == null || plugin.pluginId != 'com.grooveforge.xen') return;
    plugin.masterSlotId = masterSlotId;
    notifyListeners();
    _notifyChanged();
  }

  /// The Xen locks currently published to the engine. Test-only accessor.
  @visibleForTesting
  Map<int, XenChannelLock> get xenScaleLocksForTest =>
      _engine.xenScaleLocks.value;

  /// Whether the Xen slot [id] is currently doing anything.
  ///
  /// The panel's LED reads this rather than `enabled` alone, so a module
  /// bypassed from a hardware pad shows as off instead of claiming to be on.
  bool isXenActive(String id) {
    final instance = _findGfpaById(id);
    return instance != null && _isXenActive(instance);
  }

  /// Turn a Xen slot on or off from its panel.
  ///
  /// Turning it on clears the generic bypass as well: a player pressing the
  /// module's own ON button means "work", and leaving a CC-set bypass in place
  /// would make the button appear broken for the second time.
  void setXenEnabled(String id, {required bool enabled}) {
    final instance = _findGfpaById(id);
    if (instance == null || instance.pluginId != 'com.grooveforge.xen') return;
    instance.state = {
      ...instance.state,
      'enabled': enabled,
      if (enabled) '__bypass': false,
    };
    _syncXenLocksToEngine();
    notifyListeners();
    _notifyChanged();
  }

  /// Add a target to a Xen slot: it is locked to the scale and retuned to
  /// its intonation (the Xen MIDI OUT → MIDI IN cable).
  void addXenTarget(String id, String targetSlotId) {
    final plugin = _findGfpaById(id);
    if (plugin == null || plugin.pluginId != 'com.grooveforge.xen') return;
    if (!plugin.targetSlotIds.contains(targetSlotId)) {
      plugin.targetSlotIds.add(targetSlotId);
    }
    // Push the current table down the freshly patched cable, and republish so
    // the target's piano starts showing the cent markers.
    _applyXenTuning(id, _xenPlugins[id]?.tuningTable);
    _syncXenLocksToEngine();
    notifyListeners();
    _notifyChanged();
  }

  /// Remove a target from a Xen slot, returning its channel to equal
  /// temperament.
  void removeXenTarget(String id, String targetSlotId) {
    final plugin = _findGfpaById(id);
    if (plugin == null || plugin.pluginId != 'com.grooveforge.xen') return;
    if (!plugin.targetSlotIds.remove(targetSlotId)) return;
    // Unpatching must undo the retune, not leave the synth detuned with
    // nothing on screen to explain why.
    final ch = _midiChannelForSlot(targetSlotId);
    if (ch != null) _engine.applyChannelTuning(ch, null);
    _syncXenLocksToEngine();
    notifyListeners();
    _notifyChanged();
  }

  /// Apply a scale to a Xen slot, latching the tonic from the held notes.
  ///
  /// This is the module's signature gesture, reached from the slot UI's scale
  /// grid and from a mapped hardware pad.
  ///
  /// Picking a scale also switches the module on. New projects ship with Xen
  /// off, and a scale tap that changed nothing audible would read as a broken
  /// button; choosing a scale can only mean "use this one".
  void selectXenScale(String id, String scaleId) {
    final plugin = _xenPlugins[id];
    if (plugin == null) return;
    plugin.selectScale(scaleId);
    _switchXenOn(id);
    _persistXenState(id, plugin);
  }

  /// Mark a Xen slot as on, clearing any CC bypass, without notifying.
  ///
  /// Same meaning as the panel's ON button ([setXenEnabled]); the caller is
  /// expected to persist and notify, so a scale tap stays a single update.
  void _switchXenOn(String id) {
    final instance = _findGfpaById(id);
    if (instance == null || _isXenActive(instance)) return;
    instance.state = {...instance.state, 'enabled': true, '__bypass': false};
  }

  /// Set a Xen slot's tonic by hand, from its chromatic strip.
  void setXenRoot(String id, int pitchClass) {
    final plugin = _xenPlugins[id];
    if (plugin == null) return;
    plugin.setRoot(pitchClass);
    _persistXenState(id, plugin);
  }

  /// Re-latch a Xen slot's tonic from whatever is held right now.
  void latchXenRoot(String id) {
    final plugin = _xenPlugins[id];
    if (plugin == null) return;
    plugin.latchRoot();
    _persistXenState(id, plugin);
  }

  /// Turn a Xen slot's snap stage on or off.
  void setXenSnapEnabled(String id, {required bool enabled}) {
    final plugin = _xenPlugins[id];
    if (plugin == null) return;
    plugin.setSnapEnabled(enabled);
    _persistXenState(id, plugin);
  }

  /// Turn a Xen slot's tune stage on or off.
  void setXenTuneEnabled(String id, {required bool enabled}) {
    final plugin = _xenPlugins[id];
    if (plugin == null) return;
    plugin.setTuneEnabled(enabled);
    _persistXenState(id, plugin);
  }

  /// Reads back the custom scale a project embedded in [instance], if any.
  void _registerEmbeddedScale(GFpaPluginInstance instance) {
    final embedded = instance.state['customScale'];
    if (embedded is! Map) return;
    final scale = GFScale.fromJson(Map<String, dynamic>.from(embedded));
    if (scale != null) GFScaleLibrary.registerCustom(scale);
  }

  /// Mirror a Xen plugin's state into its slot, re-sync, and autosave.
  void _persistXenState(String id, GFXenPlugin plugin) {
    final instance = _findGfpaById(id);
    if (instance != null) {
      // Keep any host-level keys (such as `enabled`) that the plugin does not
      // own — merging rather than replacing avoids a silent reset.
      instance.state = {...instance.state, ...plugin.getState()};
      // Carry a full copy of a custom scale inside the project, so the `.gf`
      // stays self-contained. Built-in scales only need their id: they ship
      // with the app and embedding them would bloat every save.
      if (plugin.scale.family == GFScaleFamily.custom) {
        instance.state['customScale'] = plugin.scale.toJson();
      } else {
        instance.state.remove('customScale');
      }
    }
    _syncXenLocksToEngine();
    notifyListeners();
    _notifyChanged();
  }

  /// Toggles whether a [GFpaPluginInstance] Jam Mode slot is pinned below the
  /// transport bar for quick access.
  void toggleJamModePinned(String id) {
    final plugin = _findGfpaById(id);
    if (plugin == null || plugin.pluginId != 'com.grooveforge.jammode') return;
    plugin.pinned = !plugin.pinned;
    notifyListeners();
    _notifyChanged();
  }

  void setJamModeEnabled(String id, {required bool enabled}) {
    final plugin = _findGfpaById(id);
    if (plugin == null || plugin.pluginId != 'com.grooveforge.jammode') return;
    plugin.state = {...plugin.state, 'enabled': enabled};
    _syncJamFollowerMapToEngine();
    _syncXenInstances();
    notifyListeners();
    _notifyChanged();
  }

  /// Update the full state map of a GFPA plugin slot (triggers autosave).
  void setGfpaPluginState(String id, Map<String, dynamic> state) {
    final plugin = _findGfpaById(id);
    if (plugin == null) return;
    plugin.state = state;
    // Re-sync the engine immediately so scale / detection-mode changes take
    // effect without a stop-start of the module.
    if (plugin.pluginId == 'com.grooveforge.jammode') {
      _syncJamFollowerMapToEngine();
    } else if (plugin.pluginId == 'com.grooveforge.xen') {
      _syncXenLocksToEngine();
    }
    // Without this the panel keeps showing the old value: the state map has
    // changed but nothing tells the widget tree, so the module's own on/off
    // LED looked dead until some unrelated rebuild — a tap on the drag handle,
    // say — happened to repaint it.
    notifyListeners();
    _notifyChanged();
  }

  // ─── Serialisation ────────────────────────────────────────────────────────

  List<Map<String, dynamic>> toJson() => _plugins.map(_pluginJson).toList();

  /// A module's JSON, with the rack's own [collapsedJsonKey] added when the
  /// module is folded.
  Map<String, dynamic> _pluginJson(PluginInstance plugin) {
    final json = plugin.toJson();
    if (_collapsed.contains(plugin.id)) json[collapsedJsonKey] = true;
    final name = plugin.customName;
    if (name != null && name.isNotEmpty) json[customNameJsonKey] = name;
    return json;
  }

  // ─── Naming ───────────────────────────────────────────────────────────────

  /// Gives the module [slotId] the name [name], trimmed and cut to
  /// [maxCustomNameLength]; an empty name brings back the type's own name.
  void renamePlugin(String slotId, String name) {
    final plugin = _findById(slotId);
    if (plugin == null) return;
    var trimmed = name.trim();
    if (trimmed.length > maxCustomNameLength) {
      trimmed = trimmed.substring(0, maxCustomNameLength).trimRight();
    }
    final next = trimmed.isEmpty ? null : trimmed;
    if (next == plugin.customName) return;
    plugin.customName = next;
    notifyListeners();
    _notifyChanged();
  }

  // ─── Folding ──────────────────────────────────────────────────────────────

  /// Whether the module [slotId] is folded down to its header.
  bool isCollapsed(String slotId) => _collapsed.contains(slotId);

  /// Folds the module [slotId] down to its header, or unfolds it. Only the
  /// panel changes; the module's sound and routing are untouched.
  void setCollapsed(String slotId, {required bool collapsed}) {
    final changed =
        collapsed ? _collapsed.add(slotId) : _collapsed.remove(slotId);
    if (!changed) return;
    notifyListeners();
    _notifyChanged();
  }

  // ─── Engine sync ──────────────────────────────────────────────────────────

  /// Applies all loaded plugins to the audio engine.
  ///
  /// Called from [loadFromJson] which is followed by [initAndroidKeyboardSlots],
  /// which creates the dedicated FluidSynth instances on Android.
  void _applyAllPluginsToEngine() {
    for (final p in _plugins) {
      if (p is GrooveForgeKeyboardPlugin) {
        _applyPluginToEngine(p);
      } else if (p is GFpaPluginInstance) {
        _applyGfpaPluginToEngine(p);
      }
    }
  }

  void _applyGfpaPluginToEngine(GFpaPluginInstance plugin) {
    switch (plugin.pluginId) {
      case kRiffPluginId || kChipPluginId:
        if (plugin.midiChannel > 0) {
          _engine.assignSoundfontToChannel(plugin.midiChannel - 1, riffMode);
        }
      case 'com.grooveforge.stylophone':
        if (plugin.midiChannel > 0) {
          _engine.assignSoundfontToChannel(
            plugin.midiChannel - 1,
            stylophoneMode,
          );
        }
      case 'com.grooveforge.theremin':
        if (plugin.midiChannel > 0) {
          _engine.assignSoundfontToChannel(
            plugin.midiChannel - 1,
            thereminMode,
          );
        }
    }
  }

  /// Applies a single keyboard plugin to the audio engine (channel assignment
  /// and program selection).
  ///
  /// On Android the engine reloads the channel's dedicated synth by itself
  /// when the soundfont changes (see [AudioEngine.assignSoundfontToChannel]).
  void _applyPluginToEngine(GrooveForgeKeyboardPlugin plugin) {
    final idx = plugin.midiChannel - 1;
    if (idx < 0 || idx > 15) return;

    if (plugin.soundfontPath == kMidiControllerOnlySoundfont) {
      _engine.assignSoundfontToChannel(idx, kMidiControllerOnlySoundfont);
    } else if (plugin.soundfontPath != null &&
        _engine.loadedSoundfonts.contains(plugin.soundfontPath)) {
      _engine.assignSoundfontToChannel(idx, plugin.soundfontPath!);
    }
    _engine.assignPatchToChannel(idx, plugin.program, bank: plugin.bank);
  }

  /// Syncs jam state to the engine.
  ///
  /// - Legacy [GrooveForgeKeyboardPlugin] slots → [AudioEngine.jamFollowerMap]
  ///   (controlled by the global [AudioEngine.jamEnabled] toggle).
  /// Syncs GFPA Jam Mode slots → [AudioEngine.gfpaJamEntries]
  /// (independent per-slot enable/disable, own scale and detection mode).
  void _syncJamFollowerMapToEngine() {
    final gfpaEntries = <GFpaJamEntry>[];

    for (final p in _plugins) {
      if (p is GFpaPluginInstance && p.pluginId == 'com.grooveforge.jammode') {
        // Slot-level enabled flag (defaults to true when absent).
        if (p.state['enabled'] == false) continue;
        if (p.targetSlotIds.isEmpty || p.masterSlotId == null) continue;
        // The song's chord grid as master: no channel to listen to, and no
        // BPM lock — written chords already change on the beat.
        final fromSong = p.masterSlotId == kJamSongMaster;
        final master = fromSong ? null : _findById(p.masterSlotId!);
        if (!fromSong && master == null) continue;
        final masterCh = fromSong ? -1 : master!.midiChannel - 1;
        if (!fromSong && (masterCh < 0 || masterCh >= 16)) continue;

        final scaleType = _parseScaleType(p.state['scaleType'] as String?);
        final bassNoteMode = p.state['detectionMode'] == 'bassNote';
        final bpmLockBeats = fromSong
            ? 0
            : (p.state['bpmLockBeats'] as num?)?.toInt().clamp(0, 4) ?? 0;

        for (final targetId in p.targetSlotIds) {
          final target = _findById(targetId);
          if (target == null) continue;
          final followerCh = target.midiChannel - 1;
          if (followerCh < 0 || followerCh >= 16 || followerCh == masterCh) {
            continue;
          }
          gfpaEntries.add(
            GFpaJamEntry(
              masterCh: masterCh,
              followerCh: followerCh,
              scaleType: scaleType,
              bassNoteMode: bassNoteMode,
              bpmLockBeats: bpmLockBeats,
              fromSong: fromSong,
            ),
          );
        }
      }
    }

    _engine.gfpaJamEntries.value = gfpaEntries;
  }

  ScaleType _parseScaleType(String? s) {
    if (s == null) return ScaleType.standard;
    return ScaleType.values.firstWhere(
      (v) => v.name == s,
      orElse: () => ScaleType.standard,
    );
  }

  // ─── Helpers ─────────────────────────────────────────────────────────────

  PluginInstance? _findById(String id) {
    final voice = _soundVoices[id];
    if (voice != null) return voice;
    try {
      return _plugins.firstWhere((p) => p.id == id);
    } catch (_) {
      return null;
    }
  }

  GrooveForgeKeyboardPlugin? _findGKById(String id) {
    final p = _findById(id);
    return p is GrooveForgeKeyboardPlugin ? p : null;
  }

  GFpaPluginInstance? _findGfpaById(String id) {
    final p = _findById(id);
    return p is GFpaPluginInstance ? p : null;
  }

  void _notifyChanged() {
    Timer.run(() => onChanged?.call());
  }

  /// Public helper for plugin slot widgets that need to trigger both a
  /// [notifyListeners] rebuild and an autosave without calling the protected
  /// [notifyListeners] directly from outside this class.
  void markDirty() {
    notifyListeners();
    _notifyChanged();
  }

  /// Flips the bypass toggle of the audio effect slot identified by [slotId].
  ///
  /// Pushes the new state to the native DSP layer so the insert callback
  /// skips processing on the audio thread (single atomic bool load, zero CPU).
  /// The state is persisted in `GFpaPluginInstance.state['__bypass']`.
  void toggleEffectBypass(String slotId) {
    final slot = _findGfpaById(slotId);
    if (slot == null) return;
    final bypassed = !(slot.state['__bypass'] == true);
    slot.state['__bypass'] = bypassed;
    VstHostService.instance.setGfpaDspBypass(slotId, bypassed);
    _engine.toastNotifier.value =
        SlotBypassToast(slotName: slot.shownName, bypassed: bypassed);
    notifyListeners();
    markDirty();
  }

  // ─── Module on/off ────────────────────────────────────────────────────────

  /// Whether the module [slotId] is on, or null when it has no on/off switch.
  ///
  /// The one place that knows how each kind of module stores it: Jam Mode
  /// and Xen have their own `enabled` flag, descriptor effects and MIDI FX
  /// (Riff included, where "off" means muted) use `__bypass`. The header's
  /// power button and a CC mapped to "bypass" both go through here, so they
  /// always agree with the module's own panel.
  bool? isModuleOn(String slotId) {
    final slot = _findGfpaById(slotId);
    if (slot == null) return null;
    switch (slot.pluginId) {
      case 'com.grooveforge.jammode':
        return slot.state['enabled'] != false;
      case 'com.grooveforge.xen':
        return isXenActive(slotId);
    }
    final registered = GFPluginRegistry.instance.findById(slot.pluginId);
    if (registered is! GFAbstractDescriptorPlugin) return null;
    return slot.state['__bypass'] != true;
  }

  /// Switches the module [slotId] on or off, with a toast saying which.
  /// Does nothing for a module without an on/off switch.
  void toggleModuleOn(String slotId) {
    final on = isModuleOn(slotId);
    final slot = _findGfpaById(slotId);
    if (on == null || slot == null) return;
    switch (slot.pluginId) {
      case 'com.grooveforge.jammode':
        setJamModeEnabled(slotId, enabled: !on);
      case 'com.grooveforge.xen':
        // Also clears a `__bypass` left by an older CC, and re-syncs the
        // scale locks so the keyboard stops (or starts) snapping at once.
        setXenEnabled(slotId, enabled: !on);
      default:
        final registered = GFPluginRegistry.instance.findById(slot.pluginId);
        if (registered is GFMidiDescriptorPlugin) {
          toggleMidiFxBypass(slotId);
        } else {
          toggleEffectBypass(slotId);
        }
        notifyListeners();
        return;
    }
    _engine.toastNotifier.value =
        SlotBypassToast(slotName: slot.shownName, bypassed: on);
    notifyListeners();
  }

  /// Sets the bypass state of the audio effect slot identified by [slotId].
  ///
  /// Unlike [toggleEffectBypass], this sets a specific value rather than toggling.
  void setEffectBypass(String slotId, bool bypassed) {
    final slot = _findGfpaById(slotId);
    if (slot == null) return;
    slot.state['__bypass'] = bypassed;
    VstHostService.instance.setGfpaDspBypass(slotId, bypassed);
    notifyListeners();
    markDirty();
  }

  /// Flips the bypass toggle of the MIDI FX slot identified by [slotId].
  ///
  /// When bypassed (`state['__bypass'] == true`) the slot is skipped in both
  /// [applyMidiFxForChannel] and [_tickMidiFx], so no MIDI events pass through
  /// it and arpeggiators stop generating notes.
  void toggleMidiFxBypass(String slotId) {
    final slot = _findGfpaById(slotId);
    if (slot == null) return;
    final bypassed = !(slot.state['__bypass'] == true);
    slot.state['__bypass'] = bypassed;
    if (slot.pluginId == 'com.grooveforge.xen') {
      _syncXenLocksToEngine();
    }
    _engine.toastNotifier.value =
        SlotBypassToast(slotName: slot.shownName, bypassed: bypassed);
    markDirty();
  }

  /// Assigns hardware CC [cc] to the bypass toggle of MIDI FX slot [slotId].
  ///
  /// Pass [cc] = null to remove the assignment. The stored value is the raw
  /// CC number (0–127) that hardware sends; it is matched in [handleBypassCcEvent].
  void setMidiFxBypassCc(String slotId, int? cc) {
    final slot = _findGfpaById(slotId);
    if (slot == null) return;
    if (cc == null) {
      slot.state.remove('__bypassCc');
    } else {
      slot.state['__bypassCc'] = cc;
    }
    markDirty();
  }

  /// Checks incoming hardware CC [ccNumber] against every MIDI FX slot's
  /// bypass assignment and toggles bypass for any match.
  ///
  /// Returns `true` if at least one slot was toggled (so the caller can skip
  /// further processing of that CC if desired).
  bool handleBypassCcEvent(int ccNumber) {
    var handled = false;
    for (final plugin in _plugins.whereType<GFpaPluginInstance>()) {
      if (plugin.state['__bypassCc'] == ccNumber) {
        plugin.state['__bypass'] = !(plugin.state['__bypass'] == true);
        handled = true;
      }
    }
    if (handled) markDirty();
    return handled;
  }

  // ─── Slot-addressed CC parameter dispatch ────────────────────────────────

  /// Debounce timestamps per (slotId, paramKey) to prevent rapid-fire toggles
  /// and cycles from a jittery CC knob.
  final Map<String, int> _ccDebounce = {};

  /// Hold-mode pads currently down, by `slotId:paramId`.
  final Map<String, bool> _ccHeld = {};

  /// When each hold-mode pad last sent a message, by `slotId:paramId`, in
  /// milliseconds: a repeated 0 closer than [_holdRepeatMs] is the same
  /// press sent twice, not a release.
  final Map<String, int> _ccHeldAt = {};

  /// What a held parameter goes back to on release, by `slotId:paramId`.
  final Map<String, double> _ccHoldRestore = {};

  /// Shortest gap between a press and a release a hold-mode pad can make.
  /// A tap is 50 ms or more; a controller echoing one press arrives within
  /// a few.
  static const int _holdRepeatMs = 30;

  /// Handles an incoming CC event targeted at a specific slot parameter.
  ///
  /// Dispatches based on [mode]:
  /// - **absolute**: maps CC 0-127 to normalized [0.0, 1.0] and sets the GFPA
  ///   parameter via native DSP, or calls a special handler for non-GFPA params.
  /// - **toggle**: flips a boolean state (debounced 250ms).
  /// - **cycle**: advances a discrete parameter to the next option (debounced).
  ///
  /// No CC value gate — some controllers (e.g. Alesis Vortex Wireless 2)
  /// send value=0 on button press. The 250ms timestamp debounce prevents
  /// double-fire from press+release pairs that send two CC events.
  ///
  /// Called from [AudioEngine._dispatchCcMapping] via [onSlotParamCc].
  void handleSlotParamCc(
    String slotId,
    String paramKey,
    CcParamMode mode,
    int ccValue, [
    String? directValue,
  ]) {
    mode = _currentCcMode(slotId, paramKey, mode);

    // ── Debounce for toggle, cycle and direct modes ────────────────────
    // Direct is debounced on (slot, param, value) rather than (slot, param):
    // two pads bound to different scales are two different intentions, and a
    // player switching quickly between them must not have the second tap
    // swallowed as a bounce of the first.
    if (mode == CcParamMode.toggle ||
        mode == CcParamMode.cycle ||
        mode == CcParamMode.direct) {
      final key =
          mode == CcParamMode.direct
              ? '$slotId:$paramKey:$directValue'
              : '$slotId:$paramKey';
      final now = DateTime.now().millisecondsSinceEpoch;
      final last = _ccDebounce[key] ?? 0;
      if (now - last < 250) return; // 250ms debounce.
      _ccDebounce[key] = now;
    }

    // ── The project's MIDI Looper: not a rack slot, but bound by its id ─
    if (slotId == kProjectLooperId) {
      _handleLooperParamCc(paramKey);
      return;
    }

    // ── Bypass (shared by all effect and MIDI FX slots) ────────────────
    if (paramKey == 'bypass') {
      _handleBypassCcToggle(slotId);
      return;
    }

    // ── GF Keyboard special params ─────────────────────────────────────
    final plugin = _findById(slotId);
    if (plugin is GrooveForgeKeyboardPlugin) {
      _handleKeyboardParamCc(plugin, paramKey, mode, ccValue, directValue);
      return;
    }

    // ── Drum Generator special params ──────────────────────────────────
    if (plugin is DrumGeneratorPluginInstance) {
      _handleDrumGeneratorParamCc(plugin, paramKey, ccValue);
      return;
    }


    // ── Audio Looper special params ────────────────────────────────────
    if (plugin is AudioLooperPluginInstance) {
      onAudioLooperParamCc?.call(slotId, paramKey);
      return;
    }

    // ── Stylophone special params ──────────────────────────────────────
    if (plugin is GFpaPluginInstance &&
        plugin.pluginId == 'com.grooveforge.stylophone') {
      _handleStylophoneParamCc(plugin, paramKey);
      return;
    }

    // ── Vocoder special params ─────────────────────────────────────────
    if (plugin is GFpaPluginInstance && plugin.pluginId == kVocoderPluginId) {
      _handleVocoderParamCc(plugin, paramKey, ccValue);
      return;
    }

    // ── Xen special params ─────────────────────────────────────────────
    if (plugin is GFpaPluginInstance &&
        plugin.pluginId == 'com.grooveforge.xen') {
      _handleXenParamCc(slotId, paramKey, ccValue, directValue);
      return;
    }

    // ── Standard GFPA parameter (absolute or cycle via paramId) ────────
    if (plugin is GFpaPluginInstance) {
      final entry = CcParamRegistry.findParam(plugin.pluginId, paramKey);
      if (entry == null || entry.gfpaParamId == null) return;

      if (mode == CcParamMode.absolute) {
        _setGfpaParamFromCc(slotId, plugin, entry, ccValue);
      } else if (mode == CcParamMode.cycle && entry.cycleCount != null) {
        _cycleGfpaParam(slotId, plugin, entry);
      } else if (mode == CcParamMode.toggle) {
        _toggleGfpaParam(slotId, plugin, entry);
      } else if (mode == CcParamMode.hold) {
        _holdGfpaParam(slotId, plugin, entry, ccValue);
      }
    }
  }

  /// The mode a CC mapping to [paramKey] of [slotId] works in now.
  ///
  /// A mapping saves the mode its parameter had when it was made, but the
  /// player never picks it: the CC settings always take the registry's.
  /// When a parameter's mode changes in a new version (Riff's Legato went
  /// from absolute to a switch, because pads like the Alesis Vortex's send 0
  /// on every press), the saved one would keep the old behaviour forever, so
  /// the registry's mode wins. A direct mapping keeps its own: it carries the
  /// value the pad recalls.
  CcParamMode _currentCcMode(
    String slotId,
    String paramKey,
    CcParamMode saved,
  ) {
    if (saved == CcParamMode.direct) return saved;
    final plugin = _findById(slotId);
    if (plugin is! GFpaPluginInstance) return saved;
    final entry = CcParamRegistry.findParam(plugin.pluginId, paramKey);
    if (entry == null || entry.defaultMode == CcParamMode.direct) return saved;
    return entry.defaultMode;
  }

  /// Handles CC for Xen params — the pad bank that drives the module live.
  ///
  /// `scale` and `root` arrive in [CcParamMode.direct] with the value the pad
  /// was bound to, so one pad recalls one scale. `next_scale` steps through
  /// the catalogue for players with a single spare button. `snap` and `tune`
  /// toggle the two stages independently, which is the pair worth having
  /// under the fingers: dropping the lock mid-solo while keeping the maqam's
  /// intonation is a musical move, not a settings change.
  void _handleXenParamCc(
    String slotId,
    String paramKey,
    int ccValue,
    String? directValue,
  ) {
    final plugin = _xenPlugins[slotId];
    if (plugin == null) return;

    switch (paramKey) {
      case 'scale':
        if (directValue == null) return;
        selectXenScale(slotId, directValue);
      case 'root':
        final pc = int.tryParse(directValue ?? '');
        if (pc == null) return;
        setXenRoot(slotId, pc);
      case 'next_scale':
        // Steps within the current family rather than the whole catalogue.
        // Across all families that is a walk of forty-odd scales, which is no
        // use on stage: reaching the fortieth means thirty-nine taps and no
        // way back. Inside a family it is eight maqamat or six experimental
        // tunings — a usable cycle. Jumping straight to a specific scale is
        // what the per-value `scale` mapping is for.
        final family = GFScaleLibrary.byFamily(plugin.scale.family);
        if (family.isEmpty) return;
        final current = family.indexWhere((s) => s.id == plugin.scale.id);
        final next = (current + 1) % family.length;
        selectXenScale(slotId, family[next].id);
      case 'snap':
        setXenSnapEnabled(slotId, enabled: !plugin.snapEnabled);
      case 'tune':
        setXenTuneEnabled(slotId, enabled: !plugin.tuneEnabled);
      case 'latch_root':
        latchXenRoot(slotId);
    }
  }

  /// Handles CC for Drum Generator params (swing, pattern cycling).
  void _handleDrumGeneratorParamCc(
    DrumGeneratorPluginInstance plugin,
    String paramKey,
    int ccValue,
  ) {
    switch (paramKey) {
      case 'toggle_active':
        plugin.isActive = !plugin.isActive;
        notifyListeners();
        markDirty();
      case 'swing':
        // CC 0-127 → swing ratio 0.5 (straight) to 0.75 (heavy).
        plugin.swingOverride = 0.5 + (ccValue / 127.0) * 0.25;
        notifyListeners();
        markDirty();
      case 'humanization':
        // CC 0-127 → humanization amount 0.0–1.0.
        plugin.humanizationAmount = ccValue / 127.0;
        notifyListeners();
        markDirty();
      case 'next_pattern':
        _cycleDrumPattern(plugin, 1);
      case 'prev_pattern':
        _cycleDrumPattern(plugin, -1);
    }
  }

  /// Cycles the drum generator's builtin pattern by [delta] (+1 or -1).
  void _cycleDrumPattern(DrumGeneratorPluginInstance plugin, int delta) {
    final all = DrumPatternRegistry.instance.all;
    if (all.isEmpty) return;
    final currentId = plugin.builtinPatternId;
    final currentIndex =
        currentId != null ? all.indexWhere((p) => p.id == currentId) : -1;
    var nextIndex = (currentIndex + delta) % all.length;
    if (nextIndex < 0) nextIndex = all.length - 1;
    // Fire through the engine callback so the transport time signature
    // is updated and the session resets cleanly.
    onDrumPatternCycle?.call(plugin.id, all[nextIndex].id);
  }

  /// Callback for drum pattern cycling. Wired by [RackScreen] to
  /// [DrumGeneratorEngine.loadBuiltinPattern].
  void Function(String slotId, String patternId)? onDrumPatternCycle;

  /// Callback for audio looper CC actions (slot-addressed loop button / stop).
  ///
  /// Wired by [RackScreen] to [AudioLooperEngine.looperButtonPress] and
  /// [AudioLooperEngine.stop].
  void Function(String slotId, String paramKey)? onAudioLooperParamCc;

  /// Handles CC for the project looper's own buttons (loop button, stop),
  /// bound under [kProjectLooperId].
  ///
  /// Routes through [AudioEngine.onLooperSystemAction] which is wired to
  /// [LooperEngine] by [RackScreen].
  void _handleLooperParamCc(String paramKey) {
    switch (paramKey) {
      case 'loop_button':
        _engine.onLooperSystemAction?.call(1009, 127);
      case 'stop':
        _engine.onLooperSystemAction?.call(1012, 127);
    }
  }

  /// Toggles bypass on the given slot — works for both audio effects and MIDI FX.
  void _handleBypassCcToggle(String slotId) {
    // Through the same switch as the header's power button. Jam Mode and
    // Xen used to land in the audio-effect path here, which wrote a flag Jam
    // never reads and skipped Xen's scale-lock sync.
    toggleModuleOn(slotId);
  }

  /// Handles CC for GF Keyboard slot-addressed params.
  void _handleKeyboardParamCc(
    GrooveForgeKeyboardPlugin plugin,
    String paramKey,
    CcParamMode mode,
    int ccValue, [
    String? directValue,
  ]) {
    final ch = plugin.midiChannel - 1;
    if (ch < 0 || ch > 15) return;
    switch (paramKey) {
      case 'select_patch':
        _selectKeyboardPatch(plugin, directValue);
      case 'absolute_patch':
        // CC 0-127 maps directly to patch 0-127.
        _engine.assignPatchToChannel(ch, ccValue.clamp(0, 127));
      case 'next_patch':
        _engine.changePatchIndex(ch, 1);
      case 'prev_patch':
        _engine.changePatchIndex(ch, -1);
      case 'next_soundfont':
        _engine.cycleChannelSoundfont(ch, 1);
      case 'prev_soundfont':
        _engine.cycleChannelSoundfont(ch, -1);
      case 'volume':
        // CC 0-127 → FluidSynth level 0 to +6 dB over the reference.
        _engine.fluidSynthGain.value =
            ccValue / 127.0 * AudioEngine.kFluidSynthGainMax;
    }
  }

  /// Jumps a keyboard slot straight to the patch a pad was bound to.
  ///
  /// [directValue] is the program number stored on the mapping. The slot's
  /// current bank is kept, so the patch is the one listed in the CC assign
  /// dialog. Goes through [setPluginPatch] so the slot UI and the saved
  /// project follow, just as when the patch is picked by hand.
  void _selectKeyboardPatch(
    GrooveForgeKeyboardPlugin plugin,
    String? directValue,
  ) {
    final program = int.tryParse(directValue ?? '');
    if (program == null || program < 0 || program > 127) return;
    setPluginPatch(plugin.id, program);
  }

  /// Recall choices for a direct-mode CC parameter on slot [slotId].
  ///
  /// Most parameters take their choices straight from the registry. A GF
  /// Keyboard's patch list is the exception: it depends on the soundfont
  /// loaded in that particular slot, which the static registry cannot know.
  List<CcDirectChoice> ccDirectChoicesFor(String slotId, CcParamEntry entry) {
    final plugin = _findById(slotId);
    if (plugin is GrooveForgeKeyboardPlugin &&
        entry.paramKey == 'select_patch') {
      final names = _engine.programNamesForChannel(plugin.midiChannel - 1);
      return CcParamRegistry.patchChoicesFrom(names);
    }
    return entry.directChoices?.call() ?? const [];
  }

  /// Handles CC for Vocoder params — all knobs are CC-assignable.
  /// Handles CC for Stylophone chiptune arp params (toggle, chord cycling,
  /// rate, waveform, vibrato).
  void _handleStylophoneParamCc(GFpaPluginInstance plugin, String paramKey) {
    switch (paramKey) {
      case 'chipArpEnabled':
        final cur = (plugin.state['chipArpEnabled'] as bool?) ?? false;
        plugin.state['chipArpEnabled'] = !cur;
        AudioInputFFI().styloSetChipArpEnabled(!cur);
        if (!cur) {
          // Turning on: push current chord pattern and rate.
          final chordIdx =
              (plugin.state['chipArpChord'] as num?)?.toInt().clamp(1, 9) ?? 1;
          if (chordIdx != GFStyloPhonePlugin.chipArpCustomIndex) {
            final pattern = GFStyloPhonePlugin.chipArpPatterns[chordIdx];
            if (pattern.isNotEmpty) {
              AudioInputFFI().styloSetChipArpPattern(pattern);
            }
          }
          final rate =
              (plugin.state['chipArpRate'] as num?)?.toDouble().clamp(
                20.0,
                120.0,
              ) ??
              60.0;
          AudioInputFFI().styloSetChipArpRate(rate);
        }
        notifyListeners();
        markDirty();
      case 'chipArpChord':
        final cur =
            (plugin.state['chipArpChord'] as num?)?.toInt().clamp(1, 9) ?? 1;
        final next = cur >= GFStyloPhonePlugin.chipArpCustomIndex ? 1 : cur + 1;
        plugin.state['chipArpChord'] = next;
        if (next != GFStyloPhonePlugin.chipArpCustomIndex) {
          final pattern = GFStyloPhonePlugin.chipArpPatterns[next];
          if (pattern.isNotEmpty) {
            AudioInputFFI().styloSetChipArpPattern(pattern);
          }
        }
        notifyListeners();
        markDirty();
      case 'chipArpRate':
        final cur =
            (plugin.state['chipArpRate'] as num?)?.toDouble().clamp(
              20.0,
              120.0,
            ) ??
            60.0;
        final next = cur >= 55.0 ? 50.0 : 60.0;
        plugin.state['chipArpRate'] = next;
        AudioInputFFI().styloSetChipArpRate(next);
        notifyListeners();
        markDirty();
      case 'waveform':
        final cur =
            (plugin.state['waveform'] as num?)?.toInt().clamp(0, 3) ?? 0;
        final next = (cur + 1) % 4;
        plugin.state['waveform'] = next;
        AudioInputFFI().styloSetWaveform(next);
        notifyListeners();
        markDirty();
      case 'vibrato':
        final cur =
            (plugin.state['vibrato'] as num?)?.toDouble().clamp(0.0, 1.0) ??
            0.0;
        final next = cur > 0.0 ? 0.0 : 0.7;
        plugin.state['vibrato'] = next;
        AudioInputFFI().styloSetVibrato(next);
        notifyListeners();
        markDirty();
    }
    // Mirror state into the registry plugin so trackNoteOn/trackNoteOff
    // can read the current chip-arp mode.
    final reg =
        GFPluginRegistry.instance.findById('com.grooveforge.stylophone')
            as GFStyloPhonePlugin?;
    reg?.loadState(plugin.state);
  }

  /// A CC bound to one of the Vocoder in [plugin]'s settings. The ranges are
  /// the panel's, so a knob on the controller covers what the panel does.
  void _handleVocoderParamCc(
    GFpaPluginInstance plugin,
    String paramKey,
    int ccValue,
  ) {
    final norm = ccValue / 127.0;
    switch (paramKey) {
      case 'waveform':
        // A button: each press moves to the next mode.
        final current = vocoderSetting(plugin.state, kVocoderMode).round();
        setVocoderSetting(plugin.id, kVocoderMode, ((current + 1) % 4).toDouble());
      case 'noise_mix':
        setVocoderSetting(plugin.id, kVocoderBreath, norm);
      case 'env_release':
        setVocoderSetting(plugin.id, kVocoderResponse, norm);
      case 'bandwidth':
        setVocoderSetting(plugin.id, kVocoderSharpness, norm);
      case 'gate_threshold':
        setVocoderSetting(plugin.id, kVocoderGate, norm * 0.1);
      case 'input_gain':
        setVocoderSetting(plugin.id, kVocoderSensitivity, norm * 20.0);
      case 'volume':
        // CC 0-127 → FluidSynth level 0 to +6 dB over the reference.
        _engine.fluidSynthGain.value = norm * AudioEngine.kFluidSynthGainMax;
    }
  }

  /// Sets a standard GFPA parameter from a CC absolute value.
  ///
  /// Converts CC 0-127 to normalized [0.0, 1.0] and pushes to native DSP.
  void _setGfpaParamFromCc(
    String slotId,
    GFpaPluginInstance plugin,
    CcParamEntry entry,
    int ccValue,
  ) {
    final descParam = _ccDescriptorParam(plugin, entry);
    if (descParam == null) return;
    final gate = entry.gateAbove;
    if (gate == null) {
      _applyGfpaParamFromCc(slotId, plugin, descParam, ccValue / 127.0);
      return;
    }
    // A switch on a slider (CcParamEntry.gateAbove): only crossing the gate
    // changes anything, so a slider moving within the "on" range does not
    // keep re-sending the same value.
    final norm = ccValue > gate ? 1.0 : 0.0;
    final current = (plugin.state[descParam.id] as num?)?.toDouble();
    if (current == norm) return;
    _applyGfpaParamFromCc(slotId, plugin, descParam, norm);
  }

  /// The descriptor parameter a CC [entry] drives on [plugin], or null when
  /// the plugin has no descriptor or no such parameter.
  GFDescriptorParameter? _ccDescriptorParam(
    GFpaPluginInstance plugin,
    CcParamEntry entry,
  ) {
    final regPlugin = GFPluginRegistry.instance.findById(plugin.pluginId);
    if (regPlugin is! GFDescriptorPlugin) return null;
    return regPlugin.descriptor.parameters
        .where((p) => p.paramId == entry.gfpaParamId)
        .firstOrNull;
  }

  /// Sets [param] of slot [slotId] to the normalised value [norm] on behalf
  /// of a CC.
  ///
  /// For an audio effect or instrument the value goes through the slot's
  /// live plugin and its param notifier, exactly as a knob turn does: the
  /// panel redraws, the rack model and the native DSP follow, and the project
  /// is saved. Writing only the rack model and the DSP left the panel's own
  /// copy behind, so the knob did not move and the next knob turned on the
  /// panel pushed the stale value back, undoing the CC.
  void _applyGfpaParamFromCc(
    String slotId,
    GFpaPluginInstance plugin,
    GFDescriptorParameter param,
    double norm,
  ) {
    final live = _audioEffectInstances[slotId];
    final notifier = _audioEffectParamNotifiers[slotId];
    if (live != null && notifier != null) {
      live.setParameter(param.paramId, norm);
      notifier.value++; // → _onAudioEffectParamChanged
      return;
    }
    // No live plugin (a MIDI FX descriptor, or a slot still initialising):
    // write the model and the DSP directly.
    final physical = param.min + norm * (param.max - param.min);
    VstHostService.instance.setGfpaDspParam(slotId, param.id, physical);
    plugin.state[param.id] = norm;
    notifyListeners();
  }

  /// Drives a GFPA parameter from a pad in [CcParamMode.hold]: on while the
  /// pad is down, back to where it was when it is let go.
  ///
  /// A value above 0 means the pad is down. A 0 is a release when the pad
  /// is down, and a press otherwise: pads that send 0 both ways (the Alesis
  /// Vortex) then alternate press and release. A second 0 within
  /// [_holdRepeatMs] of the first is a repeat and changes nothing.
  void _holdGfpaParam(
    String slotId,
    GFpaPluginInstance plugin,
    CcParamEntry entry,
    int ccValue,
  ) {
    final param = _ccDescriptorParam(plugin, entry);
    if (param == null) return;
    final key = '$slotId:${param.id}';
    final now = DateTime.now().millisecondsSinceEpoch;
    final last = _ccHeldAt[key];
    _ccHeldAt[key] = now;
    final down = _ccHeld[key] ?? false;
    if (ccValue == 0 && last != null && now - last < _holdRepeatMs) return;
    final press = ccValue > 0 || !down;
    if (press == down) return; // a pad repeating its held value
    _ccHeld[key] = press;
    if (press) {
      _pressHeldGfpaParam(slotId, plugin, param, key);
    } else {
      final back = _ccHoldRestore.remove(key) ?? 0.0;
      _applyGfpaParamFromCc(slotId, plugin, param, back);
    }
  }

  /// Turns a held parameter on, remembering where it was. A switch goes to
  /// on; a knob (palm mute) to the level a toggle pad would bring back, the
  /// knob's maximum when never set.
  void _pressHeldGfpaParam(
    String slotId,
    GFpaPluginInstance plugin,
    GFDescriptorParameter param,
    String key,
  ) {
    final current = (plugin.state[param.id] as num?)?.toDouble() ?? 0.0;
    _ccHoldRestore[key] = current;
    final isSwitch =
        param.type == GFDescriptorParamType.toggle || param.options.length == 2;
    final on = isSwitch
        ? 1.0
        : (plugin.state['__onLevel_${param.id}'] as num?)?.toDouble() ?? 1.0;
    _applyGfpaParamFromCc(slotId, plugin, param, on);
  }

  /// Flips a GFPA parameter between off and on from a button.
  ///
  /// An on/off parameter (a switch, or a two-option selector) simply flips.
  /// A continuous one (a knob, e.g. Riff's palm mute) goes to zero, and back
  /// to where the knob was before: the player sets how much with the knob
  /// and switches it in and out with a pad. The level to come back to is
  /// kept in the slot's state, so it survives a restart; never set, it is the
  /// knob's maximum.
  void _toggleGfpaParam(
    String slotId,
    GFpaPluginInstance plugin,
    CcParamEntry entry,
  ) {
    final param = _ccDescriptorParam(plugin, entry);
    if (param == null) return;
    final current = (plugin.state[param.id] as num?)?.toDouble() ?? 0.0;
    final isSwitch =
        param.type == GFDescriptorParamType.toggle || param.options.length == 2;
    if (isSwitch) {
      _applyGfpaParamFromCc(slotId, plugin, param, current >= 0.5 ? 0.0 : 1.0);
      return;
    }
    final memoKey = '__onLevel_${param.id}';
    if (current > 0.0) {
      plugin.state[memoKey] = current;
      _applyGfpaParamFromCc(slotId, plugin, param, 0.0);
    } else {
      final back = (plugin.state[memoKey] as num?)?.toDouble() ?? 1.0;
      _applyGfpaParamFromCc(slotId, plugin, param, back);
    }
  }

  /// Advances a discrete GFPA parameter to the next option.
  void _cycleGfpaParam(
    String slotId,
    GFpaPluginInstance plugin,
    CcParamEntry entry,
  ) {
    final count = entry.cycleCount!;
    final regPlugin = GFPluginRegistry.instance.findById(plugin.pluginId);
    if (regPlugin is! GFDescriptorPlugin) return;
    final descParam =
        regPlugin.descriptor.parameters
            .where((p) => p.paramId == entry.gfpaParamId)
            .firstOrNull;
    if (descParam == null) return;

    // Read current normalized value, compute current index, advance.
    final currentNorm = (plugin.state[descParam.id] as num?)?.toDouble() ?? 0.0;
    final currentIndex = (currentNorm * (count - 1)).round().clamp(
      0,
      count - 1,
    );
    var nextIndex = (currentIndex + 1) % count;
    // A Chip's channel steps through the channels its chip has only.
    if (plugin.pluginId == kChipPluginId && descParam.id == 'channel') {
      nextIndex = _nextChipChannel(plugin, currentIndex);
    }
    // The YM3812 has two operator links, not eight algorithms.
    if (plugin.pluginId == kChipPluginId && descParam.id == 'fm_alg') {
      nextIndex = _nextChipAlgorithm(plugin, currentIndex);
    }
    final maxIdx = (count - 1).clamp(1, count);
    final nextNorm = nextIndex / maxIdx;
    _applyGfpaParamFromCc(slotId, plugin, descParam, nextNorm);
  }

  // ─── MIDI FX instance registry ──────────────────────────────────────────

  /// Eagerly initialise a [GFMidiDescriptorPlugin] for [instance] and store it
  /// in [_midiFxInstances] so it is available for MIDI routing even when the
  /// slot widget is off-screen (lazy list rendering never mounts it).
  ///
  /// Called by [addPlugin] and [loadFromJson] for every MIDI FX slot. The
  /// call is fire-and-forget; errors are caught and logged so a bad descriptor
  /// cannot break the rest of the rack.
  Future<void> _initMidiFxPlugin(GFpaPluginInstance instance) async {
    final registered = GFPluginRegistry.instance.findById(instance.pluginId);
    if (registered is! GFMidiDescriptorPlugin) return;

    // Create a fresh per-slot instance so two harmonizer slots don't share state.
    final plugin = GFMidiDescriptorPlugin(registered.descriptor);

    // The scale is looked up on every call rather than captured here: the
    // CHORD IN cable can be patched after this runs, the source keyboard can
    // change channel, and a project load replaces the channel objects.
    final nodeContext = GFMidiNodeContext(
      sourceChannelIndex: _resolveSourceChannelForMidiFx(instance),
      scaleProvider: () => _scaleForMidiFx(instance.id),
    );

    try {
      await plugin.initialize(
        GFMidiPluginContext(
          sampleRate: 44100,
          maxFramesPerBlock: 512,
          midiNodeContext: nodeContext,
        ),
      );
      // Restore previously saved parameter state (normalized 0–1 values).
      plugin.loadState(Map<String, dynamic>.from(instance.state));
      _midiFxInstances[instance.id] = plugin;
      notifyListeners(); // let the UI update if the slot just became visible
    } catch (e) {
      debugPrint('[RackState] MIDI FX init failed for ${instance.id}: $e');
    }
  }

  // ─── Audio effect instance registry ────────────────────────────────────

  /// Eagerly initialise every descriptor-backed **audio effect** slot that is
  /// currently in the rack.
  ///
  /// Must be called from the splash-screen startup sequence AFTER
  /// [VstHostService.startAudio] has brought the native host up — the
  /// `registerGfpaDsp` call inside [_initAudioEffectPlugin] will no-op
  /// silently while `_host` is still null.
  ///
  /// Idempotent: already-initialised slots are skipped.
  Future<void> initializeAudioEffects() async {
    for (final plugin in _plugins) {
      if (plugin is GFpaPluginInstance &&
          !_audioEffectInstances.containsKey(plugin.id)) {
        await _initAudioEffectPlugin(plugin);
      }
    }
    // Vocoders are not descriptor plugins: theirs is a separate path.
    for (final plugin in _plugins.whereType<GFpaPluginInstance>()) {
      if (plugin.pluginId == kVocoderPluginId) _initVocoderDsp(plugin);
    }
    // The sound tracks' hidden instances get their engines now too.
    _audioEffectsStarted = true;
    _resyncSoundVoices();
  }

  /// Finish loading a project the player opened from inside the app.
  ///
  /// [loadFromJson] disposes every audio-effect instance and only recreates
  /// the MIDI FX: the audio effects need a live native host, which it cannot
  /// assume because it also runs at startup, before the host exists. At
  /// startup the splash screen fills the gap once the host is up; a project
  /// opened later had nothing to do it, so every descriptor slot (Riff, Amp,
  /// Reverb, Wah…) stayed on its loading spinner and made no sound.
  ///
  /// The host is already running here, so this does what the splash screen
  /// does: create each slot's plugin and native DSP, then rebuild the routing
  /// once so the new DSP handles are wired in, then re-apply bypass, which a
  /// routing rebuild resets.
  Future<void> finishProjectOpen() async {
    await initializeAudioEffects();
    syncAudioRoutingIfNeeded();
    _syncBypassStatesToNative();
  }

  /// Eagerly initialise a [GFDescriptorPlugin] for [instance], register its
  /// native DSP, and wire a listener that keeps the rack model, the native
  /// DSP and the autosave pipeline in sync on every knob change.
  ///
  /// Returns immediately for plugin IDs that are not audio-effect descriptors
  /// (e.g. MIDI FX, instruments, or unknown).
  ///
  /// This replaces the work that used to live in
  /// `GFpaDescriptorSlotUI._initPlugin()` inside the widget's `initState` —
  /// which was skipped whenever the slot was scrolled off-screen (lazy list).
  Future<void> _initAudioEffectPlugin(GFpaPluginInstance instance) async {
    final registered = GFPluginRegistry.instance.findById(instance.pluginId);
    if (registered is! GFDescriptorPlugin) return;

    // A fresh per-slot Dart plugin so two reverb slots never share knob state.
    final plugin = GFDescriptorPlugin(registered.descriptor);
    try {
      await plugin.initialize(
        const GFPluginContext(sampleRate: 44100, maxFramesPerBlock: 512),
      );
      plugin.loadState(Map<String, dynamic>.from(instance.state));
    } catch (e) {
      debugPrint('[RackState] audio effect init failed for ${instance.id}: $e');
      return;
    }

    _audioEffectInstances[instance.id] = plugin;
    // A new native DSP starts with its voices on: forget any mute left by a
    // slot of the same id from before a project reload.
    _pendingVoiceMutes.remove(instance.id)?.cancel();
    _mutedHarmonizers.remove(instance.id);

    // Register the matching native C++ DSP so the JACK/Oboe insert chain can
    // call into it. Guarded: if the symbol is missing (e.g. outdated .so) we
    // fall back to UI-only mode so the rest of the rack keeps producing sound.
    try {
      final hasSound = VstHostService.instance.registerGfpaDsp(
        instance.id,
        instance.pluginId,
        descriptor: registered.descriptor,
      );
      _markSilentEffect(instance, silent: !hasSound);
      _syncAudioEffectParamsToNative(instance.id);
      // A fresh native handle starts active. At startup the routing syncs
      // that re-apply bypass ([_syncBypassStatesToNative]) run before this
      // handle exists and skip it, so a slot saved as bypassed would play
      // its effect while its header still shows it bypassed.
      if (instance.state['__bypass'] == true) {
        VstHostService.instance.setGfpaDspBypass(instance.id, true);
      }
      _pushCabinetIrToNative(instance);
      // A Riff guitar or a Chip is a source, and its render function only
      // exists from now on: the routing sync that ran when the slot was
      // added could not resolve it, so this one puts it in the mix.
      if (isPoolInstrumentId(instance.pluginId)) {
        VstHostService.instance.syncAudioRouting(
          _audioGraph,
          routedPlugins,
          keyboardSfIds: _buildKeyboardSfIds(),
        );
        if (instance.pluginId == kRiffPluginId) _loadRiffNoiseBank();
        // The guitar starts in equal temperament: a Xen scale applied to its
        // channel before it existed (project load) must be sent again.
        if (instance.midiChannel > 0) {
          _engine.reapplyChannelTuning(instance.midiChannel - 1);
        }
        // Or the one of the keyboard that plays it by cable.
        _refreshPoolInstrumentTunings();
      }
    } catch (e) {
      _markSilentEffect(instance, silent: true);
      debugPrint(
        '[RackState] registerGfpaDsp unavailable for ${instance.id} — $e',
      );
    }

    // One param notifier per slot — the UI widget bumps this on every knob
    // turn. Listener below writes the state back and pushes to native.
    final notifier = ValueNotifier<int>(0);
    notifier.addListener(() => _onAudioEffectParamChanged(instance.id));
    _audioEffectParamNotifiers[instance.id] = notifier;

    notifyListeners();
  }

  /// Called by the slot UI whenever a knob moves (via the shared param
  /// notifier). Reads the full parameter map from the Dart plugin, writes it
  /// back into the rack-model state while preserving meta-keys (`__bypass`
  /// etc.), pushes every parameter to the native DSP, and marks the project
  /// dirty so the debounced autosave picks it up.
  void _onAudioEffectParamChanged(String slotId) {
    final plugin = _audioEffectInstances[slotId];
    if (plugin == null) return;
    final instance = _findById(slotId);
    if (instance is! GFpaPluginInstance) return;
    if (instance.pluginId == kChipPluginId) _keepChipChannelValid(plugin);

    // Snapshot meta-keys that live outside the declared parameter space
    // (`__bypass`, the Amp's `__cabIr`…): the double underscore marks slot
    // data the plugin's getState() knows nothing about.
    final meta = {
      for (final e in instance.state.entries)
        if (e.key.startsWith('__')) e.key: e.value,
    };
    instance.state
      ..clear()
      ..addAll(plugin.getState())
      ..addAll(meta);
    if (_soundVoices.containsKey(slotId)) {
      onSoundVoiceEdited?.call(slotId, Map<String, dynamic>.from(instance.state));
    }

    _syncAudioEffectParamsToNative(slotId);
    // One Key Mutes switched off while a single key had the voices muted:
    // nothing would bring them back until the next chord.
    if (!_wantsSingleNoteMute(plugin)) _setVoicesMuted(slotId, false);
    markDirty();
  }

  // ─── Chip ───────────────────────────────────────────────────────────────

  /// The `channel` index after [current] among the channels the Chip in
  /// [plugin]'s chip has, wrapping round.
  int _nextChipChannel(GFpaPluginInstance plugin, int current) {
    final chipNorm = (plugin.state['chip'] as num?)?.toDouble() ?? 0.0;
    final model = ChipModel.at((chipNorm * (ChipModel.values.length - 1)).round());
    final list = model.channels;
    final at = list.indexOf(ChipChannel.at(current));
    return list[(at + 1) % list.length].index;
  }

  /// The `fm_alg` index after [current] among the algorithms the Chip in
  /// [plugin]'s chip has (eight on the YM2612, two links on the YM3812),
  /// wrapping round.
  int _nextChipAlgorithm(GFpaPluginInstance plugin, int current) {
    final chipNorm = (plugin.state['chip'] as num?)?.toDouble() ?? 0.0;
    final model = ChipModel.at((chipNorm * (ChipModel.values.length - 1)).round());
    final count = model.operators == 2 ? 2 : 8;
    return (current + 1) % count;
  }

  /// Moves the Chip in [plugin] to a channel its chip has, when a change of
  /// chip (from the panel or a CC) left it on one the chip lacks: the
  /// closest one, so a bass stays a bass. The native chip would fall back
  /// to its first channel on its own; doing it here keeps the saved state
  /// and the panel truthful.
  void _keepChipChannelValid(GFAbstractDescriptorPlugin plugin) {
    final model = ChipModel.at(_chipParamIndex(plugin, 'chip'));
    final channel = ChipChannel.at(_chipParamIndex(plugin, 'channel'));
    final valid = model.closest(channel);
    if (valid != channel) {
      _setGfpaParamById(plugin, 'channel', valid.index.toDouble());
    }
  }

  /// The integer value of the selector [id] of a Chip.
  int _chipParamIndex(GFAbstractDescriptorPlugin plugin, String id) {
    final param = plugin.descriptor.parameters.firstWhere((p) => p.id == id);
    final norm = plugin.getParameter(param.paramId);
    return (param.min + norm * (param.max - param.min)).round();
  }

  // ─── Amp cabinet impulse response ───────────────────────────────────────

  /// Name of the cabinet impulse response loaded into the Amp in [slotId],
  /// or null when there is none.
  String? cabinetIrName(String slotId) {
    final instance = _findById(slotId);
    if (instance is! GFpaPluginInstance) return null;
    final json = instance.state[CabinetIr.stateKey];
    return json is Map ? json['name'] as String? : null;
  }

  /// Loads [ir] into the Amp in [slotId], keeps it in the project, and
  /// switches the cabinet selector to "IR" so the player hears it at once.
  ///
  /// Returns false when the native Amp rejected the IR or is not running
  /// (web, or a native library without the symbol); nothing changes then.
  bool loadCabinetIr(String slotId, CabinetIr ir) {
    final instance = _findById(slotId);
    if (instance is! GFpaPluginInstance) return false;
    final bool loaded;
    try {
      loaded = VstHostService.instance.loadGfpaDspIr(
        slotId,
        ir.samples,
        ir.sampleRate,
      );
    } catch (e) {
      debugPrint('[RackState] loadGfpaDspIr unavailable for $slotId — $e');
      return false;
    }
    if (!loaded) return false;
    instance.state[CabinetIr.stateKey] = ir.toJson();
    _selectCabinet(slotId, 'IR');
    markDirty();
    notifyListeners();
    return true;
  }

  /// Removes the cabinet impulse response from the Amp in [slotId] and from
  /// the project. A cabinet selector left on "IR" goes back to the 2x12, so
  /// the panel shows what is heard.
  void removeCabinetIr(String slotId) {
    final instance = _findById(slotId);
    if (instance is! GFpaPluginInstance) return;
    if (instance.state.remove(CabinetIr.stateKey) == null) return;
    try {
      VstHostService.instance.clearGfpaDspIr(slotId);
    } catch (e) {
      // An older native library without the symbol: the IR stays in the DSP
      // until the slot is rebuilt, but "IR" is no longer selected below.
      debugPrint('[RackState] clearGfpaDspIr unavailable for $slotId — $e');
    }
    if (_selectedCabinet(slotId) == 'IR') _selectCabinet(slotId, '2x12');
    markDirty();
    notifyListeners();
  }

  /// The Amp's `cab_type` parameter in [slotId], or null when the slot has
  /// no live plugin.
  GFDescriptorParameter? _cabinetParam(String slotId) =>
      _audioEffectInstances[slotId]?.descriptor.parameters
          .where((p) => p.id == 'cab_type')
          .firstOrNull;

  /// The option the Amp's cabinet selector in [slotId] is on, e.g. "2x12".
  String? _selectedCabinet(String slotId) {
    final plugin = _audioEffectInstances[slotId];
    final param = _cabinetParam(slotId);
    final options = param?.options;
    if (plugin == null || param == null || options == null) return null;
    final norm = plugin.getParameter(param.paramId);
    final index = (norm * (options.length - 1)).round();
    return options[index.clamp(0, options.length - 1)];
  }

  /// Sets the Amp's cabinet selector to [option] through the live plugin, so
  /// the panel, the saved state and the native DSP all follow.
  void _selectCabinet(String slotId, String option) {
    final plugin = _audioEffectInstances[slotId];
    final notifier = _audioEffectParamNotifiers[slotId];
    final param = _cabinetParam(slotId);
    final options = param?.options;
    if (plugin == null || notifier == null) return;
    if (param == null || options == null) return;
    final index = options.indexOf(option);
    if (index < 0) return;
    plugin.setParameter(param.paramId, index / (options.length - 1));
    notifier.value++; // → _onAudioEffectParamChanged: state + native push
  }

  /// Sends the IR saved in [instance]'s state to its native Amp, after a
  /// project load or when the slot's DSP is created.
  void _pushCabinetIrToNative(GFpaPluginInstance instance) {
    final ir = CabinetIr.fromJson(instance.state[CabinetIr.stateKey]);
    if (ir == null) return;
    VstHostService.instance.loadGfpaDspIr(
      instance.id,
      ir.samples,
      ir.sampleRate,
    );
  }

  /// Push every parameter on the audio-effect plugin for [slotId] to its
  /// native DSP counterpart.
  ///
  /// Each normalised `[0,1]` value is converted to the parameter's declared
  /// physical range before the FFI call, matching what the widget used to do.
  void _syncAudioEffectParamsToNative(String slotId) {
    final plugin = _audioEffectInstances[slotId];
    if (plugin == null) return;
    final vst = VstHostService.instance;
    for (final p in plugin.descriptor.parameters) {
      final norm = plugin.getParameter(p.paramId);
      final physical = p.min + norm * (p.max - p.min);
      vst.setGfpaDspParam(slotId, p.id, physical);
    }
    _pushScaleMaskToNative(slotId);
  }

  /// Names the slot whose CHORD OUT drives [slotId]'s CHORD IN, or clears it
  /// when [sourceSlotId] is null.
  ///
  /// Stored on the slot itself as `masterSlotId`, the same field Jam Mode and
  /// Xen use for their chord cable — not in a map here. A map would have been
  /// invisible to `deriveDataCables`, which redraws every data cable from the
  /// plugin list, so the patch would take the drop and then show no cable.
  ///
  /// A no-op for slots that do not follow chords, so the cable handler can
  /// call this alongside the Jam Mode and Xen equivalents without first
  /// working out which module owns the jack.
  void setChordSource(String slotId, String? sourceSlotId) {
    final slot = _findGfpaById(slotId);
    if (slot == null || !kChordFollowingHarmonizers.contains(slot.pluginId)) {
      return;
    }
    if (slot.masterSlotId == sourceSlotId) return;
    slot.masterSlotId = sourceSlotId;
    // Whatever muted the voices was a key on the keyboard being unplugged.
    _setVoicesMuted(slotId, false);
    // Voice it now rather than waiting for the next chord: patching a cable
    // while holding a chord should do something.
    final notes = _chordNotesForSlot(slotId);
    if (notes != null) _applyChordToHarmonizer(slotId, notes);
    notifyListeners();
    _notifyChanged();
  }

  /// Voices the harmonizer at [slotId] on the chord held on the keyboard
  /// patched into its CHORD IN.
  ///
  /// The chord *sets* the interval controls; it does not take them over. The
  /// played notes are written into the voice parameters like any other value,
  /// so the lanes show what the chord asked for and stay editable afterwards
  /// — the keyboard is a fast way to dial four intervals, not a mode.
  ///
  /// This is also why nothing needs to hold the chord when the keys are
  /// released: the intervals are the controls' own values now, and they stay
  /// until something changes them.
  ///
  /// Intervals are measured from the lowest note played, which the singer is
  /// taken to be supplying: C-E-G asks for two voices at +4 and +7. A single
  /// key is not a chord and is ignored, and notes past the fourth above the
  /// root are dropped because the module has four voices.
  void _applyChordToHarmonizer(String slotId, Set<int> notes) {
    // Fingers never leave the keys together. Re-voicing on a shrinking set
    // means a C-E-G becomes a two-note E-G on the way up off the keyboard and
    // the harmony lurches as the hand lifts, so only a chord that is growing
    // (or holding) counts. The peak resets when the keys are all released,
    // which is what lets the next chord take over — and what leaves the last
    // one standing in between.
    final peak = _chordPeakCount[slotId] ?? 0;
    if (notes.isEmpty) {
      _chordPeakCount[slotId] = 0;
      // A key tapped and released before a second one came was a single
      // note all along: mute now rather than wait for the timer.
      _firePendingVoiceMute(slotId);
      return;
    }
    if (notes.length < peak) return;
    _chordPeakCount[slotId] = notes.length;

    // Either harmonizer: the audio effect and the MIDI FX are separate
    // plugins in separate registries, and both follow a keyboard's chords.
    final plugin = _audioEffectInstances[slotId] ?? _midiFxInstances[slotId];
    if (plugin == null) return;

    // A single key is not a chord. It leaves the intervals alone, and with
    // One Key Mutes on it silences the voices instead.
    if (notes.length < 2) {
      if (_wantsSingleNoteMute(plugin)) _scheduleVoiceMute(slotId);
      return;
    }
    _setVoicesMuted(slotId, false);

    // The voice ceiling comes from the descriptor rather than a constant
    // here, so adding a fifth voice to the module needs no change in the host.
    final voiceParam =
        plugin.descriptor.parameters
            .where((p) => p.id == 'voice_count')
            .firstOrNull;
    if (voiceParam == null) return;
    final maxVoices = voiceParam.max.round();

    final intervals = harmonizerVoicingFromChord(notes, maxVoices: maxVoices);
    if (intervals.isEmpty) return;

    _setGfpaParamById(plugin, 'voice_count', intervals.length.toDouble());
    for (var i = 0; i < intervals.length; i++) {
      // The two modules name the same thing differently — `voice1_semitones`
      // on the audio effect, `interval1` on the MIDI FX. Whichever the module
      // does not declare is simply not found and skipped. A chord only ever
      // asks for voices above its lowest note, so both get positive values.
      _setGfpaParamById(
        plugin,
        'voice${i + 1}_semitones',
        intervals[i].toDouble(),
      );
      _setGfpaParamById(plugin, 'interval${i + 1}', intervals[i].toDouble());
    }

    final notifier = _audioEffectParamNotifiers[slotId];
    if (notifier != null) {
      // One bump drives the whole write-back for an audio effect: the
      // listener copies the parameters into the rack model, pushes them to
      // the native DSP and marks the project dirty, and the slot UI rebuilds
      // off the same notifier.
      notifier.value++;
      return;
    }

    // A MIDI FX has no such notifier — its own lives inside the slot widget,
    // which cannot see a change made from here. Persist the parameters and
    // let the rebuild come from RackState, which that widget watches.
    final instance = _findById(slotId);
    if (instance is GFpaPluginInstance) {
      final bypass = instance.state['__bypass'];
      final bypassCc = instance.state['__bypassCc'];
      instance.state
        ..clear()
        ..addAll(plugin.getState());
      if (bypass != null) instance.state['__bypass'] = bypass;
      if (bypassCc != null) instance.state['__bypassCc'] = bypassCc;
    }
    notifyListeners();
    markDirty();
  }

  /// How long a single key must stay alone before it counts as a single
  /// note rather than the first key of a chord.
  ///
  /// Fingers never land together: the keys of a chord arrive a few
  /// milliseconds apart. Muting on the first one would make the voices dip
  /// out and back at the start of every chord.
  static const _kSingleNoteWindow = Duration(milliseconds: 40);

  /// Single keys waiting out [_kSingleNoteWindow], per harmonizer slot.
  final Map<String, Timer> _pendingVoiceMutes = {};

  /// Harmonizer slots whose voices are muted by a single key.
  final Set<String> _mutedHarmonizers = {};

  /// Whether [plugin] has One Key Mutes switched on. Only the Harmonizer
  /// declares it; the MIDI Harmonizer never mutes.
  bool _wantsSingleNoteMute(GFAbstractDescriptorPlugin plugin) {
    final param =
        plugin.descriptor.parameters
            .where((p) => p.id == 'single_note_mute')
            .firstOrNull;
    if (param == null) return false;
    return plugin.getParameter(param.paramId) >= 0.5;
  }

  /// Mutes [slotId]'s voices once the key held alone has stayed alone for
  /// [_kSingleNoteWindow]. A second key before then cancels it.
  void _scheduleVoiceMute(String slotId) {
    if (_mutedHarmonizers.contains(slotId)) return;
    _pendingVoiceMutes[slotId]?.cancel();
    _pendingVoiceMutes[slotId] = Timer(_kSingleNoteWindow, () {
      _pendingVoiceMutes.remove(slotId);
      _setVoicesMuted(slotId, true);
    });
  }

  /// Mutes [slotId]'s voices now if a single key was waiting to.
  void _firePendingVoiceMute(String slotId) {
    final pending = _pendingVoiceMutes.remove(slotId);
    if (pending == null) return;
    pending.cancel();
    _setVoicesMuted(slotId, true);
  }

  /// Mutes or brings back [slotId]'s harmony voices.
  ///
  /// `voices_muted` is host state, like `scale_mask`: it is never written to
  /// the plugin's parameters, so a project never reopens with its voices
  /// silenced by a key nobody is holding. Bringing the voices back also
  /// drops a single key still waiting to mute them.
  void _setVoicesMuted(String slotId, bool muted) {
    if (!muted) _pendingVoiceMutes.remove(slotId)?.cancel();
    final changed = muted
        ? _mutedHarmonizers.add(slotId)
        : _mutedHarmonizers.remove(slotId);
    if (!changed) return;
    VstHostService.instance.setGfpaDspParam(
      slotId,
      'voices_muted',
      muted ? 1.0 : 0.0,
    );
  }

  /// Whether [slotId]'s harmony voices are muted by a single key.
  @visibleForTesting
  bool harmonizerVoicesMuted(String slotId) =>
      _mutedHarmonizers.contains(slotId);

  /// Writes [physical] to the descriptor parameter named [id], converting to
  /// the normalised form plugins store.
  void _setGfpaParamById(
    GFAbstractDescriptorPlugin plugin,
    String id,
    double physical,
  ) {
    final param =
        plugin.descriptor.parameters.where((p) => p.id == id).firstOrNull;
    if (param == null) return;
    final span = param.max - param.min;
    if (span <= 0) return;
    plugin.setParameter(
      param.paramId,
      ((physical - param.min) / span).clamp(0.0, 1.0),
    );
  }

  /// Largest number of keys seen in the chord currently being held, per
  /// follower slot. Cleared when the keys are released.
  final Map<String, int> _chordPeakCount = {};

  /// Re-voices every harmonizer following a chord. Called when the keys held
  /// on any channel change.
  ///
  /// Reading the source channel's held notes rather than the chord that fired
  /// keeps this correct when several keyboards are patched: a chord played on
  /// one does not re-apply another's notes, because a channel with nothing
  /// held fails the two-note test and is left alone.
  void _onChordChanged() {
    final slotIds = [..._audioEffectInstances.keys, ..._midiFxInstances.keys];
    for (final slotId in slotIds) {
      final notes = _chordNotesForSlot(slotId);
      if (notes != null) _applyChordToHarmonizer(slotId, notes);
    }
  }

  /// The notes currently held on the keyboard patched into [slotId], or null
  /// when the slot is not a harmonizer following a chord.
  Set<int>? _chordNotesForSlot(String slotId) {
    final slot = _findGfpaById(slotId);
    if (slot == null || !kChordFollowingHarmonizers.contains(slot.pluginId)) {
      return null;
    }
    final sourceId = slot.masterSlotId;
    if (sourceId == null) return null;

    final source = _plugins.where((p) => p.id == sourceId).firstOrNull;
    if (source == null) return null;

    final channel = (source.midiChannel - 1).clamp(0, 15);
    return _engine.channels[channel].activeNotes.value;
  }

  /// Sends the scale a slot should follow to its native DSP.
  ///
  /// `scale_mask` is deliberately not a descriptor parameter. It is host
  /// state, not a user setting: it changes whenever the Xen or Jam Mode scale
  /// changes, and saving it into the project would mean reopening a song with
  /// whatever scale happened to be active when it was saved.
  void _pushScaleMaskToNative(String slotId) {
    final mask = _scaleMaskForSlot(slotId);
    // Logged because there is no other way to see this from the outside: a
    // Scale Lock that does nothing looks identical whether the cable is not
    // registering, the source module has no scale to give, or the pitch
    // tracker is not hearing a note. 0xFFF means "nothing patched".
    debugPrint(
      '[RackState] scale mask for $slotId: '
      '0x${mask.toRadixString(16).toUpperCase()}',
    );
    VstHostService.instance.setGfpaDspParam(
      slotId,
      'scale_mask',
      mask.toDouble(),
    );
  }

  /// The scale patched into [slotId]'s SCALE IN jack, as a 12-bit pitch-class
  /// mask with bit 0 = C. All twelve bits means chromatic, under which
  /// snapping cannot move a note.
  ///
  /// Resolved from the cable, not from a channel. An audio effect has no MIDI
  /// channel, so there is nothing to infer a scale from — and picking "any
  /// scale locked anywhere", as the first cut did, is a coin toss the moment
  /// a rack holds two Xen modules. The `scaleOut → scaleIn` cable already
  /// names exactly which module drives which slot for the keyboard and the
  /// vocoder; this reads the same wiring.
  int _scaleMaskForSlot(String slotId) {
    // Xen modules first: they are the ones with a scale worth following, and
    // an active one cabled to this slot wins over a Jam Mode lock.
    for (final entry in _xenPlugins.entries) {
      final instance = _findGfpaById(entry.key);
      if (instance == null) continue;
      if (!instance.targetSlotIds.contains(slotId)) continue;
      if (!_isXenActive(instance)) continue;
      final mask = _maskFor(entry.value.validPitchClasses);
      if (mask != null) return mask;
    }

    // Then Jam Mode, whose scaleOut jack patches the same way.
    for (final plugin in _plugins.whereType<GFpaPluginInstance>()) {
      if (plugin.pluginId != 'com.grooveforge.jammode') continue;
      if (!plugin.targetSlotIds.contains(slotId)) continue;
      final channel = (plugin.midiChannel - 1).clamp(0, 15);
      final mask = _maskFor(_engine.channels[channel].validPitchClasses.value);
      if (mask != null) return mask;
    }

    return 0xFFF; // nothing patched: chromatic, so Scale Lock is a no-op
  }

  /// The Xen or Jam Mode module whose scale [slotId] follows, or null when
  /// none sends it one: the first one, in rack order, that lists [slotId]
  /// among its targets. That target list is the scale cable itself, so the
  /// Autotune's own picker and the back panel's cable always agree.
  String? scaleSourceFor(String slotId) {
    for (final p in _plugins.whereType<GFpaPluginInstance>()) {
      if (!_isScaleSourcePlugin(p)) continue;
      if (p.targetSlotIds.contains(slotId)) return p.id;
    }
    return null;
  }

  /// Makes [slotId] follow the scale of the Xen or Jam Mode module
  /// [sourceId], or of none when it is null: it is unpatched from every
  /// other one first, so it never follows two at once.
  void setScaleSource(String slotId, String? sourceId) {
    for (final p in _plugins.whereType<GFpaPluginInstance>().toList()) {
      if (!_isScaleSourcePlugin(p) || p.id == sourceId) continue;
      if (!p.targetSlotIds.contains(slotId)) continue;
      if (p.pluginId == 'com.grooveforge.xen') {
        removeXenTarget(p.id, slotId);
      } else {
        removeJamModeTarget(p.id, slotId);
      }
    }
    final source = sourceId == null ? null : _findGfpaById(sourceId);
    if (source == null) return;
    if (source.pluginId == 'com.grooveforge.xen') {
      addXenTarget(source.id, slotId);
    } else if (source.pluginId == 'com.grooveforge.jammode') {
      addJamModeTarget(source.id, slotId);
    }
  }

  /// Whether [p] hands out a scale: Xen or Jam Mode.
  static bool _isScaleSourcePlugin(GFpaPluginInstance p) =>
      p.pluginId == 'com.grooveforge.xen' ||
      p.pluginId == 'com.grooveforge.jammode';

  /// Whether a Xen or Jam Mode module is patched into [slotId]'s SCALE IN
  /// jack and currently giving it a scale.
  ///
  /// The Autotune's panel asks this to grey out its own Key and Scale
  /// selectors: a patched scale overrides them in the DSP, and controls that
  /// look live while something else decides the result read as broken.
  bool hasPatchedScale(String slotId) => _scaleMaskForSlot(slotId) != 0xFFF;

  /// Packs a pitch-class set into a 12-bit mask, or null when there is no
  /// usable scale.
  int? _maskFor(Set<int>? pitchClasses) {
    if (pitchClasses == null || pitchClasses.isEmpty) return null;
    var mask = 0;
    for (final pc in pitchClasses) {
      mask |= 1 << (pc % 12);
    }
    return mask;
  }

  /// Re-sends the active scale to every audio effect that is listening for
  /// one. Called when a scale lock changes anywhere.
  void _onScaleChanged() {
    for (final slotId in _audioEffectInstances.keys) {
      _pushScaleMaskToNative(slotId);
    }
  }

  /// Tear down the audio-effect plugin owned by [slotId] (if any): disposes
  /// the Dart plugin, unregisters the native DSP, and disposes the shared
  /// param notifier.
  void _disposeAudioEffectPlugin(String slotId) {
    _silentEffectSlots.remove(slotId);
    _audioEffectParamNotifiers.remove(slotId)?.dispose();
    final plugin = _audioEffectInstances.remove(slotId);
    if (plugin != null) {
      try {
        plugin.dispose();
      } catch (_) {}
      VstHostService.instance.unregisterGfpaDsp(slotId);
    }
  }

  /// Records whether [instance] is a user effect that makes no sound.
  ///
  /// Only user plugins are flagged: a bundled plugin without a native DSP
  /// (an outdated library, the fifth Riff guitar) has other causes, and the
  /// panel's message — "check the graph in your file" — would not apply.
  void _markSilentEffect(GFpaPluginInstance instance, {required bool silent}) {
    if (silent && !CustomPluginLibrary.isReserved(instance.pluginId)) {
      _silentEffectSlots.add(instance.id);
    } else {
      _silentEffectSlots.remove(instance.id);
    }
  }

  /// Whether the user effect in [slotId] shows its panel without changing
  /// the sound, because its `.gfpd` graph could not be built natively.
  bool isSilentEffect(String slotId) => _silentEffectSlots.contains(slotId);

  /// Returns the eagerly-initialised audio-effect plugin for [slotId], or
  /// null if this slot is not an audio effect or has not finished
  /// initialising yet.
  GFDescriptorPlugin? audioEffectInstanceForSlot(String slotId) =>
      _audioEffectInstances[slotId];

  /// Returns the shared param-change notifier for [slotId]. The slot UI
  /// widget hands this to [GFDescriptorPluginUI] so knob turns funnel back
  /// through [_onAudioEffectParamChanged].
  ValueNotifier<int>? audioEffectParamNotifierForSlot(String slotId) =>
      _audioEffectParamNotifiers[slotId];

  /// The pitch classes the MIDI FX at [fxSlotId] may lock its notes to, or
  /// null when nothing sets a scale and every note is allowed.
  ///
  /// No bundled MIDI FX locks to a scale any more (their notes go back to a
  /// keyboard that applies its own); this serves `.gfpd` modules a user
  /// writes with a `snapToScale` binding.
  ///
  /// Called by the MIDI FX on every block, so the answer follows the patch as
  /// it is now: a cable drawn after the FX was created, or a keyboard moved
  /// to another channel. The scale is the one on the channel of the
  /// instrument the FX works for ([_scaleChannelForMidiFx]), and only when
  /// Jam Mode, Xen or that keyboard's own lock sets one there. It used to
  /// fall back to channel 1, so a harmonizer patched to nothing locked to
  /// whatever scale another keyboard had: C#4 with a voice an octave down
  /// played C3.
  Set<int>? _scaleForMidiFx(String fxSlotId) {
    final channel = _scaleChannelForMidiFx(fxSlotId);
    if (channel == null || !_engine.channelHasScaleLock(channel)) return null;
    return _engine.channels[channel].validPitchClasses.value;
  }

  /// The 0-based channel whose scale the MIDI FX at [fxSlotId] follows, or
  /// null when it works for no instrument.
  ///
  /// That is the instrument feeding it notes, found back through any FX
  /// chained before it (a transposer, then this harmonizer). Failing that,
  /// the keyboard on its CHORD IN ("Chords from").
  int? _scaleChannelForMidiFx(String fxSlotId) {
    final fx = _findGfpaById(fxSlotId);
    if (fx == null) return null;
    final fed = _feedingChannel(fx, {fx.id});
    if (fed != null) return fed;
    final sourceId = fx.masterSlotId;
    final source = sourceId == null ? null : _findById(sourceId);
    final channel = source?.midiChannel ?? 0;
    return channel > 0 ? channel - 1 : null;
  }

  /// The channel of the first instrument whose notes reach [fx], walking
  /// back through MIDI FX. [visited] guards against a cable loop.
  int? _feedingChannel(GFpaPluginInstance fx, Set<String> visited) {
    for (final p in _plugins) {
      if (visited.contains(p.id) || !_isFedBy(fx, {p.id})) continue;
      if (p is GFpaPluginInstance && isMidiFxSlot(p)) {
        final upstream = _feedingChannel(p, {...visited, p.id});
        if (upstream != null) return upstream;
        continue;
      }
      if (p.midiChannel > 0) return p.midiChannel - 1;
    }
    return null;
  }

  /// Returns the MIDI channel index (0-based) of the first configured target
  /// slot for [instance], or 0 if no target is set.
  ///
  /// Used to seed the [GFMidiNodeContext.sourceChannelIndex] so time-synced
  /// nodes (e.g., arpeggiators) can align to the correct channel's tempo grid.
  int _resolveSourceChannelForMidiFx(GFpaPluginInstance instance) {
    for (final targetId in instance.targetSlotIds) {
      final target = _findById(targetId);
      if (target != null && target.midiChannel > 0) {
        return target.midiChannel - 1;
      }
    }
    return 0;
  }

  /// Register an initialized [GFMidiDescriptorPlugin] for [slotId].
  ///
  /// Called by [GFpaMidiFxDescriptorSlotUI] to update the parameter state on a
  /// plugin that [RackState] may have already initialized eagerly. The widget's
  /// instance is preferred so knob changes are reflected immediately.
  void registerMidiFxPlugin(String slotId, GFMidiDescriptorPlugin plugin) {
    // Dispose the eagerly-created instance if the widget provides its own.
    _midiFxInstances[slotId]?.dispose();
    _midiFxInstances[slotId] = plugin;
  }

  /// Unregister the MIDI FX plugin for [slotId].
  ///
  /// Called by [GFpaMidiFxDescriptorSlotUI] on disposal. Does NOT dispose the
  /// plugin — [RackState] re-initialises it eagerly so it stays available for
  /// routing even when the slot scrolls off screen.
  void unregisterMidiFxPlugin(String slotId) {
    // Re-initialise from the slot instance so routing continues without the widget.
    final slot = _findById(slotId);
    if (slot is GFpaPluginInstance) {
      // Remove the widget-owned instance first to avoid disposing a live plugin.
      _midiFxInstances.remove(slotId);
      _initMidiFxPlugin(slot); // fire-and-forget
    }
  }

  /// Transforms [events] arriving from hardware on [midiChannel] (1-16)
  /// through the MIDI FX fed by the slots on that channel.
  ///
  /// See [_applyMidiFxFromSlots] for which FX apply and in what order. If no
  /// MIDI FX applies, the original [events] list is returned unchanged.
  List<TimestampedMidiEvent> applyMidiFxForChannel(
    int midiChannel,
    List<TimestampedMidiEvent> events,
    GFTransportContext transport,
  ) {
    // Fast exit: no MIDI FX registered at all → nothing to process.
    if (_midiFxInstances.isEmpty) return events;
    final sourceSlotIds =
        _plugins
            .where((p) => p.midiChannel == midiChannel)
            .map((p) => p.id)
            .toSet();
    return _applyMidiFxFromSlots(sourceSlotIds, events, transport);
  }

  /// Runs one note played on the screen of [sourceSlotId] through the MIDI
  /// FX that slot feeds, and returns what comes out.
  ///
  /// [channel] is the 0-based channel stamped on the event. A [velocity] of
  /// 0 builds a note-off, so a harmonizer releases every voice it added.
  /// Uses the same FX, in the same order, as notes from a hardware
  /// controller ([applyMidiFxForChannel]): both paths share
  /// [_applyMidiFxFromSlots]. With no MIDI FX, the list holds the single
  /// original event, so callers never need a special case.
  List<TimestampedMidiEvent> applyMidiFxToNote({
    required String sourceSlotId,
    required int channel,
    required int note,
    required int velocity,
    required GFTransportContext transport,
  }) {
    final status = (velocity > 0 ? 0x90 : 0x80) | (channel & 0x0F);
    final events = [
      TimestampedMidiEvent(
        ppqPosition: 0.0,
        status: status,
        data1: note,
        data2: velocity,
      ),
    ];
    if (_midiFxInstances.isEmpty) return events;
    return _applyMidiFxFromSlots({sourceSlotId}, events, transport);
  }

  /// Pipes [events] played by one of [sourceSlotIds] through the MIDI FX
  /// that slot feeds, and returns what the source itself should play.
  ///
  /// An FX is fed by a slot in either of two ways:
  /// - a MIDI cable from the slot's MIDI OUT to the FX's MIDI IN (the usual,
  ///   visual setup);
  /// - the FX names the slot in [GFpaPluginInstance.targetSlotIds] (the
  ///   older setup, from before cables).
  ///
  /// From there the FX form a graph: each FX's output follows its own MIDI
  /// OUT cables, into further FX (a chain: transposer, then arpeggiator) or
  /// into instruments, which play it on their own channel. An FX with
  /// nothing on its MIDI OUT is the end of its chain, and its output goes
  /// back to the instrument the notes came from: that is the return path,
  /// with no cable to draw.
  ///
  /// The source plays what comes back. When no chain comes back (every one
  /// ends on another instrument), the source plays its own notes as they
  /// were: a keyboard playing chords while Riff plays their arpeggio.
  ///
  /// FX switched off with their power button pass the notes through
  /// unchanged, so a chain behind them keeps playing.
  List<TimestampedMidiEvent> _applyMidiFxFromSlots(
    Set<String> sourceSlotIds,
    List<TimestampedMidiEvent> events,
    GFTransportContext transport,
  ) {
    if (sourceSlotIds.isEmpty) return events;
    final back = <TimestampedMidiEvent>[];
    var comesBack = false;
    for (final fx in _plugins.whereType<GFpaPluginInstance>()) {
      if (!_midiFxInstances.containsKey(fx.id)) continue;
      if (!_isFedBy(fx, sourceSlotIds)) continue;
      _runMidiFx(fx, events, transport, back, sourceSlotIds);
      comesBack =
          comesBack || _midiFxChainComesBack(fx.id, sourceSlotIds);
    }
    return comesBack ? back : events;
  }

  /// Runs [events] through the MIDI FX [fx], then sends its output on
  /// ([_sendMidiFxOutput]). What reaches the end of a chain, or comes back
  /// by cable to one of [sourceSlotIds], is added to [back], for the
  /// instrument the notes came from.
  void _runMidiFx(
    GFpaPluginInstance fx,
    List<TimestampedMidiEvent> events,
    GFTransportContext transport,
    List<TimestampedMidiEvent> back,
    Set<String> sourceSlotIds,
  ) {
    final plugin = _midiFxInstances[fx.id];
    // Switched off, or not built yet: the FX is a plain wire.
    final passThrough = plugin == null || fx.state['__bypass'] == true;
    final out = passThrough ? events : plugin.processMidi(events, transport);
    _sendMidiFxOutput(fx.id, out, transport, back, sourceSlotIds);
  }

  /// Sends what the MIDI FX [fxId] put out down its MIDI OUT cables: into
  /// the next FX of the chain, or onto instruments, which play it on their
  /// own channel. With no cable on its MIDI OUT, the output goes to [back]:
  /// the instrument the notes came from plays it (the return path the
  /// patch view draws as a dashed cable).
  ///
  /// A cable back into the instrument the notes came from, one of
  /// [sourceSlotIds], is that same return path drawn by hand: its output
  /// goes to [back] too. Into any other instrument, the notes play there,
  /// even another keyboard feeding the chain: an instrument plays what
  /// arrives on its MIDI IN. [sourceSlotIds] is empty for notes an FX
  /// makes on its own (an arpeggiator's next step): they play on every
  /// instrument cabled, on its channel.
  ///
  /// The patch view refuses cables that close a loop between MIDI FX, and
  /// an instrument passes on none of what an FX sends it, so the walk
  /// always ends.
  void _sendMidiFxOutput(
    String fxId,
    List<TimestampedMidiEvent> out,
    GFTransportContext transport,
    List<TimestampedMidiEvent> back, [
    Set<String> sourceSlotIds = const {},
  ]) {
    var plugged = false;
    for (final cable in _audioGraph.connectionsFrom(fxId)) {
      if (cable.fromPort != AudioPortId.midiOut) continue;
      plugged = true;
      // An FX that put out nothing (an arpeggiator waiting for its next
      // step) has nothing to pass on. Its cables still count as plugged.
      if (out.isEmpty) continue;
      final target = _findById(cable.toSlotId);
      if (target is GFpaPluginInstance && isMidiFxSlot(target)) {
        _runMidiFx(target, out, transport, back, sourceSlotIds);
      } else if (sourceSlotIds.contains(cable.toSlotId)) {
        back.addAll(out);
      } else if (target != null && playsMidiNotes(target)) {
        _playMidiFxOutputOn(target, out);
      }
    }
    if (!plugged) back.addAll(out);
  }

  /// Whether the chain that starts at the MIDI FX [fxId] comes back to the
  /// instrument feeding it, one of [sourceSlotIds]: some branch ends on an
  /// FX with nothing on its MIDI OUT, or on a cable back into that
  /// instrument.
  ///
  /// Read from the cables, not from the notes: an arpeggiator puts out
  /// nothing at a note-on, and its keyboard must not play that note
  /// meanwhile just because nothing came back yet.
  bool _midiFxChainComesBack(String fxId, Set<String> sourceSlotIds) {
    var plugged = false;
    for (final cable in _audioGraph.connectionsFrom(fxId)) {
      if (cable.fromPort != AudioPortId.midiOut) continue;
      plugged = true;
      if (sourceSlotIds.contains(cable.toSlotId)) return true;
      final target = _findById(cable.toSlotId);
      final isFx = target is GFpaPluginInstance && isMidiFxSlot(target);
      if (isFx && _midiFxChainComesBack(target.id, sourceSlotIds)) {
        return true;
      }
    }
    return !plugged;
  }

  /// The return paths of the MIDI FX chains: for each MIDI FX with nothing
  /// on its MIDI OUT, the instruments whose notes reach it, which play what
  /// comes out ([_sendMidiFxOutput]). Each pair is (FX id, instrument id).
  ///
  /// No cable carries those notes back, so the patch view draws one, dashed,
  /// from the FX's MIDI OUT to the instrument's MIDI IN: without it a
  /// keyboard into a harmonizer looks like it goes nowhere. Cabling the
  /// FX's MIDI OUT anywhere, back into the keyboard included, replaces it.
  List<(String, String)> midiReturnPaths() {
    final paths = <(String, String)>[];
    for (final fx in _plugins.whereType<GFpaPluginInstance>()) {
      if (!isMidiFxSlot(fx)) continue;
      final plugged = _audioGraph
          .connectionsFrom(fx.id)
          .any((c) => c.fromPort == AudioPortId.midiOut);
      if (plugged) continue;
      for (final source in _feedingInstruments(fx, {fx.id})) {
        paths.add((fx.id, source));
      }
    }
    return paths;
  }

  /// The ids of the instruments whose notes reach [fx], walking back
  /// through MIDI FX, in rack order. [visited] guards against a cable loop.
  Set<String> _feedingInstruments(
    GFpaPluginInstance fx,
    Set<String> visited,
  ) {
    final found = <String>{};
    for (final p in _plugins) {
      if (visited.contains(p.id) || !_isFedBy(fx, {p.id})) continue;
      if (p is GFpaPluginInstance && isMidiFxSlot(p)) {
        found.addAll(_feedingInstruments(p, {...visited, p.id}));
      } else {
        found.add(p.id);
      }
    }
    return found;
  }

  /// Whether a cable from [fromSlotId]'s [fromPort] into [toSlotId] ends
  /// its signal there ([AudioGraph.endsSignal]): a MIDI FX's output into
  /// an instrument, which plays those notes and passes none of them on.
  /// That is what lets a MIDI FX be cabled back into the keyboard that
  /// feeds it.
  bool _cableEndsSignal(
    String fromSlotId,
    AudioPortId fromPort,
    String toSlotId,
  ) {
    if (fromPort != AudioPortId.midiOut) return false;
    final from = _findById(fromSlotId);
    if (from is! GFpaPluginInstance || !isMidiFxSlot(from)) return false;
    final to = _findById(toSlotId);
    return to != null && !(to is GFpaPluginInstance && isMidiFxSlot(to));
  }

  /// Plays the [events] a MIDI FX sent down a cable on the instrument
  /// [target], on [target]'s channel: notes, pitch bends and controllers.
  /// The notes are reported to the MIDI Looper under [target], which is
  /// where they sound.
  void _playMidiFxOutputOn(
    PluginInstance target,
    List<TimestampedMidiEvent> events,
  ) {
    if (_soundVoices.containsKey(target.id)) {
      for (final e in events) {
        _playOnSoundVoice(target.id, e.status, e.data1, e.data2);
      }
      return;
    }
    final ch = (target.midiChannel - 1).clamp(0, 15);
    for (final e in events) {
      if (takesNotesBySlot(target)) {
        _playMidiFxEventBySlot(target.id, e);
      } else if (e.isNoteOn) {
        _engine.playNote(channel: ch, key: e.data1, velocity: e.data2);
      } else if (e.isNoteOff) {
        _engine.stopNote(channel: ch, key: e.data1);
      } else if (e.isPitchBend) {
        _engine.setPitchBend(channel: ch, value: e.pitchBendValue);
      } else if ((e.status & 0xF0) == 0xB0) {
        _engine.setControlChange(
          channel: ch,
          controller: e.data1,
          value: e.data2,
        );
      }
    }
  }

  /// [_playMidiFxOutputOn] for an instrument that takes its notes by slot
  /// ([takesNotesBySlot]) rather than from the engine's channels.
  void _playMidiFxEventBySlot(String slotId, TimestampedMidiEvent e) {
    if (e.isNoteOn) {
      slotNoteOn(slotId, e.data1, e.data2);
    } else if (e.isNoteOff) {
      slotNoteOff(slotId, e.data1);
    } else if (e.isPitchBend) {
      slotPitchBend(slotId, e.pitchBendValue);
    } else if ((e.status & 0xF0) == 0xB0) {
      slotControlChange(slotId, e.data1, e.data2);
    }
  }

  /// Whether [slot] is a MIDI FX: a descriptor plugin that transforms
  /// notes (arpeggiator, harmonizer, transposer, …), as opposed to an
  /// instrument, an audio effect or a harmony module (Jam Mode, Xen).
  bool isMidiFxSlot(GFpaPluginInstance slot) =>
      GFPluginRegistry.instance.findById(slot.pluginId)
          is GFMidiDescriptorPlugin;

  /// Whether the slot [fx] takes MIDI from one of [sourceSlotIds], by
  /// cable or by [GFpaPluginInstance.targetSlotIds].
  bool _isFedBy(GFpaPluginInstance fx, Set<String> sourceSlotIds) {
    if (fx.targetSlotIds.any(sourceSlotIds.contains)) return true;
    // hasMidiOutTo avoids allocating a list of cables per slot.
    return sourceSlotIds.any((id) => _audioGraph.hasMidiOutTo(id, fx.id));
  }

  /// Soundfont whose recorded noises the Riff guitars hold, once loaded.
  String? _riffNoiseBankPath;

  /// Hands every Riff guitar the recorded slides, finger noises and pick
  /// attacks of the FG460s pack, when it is among the loaded soundfonts
  /// (downloaded from the sound library or imported by hand). Runs when the
  /// soundfonts change and when a Riff is added; loads each file once. A
  /// load that finds nothing (the native side not up yet) is tried again on
  /// the next of those.
  void _loadRiffNoiseBank() {
    _loadRiffClassicalBank();
    final path = kFg460sFolkGuitar.installedPathIn(_engine.loadedSoundfonts);
    if (path == null || path == _riffNoiseBankPath) return;
    if (VstHostService.instance.riffLoadNoiseBank(path) > 0) {
      _riffNoiseBankPath = path;
    }
  }

  /// Soundfont whose notes the Riff guitars play as classical HD, once loaded.
  String? _riffClassicalBankPath;

  /// Hands every Riff guitar the FreePats nylon guitar's notes for its
  /// classical HD mode, when the pack is among the loaded soundfonts. Same
  /// triggers and retry as [_loadRiffNoiseBank].
  void _loadRiffClassicalBank() {
    final path =
        kFreePatsClassicalGuitar.installedPathIn(_engine.loadedSoundfonts);
    if (path == null || path == _riffClassicalBankPath) return;
    if (VstHostService.instance.riffLoadClassicalBank(path) > 0) {
      _riffClassicalBankPath = path;
    }
  }

  // ─── MIDI Looper bridge ──────────────────────────────────────────────────

  /// Called for every note an instrument plays, with the rack slot that
  /// plays it, the MIDI status (note-on/off on the slot's channel), the
  /// pitch heard and the velocity. Wired to [LooperEngine.recordFromSource].
  void Function(String slotId, int status, int key, int velocity)?
      onSlotNoteVoiced;

  /// Called when a slot leaves the rack, after its own clean-up. Wired to
  /// the MIDI Looper in [connectLooperToRack].
  void Function(PluginInstance removed)? onPluginRemoved;

  /// Turns a note voiced on engine [channel] (0-based) into a note of the
  /// instrument slot that owns that channel, for [onSlotNoteVoiced].
  void _onEngineNoteVoiced(int channel, bool isNoteOn, int key, int velocity) {
    final callback = onSlotNoteVoiced;
    if (callback == null) return;
    final slot = _loopableSlotOnChannel(channel + 1);
    if (slot == null) return;
    final status = (isNoteOn ? 0x90 : 0x80) | (channel & 0x0F);
    callback(slot.id, status, key, velocity);
  }

  /// The first instrument on [midiChannel] (1-based) that the engine plays,
  /// i.e. whose notes the looper records under its name. Plain loop, no
  /// allocation: it runs for every note.
  PluginInstance? _loopableSlotOnChannel(int midiChannel) {
    for (final p in _plugins) {
      if (p.midiChannel != midiChannel) continue;
      if (p is Vst3PluginInstance) continue; // reported by [slotNoteOn]
      if (isLoopableInstrument(p)) return p;
    }
    return null;
  }

  /// Whether the MIDI Looper can record [p] and replay on it: an instrument
  /// that sounds notes. Drums keep their own patterns, and a keyboard used
  /// only as a MIDI controller makes no sound itself (the instruments it
  /// drives are recorded instead).
  bool isLoopableInstrument(PluginInstance p) {
    if (!playsMidiNotes(p)) return false;
    if (p is DrumGeneratorPluginInstance) return false;
    if (p is GrooveForgeKeyboardPlugin &&
        p.soundfontPath == kMidiControllerOnlySoundfont) {
      return false;
    }
    if (p is GFpaPluginInstance && _midiFxInstances.containsKey(p.id)) {
      return false;
    }
    return true;
  }

  /// The instruments the MIDI Looper can record, in rack order.
  List<PluginInstance> get loopableInstruments =>
      _plugins.where(isLoopableInstrument).toList();

  /// The MIDI FX slots that transform what [slotId] plays: those it feeds,
  /// then the ones further down their chains, in the order the notes reach
  /// them. Shown on the looper's back panel so the user sees that a track
  /// was recorded "via Transposer, Harmonizer".
  List<GFpaPluginInstance> midiFxFeeding(String slotId) {
    final found = <GFpaPluginInstance>[];
    final direct = _plugins
        .whereType<GFpaPluginInstance>()
        .where((fx) => _midiFxInstances.containsKey(fx.id))
        .where((fx) => _isFedBy(fx, {slotId}));
    for (final fx in direct) {
      _collectMidiFxChain(fx, found);
    }
    return found;
  }

  /// Adds [fx] to [found], then every MIDI FX down its MIDI OUT cables.
  void _collectMidiFxChain(
    GFpaPluginInstance fx,
    List<GFpaPluginInstance> found,
  ) {
    if (found.contains(fx)) return;
    found.add(fx);
    for (final cable in _audioGraph.connectionsFrom(fx.id)) {
      if (cable.fromPort != AudioPortId.midiOut) continue;
      final next = _findById(cable.toSlotId);
      if (next is GFpaPluginInstance && isMidiFxSlot(next)) {
        _collectMidiFxChain(next, found);
      }
    }
  }

  // ─── Vocoder ────────────────────────────────────────────────────────────
  //
  // A Vocoder is an audio effect with notes: its voice comes in on its AUDIO
  // IN (usually from the Live Input), its notes on its MIDI IN (usually from
  // a keyboard), and each one has its own native engine. It has no MIDI
  // channel of its own.

  /// Adds a Vocoder ready to sing into: the rack's Live Input (one is added
  /// when there is none) is cabled into its audio input, and the first
  /// keyboard of the rack into its MIDI IN. Without a keyboard, its panel
  /// says what to cable. Returns the new slot.
  GFpaPluginInstance addVocoder() {
    final liveInput =
        _plugins.whereType<LiveInputSourcePluginInstance>().firstOrNull ??
            _addLiveInputForVocoder();
    final vocoder =
        GFpaPluginInstance(id: generateSlotId(), pluginId: kVocoderPluginId);
    addPlugin(vocoder);
    _tryConnect(liveInput.id, AudioPortId.audioOut, vocoder.id,
        AudioPortId.audioIn);
    final keyboard = _plugins.whereType<GrooveForgeKeyboardPlugin>().firstOrNull;
    if (keyboard != null) {
      _tryConnect(
          keyboard.id, AudioPortId.midiOut, vocoder.id, AudioPortId.midiIn);
    }
    return vocoder;
  }

  /// Adds the Live Input a new Vocoder takes its voice from.
  LiveInputSourcePluginInstance _addLiveInputForVocoder() {
    final liveInput = LiveInputSourcePluginInstance(id: generateSlotId());
    addPlugin(liveInput);
    return liveInput;
  }

  /// Lays a cable, unless the graph refuses it (it already exists, or would
  /// close a loop): an automatic cable is a convenience, never an error.
  void _tryConnect(
    String fromSlotId,
    AudioPortId fromPort,
    String toSlotId,
    AudioPortId toPort,
  ) {
    try {
      _audioGraph.connect(fromSlotId, fromPort, toSlotId, toPort);
    } on ArgumentError {
      // Left uncabled; the Vocoder's panel names what is missing.
    }
  }

  /// Creates the native engine of the Vocoder [plugin] and sends it the
  /// slot's settings. A no-op until the audio host is up; startup calls it
  /// again from [initializeAudioEffects].
  void _initVocoderDsp(GFpaPluginInstance plugin) {
    final created =
        VstHostService.instance.registerGfpaDsp(plugin.id, kVocoderPluginId);
    if (!created) return;
    for (final key in kVocoderDefaults.keys) {
      VstHostService.instance.setGfpaDspParam(
        plugin.id,
        key,
        vocoderSetting(plugin.state, key),
      );
    }
    _syncVocoderInputs();
    _refreshVocoderTunings();
    // The engine only now exists for the routing to put it in its chain.
    VstHostService.instance.syncAudioRouting(
      _audioGraph,
      routedPlugins,
      keyboardSfIds: _buildKeyboardSfIds(),
    );
  }

  /// Sets the Vocoder [slotId]'s setting [key] (see vocoder_settings.dart):
  /// stored in the slot, so it is saved with the project, and sent to its
  /// engine.
  void setVocoderSetting(String slotId, String key, double value) {
    final plugin = _findGfpaById(slotId);
    if (plugin == null || plugin.pluginId != kVocoderPluginId) return;
    if (plugin.state[key] == value) return;
    plugin.state[key] = value;
    VstHostService.instance.setGfpaDspParam(slotId, key, value);
    notifyListeners();
    markDirty();
  }

  /// The Vocoders of the rack.
  Iterable<GFpaPluginInstance> get _vocoders => _plugins
      .whereType<GFpaPluginInstance>()
      .where((p) => p.pluginId == kVocoderPluginId);

  /// Points every Vocoder at its voice. With the Live Input cabled into it,
  /// it reads the microphone directly: the Live Input's own output trails it
  /// by ~64 ms, too late to play a vocoder with. Anything else cabled into it
  /// is read from its input as an ordinary effect's would be.
  void _syncVocoderInputs() {
    for (final v in _vocoders) {
      VstHostService.instance.vocoderSetMicDirect(v.id, _fedByLiveInput(v.id));
    }
  }

  /// Whether an audio cable runs from a Live Input into [slotId].
  bool _fedByLiveInput(String slotId) => _audioGraph.connections.any(
        (c) =>
            c.toSlotId == slotId &&
            !c.toPort.isMidi &&
            _findById(c.fromSlotId) is LiveInputSourcePluginInstance,
      );

  /// Whether any audio cable runs into [slotId], so the panel can say what to
  /// cable when nothing does.
  bool hasAudioInput(String slotId) => _audioGraph.connections
      .any((c) => c.toSlotId == slotId && !c.toPort.isMidi);

  /// The keyboard whose notes the Vocoder [slotId] plays: the first one
  /// cabled into its MIDI IN, or null.
  PluginInstance? vocoderKeyboard(String slotId) => _keyboardCabledInto(slotId);

  /// The first keyboard cabled into [slotId]'s MIDI IN, or null.
  PluginInstance? _keyboardCabledInto(String slotId) {
    for (final c in _audioGraph.connections) {
      if (c.toSlotId != slotId || c.toPort != AudioPortId.midiIn) continue;
      final from = _findById(c.fromSlotId);
      if (from is GrooveForgeKeyboardPlugin) return from;
    }
    return null;
  }

  /// Gives every Vocoder the tuning of the keyboard that plays it, so the
  /// microtonal scale Xen puts on that keyboard reaches the Vocoder too, held
  /// notes included. Equal temperament when no keyboard is cabled.
  void _refreshVocoderTunings() {
    for (final v in _vocoders) {
      final keyboard = vocoderKeyboard(v.id);
      final ch = keyboard == null ? -1 : keyboard.midiChannel - 1;
      final table = (ch >= 0 && ch < 16) ? _engine.channelTuning(ch) : null;
      VstHostService.instance.vocoderSetTuning(v.id, table);
    }
  }

  /// Gives every instrument played by cable the tuning of the keyboard that
  /// plays it: the Vocoders, and the Riffs and Chips on another channel.
  void _refreshCabledTunings() {
    _refreshVocoderTunings();
    _refreshPoolInstrumentTunings();
  }

  /// Retunes each Riff and Chip with [poolInstrumentTuning].
  void _refreshPoolInstrumentTunings() {
    for (final p in _plugins) {
      if (p is! GFpaPluginInstance || !isPoolInstrumentId(p.pluginId)) continue;
      VstHostService.instance.riffSetTuning(p.id, poolInstrumentTuning(p.id));
    }
  }

  /// The tuning table the Riff or Chip [slotId] plays in: its own channel's,
  /// or else the one of the keyboard cabled into it; null for equal
  /// temperament.
  ///
  /// A controller such as the Vortex sends on one channel only, so a Chip is
  /// usually played through a cable from the keyboard on that channel, and
  /// Xen retunes the keyboard. The engine only retunes the instrument on the
  /// retuned channel itself; without the keyboard's table, the notes Xen
  /// snaps would reach the Chip in equal temperament.
  Float64List? poolInstrumentTuning(String slotId) {
    final slot = _findById(slotId);
    if (slot == null) return null;
    final own = slot.midiChannel - 1;
    final ownTable = (own >= 0 && own < 16) ? _engine.channelTuning(own) : null;
    if (ownTable != null) return ownTable;
    final keyboard = _keyboardCabledInto(slotId);
    final ch = keyboard == null ? -1 : keyboard.midiChannel - 1;
    return (ch >= 0 && ch < 16) ? _engine.channelTuning(ch) : null;
  }

  /// Whether [p] takes its notes by slot rather than through an engine
  /// channel: a VST3 instrument (addressed in the plugin host) or a Vocoder
  /// (which has no channel: it plays what its MIDI IN cables send it).
  bool takesNotesBySlot(PluginInstance? p) =>
      p is Vst3PluginInstance ||
      (p is GFpaPluginInstance && p.pluginId == kVocoderPluginId);

  /// Plays a note-on on the slot-addressed instrument [slotId]
  /// ([takesNotesBySlot]) and reports it to the looper, like
  /// [AudioEngine.playNote] does for the other instruments.
  void slotNoteOn(String slotId, int key, int velocity) {
    final slot = _findById(slotId);
    if (slot == null) return;
    _sendSlotNoteOn(slot, key, velocity);
    final ch = (slot.midiChannel - 1).clamp(0, 15);
    // A Vocoder has no channel whose keys could light up.
    if (slot.midiChannel > 0) _engine.noteOnUiOnly(channel: ch, key: key);
    onSlotNoteVoiced?.call(slotId, 0x90 | ch, key, velocity);
  }

  /// Note-off counterpart of [slotNoteOn].
  void slotNoteOff(String slotId, int key) {
    final slot = _findById(slotId);
    if (slot == null) return;
    _sendSlotNoteOff(slot, key);
    final ch = (slot.midiChannel - 1).clamp(0, 15);
    if (slot.midiChannel > 0) _engine.noteOffUiOnly(channel: ch, key: key);
    onSlotNoteVoiced?.call(slotId, 0x80 | ch, key, 0);
  }

  /// Pitch bend ([value] the 14-bit MIDI word) on a slot-addressed
  /// instrument.
  void slotPitchBend(String slotId, int value) {
    final slot = _findById(slotId);
    if (slot is Vst3PluginInstance) {
      VstHostService.instance.pitchBend(slotId, 0, value);
    } else if (slot != null) {
      VstHostService.instance.vocoderPitchBend(slotId, value);
    }
  }

  /// A MIDI controller on a slot-addressed instrument.
  void slotControlChange(String slotId, int controller, int value) {
    final slot = _findById(slotId);
    if (slot is Vst3PluginInstance) {
      VstHostService.instance.controlChange(slotId, 0, controller, value);
    } else if (slot != null) {
      VstHostService.instance.vocoderControlChange(slotId, controller, value);
    }
  }

  /// The note-on itself, without reporting it: for loop playback.
  void _sendSlotNoteOn(PluginInstance slot, int key, int velocity) {
    if (slot is Vst3PluginInstance) {
      VstHostService.instance.noteOn(slot.id, 0, key, velocity / 127.0);
    } else {
      VstHostService.instance.vocoderNoteOn(slot.id, key, velocity);
    }
  }

  /// The note-off itself, without reporting it: for loop playback.
  void _sendSlotNoteOff(PluginInstance slot, int key) {
    if (slot is Vst3PluginInstance) {
      VstHostService.instance.noteOff(slot.id, 0, key);
    } else {
      VstHostService.instance.vocoderNoteOff(slot.id, key);
    }
  }

  /// Replays one note of a loop track on the instrument [slotId].
  ///
  /// Loops are recorded after MIDI FX and scale snapping, as they were
  /// heard, so playback skips both: running the Harmonizer again would add
  /// its voices twice, and an arpeggiator would re-arpeggiate its own notes.
  /// The note is played on the slot's current channel (not the one stored
  /// in [status]) and is not reported back to the looper, so a loop never
  /// records itself.
  ///
  /// Does nothing when the slot no longer exists (orphan track).
  void replayLoopNote(String slotId, int status, int key, int velocity) {
    final slot = _findById(slotId);
    if (slot == null) return;
    final command = status & 0xF0;
    final isNoteOn = command == 0x90 && velocity > 0;
    final isNoteOff = command == 0x80 || (command == 0x90 && velocity == 0);
    if (command == 0xE0 || command == 0xB0) {
      _replayControl(slot, status, key, velocity);
      return;
    }
    if (!isNoteOn && !isNoteOff) return;
    if (_replayOnGeneratorTargets(slot, isNoteOn, key, velocity)) return;
    if (slot is GrooveForgeKeyboardPlugin &&
        slot.soundfontPath == kMidiControllerOnlySoundfont) {
      // A silent MIDI-controller keyboard (only from old projects): play on
      // the instruments it drives.
      for (final target in cabledInstruments(slot)) {
        _replayOnInstrument(target, isNoteOn, key, velocity);
      }
      return;
    }
    _replayOnInstrument(slot, isNoteOn, key, velocity);
  }

  /// Replays a pitch bend or a controller of a loop track (a bend played
  /// on the wheel, or one the tracker's effects make) where its notes
  /// sound: on the instrument [slot], or on the instruments a generator or
  /// a MIDI-controller keyboard drives.
  void _replayControl(PluginInstance slot, int status, int data1, int data2) {
    final event = TimestampedMidiEvent(
      ppqPosition: 0,
      status: status,
      data1: data1,
      data2: data2,
    );
    for (final target in _loopReplayTargets(slot)) {
      _playMidiFxOutputOn(target, [event]);
    }
  }

  /// The instruments a loop track of [slot] sounds on: those a generator
  /// or a MIDI-controller keyboard is cabled into, the slot itself
  /// otherwise (a Drum Generator cabled nowhere plays its own soundfont, a
  /// Bass Generator cabled nowhere is silent).
  List<PluginInstance> _loopReplayTargets(PluginInstance slot) {
    final isDrums = slot is DrumGeneratorPluginInstance;
    final drives = isDrums ||
        slot is BassGeneratorPluginInstance ||
        (slot is GrooveForgeKeyboardPlugin &&
            slot.soundfontPath == kMidiControllerOnlySoundfont);
    if (!drives) return [slot];
    final targets = cabledInstruments(slot);
    if (targets.isEmpty && isDrums) return [slot];
    return targets;
  }

  /// How many semitones a full pitch bend reaches on the instrument
  /// [slotId]: a Chip's own "Bend range", 2 for every other instrument
  /// (the General MIDI default the soundfonts follow). The tracker's
  /// slides and glides are drawn on that scale.
  int pitchBendRangeOf(String slotId) {
    final slot = _findById(slotId);
    if (slot == null) return 2;
    final target = _loopReplayTargets(slot).firstOrNull ?? slot;
    if (target is! GFpaPluginInstance || target.pluginId != kChipPluginId) return 2;
    final plugin = audioEffectInstanceForSlot(target.id);
    final param = plugin?.descriptor.parameters
        .where((p) => p.id == 'bend_range')
        .firstOrNull;
    if (plugin == null || param == null) return 2;
    final value = param.min + plugin.getParameter(param.paramId) * (param.max - param.min);
    return value.round().clamp(1, 48);
  }

  /// Plays a note of a frozen generator line (a looper clip whose
  /// instrument is a Drum or Bass Generator) where the generator itself
  /// would: on every instrument its MIDI OUT is cabled into. Returns false
  /// for any other slot, and for a Drum Generator cabled nowhere, which
  /// plays its own soundfont on its own channel like an instrument.
  bool _replayOnGeneratorTargets(
    PluginInstance slot,
    bool isNoteOn,
    int key,
    int velocity,
  ) {
    final isDrums = slot is DrumGeneratorPluginInstance;
    if (!isDrums && slot is! BassGeneratorPluginInstance) return false;
    final targets = cabledInstruments(slot);
    if (targets.isEmpty) return !isDrums; // a bass cabled nowhere is silent
    for (final target in targets) {
      _replayOnInstrument(target, isNoteOn, key, velocity);
    }
    return true;
  }

  /// Sounds one replayed loop note on [target], without snapping or
  /// reporting it to the looper.
  void _replayOnInstrument(
    PluginInstance target,
    bool isNoteOn,
    int key,
    int velocity,
  ) {
    if (_soundVoices.containsKey(target.id)) {
      _playOnSoundVoice(target.id, isNoteOn ? 0x90 : 0x80, key, isNoteOn ? velocity : 0);
      return;
    }
    final ch = (target.midiChannel - 1).clamp(0, 15);
    if (takesNotesBySlot(target)) {
      final lit = target.midiChannel > 0;
      if (isNoteOn) {
        _sendSlotNoteOn(target, key, velocity);
        if (lit) _engine.noteOnUiOnly(channel: ch, key: key);
      } else {
        _sendSlotNoteOff(target, key);
        if (lit) _engine.noteOffUiOnly(channel: ch, key: key);
      }
      return;
    }
    if (isNoteOn) {
      _engine.playNote(
        channel: ch,
        key: key,
        velocity: velocity,
        snap: false,
        recordable: false,
      );
    } else {
      _engine.stopNote(channel: ch, key: key, snap: false, recordable: false);
    }
  }

  /// Whether a note sent down a MIDI cable to [target] should be played on
  /// [target]'s channel.
  ///
  /// Only modules with a MIDI channel play notes. MIDI FX and audio effects
  /// have channel 0: they take MIDI to transform or follow it, and playing
  /// the note "on their channel" sounded it a second time on channel 1.
  bool playsMidiNotes(PluginInstance target) =>
      target.midiChannel > 0 ||
      (target is GFpaPluginInstance && target.pluginId == kVocoderPluginId);

  /// The instruments that play what [source] sends down its MIDI OUT cables
  /// ([playsMidiNotes]).
  ///
  /// With [otherChannelsOnly], those on [source]'s own channel are left out:
  /// a keyboard playing its own soundfont already plays its channel, and an
  /// instrument there would hear each note twice. That is what lets a
  /// keyboard with a guitar soundfont also drive Riff, in Noises only, on
  /// another channel, from a controller that sends on one channel only.
  List<PluginInstance> cabledInstruments(
    PluginInstance source, {
    bool otherChannelsOnly = false,
  }) {
    final out = <PluginInstance>[];
    for (final cable in _audioGraph.connectionsFrom(source.id)) {
      if (cable.fromPort != AudioPortId.midiOut) continue;
      final target = _plugins.where((p) => p.id == cable.toSlotId).firstOrNull;
      if (target == null || !playsMidiNotes(target)) continue;
      if (otherChannelsOnly && target.midiChannel == source.midiChannel) continue;
      out.add(target);
    }
    return out;
  }

  /// `true` when at least one MIDI FX plugin is currently registered.
  ///
  /// Used by the MIDI hot path to skip the entire [applyMidiFxForChannel]
  /// pipeline (and avoid its allocations) when the rack has no MIDI FX slots.
  bool get hasMidiFxPlugins => _midiFxInstances.isNotEmpty;

  /// Return the [GFMidiDescriptorPlugin] registered for [slotId], or null.
  ///
  /// Used by [_PianoBody] to look up MIDI FX plugins connected via patch cable
  /// so on-screen keyboard notes can be routed through the MIDI FX chain.
  GFMidiDescriptorPlugin? midiFxInstanceForSlot(String slotId) =>
      _midiFxInstances[slotId];

  /// Returns `true` when the MIDI FX slot with [slotId] has been bypassed
  /// (its power toggle is off, i.e. `state['__bypass'] == true`).
  ///
  /// Used by [_PianoBody._applyMidiChain] to skip bypassed effects for
  /// on-screen keyboard input, mirroring the bypass check already present
  /// in [applyMidiFxForChannel] for hardware MIDI controller input.
  bool isMidiFxBypassed(String slotId) {
    for (final p in _plugins) {
      if (p.id == slotId && p is GFpaPluginInstance) {
        return p.state['__bypass'] == true;
      }
    }
    return false;
  }

  /// Trigger a native audio routing rebuild without modifying the rack.
  ///
  /// Used by GFPA descriptor slot widgets after registering or unregistering
  /// a native DSP instance so that [VstHostService] can wire the insert chain.
  void syncAudioRoutingIfNeeded() {
    VstHostService.instance.syncAudioRouting(
      _audioGraph,
      routedPlugins,
      keyboardSfIds: _buildKeyboardSfIds(),
    );
  }

  /// Returns the next unused MIDI channel (1–16), or -1 if all are taken.
  /// Slots with [midiChannel] == 0 (MIDI FX / pure effect) are not counted.
  /// Channels the metronome may borrow when no Drum Generator is in the
  /// rack, 0-based: MIDI channel 10 first, the GM percussion channel, then
  /// from the top down, away from the channels new slots take first.
  static const List<int> _metronomeCandidates = [
    9, 15, 14, 13, 12, 11, 10, 8, 7, 6, 5, 4, 3, 2, 1, 0,
  ];

  /// The 0-based MIDI channel the metronome clicks on, set to the GM drum
  /// bank so its notes sound as percussion rather than piano.
  ///
  /// A Drum Generator's channel is already on the drum bank, so the click
  /// uses it. Without one, the click borrows a channel no slot plays —
  /// channel 10 when free — and moves it to the drum bank; an instrument
  /// that later takes that channel selects its own bank and program. When
  /// every channel is taken, the click stays on channel 10 as it is.
  int metronomeChannel() {
    for (final p in _plugins) {
      if (p is DrumGeneratorPluginInstance &&
          p.midiChannel >= 1 &&
          p.midiChannel <= 16) {
        return p.midiChannel - 1;
      }
    }
    final used = {
      for (final p in _plugins)
        if (p.midiChannel > 0) p.midiChannel - 1,
    };
    for (final ch in _metronomeCandidates) {
      if (used.contains(ch) || !_engine.channelPlaysSoundfont(ch)) continue;
      _engine.ensureDrumBank(ch);
      return ch;
    }
    return 9;
  }

  /// How many more Chips the rack can play: the native pool holds
  /// [kMaxChips], shared by the Chip modules and the sound tracks' hidden
  /// instances, and a Chip past that has no engine and stays silent.
  int get chipSlotsLeft =>
      (kMaxChips - _rackChipCount - _soundVoiceRoom.length)
          .clamp(0, kMaxChips);

  /// How many Chip modules the rack holds.
  int get _rackChipCount => _plugins
      .where((p) => p is GFpaPluginInstance && p.pluginId == kChipPluginId)
      .length;

  // ─── Sound tracks' hidden instances ───────────────────────────────────────
  //
  // A sound track (spec section 10) plays a library sound, not a module:
  // the rack runs a hidden Chip for it, outside [plugins], which the player
  // never sees. It takes its notes by id (no MIDI channel), shares the
  // native pool with the Chip modules, and is routed to the mix like them.

  /// The hidden instances, by id ([SoundTrack.voiceId]).
  final Map<String, GFpaPluginInstance> _soundVoices = {};

  /// The sounds the looper last asked for ([syncSoundVoices]), by instance
  /// id, kept to give a waiting instance its engine when a Chip leaves.
  Map<String, LibrarySound> _wantedVoices = const {};

  /// The instances that have room in the native pool: the first ones, as
  /// many as the Chip modules leave. The others stay silent.
  Set<String> _soundVoiceRoom = const {};

  /// Instances whose engine is being made (async), so it is made once.
  final Set<String> _voicesStarting = {};

  /// Whether [initializeAudioEffects] ran, i.e. the native host is up and
  /// an instance can get its engine right away.
  bool _audioEffectsStarted = false;

  /// Called when the player turns a knob of a hidden instance (its Chip
  /// panel, opened from the sequencer): the sound in the library must
  /// follow, and so must every other track that plays it.
  void Function(String voiceId, Map<String, dynamic> params)?
      onSoundVoiceEdited;

  /// Where the hidden instances' notes go: the native host, which plays a
  /// Chip by its id. Tests put a sink they can read in its place.
  SoundVoiceSink soundVoiceSink = const HostSoundVoiceSink();

  /// The sound tracks' hidden instances.
  Iterable<GFpaPluginInstance> get soundVoices => _soundVoices.values;

  /// The hidden instance [id], or null.
  GFpaPluginInstance? soundVoice(String? id) => _soundVoices[id];

  /// Whether [id] is a sound track's hidden instance.
  bool isSoundVoice(String? id) => _soundVoices.containsKey(id);

  /// Whether the hidden instance [id] has no room in the native pool, and
  /// so plays nothing.
  bool isSoundVoiceSilent(String id) =>
      _soundVoices.containsKey(id) && !_soundVoiceRoom.contains(id);

  /// Every slot that makes sound: the rack's modules and the hidden
  /// instances, as the audio routing must see them.
  List<PluginInstance> get routedPlugins =>
      [..._plugins, ..._soundVoices.values];

  /// Makes the hidden instances match [wanted] (instance id to the sound
  /// it plays): new ones are made, gone ones freed, changed sounds pushed
  /// to their engine. Cheap when nothing changed, and silent then: the
  /// looper calls it on each of its changes.
  void syncSoundVoices(Map<String, LibrarySound> wanted) {
    _wantedVoices = Map.of(wanted);
    final room = (kMaxChips - _rackChipCount).clamp(0, kMaxChips);
    final newRoom = wanted.keys.take(room).toSet();
    var changed = !setEquals(newRoom, _soundVoiceRoom);
    _soundVoiceRoom = newRoom;
    for (final id in _soundVoices.keys.toList()) {
      if (wanted.containsKey(id)) continue;
      _removeSoundVoice(id);
      changed = true;
    }
    for (final e in wanted.entries) {
      if (_ensureSoundVoice(e.key, e.value)) changed = true;
    }
    if (changed) notifyListeners();
  }

  /// Runs [syncSoundVoices] again on the last sounds asked for, after a
  /// Chip module came or went and the room in the pool changed.
  void _resyncSoundVoices() {
    if (_wantedVoices.isEmpty && _soundVoices.isEmpty) return;
    syncSoundVoices(_wantedVoices);
  }

  /// Makes or updates the hidden instance [id] for [sound], and gives it
  /// its engine when it has room in the pool. Returns whether anything
  /// the screens show changed (a new instance, a new name or sound).
  bool _ensureSoundVoice(String id, LibrarySound sound) {
    final isNew = !_soundVoices.containsKey(id);
    final voice = _soundVoices.putIfAbsent(
      id,
      () => GFpaPluginInstance(
        id: id,
        pluginId: sound.engine,
        state: Map<String, dynamic>.from(sound.params),
      ),
    );
    final renamed = voice.customName != sound.name;
    voice.customName = sound.name;
    final edited = _applySoundParams(voice, sound.params);
    if (!_soundVoiceRoom.contains(id)) {
      _disposeAudioEffectPlugin(id);
    } else {
      _startSoundVoice(voice);
    }
    return isNew || renamed || edited;
  }

  /// Gives [voice] its engine, once the native host is up and if it has
  /// none yet.
  void _startSoundVoice(GFpaPluginInstance voice) {
    final id = voice.id;
    if (!_audioEffectsStarted) return;
    if (_audioEffectInstances.containsKey(id)) return;
    if (!_voicesStarting.add(id)) return;
    unawaited(
      _initAudioEffectPlugin(voice).whenComplete(() => _voicesStarting.remove(id)),
    );
  }

  /// Sets [voice] to [params] when they differ from what it holds, and
  /// pushes them to its engine. Returns whether they differed.
  bool _applySoundParams(GFpaPluginInstance voice, Map<String, dynamic> params) {
    if (mapEquals(voice.state, params)) return false;
    voice.state
      ..clear()
      ..addAll(params);
    final plugin = _audioEffectInstances[voice.id];
    if (plugin == null) return true;
    plugin.loadState(Map<String, dynamic>.from(params));
    _syncAudioEffectParamsToNative(voice.id);
    // Lets an open panel of this instance redraw its knobs.
    final notifier = _audioEffectParamNotifiers[voice.id];
    if (notifier != null) notifier.value++;
    return true;
  }

  /// Frees the hidden instance [id]: its notes stop and its engine goes.
  void _removeSoundVoice(String id) {
    _disposeAudioEffectPlugin(id);
    _soundVoices.remove(id);
    VstHostService.instance.syncAudioRouting(
      _audioGraph,
      routedPlugins,
      keyboardSfIds: _buildKeyboardSfIds(),
    );
  }

  /// Plays one MIDI event on the hidden instance [id], which takes its
  /// notes by id: note-on, note-off, pitch bend or controller.
  void _playOnSoundVoice(String id, int status, int data1, int data2) {
    final host = soundVoiceSink;
    final command = status & 0xF0;
    if (command == 0x90 && data2 > 0) {
      host.riffNoteOn(id, data1, data2);
    } else if (command == 0x80 || command == 0x90) {
      host.riffNoteOff(id, data1);
    } else if (command == 0xE0) {
      // 14-bit bend, centre 8192, to [-1, 1].
      final value = (data2 << 7) | data1;
      host.riffPitchBend(id, ((value - 8192) / 8192).clamp(-1.0, 1.0));
    } else if (command == 0xB0) {
      host.riffControlChange(id, data1, data2);
    }
  }

  /// Plays a note the player sends to the sound track [voiceId] (from the
  /// sequencer's keyboard) and reports it to the looper, which records it
  /// under that track like the notes of a module.
  void playOnSoundVoice(String voiceId, int status, int data1, int data2) {
    if (!_soundVoices.containsKey(voiceId)) return;
    _playOnSoundVoice(voiceId, status, data1, data2);
    onSlotNoteVoiced?.call(voiceId, status, data1, data2);
  }

  int nextAvailableMidiChannel() {
    final used =
        _plugins
            .where((p) => p.midiChannel > 0)
            .map((p) => p.midiChannel)
            .toSet();
    for (int ch = 1; ch <= 16; ch++) {
      if (!used.contains(ch)) return ch;
    }
    return -1;
  }

  /// Generates a unique slot ID (e.g. "slot-3").
  String generateSlotId() {
    int n = _plugins.length;
    while (_plugins.any((p) => p.id == 'slot-$n')) {
      n++;
    }
    return 'slot-$n';
  }
}

/// Delivers the MIDI the engine routes to [riffMode] channels to the pool
/// instruments (Riff guitars and Chips) on that channel.
///
/// Both are per slot — two guitars on two channels are two native engines —
/// so each event is matched to its slot by MIDI channel. The rack holds a
/// handful of slots, so a scan per event costs nothing next to the FFI call.
class _RiffRouter implements RiffMidiSink {
  _RiffRouter(this._rack);

  final RackState _rack;

  /// Calls [send] with the slot id of every Riff or Chip on 0-based
  /// [channel].
  void _forEachOn(int channel, void Function(String slotId) send) {
    for (final p in _rack._plugins) {
      if (p is GFpaPluginInstance &&
          isPoolInstrumentId(p.pluginId) &&
          p.midiChannel == channel + 1) {
        send(p.id);
      }
    }
  }

  @override
  void riffNoteOn(int channel, int note, int velocity) => _forEachOn(
      channel, (id) => VstHostService.instance.riffNoteOn(id, note, velocity));

  @override
  void riffNoteOff(int channel, int note) => _forEachOn(
      channel, (id) => VstHostService.instance.riffNoteOff(id, note));

  @override
  void riffPitchBend(int channel, double bend) => _forEachOn(
      channel, (id) => VstHostService.instance.riffPitchBend(id, bend));

  @override
  void riffSetTuning(int channel, Float64List? centsOffsets) => _forEachOn(
      channel, (id) => VstHostService.instance.riffSetTuning(id, centsOffsets));

  @override
  void riffControlChange(int channel, int controller, int value) => _forEachOn(
      channel,
      (id) => VstHostService.instance.riffControlChange(id, controller, value));
}

/// Receives the MIDI the rack plays on the sound tracks' hidden instances,
/// which take it by id rather than on a MIDI channel.
abstract class SoundVoiceSink {
  /// A note starts on the instance [id].
  void riffNoteOn(String id, int note, int velocity);

  /// A note stops on the instance [id].
  void riffNoteOff(String id, int note);

  /// The pitch bend of the instance [id], from -1 to 1.
  void riffPitchBend(String id, double bend);

  /// A controller of the instance [id].
  void riffControlChange(String id, int controller, int value);
}

/// [SoundVoiceSink] of the app: the native host plays the instance.
class HostSoundVoiceSink implements SoundVoiceSink {
  /// The only sink the app uses.
  const HostSoundVoiceSink();

  @override
  void riffNoteOn(String id, int note, int velocity) =>
      VstHostService.instance.riffNoteOn(id, note, velocity);

  @override
  void riffNoteOff(String id, int note) =>
      VstHostService.instance.riffNoteOff(id, note);

  @override
  void riffPitchBend(String id, double bend) =>
      VstHostService.instance.riffPitchBend(id, bend);

  @override
  void riffControlChange(String id, int controller, int value) =>
      VstHostService.instance.riffControlChange(id, controller, value);
}

/// What [RackState.duplicatePlugin] did.
enum DuplicateOutcome {
  /// The copy is in the rack, right under the original.
  done,

  /// This module cannot be duplicated (see [RackState.canDuplicate]).
  notDuplicable,

  /// The copy needs a MIDI channel and all 16 are taken.
  noFreeChannel,
}
