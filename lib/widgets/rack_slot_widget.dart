import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../constants/soundfont_sentinels.dart';
import '../models/audio_looper_plugin_instance.dart';
import '../models/drum_generator_plugin_instance.dart';
import '../models/live_input_source_plugin_instance.dart';
import '../models/gfpa_plugin_instance.dart';
import '../models/grooveforge_keyboard_plugin.dart';
import '../models/looper_plugin_instance.dart';
import '../models/plugin_instance.dart';
import '../models/vst3_plugin_instance.dart';
import '../models/audio_graph_connection.dart';
import '../models/audio_port_id.dart';
import '../services/audio_engine.dart';
import '../services/cc_mapping_service.dart';
import '../services/cc_param_registry.dart';
import 'rack/slot_cc_assign_dialog.dart';
import '../services/audio_graph.dart';
import '../services/looper_engine.dart';
import '../services/rack_state.dart';
import '../services/transport_engine.dart';
import '../services/vst_host_service.dart';
import '../models/keyboard_display_config.dart';
import '../widgets/keyboard_config_dialog.dart';
import '../widgets/virtual_piano.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';

import 'rack/drum_generator_slot_ui.dart';
import 'rack/gfpa_descriptor_slot_ui.dart';
import 'rack/gfpa_jam_mode_slot_ui.dart';
import 'rack/gfpa_label.dart';
import 'rack/rack_reorder.dart';
import 'rack/gfpa_xen_slot_ui.dart';
import 'rack/gfpa_stylophone_slot_ui.dart';
import 'rack/gfpa_theremin_slot_ui.dart';
import 'rack/gfpa_vocoder_slot_ui.dart';
import 'rack/grooveforge_keyboard_slot_ui.dart';
import 'rack/audio_looper_slot_ui.dart';
import 'rack/live_input_source_slot_ui.dart';
import 'rack/looper_slot_ui.dart';
import 'rack/vst3_effect_slot_ui.dart';
import 'rack/vst3_slot_ui.dart';

/// One slot in the GrooveForge rack.
///
/// Composed of:
///   - A header: drag handle, plugin name, MIDI channel badge, JAM chip,
///     active-note indicator, delete button.
///   - A plugin-specific body ([GrooveForgeKeyboardSlotUI] or [Vst3SlotUI]).
///   - A [VirtualPiano] (GF keyboard, MIDI-only keyboard, vocoder).
class RackSlotWidget extends StatelessWidget {
  final PluginInstance plugin;
  final double pianoHeight;

  const RackSlotWidget({
    super.key,
    required this.plugin,
    required this.pianoHeight,
  });

  @override
  Widget build(BuildContext context) {
    final engine = context.read<AudioEngine>();
    // midiChannel == 0 for MIDI FX / effect GFPA slots — use ch 0 as fallback.
    final channelIndex = (plugin.midiChannel - 1).clamp(0, 15);

    // ── Looper: glow when actively playing back to connected slots ──────────
    if (plugin is LooperPluginInstance) {
      return ListenableBuilder(
        listenable: context.read<LooperEngine>(),
        builder: (context, _) {
          final session =
              context.read<LooperEngine>().session(plugin.id);
          final isFlashing = session?.isPlayingActive ?? false;
          return _buildSlotContent(context, isFlashing, channelIndex);
        },
      );
    }

    // ── Drum Generator: dedicated drum channel, never shows note-glow.
    // Bypass the ValueListenableBuilder entirely — drum notes fire and release
    // at the 10 ms tick rate, which would trigger 100+ widget rebuilds/second
    // and cause rhythm instability and chord latency in the rest of the rack.
    if (plugin is DrumGeneratorPluginInstance) {
      return _buildSlotContent(context, false, channelIndex);
    }

    // ── Jam Mode: glow while keys are held on the master channel ─────────────
    // Both detect modes (chord and bass-note) share the same glow condition:
    // activeNotes is non-empty ↔ the master is currently sending input.
    // lastChord is intentionally NOT used: it persists after keys are released
    // (it stores the last recognised chord), which would keep the header lit
    // permanently after a single chord is played.
    // No glow when Jam Mode is disabled or no master slot is configured.
    //
    // Two-level listener: outer reacts to Jam Mode config changes (which master
    // slot is selected, enabled/disabled); inner reacts only to the specific
    // master channel's note activity. This avoids subscribing to all 16 channels
    // and prevents drum-channel note events from triggering Jam Mode rebuilds.
    if (plugin is GFpaPluginInstance &&
        (plugin as GFpaPluginInstance).pluginId == 'com.grooveforge.jammode') {
      return ListenableBuilder(
        listenable: engine.gfpaJamEntries,
        builder: (context, _) {
          final jamPlugin = plugin as GFpaPluginInstance;
          final enabled = jamPlugin.state['enabled'] != false;
          if (!enabled) return _buildSlotContent(context, false, channelIndex);

          // Find the master slot to know which channel to watch.
          final rack = context.read<RackState>();
          final masterSlot = rack.plugins
              .cast<PluginInstance?>()
              .firstWhere(
                (p) => p?.id == jamPlugin.masterSlotId,
                orElse: () => null,
              );
          if (masterSlot == null) {
            return _buildSlotContent(context, false, channelIndex);
          }

          final masterCh = (masterSlot.midiChannel - 1).clamp(0, 15);
          // Subscribe only to the master channel — not all 16 — so note
          // activity on drums or other unrelated channels never causes a rebuild.
          return ValueListenableBuilder<Set<int>>(
            key: ValueKey(masterCh), // re-create listener if master ch changes
            valueListenable: engine.channels[masterCh].activeNotes,
            builder: (context, activeNotes, _) =>
                _buildSlotContent(context, activeNotes.isNotEmpty, channelIndex),
          );
        },
      );
    }

    // ── Instrument slots: glow when notes are active on their channel ───────
    final channelState = engine.channels[channelIndex];
    return ValueListenableBuilder<Set<int>>(
      valueListenable: channelState.activeNotes,
      builder: (context, activeNotes, _) {
        final isFlashing = _shouldShowNoteGlow && activeNotes.isNotEmpty;
        return _buildSlotContent(context, isFlashing, channelIndex);
      },
    );
  }

