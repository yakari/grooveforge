part of 'gf_descriptor_plugin_ui.dart';

// ─────────────────────────────────────────────────────────────
//  `ui: layout: panel`
// ─────────────────────────────────────────────────────────────
//
// A front panel (what is played during a song) and a collapsible
// fine-tuning panel, each made of cards — the descriptor's groups — that
// are made of blocks. See GFUiLayout.panel and gf_panel_layout.dart for the
// model. The descriptor decides which cards, blocks and controls show and
// draws each block; GFModulePanel (gf_module_panel.dart) lays the cards
// out. The rules agreed on the Riff mockups:
//
// - Wide (≥ 600 px on a tall screen, ≥ 900 px on one under 1000 px
//   high): cards packed into rows of equal height, each card as
//   wide as its blocks need, blocks side by side inside a card as long as
//   each keeps its minimum width.
// - Narrow: one tab per card, its blocks stacked.
// - Never a knob or a pad alone on its row: rows are balanced.
// - What does not apply is hidden, not greyed; a locked choice shows the
//   value that applies, greyed, with its caption saying why.

/// A group whose card is shown, with only its visible blocks.
class _VisibleCard {
  const _VisibleCard(this.group, this.blocks);

  final GFDescriptorControlGroup group;
  final List<_VisibleBlock> blocks;
}

/// A block that is shown, with only its visible controls, and its index in
/// the group (the stable part of its translation keys).
class _VisibleBlock {
  const _VisibleBlock(this.block, this.index, this.controls);

  final GFDescriptorBlock block;
  final int index;
  final List<GFDescriptorControl> controls;
}

/// The panel itself, drawn for [host]'s plugin.
class _GFPanelView extends StatefulWidget {
  const _GFPanelView({required this.host});

  /// The descriptor UI this panel belongs to, whose translation, value and
  /// formatting helpers it shares.
  final GFDescriptorPluginUI host;

  @override
  State<_GFPanelView> createState() => _GFPanelViewState();
}

class _GFPanelViewState extends State<_GFPanelView> {
  /// Minimum width on a wide screen of a block holding a sentence, of one
  /// holding a selector, and of one holding only knobs and pads; and the
  /// gap between blocks.
  static const _blockMinWidth = 260.0;
  static const _selectorBlockMinWidth = 200.0;
  static const _knobBlockMinWidth = 140.0;

  /// Width one segment of a selector needs for a short option name
  /// ("Neck+Bridge", "Distortion").
  static const _segmentMinWidth = 65.0;

  /// Width of a VU meter's column in a row of knobs.
  static const _meterCellWidth = 44.0;

  /// Width of the drawn meter itself.
  static const _meterWidth = 20.0;

  /// Opacity of a locked dropdown, which has no greyed look of its own.
  static const _frozenOpacity = 0.45;

  GFDescriptorPluginUI get _host => widget.host;
  GFPluginDescriptor get _descriptor => _host.plugin.descriptor;

  /// Current raw value of a parameter, for the descriptor's conditions.
  double? _raw(String id) => _host._rawValueOf(id, _descriptor);

  /// Controls of the groups the host vetoes through
  /// [GFDescriptorPluginUI.laneEnabled], refreshed on every build. They
  /// stay visible and locked: the Autotune's Key and Scale while a scale
  /// cable sets the notes instead.
  Set<GFDescriptorControl> _vetoed = Set.identity();

  /// The controls of every group [GFDescriptorPluginUI.laneEnabled] turns
  /// down, compared by identity.
  Set<GFDescriptorControl> _vetoedControls() {
    final veto = _host.laneEnabled;
    final vetoed = Set<GFDescriptorControl>.identity();
    if (veto == null) return vetoed;
    for (final group in _descriptor.groups) {
      if (!veto(group)) vetoed.addAll(group.controls);
    }
    return vetoed;
  }

  /// Whether [ctrl] ignores the player: locked on a value by its own
  /// `lockedWhen` ([locked] not null) or by the host's veto.
  bool _frozen(GFDescriptorControl ctrl, double? locked) =>
      locked != null || _vetoed.contains(ctrl);

  @override
  Widget build(BuildContext context) {
    _vetoed = _vetoedControls();
    return GFModulePanel(
      memoryKey: _host.plugin,
      // A module of a single card is already named by its slot header.
      // Read from the descriptor, not from what is visible, so the panel
      // does not jump when a control hides.
      untitled: _descriptor.groups.length == 1,
      fineTuningLabel:
          _host._resolve(GFLabelKind.panel, 'fine_tuning', 'Fine tuning'),
      cards: [
        for (final group in _descriptor.groups) _panelCard(group),
        ...?_host.extraCards,
      ],
    );
  }

  /// [group] as a card of the shared panel layout: its visible blocks (a
  /// phone merges an output into the row before it), each drawn by
  /// [_block], and the host's footer.
  GFPanelCard _panelCard(GFDescriptorControlGroup group) {
    final slug = gfLabelSlug(group.label);
    return GFPanelCard(
      id: slug,
      title: _host._groupLabel(group),
      zone: group.zone,
      footer: _host.groupFooters?[slug],
      blocks: (metrics, width) {
        final card = _visibleCard(group);
        if (card == null) return const [];
        final blocks =
            metrics.wide ? card.blocks : _phoneBlocks(card, width, metrics);
        return [
          for (final b in blocks)
            GFPanelBlock(
              index: b.index,
              below: b.block.below,
              belowBlock: b.block.belowBlock,
              minWidth: _blockMinWidthFor(b, metrics),
              builder: (context, w) => _block(card, b, w, metrics),
            ),
        ];
      },
    );
  }

