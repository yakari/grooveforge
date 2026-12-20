import 'dart:io';
import '../services/audio_graph.dart';
import '../services/generator_routing.dart';
import '../services/file_picker_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../models/bass_generator_plugin_instance.dart';
import '../models/drum_generator_plugin_instance.dart';
import '../models/gfpa_plugin_instance.dart';
import '../models/grooveforge_keyboard_plugin.dart';
import '../models/audio_looper_plugin_instance.dart';
import '../models/live_input_source_plugin_instance.dart';
import '../models/looper_plugin_instance.dart';
import '../services/audio_looper_engine.dart';
import '../services/custom_plugin_library.dart';
import '../services/bass_generator_engine.dart';
import '../services/drum_generator_engine.dart';
import '../services/looper_engine.dart';
import '../services/rack_state.dart';
import '../services/vst_host_service.dart'; // re-exports Vst3PluginType

/// Bottom sheet that lets the user choose which plugin type to add to the rack.
///
/// Always available:
///   • GrooveForge Keyboard (built-in FluidSynth keyboard)
///
/// Desktop only (Linux / macOS / Windows):
///   • Browse VST3 Plugin… — folder picker or pick from installed list
void showAddPluginSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => const _AddPluginSheetContent(),
  );
}

class _AddPluginSheetContent extends StatefulWidget {
  const _AddPluginSheetContent();

  @override
  State<_AddPluginSheetContent> createState() => _AddPluginSheetContentState();
}

class _AddPluginSheetContentState extends State<_AddPluginSheetContent> {
  bool _loading = false;

  bool get _isDesktop =>
      !kIsWeb && (Platform.isLinux || Platform.isMacOS || Platform.isWindows);

  // ─── Internal loader ──────────────────────────────────────────────────────

  /// Resolves the `.vst3` bundle directory from any path the user might give:
  /// - If [rawPath] already ends with `.vst3` and is a directory → use as-is.
  /// - If [rawPath] is inside a `.vst3` bundle → walk up until we find it.
  /// Returns null if no `.vst3` ancestor is found.
  String? _resolveBundlePath(String rawPath) {
    // Direct bundle dir
    if (rawPath.endsWith('.vst3') &&
        FileSystemEntity.isDirectorySync(rawPath)) {
      return rawPath;
    }
    // Walk up from any file inside the bundle
    var dir = File(rawPath).parent;
    while (dir.path != dir.parent.path) {
      if (dir.path.endsWith('.vst3')) return dir.path;
      dir = dir.parent;
    }
    return null;
  }

  /// Loads and adds a VST3 plugin of the given [pluginType].
  // ── Descriptor plugin helpers ────────────────────────────────────────────