  /// Builds the animated slot container with [isFlashing] glow state.
  ///
  /// Extracted so that Looper, Jam Mode, and instrument slots can each use a
  /// different reactive listener while sharing the same decoration logic.
  Widget _buildSlotContent(
    BuildContext context,
    bool isFlashing,
    int channelIndex,
  ) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 100),
      curve: Curves.easeInOut,
      margin: const EdgeInsets.only(bottom: 2),
      decoration: BoxDecoration(
        color: isFlashing
            ? Colors.blueAccent.withValues(alpha: 0.2)
            : Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isFlashing ? Colors.blueAccent : Colors.transparent,
          width: 2,
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _SlotHeader(plugin: plugin, isFlashing: isFlashing),
          _buildFoldableBody(context, channelIndex),
        ],
      ),
    );
  }

  /// The panel below the header, or nothing when the module is folded or
  /// being moved.
  ///
  /// Folding unmounts the panel, exactly as scrolling a module off screen
  /// does in the lazy rack list, so it is safe for every module type: the
  /// sound, the routing and the module's state live outside the widget.
  ///
  /// A module that is being moved folds too, whatever its saved fold and the
  /// "fold the rack while moving" preference: only its header travels under
  /// the finger, so a full panel left in place would just stand in the way
  /// of the drop zone. The handle sits in the header, which stays put, so
  /// the finger keeps its grip while the modules below move up.
  Widget _buildFoldableBody(BuildContext context, int channelIndex) {
    final folded =
        context.select<RackState, bool>((r) => r.isCollapsed(plugin.id));
    final reorder = RackReorderScope.maybeOf(context);
    if (reorder == null) return _foldable(context, channelIndex, folded);
    return ValueListenableBuilder<String?>(
      valueListenable: reorder.held,
      builder: (context, held, _) =>
          _foldable(context, channelIndex, folded || held == plugin.id),
    );
  }

  /// The panel, animated away when [collapsed].
  Widget _foldable(BuildContext context, int channelIndex, bool collapsed) {
    return AnimatedSize(
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeInOut,
      alignment: Alignment.topCenter,
      child: collapsed
          ? const SizedBox(width: double.infinity, height: 4)
          : Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildBody(context),
                // Piano is shown for built-in GK slots and GFPA instrument
                // slots (keyboard and vocoder). MIDI FX / VST3 / effect slots
                // get none.
                if (_showPiano)
                  SizedBox(
                    height: _effectivePianoHeight,
                    child: _RackSlotPiano(
                      channelIndex: channelIndex,
                      plugin: plugin,
                    ),
                  ),
              ],
            ),
    );
  }

  /// Returns the piano area height for this slot.
  ///
  /// If the plugin has a per-slot [KeyboardDisplayConfig] with an explicit
  /// [KeyHeightOption], that height takes precedence over [pianoHeight].
  /// Otherwise the default [pianoHeight] passed by the parent is used.
  double get _effectivePianoHeight {
    KeyboardDisplayConfig? cfg;
    if (plugin is GrooveForgeKeyboardPlugin) {
      cfg = (plugin as GrooveForgeKeyboardPlugin).keyboardConfig;
    } else if (plugin is GFpaPluginInstance) {
      cfg = (plugin as GFpaPluginInstance).keyboardConfig;
    }
    if (cfg == null) return pianoHeight;
    return cfg.keyHeightOption.pianoPixelHeight;
  }

  bool get _showPiano {
    if (plugin is GrooveForgeKeyboardPlugin) return true;
    if (plugin is GFpaPluginInstance) {
      final gfpa = plugin as GFpaPluginInstance;
      // Vocoder uses the shared rack piano. Stylophone and Theremin render
      // their own playing surface in the slot body — no piano needed.
      return gfpa.pluginId == 'com.grooveforge.vocoder';
    }
    return false;
  }

  /// Whether this slot should flash blue when notes are active on its channel.
  ///
  /// Jam Mode and Looper are MIDI FX / recorder slots — they share channel 0
  /// with any instrument on MIDI channel 1, so they must be excluded from the
  /// note-activity glow to avoid false highlights when an unconnected VP is
  /// played.  Only slots that directly produce or respond to notes should glow.
  bool get _shouldShowNoteGlow {
    if (plugin is AudioLooperPluginInstance) return false;
    if (plugin is LiveInputSourcePluginInstance) return false;
    if (plugin is DrumGeneratorPluginInstance) return false;
    if (plugin is LooperPluginInstance) return false;
    if (plugin is GFpaPluginInstance) {
      final gfpa = plugin as GFpaPluginInstance;
      // Instrument slots that produce notes should glow; MIDI FX slots should not.
      switch (gfpa.pluginId) {
        case 'com.grooveforge.vocoder':
        case 'com.grooveforge.stylophone':
        case 'com.grooveforge.theremin':
        case kRiffPluginId:
          return true;
        default:
          return false;
      }
    }
    // Effect and analyzer VST3 slots process audio, not MIDI — no note glow.
    if (plugin is Vst3PluginInstance) {
      final vst3 = plugin as Vst3PluginInstance;
      return vst3.pluginType == Vst3PluginType.instrument;
    }
    return true; // GFK (synth or MIDI-only) responds to notes and should glow.
  }

  Widget _buildBody(BuildContext context) {
    if (plugin is DrumGeneratorPluginInstance) {
      return DrumGeneratorSlotUI(
        plugin: plugin as DrumGeneratorPluginInstance,
      );
    }
    if (plugin is GrooveForgeKeyboardPlugin) {
      return GrooveForgeKeyboardSlotUI(
        plugin: plugin as GrooveForgeKeyboardPlugin,
      );
    }
    if (plugin is LooperPluginInstance) {
      return LooperSlotUI(plugin: plugin as LooperPluginInstance);
    }
    if (plugin is AudioLooperPluginInstance) {
      return AudioLooperSlotUI(plugin: plugin as AudioLooperPluginInstance);
    }
    if (plugin is LiveInputSourcePluginInstance) {
      return LiveInputSourceSlotUI(
        plugin: plugin as LiveInputSourcePluginInstance,
      );
    }
    if (plugin is Vst3PluginInstance) {
      final vst3 = plugin as Vst3PluginInstance;
      // Route effect and analyzer plugins to the dedicated effect slot UI.
      // Instrument plugins keep the standard Vst3SlotUI with MIDI routing.
      if (vst3.pluginType == Vst3PluginType.effect ||
          vst3.pluginType == Vst3PluginType.analyzer) {
        return Vst3EffectSlotUI(plugin: vst3);
      }
      return Vst3SlotUI(plugin: vst3);
    }
    if (plugin is GFpaPluginInstance) {
      final gfpa = plugin as GFpaPluginInstance;
      switch (gfpa.pluginId) {
        case 'com.grooveforge.vocoder':
          return GFpaVocoderSlotUI(plugin: gfpa);
        case 'com.grooveforge.jammode':
          return GFpaJamModeSlotUI(plugin: gfpa);
        case 'com.grooveforge.xen':
          return GFpaXenSlotUI(plugin: gfpa);
        case 'com.grooveforge.stylophone':
          return GFpaStyloPhoneSlotUI(plugin: gfpa);
        case 'com.grooveforge.theremin':
          return GFpaThereminSlotUI(plugin: gfpa);
        default:
          // Check if this pluginId is a descriptor-backed (.gfpd) plugin.
          final registeredPlugin =
              GFPluginRegistry.instance.findById(gfpa.pluginId);
          if (registeredPlugin is GFMidiDescriptorPlugin) {
            return GFpaMidiFxDescriptorSlotUI(
              instance: gfpa,
              descriptor: registeredPlugin.descriptor,
            );
          }
          if (registeredPlugin is GFDescriptorPlugin) {
            return GFpaDescriptorSlotUI(
              instance: gfpa,
              descriptor: registeredPlugin.descriptor,
            );
          }
          // Unknown plugin — show a non-crashing placeholder.
          return Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              AppLocalizations.of(context)!.rackPluginNotInstalled(gfpa.pluginId),
              style: const TextStyle(color: Colors.orange, fontSize: 12),
            ),
          );
      }
    }
    return const SizedBox.shrink();
  }
}