  // ── Which cards, blocks and controls show ─────────────────────────────────

  /// [group]'s card with its visible blocks, or null when none is.
  _VisibleCard? _visibleCard(GFDescriptorControlGroup group) {
    final blocks = <_VisibleBlock>[];
    final declared = group.effectiveBlocks;
    for (var i = 0; i < declared.length; i++) {
      final block = declared[i];
      if (!block.isVisible(_raw)) continue;
      final controls = [
        for (final c in block.controls)
          if (c.isVisible(_raw)) c,
      ];
      if (controls.isNotEmpty) blocks.add(_VisibleBlock(block, i, controls));
    }
    return blocks.isEmpty ? null : _VisibleCard(group, blocks);
  }

  /// The most knobs a row of [block] holds on this screen: its own limit
  /// on a wide screen, else null for as many as fit.
  static int? _knobsPerRow(_VisibleBlock block, GFPanelMetrics metrics) =>
      metrics.wide ? block.block.knobsPerRow : null;

  /// A block's minimum width: what its widest part needs. Text (a caption,
  /// a wide pad) wants [_blockMinWidth] to stay readable, a selector room
  /// for its segments, a row of up to four knobs and meters its
  /// cells; a block of knobs alone can be as narrow as
  /// [_knobBlockMinWidth]. A block sized for its text whatever it holds
  /// would push the Amp's Drive and Amp cards onto two rows.
  double _blockMinWidthFor(
    _VisibleBlock block,
    GFPanelMetrics metrics,
  ) {
    final knobs = block.controls.where(_isDialCell).length;
    final meters = block.controls.where(_isMeter).length;
    final size = metrics.knob;
    final perRow = _knobsPerRow(block, metrics);
    final knobRow =
        knobs.clamp(0, perRow ?? 4) * _knobCellWidth(size, metrics) +
            meters * _meterCellWidth;
    var floor = _hasText(block) ? _blockMinWidth : _knobBlockMinWidth;
    for (final c in block.controls) {
      final selector = _selectorMinWidth(c);
      if (selector > floor) floor = selector;
    }
    // An interval bar's row: the ruler, then its own knobs beside it (a
    // stack of voices shares the block's knobs out, one Level each).
    final intervals = block.controls.where(_isInterval).length;
    final need = intervals == 0
        ? knobRow
        : _intervalMinWidth +
            _mostTrailingKnobs(block.controls) * _knobCellWidth(size, metrics);
    return need > floor ? need : floor;
  }

  /// The most knobs any row of a block with interval bars ends with: the
  /// knobs after each bar, or after the selector heading a stack of them.
  int _mostTrailingKnobs(List<GFDescriptorControl> controls) {
    final stacked = controls.where(_isInterval).length > 1;
    var most = 0;
    for (var i = 0; i < controls.length; i++) {
      final heads =
          _isInterval(controls[i]) || (stacked && _isSegmented(controls[i]));
      if (!heads) continue;
      var end = i + 1;
      while (end < controls.length && _isKnob(controls[end])) {
        end++;
      }
      if (end - i - 1 > most) most = end - i - 1;
    }
    return most;
  }

  /// The width a selector's segments need to show every option whole:
  /// [_segmentMinWidth] each, never less than [_selectorBlockMinWidth].
  /// Zero for any other control.
  double _selectorMinWidth(GFDescriptorControl c) {
    if (c.type != GFControlType.selector) return 0;
    final param = _host._resolveParam(c, _descriptor);
    final count =
        c.options.isNotEmpty ? c.options.length : (param?.options.length ?? 0);
    // Beyond four options the selector is a dropdown, which needs no more.
    final segments = count > 4 ? 0 : count;
    final need = segments * _segmentMinWidth;
    return need > _selectorBlockMinWidth ? need : _selectorBlockMinWidth;
  }

  /// Whether [block] shows a sentence: a caption of its own or a wide pad.
  bool _hasText(_VisibleBlock block) =>
      block.block.captions.isNotEmpty || block.controls.any(_isWidePad);

  /// [card]'s blocks as a phone shows them: an output block (a level and
  /// its meter) joins the previous block's last row of knobs when they all
  /// fit on it, its subtitle dropped. The Wah's Rate, Depth and Mix then
  /// share one row instead of taking two, half empty.
  List<_VisibleBlock> _phoneBlocks(
    _VisibleCard card,
    double width,
    GFPanelMetrics metrics,
  ) {
    final blocks = <_VisibleBlock>[];
    for (final block in card.blocks) {
      if (blocks.isNotEmpty && _joinsRow(blocks.last, block, width, metrics)) {
        final last = blocks.removeLast();
        blocks.add(_VisibleBlock(
          last.block,
          last.index,
          [...last.controls, ...block.controls],
        ));
      } else {
        blocks.add(block);
      }
    }
    return blocks;
  }

