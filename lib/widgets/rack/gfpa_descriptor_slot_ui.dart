import 'package:flutter/material.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/autotune_pitch.dart';
import '../../models/gfpa_plugin_instance.dart';
import '../../models/plugin_instance.dart';
import '../../services/audio_engine.dart';
import '../../services/rack_state.dart';
import '../../services/vst_host_service.dart';
import 'amp_cabinet_ir_row.dart';
import 'autotune_pitch_display.dart';
import 'gfpa_label.dart';
import 'gfpa_param_readout.dart';
import 'riff_hd_guard.dart';
import 'slot_cc_bindings.dart';
import 'source_menus.dart';

/// The MIDI controller card of a descriptor module's panel, when it has
/// parameters a CC can drive.
List<GFPanelCard> _ccCards(GFpaPluginInstance instance, AppLocalizations l10n) {
  final card = slotCcCard(
    slotId: instance.id,
    registryId: instance.pluginId,
    slotName: instance.shownName,
    title: l10n.ccCardTitle,
    caption: l10n.ccCardCaption,
  );
  return [if (card != null) card];
}

// ─────────────────────────────────────────────────────────────────────────────
//  Effect slot UI (type: effect / instrument)
// ─────────────────────────────────────────────────────────────────────────────

/// Rack slot UI for descriptor-backed GFPA effect plugins (`.gfpd`).
///
/// [RackState] now eagerly owns the per-slot [GFDescriptorPlugin] and its
/// native DSP handle — it creates them at project-load time (and on
/// [RackState.addPlugin] for runtime additions), so audio processing is
/// active regardless of whether this widget has ever been mounted.
///
/// This widget is therefore purely cosmetic: it reads the already-initialised
/// plugin + param notifier from [RackState] and renders
/// [GFDescriptorPluginUI]. It does NOT own the plugin lifetime, does NOT call
/// `initialize()` / `dispose()`, and does NOT `registerGfpaDsp` — all of that
/// happens in [RackState._initAudioEffectPlugin] /
/// [RackState._disposeAudioEffectPlugin], which are wired to the slot's
/// presence in the rack, not to widget mount/unmount.
class GFpaDescriptorSlotUI extends StatefulWidget {
  const GFpaDescriptorSlotUI({
    super.key,
    required this.instance,
    required this.descriptor,
  });

  /// The rack model — holds the persisted state map and plugin identity.
  final GFpaPluginInstance instance;

  /// The descriptor from the registry; used only for the loading placeholder
  /// if the eager init has not finished yet. The live plugin is fetched from
  /// [RackState.audioEffectInstanceForSlot].
  final GFPluginDescriptor descriptor;

  @override
  State<GFpaDescriptorSlotUI> createState() => _GFpaDescriptorSlotUIState();
}

class _GFpaDescriptorSlotUIState extends State<GFpaDescriptorSlotUI> {
  /// Per-widget VU meter controller — UI-local, not tied to audio lifetime.
  final GFVuMeterController _vuController = GFVuMeterController();

