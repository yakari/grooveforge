import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';
import 'package:provider/provider.dart';
import 'package:flutter_midi_command/flutter_midi_command.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart'
    show GFTransportContext, TimestampedMidiEvent;

import '../l10n/app_localizations.dart';
import '../models/audio_looper_plugin_instance.dart';
import '../models/engine_toast.dart';
import '../models/audio_port_id.dart';
import '../constants/soundfont_sentinels.dart';
import '../models/grooveforge_keyboard_plugin.dart';
import '../models/plugin_instance.dart';
import '../models/vst3_plugin_instance.dart';
import '../models/bass_generator_plugin_instance.dart';
import '../models/drum_generator_plugin_instance.dart';
import '../services/song_structure.dart';
import '../services/audio_engine.dart';
import '../services/audio_graph.dart';
import '../services/audio_looper_engine.dart';
import '../services/cc_mapping_service.dart';
import 'cc_preferences.dart';
import '../services/bass_generator_engine.dart';
import '../services/drum_generator_engine.dart';
import '../services/looper_engine.dart';
import '../services/midi_service.dart';
import '../services/patch_drag_controller.dart';
import '../services/project_history.dart';
import '../services/project_service.dart';
import '../services/rack_state.dart';
import '../services/vst_host_service.dart';
import '../services/transport_engine.dart';
import '../widgets/audio_latency_indicator.dart';
import '../widgets/add_plugin_sheet.dart';
import '../widgets/patch_cable_edits.dart';
import '../widgets/patch_cable_overlay.dart';
import '../widgets/project_history_dialog.dart';
import '../widgets/rack/gfpa_jam_mode_slot_ui.dart';
import '../widgets/looper/looper_dock.dart';
import '../widgets/rack/slot_back_panel_widget.dart';
import '../widgets/rack_slot_widget.dart';
import '../widgets/rack/rack_reorder.dart';
import '../widgets/rack/rack_slot_icon.dart';
import '../widgets/rack/patch_panel_list.dart';
import '../widgets/audio_settings_bar.dart';
import '../widgets/rehearsals_layer.dart';
import '../widgets/transport_bar.dart';
import '../widgets/user_guide_modal.dart';
import 'preferences_screen.dart';

/// Pre-computed routing snapshot for one MIDI channel.
///
/// Built once by [_RackScreenState._rebuildRoutingCache] and reused on every
/// incoming MIDI note without any heap allocations. Replaced entirely whenever
/// [RackState] or [AudioGraph] fires [notifyListeners] (slot added/removed,
/// cable connected/disconnected).
class _ChannelRouting {
  /// VST3 slots on this MIDI channel.
  final List<Vst3PluginInstance> vst3Slots = [];

  /// GFK slots with a MIDI-only soundfont (no FluidSynth; cable routing only).
  final List<GrooveForgeKeyboardPlugin> midiOnlySlots = [];

  /// GFK slots with a real soundfont (FluidSynth plays + loopers are fed).
  final List<GrooveForgeKeyboardPlugin> synthSlots = [];
}

/// The main screen of GrooveForge v2: a reorderable plugin rack.
///
/// Replaces [SynthesizerScreen]. Each row in the list is a [RackSlotWidget]
/// backed by a [PluginInstance]. The app bar provides project file I/O
/// (open / save / new). A FAB adds new plugin slots.
class RackScreen extends StatefulWidget {
  const RackScreen({super.key, this.patchViewVisible});

  /// Whether the back panel is showing, hoisted out of this screen.
  ///
  /// Passed in by the shell so a system back gesture can close the patch view
  /// before it reaches the app — the shell has to know the rack is in it, and
  /// the flag used to be private here. Null means nobody outside cares and the
  /// screen owns the notifier itself, the same arrangement `TransportBar` uses
  /// for its supplementary bars.
  final ValueNotifier<bool>? patchViewVisible;

  @override
  State<RackScreen> createState() => _RackScreenState();
}

class _RackScreenState extends State<RackScreen> {
  /// The rack screen whose callbacks are currently installed on the shared
  /// [AudioEngine], [RackState] and [AudioLooperEngine].
  ///
  /// When a rack screen is replaced (the shell rebuilding it under another
  /// parent), Flutter runs the new screen's [initState] *before* the old
  /// screen's [dispose]. If the old screen cleared the callbacks
  /// unconditionally, it would wipe the ones the new screen had just
  /// installed, and every CC mapping aimed at a module, the transport or a
  /// global action would go silent while MIDI learn kept working.
  static _RackScreenState? _callbackOwner;

  void Function()? _toastListener;
  final ScrollController _scrollController = ScrollController();
  StreamSubscription<MidiDevice>? _newDeviceSubscription;

  /// The open project's file name, shown as the title; null until the
  /// project is opened from or saved to a file.
  String? _projectName;

  // ── Cached service references ─────────────────────────────────────────────
  // Populated once in initState. Eliminates context.read<T>() traversals
  // on every incoming MIDI note — each read is O(widget-tree depth).
  late RackState _rackState;
  late AudioEngine _engine;
  late AudioGraph _audioGraph;
  late VstHostService _vstSvc;
  late LooperEngine _looperEngine;
  late TransportEngine _transportEngine;

  // ── Per-channel routing cache ──────────────────────────────────────────────
  // Rebuilt by [_rebuildRoutingCache] whenever RackState or AudioGraph
  // notifies (structural changes only — not on every note event).
  // Hot path: zero allocations — just Map/List reads.
  final Map<int, _ChannelRouting> _routingCache = {};

  /// Keyboard slots playing their own soundfont that have an instrument on
  /// another channel cabled to their MIDI OUT: only these forward the notes
  /// they receive (see [_routeExternalMidiFromSynthSlot]).
  final Set<String> _synthCableSources = {};

  /// Cached [GFTransportContext] for the MIDI FX pipeline.
  ///
  /// Avoids allocating a new object on every MIDI event. Updated whenever
  /// [TransportEngine] notifies (tempo / play-state change).
  late GFTransportContext _cachedTransport;

  /// Timer that periodically scrolls the list while the user holds a cable
  /// drag near the top or bottom edge of the patch view.
  Timer? _autoScrollTimer;

  /// Debounce timer for CC-triggered transport toggle actions.
  ///
  /// Prevents double-toggle when a controller sends both press (127) and
  /// release (0) CC events for the same button.
  Timer? _transportDebounce;

  /// Debounce timer for the CC-triggered channel-swap macro.
  ///
  /// Prevents rapid double-swap when a hardware button sends repeated CC
  /// messages: only the first press within 250 ms fires the swap.
  Timer? _swapDebounce;

  /// Debounce timer for MIDI-triggered auto-scroll.
  ///
  /// When hardware MIDI notes arrive in rapid succession (e.g. a chord),
  /// each note would otherwise trigger a [Scrollable.ensureVisible] call,
  /// scheduling 300 ms of animation work on the UI thread and starving
  /// subsequent MIDI bytes waiting in the isolate message queue.
  /// This timer defers the scroll until 60 ms after the last incoming event,
  /// so only one scroll animation runs per burst of notes.
  Timer? _midiScrollDebounce;

  /// Last known pointer position (global) during a cable drag.
  /// Stored so the auto-scroll timer can poke [PatchDragController] with a
  /// fresh position on each scroll tick, keeping the live cable repainted.
  Offset? _lastDragPointer;

  /// Key placed on the [Stack] that contains the rack list and cable overlays.
  /// Used in [_handleDragAutoScroll] to convert the pointer's global position
  /// into the patch-area's local coordinate space for edge detection.
  final GlobalKey _patchAreaKey = GlobalKey();

  /// The module drag in progress, if any; see [RackReorderView].
  late final RackReorderController _reorder = RackReorderController(
    areaKey: _patchAreaKey,
    // The patch view never collapses to rows: its jacks must stay mounted
    // for the cables. With the preference on it folds its panels instead,
    // jacks and all (see PatchPanelList).
    collapseWhileDragging:
        () => _engine.collapseRackWhileDragging.value && !_isPatchView.value,
  );

  /// The patch view's cable overlay, which a tap over the rack is handed to
  /// (to select a cable).
  final GlobalKey<PatchCableOverlayState> _cableOverlayKey =
      GlobalKey<PatchCableOverlayState>();

  /// The module whose cables are in focus in the patch view: its cables stay
  /// bright, the others fade. Set by a tap on a back panel's name.
  final ValueNotifier<String?> _cableFocus = ValueNotifier<String?>(null);

  /// Lanes the cables need, hence the gutter the back panels leave free.
  final ValueNotifier<int> _cableLanes = ValueNotifier<int>(0);

  /// Where and when the current pointer went down, to tell a tap from a
  /// scroll or a drag in the patch view.
  Offset? _tapDownPosition;
  Duration? _tapDownTime;

  /// The front panel lifted by a full-size drag, floating under the finger
  /// above the rack while a spacer keeps its place in the list. Measured
  /// when the drag starts, before anything is rebuilt.
  final ValueNotifier<RackLift?> _frontLift = ValueNotifier<RackLift?>(null);

  /// The module being dragged in the folded look, kept after release so it
  /// can be scrolled into view once the full rack is back.
  String? _reorderedId;

  /// The full rack's scroll offset when a folded drag began, restored on
  /// release so the rack does not jump back to its top.
  double _offsetBeforeReorder = 0;