  /// Add a descriptor-backed plugin (identified by [pluginId]) to the rack.
  ///
  /// The plugin must already be registered in [GFPluginRegistry] (all bundled
  /// `.gfpd` plugins are loaded at app startup in `main.dart`). Descriptor
  /// plugins are audio effects — they use `midiChannel: 0` and need no MIDI
  /// channel allocation.
  void _addDescriptorPlugin(
    BuildContext context,
    RackState rack,
    String pluginId,
  ) {
    final registered = GFPluginRegistry.instance.findById(pluginId);
    if (registered == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context)!.rackAddPluginNotFound(pluginId),
          ),
        ),
      );
      return;
    }
    Navigator.pop(context);
    rack.addPlugin(
      GFpaPluginInstance(
        id: rack.generateSlotId(),
        pluginId: pluginId,
        midiChannel: 0, // effects do not use MIDI channels
      ),
    );
  }

  /// Lets the user pick a `.gfpd` file and adds the plugin to the rack.
  ///
  /// The plugin is installed in [CustomPluginLibrary], so it stays in this
  /// menu after a restart. Picking a new version of a plugin already
  /// installed replaces it, and the slots already in the rack switch to the
  /// new version instead of a second slot being added.
  Future<void> _loadGfpdFromFile(BuildContext context, RackState rack) async {
    final l10n = AppLocalizations.of(context)!;
    final path = await FilePickerService.pickFile(
      context: context,
      allowedExtensions: ['gfpd'],
    );
    if (path == null) return;

    String source;
    try {
      source = await File(path).readAsString();
    } catch (e) {
      debugPrint('AddPluginSheet: cannot read $path: $e');
      if (context.mounted) _showMessage(context, l10n.rackAddGfpdReadError);
      return;
    }

    final result = await CustomPluginLibrary.instance.install(source);
    if (!context.mounted) return;
    final plugin = result.plugin;
    switch (result.status) {
      case GfpdInstallStatus.invalid:
        _showMessage(context, l10n.rackAddGfpdInvalid);
        return;
      case GfpdInstallStatus.reservedId:
        _showMessage(context, l10n.rackAddGfpdReserved);
        return;
      case GfpdInstallStatus.installed:
        break;
    }
    if (plugin == null) return;

    final inRack = rack.plugins
        .whereType<GFpaPluginInstance>()
        .any((p) => p.pluginId == plugin.pluginId);
    Navigator.pop(context);
    if (inRack) {
      // A new version of a plugin already in use: update those slots.
      rack.reloadDescriptorSlots(plugin.pluginId);
      _showMessage(context, l10n.rackAddGfpdUpdated(plugin.name));
      return;
    }
    rack.addPlugin(
      GFpaPluginInstance(
        id: rack.generateSlotId(),
        pluginId: plugin.pluginId,
        midiChannel: 0,
      ),
    );
  }

  /// Removes a user plugin from this menu. Slots already in the rack keep it.
  Future<void> _removeCustomPlugin(String pluginId) async {
    await CustomPluginLibrary.instance.remove(pluginId);
    if (mounted) setState(() {});
  }

  void _showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  ///
  /// Instrument plugins are assigned the next free MIDI channel.
  /// Effect plugins use midiChannel == 0 (no MIDI routing).
  Future<void> _loadAndAdd(
    BuildContext context,
    String bundlePath, {
    Vst3PluginType pluginType = Vst3PluginType.instrument,
  }) async {
    final rack = context.read<RackState>();
    final vstSvc = context.read<VstHostService>();
    final l10n = AppLocalizations.of(context)!;

    // Only instrument plugins need a MIDI channel.
    final int ch;
    if (pluginType == Vst3PluginType.instrument) {
      ch = rack.nextAvailableMidiChannel();
      if (ch == -1) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.rackAddNoFreeMidiChannel)),
        );
        return;
      }
    } else {
      ch = 0; // Effects process audio, no MIDI channel needed.
    }

    setState(() => _loading = true);

    await vstSvc.initialize();
    final slotId = rack.generateSlotId();
    final instance = await vstSvc.loadPlugin(
      bundlePath,
      slotId,
      pluginType: pluginType,
    );

    setState(() => _loading = false);

    if (!context.mounted) return;

    if (instance != null) {
      rack.addPlugin(pluginType == Vst3PluginType.instrument
          ? instance.copyWith(midiChannel: ch)
          : instance);
      vstSvc.startAudio();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.vst3LoadFailed)),
      );
    }
  }

  // ─── Browse for .vst3 folder ──────────────────────────────────────────────

  /// Opens a directory picker for the given [pluginType] and loads the bundle.
  Future<void> _browseVst3Folder(
      BuildContext context, Vst3PluginType pluginType) async {
    final l10n = AppLocalizations.of(context)!;

    final dialogTitle = pluginType == Vst3PluginType.effect
        ? l10n.vst3BrowseEffectTitle
        : l10n.vst3BrowseInstrumentTitle;

    final selected = await FilePickerService.pickDirectory(
      context: context,
      dialogTitle: dialogTitle,
    );
    if (selected == null) return;

    final bundlePath = _resolveBundlePath(selected);
    if (bundlePath == null) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(l10n.vst3NotABundle)),
      );
      return;
    }

    if (!context.mounted) return;
    Navigator.pop(context);
    await _loadAndAdd(context, bundlePath, pluginType: pluginType);
  }

  // ─── Pick from installed plugins ──────────────────────────────────────────

  /// Shows the installed plugin picker for the given [pluginType].
  Future<void> _pickFromInstalled(
      BuildContext context, Vst3PluginType pluginType) async {
    final vstSvc = context.read<VstHostService>();
    await vstSvc.initialize();

    final found =
        await vstSvc.scanPluginPaths(VstHostService.defaultSearchPaths);

    if (!context.mounted) return;

    if (found.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content:
                Text(AppLocalizations.of(context)!.vst3ScanNoneFound)),
      );
      return;
    }

    final picked = await showDialog<String>(
      context: context,
      builder: (ctx) => _InstalledPluginsDialog(paths: found),
    );
    if (picked == null || !context.mounted) return;

    Navigator.pop(context);
    await _loadAndAdd(context, picked, pluginType: pluginType);
  }

  // ─── UI ───────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final rack = context.read<RackState>();

    return SafeArea(
      child: ConstrainedBox(
        // isScrollControlled lets the sheet grow to full screen height; cap it
        // at 80% so it never fully obscures the rack behind it.
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(context).size.height * 0.8,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
            // Handle bar
            Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Text(
              l10n.rackAddPlugin,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: Colors.white70,
              ),
            ),
            const SizedBox(height: 8),
            const Divider(height: 1),

            // ── Built-in keyboard
            _PluginTile(
              icon: Icons.piano,
              iconColor: Colors.deepPurpleAccent,
              title: l10n.rackAddGrooveForgeKeyboard,
              subtitle: l10n.rackAddGrooveForgeKeyboardSubtitle,
              onTap: () {
                Navigator.pop(context);
                final ch = rack.nextAvailableMidiChannel();
                if (ch == -1) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(l10n.rackAddNoFreeMidiChannel)),
                  );
                  return;
                }
                rack.addPlugin(
                  GrooveForgeKeyboardPlugin(
                    id: rack.generateSlotId(),
                    midiChannel: ch,
                  ),
                );
              },
            ),

            // ── Vocoder (GFPA instrument) — native DSP only: the web audio
            // bridge has no vocoder, so it is shown greyed out there.
            _PluginTile(
              nativeOnly: true,
              icon: Icons.mic,
              iconColor: Colors.cyanAccent,
              title: l10n.rackAddVocoder,
              subtitle: l10n.rackAddVocoderSubtitle,
              onTap: () {
                Navigator.pop(context);
                // No MIDI channel: it plays the keyboard cabled into it.
                rack.addVocoder();
              },
            ),

            // ── Riff (modelled electric guitar) — native engine only.
            _PluginTile(
              nativeOnly: true,
              icon: Icons.electric_bolt,
              iconColor: Colors.amberAccent,
              title: l10n.rackAddRiff,
              subtitle: l10n.rackAddRiffSubtitle,
              onTap: () {
                Navigator.pop(context);
                final ch = rack.nextAvailableMidiChannel();
                if (ch == -1) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(l10n.rackAddNoFreeMidiChannel)),
                  );
                  return;
                }
                rack.addPlugin(
                  GFpaPluginInstance(
                    id: rack.generateSlotId(),
                    pluginId: kRiffPluginId,
                    midiChannel: ch,
                  ),
                );
              },
            ),

            // ── Chip (one channel of a vintage sound chip) — native only.
            _PluginTile(
              nativeOnly: true,
              icon: Icons.videogame_asset,
              iconColor: const Color(0xFFFF6B5B),
              title: l10n.rackAddChip,
              subtitle: l10n.rackAddChipSubtitle,
              onTap: () {
                Navigator.pop(context);
                final ch = rack.nextAvailableMidiChannel();
                if (ch == -1) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(l10n.rackAddNoFreeMidiChannel)),
                  );
                  return;
                }
                rack.addPlugin(
                  GFpaPluginInstance(
                    id: rack.generateSlotId(),
                    pluginId: kChipPluginId,
                    midiChannel: ch,
                  ),
                );
              },
            ),

            // ── Jam Mode (GFPA MIDI FX)
            _PluginTile(
              icon: Icons.link,
              iconColor: Colors.amberAccent,
              title: l10n.rackAddJamMode,
              subtitle: l10n.rackAddJamModeSubtitle,
              onTap: () {
                // Enforce single-instance limit: only one Jam Mode allowed.
                final hasJamMode = rack.plugins
                    .whereType<GFpaPluginInstance>()
                    .any((p) => p.pluginId == 'com.grooveforge.jammode');
                if (hasJamMode) {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(l10n.addJamModeAlreadyExists)),
                  );
                  return;
                }
                Navigator.pop(context);
                rack.addPlugin(
                  GFpaPluginInstance(
                    id: rack.generateSlotId(),
                    pluginId: 'com.grooveforge.jammode',
                    midiChannel: 0,
                  ),
                );
              },
            ),

            // ── Stylophone (GFPA monophonic strip instrument)
            _PluginTile(
              icon: Icons.linear_scale,
              iconColor: Colors.blueGrey,
              title: l10n.rackAddStylophone,
              subtitle: l10n.rackAddStyloPhoneSubtitle,
              onTap: () {
                Navigator.pop(context);
                // One at a time: every copy would share the one native
                // synth, and fight the other over its settings.
                if (rack.hasPlugin('com.grooveforge.stylophone')) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(l10n.rackAddOnlyOne(l10n.rackAddStylophone)),
                    ),
                  );
                  return;
                }
                final ch = rack.nextAvailableMidiChannel();
                if (ch == -1) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(l10n.rackAddNoFreeMidiChannel)),
                  );
                  return;
                }
                rack.addPlugin(
                  GFpaPluginInstance(
                    id: rack.generateSlotId(),
                    pluginId: 'com.grooveforge.stylophone',
                    midiChannel: ch,
                  ),
                );
              },
            ),

            // ── Theremin (GFPA touch-controlled pitch & volume)
            _PluginTile(
              icon: Icons.sensors,
              iconColor: Colors.deepPurpleAccent,
              title: l10n.rackAddTheremin,
              subtitle: l10n.rackAddThereminSubtitle,
              onTap: () {
                Navigator.pop(context);
                // Only one, for good: it can play from the camera, and
                // two would fight over it.
                if (rack.hasPlugin('com.grooveforge.theremin')) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(l10n.rackAddOnlyOneTheremin)),
                  );
                  return;
                }
                final ch = rack.nextAvailableMidiChannel();
                if (ch == -1) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(l10n.rackAddNoFreeMidiChannel)),
                  );
                  return;
                }
                rack.addPlugin(
                  GFpaPluginInstance(
                    id: rack.generateSlotId(),
                    pluginId: 'com.grooveforge.theremin',
                    midiChannel: ch,
                  ),
                );
              },
            ),

            // ═══════════════════════════════════════════════════════════════
            // Drum Generator
            // ═══════════════════════════════════════════════════════════════

            // ── Drum Track Generator
            _PluginTile(
              icon: Icons.album,
              iconColor: Colors.orangeAccent,
              title: l10n.drumGeneratorAddTitle,
              subtitle: l10n.drumGeneratorAddSubtitle,
              onTap: () {
                Navigator.pop(context);
                // Prefer MIDI channel 10 for drums (GM convention).
                // Fall back to the next available channel if 10 is taken.
                final drumCh10InUse =
                    rack.plugins.any((p) => p.midiChannel == 10);
                final ch = drumCh10InUse
                    ? rack.nextAvailableMidiChannel()
                    : 10;
                final midiChannel = ch == -1 ? 10 : ch;

                final slotId = rack.generateSlotId();
                rack.addPlugin(
                  DrumGeneratorPluginInstance(
                    id: slotId,
                    midiChannel: midiChannel,
                    builtinPatternId: 'rock_basic',
                  ),
                );
                // Register the session so the engine is ready immediately.
                final drumEngine = context.read<DrumGeneratorEngine>();
                drumEngine.ensureSession(
                  slotId,
                  rack.plugins.whereType<DrumGeneratorPluginInstance>()
                      .firstWhere((p) => p.id == slotId),
                );
              },
            ),

            // ── Bass Generator
            _PluginTile(
              icon: Icons.queue_music,
              iconColor: const Color(0xFF4FC3F7),
              title: l10n.bassGeneratorAddTitle,
              subtitle: l10n.bassGeneratorAddSubtitle,
              onTap: () {
                Navigator.pop(context);
                // No sound of its own: it plays on the instrument its MIDI
                // OUT is cabled into. A Riff, if there is one, is the
                // natural bass.
                final riff = rack.loopableInstruments
                    .whereType<GFpaPluginInstance>()
                    .where((p) => p.pluginId == kRiffPluginId)
                    .firstOrNull;
                final bass = BassGeneratorPluginInstance(
                  id: rack.generateSlotId(),
                );
                rack.addPlugin(bass);
                context.read<BassGeneratorEngine>().ensureSession(bass.id, bass);
                // Its MIDI OUT goes into that Riff, as if cabled by hand.
                if (riff != null) {
                  setGeneratorTarget(context.read<AudioGraph>(), bass.id, riff.id);
                }
              },
            ),

            // ═══════════════════════════════════════════════════════════════
            // MIDI Looper
            // ═══════════════════════════════════════════════════════════════

            // ── MIDI Looper
            _PluginTile(
              icon: Icons.loop,
              iconColor: Colors.greenAccent,
              title: l10n.addLooper,
              subtitle: l10n.addLooperSubtitle,
              onTap: () {
                // Enforce single-instance limit: only one Looper allowed.
                final hasLooper =
                    rack.plugins.whereType<LooperPluginInstance>().isNotEmpty;
                if (hasLooper) {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(l10n.addLooperAlreadyExists)),
                  );
                  return;
                }
                Navigator.pop(context);
                final slotId = rack.generateSlotId();
                final looper = LooperPluginInstance(id: slotId);
                rack.addPlugin(looper);
                // Register a session in the engine as soon as the slot is added.
                context.read<LooperEngine>().ensureSession(slotId);
              },
            ),

            // ── Audio Looper (PCM) — native apps only (native recording engine).
            _PluginTile(
              nativeOnly: true,
              icon: Icons.radio_button_checked,
              iconColor: Colors.redAccent,
              title: l10n.rackAddAudioLooper,
              subtitle: l10n.rackAddAudioLooperSubtitle,
              onTap: () {
                Navigator.pop(context);
                final slotId = rack.generateSlotId();
                final plugin = AudioLooperPluginInstance(id: slotId);
                rack.addPlugin(plugin);
                context.read<AudioLooperEngine>().createClip(slotId);
              },
            ),

            // ═══════════════════════════════════════════════════════════════
            // Audio Sources — hardware inputs exposed as source slots
            // ═══════════════════════════════════════════════════════════════
            Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(
                  l10n.rackAddSourcesSectionLabel,
                  style: const TextStyle(
                    color: Colors.white54,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.0,
                  ),
                ),
              ),

            // ── Live Input Source (mic / line-in → any effect) — native apps only.
            _PluginTile(
              nativeOnly: true,
              icon: Icons.mic,
              iconColor: Colors.lightBlueAccent,
              title: l10n.rackAddLiveInputSource,
              subtitle: l10n.rackAddLiveInputSourceSubtitle,
              onTap: () {
                Navigator.pop(context);
                final slotId = rack.generateSlotId();
                rack.addPlugin(LiveInputSourcePluginInstance(id: slotId));
              },
            ),

            // ═══════════════════════════════════════════════════════════════
            // Built-in GFPA audio effects — native apps only. Their DSP is C++
            // and web routing is a stub, so on the web they are shown greyed
            // out rather than added as silent modules. MIDI FX work everywhere.
            // ═══════════════════════════════════════════════════════════════
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text(
                l10n.rackAddEffectsSectionLabel,
                style: TextStyle(
                  color: Colors.white54,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.0,
                ),
              ),
            ),

            _PluginTile(
              nativeOnly: true,
              icon: Icons.blur_on,
              iconColor: Colors.lightBlueAccent,
              title: l10n.rackAddReverb,
              subtitle: l10n.rackAddReverbSubtitle,
              onTap: () => _addDescriptorPlugin(
                context, rack, 'com.grooveforge.reverb',
              ),
            ),
            _PluginTile(
              nativeOnly: true,
              icon: Icons.repeat,
              iconColor: Colors.tealAccent,
              title: l10n.rackAddDelay,
              subtitle: l10n.rackAddDelaySubtitle,
              onTap: () => _addDescriptorPlugin(
                context, rack, 'com.grooveforge.delay',
              ),
            ),
            _PluginTile(
              nativeOnly: true,
              icon: Icons.graphic_eq,
              iconColor: Colors.orangeAccent,
              title: l10n.rackAddWah,
              subtitle: l10n.rackAddWahSubtitle,
              onTap: () => _addDescriptorPlugin(
                context, rack, 'com.grooveforge.wah',
              ),
            ),
            _PluginTile(
              nativeOnly: true,
              icon: Icons.equalizer,
              iconColor: Colors.greenAccent,
              title: l10n.rackAddEq,
              subtitle: l10n.rackAddEqSubtitle,
              onTap: () => _addDescriptorPlugin(
                context, rack, 'com.grooveforge.eq',
              ),
            ),
            _PluginTile(
              nativeOnly: true,
              icon: Icons.compress,
              iconColor: Colors.purpleAccent,
              title: l10n.rackAddCompressor,
              subtitle: l10n.rackAddCompressorSubtitle,
              onTap: () => _addDescriptorPlugin(
                context, rack, 'com.grooveforge.compressor',
              ),
            ),
            _PluginTile(
              nativeOnly: true,
              icon: Icons.waves,
              iconColor: Colors.cyanAccent,
              title: l10n.rackAddChorus,
              subtitle: l10n.rackAddChorusSubtitle,
              onTap: () => _addDescriptorPlugin(
                context, rack, 'com.grooveforge.chorus',
              ),
            ),
            _PluginTile(
              nativeOnly: true,
              icon: Icons.queue_music,
              iconColor: Colors.pinkAccent,
              title: l10n.rackAddAudioHarmonizer,
              subtitle: l10n.rackAddAudioHarmonizerSubtitle,
              onTap: () => _addDescriptorPlugin(
                // The MIDI Harmonizer owns `com.grooveforge.harmonizer`,
                // hence the "audio_" in this one's id.
                context, rack, 'com.grooveforge.audio_harmonizer',
              ),
            ),
            _PluginTile(
              nativeOnly: true,
              icon: Icons.record_voice_over,
              iconColor: Colors.limeAccent,
              title: l10n.rackAddAutotune,
              subtitle: l10n.rackAddAutotuneSubtitle,
              onTap: () => _addDescriptorPlugin(
                context, rack, 'com.grooveforge.autotune',
              ),
            ),
            _PluginTile(
              nativeOnly: true,
              icon: Icons.speaker,
              iconColor: Colors.deepOrangeAccent,
              title: l10n.rackAddAmp,
              subtitle: l10n.rackAddAmpSubtitle,
              onTap: () => _addDescriptorPlugin(
                context, rack, 'com.grooveforge.amp',
              ),
            ),

            // ═══════════════════════════════════════════════════════════════
            // Built-in MIDI FX (.gfpd descriptor plugins — all platforms)
            // ═══════════════════════════════════════════════════════════════
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text(
                l10n.rackAddMidiFxSectionLabel,
                style: const TextStyle(
                  color: Colors.white54,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.0,
                ),
              ),
            ),
            _PluginTile(
              icon: Icons.piano,
              iconColor: Colors.purpleAccent,
              title: l10n.rackAddChordExpand,
              subtitle: l10n.rackAddChordExpandSubtitle,
              onTap: () => _addDescriptorPlugin(
                context, rack, 'com.grooveforge.chord',
              ),
            ),
            // Adds notes rather than shifted copies of a sound: the
            // instrument plays them, so they keep its own timbre. The Audio
            // Harmonizer, in the effects above, is the one for a voice.
            _PluginTile(
              icon: Icons.music_note,
              iconColor: Colors.pinkAccent,
              title: l10n.rackAddHarmonizer,
              subtitle: l10n.rackAddHarmonizerSubtitle,
              onTap: () => _addDescriptorPlugin(
                context, rack, 'com.grooveforge.harmonizer',
              ),
            ),
            _PluginTile(
              icon: Icons.auto_awesome,
              iconColor: Colors.tealAccent,
              title: l10n.rackAddArpeggiator,
              subtitle: l10n.rackAddArpeggiatorSubtitle,
              onTap: () => _addDescriptorPlugin(
                context, rack, 'com.grooveforge.arpeggiator',
              ),
            ),
            _PluginTile(
              icon: Icons.swap_vert,
              iconColor: Colors.orangeAccent,
              title: l10n.rackAddTransposer,
              subtitle: l10n.rackAddTransposerSubtitle,
              onTap: () => _addDescriptorPlugin(
                context, rack, 'com.grooveforge.transposer',
              ),
            ),
            _PluginTile(
              icon: Icons.tune,
              iconColor: Colors.yellowAccent,
              title: l10n.rackAddVelocityCurve,
              subtitle: l10n.rackAddVelocityCurveSubtitle,
              onTap: () => _addDescriptorPlugin(
                context, rack, 'com.grooveforge.velocity_curve',
              ),
            ),
            _PluginTile(
              icon: Icons.filter_alt,
              iconColor: Colors.cyanAccent,
              title: l10n.rackAddGate,
              subtitle: l10n.rackAddGateSubtitle,
              onTap: () => _addDescriptorPlugin(
                context, rack, 'com.grooveforge.gate',
              ),
            ),
            _PluginTile(
              icon: Icons.graphic_eq,
              iconColor: Colors.deepPurpleAccent,
              title: l10n.rackAddMicrotone,
              subtitle: l10n.rackAddMicrotoneSubtitle,
              onTap: () => _addDescriptorPlugin(
                context, rack, 'com.grooveforge.microtone',
              ),
            ),

            // ── Xen (scale lock + microtonal retuning)
            // Not a descriptor plugin: its scale grid and held-note gesture
            // are beyond what a .gfpd can describe, so it is added the same
            // way as Jam Mode — as a bare GFPA slot whose live plugin
            // RackState creates and owns.
            _PluginTile(
              icon: Icons.travel_explore,
              iconColor: Colors.tealAccent,
              title: l10n.rackAddXen,
              subtitle: l10n.rackAddXenSubtitle,
              onTap: () {
                Navigator.pop(context);
                rack.addPlugin(
                  GFpaPluginInstance(
                    id: rack.generateSlotId(),
                    pluginId: 'com.grooveforge.xen',
                    midiChannel: 0,
                  ),
                );
              },
            ),

            // ── The user's own .gfpd plugins, kept between launches
            for (final custom in CustomPluginLibrary.instance.plugins)
              _PluginTile(
                icon: Icons.extension,
                iconColor: Colors.white70,
                title: custom.name,
                subtitle: l10n.rackAddCustomPluginSubtitle,
                onTap: () => _addDescriptorPlugin(context, rack, custom.pluginId),
                trailing: IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  tooltip: l10n.rackAddCustomPluginRemove,
                  onPressed: () => _removeCustomPlugin(custom.pluginId),
                ),
              ),

            // ── Load a custom .gfpd plugin from storage
            _PluginTile(
              icon: Icons.file_open,
              iconColor: Colors.white54,
              title: l10n.rackAddLoadGfpd,
              subtitle: l10n.rackAddLoadGfpdSubtitle,
              onTap: () => _loadGfpdFromFile(context, rack),
            ),

            // ── VST3 (desktop only) ─────────────────────────────────────
            // Instrument and effect are shown as separate tiles so the user
            // can declare intent upfront. The type is stored in the model
            // and drives the rack slot UI and back-panel jack layout.
            if (_isDesktop) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(
                  l10n.rackAddVstSectionLabel,
                  style: const TextStyle(
                    color: Colors.white54,
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
              if (_loading)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 12),
                      Text(l10n.rackAddVst3Loading),
                    ],
                  ),
                )
              else ...[
                // ── VST3 Instrument ──────────────────────────────────────
                _PluginTile(
                  icon: Icons.folder_open,
                  iconColor: Colors.tealAccent,
                  title: l10n.vst3BrowseInstrumentTitle,
                  subtitle: l10n.vst3BrowseInstrumentSubtitle,
                  onTap: () => _browseVst3Folder(
                      context, Vst3PluginType.instrument),
                ),
                _PluginTile(
                  icon: Icons.extension,
                  iconColor: Colors.amber,
                  title: l10n.vst3PickInstalledInstrumentTitle,
                  subtitle: l10n.vst3PickInstalledSubtitle,
                  onTap: () => _pickFromInstalled(
                      context, Vst3PluginType.instrument),
                ),
                // ── VST3 Effect ──────────────────────────────────────────
                _PluginTile(
                  icon: Icons.folder_open,
                  iconColor: const Color(0xFFBB86FC),
                  title: l10n.vst3BrowseEffectTitle,
                  subtitle: l10n.vst3BrowseEffectSubtitle,
                  onTap: () => _browseVst3Folder(
                      context, Vst3PluginType.effect),
                ),
                _PluginTile(
                  icon: Icons.auto_fix_high,
                  iconColor: Colors.deepPurpleAccent,
                  title: l10n.vst3PickInstalledEffectTitle,
                  subtitle: l10n.vst3PickInstalledSubtitle,
                  onTap: () => _pickFromInstalled(
                      context, Vst3PluginType.effect),
                ),
              ],
            ],

            const SizedBox(height: 8),
          ],
        ),
      ),
      ),
    );
  }
}