// ─── Slot Header ─────────────────────────────────────────────────────────────

/// The secondary actions of a module, gathered in the header's overflow
/// menu on narrow screens.
enum _HeaderAction { rename, keyboardConfig, ccAssign, remove }

/// The first row of a module: handle, icon and name, MIDI channel, actions.
///
/// Below [compactBreakpoint] (phones), the actions that are not used while
/// playing move into a "⋮" menu and the channel badge shrinks to its number,
/// so the module's name gets most of the row instead of an ellipsis.
class _SlotHeader extends StatelessWidget {
  final PluginInstance plugin;
  final bool isFlashing;

  const _SlotHeader({required this.plugin, required this.isFlashing});

  /// Width below which the header uses its compact layout: the project's
  /// phone breakpoint.
  static const double compactBreakpoint = 600;

  bool get _hasKeyboardConfig =>
      plugin is GrooveForgeKeyboardPlugin ||
      (plugin is GFpaPluginInstance &&
          (plugin as GFpaPluginInstance).pluginId == 'com.grooveforge.vocoder');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final rack = context.read<RackState>();
    final collapsed =
        context.select<RackState, bool>((r) => r.isCollapsed(plugin.id));
    // Rebuild on a rename even where nothing above rebuilds this header.
    context.select<RackState, String?>((_) => plugin.customName);
    void toggleFold() =>
        rack.setCollapsed(plugin.id, collapsed: !collapsed);

    return LayoutBuilder(builder: (context, constraints) {
      final compact = constraints.maxWidth < compactBreakpoint;
      return Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
        child: Row(
          children: [
            // ── Handle: a tap folds or unfolds the module, a hold moves it
            RackReorderHandle(
              slotId: plugin.id,
              onTap: toggleFold,
              folded: collapsed,
            ),
            const SizedBox(width: 2),

            // ── Module icon, lit while notes are playing
            _ActivityIcon(icon: rackSlotIconFor(plugin), lit: isFlashing),
            const SizedBox(width: 8),

            // ── Module name: a tap renames the module
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => showRenameModuleDialog(context, plugin),
                child: MouseRegion(
                  cursor: SystemMouseCursors.text,
                  child: Text(
                    gfpaSlotHeaderName(l10n, plugin),
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: Colors.white70,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),

            // ── MIDI channel badge — hidden for MIDI FX / effect GFPA slots
            if (plugin.midiChannel > 0) ...[
              const SizedBox(width: 4),
              _MidiChannelBadge(plugin: plugin, compact: compact),
            ],

            if (compact)
              _buildMenu(context, l10n, rack)
            else
              ..._buildButtons(context, l10n, rack),
          ],
        ),
      );
    });
  }

  /// Wide screens: each action is its own button, as before.
  List<Widget> _buildButtons(
    BuildContext context,
    AppLocalizations l10n,
    RackState rack,
  ) {
    return [
      if (_hasKeyboardConfig) ...[
        const SizedBox(width: 4),
        IconButton(
          icon: const Icon(Icons.tune, size: 16, color: Colors.white38),
          tooltip: l10n.kbConfigTitle,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(),
          onPressed: () => showKeyboardConfigDialog(context, plugin),
        ),
      ],
      if (_hasCcParams(plugin)) ...[
        const SizedBox(width: 4),
        IconButton(
          icon: Icon(
            Icons.settings_remote_outlined,
            size: 16,
            color: _hasCcMappings(context, plugin)
                ? Colors.blueAccent
                : Colors.white38,
          ),
          tooltip: l10n.looperCcAssign,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(),
          onPressed: () => _showSlotCcAssign(context, plugin),
        ),
      ],
      const SizedBox(width: 4),
      IconButton(
        icon: const Icon(Icons.close, size: 18, color: Colors.white38),
        tooltip: l10n.rackRemovePlugin,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(),
        onPressed: () => _confirmRemove(context, l10n, rack),
      ),
    ];
  }

  /// Narrow screens: the actions in a "⋮" menu. A blue dot on the menu
  /// keeps the one thing the CC button used to show at a glance: this
  /// module has CC mappings.
  Widget _buildMenu(
    BuildContext context,
    AppLocalizations l10n,
    RackState rack,
  ) {
    final hasCc = _hasCcParams(plugin);
    final mapped = hasCc && _hasCcMappings(context, plugin);
    return PopupMenuButton<_HeaderAction>(
      padding: EdgeInsets.zero,
      icon: Stack(clipBehavior: Clip.none, children: [
        const Icon(Icons.more_vert, size: 20, color: Colors.white38),
        if (mapped)
          const Positioned(
            right: 0,
            top: 0,
            child: Icon(Icons.circle, size: 7, color: Colors.blueAccent),
          ),
      ]),
      onSelected: (action) {
        switch (action) {
          case _HeaderAction.rename:
            showRenameModuleDialog(context, plugin);
          case _HeaderAction.keyboardConfig:
            showKeyboardConfigDialog(context, plugin);
          case _HeaderAction.ccAssign:
            _showSlotCcAssign(context, plugin);
          case _HeaderAction.remove:
            _confirmRemove(context, l10n, rack);
        }
      },
      itemBuilder: (_) => [
        _menuItem(_HeaderAction.rename, Icons.edit_outlined,
            l10n.rackRenameModule),
        if (_hasKeyboardConfig)
          _menuItem(_HeaderAction.keyboardConfig, Icons.tune,
              l10n.kbConfigTitle),
        if (hasCc)
          _menuItem(_HeaderAction.ccAssign, Icons.settings_remote_outlined,
              l10n.looperCcAssign,
              color: mapped ? Colors.blueAccent : null),
        const PopupMenuDivider(),
        _menuItem(_HeaderAction.remove, Icons.close, l10n.rackRemovePlugin,
            color: Colors.redAccent),
      ],
    );
  }

  PopupMenuItem<_HeaderAction> _menuItem(
    _HeaderAction action,
    IconData icon,
    String label, {
    Color? color,
  }) {
    return PopupMenuItem<_HeaderAction>(
      value: action,
      child: Row(children: [
        Icon(icon, size: 18, color: color ?? Colors.white70),
        const SizedBox(width: 12),
        Text(label, style: TextStyle(color: color)),
      ]),
    );
  }

  /// Returns true if this plugin type has CC-controllable parameters in
  /// [CcParamRegistry].
  bool _hasCcParams(PluginInstance p) {
    final pluginId = _pluginIdForCcRegistry(p);
    return pluginId != null &&
        (CcParamRegistry.forPluginId(pluginId)?.isNotEmpty ?? false);
  }

  /// Returns true if the CC mapping service currently has any [SlotParamTarget]
  /// mappings for this slot.
  bool _hasCcMappings(BuildContext context, PluginInstance p) {
    final ccService = context.read<CcMappingService>();
    return ccService.mappingsNotifier.value.any((m) {
      final t = m.target;
      return t is SlotParamTarget && t.slotId == p.id;
    });
  }

  /// Opens the per-slot CC assign dialog.
  void _showSlotCcAssign(BuildContext context, PluginInstance p) {
    final pluginId = _pluginIdForCcRegistry(p);
    if (pluginId == null) return;
    showDialog(
      context: context,
      builder: (_) => SlotCcAssignDialog(
        slotId: p.id,
        pluginId: pluginId,
        slotDisplayName: p.shownName,
      ),
    );
  }

  /// Maps a [PluginInstance] to the plugin ID used in [CcParamRegistry].
  String? _pluginIdForCcRegistry(PluginInstance p) {
    if (p is GrooveForgeKeyboardPlugin) return '_gf_keyboard';
    if (p is LooperPluginInstance) return '_looper';
    if (p is AudioLooperPluginInstance) return '_audio_looper';
    if (p is DrumGeneratorPluginInstance) return '_drum_generator';
    if (p is GFpaPluginInstance) return p.pluginId;
    return null; // VST3 — no CC params yet.
  }

  void _confirmRemove(
    BuildContext context,
    AppLocalizations l10n,
    RackState rack,
  ) {
    showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.grey[900],
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(l10n.rackRemovePlugin,
            style: const TextStyle(color: Colors.white)),
        content: Text(l10n.rackRemovePluginConfirm,
            style: const TextStyle(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.cancelButton),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              Navigator.pop(ctx);
              rack.removePlugin(plugin.id);
            },
            child: Text(l10n.rackRemove),
          ),
        ],
      ),
    );
  }
}