  /// Controls whether the rack shows front panels (default) or back panels
  /// (patch view) for cable routing.
  late final ValueNotifier<bool> _isPatchView =
      widget.patchViewVisible ?? ValueNotifier(false);

  /// Controls whether the supplementary bars (audio settings, etc.) are
  /// shown below the transport bar. Toggled via the chevron in [TransportBar].
  final ValueNotifier<bool> _supplementaryBarsVisible = ValueNotifier(false);

  /// Compact display mode: whether the bars under the transport (song form,
  /// audio settings, pinned Jam and Looper bars) are folded away, leaving
  /// the transport's single line at the top of the screen.
  final ValueNotifier<bool> _topFolded = ValueNotifier(false);

  // GlobalKeys per slot id, used by ensureVisible in auto-scroll.
  final Map<String, GlobalKey> _slotKeys = {};

  // GlobalKeys per slot id for the back panels of the patch view, used to
  // find where each one sits while a module is being moved there.
  final Map<String, GlobalKey> _backSlotKeys = {};

  /// GlobalKeys per jack, keyed by "$slotId:${portId.name}".
  /// Shared between [SlotBackPanelWidget] and [PatchCableOverlay] so the
  /// overlay can resolve jack screen positions for cable rendering.
  final Map<String, GlobalKey> _jackKeys = {};