// ─── Installed plugins picker dialog ─────────────────────────────────────────

class _InstalledPluginsDialog extends StatelessWidget {
  final List<String> paths;

  const _InstalledPluginsDialog({required this.paths});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l10n.vst3PickInstalledTitle),
      contentPadding: const EdgeInsets.symmetric(vertical: 8),
      content: SizedBox(
        width: 400,
        child: ListView.builder(
          shrinkWrap: true,
          itemCount: paths.length,
          itemBuilder: (ctx, i) {
            final path = paths[i];
            final name = path.split('/').last.replaceAll('.vst3', '');
            final dir = path.substring(0, path.lastIndexOf('/'));
            return ListTile(
              leading: const Icon(Icons.extension, color: Colors.tealAccent),
              title: Text(name),
              subtitle: Text(
                dir,
                style: const TextStyle(fontSize: 11, color: Colors.white38),
                overflow: TextOverflow.ellipsis,
              ),
              onTap: () => Navigator.pop(context, path),
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, null),
          child: Text(l10n.cancelButton),
        ),
      ],
    );
  }
}

// ─── Shared tile widget ───────────────────────────────────────────────────────

/// One entry of the add-module sheet.
///
/// [nativeOnly] marks modules whose audio runs on native code the web build
/// does not have (effects, vocoder, audio looper, live input). On the web they
/// stay visible — so the demo shows what the apps can do — but are greyed out
/// with an "Apps only" badge and cannot be added; see [_UnavailablePluginTile].
class _PluginTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool nativeOnly;

  /// Shown at the end of the tile, e.g. a button to remove a user plugin.
  final Widget? trailing;

  const _PluginTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.nativeOnly = false,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    if (nativeOnly && kIsWeb) {
      return _UnavailablePluginTile(
        icon: icon,
        iconColor: iconColor,
        title: title,
        subtitle: subtitle,
      );
    }
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: iconColor.withValues(alpha: 0.15),
        child: Icon(icon, color: iconColor, size: 20),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(
        subtitle,
        style: const TextStyle(color: Colors.white54, fontSize: 12),
      ),
      trailing: trailing,
      onTap: onTap,
    );
  }
}

