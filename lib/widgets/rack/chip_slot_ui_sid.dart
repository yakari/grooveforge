part of 'chip_slot_ui.dart';

/// The 6581's own cards and controls on the Chip panel: its waves and
/// their modulations on the Sound card, its ADSR and its filter as fine
/// tuning cards, and its model on the Fidelity card. Everything reads and
/// writes the slot's sid_* parameters through [_ChipSlotUIState._write],
/// so the native chip and the saved project follow.
extension _ChipSidPanel on _ChipSlotUIState {
  /// Whether the slot plays the 6581's voice channel.
  bool get _isSid => _channel == ChipChannel.voice;

  /// The 6581 voice as the screen draws it.
  ChipSidShape get _sidShape => ChipSidShape(
        tri: _on('sid_tri'),
        saw: _on('sid_saw'),
        pulse: _on('sid_pulse'),
        noise: _on('sid_noise'),
        pw: _value('sid_pw') / 100,
        sync: _on('sid_sync'),
        ring: _on('sid_ring'),
        semis: _int('sid_semis'),
        lowPass: _on('sid_lp'),
        bandPass: _on('sid_bp'),
        highPass: _on('sid_hp'),
        cutoff: _value('sid_cutoff') / 100,
        resonance: _value('sid_res') / 100,
        is8580: _int('sid_model') == 1,
      );

  /// "TRI+SAW · SYNC" for the screen title: the waves switched on and the
  /// modulations, or nothing when no wave is on.
  String _sidTitle(AppLocalizations l10n) {
    final waves = [
      if (_on('sid_tri')) l10n.chipSidTri,
      if (_on('sid_saw')) l10n.chipSidSaw,
      if (_on('sid_pulse')) l10n.chipSidPulse,
      if (_on('sid_noise')) l10n.chipSidNoise,
    ];
    final mods = [
      if (_on('sid_sync')) l10n.chipSidSync,
      if (_on('sid_ring')) l10n.chipSidRing,
    ];
    return [if (waves.isNotEmpty) waves.join('+'), ...mods].join(' · ');
  }

  // ── Sound ─────────────────────────────────────────────────────────────────

  /// The Sound card's blocks for the 6581: its waves, then sync and ring.
  List<GFPanelBlock> _sidSoundBlocks(AppLocalizations l10n, GFPanelMetrics m) => [
        GFPanelBlock(
          minWidth: 380,
          builder: (context, width) => _ChipSlotUIState._parts(m, _sidWaveParts(l10n, m, width)),
        ),
        GFPanelBlock(
          index: 1,
          minWidth: 300,
          builder: (context, _) => _ChipSlotUIState._parts(m, _sidModParts(l10n, m)),
        ),
      ];