// ─── MIDI channel badge ───────────────────────────────────────────────────────

/// The module's icon, which also shows note activity: it lights up green
/// while notes are playing, where a separate dot used to sit beside it.
class _ActivityIcon extends StatelessWidget {
  const _ActivityIcon({required this.icon, required this.lit});

  final IconData icon;

  /// True while notes are playing on the module.
  final bool lit;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 100),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: lit
            ? Colors.greenAccent.withValues(alpha: 0.25)
            : Colors.transparent,
      ),
      child: Icon(
        icon,
        size: 16,
        color: lit ? Colors.greenAccent : Colors.deepPurpleAccent,
      ),
    );
  }
}

/// The MIDI channel of a module; a tap opens the channel picker. In the
/// compact header it shows the number alone, the full label going to the
/// tooltip and the screen reader.
class _MidiChannelBadge extends StatelessWidget {
  final PluginInstance plugin;
  final bool compact;
  const _MidiChannelBadge({required this.plugin, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final rack = context.read<RackState>();
    final l10n = AppLocalizations.of(context)!;

    final label = '${l10n.rackMidiChannel} ${plugin.midiChannel}';
    final badge = GestureDetector(
      onTap: () => _showChannelPicker(context, rack, l10n),
      child: Container(
        constraints: compact ? const BoxConstraints(minWidth: 26) : null,
        alignment: compact ? Alignment.center : null,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.blueAccent.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: Colors.blueAccent.withValues(alpha: 0.5)),
        ),
        child: Text(
          compact ? '${plugin.midiChannel}' : label,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: Colors.blueAccent,
          ),
        ),
      ),
    );
    if (!compact) return badge;
    return Tooltip(
      message: label,
      child: Semantics(
        label: label,
        button: true,
        excludeSemantics: true,
        child: badge,
      ),
    );
  }

  void _showChannelPicker(
    BuildContext context,
    RackState rack,
    AppLocalizations l10n,
  ) {
    final used = rack.plugins
        .where((p) => p.id != plugin.id)
        .map((p) => p.midiChannel)
        .toSet();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.grey[900],
        title: Text(l10n.rackMidiChannel,
            style: const TextStyle(color: Colors.white)),
        content: SizedBox(
          width: 200,
          height: 360,
          child: ListView.builder(
            itemCount: 16,
            itemBuilder: (_, i) {
              final ch = i + 1;
              final isCurrent = ch == plugin.midiChannel;
              final isUsed = used.contains(ch);
              return ListTile(
                dense: true,
                enabled: !isUsed || isCurrent,
                selected: isCurrent,
                selectedColor: Colors.blueAccent,
                title: Text(isUsed && !isCurrent
                    ? l10n.rackChannelInUse(ch)
                    : l10n.rackChannelShort(ch)),
                onTap: isCurrent || isUsed
                    ? null
                    : () {
                        rack.setPluginMidiChannel(plugin.id, ch);
                        Navigator.pop(ctx);
                      },
              );
            },
          ),
        ),
      ),
    );
  }
}

/// True when this slot's on-screen keyboard acts as a MIDI-only controller
/// (no internal FluidSynth on its channel).
bool _routesMidiThroughCablesOnly(PluginInstance plugin) {
  return plugin is GrooveForgeKeyboardPlugin &&
      plugin.soundfontPath == kMidiControllerOnlySoundfont;
}

