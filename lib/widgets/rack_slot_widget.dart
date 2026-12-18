import 'package:flutter/material.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../constants/soundfont_sentinels.dart';
import '../models/audio_looper_plugin_instance.dart';
import '../models/bass_generator_plugin_instance.dart';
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
import 'rack/chip_slot_ui.dart';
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

import 'rack/bass_generator_slot_ui.dart';
import 'rack/drum_generator_slot_ui.dart';
import 'rack/gfpa_descriptor_slot_ui.dart';
import 'rack/gfpa_jam_mode_slot_ui.dart';
import 'rack/gfpa_label.dart';
import 'rack/rack_reorder.dart';
import 'rack/rack_slot_icon.dart';
import 'rack/rack_slot_chrome.dart';
import 'rack/rack_slot_family.dart';
import 'rack/gfpa_xen_slot_ui.dart';
import 'rack/gfpa_stylophone_slot_ui.dart';
import 'rack/gfpa_theremin_slot_ui.dart';
import 'rack/gfpa_vocoder_slot_ui.dart';
import 'rack/grooveforge_keyboard_slot_ui.dart';
import 'rack/audio_looper_slot_ui.dart';
import 'rack/live_input_source_slot_ui.dart';
import 'rack/looper_slot_ui.dart';
import 'rack/slot_cc_bindings.dart';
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

  /// Turns the rack around to its back (jacks and cables). Null hides the
  /// header's flip button, as on the copy of a module lifted to be moved.
  final VoidCallback? onFlipToBack;

  const RackSlotWidget({
    super.key,
    required this.plugin,
    required this.pianoHeight,
    this.onFlipToBack,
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

    // ── Bass Generator: no channel of its own (its notes light up the
    // instrument it plays on), so no glow either.
    if (plugin is BassGeneratorPluginInstance) {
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
    final family = rackSlotFamilyFor(plugin).color;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 100),
      curve: Curves.easeInOut,
      // A clear gap between modules, so each reads as its own unit; a
      // tighter one in compact display mode.
      margin: EdgeInsets.only(bottom: GFCompact.of(context) ? 6 : 10),
      clipBehavior: Clip.antiAlias,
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
      // Compact mode gathers the panel's explanations into one "?" in the
      // header, instead of a line of help under each control.
      child: GFHelpScope(
        child: Stack(
          children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _SlotHeader(
                plugin: plugin,
                isFlashing: isFlashing,
                onFlipToBack: onFlipToBack,
              ),
              _buildFoldableBody(context, channelIndex),
            ],
          ),
          // The family's stripe down the module's whole left edge: where a
          // module starts and ends, and what kind it is.
          RackFamilyStripe(color: family),
          ],
        ),
      ),
    );
  }

  /// The panel below the header, or nothing when the module is folded.
  ///
  /// Folding unmounts the panel, exactly as scrolling a module off screen
  /// does in the lazy rack list, so it is safe for every module type: the
  /// sound, the routing and the module's state live outside the widget.
  Widget _buildFoldableBody(BuildContext context, int channelIndex) {
    final folded =
        context.select<RackState, bool>((r) => r.isCollapsed(plugin.id));
    return _foldable(context, channelIndex, folded);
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

  /// Returns the piano area height for this slot, keys plus the gap above
  /// the scroll bar.
  ///
  /// If the plugin has a per-slot [KeyboardDisplayConfig] with an explicit
  /// [KeyHeightOption], that height takes precedence over [pianoHeight].
  /// Otherwise the default [pianoHeight] passed by the parent is used.
  /// The scroll-bar gap is added on top, so widening it never shortens the
  /// keys.
  double get _effectivePianoHeight {
    KeyboardDisplayConfig? cfg;
    if (plugin is GrooveForgeKeyboardPlugin) {
      cfg = (plugin as GrooveForgeKeyboardPlugin).keyboardConfig;
    } else if (plugin is GFpaPluginInstance) {
      cfg = (plugin as GFpaPluginInstance).keyboardConfig;
    }
    final gap = (cfg?.scrollbarGap ?? ScrollbarGapOption.normal).gapPixels;
    if (cfg == null) return pianoHeight + gap;
    return cfg.keyHeightOption.pianoPixelHeight + gap;
  }

  bool get _showPiano {
    if (plugin is GrooveForgeKeyboardPlugin) return true;
    // GFPA slots have no rack piano: Stylophone and Theremin draw their own
    // playing surface, and the Vocoder is played from a cabled keyboard.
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
    if (plugin is BassGeneratorPluginInstance) return false;
    if (plugin is LooperPluginInstance) return false;
    if (plugin is GFpaPluginInstance) {
      final gfpa = plugin as GFpaPluginInstance;
      // Instrument slots that produce notes should glow; MIDI FX slots should not.
      switch (gfpa.pluginId) {
        case 'com.grooveforge.stylophone':
        case 'com.grooveforge.theremin':
        case kRiffPluginId:
        case kChipPluginId:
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
    if (plugin is BassGeneratorPluginInstance) {
      return BassGeneratorSlotUI(
        plugin: plugin as BassGeneratorPluginInstance,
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
        case kChipPluginId:
          return ChipSlotUI(instance: gfpa);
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
enum _HeaderAction { rename, duplicate, keyboardConfig, ccAssign, remove }

/// The first row of a module: handle, icon and name, MIDI channel, actions.
///
/// Below [compactBreakpoint] (phones), the actions that are not used while
/// playing move into a "⋮" menu and the channel badge shrinks to its number,
/// so the module's name gets most of the row instead of an ellipsis.
class _SlotHeader extends StatelessWidget {
  final PluginInstance plugin;
  final bool isFlashing;

  /// Turns the rack around to its back; null hides the button.
  final VoidCallback? onFlipToBack;

  const _SlotHeader({
    required this.plugin,
    required this.isFlashing,
    this.onFlipToBack,
  });

  /// Width below which the header uses its compact layout: the project's
  /// phone breakpoint.
  static const double compactBreakpoint = 600;

  bool get _hasKeyboardConfig => plugin is GrooveForgeKeyboardPlugin;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final rack = context.read<RackState>();
    final collapsed =
        context.select<RackState, bool>((r) => r.isCollapsed(plugin.id));
    // Rebuild on a rename even where nothing above rebuilds this header.
    context.select<RackState, String?>((_) => plugin.customName);
    // On, off, or null for a module without an on/off switch.
    final on = context.select<RackState, bool?>((r) => r.isModuleOn(plugin.id));
    void toggleFold() =>
        rack.setCollapsed(plugin.id, collapsed: !collapsed);

    final family = rackSlotFamilyFor(plugin).color;
    // Compact display mode (a preference), not to be confused with the
    // narrow-screen layout below: a thinner band, a smaller name, and the
    // CC button shown in the band whatever the width.
    final dense = GFCompact.of(context);
    final ccInBand = dense && _hasCcParams(context, plugin);
    return LayoutBuilder(builder: (context, constraints) {
      final compact = constraints.maxWidth < compactBreakpoint;
      // The header is a band tinted with the module's family colour, set
      // apart from the panel under it by a line of the same colour.
      return Container(
        padding: EdgeInsets.fromLTRB(6, dense ? 0 : 3, 8, dense ? 0 : 3),
        decoration: rackHeaderBand(family),
        child: Row(
          children: [
            // ── Handle: a tap folds or unfolds the module, a hold moves it
            RackReorderHandle(
              slotId: plugin.id,
              onTap: toggleFold,
              folded: collapsed,
              // The MIDI Looper stays at the top of the rack.
              movable: plugin is! LooperPluginInstance,
            ),
            const SizedBox(width: 2),

            // ── Module icon, lit while notes are playing
            _ActivityIcon(
              icon: rackSlotIconFor(plugin),
              lit: isFlashing,
              color: family,
            ),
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
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: dense ? 13 : 15,
                      // A switched-off module's name dims with its button.
                      color: on == false ? Colors.white38 : Colors.white,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),

            // ── Compact mode: the MIDI controller list, which the panel no
            // longer shows as a card, opens from here.
            if (ccInBand) _ccButton(context, l10n),

            // ── Compact mode: every explanation of the panel, in one dialog.
            if (dense) GFHelpScopeButton(tooltip: l10n.rackHelpTooltip),

            // ── On/off, for the modules that have one. Kept out of the ⋮
            // menu on phones: it is played live, like a footswitch.
            if (on != null)
              IconButton(
                icon: Icon(
                  Icons.power_settings_new,
                  size: 18,
                  color: on ? Colors.greenAccent : Colors.white30,
                ),
                tooltip: l10n.rackModuleOnOff,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                constraints: const BoxConstraints(),
                onPressed: () => rack.toggleModuleOn(plugin.id),
              ),

            // ── Turns the rack around, to plug cables on the back. Kept out
            // of the ⋮ menu: it is the one way to the cables from a module.
            if (onFlipToBack != null)
              RackFaceFlipButton(toBack: true, onPressed: onFlipToBack!),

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
      if (_hasCcParams(context, plugin) && !GFCompact.of(context)) ...[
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
      if (RackState.canDuplicate(plugin)) ...[
        const SizedBox(width: 4),
        IconButton(
          icon: const Icon(Icons.copy_all_outlined,
              size: 16, color: Colors.white38),
          tooltip: l10n.rackDuplicateModule,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(),
          onPressed: () => duplicateModule(context, plugin),
        ),
      ],
      const SizedBox(width: 4),
      IconButton(
        icon: const Icon(Icons.close, size: 18, color: Colors.white38),
        tooltip: l10n.rackRemovePlugin,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(),
        onPressed: () => confirmRemoveModule(context, plugin.id),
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
    // In compact mode the CC button sits in the band, not in the menu.
    final hasCc =
        _hasCcParams(context, plugin) && !GFCompact.of(context);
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
          case _HeaderAction.duplicate:
            duplicateModule(context, plugin);
          case _HeaderAction.keyboardConfig:
            showKeyboardConfigDialog(context, plugin);
          case _HeaderAction.ccAssign:
            _showSlotCcAssign(context, plugin);
          case _HeaderAction.remove:
            confirmRemoveModule(context, plugin.id);
        }
      },
      itemBuilder: (_) => [
        _menuItem(_HeaderAction.rename, Icons.edit_outlined,
            l10n.rackRenameModule),
        if (RackState.canDuplicate(plugin))
          _menuItem(_HeaderAction.duplicate, Icons.copy_all_outlined,
              l10n.rackDuplicateModule),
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
  /// [CcParamRegistry] that the header should offer a button for.
  bool _hasCcParams(BuildContext context, PluginInstance p) {
    final pluginId = _pluginIdForCcRegistry(p);
    if (pluginId == null) return false;
    // A panel with its own MIDI controller card lists the same bindings
    // beside its controls; the header button would only repeat it. Compact
    // mode drops that card, so the button comes back.
    if (panelHasCcCard(pluginId) && !GFCompact.of(context)) return false;
    return CcParamRegistry.forPluginId(pluginId)?.isNotEmpty ?? false;
  }

  /// The compact mode's CC button: a small "CC" chip, blue when the module
  /// has mappings, that opens the module's MIDI controller list.
  Widget _ccButton(BuildContext context, AppLocalizations l10n) {
    final mapped = _hasCcMappings(context, plugin);
    return Tooltip(
      message: l10n.looperCcAssign,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: () => _showSlotCcAssign(context, plugin),
        child: Container(
          height: 24,
          margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 6),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: const Color(0xFF20202A),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: mapped ? Colors.blueAccent : const Color(0xFF363644),
            ),
          ),
          child: Text(
            l10n.rackCcChip,
            style: TextStyle(
              color: mapped ? Colors.blueAccent : const Color(0xFFB9B9C8),
              fontSize: 10,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.5,
            ),
          ),
        ),
      ),
    );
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
}

// ─── MIDI channel badge ───────────────────────────────────────────────────────

/// The module's icon, which also shows note activity: it lights up green
/// while notes are playing, where a separate dot used to sit beside it.
class _ActivityIcon extends StatelessWidget {
  const _ActivityIcon({
    required this.icon,
    required this.lit,
    required this.color,
  });

  final IconData icon;

  /// True while notes are playing on the module.
  final bool lit;

  /// The module family's colour, for the icon at rest.
  final Color color;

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
        size: 18,
        color: lit ? Colors.greenAccent : color,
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
      scrollbarGap:
          (keyboardConfig?.scrollbarGap ?? ScrollbarGapOption.normal).gapPixels,
      scrollMemoryKey: plugin.id,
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
      // VST3 audio goes to VstHostService; RackState also updates the keys
      // and reports the note to the looper.
      context.read<RackState>().slotNoteOn(plugin.id, note, velocity);
    } else {
      // Route through any MIDI FX connected via patch cable (e.g. harmonizer)
      // before playing. Harmony notes are played on the same channel.
      // Only note-on events trigger playNote — autonomous tick() calls inside
      // _applyMidiChain can inject gate note-offs into the same output batch,
      // and passing those to playNote would add stale pitches to activeNotes.
      final midiEvents = _applyMidiChain(context, note, velocity);
      for (final e in midiEvents) {
        _forwardToOtherChannels(context, e);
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
      context.read<RackState>().slotNoteOff(plugin.id, note);
    } else {
      // Symmetric note-off for every voice the MIDI FX added at note-on time.
      // Only note-off events trigger stopNote — tick() can return step note-ons
      // in the same batch, and passing those to stopNote would prematurely erase
      // pitches from activeNotes that the arp is still supposed to be playing.
      for (final e in _applyMidiChain(context, note, 0)) {
        _forwardToOtherChannels(context, e);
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
  /// - VST3 → [RackState.slotNoteOn] (sound, keys and looper);
  /// - other instruments (GFK, Vocoder, …) → [AudioEngine] on their channel.
  ///
  /// The MIDI Looper records the targets, which are the ones that sound.
  ///
  /// MIDI FX and audio effects are skipped: they already took the note, and
  /// have no channel to play it on ([RackState.playsMidiNotes]).
  void _dispatchMidiEvent(BuildContext context, TimestampedMidiEvent e) {
    final rack = context.read<RackState>();
    for (final cable in _midiOutCables(context)) {
      final target = _findPlugin(context, cable.toSlotId);
      if (target == null) continue;
      if (!rack.playsMidiNotes(target)) continue;
      _sendEventToTarget(context, target, e);
    }
  }

  /// Sends one event from a keyboard that plays its own soundfont down its
  /// MIDI OUT cables, to the instruments on other channels: the soundfont
  /// plays it here, and a guitar soundfont can drive Riff in Noises only.
  /// Instruments on this keyboard's channel already have it.
  void _forwardToOtherChannels(BuildContext context, TimestampedMidiEvent e) {
    final rack = context.read<RackState>();
    for (final target in rack.cabledInstruments(plugin, otherChannelsOnly: true)) {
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
    final rack = context.read<RackState>();
    if (rack.takesNotesBySlot(target)) {
      if (e.isNoteOn) {
        rack.slotNoteOn(target.id, e.data1, e.data2);
      } else if (e.isNoteOff) {
        rack.slotNoteOff(target.id, e.data1);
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
    final rack = context.read<RackState>();
    if (rack.takesNotesBySlot(target)) {
      rack.slotPitchBend(target.id, rawValue);
      return;
    }
    final targetCh = (target.midiChannel - 1).clamp(0, 15);
    engine.setPitchBend(channel: targetCh, value: rawValue);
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
      _dispatchMidiPitchBend(context, rawValue, skipOwnChannel: true);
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
      _dispatchMidiCC(context, effectiveCc, value, skipOwnChannel: true);
    }
  }

  /// Forwards a pitch-bend value through every instrument wired to this MIDI
  /// source's MIDI OUT. [skipOwnChannel] leaves out the instruments on this
  /// keyboard's channel, for a keyboard whose soundfont already took it.
  void _dispatchMidiPitchBend(BuildContext context, int rawValue,
      {bool skipOwnChannel = false}) {
    final rack = context.read<RackState>();
    for (final target
        in rack.cabledInstruments(plugin, otherChannelsOnly: skipOwnChannel)) {
      _sendPitchBendToTarget(context, target, rawValue);
    }
  }

  /// Forwards CC through every slot wired to this MIDI source's MIDI OUT,
  /// leaving out those on this keyboard's channel with [skipOwnChannel].
  void _dispatchMidiCC(BuildContext context, int cc, int value,
      {bool skipOwnChannel = false}) {
    final rack = context.read<RackState>();
    for (final target
        in rack.cabledInstruments(plugin, otherChannelsOnly: skipOwnChannel)) {
      if (rack.takesNotesBySlot(target)) {
        rack.slotControlChange(target.id, cc, value);
      } else {
        final targetCh = (target.midiChannel - 1).clamp(0, 15);
        engine.setControlChange(channel: targetCh, controller: cc, value: value);
      }
    }
  }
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
