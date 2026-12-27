import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/chip_model.dart';
import '../../models/gfpa_plugin_instance.dart';
import '../../models/plugin_instance.dart';
import '../../services/looper_engine.dart';
import '../../services/rack_state.dart';
import '../../services/vst_host_service.dart';
import 'chip_presets.dart';
import 'chip_sid_widgets.dart';
import 'chip_widgets.dart';
import 'looper_labels.dart';
import 'slot_cc_bindings.dart';

part 'chip_slot_ui_sid.dart';

/// Rack-slot body for Chip (`com.grooveforge.chip`): one channel of a
/// vintage sound chip, the way one instrument of a tracker is.
///
/// A screen sits on top (above the tabs on a phone): the chip and channel
/// in blocky letters, the preset menu, a scope of the wave, and a Try
/// button that holds a note. Below it, the cards every module shares:
///
/// * **Chip**: six cartridges named by part number, then the channel.
/// * **Sound**: only what the channel offers (duty cycle, noise mode, the
///   drawn wave, the AY's hardware envelope, the drum kit, or an FM
///   chip's algorithm with its Brightness and Bite).
/// * **Play**: volume, vibrato, glide, sweep, and the tracker arpeggio.
/// * **Envelope** (fine): the 16 drawn steps of the volume; on an FM chip
///   the **Operators** card instead, each with its own envelope; on the
///   6581 its ADSR, and a **Filter** card (gf_chip_sid.c).
/// * **Fidelity** (fine): polyphony, the original detuning or DAC grain,
///   and the output filter.
/// * **MIDI controller** (fine).
///
/// Every setting is a parameter of assets/plugins/chip.gfpd, held by the
/// slot's [GFDescriptorPlugin] in [RackState]: writing one through
/// [_write] saves it with the project and sends it to the native chip.
class ChipSlotUI extends StatefulWidget {
  const ChipSlotUI({super.key, required this.instance});

  /// The rack slot.
  final GFpaPluginInstance instance;

  @override
  State<ChipSlotUI> createState() => _ChipSlotUIState();
}

class _ChipSlotUIState extends State<ChipSlotUI> {
  /// The live plugin and its change counter, from [RackState]; null while
  /// the slot initialises.
  GFDescriptorPlugin? _plugin;
  ValueNotifier<int>? _notifier;

  /// The note the Try button holds, or null.
  int? _tryNote;

  /// The operator the Operators card edits, 1-4, as the player picked it.
  int _opPicked = 1;

  @override
  void dispose() {
    _releaseTry();
    super.dispose();
  }

  // ── Parameters ────────────────────────────────────────────────────────────

  /// The descriptor parameter [id].
  GFDescriptorParameter _param(String id) =>
      _plugin!.descriptor.parameters.firstWhere((p) => p.id == id);

  /// The physical value of parameter [id] (the unit chip.gfpd gives it).
  double _value(String id) {
    final p = _param(id);
    return p.min + _plugin!.getParameter(p.paramId) * (p.max - p.min);
  }

  /// The integer value of a selector, switch or table point.
  int _int(String id) => _value(id).round();

  /// Whether switch [id] is on.
  bool _on(String id) => _value(id) >= 0.5;

  /// Writes every physical value of [values] then tells the rack once, so
  /// a preset that sets twenty parameters sends them in one go.
  void _write(Map<String, double> values) {
    final plugin = _plugin;
    if (plugin == null) return;
    for (final e in values.entries) {
      final p = _param(e.key);
      final span = p.max - p.min;
      plugin.setParameter(p.paramId, ((e.value - p.min) / span).clamp(0.0, 1.0));
    }
    _notifier!.value++; // → RackState saves and pushes to the native chip
  }

  /// Writes one value.
  void _set(String id, num value) => _write({id: value.toDouble()});

  // ── Derived state ─────────────────────────────────────────────────────────

  ChipModel get _model => ChipModel.at(_int('chip'));
  ChipChannel get _channel => _model.closest(ChipChannel.at(_int('channel')));
  Color get _accent => _model.color;
  List<int> get _wave => [for (var i = 0; i < 32; i++) _int('wave_$i')];
  List<int> get _env => [for (var i = 0; i < 16; i++) _int('env_$i')];
  bool get _isKit => _channel == ChipChannel.kit;
  bool get _ayEnvOn => _model == ChipModel.ay8910 && _on('ay_env');
  bool get _isFm => _channel == ChipChannel.fm;

  /// True when the YM2612's kit plays its drums as samples on the DAC.
  bool get _dacOn => _model == ChipModel.ym2612 && _isKit && _on('dac');

  /// The FM algorithm in use: the YM2612's 0-7, or the YM3812's link,
  /// read as the native chip reads it (1 is additive, anything else FM).
  int get _alg {
    final raw = _int('fm_alg');
    if (_model.operators == 2) return raw == 1 ? 1 : 0;
    return raw.clamp(0, 7);
  }

  /// The FM voice as the screen draws it.
  ChipFmShape get _fmShape {
    final ops = _model.operators;
    return ChipFmShape(
      algorithm: chipFmAlgorithms(_model)[_alg],
      ratios: [for (var k = 1; k <= ops; k++) _int('op${k}_ratio')],
      levels: [for (var k = 1; k <= ops; k++) _value('op${k}_level') / 100],
      waves: ops == 2 ? [_int('op1_wave'), _int('op2_wave')] : const [],
      bright: _value('fm_bright') / 100,
      bite: _value('fm_bite') / 100,
    );
  }

  // ── Try ───────────────────────────────────────────────────────────────────

  /// Holds a note on this Chip: a kick on the kit, a low note on a bass
  /// channel, a middle C otherwise.
  void _pressTry() {
    _releaseTry();
    final note = switch (_channel) {
      ChipChannel.kit => 36,
      ChipChannel.triangle || ChipChannel.wave => 45,
      _ => 60,
    };
    _tryNote = note;
    VstHostService.instance.riffNoteOn(widget.instance.id, note, 100);
    setState(() {});
  }