  @override
  void initState() {
    super.initState();
    // Only the start and end of a module drag matter here, not every move.
    _reorder.held.addListener(_onReorderChanged);
    debugPrint('RackScreen: initState START');

    // ── Cache service references once ────────────────────────────────────────
    // All subsequent hot-path code reads from these fields instead of calling
    // context.read<T>() (which traverses the widget tree) per MIDI event.
    _rackState = context.read<RackState>();
    _engine = context.read<AudioEngine>();
    _audioGraph = context.read<AudioGraph>();
    _vstSvc = context.read<VstHostService>();
    _looperEngine = context.read<LooperEngine>();
    _transportEngine = context.read<TransportEngine>();
    _cachedTransport = _transportEngine.toGFTransportContext();

    // Build the per-channel routing snapshot. Listeners below keep it fresh.
    _rackState.addListener(_rebuildRoutingCache);
    _audioGraph.addListener(_rebuildRoutingCache);
    _rebuildRoutingCache();

    final midiService = context.read<MidiService>();
    final ccMappingService = context.read<CcMappingService>();

    _engine.ccMappingService = ccMappingService;

    // From here on this screen owns the shared callbacks; see _callbackOwner.
    _callbackOwner = this;

    // Looper recording and playback are wired in main.dart
    // (connectLooperToRack): the looper has no cables to follow.

    // Wire global CC looper actions (1009, 1012) from AudioEngine to LooperEngine.
    // They drive the project's looper, which every project has.
    //   1009 = unified looper button (record/stop/play/overdub — same as on-screen)
    //   1012 = stop
    _engine.onLooperSystemAction = (int actionCode, int ccValue) {
      switch (actionCode) {
        case 1009:
          _looperEngine.looperButtonPress(kProjectLooperId);
        case 1012:
          _looperEngine.stopPressed(kProjectLooperId);
      }
    };

    // Wire audio looper CC actions (1015, 1016).
    final audioLooperEngine = context.read<AudioLooperEngine>();
    // The pedal drives the first Audio Looper of the rack, in rack order,
    // as its MIDI pedal card says.
    _engine.onAudioLooperSystemAction = (int actionCode, int ccValue) {
      final slotId = _rackState.plugins
          .whereType<AudioLooperPluginInstance>()
          .map((p) => p.id)
          .where(audioLooperEngine.clips.containsKey)
          .firstOrNull;
      if (slotId == null) return;
      switch (actionCode) {
        case 1015:
          audioLooperEngine.looperButtonPress(slotId);
        case 1016:
          audioLooperEngine.stop(slotId);
      }
    };

    // Surface a toast the first time the audio looper's total allocated
    // memory crosses its soft cap. Fires at most once per session (the
    // engine re-arms the guard when the user frees a clip). Not a hard
    // cap — recording continues past this threshold on purpose so a live
    // performance never gets silently truncated.
    audioLooperEngine.onMemoryCapExceeded = (usedBytes, capBytes) {
      final l10n = AppLocalizations.of(context);
      final usedMb = (usedBytes / (1024 * 1024)).toStringAsFixed(1);
      final capMb = (capBytes / (1024 * 1024)).round();
      _engine.toastNotifier.value = LocalizedTextToast(
        l10n != null
            ? l10n.audioLooperMemoryCapWarning(usedMb, capMb)
            : 'Audio looper memory: $usedMb MB / $capMb MB cap',
      );
    };

    // Slot-addressed CC parameter control — routes to RackState.
    _engine.onSlotParamCc = _rackState.handleSlotParamCc;

    // Transport CC actions (play/stop, tap tempo, metronome toggle).
    // No CC value gate — some controllers send value=0 on press.
    // Debounced (250ms) to prevent double-toggle from press+release pairs.
    _engine.onTransportCc = (action, ccValue) {
      if (_transportDebounce?.isActive ?? false) return;
      _transportDebounce = Timer(const Duration(milliseconds: 250), () {});
      switch (action) {
        case TransportAction.playStop:
          _transportEngine.isPlaying
              ? _transportEngine.stop()
              : _transportEngine.play();
        case TransportAction.tapTempo:
          _transportEngine.tapTempo();
        case TransportAction.metronomeToggle:
          _transportEngine.metronomeEnabled =
              !_transportEngine.metronomeEnabled;
      }
    };

    // Drum Generator pattern cycling.
    _rackState.onDrumPatternCycle = (slotId, patternId) {
      context.read<DrumGeneratorEngine>().loadBuiltinPattern(slotId, patternId);
    };

    // Audio Looper slot-addressed CC actions.
    _rackState.onAudioLooperParamCc = (slotId, paramKey) {
      switch (paramKey) {
        case 'loop_button':
          audioLooperEngine.looperButtonPress(slotId);
        case 'stop':
          audioLooperEngine.stop(slotId);
      }
    };

    // Global CC actions (system volume).
    _engine.onGlobalCc = (action, ccValue) {
      switch (action) {
        case GlobalAction.systemVolume:
          _engine.setSystemVolume(ccValue / 127.0);
          final pct = (ccValue / 127.0 * 100).round();
          final l10n = AppLocalizations.of(context);
          _engine.toastNotifier.value = LocalizedTextToast(
            l10n != null ? l10n.toastSystemVolume(pct) : 'System volume: $pct%',
          );
      }
    };

    // Channel-swap macro — debounced toggle (fire on CC > 63).
    _engine.onSwapSlots = (slotIdA, slotIdB, swapCables) {
      // Ignore "release" messages (CC value 0 dispatches with the same target).
      // The AudioEngine passes the raw CC value to _dispatchCcMapping, but the
      // callback signature doesn't include it — SwapTarget fires for any value.
      // We rely on the debounce to prevent double-fire from press+release.
      if (_swapDebounce?.isActive ?? false) return;
      _swapDebounce = Timer(const Duration(milliseconds: 250), () {});

      _rackState.swapSlots(slotIdA, slotIdB, swapCables: swapCables);

      // Toast — show human-readable slot names.
      final nameA =
          _rackState.plugins
              .where((p) => p.id == slotIdA)
              .firstOrNull
              ?.shownName ??
          slotIdA;
      final nameB =
          _rackState.plugins
              .where((p) => p.id == slotIdB)
              .firstOrNull
              ?.shownName ??
          slotIdB;
      final l10n = AppLocalizations.of(context);
      _engine.toastNotifier.value = LocalizedTextToast(
        l10n != null
            ? l10n.toastSwapped(nameA, nameB)
            : 'Swapped: $nameA ↔ $nameB',
      );
    };

    // When the transport starts playing, arm any waiting looper sessions.
    _transportEngine.addListener(_onTransportChanged);

    midiService.onMidiDataReceived = (packet) {
      // Check whether an incoming CC matches any MIDI FX bypass assignment and
      // toggle it, and feed CC events to all looper sessions (for CC learn
      // mode and bound looper actions).  This is a side-effect check — the CC
      // still flows through the rest of the pipeline normally.
      if (packet.data.length >= 2) {
        final command = packet.data[0] & 0xF0;
        if (command == 0xB0) {
          _rackState.handleBypassCcEvent(packet.data[1]);
        }
      }

      // Fast path: if no MIDI FX are registered, dispatch directly without
      // creating a TimestampedMidiEvent or running applyMidiFxForChannel.
      // MIDI FX are rare and change only on structural rack edits, so this
      // branch is taken for the vast majority of notes.
      if (!_rackState.hasMidiFxPlugins) {
        if (!_routeMidiToVst3Plugins(packet)) {
          _engine.processMidiPacket(packet);
        }
        return;
      }

      // MIDI FX path: harmonizers/transposers may expand one event into many.
      final events = _applyMidiFxToPacket(packet);
      for (final event in events) {
        final dispatched = _eventToPacket(event, packet);
        // If a VST3 slot owns this MIDI channel, send only to the VST3 plugin
        // and skip FluidSynth entirely — otherwise the soundfont plays in parallel.
        if (!_routeMidiToVst3Plugins(dispatched)) {
          _engine.processMidiPacket(dispatched);
        }
      }
    };

    ccMappingService.lastEventNotifier.addListener(() {
      final event = ccMappingService.lastEventNotifier.value;
      if (event == null || !mounted) return;
      // Debounce: cancel any pending scroll and restart the timer. This way,
      // a burst of notes (chord) results in a single scroll attempt after the
      // burst settles, instead of one per note which keeps Flutter rendering
      // frames and delays MIDI bytes sitting in the isolate message queue.
      final channel = event.channel;
      _midiScrollDebounce?.cancel();
      _midiScrollDebounce = Timer(const Duration(milliseconds: 60), () {
        if (mounted) _handleAutoScroll(channel);
      });
    });

    _toastListener = () {
      // The engine publishes typed toasts; localize here, where the
      // player's language is known.
      final toast = _engine.toastNotifier.value;
      if (toast == null || !mounted) return;
      final l10n = AppLocalizations.of(context);
      if (l10n != null) {
        final msg = toast.localize(l10n);
        ScaffoldMessenger.of(context).clearSnackBars();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(msg), duration: const Duration(seconds: 2)),
        );
      }
    };
    _engine.toastNotifier.addListener(_toastListener!);
    _engine.inputDeviceDisconnected.addListener(_onInputDeviceDisconnected);

    _newDeviceSubscription = midiService.onNewDeviceDetected.listen((device) {
      if (mounted) _showNewDeviceModal(device);
    });

    // Auto-show welcome guide for new versions.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final packageInfo = await PackageInfo.fromPlatform();
      final currentVersion =
          '${packageInfo.version}+${packageInfo.buildNumber}';
      if (_engine.lastSeenVersion.value != currentVersion) {
        if (mounted) {
          _showUserGuide();
          _engine.markWelcomeAsSeen(currentVersion);
        }
      }
    });
    debugPrint('RackScreen: initState END');
  }

  /// Tells the player their microphone went away, in their language. The
  /// engine has no localisation context, so the message is built here.
  void _onInputDeviceDisconnected() {
    if (!_engine.inputDeviceDisconnected.value || !mounted) return;
    final l10n = AppLocalizations.of(context);
    if (l10n == null) return;
    _engine.toastNotifier.value = LocalizedTextToast(l10n.micDisconnectedToast);
  }

  @override
  void dispose() {
    _rackState.removeListener(_rebuildRoutingCache);
    _audioGraph.removeListener(_rebuildRoutingCache);
    _newDeviceSubscription?.cancel();
    if (_toastListener != null) {
      _engine.toastNotifier.removeListener(_toastListener!);
    }
    _engine.inputDeviceDisconnected.removeListener(_onInputDeviceDisconnected);
    _transportEngine.removeListener(_onTransportChanged);
    _releaseSharedCallbacks();
    _transportDebounce?.cancel();
    _swapDebounce?.cancel();
    _autoScrollTimer?.cancel();
    _midiScrollDebounce?.cancel();
    _reorder.dispose();
    _frontLift.dispose();
    _cableFocus.dispose();
    _cableLanes.dispose();
    _scrollController.dispose();
    // Only if this screen made it: a notifier handed down by the shell
    // outlives the screen.
    if (widget.patchViewVisible == null) _isPatchView.dispose();
    _topFolded.dispose();
    super.dispose();
  }

  /// Clears the callbacks this screen installed on shared services, but only
  /// if no newer rack screen has installed its own since (see
  /// [_callbackOwner]).
  void _releaseSharedCallbacks() {
    if (!identical(_callbackOwner, this)) return;
    _callbackOwner = null;
    _engine.onLooperSystemAction = null;
    _engine.onSlotParamCc = null;
    _engine.onTransportCc = null;
    _engine.onGlobalCc = null;
    _engine.onSwapSlots = null;
    _engine.onAudioLooperSystemAction = null;
    _rackState.onDrumPatternCycle = null;
    _rackState.onAudioLooperParamCc = null;
    context.read<AudioLooperEngine>().onMemoryCapExceeded = null;
  }

  /// Called when the [TransportEngine] state changes.
  ///
  /// Notifies [LooperEngine] when the transport transitions to playing so that
  /// armed looper sessions begin recording in sync with the downbeat.
  void _onTransportChanged() {
    // Refresh the cached transport context so MIDI FX plugins always see the
    // current BPM and play-state without allocating a new object per event.
    _cachedTransport = _transportEngine.toGFTransportContext();
    if (_transportEngine.isPlaying) {
      _looperEngine.onTransportPlay();
    }
  }

  // ─── Routing cache ──────────────────────────────────────────────────────────

  /// Rebuilds the per-channel routing snapshot from the current rack and graph.
  ///
  /// Called once in [initState] and again whenever [RackState] or [AudioGraph]
  /// fires [notifyListeners] (slot added/removed, cable connected/disconnected).
  ///
  /// After this method returns, [_routingCache] and [_synthCableSources] are
  /// fully up-to-date so the MIDI hot path ([_routeMidiToVst3Plugins]) can
  /// serve queries without any heap allocation.
  void _rebuildRoutingCache() {
    _routingCache.clear();
    _synthCableSources.clear();

    final plugins = _rackState.plugins;

    // ── Per-channel slot classification ──────────────────────────────────────
    for (final plugin in plugins) {
      final routing = _routingCache.putIfAbsent(
        plugin.midiChannel,
        _ChannelRouting.new,
      );
      if (plugin is Vst3PluginInstance) {
        routing.vst3Slots.add(plugin);
      } else if (plugin is GrooveForgeKeyboardPlugin) {
        if (plugin.soundfontPath == kMidiControllerOnlySoundfont) {
          routing.midiOnlySlots.add(plugin);
        } else {
          routing.synthSlots.add(plugin);
        }
      }
    }

    // ── Soundfont keyboards forwarding to instruments on other channels ──────
    for (final routing in _routingCache.values) {
      for (final src in routing.synthSlots) {
        if (_rackState
            .cabledInstruments(src, otherChannelsOnly: true)
            .isNotEmpty) {
          _synthCableSources.add(src.id);
        }
      }
    }
  }

  // ─── Patch view toggle ──────────────────────────────────────────────────────

  /// Log a snapshot of all rack modules and their audio connections whenever
  /// the user switches between front (slot) view and back (patch) view.
  ///
  /// Emits one line per module (id, displayName, type) and one line per audio
  /// connection so that bug reports can describe the wiring unambiguously.
  void _logRackStateOnViewSwitch({required bool toBackView}) {
    final rack = context.read<RackState>();
    final graph = context.read<AudioGraph>();
    final direction =
        toBackView ? 'front → back (patch)' : 'back (patch) → front';

    final buf = StringBuffer();
    buf.writeln('─── RackScreen view switch: $direction ───');

    // ── Modules ──────────────────────────────────────────────────────────────
    buf.writeln('Modules (${rack.plugins.length}):');
    for (final p in rack.plugins) {
      final type = p.runtimeType.toString();
      buf.writeln('  [${p.id}] "${p.displayName}" ($type)');
    }

    // ── Audio connections ─────────────────────────────────────────────────────
    final audioConns =
        graph.connections
            .where(
              (c) =>
                  c.fromPort != AudioPortId.midiOut &&
                  c.toPort != AudioPortId.midiIn,
            )
            .toList();
    buf.writeln('Audio connections (${audioConns.length}):');
    for (final c in audioConns) {
      buf.writeln(
        '  [${c.fromSlotId}]:${c.fromPort.name} → [${c.toSlotId}]:${c.toPort.name}',
      );
    }

    debugPrint(buf.toString());
  }

  // ─── MIDI FX preprocessing ───────────────────────────────────────────────

  /// Convert a raw [MidiPacket] to a [TimestampedMidiEvent], run it through
  /// any active MIDI FX chains, and return the resulting event list.
  ///
  /// If no MIDI FX targets the incoming channel the original event is returned
  /// as a single-element list unchanged. If a harmonizer or transposer is
  /// active the list may contain additional events.
  ///
  /// PPQ position is 0.0 for real-time external events (no block position).
  List<TimestampedMidiEvent> _applyMidiFxToPacket(MidiPacket packet) {
    if (packet.data.isEmpty) return const [];

    final status = packet.data[0];
    final data1 = packet.data.length >= 2 ? packet.data[1] : 0;
    final data2 = packet.data.length >= 3 ? packet.data[2] : 0;

    final event = TimestampedMidiEvent(
      ppqPosition: 0.0,
      status: status,
      data1: data1,
      data2: data2,
    );

    // MIDI channel: 0-based in status byte, 1-based in rack slots.
    final midiChannel = (status & 0x0F) + 1;

    // Use cached rack state and transport context — no context.read<>() calls.
    return _rackState.applyMidiFxForChannel(midiChannel, [
      event,
    ], _cachedTransport);
  }

  /// Wrap a [TimestampedMidiEvent] back into a [MidiPacket], reusing the
  /// [original] packet's device and timestamp for correct routing.
  MidiPacket _eventToPacket(TimestampedMidiEvent event, MidiPacket original) {
    return MidiPacket(
      Uint8List.fromList([event.status, event.data1, event.data2]),
      original.timestamp,
      original.device,
    );
  }

  // ─── Auto-scroll ────────────────────────────────────────────────────────────

  /// Routes incoming MIDI messages to VST3 and MIDI-controller-only keyboard
  /// slots on the matching channel, bypassing FluidSynth for those paths.
  ///
  /// - **VST3 slots** receive note events directly via [VstHostService].
  /// - **GrooveForge Keyboard** with soundfont [kMidiControllerOnlySoundfont]
  ///   behaves like the former Virtual Piano: scale-snapped notes and expression
  ///   follow MIDI OUT cables (see [_RackSlotPiano] for touch input).
  ///
  /// Returns `true` when FluidSynth must not handle this packet for the channel
  /// (VST3 and/or MIDI-only keyboard). Normal GFK slots still use FluidSynth.
  bool _routeMidiToVst3Plugins(MidiPacket packet) {
    if (packet.data.isEmpty) return false;
    final statusByte = packet.data[0];
    final midiChannel = (statusByte & 0x0F) + 1; // 0-based → 1-based

    // Use pre-computed routing snapshot — zero allocations, zero provider reads.
    final routing = _routingCache[midiChannel];
    if (routing == null) return false;

    final vst3Slots = routing.vst3Slots;
    final gfkMidiOnlySlots = routing.midiOnlySlots;
    final gfkSynthSlots = routing.synthSlots;

    if (vst3Slots.isEmpty &&
        gfkMidiOnlySlots.isEmpty &&
        gfkSynthSlots.isEmpty) {
      return false;
    }

    final command = statusByte & 0xF0;
    if ((command == 0x90 || command == 0x80) && packet.data.length >= 2) {
      final note = packet.data[1];
      final velocity = packet.data.length >= 3 ? packet.data[2] : 0;
      final isNoteOn = command == 0x90 && velocity > 0;

      // ── Direct VST3 routing (reported to the looper by RackState) ────────
      for (final plugin in vst3Slots) {
        if (isNoteOn) {
          _rackState.slotNoteOn(plugin.id, note, velocity);
        } else {
          _rackState.slotNoteOff(plugin.id, note);
        }
      }

      // ── MIDI-only GFK cable routing (legacy Virtual Piano behaviour) ─────
      for (final src in gfkMidiOnlySlots) {
        _routeExternalMidiThroughPatchMidiSource(
          source: src,
          note: note,
          velocity: velocity,
          isNoteOn: isNoteOn,
          engine: _engine,
          audioGraph: _audioGraph,
          vstSvc: _vstSvc,
          rack: _rackState,
        );
      }

      // ── GrooveForge Keyboard (with synth): cabled instruments ────────────
      // FluidSynth plays the note on the keyboard's channel (this returns
      // false for it below); the MIDI OUT cables carry it on to the rest.
      for (final gfk in gfkSynthSlots) {
        if (!_synthCableSources.contains(gfk.id)) continue;
        _routeExternalMidiFromSynthSlot(
          source: gfk,
          note: note,
          velocity: velocity,
          isNoteOn: isNoteOn,
        );
      }
    } else if (_isExpressionCommand(command) && packet.data.length >= 2) {
      // ── Pitch bend / CC / channel pressure forwarding ────────────────────
      for (final src in gfkMidiOnlySlots) {
        _routeExpressionThroughPatchMidiSource(
          source: src,
          command: command,
          data1: packet.data[1],
          data2: packet.data.length >= 3 ? packet.data[2] : 0,
          engine: _engine,
          audioGraph: _audioGraph,
          vstSvc: _vstSvc,
          rack: _rackState,
        );
      }
      for (final src in gfkSynthSlots) {
        if (!_synthCableSources.contains(src.id)) continue;
        _routeExpressionThroughPatchMidiSource(
          source: src,
          command: command,
          data1: packet.data[1],
          data2: packet.data.length >= 3 ? packet.data[2] : 0,
          engine: _engine,
          audioGraph: _audioGraph,
          vstSvc: _vstSvc,
          rack: _rackState,
          skipOwnChannel: true,
        );
      }
      // VST3 slots receive expression directly (they replace FluidSynth).
      if (vst3Slots.isNotEmpty) {
        _routeExpressionToVst3Slots(
          command: command,
          data1: packet.data[1],
          data2: packet.data.length >= 3 ? packet.data[2] : 0,
          vst3Slots: vst3Slots,
          vstSvc: _vstSvc,
        );
      }
    }

    return vst3Slots.isNotEmpty || gfkMidiOnlySlots.isNotEmpty;
  }

  /// Returns true when [command] is a MIDI expression message that must be
  /// forwarded through VP cable connections: pitch bend, control change, or
  /// channel pressure (aftertouch).
  bool _isExpressionCommand(int command) =>
      command == 0xE0 || command == 0xB0 || command == 0xD0;

  /// Forwards a pitch-bend value (raw 14-bit) to a target engine channel.
  ///
  /// Channel pressure (0xD0) is re-mapped to CC#1 via [AudioEngine] to match
  /// the same conversion that [AudioEngine.processMidiPacket] applies for
  /// hardware MIDI — keeping behaviour consistent regardless of MIDI source.
  void _dispatchExpressionToEngineChannel({
    required int command,
    required int data1,
    required int data2,
    required int targetCh,
    required AudioEngine engine,
  }) {
    switch (command) {
      case 0xE0:
        // Pitch bend: 14-bit value reconstructed from two 7-bit bytes.
        final pitchValue = (data2 << 7) | data1;
        engine.setPitchBend(channel: targetCh, value: pitchValue);
      case 0xB0:
        engine.setControlChange(
          channel: targetCh,
          controller: data1,
          value: data2,
        );
      case 0xD0:
        // Channel pressure → CC#1 (modulation), matching processMidiPacket.
        engine.setControlChange(
          channel: targetCh,
          controller: engine.aftertouchDestCc.value,
          value: data1,
        );
    }
  }

  /// Sends an expression message (pitch bend, CC, aftertouch) directly to
  /// each VST3 slot on the matching channel, bypassing FluidSynth.
  void _routeExpressionToVst3Slots({
    required int command,
    required int data1,
    required int data2,
    required List<Vst3PluginInstance> vst3Slots,
    required VstHostService vstSvc,
  }) {
    for (final plugin in vst3Slots) {
      switch (command) {
        case 0xE0:
          // The raw 14-bit bend: the plugin applies its own bend range.
          vstSvc.pitchBend(plugin.id, 0, data2 << 7 | data1);
        case 0xB0:
          vstSvc.controlChange(plugin.id, 0, data1, data2);
        case 0xD0:
          // Sent as channel pressure, as the controller played it: the
          // plugin decides what aftertouch does (vibrato, filter, …).
          vstSvc.channelPressure(plugin.id, 0, data1);
      }
    }
  }

  /// Forwards expression from a keyboard slot through its MIDI OUT cables
  /// (same graph path as on-screen keys). [skipOwnChannel] leaves out
  /// instruments on the source's channel, for a slot whose own soundfont
  /// already took the event there.
  void _routeExpressionThroughPatchMidiSource({
    required PluginInstance source,
    required int command,
    required int data1,
    required int data2,
    required AudioEngine engine,
    required AudioGraph audioGraph,
    required VstHostService vstSvc,
    required RackState rack,
    bool skipOwnChannel = false,
  }) {
    // MIDI FX, effects and loopers take the event in their own way; only
    // instruments play it on their channel.
    for (final target in rack.cabledInstruments(
      source,
      otherChannelsOnly: skipOwnChannel,
    )) {
      if (target is Vst3PluginInstance) {
        _routeExpressionToVst3Slots(
          command: command,
          data1: data1,
          data2: data2,
          vst3Slots: [target],
          vstSvc: vstSvc,
        );
      } else if (rack.takesNotesBySlot(target)) {
        // A Vocoder: pitch bend and controllers (vibrato) by slot.
        if (command == 0xE0) rack.slotPitchBend(target.id, data2 << 7 | data1);
        if (command == 0xB0) rack.slotControlChange(target.id, data1, data2);
      } else {
        final targetCh = (target.midiChannel - 1).clamp(0, 15);
        _dispatchExpressionToEngineChannel(
          command: command,
          data1: data1,
          data2: data2,
          targetCh: targetCh,
          engine: engine,
        );
      }
    }
  }

  /// Routes one external MIDI note through a MIDI-controller-only slot's
  /// MIDI OUT cables (scale snap + UI highlights + targets). The looper
  /// records the targets, which are the ones that sound.
  void _routeExternalMidiThroughPatchMidiSource({
    required PluginInstance source,
    required int note,
    required int velocity,
    required bool isNoteOn,
    required AudioEngine engine,
    required AudioGraph audioGraph,
    required VstHostService vstSvc,
    required RackState rack,
  }) {
    final srcCh = (source.midiChannel - 1).clamp(0, 15);
    final snapped = engine.snapNoteForChannel(srcCh, note);

    if (isNoteOn) {
      engine.noteOnUiOnly(channel: srcCh, key: note);
    } else {
      engine.noteOffUiOnly(channel: srcCh, key: note);
    }

    _playNoteDownMidiCables(
      source: source,
      note: snapped,
      velocity: velocity,
      isNoteOn: isNoteOn,
      engine: engine,
      audioGraph: audioGraph,
      vstSvc: vstSvc,
      rack: rack,
    );
  }

  /// Routes one external MIDI note through a keyboard slot that plays its own
  /// soundfont: the soundfont already plays it on the keyboard's channel, and
  /// every instrument cabled to its MIDI OUT on another channel plays it too
  /// (a guitar soundfont with Riff in Noises only, from a controller that
  /// sends on one channel only).
  void _routeExternalMidiFromSynthSlot({
    required PluginInstance source,
    required int note,
    required int velocity,
    required bool isNoteOn,
  }) {
    final srcCh = (source.midiChannel - 1).clamp(0, 15);
    _playNoteDownMidiCables(
      source: source,
      note: _engine.snapNoteForChannel(srcCh, note),
      velocity: velocity,
      isNoteOn: isNoteOn,
      engine: _engine,
      audioGraph: _audioGraph,
      vstSvc: _vstSvc,
      rack: _rackState,
      skipOwnChannel: true,
    );
  }

  /// Plays [note] on every instrument cabled to [source]'s MIDI OUT. MIDI FX,
  /// effects and loopers take the event in their own way and are skipped.
  /// With [skipOwnChannel], so are instruments on [source]'s own channel:
  /// they already receive what that channel plays, and would sound twice.
  void _playNoteDownMidiCables({
    required PluginInstance source,
    required int note,
    required int velocity,
    required bool isNoteOn,
    required AudioEngine engine,
    required AudioGraph audioGraph,
    required VstHostService vstSvc,
    required RackState rack,
    bool skipOwnChannel = false,
  }) {
    for (final target in rack.cabledInstruments(
      source,
      otherChannelsOnly: skipOwnChannel,
    )) {
      final targetCh = (target.midiChannel - 1).clamp(0, 15);
      if (isNoteOn) {
        if (rack.takesNotesBySlot(target)) {
          rack.slotNoteOn(target.id, note, velocity);
        } else {
          engine.playNote(channel: targetCh, key: note, velocity: velocity);
        }
      } else {
        if (rack.takesNotesBySlot(target)) {
          rack.slotNoteOff(target.id, note);
        } else {
          engine.stopNote(channel: targetCh, key: note);
        }
      }
    }
  }

  void _handleAutoScroll(int channel) {
    if (!_engine.autoScrollEnabled.value) return;
    if (!_scrollController.hasClients) return;

    final slotIndex = _rackState.plugins.indexWhere(
      (p) => p.midiChannel - 1 == channel,
    );
    if (slotIndex == -1) return;

    // Slots now have variable height; scroll to the registered key if possible.
    final key = _slotKeys[_rackState.plugins[slotIndex].id];
    if (key?.currentContext != null) {
      Scrollable.ensureVisible(
        key!.currentContext!,
        duration: const Duration(milliseconds: 80),
        curve: Curves.easeOutCubic,
        alignment: 0.1,
      );
    }
  }

  // ─── Project I/O ────────────────────────────────────────────────────────────

  Future<void> _openProject() async {
    final l10n = AppLocalizations.of(context)!;
    final rack = context.read<RackState>();
    final engine = context.read<AudioEngine>();
    final transport = context.read<TransportEngine>();
    final audioGraph = context.read<AudioGraph>();
    final looper = context.read<LooperEngine>();
    final service = context.read<ProjectService>();

    final messenger = ScaffoldMessenger.of(context);
    final String? name;
    try {
      name = await service.openProject(
        context,
        rack,
        engine,
        transport,
        audioGraph,
        looper,
      );
    } on NotAProjectException {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.rackProjectNotAProject)),
      );
      return;
    }
    if (name != null && mounted) {
      setState(() => _projectName = name);
      messenger.showSnackBar(SnackBar(content: Text(l10n.rackProjectOpened)));
    }
  }

  /// Saves the project over the file it came from, after a warning.
  Future<void> _saveProject() async {
    final l10n = AppLocalizations.of(context)!;
    final service = context.read<ProjectService>();
    final name = service.currentProjectName;
    if (name == null) return _saveProjectAs();
    final replace = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: Text(l10n.fileReplaceTitle(name)),
            content: Text(l10n.rackSaveProjectBody),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(l10n.cancelButton),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(l10n.fileReplaceButton),
              ),
            ],
          ),
    );
    if (replace != true || !mounted) return;
    final ok = await service.saveProjectInPlace(
      context.read<RackState>(),
      context.read<AudioEngine>(),
      context.read<TransportEngine>(),
      context.read<AudioGraph>(),
      context.read<LooperEngine>(),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok ? l10n.rackProjectSaved : l10n.rackProjectSaveFailed),
      ),
    );
  }

  Future<void> _saveProjectAs() async {
    final l10n = AppLocalizations.of(context)!;
    final rack = context.read<RackState>();
    final engine = context.read<AudioEngine>();
    final transport = context.read<TransportEngine>();
    final audioGraph = context.read<AudioGraph>();
    final looper = context.read<LooperEngine>();
    final service = context.read<ProjectService>();

    final path = await service.saveProjectAs(
      context,
      rack,
      engine,
      transport,
      audioGraph,
      looper,
    );
    if (path != null && mounted) {
      // path is empty string on web (download triggered, no file path).
      setState(() => _projectName = path.isEmpty ? null : path);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(l10n.rackProjectSaved)));
    }
  }

  Future<void> _newProject() async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder:
          (ctx) => AlertDialog(
            backgroundColor: Colors.grey[900],
            title: Text(
              l10n.rackNewProject,
              style: const TextStyle(color: Colors.white),
            ),
            content: Text(
              l10n.rackNewProjectConfirm,
              style: const TextStyle(color: Colors.white70),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(l10n.cancelButton),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(l10n.rackNewProjectButton),
              ),
            ],
          ),
    );
    if (confirmed == true && mounted) {
      // Reset ALL state so nothing leaks from the previous project.

      // Stop the transport first so drum generator / looper stop ticking.
      _transportEngine.stop();

      // Clear audio graph cables.
      final audioGraph = context.read<AudioGraph>();
      audioGraph.clear();

      // Clear CC mappings.
      _engine.ccMappingService?.clear();

      // Clear MIDI looper sessions.
      final looperEngine = context.read<LooperEngine>();
      for (final slotId in looperEngine.sessions.keys.toList()) {
        looperEngine.removeSession(slotId);
      }

      // Clear audio looper clips.
      final audioLooperEngine = context.read<AudioLooperEngine>();
      for (final slotId in audioLooperEngine.clips.keys.toList()) {
        audioLooperEngine.destroyClip(slotId);
      }

      // Clear drum generator sessions — iterate the rack to find drum slots
      // since DrumGeneratorEngine._sessions is private.
      final drumEngine = context.read<DrumGeneratorEngine>();
      final bassEngine = context.read<BassGeneratorEngine>();
      for (final p in _rackState.plugins) {
        if (p is DrumGeneratorPluginInstance) {
          drumEngine.removeSession(p.id);
        } else if (p is BassGeneratorPluginInstance) {
          bassEngine.removeSession(p.id);
        }
      }

      // A new project has no song form.
      context.read<SongStructure>().reset();

      // Reset rack plugins to defaults.
      _rackState.initDefaults();

      // Re-apply default soundfont to all channels so keyboards aren't silent.
      if (_engine.loadedSoundfonts.isNotEmpty) {
        final defaultSf = _engine.loadedSoundfonts.first;
        for (int ch = 0; ch < 16; ch++) {
          _engine.assignSoundfontToChannel(ch, defaultSf);
          _engine.assignPatchToChannel(ch, 0, bank: 0);
        }
      }

      // Rebuild native audio routing (clears stale master renders / inserts).
      // `keyboardSfIds` is required on Android so audio looper cable routing
      // survives the rebuild (see `RackState.buildKeyboardSfIds`).
      VstHostService.instance.syncAudioRouting(
        audioGraph,
        _rackState.plugins,
        keyboardSfIds: _rackState.buildKeyboardSfIds(),
      );

      context.read<ProjectService>().forgetLocation();
      setState(() => _projectName = null);
    }
  }

  // ─── Dialogs ────────────────────────────────────────────────────────────────

  void _showNewDeviceModal(MidiDevice device) {
    final l10n = AppLocalizations.of(context)!;
    showDialog(
      context: context,
      builder:
          (ctx) => AlertDialog(
            title: Text(l10n.midiNewDeviceDetected),
            content: Text(l10n.midiConnectNewDevicePrompt(device.name)),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(l10n.actionIgnore),
              ),
              ElevatedButton(
                onPressed: () {
                  context.read<MidiService>().connect(device);
                  Navigator.pop(ctx);
                },
                child: Text(l10n.actionConnect),
              ),
            ],
          ),
    );
  }

  void _showUserGuide() {
    showDialog(context: context, builder: (_) => const UserGuideModal());
  }

  // ─── Drag-end handling (cable drop) ─────────────────────────────────────────

  /// Called when the pointer is released during a cable drag.
  ///
  /// Iterates all registered jack keys — which are keyed by the string
  /// Whether the pointer that just went up made a tap: little movement, a
  /// short press, and no module or cable being dragged.
  bool _isTap(PointerUpEvent e) {
    final down = _tapDownPosition;
    final downTime = _tapDownTime;
    _tapDownPosition = null;
    _tapDownTime = null;
    if (down == null || downTime == null) return false;
    if (_reorder.isActive) return false;
    if (context.read<PatchDragController>().isDragging) return false;
    if ((e.position - down).distance > kTouchSlop) return false;
    return e.timeStamp - downTime < kLongPressTimeout;
  }

  /// The lifted front panel, under the finger, or nothing.
  Widget _buildFrontLift(RackLift? lift, bool isMobileLandscape) {
    if (lift == null) return const SizedBox.shrink();
    final plugin =
        _rackState.plugins.where((p) => p.id == lift.slotId).firstOrNull;
    if (plugin == null) return const SizedBox.shrink();
    return Stack(
      clipBehavior: Clip.none,
      children: [
        ListenableBuilder(
          listenable: _reorder,
          builder:
              (context, child) => Positioned(
                left: 0,
                right: 0,
                top: _reorder.pointerLocal.dy - lift.grab,
                child: child!,
              ),
          child: RackLiftedPanel(
            child: RackSlotWidget(
              key: _slotKeys.putIfAbsent(plugin.id, () => GlobalKey()),
              plugin: plugin,
              // Same height rule as the rack list.
              pianoHeight: isMobileLandscape ? 90.0 : 140.0,
            ),
          ),
        ),
      ],
    );
  }

  // ─── Module reorder ─────────────────────────────────────────────────────────

  /// In the folded look, saves the rack's scroll position when a module is
  /// grabbed, and brings the moved module into view once the full rack is
  /// back.
  void _onReorderChanged() {
    if (_reorder.isActive) {
      // At full size the rack stays mounted and the module lands under the
      // finger: nothing to restore, but the front panel is lifted (the patch
      // view lifts its own back panel, see PatchPanelList).
      if (!_reorder.collapses) {
        if (!_isPatchView.value) {
          final id = _reorder.draggedId!;
          _frontLift.value = RackLift.measure(_reorder, id, _slotKeys[id]);
        }
        return;
      }
      _reorderedId = _reorder.draggedId;
      if (_scrollController.hasClients) {
        _offsetBeforeReorder = _scrollController.offset;
      }
      return;
    }
    _frontLift.value = null;
    final movedId = _reorderedId;
    _reorderedId = null;
    if (movedId == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      final position = _scrollController.position;
      _scrollController.jumpTo(
        _offsetBeforeReorder.clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        ),
      );
      _revealSlot(movedId, attemptsLeft: 12);
    });
  }

  /// Scrolls until the module [slotId] is on screen.
  ///
  /// The rack builds only the modules near the viewport and their heights
  /// vary, so the moved module's offset cannot be computed. Instead this
  /// jumps most of a screen towards it, one frame at a time, until it is
  /// built, then eases it into view.
  void _revealSlot(String slotId, {required int attemptsLeft}) {
    if (!mounted || !_scrollController.hasClients) return;
    final slotContext = _slotKeys[slotId]?.currentContext;
    if (slotContext != null) {
      Scrollable.ensureVisible(
        slotContext,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        alignmentPolicy: ScrollPositionAlignmentPolicy.explicit,
        alignment: 0.1,
      );
      return;
    }
    if (attemptsLeft == 0) return;
    final target = _rackState.plugins.indexWhere((p) => p.id == slotId);
    if (target < 0) return;
    final down = target > _lastBuiltSlotIndex();
    final position = _scrollController.position;
    final step = position.viewportDimension * 0.8;
    _scrollController.jumpTo(
      (position.pixels + (down ? step : -step)).clamp(
        position.minScrollExtent,
        position.maxScrollExtent,
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _revealSlot(slotId, attemptsLeft: attemptsLeft - 1),
    );
  }

  /// Index of the last module the lazy rack currently has built, or -1.
  int _lastBuiltSlotIndex() {
    final plugins = _rackState.plugins;
    for (var i = plugins.length - 1; i >= 0; i--) {
      if (_slotKeys[plugins[i].id]?.currentContext != null) return i;
    }
    return -1;
  }

  // ─── Auto-scroll during cable drag ─────────────────────────────────────────

  /// Detects whether the pointer is inside the edge-scroll threshold and starts
  /// or stops [_autoScrollTimer] accordingly.
  ///
  /// Called on every pointer-move event while in patch view. The threshold zone
  /// is 80 dp from the top and bottom edges of the patch area. Inside that zone
  /// the rack list scrolls automatically so the user can reach a jack that lives
  /// off-screen without lifting their finger.
  void _handleDragAutoScroll(Offset globalPos) {
    final dragCtrl = context.read<PatchDragController>();
    if (!dragCtrl.isDragging) {
      _stopAutoScroll();
      return;
    }
    _lastDragPointer = globalPos;

    final renderBox =
        _patchAreaKey.currentContext?.findRenderObject() as RenderBox?;
    if (renderBox == null) {
      _stopAutoScroll();
      return;
    }

    final localY = renderBox.globalToLocal(globalPos).dy;
    final height = renderBox.size.height;
    const threshold = 80.0;

    if (localY < threshold) {
      _startAutoScroll(scrollDown: false);
    } else if (localY > height - threshold) {
      _startAutoScroll(scrollDown: true);
    } else {
      _stopAutoScroll();
    }
  }

  /// Starts (or restarts) the auto-scroll timer.
  ///
  /// Each tick advances the list by 5 dp and pokes [PatchDragController] so
  /// both [DragCableOverlay] and [PatchCableOverlay] repaint with updated jack
  /// positions. The [PatchCableOverlay] also listens to [_scrollController]
  /// directly for its static cables — see [patch_cable_overlay.dart].
  void _startAutoScroll({required bool scrollDown}) {
    _autoScrollTimer?.cancel();
    _autoScrollTimer = Timer.periodic(const Duration(milliseconds: 16), (_) {
      if (!_scrollController.hasClients) return;
      final pos = _scrollController.position;
      final newOffset = (pos.pixels + (scrollDown ? 5.0 : -5.0)).clamp(
        pos.minScrollExtent,
        pos.maxScrollExtent,
      );
      _scrollController.jumpTo(newOffset);

      // Poke the drag controller so DragCableOverlay repaints.
      // The scroll controller change already triggers PatchCableOverlay
      // through the repaint listenable wired in PatchCableOverlay.
      if (_lastDragPointer != null) {
        context.read<PatchDragController>().updatePosition(_lastDragPointer!);
      }
    });
  }

  /// Cancels the auto-scroll timer, stopping edge-triggered scrolling.
  void _stopAutoScroll() {
    _autoScrollTimer?.cancel();
    _autoScrollTimer = null;
  }

  // ─── Drag drop ──────────────────────────────────────────────────────────────

  /// Ends a cable drag at [globalPos]: looks through the jack keys
  /// (`"$slotId:${portId.name}"`) for a jack whose render box contains the
  /// drop and that takes the cable's free end, and plugs the cable there.
  /// A refused cable is explained in a SnackBar.
  void _handleDragEnd(Offset globalPos) {
    _stopAutoScroll();
    final dragCtrl = context.read<PatchDragController>();
    if (!dragCtrl.isDragging) return;

    final rack = context.read<RackState>();
    final graph = context.read<AudioGraph>();
    final l10n = AppLocalizations.of(context)!;

    for (final entry in _jackKeys.entries) {
      final box = entry.value.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.hasSize) continue;

      // Check if the pointer landed near this jack circle.
      // Inflate by 20 dp (≈ the jack diameter) for comfortable finger drops.
      final jackRect = box.localToGlobal(Offset.zero) & box.size;
      if (!jackRect.inflate(20).contains(globalPos)) continue;

      final jack = _decodeJackKey(entry.key);
      // An unknown or incompatible jack: keep looking — the drop may also
      // overlap a compatible neighbour in the Wrap layout.
      if (jack == null || !dragCtrl.accepts(jack.port)) continue;

      final ends = dragCtrl.endsWith(jack.slotId, jack.port);
      final refusal = connectPatchCable(
        graph,
        rack,
        fromSlotId: ends.fromSlotId,
        fromPort: ends.fromPort,
        toSlotId: ends.toSlotId,
        toPort: ends.toPort,
      );
      if (refusal != null) _showPatchRefusal(l10n, rack, refusal);
      break;
    }

    dragCtrl.endDrag();
  }

  /// Splits a jack key `"$slotId:${portId.name}"` into its slot and port,
  /// or null when the port name is unknown.
  ({String slotId, AudioPortId port})? _decodeJackKey(String key) {
    final colonIdx = key.lastIndexOf(':');
    if (colonIdx == -1) return null;
    final port =
        AudioPortId.values
            .where((p) => p.name == key.substring(colonIdx + 1))
            .firstOrNull;
    if (port == null) return null;
    return (slotId: key.substring(0, colonIdx), port: port);
  }

  /// Tells the user why a cable was not plugged in.
  void _showPatchRefusal(
    AppLocalizations l10n,
    RackState rack,
    PatchRefusal refusal,
  ) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(patchRefusalText(l10n, rack, refusal)),
        duration: Duration(
          seconds: refusal is PatchSharedEffectRefusal ||
                  refusal is PatchEffectFanInRefusal
              ? 5
              : 3,
        ),
      ),
    );
  }

  // ─── Build ───────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    debugPrint('RackScreen: build START');
    final l10n = AppLocalizations.of(context)!;
    final dense = GFCompact.of(context);
    // Ctrl+Z / Ctrl+Shift+Z (and Ctrl+Y) undo and redo the project's
    // changes on a computer with a keyboard.
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyZ, control: true): () =>
            undoProject(context),
        const SingleActivator(LogicalKeyboardKey.keyZ, meta: true): () =>
            undoProject(context),
        const SingleActivator(LogicalKeyboardKey.keyZ,
            control: true, shift: true): () => redoProject(context),
        const SingleActivator(LogicalKeyboardKey.keyZ,
            meta: true, shift: true): () => redoProject(context),
        const SingleActivator(LogicalKeyboardKey.keyY, control: true): () =>
            redoProject(context),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
      appBar: AppBar(
        // Compact display mode: a 44 px bar with tighter icon buttons.
        toolbarHeight: dense ? 44 : null,
        actionsIconTheme: dense ? const IconThemeData(size: 20) : null,
        // The arrow lives inside the title rather than in `leading`: an empty
        // leading still reserves its width, which indented the title and cut
        // it to "Ra…" in the front view. A shrunken SizedBox costs nothing.
        titleSpacing: 0,
        title: Row(
          children: [
            ValueListenableBuilder<bool>(
              valueListenable: _isPatchView,
              builder:
                  (ctx, isPatch, _) =>
                      isPatch
                          // Leaving the back panel required finding the same small
                          // icon again, over on the right. This puts the way out
                          // where every other screen keeps it.
                          ? IconButton(
                            icon: const Icon(Icons.arrow_back),
                            tooltip: l10n.patchViewBackTooltip,
                            onPressed: () {
                              _logRackStateOnViewSwitch(toBackView: false);
                              _isPatchView.value = false;
                            },
                          )
                          : const SizedBox(width: 16),
            ),
            Expanded(
              child: Text(
                _projectName ?? l10n.rackTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
        elevation: 2,
        actions: [
          // Only visible when the output has gone slow, which is where this
          // failure is actually met: playing, not in a settings page.
          const AudioLatencyIndicator(),
          // Undo the last change of the project (the web build keeps no
          // history: it has no autosave).
          if (!kIsWeb)
            Consumer<ProjectHistory>(
              builder: (ctx, history, _) => IconButton(
                icon: const Icon(Icons.undo),
                tooltip: l10n.historyUndo,
                onPressed: history.canUndo ? () => undoProject(ctx) : null,
              ),
            ),
          // Patch view toggle — shown always, activates back-panel cable UI.
          ValueListenableBuilder<bool>(
            valueListenable: _isPatchView,
            builder:
                (ctx, isPatch, _) => IconButton(
                  icon: Icon(
                    isPatch ? Icons.view_agenda_outlined : Icons.cable_outlined,
                  ),
                  tooltip: l10n.patchViewToggleTooltip,
                  onPressed: () {
                    _logRackStateOnViewSwitch(toBackView: !isPatch);
                    _isPatchView.value = !isPatch;
                  },
                ),
          ),
          // Rehearsals, straight from the bar when it has room for one more
          // icon: on a phone in portrait the bar is already full, and the
          // project menu below carries the same entry.
          if (MediaQuery.sizeOf(context).width >= 600 &&
              RehearsalsLayer.isAvailable(context))
            IconButton(
              icon: const Icon(Icons.groups_outlined),
              tooltip: l10n.rehearsalsTabLabel,
              onPressed: () => RehearsalsLayer.open(context),
            ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.folder_open),
            tooltip: l10n.rackMenuProject,
            onSelected: (value) async {
              switch (value) {
                case 'open':
                  await _openProject();
                case 'save':
                  await _saveProject();
                case 'saveAs':
                  await _saveProjectAs();
                case 'new':
                  await _newProject();
                case 'redo':
                  if (mounted) await redoProject(context);
                case 'history':
                  if (mounted) await showProjectHistoryDialog(context);
                case 'rehearse':
                  if (mounted) RehearsalsLayer.open(context);
              }
            },
            itemBuilder:
                (_) => [
                  PopupMenuItem(
                    value: 'open',
                    child: ListTile(
                      leading: const Icon(Icons.folder_open),
                      title: Text(l10n.rackOpenProject),
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                    ),
                  ),
                  // Only once the project has a file to go back to.
                  if (_projectName != null)
                    PopupMenuItem(
                      value: 'save',
                      child: ListTile(
                        leading: const Icon(Icons.save),
                        title: Text(l10n.rackSaveProject),
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                      ),
                    ),
                  PopupMenuItem(
                    value: 'saveAs',
                    child: ListTile(
                      leading: const Icon(Icons.save_alt),
                      title: Text(l10n.rackSaveProjectAs),
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                    ),
                  ),
                  PopupMenuItem(
                    value: 'new',
                    child: ListTile(
                      leading: const Icon(Icons.add_box_outlined),
                      title: Text(l10n.rackNewProject),
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                    ),
                  ),
                  if (!kIsWeb) ...[
                    const PopupMenuDivider(),
                    PopupMenuItem(
                      value: 'redo',
                      enabled: context.read<ProjectHistory>().canRedo,
                      child: ListTile(
                        leading: const Icon(Icons.redo),
                        title: Text(l10n.historyRedo),
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                      ),
                    ),
                    PopupMenuItem(
                      value: 'history',
                      child: ListTile(
                        leading: const Icon(Icons.history),
                        title: Text(l10n.historyTitle),
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                      ),
                    ),
                  ],
                  // Rehearsals are a view over the rack rather than a tab, so
                  // the band's tunes are one menu away instead of a bar that
                  // took height from every screen. Hidden outside the shell
                  // (a widget test pumping the rack alone).
                  if (RehearsalsLayer.isAvailable(context)) ...[
                    const PopupMenuDivider(),
                    PopupMenuItem(
                      value: 'rehearse',
                      child: ListTile(
                        leading: const Icon(Icons.groups_outlined),
                        title: Text(l10n.rehearsalsTabLabel),
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                      ),
                    ),
                  ],
                ],
          ),
          IconButton(
            icon: const Icon(Icons.settings_remote),
            tooltip: l10n.ccMappingPreferences,
            onPressed:
                () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const CcPreferencesScreen(),
                  ),
                ),
          ),
          IconButton(
            icon: const Icon(Icons.help_outline),
            tooltip: l10n.synthTooltipUserGuide,
            onPressed: _showUserGuide,
          ),
          IconButton(
            icon: const Icon(Icons.settings),
            tooltip: l10n.synthTooltipSettings,
            onPressed:
                () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const PreferencesScreen()),
                ),
          ),
        ],
      ),
      body: SafeArea(
        // Android 15+ runs the app edge-to-edge (targetSdk 36), so system bars and
        // display cutouts overlap the window. top is false because the AppBar
        // already covers the status-bar inset.
        top: false,
        child: OrientationBuilder(
          builder: (context, orientation) {
            return LayoutBuilder(
              builder: (context, constraints) {
                final isMobileLandscape =
                    orientation == Orientation.landscape &&
                    constraints.maxHeight < 480;
                return Padding(
                  padding: const EdgeInsets.all(2.0),
                  child: Column(
                    children: [
                      TransportBar(
                        supplementaryBarsVisible: _supplementaryBarsVisible,
                        topFolded: _topFolded,
                      ),
                      // Collapsible supplementary bars — toggled by the chevron
                      // icon in the TransportBar. AnimatedSize provides a smooth
                      // slide-in/out transition so the rack list doesn't jump.
                      // In compact display mode the transport's fold button
                      // hides every bar below it at once.
                      ValueListenableBuilder<bool>(
                        valueListenable: _topFolded,
                        builder: (ctx, folded, _) => (dense && folded)
                            ? const SizedBox.shrink()
                            : Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  ValueListenableBuilder<bool>(
                                    valueListenable: _supplementaryBarsVisible,
                                    builder: (ctx, visible, _) => AnimatedSize(
                                      duration:
                                          const Duration(milliseconds: 200),
                                      curve: Curves.easeInOut,
                                      child: visible
                                          ? const AudioSettingsBar()
                                          : const SizedBox.shrink(),
                                    ),
                                  ),
                                  // Compact Jam Mode strip — shown only when
                                  // at least one Jam Mode slot has been
                                  // pinned below the transport bar.
                                  const PinnedJamModeBar(),
                                ],
                              ),
                      ),
                      Expanded(
                        // ValueListenableBuilder so _RackList and the overlays
                        // rebuild when the patch view is toggled, without
                        // rebuilding the whole Scaffold.
                        child: ValueListenableBuilder<bool>(
                          // The project's MIDI Looper sits above the rack:
                          // its bar, and its drawer when open. In compact
                          // display the transport's fold button folds it
                          // away with the other bars.
                          valueListenable: _topFolded,
                          builder: (ctx, folded, rack) => LooperDock(
                            barHidden: dense && folded,
                            child: rack!,
                          ),
                          child: ValueListenableBuilder<bool>(
                          valueListenable: _isPatchView,
                          builder:
                              (ctx, isPatch, _) => Listener(
                                // Track pointer during cable drags.
                                onPointerMove: (e) {
                                  // A module drag outlives the handle that
                                  // started it, so the pointer is followed here.
                                  _reorder.move(e);
                                  if (isPatch) {
                                    ctx
                                        .read<PatchDragController>()
                                        .updatePosition(e.position);
                                    _handleDragAutoScroll(e.position);
                                  }
                                },
                                onPointerDown: (e) {
                                  _tapDownPosition = e.position;
                                  _tapDownTime = e.timeStamp;
                                },
                                onPointerUp: (e) {
                                  final wasTap = _isTap(e);
                                  _reorder.release(e);
                                  if (isPatch) _handleDragEnd(e.position);
                                  if (isPatch && wasTap) {
                                    _cableOverlayKey.currentState?.handleTap(
                                      e.position,
                                    );
                                  }
                                },
                                onPointerCancel: _reorder.cancel,
                                child: RackReorderScope(
                                  controller: _reorder,
                                  child: Stack(
                                    key: _patchAreaKey,
                                    children: [
                                      _RackList(
                                        scrollController: _scrollController,
                                        isMobileLandscape: isMobileLandscape,
                                        slotKeys: _slotKeys,
                                        jackKeys: _jackKeys,
                                        backSlotKeys: _backSlotKeys,
                                        cableLanes: _cableLanes,
                                        cableFocus: _cableFocus,
                                        reorder: _reorder,
                                        frontLift: _frontLift,
                                        isPatchView: isPatch,
                                        onFlipToFront: () {
                                          _logRackStateOnViewSwitch(
                                            toBackView: false,
                                          );
                                          _isPatchView.value = false;
                                        },
                                        onFlipToBack: () {
                                          _logRackStateOnViewSwitch(
                                            toBackView: true,
                                          );
                                          _isPatchView.value = true;
                                        },
                                      ),
                                      // Cable overlays — only active in patch view
                                      // so they never intercept front-panel touches
                                      // (virtual piano keys, scroll, etc.).
                                      if (isPatch) ...[
                                        Consumer2<AudioGraph, RackState>(
                                          builder:
                                              (
                                                ctx2,
                                                graph,
                                                rack,
                                                child,
                                              ) => ValueListenableBuilder<bool>(
                                                valueListenable:
                                                    _engine.patchCablesInLanes,
                                                builder:
                                                    (
                                                      ctx3,
                                                      inLanes,
                                                      _,
                                                    ) => PatchCableOverlay(
                                                      routeInLanes: inLanes,
                                                      key: _cableOverlayKey,
                                                      graph: graph,
                                                      rack: rack,
                                                      jackKeys: _jackKeys,
                                                      scrollController:
                                                          _scrollController,
                                                      moduleDrag: _reorder,
                                                      focusSlot: _cableFocus,
                                                      onLaneCount:
                                                          (n) =>
                                                              _cableLanes
                                                                  .value = n,
                                                    ),
                                              ),
                                        ),
                                        // Always in tree (not conditional on isDragging)
                                        // so its RenderBox is ready the moment a drag
                                        // begins. ListenableBuilder inside the widget
                                        // drives repaints without an outer Consumer.
                                        DragCableOverlay(
                                          controller:
                                              ctx.read<PatchDragController>(),
                                          jackKeys: _jackKeys,
                                        ),
                                      ],
                                      // A front panel lifted by a full-size
                                      // drag, following the finger. It carries
                                      // the module's own GlobalKey, so it is the
                                      // same panel, state and all, moved here
                                      // from the list for the length of the drag.
                                      if (!isPatch)
                                        Positioned.fill(
                                          child:
                                              ValueListenableBuilder<RackLift?>(
                                                valueListenable: _frontLift,
                                                builder:
                                                    (ctx2, lift, _) =>
                                                        _buildFrontLift(
                                                          lift,
                                                          isMobileLandscape,
                                                        ),
                                              ),
                                        ),
                                      // Full-size module drag: the landing zone
                                      // and the held module's name, over the rack
                                      // and its cables, in both views.
                                      Positioned.fill(
                                        child: ValueListenableBuilder<String?>(
                                          valueListenable: _reorder.held,
                                          builder: (ctx2, held, _) {
                                            if (held == null ||
                                                _reorder.collapses) {
                                              return const SizedBox.shrink();
                                            }
                                            return RackReorderInPlace(
                                              controller: _reorder,
                                              scrollController:
                                                  _scrollController,
                                              plugins: _rackState.plugins,
                                              slotKeys:
                                                  isPatch
                                                      ? _backSlotKeys
                                                      : _slotKeys,
                                              // The lifted panel itself
                                              // follows the finger.
                                              showFloatingRow: false,
                                              iconFor: rackSlotIconFor,
                                              onReorder:
                                                  _rackState.reorderPlugins,
                                            );
                                          },
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                        ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
      floatingActionButton: FloatingActionButton(
        // Named, because the shell keeps this screen and the rehearsals
        // one alive side by side: two buttons sharing the default hero tag
        // in one subtree is an error the moment a route animates.
        heroTag: 'rack-fab',
        onPressed: () => showAddPluginSheet(context),
        tooltip: AppLocalizations.of(context)!.rackAddPlugin,
        child: const Icon(Icons.add),
      ),
      ),
      ),
    );
  }
}

// ─── Reorderable rack list ────────────────────────────────────────────────────

/// The scrollable list of rack slots — renders either front-panel
/// [RackSlotWidget]s or back-panel [SlotBackPanelWidget]s depending on
/// [isPatchView].
class _RackList extends StatelessWidget {
  final ScrollController scrollController;
  final bool isMobileLandscape;
  final Map<String, GlobalKey> slotKeys;

  /// Jack GlobalKeys shared with [PatchCableOverlay] for cable position lookup.
  final Map<String, GlobalKey> jackKeys;

  /// Keys of the back panels, for moving modules in the patch view.
  final Map<String, GlobalKey> backSlotKeys;

  /// Lanes the patch cables need: the back panels leave that gutter free.
  final ValueListenable<int> cableLanes;

  /// The module whose cables are in focus in the patch view.
  final ValueNotifier<String?> cableFocus;

  /// The front panel lifted by a full-size drag; its list item becomes a
  /// spacer while it floats.
  final ValueListenable<RackLift?> frontLift;

  /// True when the patch (back-panel) view is active.
  final bool isPatchView;

  /// Called when the user taps [FRONT] on a back panel to flip back.
  final VoidCallback onFlipToFront;

  /// Turns the rack around to its back, from a module's front header.
  final VoidCallback onFlipToBack;

  /// The module drag in progress; while one is, the front view collapses
  /// into [RackReorderView].
  final RackReorderController reorder;

  const _RackList({
    required this.cableLanes,
    required this.cableFocus,
    required this.reorder,
    required this.frontLift,
    required this.backSlotKeys,
    required this.scrollController,
    required this.isMobileLandscape,
    required this.slotKeys,
    required this.jackKeys,
    required this.isPatchView,
    required this.onFlipToFront,
    required this.onFlipToBack,
  });

  @override
  Widget build(BuildContext context) {
    final engine = context.read<AudioEngine>();

    return Consumer<RackState>(
      builder: (context, rack, _) {
        return ListenableBuilder(
          listenable: engine.isGestureInProgress,
          builder: (context, _) {
            final interacting = engine.isGestureInProgress.value;

            if (rack.plugins.isEmpty) {
              return Center(
                child: Text(
                  AppLocalizations.of(context)!.rackAddPlugin,
                  style: const TextStyle(color: Colors.white38),
                ),
              );
            }

            // Piano height: fixed size that works well across screen sizes.
            // Landscape mobile gets a shorter piano to preserve vertical space.
            final pianoHeight = isMobileLandscape ? 90.0 : 140.0;

            // In patch view use a non-virtualizing scroll view.
            //
            // ListView.builder would remove off-screen items from the tree,
            // making their GlobalKeys detach — causing _jackCenter to return
            // null and cables between distant plugins to silently disappear.
            // SingleChildScrollView + Column keeps every SlotBackPanelWidget
            // mounted at all times, so all jack keys stay valid regardless of
            // scroll position.
            if (isPatchView) {
              return PatchPanelList(
                cableLanes: cableLanes,
                cableFocus: cableFocus,
                plugins: rack.plugins,
                scrollController: scrollController,
                reorder: reorder,
                backSlotKeys: backSlotKeys,
                jackKeys: jackKeys,
                onFlipToFront: onFlipToFront,
                foldAllWhileDragging:
                    () =>
                        context
                            .read<AudioEngine>()
                            .collapseRackWhileDragging
                            .value,
              );
            }

            // Front-panel view. While a module is held, either the rack
            // folds into one row per module, or the held module fades in
            // place under RackReorderInPlace's overlay (see rack_reorder.dart
            // for why ReorderableListView is not used).
            return ListenableBuilder(
              listenable: Listenable.merge([reorder.held, frontLift]),
              builder: (context, _) {
                if (reorder.held.value != null && reorder.collapses) {
                  return RackReorderView(
                    controller: reorder,
                    plugins: rack.plugins,
                    iconFor: rackSlotIconFor,
                    onReorder: rack.reorderPlugins,
                  );
                }
                final lift = frontLift.value;
                return ListView.builder(
                  controller: scrollController,
                  physics:
                      interacting
                          ? const NeverScrollableScrollPhysics()
                          : const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.only(bottom: 88),
                  itemCount: rack.plugins.length,
                  itemBuilder: (context, index) {
                    final plugin = rack.plugins[index];
                    // The lifted module floats above the rack (the screen's
                    // lift layer holds its panel); a spacer keeps its place.
                    if (lift != null && lift.slotId == plugin.id) {
                      return SizedBox(
                        key: ValueKey(plugin.id),
                        height: lift.height,
                      );
                    }
                    final slotKey = slotKeys.putIfAbsent(
                      plugin.id,
                      () => GlobalKey(),
                    );
                    return KeyedSubtree(
                      key: ValueKey(plugin.id),
                      child: RackSlotWidget(
                        key: slotKey,
                        plugin: plugin,
                        pianoHeight: pianoHeight,
                        onFlipToBack: onFlipToBack,
                      ),
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }
}