// ─── Piano (full channel logic, adapted for rack slot) ───────────────────────

/// Layer-1 widget: subscribes only to configuration notifiers.
///
/// Resolves the per-slot [KeyboardDisplayConfig], gesture actions, valid pitch
/// classes, and the GFPA Jam entry for this channel, then hands the resolved
/// values to [_PianoBody]. Cross-channel notifiers are deliberately absent
/// from this listener — that work is delegated to [_PianoBody] (layer 2/3).
class _RackSlotPiano extends StatelessWidget {
  final int channelIndex;
  final PluginInstance plugin;

  const _RackSlotPiano({
    required this.channelIndex,
    required this.plugin,
  });

  /// Returns the per-slot [KeyboardDisplayConfig] if the plugin has one.
  KeyboardDisplayConfig? get _keyboardConfig {
    if (plugin is GrooveForgeKeyboardPlugin) {
      return (plugin as GrooveForgeKeyboardPlugin).keyboardConfig;
    }
    if (plugin is GFpaPluginInstance) {
      return (plugin as GFpaPluginInstance).keyboardConfig;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final engine = context.read<AudioEngine>();
    final state = engine.channels[channelIndex];

    return GestureDetector(
      onTap: () {},
      child: ListenableBuilder(
        listenable: Listenable.merge([
          engine.stateNotifier,
          engine.pianoKeysToShow,
          engine.verticalGestureAction,
          engine.horizontalGestureAction,
          state.validPitchClasses,
          engine.gfpaJamEntries,
          engine.xenScaleLocks,
          // Cross-channel notifiers removed: followers subscribe to exactly one
          // master-channel notifier inside _PianoBody (layer 2), and
          // non-followers skip straight to the activeNotes layer (layer 3).
        ]),
        builder: (context, _) {
          // Resolve effective values: per-slot config overrides global prefs.
          final cfg = _keyboardConfig;
          final keysToShow = cfg?.keysToShow ?? engine.pianoKeysToShow.value;
          final vAction =
              cfg?.verticalGestureAction ?? engine.verticalGestureAction.value;
          final hAction = cfg?.horizontalGestureAction ??
              engine.horizontalGestureAction.value;
          final validPcs = state.validPitchClasses.value;

          // Determine whether this slot is a GFPA Jam follower.
          final gfpaEntry = engine.gfpaJamEntries.value
              .where((e) => e.followerCh == channelIndex)
              .firstOrNull;

          // …or is driven by a Xen slot, which greys and annotates keys the
          // same way but has no jam entry behind it.
          final xenLock = engine.xenScaleLocks.value[channelIndex];

          return _PianoBody(
            engine: engine,
            channelIndex: channelIndex,
            plugin: plugin,
            gfpaEntry: gfpaEntry,
            xenLock: xenLock,
            keysToShow: keysToShow,
            vAction: vAction,
            hAction: hAction,
            validPcs: validPcs,
            keyboardConfig: cfg,
          );
        },
      ),
    );
  }
}

/// Layer-2/3 widget: inserts a Jam-context listener only for GFPA followers.
///
/// **Non-follower** (layer 3 only): subscribes to its own channel's
/// [ChannelState.activeNotes] via [ValueListenableBuilder] and builds
/// [VirtualPiano] directly.  A note on any other channel causes zero rebuilds
/// here.
///
/// **Follower** (layers 2 + 3): wraps a [ListenableBuilder] that subscribes
/// to exactly one master-channel notifier — [ChannelState.activeNotes] in
/// bass-note mode, [ChannelState.lastChord] otherwise.  This computes [rootPc]
/// for key highlighting and then passes it down to the [ValueListenableBuilder]
/// for the own-notes layer.
class _PianoBody extends StatelessWidget {
  final AudioEngine engine;
  final int channelIndex;
  final PluginInstance plugin;

  /// Jam follower entry for this channel, or null if not a follower.
  final GFpaJamEntry? gfpaEntry;

  /// What a Xen slot publishes about this channel, or null when none does.
  final XenChannelLock? xenLock;

  final int keysToShow;
  final GestureAction vAction;
  final GestureAction hAction;

  /// Valid pitch classes for scale highlighting on this channel.
  final Set<int>? validPcs;

  /// Per-slot keyboard config, used for the aftertouch CC remap.
  final KeyboardDisplayConfig? keyboardConfig;

  const _PianoBody({
    required this.engine,
    required this.channelIndex,
    required this.plugin,
    required this.gfpaEntry,
    required this.xenLock,
    required this.keysToShow,
    required this.vAction,
    required this.hAction,
    required this.validPcs,
    required this.keyboardConfig,
  });

  /// True when a Xen slot is constraining this channel's keys.
  ///
  /// A Xen slot patched only to `tuningOut` retunes without locking, and its
  /// lock carries an empty pitch-class set — the keyboard must stay fully
  /// chromatic in that case.
  bool get _xenLocksScale =>
      xenLock != null && xenLock!.allowedPitchClasses.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final ownState = engine.channels[channelIndex];

    if (gfpaEntry == null) {
      // Fast path: not a Jam follower — only this slot's own activeNotes matters.
      return ValueListenableBuilder<Set<int>>(
        valueListenable: ownState.activeNotes,
        builder: (ctx, activeNotes, _) =>
            _buildPiano(ctx, activeNotes, rootPitchClass: null),
      );
    }

    // Follower path: subscribe to the specific master-channel notifier only.
    // Using activeNotes in bass-note mode (lowest held note → root pitch class),
    // or lastChord in chord-detection mode.
    final masterState = engine.channels[gfpaEntry!.masterCh];
    final Listenable masterNotifier = gfpaEntry!.bassNoteMode
        ? masterState.activeNotes
        : masterState.lastChord;

    return ListenableBuilder(
      listenable: masterNotifier,
      builder: (ctx, _) {
        final rootPc = _computeRootPc(masterState);
        return ValueListenableBuilder<Set<int>>(
          valueListenable: ownState.activeNotes,
          builder: (ctx, activeNotes, _) =>
              _buildPiano(ctx, activeNotes, rootPitchClass: rootPc),
        );
      },
    );
  }

  /// Derives the root pitch class from the master channel for key highlighting.
  ///
  /// In bass-note mode: lowest active MIDI note mod 12.
  /// In chord mode: root pitch class from the last detected chord.
  /// Returns null when no input is present.
  int? _computeRootPc(ChannelState masterState) {
    if (gfpaEntry!.bassNoteMode) {
      final active = masterState.activeNotes.value;
      if (active.isNotEmpty) {
        return active.reduce((a, b) => a < b ? a : b) % 12;
      }
      return null;
    }
    return masterState.lastChord.value?.rootPc;
  }