  @override
  void dispose() {
    _vuController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Watch RackState so the widget rebuilds once the eager init completes
    // (RackState calls notifyListeners() at the end of _initAudioEffectPlugin).
    final rack = context.watch<RackState>();
    final plugin = rack.audioEffectInstanceForSlot(widget.instance.id);
    final notifier = rack.audioEffectParamNotifierForSlot(widget.instance.id);

    if (plugin == null || notifier == null) {
      // The engine hasn't finished initialising this slot yet (either the
      // async init is still running, or registerGfpaDsp failed silently on
      // an outdated native .so). Show a spinner — the UI will rebuild once
      // notifyListeners fires.
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(
          child: SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 1.5),
          ),
        ),
      );
    }

    final l10n = AppLocalizations.of(context)!;
    final isAutotune = widget.instance.pluginId == kAutotunePluginId;
    final scalePatched = isAutotune && rack.hasPatchedScale(widget.instance.id);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // The on/off button lives in the slot header (RackSlotWidget), like
        // every module's.
        if (rack.isSilentEffect(widget.instance.id))
          _SilentEffectNotice(message: l10n.gfpdSilentEffect),
        if (isAutotune) _buildAutotuneDisplay(context, scalePatched),
        // ── Parameter controls ────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: _withRiffHdGuard(
            plugin,
            notifier,
            GFDescriptorPluginUI(
              plugin: plugin,
              paramNotifier: notifier,
              vuController: _vuController,
              valueFormatter:
                  (param, raw) => gfpaParamReadout(l10n, param, raw),
              labelResolver: gfpaLabelResolver(l10n, widget.instance.pluginId),
              languageCode: gfpaLanguageCode(l10n),
              laneEnabled: scalePatched ? _isNotScaleLane : null,
              groupFooters: _groupFooters(),
              extraCards: _ccCards(widget.instance, l10n),
            ),
          ),
        ),
      ],
    );
  }

  /// Host rows that end a card of the panel: the Amp's cabinet card ends
  /// with the row that loads an impulse-response file, the Autotune's Notes
  /// card with the module that sets its key and scale, the Harmonizer's
  /// Following card with its chord and scale sources, and the old MIDI Harmonizer's card
  /// with what replaces it.
  Map<String, WidgetBuilder>? _groupFooters() {
    final slotId = widget.instance.id;
    return switch (widget.instance.pluginId) {
      kAmpPluginId => {'cab': (_) => AmpCabinetIrRow(slotId: slotId)},
      kAutotunePluginId => {
          'notes': (_) => SourceMenus(slotId: slotId, scale: true),
        },
      // Where the voices' chords and scale come from, as the cables do.
      'com.grooveforge.audio_harmonizer' => {
          'following': (_) =>
              SourceMenus(slotId: slotId, chords: true, scale: true),
        },
      // No longer offered; its panel says what replaces it.
      'com.grooveforge.harmonizer' => {
          'harmonizer': (context) => Text(
                AppLocalizations.of(context)!.midiHarmonizerReplaced,
                style: const TextStyle(color: Colors.amberAccent, fontSize: 12),
              ),
        },
      _ => null,
    };
  }

  /// Riff's panel goes under [RiffHdGuard], which offers the FG460s pack
  /// when HD is switched on without it; other panels are left as they are.
  Widget _withRiffHdGuard(
    GFPlugin plugin,
    ValueNotifier<int> notifier,
    Widget panel,
  ) {
    if (widget.instance.pluginId != kRiffPluginId) return panel;
    return RiffHdGuard(
      plugin: plugin,
      descriptor: widget.descriptor,
      paramNotifier: notifier,
      child: panel,
    );
  }

  /// The Autotune's live note readout, polling the slot's native DSP.
  Widget _buildAutotuneDisplay(BuildContext context, bool scalePatched) {
    final engine = context.read<AudioEngine>();
    final slotId = widget.instance.id;
    final vst = VstHostService.instance;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
      child: ValueListenableBuilder<String>(
        valueListenable: engine.notationFormat,
        builder:
            (_, format, _) => AutotunePitchDisplay(
              solfege: format.toLowerCase() == 'solfege',
              scalePatched: scalePatched,
              read:
                  () => AutotunePitch.fromReadouts(
                    inputNote: vst.getGfpaDspReadout(slotId, 'input_note'),
                    targetNote: vst.getGfpaDspReadout(slotId, 'target_note'),
                    correction: vst.getGfpaDspReadout(slotId, 'correction'),
                  ),
            ),
      ),
    );
  }

  /// Lane veto while a scale cable is patched: the Autotune's Key and Scale
  /// selectors are overridden by the cable, so their lane greys out.
  static bool _isNotScaleLane(GFDescriptorControlGroup group) =>
      !group.controls.any((c) => c.paramId == 'key' || c.paramId == 'scale');
}

// ─────────────────────────────────────────────────────────────────────────────
//  MIDI FX slot UI (type: midi_fx)
// ─────────────────────────────────────────────────────────────────────────────

/// Rack slot UI for descriptor-backed GFPA MIDI FX plugins (`.gfpd` with
/// `type: midi_fx`).
///
/// [RackState] now eagerly initialises the [GFMidiDescriptorPlugin] for every
/// MIDI FX slot at project load / slot add time, so MIDI routing is active even
/// when the slot widget is scrolled off-screen (lazy list rendering).
///
/// This widget is therefore purely cosmetic: it reads the already-initialised
/// plugin from [RackState.midiFxInstanceForSlot] and renders knobs / controls.
/// It does NOT own the plugin lifetime — that is managed by [RackState].
class GFpaMidiFxDescriptorSlotUI extends StatefulWidget {
  const GFpaMidiFxDescriptorSlotUI({
    super.key,
    required this.instance,
    required this.descriptor,
  });