  /// The four waves as switches, the pulse's width and swing when the
  /// pulse is on, and what combining them does.
  List<Widget> _sidWaveParts(AppLocalizations l10n, GFPanelMetrics m, double width) {
    final waves = [
      ('sid_tri', l10n.chipSidTri),
      ('sid_saw', l10n.chipSidSaw),
      ('sid_pulse', l10n.chipSidPulse),
      ('sid_noise', l10n.chipSidNoise),
    ];
    final cols = width >= 360 ? 4 : 2;
    final cell = ((width - 6 * (cols - 1)) / cols).floorToDouble();
    final count = waves.where((w) => _on(w.$1)).length;
    return [
      Text(l10n.chipSidWaves, style: TextStyle(color: kChipMuted, fontSize: m.labelFont)),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final (id, label) in waves)
            SizedBox(width: cell, child: _sidToggle(m, id, label)),
        ],
      ),
      if (_on('sid_pulse')) _sidPulseRow(l10n, m),
      GFHelpText(_sidWavesCaption(l10n, count), fontSize: m.labelFont),
    ];
  }

  /// What the waves switched on make: silence, one wave, or several ANDed.
  String _sidWavesCaption(AppLocalizations l10n, int count) {
    if (count == 0) return l10n.chipSidWavesSilent;
    if (count == 1) return l10n.chipSidWavesOne;
    return l10n.chipSidWavesSeveral;
  }

  /// Width, swing depth and swing speed of the pulse.
  Widget _sidPulseRow(AppLocalizations l10n, GFPanelMetrics m) {
    final depth = _value('sid_pwm_depth');
    final hz = sidPwmHz(_value('sid_pwm_rate') / 100);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _knob(m, id: 'sid_pw', label: l10n.chipSidPw, text: '${_value('sid_pw').round()} %'),
        _percent(m, 'sid_pwm_depth', l10n.chipSidPwmDepth, l10n),
        if (depth >= 0.5)
          _knob(
            m,
            id: 'sid_pwm_rate',
            label: l10n.chipSidPwmRate,
            text: l10n.chipLfoHz(double.parse(hz.toStringAsFixed(hz < 1 ? 2 : 1))),
          ),
      ],
    );
  }

  /// Sync and ring modulation, the second oscillator's distance when
  /// either is on, and what they do.
  List<Widget> _sidModParts(AppLocalizations l10n, GFPanelMetrics m) {
    final sync = _on('sid_sync');
    final ring = _on('sid_ring');
    return [
      GFPadToggle(
        value: sync,
        label: l10n.chipSidSync,
        caption: l10n.chipSidSyncCaption,
        minHeight: m.padHeight,
        accent: _accent,
        onChanged: (v) => _set('sid_sync', v ? 1 : 0),
      ),
      GFPadToggle(
        value: ring,
        label: l10n.chipSidRing,
        caption: l10n.chipSidRingCaption,
        minHeight: m.padHeight,
        accent: _accent,
        onChanged: (v) => _set('sid_ring', v ? 1 : 0),
      ),
      if (sync || ring) ...[
        Align(
          alignment: Alignment.centerLeft,
          child: _knob(
            m,
            id: 'sid_semis',
            label: l10n.chipSidSemis,
            text: l10n.chipSemitones('+${_int('sid_semis')}'),
          ),
        ),
        GFHelpText(l10n.chipSidModCaption, fontSize: m.labelFont),
      ],
      // Ring modulation only folds the triangle, as on the chip.
      if (ring && !_on('sid_tri'))
        GFHelpText(l10n.chipSidRingTriCaption, fontSize: m.labelFont),
    ];
  }

  /// A switch over the 0/1 parameter [id], without caption.
  Widget _sidToggle(GFPanelMetrics m, String id, String label) => GFPadToggle(
        value: _on(id),
        label: label,
        minHeight: m.padHeight,
        accent: _accent,
        onChanged: (v) => _set(id, v ? 1 : 0),
      );

  // ── Envelope ──────────────────────────────────────────────────────────────

  /// The 6581's ADSR, in the chip's sixteen steps, drawn as a curve.
  GFPanelCard _sidEnvelopeCard(AppLocalizations l10n) => GFPanelCard(
        id: 'envelope',
        title: l10n.chipEnvelopeCard,
        zone: GFPanelZone.fine,
        blocks: (m, _) => [
          GFPanelBlock(
            minWidth: 380,
            builder: (context, width) => _ChipSlotUIState._parts(m, _sidEnvelopeParts(l10n, m, width)),
          ),
        ],
      );

  /// The curve, the four knobs with their times, and the caption.
  List<Widget> _sidEnvelopeParts(AppLocalizations l10n, GFPanelMetrics m, double width) {
    return [
      Text(l10n.chipSidEnvGraph, style: TextStyle(color: kChipMuted, fontSize: m.labelFont)),
      ChipSidEnvelopeGraph(
        attack: _int('sid_attack'),
        decay: _int('sid_decay'),
        sustain: _int('sid_sustain'),
        release: _int('sid_release'),
        accent: _accent,
        heldLabel: l10n.chipOpGraphHeld,
        releasedLabel: l10n.chipOpGraphReleased,
        height: m.wide ? 104 : 88,
      ),
      ..._ChipSlotUIState._envelopeRows(m, width, [
        _sidTime(l10n, m, 'sid_attack', l10n.chipOpAttack, kSidAttackMs),
        _sidTime(l10n, m, 'sid_decay', l10n.chipOpDecay, kSidFallMs),
        _knob(
          m,
          id: 'sid_sustain',
          label: l10n.chipOpSustain,
          text: '${(_int('sid_sustain') / 15 * 100).round()} %',
        ),
        _sidTime(l10n, m, 'sid_release', l10n.chipOpRelease, kSidFallMs),
      ]),
      GFHelpText(l10n.chipSidEnvCaption, fontSize: m.labelFont),
    ];
  }

  /// A 0-15 step of the ADSR, shown as the chip's time for it: "38 ms",
  /// "2.4 s".
  Widget _sidTime(
    AppLocalizations l10n,
    GFPanelMetrics m,
    String id,
    String label,
    List<int> table,
  ) {
    final ms = table[_int(id).clamp(0, 15)];
    final text = ms < 1000
        ? l10n.chipMs(ms)
        : l10n.chipSidSeconds(double.parse((ms / 1000).toStringAsFixed(1)));
    return _knob(m, id: id, label: label, text: text);
  }

  // ── Filter ────────────────────────────────────────────────────────────────

  /// The filter: its types, its answer drawn, its cutoff, resonance and
  /// how the envelope moves it.
  GFPanelCard _sidFilterCard(AppLocalizations l10n) => GFPanelCard(
        id: 'filter',
        title: l10n.chipSidFilterCard,
        zone: GFPanelZone.fine,
        blocks: (m, _) => [
          GFPanelBlock(
            minWidth: 360,
            builder: (context, width) => _ChipSlotUIState._parts(m, _sidFilterTypeParts(l10n, m, width)),
          ),
          GFPanelBlock(
            index: 1,
            minWidth: 300,
            builder: (context, _) => _ChipSlotUIState._parts(m, _sidFilterKnobParts(l10n, m)),
          ),
        ],
      );

  /// The three types as switches and the graph of what passes.
  List<Widget> _sidFilterTypeParts(AppLocalizations l10n, GFPanelMetrics m, double width) {
    final cell = ((width - 12) / 3).floorToDouble();
    final on = _on('sid_lp') || _on('sid_bp') || _on('sid_hp');
    return [
      Text(l10n.chipSidFilterTypes, style: TextStyle(color: kChipMuted, fontSize: m.labelFont)),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          SizedBox(width: cell, child: _sidToggle(m, 'sid_lp', l10n.chipSidLp)),
          SizedBox(width: cell, child: _sidToggle(m, 'sid_bp', l10n.chipSidBp)),
          SizedBox(width: cell, child: _sidToggle(m, 'sid_hp', l10n.chipSidHp)),
        ],
      ),
      Text(on ? l10n.chipSidFilterGraph : l10n.chipSidFilterBypass,
          style: TextStyle(color: kChipMuted, fontSize: m.labelFont)),
      ChipFilterGraph(
        lowPass: _on('sid_lp'),
        bandPass: _on('sid_bp'),
        highPass: _on('sid_hp'),
        cutoff: _value('sid_cutoff') / 100,
        resonance: _value('sid_res') / 100,
        accent: _accent,
        lowLabel: l10n.chipSidGraphLow,
        highLabel: l10n.chipSidGraphHigh,
        height: m.wide ? 96 : 80,
      ),
    ];
  }

  /// Cutoff in Hz, resonance, and the envelope's pull on the cutoff.
  List<Widget> _sidFilterKnobParts(AppLocalizations l10n, GFPanelMetrics m) {
    final hz = sidCutoffHz(_value('sid_cutoff') / 100);
    final cutoff = hz < 1000
        ? l10n.chipHz(hz.round())
        : l10n.chipKhz(double.parse((hz / 1000).toStringAsFixed(1)));
    final fenv = _value('sid_fenv').round();
    final fenvText = fenv == 0
        ? l10n.vocoderOff
        : (fenv > 0 ? l10n.chipSidFenvOpen('$fenv %') : l10n.chipSidFenvClose('${-fenv} %'));
    return [
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          _knob(m, id: 'sid_cutoff', label: l10n.chipSidCutoff, text: cutoff),
          _knob(m, id: 'sid_res', label: l10n.chipSidRes, text: '${_value('sid_res').round()} %'),
          _knob(m, id: 'sid_fenv', label: l10n.chipSidFenv, text: fenvText, origin: 0.5),
        ],
      ),
      GFHelpText(l10n.chipSidFilterCaption, fontSize: m.labelFont),
    ];
  }

  // ── Fidelity ──────────────────────────────────────────────────────────────

  /// The 6581's model: the original, whose filter growls and whose
  /// combined waves are faint, or the cleaner 8580.
  List<Widget> _sidFidelityParts(AppLocalizations l10n, GFPanelMetrics m) => [
        GFSegmentedChoice(
          label: l10n.chipSidModel,
          options: [l10n.chipSidModel6581, l10n.chipSidModel8580],
          selectedIndex: _int('sid_model').clamp(0, 1),
          segmentHeight: m.segmentHeight,
          onChanged: (i) => _set('sid_model', i),
        ),
        GFHelpText(l10n.chipSidFidelityCaption, fontSize: m.labelFont),
      ];
}