  /// Whether [next], an output (knobs and a meter, with no sentence of its
  /// own), fits on one phone row after the knobs [previous] ends with.
  ///
  /// Only an output joins: it reads as the end of the row before it. A
  /// block of knobs with a meaning of its own (the Compressor's Envelope)
  /// keeps its subtitle and its row.
  bool _joinsRow(
    _VisibleBlock previous,
    _VisibleBlock next,
    double width,
    GFPanelMetrics metrics,
  ) {
    if (!next.controls.every(_isKnobCell)) return false;
    if (!next.controls.any(_isMeter)) return false;
    if (next.block.captionFor(_raw) != null) return false;
    // The knobs and meters [previous] ends with: its last row's run.
    var trailing = 0;
    for (final c in previous.controls.reversed) {
      if (!_isKnobCell(c)) break;
      trailing++;
    }
    if (trailing == 0) return false;
    final row = [
      ...previous.controls.sublist(previous.controls.length - trailing),
      ...next.controls,
    ];
    return _fitsOneRow(row, width, null, metrics);
  }

  // ── A block ───────────────────────────────────────────────────────────────

  /// A block: its subtitle, then its controls in declared order — runs of
  /// knobs and of plain pads gathered into balanced rows — with the block's
  /// caption before its first wide pad (a pad with its own sentence), or at
  /// the end.
  Widget _block(
    _VisibleCard card,
    _VisibleBlock visible,
    double width,
    GFPanelMetrics metrics,
  ) {
    final name = _blockName(card.group, visible);
    final block = metrics.compact
        ? _compactBlock(card, visible, metrics)
        : _standardBlock(card, visible, width, metrics);
    // The block's name heads its explanations in the module's help dialog.
    return name == null ? block : GFHelpSubsection(title: name, child: block);
  }