  /// Builds the [VirtualPiano] leaf widget with all gesture and MIDI callbacks.
  Widget _buildPiano(
    BuildContext context,
    Set<int> activeNotes, {
    required int? rootPitchClass,
  }) {
    return VirtualPiano(
      activeNotes: activeNotes,
      verticalAction: vAction,
      horizontalAction: hAction,
      keysToShow: keysToShow,
      // A channel can be scale-locked by either module. Jam Mode publishes a
      // follower entry; Xen publishes a channel lock — checking only the
      // former would leave a Xen-locked keyboard with no greyed-out keys.
      validPitchClasses:
          (gfpaEntry != null || _xenLocksScale) ? validPcs : null,
      rootPitchClass: rootPitchClass ?? xenLock?.rootPitchClass,
      centsOffsets: xenLock?.centsByPitchClass ?? const {},
      showJamModeBorders: engine.showJamModeBorders.value,
      highlightWrongNotes: engine.highlightWrongNotes.value,
      onNotePressed: (note, touchVelocity) =>
          _onNotePressed(context, note, _velocity(touchVelocity)),
      onNoteReleased: (note) => _onNoteReleased(context, note),
      onPitchBend: (val) => _onPitchBend(context, val),
      onControlChange: (cc, val) => _onControlChange(context, cc, val),
      onInteractingChanged: engine.updateGestureState,
    );
  }

  // ─── Note event routing ──────────────────────────────────────────────────

  /// Handles a note-on event from the on-screen piano keyboard.
  ///
  /// Routing logic per plugin type:
  /// - **MIDI-only GFK** ([kMidiControllerOnlySoundfont]): highlights keys and
  ///   forwards notes through MIDI OUT cables (no internal FluidSynth).
  /// - [Vst3PluginInstance]: sends via [VstHostService] (bypasses FluidSynth)
  ///   and marks the key as active on the engine for UI highlighting.
  /// - **Other slots**: MIDI FX chain (if any) then [AudioEngine.playNote] plus
  ///   looper feed on MIDI OUT.
  /// The velocity to play a key with: the one read from the touch, unless
  /// the preferences fix one ([AudioEngine.pianoVelocity]).
  int _velocity(int touchVelocity) {
    final fixed = engine.pianoVelocity.value;
    return fixed > 0 ? fixed : touchVelocity;
  }

  void _onNotePressed(BuildContext context, int note, int velocity) {
    final midiOnly = _routesMidiThroughCablesOnly(plugin);
    if (midiOnly) {
      engine.noteOnUiOnly(channel: channelIndex, key: note);
      // Through the MIDI FX first, as notes from a hardware controller are,
      // then down the cables to whatever this keyboard plays.
      for (final e in _applyMidiChain(context, note, velocity)) {
        _dispatchMidiEvent(context, e);
      }
    } else if (plugin is Vst3PluginInstance) {
      // VST3 audio goes to VstHostService; engine only tracks UI state.
      context
          .read<VstHostService>()
          .noteOn(plugin.id, 0, note, velocity / 127.0);
      engine.noteOnUiOnly(channel: channelIndex, key: note);
    } else {
      // Route through any MIDI FX connected via patch cable (e.g. harmonizer)
      // before playing. Harmony notes are played on the same channel.
      // Only note-on events trigger playNote — autonomous tick() calls inside
      // _applyMidiChain can inject gate note-offs into the same output batch,
      // and passing those to playNote would add stale pitches to activeNotes.
      final midiEvents = _applyMidiChain(context, note, velocity);
      for (final e in midiEvents) {
        if (e.isNoteOn) {
          engine.playNote(channel: channelIndex, key: e.data1, velocity: e.data2);
        } else if (e.isNoteOff) {
          // MIDI FX (e.g. Microtone) emit a Note-Off for the previous voice
          // when re-attacking a cluster — route it so the old voice is
          // properly silenced before the new pre-bent voice attacks.
          engine.stopNote(channel: channelIndex, key: e.data1);
        } else if (e.isPitchBend) {
          // MIDI FX can prepend a pitch-bend to retune the upcoming Note-On.
          // Route it to this slot's channel so the synth applies the bend
          // before the note starts sounding.
          engine.setPitchBend(channel: channelIndex, value: e.pitchBendValue);
        }
      }
      // Also feed any loopers connected to this slot's MIDI OUT so
      // on-screen keys are captured by the looper (e.g. GFK → Looper cable).
      _feedConnectedLoopers(context, note, velocity, isNoteOn: true);
    }
  }

  /// Handles a note-off event from the on-screen piano keyboard.
  void _onNoteReleased(BuildContext context, int note) {
    if (_routesMidiThroughCablesOnly(plugin)) {
      engine.noteOffUiOnly(channel: channelIndex, key: note);
      for (final e in _applyMidiChain(context, note, 0)) {
        _dispatchMidiEvent(context, e);
      }
    } else if (plugin is Vst3PluginInstance) {
      context.read<VstHostService>().noteOff(plugin.id, 0, note);
      engine.noteOffUiOnly(channel: channelIndex, key: note);
    } else {
      // Symmetric note-off for every voice the MIDI FX added at note-on time.
      // Only note-off events trigger stopNote — tick() can return step note-ons
      // in the same batch, and passing those to stopNote would prematurely erase
      // pitches from activeNotes that the arp is still supposed to be playing.
      for (final e in _applyMidiChain(context, note, 0)) {
        if (e.isNoteOff) {
          engine.stopNote(channel: channelIndex, key: e.data1);
        } else if (e.isNoteOn) {
          // Microtone re-attacks on partial cluster release: a release event
          // can also produce a Note-On for the shrunken cluster's new base
          // pitch. Without this branch the re-attack would be silently
          // dropped and the cluster would go quiet on the first finger lift.
          engine.playNote(channel: channelIndex, key: e.data1, velocity: e.data2);
        } else if (e.isPitchBend) {
          // Mirror the note-on path so a MIDI FX that resets bend to centre
          // on release (Microtone does this on all-notes-off) actually reaches
          // the synth and clears any leftover bend from the previous cluster.
          engine.setPitchBend(channel: channelIndex, value: e.pitchBendValue);
        }
      }
      // Mirror the note-on looper feed for note-off so held notes are
      // properly terminated in the recorded loop.
      _feedConnectedLoopers(context, note, 0, isNoteOn: false);
    }
  }