/// A module the web demo cannot run, shown greyed out instead of hidden.
///
/// Tapping it does not add anything; it reveals, under the description, why
/// the module is unavailable and where it is. The explanation is inline rather
/// than a tooltip alone because tooltips need a hover or a long press, which a
/// visitor tapping a greyed entry on a phone would never discover. Mouse users
/// also get it as a hover tooltip.
class _UnavailablePluginTile extends StatefulWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;

  const _UnavailablePluginTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
  });

  @override
  State<_UnavailablePluginTile> createState() => _UnavailablePluginTileState();
}

class _UnavailablePluginTileState extends State<_UnavailablePluginTile> {
  bool _explained = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Tooltip(
      message: l10n.rackAddNativeOnlyTooltip,
      child: ListTile(
        // Opacity on the icon and texts rather than a disabled ListTile: a
        // disabled tile ignores taps, and the tap is what explains the badge.
        leading: Opacity(
          opacity: 0.45,
          child: CircleAvatar(
            backgroundColor: widget.iconColor.withValues(alpha: 0.15),
            child: Icon(widget.icon, color: widget.iconColor, size: 20),
          ),
        ),
        title: Text(
          widget.title,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            color: Colors.white38,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.subtitle,
              style: const TextStyle(color: Colors.white30, fontSize: 12),
            ),
            if (_explained)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  l10n.rackAddNativeOnlyTooltip,
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ),
          ],
        ),
        trailing: const _AppsOnlyBadge(),
        onTap: () => setState(() => _explained = !_explained),
      ),
    );
  }
}

/// Small pill telling web visitors a module needs the native apps.
class _AppsOnlyBadge extends StatelessWidget {
  const _AppsOnlyBadge();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        border: Border.all(color: Colors.white38),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        l10n.rackAddNativeOnlyBadge,
        style: const TextStyle(color: Colors.white70, fontSize: 11),
      ),
    );
  }
}