  /// The rack model — holds persisted state and target slot IDs.
  final GFpaPluginInstance instance;

  /// The descriptor from the registry (used only for the UI; the live plugin
  /// instance is fetched from [RackState]).
  final GFPluginDescriptor descriptor;

  @override
  State<GFpaMidiFxDescriptorSlotUI> createState() =>
      _GFpaMidiFxDescriptorSlotUIState();
}

class _GFpaMidiFxDescriptorSlotUIState
    extends State<GFpaMidiFxDescriptorSlotUI> {
  /// Incremented by [GFDescriptorPluginUI] whenever a knob changes, triggering
  /// a rebuild and a state-persistence write via [_onParamChanged].
  late final ValueNotifier<int> _paramNotifier;

  @override
  void initState() {
    super.initState();
    _paramNotifier = ValueNotifier(0);
    _paramNotifier.addListener(_onParamChanged);
  }

  @override
  void dispose() {
    _paramNotifier.removeListener(_onParamChanged);
    _paramNotifier.dispose();
    super.dispose();
  }

  /// Persists the current plugin parameter values back to the rack model so
  /// they survive a project save / reload.
  ///
  /// The DSP plugin's [getState] only covers its declared parameters. The
  /// bypass toggle and CC assignment live outside that space under the `__`
  /// prefix, so we snapshot and restore them to avoid losing them on every
  /// knob turn.
  void _onParamChanged() {
    if (!mounted) return;
    final rack = context.read<RackState>();
    final plugin = rack.midiFxInstanceForSlot(widget.instance.id);
    if (plugin == null) return;
    // Snapshot meta-keys before the DSP state overwrites the whole map.
    final bypass = widget.instance.state['__bypass'];
    final bypassCc = widget.instance.state['__bypassCc'];
    widget.instance.state
      ..clear()
      ..addAll(plugin.getState());
    // Restore meta-keys that live outside the DSP parameter space.
    if (bypass != null) widget.instance.state['__bypass'] = bypass;
    if (bypassCc != null) widget.instance.state['__bypassCc'] = bypassCc;
    rack.markDirty();
  }

  /// Host rows that end a MIDI FX's card: the Harmonizer's keyboard to
  /// take chords from.
  Map<String, WidgetBuilder>? _midiFxFooters() {
    if (widget.instance.pluginId != 'com.grooveforge.harmonizer') return null;
    return {
      'harmonizer': (_) =>
          SourceMenus(slotId: widget.instance.id, chords: true),
    };
  }

  /// Opens the per-slot CC assign dialog listing all CC-controllable
  /// parameters for this MIDI FX plugin.
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // Watch RackState so this widget rebuilds once the plugin finishes its
    // async initialization (RackState calls notifyListeners after init).
    final rack = context.watch<RackState>();
    final plugin = rack.midiFxInstanceForSlot(widget.instance.id);

    if (plugin == null) {
      // Plugin is still initializing in the background — show a spinner.
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Center(
          child: SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 1.5),
          ),
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // The on/off button lives in the slot header (RackSlotWidget).
        // ── Parameter controls ────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          // Rebuilt when the notation changes: the Gate names its notes.
          child: ValueListenableBuilder<String>(
            valueListenable: context.read<AudioEngine>().notationFormat,
            builder: (_, format, _) => GFDescriptorPluginUI(
              plugin: plugin,
              paramNotifier: _paramNotifier,
              valueFormatter: (param, raw) => gfpaParamReadout(
                l10n,
                param,
                raw,
                solfege: format.toLowerCase() == 'solfege',
              ),
              labelResolver: gfpaLabelResolver(l10n, widget.instance.pluginId),
              languageCode: gfpaLanguageCode(l10n),
              groupFooters: _midiFxFooters(),
              extraCards: _ccCards(widget.instance, l10n),
            ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
//  CC assign dialog
// ─────────────────────────────────────────────────────────────────────────────

/// Modal dialog that listens for incoming MIDI CC events and returns the first

/// Warns that a user `.gfpd` effect leaves the sound unchanged, because the
/// native side could not build its graph (an unknown node type, a wrong
/// port, a loop). Without it the panel looks like a working effect.
class _SilentEffectNotice extends StatelessWidget {
  const _SilentEffectNotice({required this.message});

  /// The localized explanation.
  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.volume_off, size: 16, color: scheme.error),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontSize: 11, color: scheme.error),
            ),
          ),
        ],
      ),
    );
  }
}