  /// Lets go of the Try note.
  void _releaseTry() {
    final note = _tryNote;
    if (note == null) return;
    _tryNote = null;
    VstHostService.instance.riffNoteOff(widget.instance.id, note);
    if (mounted) setState(() {});
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final rack = context.watch<RackState>();
    _plugin = rack.audioEffectInstanceForSlot(widget.instance.id);
    _notifier = rack.audioEffectParamNotifierForSlot(widget.instance.id);
    final notifier = _notifier;
    if (_plugin == null || notifier == null) return const _Loading();
    final l10n = AppLocalizations.of(context)!;
    // Rebuild on every parameter change, from the panel or a CC.
    return ValueListenableBuilder<int>(
      valueListenable: notifier,
      builder: (context, _, _) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 10),
        child: GFModulePanel(
          memoryKey: widget.instance,
          fineTuningLabel: l10n.gfpaPanelFineTuning,
          narrowHeader: (_) => _screen(l10n, compact: true),
          cards: [
            _screenCard(l10n),
            _chipCard(l10n),
            _soundCard(l10n),
            if (!_isKit) _playCard(l10n),
            if (_isFm) _operatorsCard(l10n),
            if (_isSid) _sidEnvelopeCard(l10n),
            if (_isSid) _sidFilterCard(l10n),
            if (!_isKit && !_isFm && !_isSid) _envelopeCard(l10n),
            _fidelityCard(l10n),
            if (_ccCard(l10n) case final cc?) cc,
          ],
        ),
      ),
    );
  }

  // ── Screen ────────────────────────────────────────────────────────────────

  /// The screen across a wide panel (a phone shows it above its tabs).
  GFPanelCard _screenCard(AppLocalizations l10n) => GFPanelCard(
        id: 'screen',
        title: _model.label,
        blocks: (m, width) => [
          if (m.wide)
            GFPanelBlock(
              minWidth: width * 0.8,
              builder: (context, _) => _screen(l10n, compact: false),
            ),
        ],
      );

  /// The chip's screen: names, preset, scope and Try.
  Widget _screen(AppLocalizations l10n, {required bool compact}) {
    final presets = chipPresets(l10n, _model);
    final current = _currentPreset(l10n, presets);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFF0B0B10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _accent.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _screenTitle(l10n),
          const SizedBox(height: 8),
          SizedBox(
            height: compact ? 54 : 70,
            child: ChipScope(
              channel: _channel,
              duty: _int('duty'),
              wave: _wave,
              accent: _accent,
              lit: _tryNote != null,
              fm: _isFm ? _fmShape : null,
              sid: _isSid ? _sidShape : null,
            ),
          ),
          const SizedBox(height: 8),
          _screenControls(l10n, presets, current),
        ],
      ),
    );
  }

  /// "2A03 · PULSE" in blocky letters; an FM chip adds its algorithm
  /// ("YM2612 · FM · ALGO 5", "YM3812 · FM · ADDITIVE"), the 6581 its
  /// waves and modulations ("6581 · VOICE · SAW · SYNC").
  Widget _screenTitle(AppLocalizations l10n) {
    final channel = chipChannelName(l10n, _channel).toUpperCase();
    final extra = _isSid ? _sidTitle(l10n) : '';
    final algo = _isSid
        ? (extra.isEmpty ? '' : ' · $extra'.toUpperCase())
        : _dacOn
            ? ' · ${l10n.chipDacTitle}'.toUpperCase()
            : !_isFm
            ? ''
            : ' · ${_model.operators == 2 ? _linkName(l10n, _alg) : l10n.chipFmAlgoShort(_alg + 1)}'
                .toUpperCase();
    return Text(
      '${_model.label} · $channel$algo',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: chipPixelStyle(_accent, 14),
    );
  }

  /// The preset last applied, if this chip lists it. A new slot plays
  /// the first preset's sound, so it shows that one; after a change of
  /// chip to one that does not list it, none is shown.
  ChipPreset? _currentPreset(AppLocalizations l10n, List<ChipPreset> presets) {
    final saved = widget.instance.state[kChipPresetKey];
    if (saved == null) return presets.first;
    if (saved is! String) return null; // an older project's list index
    return chipPresetById(l10n, _model, saved);
  }

  /// The preset menu and Try.
  Widget _screenControls(
    AppLocalizations l10n,
    List<ChipPreset> presets,
    ChipPreset? current,
  ) {
    final library = _libraryButton(l10n);
    return Row(
      children: [
        Expanded(child: _presetMenu(l10n, presets, current)),
        if (library != null) ...[const SizedBox(width: 4), library],
        const SizedBox(width: 8),
        _tryButton(l10n),
      ],
    );
  }

  /// The project's sound library, for a Chip module of the rack: load one
  /// of its sounds, or save this module's settings into it, so live
  /// playing and the sequencer share their sounds (spec section 10). Null
  /// on a sound track's own instance, which is the library's already, and
  /// where no looper is provided.
  Widget? _libraryButton(AppLocalizations l10n) {
    final looper = context.watch<LooperEngine?>();
    if (looper == null) return null;
    if (context.read<RackState>().isSoundVoice(widget.instance.id)) return null;
    final sounds = looper.sounds;
    return PopupMenuButton<String>(
      key: const ValueKey('chip-library'),
      tooltip: l10n.chipLibraryMenu,
      color: const Color(0xFF1B1B24),
      icon: const Icon(Icons.library_music, size: 20, color: kChipMuted),
      onSelected: (value) => _onLibrary(l10n, looper, value),
      itemBuilder: (_) => [
        PopupMenuItem<String>(
          enabled: false,
          height: 30,
          child: Text(
            sounds.isEmpty ? l10n.chipLibraryEmpty : l10n.chipLibraryLoad,
            style: const TextStyle(color: kChipMuted, fontSize: 12),
          ),
        ),
        for (final sound in sounds)
          PopupMenuItem<String>(value: 'load:${sound.id}', child: Text(sound.name)),
        const PopupMenuDivider(),
        PopupMenuItem<String>(value: 'save', child: Text(l10n.chipLibrarySave)),
      ],
    );
  }

  /// Runs the library menu's [value]: load a sound, or save this one.
  void _onLibrary(AppLocalizations l10n, LooperEngine looper, String value) {
    if (value == 'save') {
      final name = looperInstrumentName(l10n, widget.instance);
      looper.addSound(name, widget.instance.state);
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(l10n.chipLibrarySaved(name))),
      );
      return;
    }
    final sound = looper.soundById(value.substring('load:'.length));
    final plugin = _plugin;
    if (sound == null || plugin == null) return;
    // The preset's name is slot data the plugin knows nothing of: carry
    // it over by hand, then let the panel's usual path save the rest.
    final preset = sound.params[kChipPresetKey];
    if (preset == null) {
      widget.instance.state.remove(kChipPresetKey);
    } else {
      widget.instance.state[kChipPresetKey] = preset;
    }
    plugin.loadState(Map<String, dynamic>.from(sound.params));
    _notifier!.value++; // → RackState saves and pushes to the native chip
  }

  /// "Preset   Lead ▾": opens the whole list under its headings, so a
  /// preset is one pick away.
  Widget _presetMenu(
    AppLocalizations l10n,
    List<ChipPreset> presets,
    ChipPreset? current,
  ) {
    return PopupMenuButton<String>(
      tooltip: l10n.chipPresetLabel,
      initialValue: current?.id,
      color: const Color(0xFF1B1B24),
      position: PopupMenuPosition.under,
      // Wide enough for the longest names; a phone still gets its menu
      // inside the screen.
      constraints: const BoxConstraints(minWidth: 240, maxWidth: 300),
      onSelected: _applyPreset,
      itemBuilder: (context) => _presetEntries(l10n, presets, current),
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          border: Border.all(color: kChipBorder),
          borderRadius: BorderRadius.circular(6),
        ),
        // Both texts give way on a narrow phone: the preset's name last.
        child: Row(
          children: [
            Flexible(
              child: Text(l10n.chipPresetLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: kChipMuted, fontSize: 12)),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: Text(
                current?.name ?? l10n.chipPresetNone,
                maxLines: 1,
                textAlign: TextAlign.end,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFFECECF3),
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const Icon(Icons.arrow_drop_down, size: 20, color: kChipMuted),
          ],
        ),
      ),
    );
  }

  /// Holds a note while pressed.
  Widget _tryButton(AppLocalizations l10n) {
    final on = _tryNote != null;
    return Listener(
      onPointerDown: (_) => _pressTry(),
      onPointerUp: (_) => _releaseTry(),
      onPointerCancel: (_) => _releaseTry(),
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: on ? _accent : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: _accent),
        ),
        child: Text(
          l10n.chipTry,
          style: TextStyle(
            color: on ? const Color(0xFF0B0B10) : _accent,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  /// The menu's lines: each heading, then its presets, the current one
  /// ticked.
  List<PopupMenuEntry<String>> _presetEntries(
    AppLocalizations l10n,
    List<ChipPreset> presets,
    ChipPreset? current,
  ) {
    final entries = <PopupMenuEntry<String>>[];
    ChipPresetCategory? heading;
    for (final preset in presets) {
      if (preset.category != heading) {
        heading = preset.category;
        entries.add(_presetHeading(chipCategoryName(l10n, heading)));
      }
      entries.add(_presetItem(preset, preset.id == current?.id));
    }
    return entries;
  }

  /// A heading of the menu: small, muted, not pickable.
  PopupMenuEntry<String> _presetHeading(String text) => PopupMenuItem<String>(
        enabled: false,
        height: 30,
        child: Text(
          text.toUpperCase(),
          style: TextStyle(
            color: _accent.withValues(alpha: 0.8),
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 1.2,
          ),
        ),
      );

  /// One preset of the menu, ticked when [ticked].
  PopupMenuEntry<String> _presetItem(ChipPreset preset, bool ticked) =>
      PopupMenuItem<String>(
        value: preset.id,
        height: 40,
        child: Row(
          children: [
            SizedBox(
              width: 24,
              child: ticked ? Icon(Icons.check, size: 18, color: _accent) : null,
            ),
            Flexible(
              child: Text(
                preset.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: const Color(0xFFECECF3),
                  fontWeight: ticked ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
          ],
        ),
      );

  /// Applies preset [id]: its channel (the closest the chip has to the
  /// part it plays) and its playing settings.
  void _applyPreset(String id) {
    final preset = chipPresetById(AppLocalizations.of(context)!, _model, id);
    if (preset != null) _applyPresetOn(_model, preset);
  }

  /// Applies [preset] and selects [model].
  void _applyPresetOn(ChipModel model, ChipPreset preset) {
    widget.instance.state[kChipPresetKey] = preset.id;
    final channel = preset.channelFor(model);
    _write({
      'chip': model.index.toDouble(),
      'channel': channel.index.toDouble(),
      ...preset.values(channel, model),
    });
  }

  /// Picks [model]. Crossing between the families (the square-wave
  /// chips, the FM chips, the 6581) applies the new family's first
  /// preset, since none of the sound carries over; within a family the
  /// channel follows on its own.
  void _pickChip(ChipModel model) {
    if (model.isFm == _model.isFm && model.isSid == _model.isSid) {
      _set('chip', model.index);
      return;
    }
    _applyPresetOn(model, chipPresets(AppLocalizations.of(context)!, model).first);
  }

  // ── Chip ──────────────────────────────────────────────────────────────────

  /// The four cartridges, then the channels of the chosen chip.
  GFPanelCard _chipCard(AppLocalizations l10n) => GFPanelCard(
        id: 'chip',
        title: l10n.chipChipCard,
        blocks: (m, _) => [
          GFPanelBlock(
            minWidth: 420,
            builder: (context, width) => _parts(m, [
              _cartridges(l10n, m, width),
              GFHelpText(chipCaption(l10n, _model), fontSize: m.labelFont),
            ]),
          ),
          GFPanelBlock(
            index: 1,
            minWidth: 300,
            builder: (context, width) => _channelGrid(l10n, m, width),
          ),
        ],
      );

  /// The six chips, two by two on a phone.
  Widget _cartridges(AppLocalizations l10n, GFPanelMetrics m, double width) {
    final cols = m.wide && width >= 760 ? 6 : (m.wide && width >= 520 ? 3 : 2);
    final cell = ((width - 6 * (cols - 1)) / cols).floorToDouble();
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final model in ChipModel.values)
          SizedBox(
            width: cell,
            child: ChipCartridge(
              model: model,
              subtitle: chipSubtitle(l10n, model),
              selected: model == _model,
              minHeight: m.padHeight + 32,
              onTap: () => _pickChip(model),
            ),
          ),
      ],
    );
  }

  /// The chosen chip's channels.
  Widget _channelGrid(AppLocalizations l10n, GFPanelMetrics m, double width) {
    final channels = _model.channels;
    return ChipChoiceGrid(
      label: l10n.chipChannel,
      options: [for (final c in channels) (chipChannelName(l10n, c), null)],
      selected: channels.indexOf(_channel),
      columns: channels.length,
      width: width,
      cellHeight: m.segmentHeight,
      accent: _accent,
      onChanged: (i) => _set('channel', channels[i].index),
    );
  }

  // ── Sound ─────────────────────────────────────────────────────────────────

  /// What the channel offers.
  GFPanelCard _soundCard(AppLocalizations l10n) => GFPanelCard(
        id: 'sound',
        title: l10n.chipSoundCard,
        blocks: (m, _) => [
          if (_isSid)
            ..._sidSoundBlocks(l10n, m)
          else
            GFPanelBlock(
              minWidth: 380,
              builder: (context, width) => _parts(m, [
                ..._soundParts(l10n, m, width),
                GFHelpText(chipChannelCaption(l10n, _channel),
                    fontSize: m.labelFont),
              ]),
            ),
          if (_model == ChipModel.ay8910 && _channel.isTonal)
            GFPanelBlock(
              index: 1,
              minWidth: 300,
              builder: (context, _) => _parts(m, _ayParts(l10n, m)),
            ),
        ],
      );

  /// The controls of the channel's own sound.
  List<Widget> _soundParts(AppLocalizations l10n, GFPanelMetrics m, double width) {
    return switch (_channel) {
      ChipChannel.pulse => [_dutyChoice(l10n, m)],
      ChipChannel.noise => _noiseParts(l10n, m),
      ChipChannel.wave => _waveParts(l10n, m),
      ChipChannel.kit => _kitParts(l10n, m, width),
      ChipChannel.fm => _fmParts(l10n, m, width),
      _ => const [],
    };
  }

  /// The FM algorithm as diagrams, then Brightness and Bite.
  List<Widget> _fmParts(AppLocalizations l10n, GFPanelMetrics m, double width) {
    final two = _model.operators == 2;
    final algos = chipFmAlgorithms(_model);
    final names = [
      for (var i = 0; i < algos.length; i++)
        two ? _linkName(l10n, i) : '${i + 1}',
    ];
    return [
      ChipAlgorithmPicker(
        label: two ? l10n.chipFmLink : l10n.chipFmAlgorithm,
        algorithms: algos,
        operators: _model.operators,
        selected: _alg,
        names: names,
        semanticNames: [
          for (var i = 0; i < algos.length; i++)
            two ? names[i] : l10n.chipFmAlgo(i + 1),
        ],
        width: width,
        cellHeight: m.padHeight + 30,
        accent: _accent,
        onChanged: (i) => _set('fm_alg', i),
      ),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _percent(m, 'fm_bright', l10n.chipFmBright, l10n),
          _percent(m, 'fm_bite', l10n.chipFmBite, l10n),
        ],
      ),
      GFHelpText(l10n.chipFmSoundCaption, fontSize: m.labelFont),
    ];
  }

  /// The YM3812's two links: FM (1 modulates 2) or additive.
  static String _linkName(AppLocalizations l10n, int i) =>
      i == 0 ? l10n.chipFmModulates : l10n.chipFmAdditive;

  /// The four duty cycles of a pulse.
  Widget _dutyChoice(AppLocalizations l10n, GFPanelMetrics m) =>
      GFSegmentedChoice(
        label: l10n.chipDuty,
        options: const ['12.5 %', '25 %', '50 %', '75 %'],
        selectedIndex: _int('duty').clamp(0, 3),
        segmentHeight: m.segmentHeight,
        onChanged: (i) => _set('duty', i),
      );

  /// Long or short noise (white or periodic on the SN76489; the AY has one
  /// noise only).
  List<Widget> _noiseParts(AppLocalizations l10n, GFPanelMetrics m) {
    final sn = _model == ChipModel.sn76489;
    return [
      if (_model != ChipModel.ay8910)
        GFSegmentedChoice(
          label: l10n.chipNoiseMode,
          options: sn
              ? [l10n.chipNoiseWhite, l10n.chipNoisePeriodic]
              : [l10n.chipNoiseLong, l10n.chipNoiseShort],
          selectedIndex: _int('noise_mode').clamp(0, 1),
          segmentHeight: m.segmentHeight,
          onChanged: (i) => _set('noise_mode', i),
        ),
      GFHelpText(l10n.chipNoiseKeyCaption, fontSize: m.labelFont),
    ];
  }

  /// The drawn wave and the shapes to start from.
  List<Widget> _waveParts(AppLocalizations l10n, GFPanelMetrics m) {
    final names = [
      l10n.chipWaveSine,
      l10n.chipWaveSaw,
      l10n.chipWaveSquare,
      l10n.chipWaveOrgan,
    ];
    return [
      Text(l10n.chipWaveDraw,
          style: TextStyle(color: kChipMuted, fontSize: m.labelFont)),
      ChipStepEditor(
        values: _wave,
        accent: _accent,
        height: m.wide ? 110 : 96,
        semanticLabel: l10n.chipWaveDraw,
        onChanged: (i, v) => _set('wave_$i', v),
      ),
      GFSegmentedChoice(
        label: l10n.chipStartFrom,
        options: names,
        selectedIndex: -1,
        segmentHeight: m.segmentHeight,
        onChanged: (i) => _write({
          for (final (k, v) in chipWaveShape(i).indexed) 'wave_$k': v.toDouble(),
        }),
      ),
    ];
  }

  /// The AY's hardware envelope.
  List<Widget> _ayParts(AppLocalizations l10n, GFPanelMetrics m) {
    final on = _on('ay_env');
    return [
      GFPadToggle(
        value: on,
        label: l10n.chipAyEnv,
        caption: l10n.chipAyEnvCaption,
        minHeight: m.padHeight,
        accent: _accent,
        onChanged: (v) => _set('ay_env', v ? 1 : 0),
      ),
      if (on) ...[
        GFSegmentedChoice(
          label: l10n.chipAyShape,
          options: [
            l10n.chipAyFall,
            l10n.chipAyRise,
            l10n.chipAySaw,
            l10n.chipAyTriangle,
          ],
          selectedIndex: _int('ay_shape').clamp(0, 3),
          segmentHeight: m.segmentHeight,
          onChanged: (i) => _set('ay_shape', i),
        ),
        GFPadToggle(
          value: _on('ay_follow'),
          label: l10n.chipAyFollow,
          caption: l10n.chipAyFollowCaption,
          minHeight: m.padHeight,
          accent: _accent,
          onChanged: (v) => _set('ay_follow', v ? 1 : 0),
        ),
      ],
    ];
  }

  /// The kit: six pads that play its main sounds, and its pitch.
  List<Widget> _kitParts(AppLocalizations l10n, GFPanelMetrics m, double width) {
    final pads = chipKitPads(l10n);
    final cols = m.wide ? 3 : 2;
    final cell = ((width - 6 * (cols - 1)) / cols).floorToDouble();
    return [
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final (name, note) in pads)
            SizedBox(width: cell, child: _kitPad(name, note, m)),
        ],
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: _knob(
          m,
          id: 'kit_pitch',
          label: l10n.chipKitPitch,
          text: _signed(l10n, _value('kit_pitch')),
          origin: 0.5,
        ),
      ),
      if (_model == ChipModel.ym2612) ..._dacParts(l10n, m),
    ];
  }

  /// The YM2612's sampled drums: FM or samples, then the samples' kit and
  /// the rate the DAC plays them at.
  List<Widget> _dacParts(AppLocalizations l10n, GFPanelMetrics m) => [
        GFSegmentedChoice(
          label: l10n.chipDacSounds,
          options: [l10n.chipDacSoundsFm, l10n.chipDacSoundsSamples],
          selectedIndex: _on('dac') ? 1 : 0,
          segmentHeight: m.segmentHeight,
          onChanged: (i) => _set('dac', i),
        ),
        if (_dacOn) ...[
          GFHelpText(l10n.chipDacCaption, fontSize: m.labelFont),
          GFSegmentedChoice(
            label: l10n.chipDacKit,
            options: [
              l10n.chipDacKitRock,
              l10n.chipDacKitElectro,
              l10n.chipDacKitHeavy,
            ],
            selectedIndex: _int('dac_kit').clamp(0, 2),
            segmentHeight: m.segmentHeight,
            onChanged: (i) => _set('dac_kit', i),
          ),
          GFSegmentedChoice(
            label: l10n.chipDacRate,
            options: [
              for (final k in const [8.0, 13.0, 17.0, 26.0]) l10n.chipKhz(k),
            ],
            selectedIndex: _int('dac_rate').clamp(0, 3),
            segmentHeight: m.segmentHeight,
            onChanged: (i) => _set('dac_rate', i),
          ),
          GFHelpText(l10n.chipDacRateCaption, fontSize: m.labelFont),
        ],
      ];

  /// A drum pad: plays [note] on this Chip while pressed.
  Widget _kitPad(String name, int note, GFPanelMetrics m) {
    final id = widget.instance.id;
    return Listener(
      onPointerDown: (_) => VstHostService.instance.riffNoteOn(id, note, 110),
      onPointerUp: (_) => VstHostService.instance.riffNoteOff(id, note),
      child: Container(
        constraints: BoxConstraints(minHeight: m.padHeight + 8),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: kChipCell,
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: _accent.withValues(alpha: 0.6)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: Color(0xFFECECF3), fontWeight: FontWeight.w600)),
            Text(chipNoteName(note),
                style: const TextStyle(color: kChipMuted, fontSize: 10)),
          ],
        ),
      ),
    );
  }

  // ── Play ──────────────────────────────────────────────────────────────────

  /// Volume, vibrato, the arpeggio, glide and sweep, then the chord.
  GFPanelCard _playCard(AppLocalizations l10n) => GFPanelCard(
        id: 'play',
        title: l10n.chipPlayCard,
        blocks: (m, _) => [
          GFPanelBlock(
            minWidth: 360,
            builder: (context, _) => _parts(m, [
              Row(
                children: [
                  _percent(m, 'volume', l10n.chipVolume, l10n),
                  const SizedBox(width: 8),
                  _percent(m, 'vibrato', l10n.chipVibrato, l10n),
                  const SizedBox(width: 12),
                  Expanded(child: _arpPad(l10n, m)),
                ],
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _glideKnob(l10n, m),
                  _sweepKnob(l10n, m),
                ],
              ),
              if (_isFm)
                GFHelpText(l10n.chipFmVibratoCaption, fontSize: m.labelFont),
            ]),
          ),
          if (_on('arp'))
            GFPanelBlock(
              index: 1,
              minWidth: 320,
              builder: (context, width) => _parts(m, _arpParts(l10n, m, width)),
            ),
        ],
      );

  /// The arpeggio's switch.
  Widget _arpPad(AppLocalizations l10n, GFPanelMetrics m) => GFPadToggle(
        value: _on('arp'),
        label: l10n.chipArp,
        caption: l10n.chipArpCaption,
        minHeight: m.padHeight,
        accent: _accent,
        onChanged: (v) => _set('arp', v ? 1 : 0),
      );

  /// The arpeggio's chord grid, the held-notes sentence and the cadence.
  List<Widget> _arpParts(AppLocalizations l10n, GFPanelMetrics m, double width) {
    final chord = _int('arp_chord').clamp(0, kChipArpChords.length - 1);
    final names = chipChordNames(l10n);
    return [
      ChipChoiceGrid(
        label: l10n.chipArpChord,
        options: [
          for (var i = 0; i < names.length; i++)
            (
              names[i],
              i == kChipArpHeldChord
                  ? l10n.stilettoChordHeldSub
                  : kChipArpChords[i].join(' ')
            ),
        ],
        selected: chord,
        columns: 3,
        width: width,
        cellHeight: m.padHeight,
        accent: _accent,
        onChanged: (i) => _set('arp_chord', i),
      ),
      if (chord == kChipArpHeldChord)
        GFHelpText(l10n.chipArpHeldCaption, fontSize: m.labelFont),
      _cadenceChoice(l10n, m),
    ];
  }

  /// 50 or 60 frames a second.
  Widget _cadenceChoice(AppLocalizations l10n, GFPanelMetrics m) =>
      GFSegmentedChoice(
        label: l10n.stilettoCadence,
        options: [l10n.stilettoCadencePal, l10n.stilettoCadenceNtsc],
        selectedIndex: _int('tick_rate').clamp(0, 1),
        segmentHeight: m.segmentHeight,
        onChanged: (i) => _set('tick_rate', i),
      );

  /// Glide, shown in milliseconds.
  Widget _glideKnob(AppLocalizations l10n, GFPanelMetrics m) {
    final v = _value('glide');
    return _knob(
      m,
      id: 'glide',
      label: l10n.chipGlide,
      text: v < 0.5 ? l10n.vocoderOff : l10n.chipMs((v * 3).round()),
    );
  }

  /// Sweep: down to the left, up to the right.
  Widget _sweepKnob(AppLocalizations l10n, GFPanelMetrics m) {
    final v = _value('sweep');
    final pct = '${v.abs().round()} %';
    final text = v.abs() < 2
        ? l10n.vocoderOff
        : (v < 0 ? l10n.chipSweepDown(pct) : l10n.chipSweepUp(pct));
    return _knob(m, id: 'sweep', label: l10n.chipSweep, text: text, origin: 0.5);
  }

  // ── Envelope ──────────────────────────────────────────────────────────────

  /// The 16 drawn steps of the volume, their presets and the loop.
  GFPanelCard _envelopeCard(AppLocalizations l10n) => GFPanelCard(
        id: 'envelope',
        title: l10n.chipEnvelopeCard,
        zone: GFPanelZone.fine,
        blocks: (m, _) => [
          GFPanelBlock(
            minWidth: 380,
            builder: (context, _) => _parts(m, _envelopeParts(l10n, m)),
          ),
        ],
      );

  /// The envelope editor, its presets and the loop switch.
  List<Widget> _envelopeParts(AppLocalizations l10n, GFPanelMetrics m) {
    return [
      if (_ayEnvOn) GFHelpText(l10n.chipEnvAyCaption, fontSize: m.labelFont),
      Text(l10n.chipEnvDraw,
          style: TextStyle(color: kChipMuted, fontSize: m.labelFont)),
      ChipStepEditor(
        values: _env,
        accent: _ayEnvOn ? kChipBorder : _accent,
        height: m.wide ? 96 : 84,
        semanticLabel: l10n.chipEnvDraw,
        onChanged: (i, v) => _set('env_$i', v),
      ),
      GFSegmentedChoice(
        label: l10n.chipStartFrom,
        options: [
          l10n.chipEnvHeld,
          l10n.chipEnvPluck,
          l10n.chipEnvEcho,
          l10n.chipEnvSwell,
        ],
        selectedIndex: -1,
        segmentHeight: m.segmentHeight,
        onChanged: (i) => _write({
          for (final (k, v) in chipEnvShape(i).indexed) 'env_$k': v.toDouble(),
        }),
      ),
      GFPadToggle(
        value: _on('env_loop'),
        label: l10n.chipEnvLoop,
        caption: l10n.chipEnvLoopCaption,
        minHeight: m.padHeight,
        accent: _accent,
        onChanged: (v) => _set('env_loop', v ? 1 : 0),
      ),
    ];
  }

  // ── Operators ─────────────────────────────────────────────────────────────

  /// The Operators card, one operator at a time: which operator to edit
  /// and every envelope on one graph; the edited operator's settings; the
  /// chip's LFO, which the whole voice shares.
  GFPanelCard _operatorsCard(AppLocalizations l10n) => GFPanelCard(
        id: 'operators',
        title: l10n.chipOperatorsCard,
        zone: GFPanelZone.fine,
        blocks: (m, _) => [
          GFPanelBlock(
            index: 0,
            minWidth: 360,
            builder: (context, _) => _parts(m, _graphParts(l10n, m)),
          ),
          GFPanelBlock(
            index: 1,
            minWidth: _model.operators == 4 ? 420 : 340,
            builder: (context, width) =>
                _parts(m, _operatorParts(l10n, m, _op, width)),
          ),
          GFPanelBlock(
            index: 2,
            minWidth: 300,
            builder: (context, _) => _parts(m, _lfoParts(l10n, m)),
          ),
        ],
      );

  /// The operator being edited, clamped to the chip's operators (a
  /// YM3812 has two, so operator 4 of a YM2612 becomes its operator 2).
  int get _op => _opPicked.clamp(1, _model.operators);

  /// The operator picker, the envelope graph and what the new settings
  /// mean.
  List<Widget> _graphParts(AppLocalizations l10n, GFPanelMetrics m) {
    final ops = _model.operators;
    return [
      GFSegmentedChoice(
        label: l10n.chipOpToEdit,
        options: [for (var k = 1; k <= ops; k++) l10n.chipOpShort(k)],
        selectedIndex: _op - 1,
        segmentHeight: m.segmentHeight,
        onChanged: (i) => setState(() => _opPicked = i + 1),
      ),
      ChipEnvelopeGraph(
        envelopes: [for (var k = 1; k <= ops; k++) _opEnvelope(k)],
        selected: _op - 1,
        accent: _accent,
        heldLabel: l10n.chipOpGraphHeld,
        releasedLabel: l10n.chipOpGraphReleased,
        height: m.wide ? 104 : 88,
      ),
      GFHelpText(
        ops == 4 ? l10n.chipOpGraphCaption4 : l10n.chipOpGraphCaption2,
        fontSize: m.labelFont,
      ),
    ];
  }

  /// Operator [k]'s envelope as the graph draws it.
  ChipOpEnvelope _opEnvelope(int k) => ChipOpEnvelope(
        attack: _value('op${k}_attack') / 100,
        decay: _value('op${k}_decay') / 100,
        sustain: _value('op${k}_sustain') / 100,
        release: _value('op${k}_release') / 100,
        fade: _value('op${k}_fade') / 100,
        fadeAtReleaseSpeed: _model.operators == 2,
      );

  /// Operator [k]: whether it is heard, its ratio, detune and level, its
  /// envelope, key tracking, its wave and fade on the YM3812, tremolo.
  List<Widget> _operatorParts(
    AppLocalizations l10n,
    GFPanelMetrics m,
    int k,
    double width,
  ) {
    final four = _model.operators == 4;
    return [
      _operatorHeader(l10n, m, k),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _ratioKnob(l10n, m, k),
          if (four) _detuneKnob(l10n, m, k),
          _opPercent(m, k, 'level', l10n.chipOpLevel, l10n),
        ],
      ),
      ..._envelopeRows(m, width, [
        _opTime(m, k, 'attack', l10n.chipOpAttack, l10n),
        _opTime(m, k, 'decay', l10n.chipOpDecay, l10n),
        _opPercent(m, k, 'sustain', l10n.chipOpSustain, l10n),
        if (four) _fadeKnob(l10n, m, k),
        _opTime(m, k, 'release', l10n.chipOpRelease, l10n),
      ]),
      GFSegmentedChoice(
        label: l10n.chipOpKeys,
        options: [
          l10n.chipOpKeysNone,
          l10n.chipOpKeysLight,
          l10n.chipOpKeysMedium,
          l10n.chipOpKeysStrong,
        ],
        selectedIndex: _int('op${k}_keys').clamp(0, 3),
        segmentHeight: m.segmentHeight,
        onChanged: (i) => _set('op${k}_keys', i),
      ),
      if (!four) ..._twoOpParts(l10n, m, k),
      GFPadToggle(
        value: _on('op${k}_trem'),
        label: l10n.chipOpTremolo,
        caption: l10n.chipOpTremoloCaption,
        minHeight: m.padHeight,
        accent: _accent,
        onChanged: (v) => _set('op${k}_trem', v ? 1 : 0),
      ),
    ];
  }

  /// "Operator k · carrier" in the chip's colour, or "· modulator".
  Widget _operatorHeader(AppLocalizations l10n, GFPanelMetrics m, int k) {
    final carrier = chipFmAlgorithms(_model)[_alg].carriers.contains(k);
    return Text(
      carrier ? l10n.chipOperatorCarrier(k) : l10n.chipOperatorModulator(k),
      style: TextStyle(
        color: carrier ? _accent : const Color(0xFFE2E2EA),
        fontWeight: FontWeight.w600,
        fontSize: m.labelFont + 1,
      ),
    );
  }

  /// The YM3812's own operator settings: its four waves, and its only
  /// second decay, a switch that runs at the release speed.
  List<Widget> _twoOpParts(AppLocalizations l10n, GFPanelMetrics m, int k) => [
        GFSegmentedChoice(
          label: l10n.chipOpWave,
          options: [
            l10n.chipWaveSine,
            l10n.chipOpWaveHalf,
            l10n.chipOpWaveAbs,
            l10n.chipOpWaveQuarter,
          ],
          selectedIndex: _int('op${k}_wave').clamp(0, 3),
          segmentHeight: m.segmentHeight,
          onChanged: (i) => _set('op${k}_wave', i),
        ),
        GFPadToggle(
          value: _value('op${k}_fade') >= 0.5,
          label: l10n.chipOpFadesHeld,
          caption: l10n.chipOpFadesHeldCaption,
          minHeight: m.padHeight,
          accent: _accent,
          onChanged: (v) => _set('op${k}_fade', v ? 100 : 0),
        ),
      ];

  /// The chip's LFO: speed and tremolo depth on the YM2612; the YM3812's
  /// speed is fixed, so only a light or deep depth.
  List<Widget> _lfoParts(AppLocalizations l10n, GFPanelMetrics m) {
    final title = Text(
      l10n.chipLfoTitle,
      style: TextStyle(
        color: const Color(0xFFE2E2EA),
        fontWeight: FontWeight.w600,
        fontSize: m.labelFont + 1,
      ),
    );
    if (_model.operators == 2) {
      return [
        title,
        GFSegmentedChoice(
          label: l10n.chipLfoDepth,
          options: [l10n.chipLfoLight, l10n.chipLfoDeep],
          selectedIndex: _value('fm_trem') >= 50 ? 1 : 0,
          segmentHeight: m.segmentHeight,
          onChanged: (i) => _set('fm_trem', i == 1 ? 100 : 0),
        ),
        GFHelpText(l10n.chipLfoFixedCaption, fontSize: m.labelFont),
      ];
    }
    return [
      title,
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _knob(
            m,
            id: 'fm_lfo',
            label: l10n.chipLfoSpeed,
            text: l10n.chipLfoHz(_kLfoHz[_int('fm_lfo').clamp(0, 7)]),
          ),
          _percent(m, 'fm_trem', l10n.chipLfoTremolo, l10n),
        ],
      ),
      GFHelpText(l10n.chipLfoCaption, fontSize: m.labelFont),
    ];
  }

  /// The YM2612's eight LFO speeds, in Hz, as its datasheet lists them.
  static const List<double> _kLfoHz = [
    3.98, 5.56, 6.02, 6.37, 6.88, 9.63, 48.1, 72.2,
  ];

  /// An operator's envelope knobs: one row when they fit across the
  /// block's [width]; else rows of two, or three then two for the
  /// YM2612's five.
  static List<Widget> _envelopeRows(
    GFPanelMetrics m,
    double width,
    List<Widget> knobs,
  ) {
    Widget row(List<Widget> c) =>
        Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: c);
    // A knob takes about one and a half times its dial, with its label.
    if (width >= knobs.length * m.knob * 1.6) return [row(knobs)];
    final split = knobs.length > 4 ? 3 : 2;
    return [row(knobs.sublist(0, split)), row(knobs.sublist(split))];
  }

  /// The detune, −3 to +3: a hair flat or sharp of the note.
  Widget _detuneKnob(AppLocalizations l10n, GFPanelMetrics m, int k) {
    final d = _int('op${k}_detune');
    final text = d == 0 ? '0' : (d > 0 ? '+$d' : '−${-d}');
    return _knob(
      m,
      id: 'op${k}_detune',
      label: l10n.chipOpDetune,
      text: text,
      origin: 0.5,
    );
  }

  /// The YM2612's second decay: "Held" at zero, else how fast it fades.
  Widget _fadeKnob(AppLocalizations l10n, GFPanelMetrics m, int k) {
    final v = _value('op${k}_fade');
    return _knob(
      m,
      id: 'op${k}_fade',
      label: l10n.chipOpFade,
      text: v < 0.5 ? l10n.chipOpHeld : '${v.round()} %',
    );
  }

  /// The ratio: "× 0.5" at 0, "× n" above.
  Widget _ratioKnob(AppLocalizations l10n, GFPanelMetrics m, int k) {
    final r = _int('op${k}_ratio');
    return _knob(
      m,
      id: 'op${k}_ratio',
      label: l10n.chipOpRatio,
      text: r == 0 ? l10n.chipOpRatioHalf : '× $r',
    );
  }

  /// A 0-100 % setting of operator [k].
  Widget _opPercent(
    GFPanelMetrics m,
    int k,
    String field,
    String label,
    AppLocalizations l10n,
  ) {
    final id = 'op${k}_$field';
    return _knob(m, id: id, label: label, text: '${_value(id).round()} %');
  }

  /// A time of operator [k]'s envelope, 0-100 % of the chip's range:
  /// "Instant" at zero.
  Widget _opTime(
    GFPanelMetrics m,
    int k,
    String field,
    String label,
    AppLocalizations l10n,
  ) {
    final id = 'op${k}_$field';
    final v = _value(id);
    return _knob(
      m,
      id: id,
      label: label,
      text: v < 0.5 ? l10n.chipOpInstant : '${v.round()} %',
    );
  }

  // ── Fidelity ──────────────────────────────────────────────────────────────

  /// Polyphony, the original detuning and filter, the bend range.
  GFPanelCard _fidelityCard(AppLocalizations l10n) => GFPanelCard(
        id: 'fidelity',
        title: l10n.chipFidelityCard,
        zone: GFPanelZone.fine,
        blocks: (m, _) => [
          GFPanelBlock(
            minWidth: 340,
            builder: (context, _) => _parts(m, _fidelityParts(l10n, m)),
          ),
        ],
      );

  /// The fidelity controls; the kit has no pitch to bend or detune. An FM
  /// chip's pitch is already its own (F-numbers), so it has no detuning
  /// switch; the YM2612 has its DAC grain instead.
  List<Widget> _fidelityParts(AppLocalizations l10n, GFPanelMetrics m) {
    final fmChip = _model.isFm;
    final voices = _model.maxVoices;
    return [
      if (_model.isSid) ..._sidFidelityParts(l10n, m),
      // With the DAC on, the kit's polyphony is the sound driver's: how
      // many samples it mixes.
      if (_dacOn) ...[
        GFSegmentedChoice(
          label: l10n.chipDacMix,
          options: [l10n.chipDacMixOne, l10n.chipDacMixThree],
          selectedIndex: _int('dac_mix').clamp(0, 1),
          segmentHeight: m.segmentHeight,
          onChanged: (i) => _set('dac_mix', i),
        ),
        GFHelpText(l10n.chipDacMixCaption, fontSize: m.labelFont),
      ] else
      GFSegmentedChoice(
        label: l10n.chipPolyphony,
        options: fmChip
            ? [l10n.chipOneChannel, l10n.chipWholeChip(voices)]
            : [l10n.chipOneVoice, l10n.chipEightVoices],
        selectedIndex: _int('voices').clamp(0, 1),
        segmentHeight: m.segmentHeight,
        onChanged: (i) => _set('voices', i),
      ),
      if (fmChip && !_dacOn)
        GFHelpText(l10n.chipFmVoicesCaption(voices), fontSize: m.labelFont),
      if (_model == ChipModel.ym2612)
        GFPadToggle(
          value: _on('fm_grain'),
          label: l10n.chipFmGrain,
          caption: l10n.chipFmGrainCaption,
          minHeight: m.padHeight,
          accent: _accent,
          onChanged: (v) => _set('fm_grain', v ? 1 : 0),
        ),
      if (!_isKit && !fmChip && !_model.isSid)
        GFPadToggle(
          value: _on('authentic'),
          label: l10n.chipAuthentic,
          caption: l10n.chipAuthenticCaption,
          minHeight: m.padHeight,
          accent: _accent,
          onChanged: (v) => _set('authentic', v ? 1 : 0),
        ),
      GFPadToggle(
        value: _on('out_filter'),
        label: l10n.chipOutFilter,
        caption: l10n.chipOutFilterCaption,
        minHeight: m.padHeight,
        accent: _accent,
        onChanged: (v) => _set('out_filter', v ? 1 : 0),
      ),
      if (!_isKit)
        Align(
          alignment: Alignment.centerLeft,
          child: _knob(
            m,
            id: 'bend_range',
            label: l10n.chipBendRange,
            text: l10n.chipSemitones('${_int('bend_range')}'),
          ),
        ),
      if (!_isKit)
        GFHelpText(fmChip ? l10n.chipFmXenCaption : l10n.chipXenCaption,
            fontSize: m.labelFont),
    ];
  }

  // ── MIDI controller ───────────────────────────────────────────────────────

  /// The Chip's CCs, named as the panel names them.
  GFPanelCard? _ccCard(AppLocalizations l10n) => slotCcCard(
        slotId: widget.instance.id,
        registryId: widget.instance.pluginId,
        slotName: widget.instance.shownName,
        title: l10n.ccCardTitle,
        caption: l10n.ccCardCaption,
        labels: {
          'chip': l10n.chipCcChip,
          'channel': l10n.chipCcChannel,
          'duty': l10n.chipCcDuty,
          'arp': l10n.chipCcArp,
          'arp_chord': l10n.chipCcChord,
          'sweep': l10n.chipSweep,
          'vibrato': l10n.chipVibrato,
          'volume': l10n.chipVolume,
          'fm_alg': l10n.chipCcAlgorithm,
          'fm_bright': l10n.chipFmBright,
          'fm_bite': l10n.chipFmBite,
          'sid_cutoff': l10n.chipSidCutoff,
          'sid_res': l10n.chipSidRes,
          'sid_pw': l10n.chipSidPw,
        },
      );

  // ── Building blocks ───────────────────────────────────────────────────────

  /// A knob over parameter [id]'s whole range, showing [text]; [origin] is
  /// where its arc starts (0.5 for a parameter centred on zero).
  Widget _knob(
    GFPanelMetrics m, {
    required String id,
    required String label,
    required String text,
    double origin = 0,
  }) {
    final p = _param(id);
    return RotaryKnob(
      value: _value(id),
      min: p.min,
      max: p.max,
      label: label,
      valueLabel: text,
      arcOrigin: origin,
      size: m.knob,
      labelFontSize: m.labelFont,
      valueFontSize: m.valueFont,
      zoomOnDrag: m.compact,
      onChanged: (v) => _set(id, v),
    );
  }

  /// A 0-100 % knob, "Off" at zero.
  Widget _percent(GFPanelMetrics m, String id, String label, AppLocalizations l10n) {
    final v = _value(id);
    return _knob(
      m,
      id: id,
      label: label,
      text: v < 0.5 ? l10n.vocoderOff : '${v.round()} %',
    );
  }

  /// "+3 st", "−5 st", "0".
  static String _signed(AppLocalizations l10n, double v) {
    final r = v.round();
    if (r == 0) return '0';
    final sign = r > 0 ? '+' : '−';
    return l10n.chipSemitones('$sign${math.max(r, -r)}');
  }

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

/// Shown while the slot's plugin initialises.
class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => const Padding(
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