  /// Runs [note] through the MIDI FX this slot feeds (see
  /// [RackState.applyMidiFxToNote]) and returns the resulting events.
  ///
  /// A [velocity] of 0 is a note-off, so a harmonizer releases every voice it
  /// added at note-on. With no MIDI FX the list holds the original event.
  List<TimestampedMidiEvent> _applyMidiChain(
    BuildContext context,
    int note,
    int velocity,
  ) {
    return context.read<RackState>().applyMidiFxToNote(
      sourceSlotId: plugin.id,
      channel: channelIndex,
      note: note,
      velocity: velocity,
      transport: context.read<TransportEngine>().toGFTransportContext(),
    );
  }

  /// Sends one event from a MIDI-only keyboard down its MIDI OUT cables.
  ///
  /// Each connected target is handled according to its type:
  /// - [LooperPluginInstance] → [LooperEngine.feedMidiEvent] (records it);
  /// - VST3 → [VstHostService], plus [AudioEngine.noteOnUiOnly] for the keys;
  /// - other instruments (GFK, Vocoder, …) → [AudioEngine] on their channel.
  ///
  /// MIDI FX and audio effects are skipped: they already took the note, and
  /// have no channel to play it on ([RackState.playsMidiNotes]).
  void _dispatchMidiEvent(BuildContext context, TimestampedMidiEvent e) {
    final rack = context.read<RackState>();
    // Keep the type nibble from the FX, but stamp this keyboard's channel.
    final status = (e.status & 0xF0) | (channelIndex & 0x0F);
    for (final cable in _midiOutCables(context)) {
      final target = _findPlugin(context, cable.toSlotId);
      if (target == null) continue;
      if (target is LooperPluginInstance) {
        if (e.isNoteOn || e.isNoteOff) {
          context
              .read<LooperEngine>()
              .feedMidiEvent(target.id, status, e.data1, e.data2);
        }
        continue;
      }
      if (!rack.playsMidiNotes(target)) continue;
      _sendEventToTarget(context, target, e);
    }
  }

  /// Plays [e] on one instrument [target] reached by a MIDI cable.
  void _sendEventToTarget(
    BuildContext context,
    PluginInstance target,
    TimestampedMidiEvent e,
  ) {
    final targetCh = (target.midiChannel - 1).clamp(0, 15);
    if (e.isPitchBend) {
      _sendPitchBendToTarget(context, target, e.pitchBendValue);
      return;
    }
    if (target is Vst3PluginInstance) {
      final vst = context.read<VstHostService>();
      if (e.isNoteOn) {
        vst.noteOn(target.id, 0, e.data1, e.data2 / 127.0);
        engine.noteOnUiOnly(channel: targetCh, key: e.data1);
      } else if (e.isNoteOff) {
        vst.noteOff(target.id, 0, e.data1);
        engine.noteOffUiOnly(channel: targetCh, key: e.data1);
      }
      return;
    }
    if (e.isNoteOn) {
      engine.playNote(channel: targetCh, key: e.data1, velocity: e.data2);
    } else if (e.isNoteOff) {
      engine.stopNote(channel: targetCh, key: e.data1);
    }
  }

  /// Bends the pitch of one instrument [target] reached by a MIDI cable.
  /// [rawValue] is the 14-bit MIDI value, 8192 being the centre.
  void _sendPitchBendToTarget(
    BuildContext context,
    PluginInstance target,
    int rawValue,
  ) {
    if (target is Vst3PluginInstance) {
      context.read<VstHostService>().pitchBend(target.id, 0, rawValue);
      return;
    }
    final targetCh = (target.midiChannel - 1).clamp(0, 15);
    engine.setPitchBend(channel: targetCh, value: rawValue);
  }

  /// Feeds a note event only to [LooperPluginInstance] targets connected to
  /// this slot's MIDI OUT jack.
  ///
  /// Unlike [_dispatchMidiNoteOn]/[_dispatchMidiNoteOff] (which route to ALL
  /// downstream targets), this method intentionally skips non-looper targets
  /// to avoid double-playing instruments that are already driven by FluidSynth.
  ///
  /// Called for GFK and other non-VP, non-VST3 slots so that on-screen key
  /// presses are recorded by any connected looper without disturbing audio.
  void _feedConnectedLoopers(
    BuildContext context,
    int note,
    int velocity, {
    required bool isNoteOn,
  }) {
    final looperEngine = context.read<LooperEngine>();
    final status = isNoteOn
        ? (0x90 | (channelIndex & 0x0F))
        : (0x80 | (channelIndex & 0x0F));
    for (final cable in _midiOutCables(context)) {
      final target = _findPlugin(context, cable.toSlotId);
      if (target is LooperPluginInstance) {
        looperEngine.feedMidiEvent(target.id, status, note, velocity);
      }
    }
  }

  /// Returns all [AudioGraphConnection]s originating from this slot's
  /// [AudioPortId.midiOut] jack.
  List<AudioGraphConnection> _midiOutCables(BuildContext context) =>
      context
          .read<AudioGraph>()
          .connectionsFrom(plugin.id)
          .where((c) => c.fromPort == AudioPortId.midiOut)
          .toList();

  /// Looks up a plugin instance by its slot ID in [RackState].
  /// Returns null if the slot has been removed since the cable was drawn.
  PluginInstance? _findPlugin(BuildContext context, String slotId) =>
      context
          .read<RackState>()
          .plugins
          .where((p) => p.id == slotId)
          .firstOrNull;

  // ─── Expression (pitch bend / CC) routing ────────────────────────────────

  /// Handles a pitch-bend gesture from the on-screen piano.
  ///
  /// - **MIDI-only GFK**: bend is forwarded through MIDI OUT cables.
  /// - **[Vst3PluginInstance]**: dispatched to [VstHostService], which hands
  ///   the plugin the raw 14-bit value.
  /// - **All others** (GFK with synth, vocoder, GFPA): sent directly to [AudioEngine].
  void _onPitchBend(BuildContext context, int rawValue) {
    if (_routesMidiThroughCablesOnly(plugin)) {
      _dispatchMidiPitchBend(context, rawValue);
    } else if (plugin is Vst3PluginInstance) {
      context.read<VstHostService>().pitchBend(plugin.id, 0, rawValue);
    } else {
      engine.setPitchBend(channel: channelIndex, value: rawValue);
    }
  }

