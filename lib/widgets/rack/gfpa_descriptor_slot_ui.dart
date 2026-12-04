import 'package:flutter/material.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/autotune_pitch.dart';
import '../../models/gfpa_plugin_instance.dart';
import '../../models/grooveforge_keyboard_plugin.dart';
import '../../services/audio_engine.dart';
import '../../services/rack_state.dart';
import '../../services/vst_host_service.dart';
import 'amp_cabinet_ir_row.dart';
import 'autotune_pitch_display.dart';
import 'gfpa_label.dart';
import 'gfpa_param_readout.dart';
import 'riff_hd_guard.dart';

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
            ),
          ),
        ),
        if (widget.instance.pluginId == kAmpPluginId)
          AmpCabinetIrRow(slotId: widget.instance.id),
      ],
    );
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
        if (widget.instance.pluginId == 'com.grooveforge.harmonizer')
          _HarmonizerChordSource(instance: widget.instance, rack: rack),
        // ── Parameter controls ────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: GFDescriptorPluginUI(
            plugin: plugin,
            paramNotifier: _paramNotifier,
            valueFormatter: (param, raw) => gfpaParamReadout(l10n, param, raw),
            labelResolver: gfpaLabelResolver(l10n, widget.instance.pluginId),
            languageCode: gfpaLanguageCode(l10n),
          ),
        ),
      ],
    );
  }
}

/// The MIDI Harmonizer's "Chords from" menu: the keyboard whose held chord
/// sets its voices, or none to set them by hand.
///
/// The Audio Harmonizer takes that keyboard by a MIDI cable. The MIDI
/// Harmonizer cannot: its MIDI IN already takes the notes it harmonizes, and
/// a second MIDI cable would read as more notes to play. So it is picked
/// here, and stored in the same field ([GFpaPluginInstance.masterSlotId]).
class _HarmonizerChordSource extends StatelessWidget {
  const _HarmonizerChordSource({required this.instance, required this.rack});

  /// The harmonizer slot.
  final GFpaPluginInstance instance;

  /// The rack, for the keyboards to list and to store the choice.
  final RackState rack;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final keyboards = rack.plugins.whereType<GrooveForgeKeyboardPlugin>();
    // A keyboard removed since keeps no entry: show "none" rather than throw.
    final current = keyboards.any((k) => k.id == instance.masterSlotId)
        ? instance.masterSlotId
        : null;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
      child: Row(
        children: [
          Text(
            l10n.harmonizerChordSourceLabel,
            style: const TextStyle(fontSize: 12, color: Colors.white70),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: DropdownButton<String?>(
              isExpanded: true,
              value: current,
              items: [
                DropdownMenuItem(
                  value: null,
                  child: Text(l10n.harmonizerChordSourceNone),
                ),
                for (final k in keyboards)
                  DropdownMenuItem(
                    value: k.id,
                    child: Text(gfpaSlotHeaderName(l10n, k)),
                  ),
              ],
              onChanged: (id) => rack.setChordSource(instance.id, id),
            ),
          ),
        ],
      ),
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