  /// A block in the standard look (see [_block]).
  Widget _standardBlock(
    _VisibleCard card,
    _VisibleBlock visible,
    double width,
    GFPanelMetrics metrics,
  ) {
    final parts = <Widget>[];
    final subtitle = _blockSubtitle(card.group, visible);
    if (subtitle != null) parts.add(subtitle);

    final caption = _blockCaption(card.group, visible);
    var captionPlaced = caption == null;
    final controls = visible.controls;
    // Several interval bars stack on one ruler (a harmonizer's voices):
    // their labels go beside them, so every ruler starts at the same x and
    // the handles read as the shape of the chord.
    final stacked = controls.where(_isInterval).length > 1;
    var i = 0;
    // On a phone a lone knob opening the block takes the left of its row,
    // with what follows it on the right: a selector (Riff's Feedback and
    // its Harmonic) or the block's sentence (its Sliding hand), rather than
    // a knob alone across the screen.
    final besideKnob = _besideLoneKnob(visible, caption, width, metrics);
    if (besideKnob != null) {
      final (beside, used, tookCaption) = besideKnob;
      parts.add(_rowWithKnobs(
        beside,
        [controls.first],
        metrics.knob,
        metrics,
        knobsFirst: true,
      ));
      i = used;
      if (tookCaption) captionPlaced = true;
    }
    while (i < controls.length) {
      final ctrl = controls[i];
      if (!captionPlaced && _isWidePad(ctrl)) {
        parts.add(caption!);
        captionPlaced = true;
      }
      // An interval bar takes its row, the knobs after it on its right.
      if (_isInterval(ctrl)) {
        var end = i + 1;
        while (end < controls.length && _isKnob(controls[end])) {
          end++;
        }
        parts.add(_intervalRow(
          ctrl,
          controls.sublist(i + 1, end),
          metrics,
          stacked: stacked,
        ));
        i = end;
        continue;
      }
      // In a stack of interval bars, a segmented selector followed by
      // knobs is a row like a voice's: the selector across, its knobs in
      // the voices' knob column at their size (the Harmonizer's count of
      // voices and its Dry/Wet).
      if (stacked && _isSegmented(ctrl)) {
        var end = i + 1;
        while (end < controls.length && _isKnob(controls[end])) {
          end++;
        }
        if (end > i + 1) {
          parts.add(_stackedRow(
            _selector(ctrl, metrics),
            controls.sublist(i + 1, end),
            metrics,
          ));
          i = end;
          continue;
        }
      }
      // Dropdowns in a row of the block form a table, so their menus line
      // up after their labels (the Autotune's Key and Scale).
      if (_isDropdown(ctrl)) {
        var end = i + 1;
        while (end < controls.length && _isDropdown(controls[end])) {
          end++;
        }
        parts.add(end - i > 1
            ? _dropdownTable(controls.sublist(i, end), metrics)
            : _selector(ctrl, metrics));
        i = end;
        continue;
      }
      // Gather a run of controls of the same kind into one widget.
      var end = i + 1;
      while (end < controls.length && _sameRun(ctrl, controls[end])) {
        end++;
      }
      parts.add(_run(
        controls.sublist(i, end),
        width,
        _knobsPerRow(visible, metrics),
        metrics,
      ));
      i = end;
    }
    if (!captionPlaced) parts.add(caption!);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var p = 0; p < parts.length; p++) ...[
          if (p > 0) SizedBox(height: metrics.partGap),
          parts[p],
        ],
      ],
    );
  }

  /// A block in compact mode: its subtitle, then its controls flowing like
  /// words in a paragraph, as many to a line as fit. Knobs, pads (whose
  /// sentences go to the module's "?") and selectors share lines instead
  /// of each taking the card's width; only what needs a line of its own
  /// (an interval bar, a table of dropdowns) still takes it.
  Widget _compactBlock(
    _VisibleCard card,
    _VisibleBlock visible,
    GFPanelMetrics metrics,
  ) {
    final subtitle = _blockSubtitle(card.group, visible);
    final caption = _blockCaption(card.group, visible);
    final items = _compactItems(visible.controls, metrics);
    if (caption != null) items.add(caption);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (subtitle != null) ...[subtitle, SizedBox(height: metrics.partGap)],
        Wrap(
          spacing: 12,
          runSpacing: metrics.partGap,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: items,
        ),
      ],
    );
  }

  /// The flowing items of a compact block, one per control, except the
  /// groups that keep a line together (see [_block]).
  List<Widget> _compactItems(
    List<GFDescriptorControl> controls,
    GFPanelMetrics metrics,
  ) {
    final stacked = controls.where(_isInterval).length > 1;
    final items = <Widget>[];
    var i = 0;
    while (i < controls.length) {
      final ctrl = controls[i];
      // An interval bar and its knobs, or a stacked selector and its knobs,
      // keep their line as in the standard look.
      if (_isInterval(ctrl) || (stacked && _isSegmented(ctrl))) {
        var end = i + 1;
        while (end < controls.length && _isKnob(controls[end])) {
          end++;
        }
        if (_isInterval(ctrl)) {
          items.add(_intervalRow(ctrl, controls.sublist(i + 1, end), metrics,
              stacked: stacked));
          i = end;
          continue;
        }
        if (end > i + 1) {
          items.add(_stackedRow(
            _selector(ctrl, metrics),
            controls.sublist(i + 1, end),
            metrics,
          ));
          i = end;
          continue;
        }
      }
      // Dropdowns in a row still line up in a table.
      if (_isDropdown(ctrl)) {
        var end = i + 1;
        while (end < controls.length && _isDropdown(controls[end])) {
          end++;
        }
        items.add(end - i > 1
            ? _dropdownTable(controls.sublist(i, end), metrics)
            : _selector(ctrl, metrics));
        i = end;
        continue;
      }
      items.add(_compactItem(ctrl, metrics));
      i++;
    }
    return items;
  }

  /// One control flowing in a compact block, at its natural width.
  Widget _compactItem(GFDescriptorControl ctrl, GFPanelMetrics metrics) {
    if (_isMeter(ctrl)) {
      return SizedBox(
        width: _meterCellWidth,
        child: Center(
          child: GFVuMeter(
            controller: _host.vuController,
            height: metrics.knob,
            width: _meterWidth,
          ),
        ),
      );
    }
    if (_isDialCell(ctrl)) {
      final control = _isFader(ctrl)
          ? _fader(ctrl, metrics)
          : _knob(ctrl, metrics.knob, metrics);
      return SizedBox(
        width: _knobCellWidth(metrics.knob, metrics),
        child: Center(child: control),
      );
    }
    if (ctrl.type == GFControlType.toggle) return _pad(ctrl, metrics);
    if (ctrl.type == GFControlType.selector) return _selector(ctrl, metrics);
    // Buttons keep their rack look.
    return _host._buildControl(context, ctrl, _descriptor);
  }

  /// The block's translated name, or null when it has none.
  String? _blockName(GFDescriptorControlGroup group, _VisibleBlock visible) {
    final label = visible.block.label;
    if (label == null) return null;
    return _host._resolve(
      GFLabelKind.block,
      '${gfLabelSlug(group.label)}.${visible.index}',
      _host._inLanguage(label, (code) => visible.block.labelIn(code) ?? label),
    );
  }

  /// The block's subtitle, or null when it has none.
  Widget? _blockSubtitle(
    GFDescriptorControlGroup group,
    _VisibleBlock visible,
  ) {
    final text = _blockName(group, visible);
    if (text == null) return null;
    return Text(
      text,
      style: const TextStyle(
        color: Color(0xFFC4C4D2),
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  /// The block's caption for the current settings, or null for none.
  Widget? _blockCaption(
    GFDescriptorControlGroup group,
    _VisibleBlock visible,
  ) {
    final captions = visible.block.captions;
    final caption = visible.block.captionFor(_raw);
    if (caption == null) return null;
    final index = captions.indexOf(caption);
    final text = _host._resolve(
      GFLabelKind.caption,
      '${gfLabelSlug(group.label)}.${visible.index}.$index',
      _host._inLanguage(caption.text, caption.textIn),
    );
    return _captionText(text);
  }

  /// A caption: the sentence, or in compact mode a "?" that opens it.
  static Widget _captionText(String text) => GFHelpText(text);

  // ── Runs of controls ──────────────────────────────────────────────────────

  bool _isKnob(GFDescriptorControl c) => c.type == GFControlType.knob;

  bool _isMeter(GFDescriptorControl c) => c.type == GFControlType.vumeter;

  /// A vertical fader (an EQ band's gain), drawn in a knob's column.
  bool _isFader(GFDescriptorControl c) => c.type == GFControlType.slider;

  bool _isInterval(GFDescriptorControl c) => c.type == GFControlType.interval;

  /// A cell holding a value the player sets: a knob or a fader.
  bool _isDialCell(GFDescriptorControl c) => _isKnob(c) || _isFader(c);

  /// Knobs, faders and meters share rows: an output block reads level then
  /// meter, an equaliser its bands then its meter.
  bool _isKnobCell(GFDescriptorControl c) => _isDialCell(c) || _isMeter(c);

  bool _isWidePad(GFDescriptorControl c) =>
      c.type == GFControlType.toggle && c.caption != null;

  bool _isPlainPad(GFDescriptorControl c) =>
      c.type == GFControlType.toggle && c.caption == null;

  /// Whether [b] joins the run [a] started: knobs and meters gather
  /// together, plain pads with plain pads, and the other kinds with their
  /// own kind (a selector, a wide pad stands alone).
  bool _sameRun(GFDescriptorControl a, GFDescriptorControl b) {
    if (_isKnobCell(a)) return _isKnobCell(b);
    if (_isPlainPad(a)) return _isPlainPad(b);
    if (a.type == GFControlType.selector || _isWidePad(a)) return false;
    return a.type == b.type;
  }

  /// One run of controls of the same kind, knobs at most [knobsPerRow] to
  /// a row when set.
  Widget _run(
    List<GFDescriptorControl> run,
    double width,
    int? knobsPerRow,
    GFPanelMetrics metrics,
  ) {
    final first = run.first;
    if (_isKnobCell(first)) {
      return _knobRows(run, width, knobsPerRow, metrics);
    }
    if (_isPlainPad(first)) return _padRows(run, width, metrics);
    if (_isWidePad(first)) return _pad(first, metrics);
    if (first.type == GFControlType.selector) {
      return _selector(first, metrics);
    }
    // Buttons keep their rack look.
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final c in run) _host._buildControl(context, c, _descriptor),
      ],
    );
  }

  /// Width a knob's column needs: the knob and room for its label. A phone
  /// counts tighter, since its columns then stretch to share the row.
  static double _knobCellWidth(double size, GFPanelMetrics metrics) =>
      size + (metrics.wide ? 26 : 20);

  /// Knobs (and meters) in balanced rows: as many per row as fit, at most
  /// [perRow] knobs when set, never one alone. A phone spreads each row across the
  /// width; a wide screen keeps the knobs together on the left.
  Widget _knobRows(
    List<GFDescriptorControl> cells,
    double width,
    int? perRow,
    GFPanelMetrics metrics,
  ) {
    final size = metrics.knob;
    final cell = _knobCellWidth(size, metrics);
    final fit = (width / cell).floor();
    final max = perRow != null && perRow < fit ? perRow : fit;
    final rows = _fitsOneRow(cells, width, perRow, metrics)
        ? [cells.length]
        : _balancedRows(cells.length, max);
    final children = <Widget>[];
    var start = 0;
    for (final count in rows) {
      final row = cells.sublist(start, start + count);
      // A meter beside faders stands as tall as their tracks.
      final meterHeight = row.any(_isFader) ? metrics.fader : size;
      // Top-aligned: a label shrunk to fit makes its column shorter, and
      // centring would knock that knob off the row's line.
      children.add(Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final c in row) _knobCell(c, size, meterHeight, cell, metrics),
        ],
      ));
      start += count;
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var r = 0; r < children.length; r++) ...[
          if (r > 0) SizedBox(height: metrics.knobRowGap),
          children[r],
        ],
      ],
    );
  }

  /// Whether [cells] fit on a single row of [width], counting each meter at
  /// its own narrow width rather than a knob's: four knobs and a meter fit
  /// where five knobs would not. [perRow] caps the knobs, as in
  /// [_knobRows].
  static bool _fitsOneRow(
    List<GFDescriptorControl> cells,
    double width,
    int? perRow,
    GFPanelMetrics metrics,
  ) {
    final meters = cells.where((c) => c.type == GFControlType.vumeter).length;
    final knobs = cells.length - meters;
    if (perRow != null && knobs > perRow) return false;
    final needed = knobs * _knobCellWidth(metrics.knob, metrics) +
        meters * _meterCellWidth;
    return needed <= width;
  }

  /// One cell of a knob row: a knob or a fader in a [cellWidth] column, or
  /// a meter [meterHeight] tall in a narrower one. A phone lets the cells
  /// share the row's width instead.
  Widget _knobCell(
    GFDescriptorControl ctrl,
    double size,
    double meterHeight,
    double cellWidth,
    GFPanelMetrics metrics,
  ) {
    final meter = _isMeter(ctrl);
    final Widget control;
    if (meter) {
      control = GFVuMeter(
        controller: _host.vuController,
        height: meterHeight,
        width: _meterWidth,
      );
    } else if (_isFader(ctrl)) {
      control = _fader(ctrl, metrics);
    } else {
      control = _knob(ctrl, size, metrics);
    }
    final child = Center(child: control);
    // A meter is a thin strip: half a phone's row would only be empty.
    if (meter) return SizedBox(width: _meterCellWidth, child: child);
    if (!metrics.wide) return Expanded(child: child);
    return SizedBox(width: cellWidth, child: child);
  }

  /// Plain pads: side by side on a wide screen, in balanced rows of equal
  /// pads on a phone.
  Widget _padRows(
    List<GFDescriptorControl> pads,
    double width,
    GFPanelMetrics metrics,
  ) {
    final widgets = [for (final p in pads) _pad(p, metrics)];
    if (metrics.wide) {
      return Wrap(spacing: 8, runSpacing: 8, children: widgets);
    }
    // A phone pad needs about 100 px for its LED and a short name.
    final rows = _balancedRows(widgets.length, ((width + 8) / 108).floor());
    final children = <Widget>[];
    var start = 0;
    for (final count in rows) {
      children.add(Row(
        children: [
          for (var i = start; i < start + count; i++) ...[
            if (i > start) const SizedBox(width: 8),
            Expanded(child: widgets[i]),
          ],
        ],
      ));
      start += count;
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var r = 0; r < children.length; r++) ...[
          if (r > 0) const SizedBox(height: 8),
          children[r],
        ],
      ],
    );
  }

  // ── Controls ──────────────────────────────────────────────────────────────

  /// Writes a raw value to the plugin and tells the panel to redraw.
  void _setRaw(GFDescriptorParameter param, double raw) {
    final range = param.max - param.min;
    final norm = range == 0 ? 0.0 : ((raw - param.min) / range).clamp(0.0, 1.0);
    _host.plugin.setParameter(param.paramId, norm);
    _host.paramNotifier.value++;
  }

  /// A knob that always prints its value, its arc starting from the
  /// parameter's centre when it has one.
  Widget _knob(GFDescriptorControl ctrl, double size, GFPanelMetrics metrics) {
    final param = _host._resolveParam(ctrl, _descriptor);
    if (param == null) return const SizedBox.shrink();
    final locked = ctrl.lockedValue(_raw);
    final raw = locked ?? _raw(param.id)!;
    return RotaryKnob(
      value: raw,
      min: param.min,
      max: param.max,
      label: _host._controlLabel(ctrl, param),
      valueLabel: _readout(param, raw),
      size: size,
      arcOrigin: _originOf(param),
      labelFontSize: metrics.labelFont,
      valueFontSize: metrics.valueFont,
      enabled: !_frozen(ctrl, locked),
      // Large, with its value always printed: no bubble needed.
      // Compact knobs print a small readout: the bubble shows it while
      // dragging. Standard ones are large enough to read under the finger.
      zoomOnDrag: metrics.compact,
      onChanged: (v) => _setRaw(param, v),
    );
  }

  /// Where a parameter's glowing arc or strip starts, as a fraction of its
  /// range: its centre when it has one (a gain's 0 dB), else its minimum.
  static double _originOf(GFDescriptorParameter param) {
    final range = param.max - param.min;
    final center = param.center;
    if (center == null || range == 0) return 0.0;
    return ((center - param.min) / range).clamp(0.0, 1.0);
  }

  /// A vertical fader with its label and value under it, as a knob.
  Widget _fader(GFDescriptorControl ctrl, GFPanelMetrics metrics) {
    final param = _host._resolveParam(ctrl, _descriptor);
    if (param == null) return const SizedBox.shrink();
    final locked = ctrl.lockedValue(_raw);
    final raw = locked ?? _raw(param.id)!;
    return GFFader(
      value: raw,
      min: param.min,
      max: param.max,
      label: _host._controlLabel(ctrl, param),
      valueLabel: _readout(param, raw),
      origin: _originOf(param),
      height: metrics.fader,
      labelFontSize: metrics.labelFont,
      valueFontSize: metrics.valueFont,
      enabled: !_frozen(ctrl, locked),
      onChanged: (v) => _setRaw(param, v),
    );
  }

  /// The narrowest an interval bar stays useful on a wide screen: its step
  /// buttons, a ruler long enough to read and its readout beside it.
  static const _intervalMinWidth = 300.0;

  /// Size of a stacked interval row's knobs (a voice's Level) against the
  /// panel's usual knob.
  static const _stackedKnobScale = 0.7;

  /// An interval bar (the Autotune's Transpose) across the row, its label
  /// above it, or beside it when [stacked] with others, and [knobs] (its
  /// Mix, a voice's Level) on its right.
  Widget _intervalRow(
    GFDescriptorControl ctrl,
    List<GFDescriptorControl> knobs,
    GFPanelMetrics metrics, {
    required bool stacked,
  }) {
    final bar = _interval(ctrl, metrics, stacked: stacked);
    if (stacked) return _stackedRow(bar, knobs, metrics);
    return _rowWithKnobs(bar, knobs, metrics.knob, metrics);
  }

  /// One row of a stack of interval bars: [lead] across, [knobs] on its
  /// right at the stack's smaller size. In a stack, smaller knobs keep the
  /// voices' rulers close together, which is what lets the handles read as
  /// one chord; every row's knobs share one column.
  Widget _stackedRow(
    Widget lead,
    List<GFDescriptorControl> knobs,
    GFPanelMetrics metrics,
  ) =>
      _rowWithKnobs(lead, knobs, metrics.knob * _stackedKnobScale, metrics);

  /// [lead] across the row, then [knobs] drawn [size] wide, each in a
  /// cell of a full knob's width so their columns line up row to row; the
  /// knobs on the left instead when [knobsFirst].
  Widget _rowWithKnobs(
    Widget lead,
    List<GFDescriptorControl> knobs,
    double size,
    GFPanelMetrics metrics, {
    bool knobsFirst = false,
  }) {
    final cell = _knobCellWidth(metrics.knob, metrics);
    final cells = [
      for (final knob in knobs)
        SizedBox(
          width: cell,
          child: Center(child: _knob(knob, size, metrics)),
        ),
    ];
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: knobsFirst
          ? [...cells, const SizedBox(width: _besideGap), Expanded(child: lead)]
          : [Expanded(child: lead), ...cells],
    );
  }

  /// Gap between a lone knob and what sits beside it on a phone.
  static const _besideGap = 8.0;

  /// The narrowest a selector's segment gets beside a lone knob: room for
  /// "Oct+5th" at a phone's size.
  static const _besideSegmentMinWidth = 56.0;

  /// What goes on the right of a phone block's lone opening knob, with the
  /// index of the first control left after it and whether that is the
  /// block's [caption]; null when the knob keeps a row of its own.
  ///
  /// The knob must be alone (the next control no knob or meter). Beside it
  /// goes the segmented selector that follows it, when its segments keep
  /// [_besideSegmentMinWidth] each, or else the block's caption when the
  /// caption would come next anyway (the block ends there, or a pad with
  /// its own sentence follows).
  (Widget, int, bool)? _besideLoneKnob(
    _VisibleBlock visible,
    Widget? caption,
    double width,
    GFPanelMetrics metrics,
  ) {
    if (metrics.wide) return null;
    final controls = visible.controls;
    if (controls.isEmpty || !_isKnob(controls.first)) return null;
    if (controls.length > 1 && _isKnobCell(controls[1])) return null;
    final room = width - _knobCellWidth(metrics.knob, metrics) - _besideGap;
    if (controls.length > 1 && _isSegmented(controls[1])) {
      final param = _host._resolveParam(controls[1], _descriptor);
      final count =
          param == null ? 0 : _selectorOptions(controls[1], param).length;
      if (count == 0 || room / count < _besideSegmentMinWidth) return null;
      return (_selector(controls[1], metrics), 2, false);
    }
    if (caption == null) return null;
    if (controls.length > 1 && !_isWidePad(controls[1])) return null;
    return (caption, 1, true);
  }

  /// An interval bar: a semitone ruler with step buttons, the interval
  /// named beside it (under it on a phone, where the ruler needs the row).
  /// Its label sits above it, or in the bar's own short column at its left
  /// when [stacked] (a voice's "V1").
  Widget _interval(
    GFDescriptorControl ctrl,
    GFPanelMetrics metrics, {
    required bool stacked,
  }) {
    final param = _host._resolveParam(ctrl, _descriptor);
    if (param == null) return const SizedBox.shrink();
    final locked = ctrl.lockedValue(_raw);
    final raw = locked ?? _raw(param.id)!;
    final readout = _host._readoutFor(param, raw);
    final label = _host._controlLabel(ctrl, param);
    final bar = GFIntervalBar(
      value: raw,
      min: param.min,
      max: param.max,
      label: stacked ? label : null,
      valueLabel: readout?.value ?? _readout(param, raw),
      detailLabel: readout?.detail,
      tooltip: readout?.tooltip,
      enabled: !_frozen(ctrl, locked),
      compact: !metrics.wide || metrics.compact,
      onChanged: (v) => _setRaw(param, v),
    );
    if (stacked) return bar;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(
            color: Colors.white70,
            fontSize: metrics.labelFont,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 6),
        bar,
      ],
    );
  }

  /// The value printed under a knob: the parameter's word for "off" at its
  /// minimum, else the host's or the descriptor's own readout, else the
  /// value with its unit.
  String _readout(GFDescriptorParameter param, double raw) {
    final zero = param.zeroLabel;
    if (zero != null && raw <= param.min + 1e-6) {
      return _host._resolve(
        GFLabelKind.zeroLabel,
        param.id,
        _host._inLanguage(zero, (code) => param.zeroLabelIn(code) ?? zero),
      );
    }
    final hosted = _host._readoutFor(param, raw);
    if (hosted != null) return hosted.value;
    // A unitless amount up to 1 (a depth, a room size, an arpeggio's gate
    // from 0.1) reads as a percentage: "80 %" says more than "0.8".
    if (param.unit.isEmpty && param.min >= 0 && param.max == 1) {
      return '${(raw * 100).round()} %';
    }
    // A short range (0–1, 0–10) would read 0 or 1 when rounded: keep one
    // decimal there.
    if (param.max - param.min <= 10) {
      final text = raw.toStringAsFixed(1);
      return param.unit.isEmpty ? text : '$text ${param.unit}';
    }
    return GFDescriptorPluginUI.valueWithUnit(raw, param.unit);
  }

  /// A pad, plain or wide (with its caption).
  Widget _pad(GFDescriptorControl ctrl, GFPanelMetrics metrics) {
    final param = _host._resolveParam(ctrl, _descriptor);
    if (param == null) return const SizedBox.shrink();
    final locked = ctrl.lockedValue(_raw);
    final raw = locked ?? _raw(param.id)!;
    final caption = ctrl.caption;
    return GFPadToggle(
      value: raw >= (param.min + param.max) / 2,
      label: _host._controlLabel(ctrl, param),
      caption: caption == null
          ? null
          : _host._resolve(
              GFLabelKind.caption,
              param.id,
              _host._inLanguage(
                caption,
                (code) => ctrl.captionIn(code) ?? caption,
              ),
            ),
      minHeight: metrics.padHeight,
      enabled: !_frozen(ctrl, locked),
      onChanged: (on) => _setRaw(param, on ? param.max : param.min),
    );
  }

  /// Whether [c] is drawn as a dropdown: a selector of more than four
  /// options.
  /// A selector drawn as segments (four options or fewer), not a dropdown.
  bool _isSegmented(GFDescriptorControl c) =>
      c.type == GFControlType.selector && !_isDropdown(c);

  bool _isDropdown(GFDescriptorControl c) {
    if (c.type != GFControlType.selector) return false;
    final param = _host._resolveParam(c, _descriptor);
    return param != null && _selectorOptions(c, param).length > 4;
  }

  /// Consecutive [dropdowns] as a table: labels right-aligned in a column,
  /// menus left-aligned after them, so the menus line up.
  Widget _dropdownTable(
    List<GFDescriptorControl> dropdowns,
    GFPanelMetrics metrics,
  ) {
    TableRow row(GFDescriptorControl c) {
      final param = _host._resolveParam(c, _descriptor)!;
      final label = Text(
        _host._controlLabel(c, param),
        textAlign: TextAlign.right,
        style: TextStyle(color: Colors.white70, fontSize: metrics.labelFont),
      );
      final frozen = _frozen(c, c.lockedValue(_raw));
      return TableRow(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 5, 10, 5),
            child:
                frozen ? Opacity(opacity: _frozenOpacity, child: label) : label,
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: _selector(c, metrics, labelInTable: true),
          ),
        ],
      );
    }

    return Table(
      columnWidths: const {0: IntrinsicColumnWidth(), 1: FlexColumnWidth()},
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [for (final c in dropdowns) row(c)],
    );
  }

  /// A selector: segments for up to four options, a dropdown beyond, its
  /// label on its left (or in a [_dropdownTable]'s column when
  /// [labelInTable]). Locked, it shows the option that applies and ignores
  /// taps.
  Widget _selector(
    GFDescriptorControl ctrl,
    GFPanelMetrics metrics, {
    bool labelInTable = false,
  }) {
    final param = _host._resolveParam(ctrl, _descriptor);
    if (param == null) return const SizedBox.shrink();
    final options = _selectorOptions(ctrl, param);
    final count = options.length;
    if (count == 0) return const SizedBox.shrink();
    final locked = ctrl.lockedValue(_raw);
    final raw = locked ?? _raw(param.id)!;
    final range = param.max - param.min;
    final norm = range == 0 ? 0.0 : (raw - param.min) / range;
    final index = (norm * (count - 1)).round().clamp(0, count - 1);
    final label = _host._controlLabel(ctrl, param);
    final frozen = _frozen(ctrl, locked);
    void pick(int i) {
      final picked = count <= 1 ? 0.0 : i / (count - 1);
      _setRaw(param, param.min + picked * range);
    }

    if (count > 4) {
      final dropdown = GFDropdownSelector(
        options: options,
        selectedIndex: index,
        label: labelInTable ? '' : label,
        onChanged: frozen ? (_) {} : pick,
      );
      if (!frozen) return dropdown;
      // Greyed like a locked segmented choice, and out of reach.
      return IgnorePointer(
        child: Opacity(opacity: _frozenOpacity, child: dropdown),
      );
    }
    return GFSegmentedChoice(
      options: options,
      selectedIndex: index,
      label: label,
      segmentHeight: metrics.segmentHeight,
      locked: frozen,
      maxWidth: metrics.wide ? 420 : double.infinity,
      onChanged: pick,
    );
  }

  /// A selector's option labels: the control's own when it has some (a
  /// toggle shown as two modes), else the parameter's, translated.
  List<String> _selectorOptions(
    GFDescriptorControl ctrl,
    GFDescriptorParameter param,
  ) {
    if (ctrl.options.isEmpty) {
      if (param.options.isNotEmpty) return _host._optionLabels(param);
      // An integer range without names lists its values.
      return List.generate(
        (param.max - param.min + 1).round(),
        (i) => '${(param.min + i).toInt()}',
      );
    }
    final code = _host.languageCode;
    final texts = code == null ? ctrl.options : ctrl.optionsIn(code);
    return [
      for (var i = 0; i < texts.length; i++)
        _host._resolve(GFLabelKind.option, '${param.id}.$i', texts[i]),
    ];
  }
}
