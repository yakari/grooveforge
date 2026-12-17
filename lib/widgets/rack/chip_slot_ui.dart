import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/chip_model.dart';
import '../../models/gfpa_plugin_instance.dart';
import '../../models/plugin_instance.dart';
import '../../services/rack_state.dart';
import '../../services/vst_host_service.dart';
import 'chip_presets.dart';
import 'chip_widgets.dart';
import 'slot_cc_bindings.dart';

/// Rack-slot body for Chip (`com.grooveforge.chip`): one channel of a
/// vintage sound chip, the way one instrument of a tracker is.
///
/// A screen sits on top (above the tabs on a phone): the chip and channel
/// in blocky letters, the starting sound, a scope of the wave, and a Try
/// button that holds a note. Below it, the cards every module shares:
///
/// * **Chip**: four cartridges named by part number, then the channel.
/// * **Sound**: only what the channel offers (duty cycle, noise mode, the
///   drawn wave, the AY's hardware envelope, the drum kit).
/// * **Play**: volume, vibrato, glide, sweep, and the tracker arpeggio.
/// * **Envelope** (fine): the 16 drawn steps of the volume.
/// * **Fidelity** (fine): polyphony, the original detuning and filter.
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
  /// a starting sound that sets twenty parameters sends them in one go.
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
            if (!_isKit) _envelopeCard(l10n),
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

  /// The chip's screen: names, starting sound, scope and Try.
  Widget _screen(AppLocalizations l10n, {required bool compact}) {
    final presets = chipPresets(l10n);
    final current = (widget.instance.state[kChipPresetKey] as num?)?.toInt() ?? 0;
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
            ),
          ),
          const SizedBox(height: 8),
          _screenControls(l10n, presets, current.clamp(0, presets.length - 1)),
        ],
      ),
    );
  }

  /// "2A03 · PULSE" in blocky letters.
  Widget _screenTitle(AppLocalizations l10n) {
    return Text(
      '${_model.label} · ${chipChannelName(l10n, _channel).toUpperCase()}',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: chipPixelStyle(_accent, 14),
    );
  }

  /// The starting-sound button and Try.
  Widget _screenControls(
    AppLocalizations l10n,
    List<ChipPreset> presets,
    int current,
  ) {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFFECECF3),
              side: const BorderSide(color: kChipBorder),
              minimumSize: const Size(0, 40),
              padding: const EdgeInsets.symmetric(horizontal: 10),
            ),
            onPressed: () => _applyPreset((current + 1) % presets.length),
            // Both texts give way on a narrow phone: the sound's name last.
            child: Row(
              children: [
                Flexible(
                  child: Text(l10n.chipStartingSound,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: kChipMuted, fontSize: 12)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: Text(
                    presets[current].name,
                    maxLines: 1,
                    textAlign: TextAlign.end,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                const Icon(Icons.chevron_right, size: 18),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),
        _tryButton(l10n),
      ],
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

  /// Applies starting sound [index]: its channel (the closest the chip
  /// has to the part it plays) and its playing settings.
  void _applyPreset(int index) {
    final preset = chipPresets(AppLocalizations.of(context)!)[index];
    widget.instance.state[kChipPresetKey] = index;
    final channel = preset.channelFor(_model);
    _write({
      'channel': channel.index.toDouble(),
      ...preset.values(channel),
    });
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

  /// The four chips, two by two on a phone.
  Widget _cartridges(AppLocalizations l10n, GFPanelMetrics m, double width) {
    final cols = m.wide && width >= 520 ? 4 : 2;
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
              onTap: () => _set('chip', model.index),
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
      _ => const [],
    };
  }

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
    ];
  }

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

  /// The fidelity controls; the kit has no pitch to bend or detune.
  List<Widget> _fidelityParts(AppLocalizations l10n, GFPanelMetrics m) {
    return [
      GFSegmentedChoice(
        label: l10n.chipPolyphony,
        options: [l10n.chipOneVoice, l10n.chipEightVoices],
        selectedIndex: _int('voices').clamp(0, 1),
        segmentHeight: m.segmentHeight,
        onChanged: (i) => _set('voices', i),
      ),
      if (!_isKit)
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
      if (!_isKit) GFHelpText(l10n.chipXenCaption, fontSize: m.labelFont),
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