  /// Handles a control-change gesture from the on-screen piano.
  ///
  /// Same routing logic as [_onPitchBend].
  ///
  /// CC 1 (vibrato gesture) is remapped to the per-slot aftertouch destination
  /// when a [KeyboardDisplayConfig] override is active; otherwise it falls back
  /// to [AudioEngine.aftertouchDestCc].
  void _onControlChange(BuildContext context, int cc, int value) {
    // Remap CC 1 (the vibrato-gesture default) to the effective aftertouch CC.
    final effectiveCc = (cc == 1)
        ? (keyboardConfig?.aftertouchDestCc ?? engine.aftertouchDestCc.value)
        : cc;

    if (_routesMidiThroughCablesOnly(plugin)) {
      _dispatchMidiCC(context, effectiveCc, value);
    } else if (plugin is Vst3PluginInstance) {
      context.read<VstHostService>().controlChange(plugin.id, 0, effectiveCc, value);
    } else {
      engine.setControlChange(
          channel: channelIndex, controller: effectiveCc, value: value);
    }
  }

  /// Forwards a pitch-bend value through every instrument wired to this MIDI
  /// source's MIDI OUT.
  void _dispatchMidiPitchBend(BuildContext context, int rawValue) {
    final rack = context.read<RackState>();
    for (final cable in _midiOutCables(context)) {
      final target = _findPlugin(context, cable.toSlotId);
      if (target == null || !rack.playsMidiNotes(target)) continue;
      _sendPitchBendToTarget(context, target, rawValue);
    }
  }

  /// Forwards CC through every slot wired to this MIDI source's MIDI OUT.
  void _dispatchMidiCC(BuildContext context, int cc, int value) {
    final vstSvc = context.read<VstHostService>();
    final rack = context.read<RackState>();
    for (final cable in _midiOutCables(context)) {
      final target = _findPlugin(context, cable.toSlotId);
      if (target == null || !rack.playsMidiNotes(target)) continue;
      if (target is Vst3PluginInstance) {
        vstSvc.controlChange(target.id, 0, cc, value);
      } else {
        final targetCh = (target.midiChannel - 1).clamp(0, 15);
        engine.setControlChange(channel: targetCh, controller: cc, value: value);
      }
    }
  }
}

/// The icon a module shows in its header, also used by its row in the
/// collapsed rack while modules are being reordered.
IconData rackSlotIconFor(PluginInstance p) {
  if (p is DrumGeneratorPluginInstance) return Icons.album;
  if (p is GrooveForgeKeyboardPlugin) {
    return p.soundfontPath == kMidiControllerOnlySoundfont
        ? Icons.piano_outlined
        : Icons.piano;
  }
  if (p is LooperPluginInstance) return Icons.loop;
  if (p is LiveInputSourcePluginInstance) return Icons.mic;
  if (p is Vst3PluginInstance) {
    // Effect and analyzer plugins use a wand icon to distinguish them from
    // instrument slots (generic extension icon).
    switch (p.pluginType) {
      case Vst3PluginType.effect:
      case Vst3PluginType.analyzer:
        return Icons.auto_fix_high;
      case Vst3PluginType.instrument:
        return Icons.extension;
    }
  }
  if (p is GFpaPluginInstance) {
    switch (p.pluginId) {
      case 'com.grooveforge.keyboard': return Icons.piano;
      case 'com.grooveforge.vocoder': return Icons.mic;
      case 'com.grooveforge.jammode': return Icons.link;
      case 'com.grooveforge.xen': return Icons.travel_explore;
      case 'com.grooveforge.stylophone': return Icons.linear_scale;
      case 'com.grooveforge.theremin': return Icons.sensors;
      case 'com.grooveforge.reverb': return Icons.blur_on;
      case 'com.grooveforge.delay': return Icons.repeat;
      case 'com.grooveforge.wah': return Icons.graphic_eq;
      case 'com.grooveforge.eq': return Icons.equalizer;
      case 'com.grooveforge.compressor': return Icons.compress;
      case 'com.grooveforge.chorus': return Icons.waves;
      case 'com.grooveforge.autotune': return Icons.record_voice_over;
      case 'com.grooveforge.amp': return Icons.speaker;
      case kRiffPluginId: return Icons.electric_bolt;
    }
    // Generic icon for any other descriptor-backed plugin.
    if (GFPluginRegistry.instance.findById(p.pluginId) is GFDescriptorPlugin) {
      return Icons.tune;
    }
  }
  return Icons.extension;
}

/// Asks for a new name for [plugin]. Clearing the field, or "Default name",
/// brings back the module type's own name.
Future<void> showRenameModuleDialog(BuildContext context, PluginInstance plugin) {
  final rack = context.read<RackState>();
  return showDialog<void>(
    context: context,
    builder: (_) => _RenameModuleDialog(plugin: plugin, rack: rack),
  );
}

class _RenameModuleDialog extends StatefulWidget {
  const _RenameModuleDialog({required this.plugin, required this.rack});

  final PluginInstance plugin;
  final RackState rack;

  @override
  State<_RenameModuleDialog> createState() => _RenameModuleDialogState();
}

class _RenameModuleDialogState extends State<_RenameModuleDialog> {
  late final TextEditingController _text;

  @override
  void initState() {
    super.initState();
    // Start from the current name, selected, so typing replaces it.
    final current = widget.plugin.customName ?? '';
    _text = TextEditingController(text: current)
      ..selection = TextSelection(baseOffset: 0, extentOffset: current.length);
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save(String name) {
    widget.rack.renamePlugin(widget.plugin.id, name);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final hasCustom = widget.plugin.customName != null;
    return AlertDialog(
      backgroundColor: Colors.grey[900],
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(l10n.rackRenameTitle,
          style: const TextStyle(color: Colors.white)),
      content: TextField(
        controller: _text,
        autofocus: true,
        maxLength: RackState.maxCustomNameLength,
        textCapitalization: TextCapitalization.sentences,
        style: const TextStyle(color: Colors.white),
        decoration: InputDecoration(
          // The type's own name shows through an empty field: that is what
          // the module will be called if the field is left empty.
          hintText: gfpaDefaultSlotName(l10n, widget.plugin),
          hintStyle: const TextStyle(color: Colors.white38),
        ),
        onSubmitted: _save,
      ),
      actions: [
        if (hasCustom)
          TextButton(
            onPressed: () => _save(''),
            child: Text(l10n.rackRenameReset),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancelButton),
        ),
        ElevatedButton(
          onPressed: () => _save(_text.text),
          child: Text(l10n.rackRenameModule),
        ),
      ],
    );
  }
}
