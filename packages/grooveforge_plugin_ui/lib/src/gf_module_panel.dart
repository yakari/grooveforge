part of 'gf_descriptor_plugin_ui.dart';

// ─────────────────────────────────────────────────────────────
//  A module's panel: cards of blocks, front and fine tuning
// ─────────────────────────────────────────────────────────────
//
// The layout every module of the rack shares, whether its controls come
// from a `.gfpd` descriptor (the `panel` layout, see gf_panel_view.dart) or
// from a hand-written UI (the Drum Generator). It only arranges: each block
// draws its own controls for the width it is given.
//
// - Wide (≥ 600 px on a tall screen, ≥ 900 px on one under 1000 px
//   high): cards packed into rows of equal height, each card as
//   wide as its blocks need, blocks side by side inside a card as long as
//   each keeps its minimum width. Fine-tuning cards sit under a bar that
//   folds them away, or beside the front ones when they fit there.
// - Narrow: one tab per card, its blocks stacked under rules; a single
//   card needs no tabs.

/// What a panel remembers for one module while the app runs: the selected
/// tab on a phone and whether the fine-tuning panel is open.
///
/// Kept beside the module rather than in the widget's state because the
/// rack rebuilds a slot's widgets as it scrolls, which would reset both.
class _PanelMemory {
  /// [GFPanelCard.id] of the selected tab's card, or null for the first.
  String? tab;

  /// Whether the fine-tuning panel is open on a wide screen. Closed at
  /// first: the front panel is what a module is played with.
  bool fineOpen = false;
}

/// One [_PanelMemory] per module, dropped with it.
final Expando<_PanelMemory> _panelMemory = Expando('gfPanelMemory');

/// Splits [count] items into rows of at most [maxPerRow], as even as
/// possible: 5 with room for 4 gives 3 + 2, never 4 + 1.
List<int> _balancedRows(int count, int maxPerRow) {
  if (count == 0) return const [];
  final perRowCap = maxPerRow.clamp(1, count);
  final rows = (count / perRowCap).ceil();
  final base = count ~/ rows;
  final extra = count % rows;
  return [for (var r = 0; r < rows; r++) base + (r < extra ? 1 : 0)];
}

/// Sizes for one form factor, shared by every block of a panel so that
/// knobs, pads and selectors match across cards and across modules.
class GFPanelMetrics {
  const GFPanelMetrics._({
    required this.wide,
    required this.knob,
    required this.fader,
    required this.knobRowGap,
    required this.blockPadding,
    required this.partGap,
    required this.padHeight,
    required this.segmentHeight,
    required this.labelFont,
    required this.valueFont,
    this.compact = false,
    this.cardGap = 14,
    this.cardPadding = 16,
    this.blockGap = 32,
    this.stackGap = 18,
    this.tabHeight = 40,
    this.tabFont = 13,
  });

  /// The metrics for a [wide] or narrow panel in [context]: compact ones
  /// when the user turned compact display on ([GFCompact]).
  static GFPanelMetrics of(BuildContext context, {required bool wide}) {
    final compact = GFCompact.of(context);
    if (wide) return compact ? wideCompact : wideScreen;
    return compact ? phoneCompact : phone;
  }

  /// Desktop and tablet: room for everything at once.
  static const wideScreen = GFPanelMetrics._(
    wide: true,
    knob: 56,
    fader: 120,
    knobRowGap: 10,
    blockPadding: 0,
    partGap: 12,
    padHeight: 40,
    segmentHeight: 34,
    labelFont: 12,
    valueFont: 11,
  );

  /// Phone: one card at a time, every target at least 40 px. Tighter than
  /// the 48 px Material default: a module's controls should fit a phone
  /// screen with little scrolling, and 40 px stays comfortable for a finger.
  static const phone = GFPanelMetrics._(
    wide: false,
    knob: 56,
    fader: 132,
    knobRowGap: 8,
    blockPadding: 8,
    partGap: 10,
    padHeight: 42,
    segmentHeight: 40,
    labelFont: 13,
    valueFont: 12,
  );

  /// Compact display mode, on a wide screen: smaller knobs and selectors and
  /// tighter cards, so several modules fit one screen. Targets drop to
  /// 28-30 px, which a mouse or a careful finger still hits.
  static const wideCompact = GFPanelMetrics._(
    wide: true,
    knob: 40,
    fader: 90,
    knobRowGap: 6,
    blockPadding: 0,
    partGap: 6,
    padHeight: 30,
    segmentHeight: 28,
    labelFont: 11,
    valueFont: 10,
    compact: true,
    cardGap: 8,
    cardPadding: 8,
    blockGap: 16,
    stackGap: 8,
    tabHeight: 30,
    tabFont: 12,
  );

  /// Compact display mode on a phone: see [wideCompact].
  static const phoneCompact = GFPanelMetrics._(
    wide: false,
    knob: 40,
    fader: 96,
    knobRowGap: 4,
    blockPadding: 4,
    partGap: 6,
    padHeight: 30,
    segmentHeight: 28,
    labelFont: 11,
    valueFont: 10,
    compact: true,
    cardGap: 8,
    cardPadding: 8,
    blockGap: 16,
    stackGap: 8,
    tabHeight: 30,
    tabFont: 12,
  );

  /// Whether this is the wide-screen layout (cards side by side).
  final bool wide;

  /// Whether these are compact display mode's metrics. Knobs then show the
  /// enlarged bubble while dragged (their readout is small), and captions
  /// fold into a "?" button.
  final bool compact;

  /// Gap between two cards, and a card's inner padding.
  final double cardGap;
  final double cardPadding;

  /// Gap between blocks side by side, and between blocks stacked in one
  /// column.
  final double blockGap;
  final double stackGap;

  /// Height and font size of a phone's tabs.
  final double tabHeight;
  final double tabFont;

  /// Knob diameter, the same for every knob of every card: knobs of
  /// different sizes side by side look like a mistake. A phone's knobs are
  /// small enough for four to share a 360 px row.
  final double knob;

  /// Height of a fader's track: tall enough that a decibel is a few pixels
  /// of travel, short enough for a phone's card to show its row whole.
  final double fader;

  /// Vertical gap between two rows of knobs.
  final double knobRowGap;

  /// Space above and below each block of a phone's card, around the rule
  /// that separates them.
  final double blockPadding;

  /// Vertical gap between the parts of a block (subtitle, selector, knobs).
  final double partGap;

  /// Height of a plain pad and of a selector's segments.
  final double padHeight;
  final double segmentHeight;

  /// Font sizes of a knob's label and of its value.
  final double labelFont;
  final double valueFont;

  /// Width a knob's column needs: the knob and room for its label. A phone
  /// counts tighter, since its columns then stretch to share the row.
  double get knobCellWidth => knob + (wide ? 26 : 20);
}

/// One block of a card: a group of controls that stays together, drawn by
/// [builder] for the width the panel gives it.
class GFPanelBlock {
  const GFPanelBlock({
    required this.minWidth,
    required this.builder,
    this.index = 0,
    this.below = false,
    this.belowBlock,
  });

  /// The narrowest the block can be on a wide screen: what its widest part
  /// needs (a sentence about 260 px, a row of knobs its cells).
  final double minWidth;

  /// Draws the block's controls for [width].
  final Widget Function(BuildContext context, double width) builder;

  /// The block's stable index in its card, which [belowBlock] refers to.
  final int index;

  /// On a wide screen, whether the block goes under another one, in its
  /// column, instead of starting a column of its own.
  final bool below;

  /// The [index] of the block this one goes under; null for the previous
  /// column.
  final int? belowBlock;
}

/// One card of a panel: a titled group of blocks, on the front panel or
/// under fine tuning.
class GFPanelCard {
  const GFPanelCard({
    required this.id,
    required this.title,
    required this.blocks,
    this.zone = GFPanelZone.front,
    this.footer,
    this.givesWay = false,
  });

  /// A stable key, remembered as the selected tab.
  final String id;

  /// Heading on a wide screen, tab name on a phone.
  final String title;

  /// The blocks to show for [metrics] and the panel's [width]; an empty
  /// list hides the card. A function, so a phone can merge blocks and
  /// hidden settings drop out on every build.
  final List<GFPanelBlock> Function(GFPanelMetrics metrics, double width)
      blocks;

  /// The front panel or fine tuning.
  final GFPanelZone zone;

  /// A widget that ends the card, under its blocks (the Amp's IR row).
  final WidgetBuilder? footer;

  /// For a fine card the module seldom needs (its MIDI controller card):
  /// when the fine cards do not all fit beside the front ones, this one
  /// alone goes under the fine-tuning bar, so the others still show.
  final bool givesWay;
}

/// A module's panel laid out as cards of blocks: a front panel and a
/// collapsible fine-tuning panel on a wide screen, one tab per card on a
/// phone. See the rules at the top of this file.
class GFModulePanel extends StatefulWidget {
  const GFModulePanel({
    super.key,
    required this.cards,
    required this.memoryKey,
    required this.fineTuningLabel,
    this.untitled = false,
    this.narrowHeader,
  });

  /// The cards, front and fine, in the order they are read.
  final List<GFPanelCard> cards;

  /// The module the panel belongs to (its plugin or slot instance): what
  /// the open fine-tuning panel and the selected tab are remembered for.
  final Object memoryKey;

  /// The fine-tuning bar's name, translated by the host.
  final String fineTuningLabel;

  /// Whether the front cards go without a heading: a module of a single
  /// front card is already named by its slot header. Fine cards keep
  /// theirs: a card the host adds there (its MIDI controller card) needs a
  /// name beside the module's own.
  final bool untitled;

  /// On a phone, a widget above the tabs that stays whichever tab is open:
  /// a display the other tabs change (the Xen's scale, which its Tonic tab
  /// sets). A wide screen leaves it to the cards.
  final WidgetBuilder? narrowHeader;

  @override
  State<GFModulePanel> createState() => _GFModulePanelState();
}

/// A card that is shown, with the blocks it shows.
class _ShownCard {
  const _ShownCard(this.card, this.blocks);

  final GFPanelCard card;
  final List<GFPanelBlock> blocks;
}

class _GFModulePanelState extends State<GFModulePanel> {
  /// The metrics of the current build: wide or narrow, standard or compact.
  /// Set at the top of [build]; the layout helpers read their gaps from it.
  GFPanelMetrics _m = GFPanelMetrics.wideScreen;

  double get _blockGap => _m.blockGap;
  double get _stackGap => _m.stackGap;
  double get _cardGap => _m.cardGap;
  double get _cardPadding => _m.cardPadding;

  /// Width of a card's outline, inside its width like its padding.
  static const _cardBorder = 1.0;

  /// Below this width the panel switches to tabs.
  static const _wideBreakpoint = 600.0;

  /// Below this width, on a [_shortScreen], the panel also uses tabs: its
  /// cards would stack one under the other there, taller than the tabs,
  /// on a screen with no height to spare (an unfolded Fold, 707 × 823 dp).
  static const _tabletBreakpoint = 900.0;

  /// Screen height under which the [_tabletBreakpoint] applies. A tablet
  /// in portrait (about 800 × 1365 dp) keeps its cards.
  static const _shortScreen = 1000.0;

  _PanelMemory get _memory =>
      _panelMemory[widget.memoryKey] ??= _PanelMemory();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final wide = _usesCards(context, width);
        _m = GFPanelMetrics.of(context, wide: wide);
        return wide ? _buildWide(width) : _buildNarrow(width);
      },
    );
  }

  /// Whether a panel [width] wide shows its cards side by side rather
  /// than tabs: from [_wideBreakpoint] up on a tall screen, from
  /// [_tabletBreakpoint] up on a short one.
  static bool _usesCards(BuildContext context, double width) {
    if (width < _wideBreakpoint) return false;
    if (width >= _tabletBreakpoint) return true;
    return MediaQuery.sizeOf(context).height >= _shortScreen;
  }

  /// The cards of [zone] (every zone when null) that have something to
  /// show, in order.
  List<_ShownCard> _cards(
    GFPanelZone? zone,
    GFPanelMetrics metrics,
    double width,
  ) {
    final shown = <_ShownCard>[];
    for (final card in widget.cards) {
      if (zone != null && card.zone != zone) continue;
      final blocks = card.blocks(metrics, width);
      if (blocks.isNotEmpty) shown.add(_ShownCard(card, blocks));
    }
    return shown;
  }

  // ── Wide layout ───────────────────────────────────────────────────────────

  /// Front cards, then the fine-tuning bar and, when open, its cards; or
  /// every card at once when the fine ones fit beside the front ones.
  Widget _buildWide(double width) {
    final metrics = _m;
    var front = _cards(GFPanelZone.front, metrics, width);
    var fine = _cards(GFPanelZone.fine, metrics, width);
    if (_fineFitsBeside(front, fine, width)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: _cardRows([...front, ...fine], width),
      );
    }
    // The fine cards that give way fold under the bar on their own when
    // the others then fit beside the front ones.
    final staying = [for (final c in fine) if (!c.card.givesWay) c];
    if (staying.length < fine.length &&
        _fineFitsBeside(front, staying, width)) {
      front = [...front, ...staying];
      fine = [for (final c in fine) if (c.card.givesWay) c];
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ..._cardRows(front, width),
        if (fine.isNotEmpty) ...[
          if (front.isNotEmpty) SizedBox(height: _m.compact ? 6 : 10),
          _fineTuningBar(fine),
          if (_memory.fineOpen) ...[
            SizedBox(height: _m.compact ? 6 : 10),
            ..._cardRows(fine, width),
          ],
        ],
      ],
    );
  }

  /// Whether the [fine] cards fit in the [front] cards' rows without adding
  /// one. A panel bar folding away one small card beside room enough to
  /// show it (the Wah's Filter) only hides it: such a panel shows every
  /// card and no bar.
  bool _fineFitsBeside(
    List<_ShownCard> front,
    List<_ShownCard> fine,
    double width,
  ) {
    if (front.isEmpty || fine.isEmpty) return false;
    final frontRows = _packRows([for (final c in front) _cardMinWidth(c)], width);
    final allRows = _packRows(
      [
        for (final c in [...front, ...fine]) _cardMinWidth(c)
      ],
      width,
    );
    return allRows.length <= frontRows.length;
  }

  /// Packs [cards] into rows that fit [width], each card as wide as its
  /// blocks need, the slack shared out in proportion. Cards keep their
  /// order within a row; rows are ordered by their first card.
  List<Widget> _cardRows(List<_ShownCard> cards, double width) {
    final needs = [for (final c in cards) _cardMinWidth(c)];
    final rows = _packRows(needs, width);
    return [
      for (var r = 0; r < rows.length; r++) ...[
        if (r > 0) SizedBox(height: _cardGap),
        _cardRow([for (final i in rows[r]) cards[i]], width),
      ],
    ];
  }

  /// Beyond this many cards, packing stops trying every arrangement and
  /// fills the first row with room instead.
  static const _maxCardsForBestPacking = 8;

  /// Groups card indices into rows, given each card's minimum width
  /// [needs] and the panel's [width].
  ///
  /// Of every arrangement that fits, it keeps the one with the fewest rows,
  /// then the most evenly filled ones (the smallest sum of squared empty
  /// widths). Filling rows in order would pair Riff's Hands with its wide
  /// Noises and leave Feedback alone across a whole row, the empty look the
  /// redesign set out to remove; the even arrangement pairs Hands with
  /// Feedback and gives Noises its own row. A panel has a handful of cards,
  /// so trying every arrangement costs at most a few thousand steps.
  List<List<int>> _packRows(List<double> needs, double width) {
    if (needs.length > _maxCardsForBestPacking) {
      return _packFirstFit(needs, width);
    }
    List<List<int>>? best;
    var bestScore = double.infinity;
    final rows = <List<int>>[];
    final used = <double>[];

    // Places card [i] in each row with room for it, then in a new row,
    // recursing until every card is placed.
    void place(int i) {
      if (best != null && rows.length > best!.length) return;
      if (i == needs.length) {
        final score = _packScore(used, width, rows.length);
        if (score < bestScore) {
          bestScore = score;
          best = [
            for (final r in rows) [...r]
          ];
        }
        return;
      }
      for (var r = 0; r < rows.length; r++) {
        if (used[r] + _cardGap + needs[i] > width) continue;
        rows[r].add(i);
        used[r] += _cardGap + needs[i];
        place(i + 1);
        used[r] -= _cardGap + needs[i];
        rows[r].removeLast();
      }
      rows.add([i]);
      used.add(needs[i]);
      place(i + 1);
      used.removeLast();
      rows.removeLast();
    }

    place(0);
    return best ?? _packFirstFit(needs, width);
  }

  /// An arrangement's cost: its row count first, by far, then the sum of
  /// each row's squared empty width, which favours even rows over one full
  /// row and one nearly empty.
  double _packScore(List<double> used, double width, int rowCount) {
    var slack = 0.0;
    for (final u in used) {
      final empty = width - u;
      slack += empty * empty;
    }
    return rowCount * 1e12 + slack;
  }

  /// Each card in the first row with room for it; the fallback for panels
  /// with too many cards to try every arrangement.
  List<List<int>> _packFirstFit(List<double> needs, double width) {
    final rows = <List<int>>[];
    final used = <double>[];
    for (var i = 0; i < needs.length; i++) {
      final row = _firstRowWithRoom(used, needs[i], width);
      if (row == null) {
        rows.add([i]);
        used.add(needs[i]);
      } else {
        rows[row].add(i);
        used[row] += _cardGap + needs[i];
      }
    }
    return rows;
  }

  /// Index of the first row whose [used] width leaves room for a card
  /// [need]ing that much in [width], or null when none does.
  int? _firstRowWithRoom(List<double> used, double need, double width) {
    for (var r = 0; r < used.length; r++) {
      if (used[r] + _cardGap + need <= width) return r;
    }
    return null;
  }

  /// How much wider than it needs a card may grow to take up a row's
  /// slack. Stretched further, a card of three knobs across a desktop is
  /// mostly empty: past this the slack stays to the right of the row.
  static const _maxCardGrowth = 0.25;

  /// One row of cards, stretched to the same height, each about as wide as
  /// its blocks need and packed to the left.
  Widget _cardRow(List<_ShownCard> cards, double width) {
    final needs = [for (final c in cards) _cardMinWidth(c)];
    final widths = _cardWidths(needs, width - _cardGap * (cards.length - 1));
    final children = <Widget>[];
    for (var i = 0; i < cards.length; i++) {
      if (i > 0) children.add(SizedBox(width: _cardGap));
      children.add(SizedBox(
        width: widths[i],
        child: _wideCard(cards[i], widths[i]),
      ));
    }
    // IntrinsicHeight lets every card take the tallest one's height, so a
    // short card does not leave a hole under it.
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }

  /// Each card's width in a row with [free] pixels for cards: its [needs]
  /// plus its share of the slack, at most [_maxCardGrowth] more. A row whose
  /// cards need more than [free] shrinks them all alike, and their blocks
  /// then wrap.
  List<double> _cardWidths(List<double> needs, double free) {
    final total = needs.fold(0.0, (a, b) => a + b);
    if (total >= free) return [for (final n in needs) free * n / total];
    final slack = free - total;
    return [
      for (final n in needs)
        n + (slack * n / total).clamp(0.0, n * _maxCardGrowth),
    ];
  }

  /// The narrowest a card can be with all its columns side by side.
  double _cardMinWidth(_ShownCard card) {
    final mins = _columnMins(card, _columns(card));
    final total = mins.fold(0.0, (a, b) => a + b);
    return total +
        _blockGap * (mins.length - 1) +
        2 * (_cardPadding + _cardBorder);
  }

  /// [card]'s blocks gathered into columns, as indices into its shown
  /// blocks: each block starts a column of its own, unless it asks to go
  /// [GFPanelBlock.below] another one.
  static List<List<int>> _columns(_ShownCard card) {
    final columns = <List<int>>[];
    for (var i = 0; i < card.blocks.length; i++) {
      final block = card.blocks[i];
      if (!block.below || columns.isEmpty) {
        columns.add([i]);
        continue;
      }
      _columnUnder(card, columns, block.belowBlock).add(i);
    }
    return columns;
  }

  /// The column a `below` block joins: the one holding the block indexed
  /// [belowBlock], or the last one when that block is hidden or none is
  /// named.
  static List<int> _columnUnder(
    _ShownCard card,
    List<List<int>> columns,
    int? belowBlock,
  ) {
    if (belowBlock == null) return columns.last;
    for (final column in columns) {
      if (column.any((i) => card.blocks[i].index == belowBlock)) return column;
    }
    return columns.last;
  }

  /// Each column's minimum width: that of its widest block.
  static List<double> _columnMins(_ShownCard card, List<List<int>> columns) {
    return [
      for (final column in columns)
        column
            .map((i) => card.blocks[i].minWidth)
            .reduce((a, b) => a > b ? a : b),
    ];
  }

  /// How many of a card's columns go on each line: all on one when their
  /// [mins] fit [inner] side by side, else balanced lines of as many of the
  /// widest as fit.
  List<int> _blockLines(List<double> mins, double inner) {
    final total = mins.fold(0.0, (a, b) => a + b);
    if (total + _blockGap * (mins.length - 1) <= inner) return [mins.length];
    final widest = mins.reduce((a, b) => a > b ? a : b);
    final fit = ((inner + _blockGap) / (widest + _blockGap)).floor();
    return _balancedRows(mins.length, fit);
  }

  /// One line of a wide card's [columns], the line's [inner] width shared
  /// in proportion to their [mins]: a block of two knobs stays narrow
  /// beside a block of four.
  Widget _blockLine(
    _ShownCard card,
    List<List<int>> columns,
    List<double> mins,
    double inner,
  ) {
    final free = inner - _blockGap * (mins.length - 1);
    final total = mins.fold(0.0, (a, b) => a + b);
    // Each column's share of the line, in proportion to its minimum width.
    // Blocks that ask for no minimum (0) share the line evenly: dividing by
    // a total of 0 would give NaN widths.
    double widthOf(int i) =>
        total > 0 ? free * mins[i] / total : free / mins.length;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < mins.length; i++) ...[
          if (i > 0) SizedBox(width: _blockGap),
          // Exact widths, not flex: a block lays its knobs out for the
          // width it is told, and flex rounding would make it narrower.
          SizedBox(
            width: widthOf(i),
            child: _column(card, columns[i], widthOf(i)),
          ),
        ],
      ],
    );
  }

  /// One column of a wide card: its blocks one under the other.
  Widget _column(_ShownCard card, List<int> column, double width) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var k = 0; k < column.length; k++) ...[
          if (k > 0) SizedBox(height: _stackGap),
          card.blocks[column[k]].builder(context, width),
        ],
      ],
    );
  }

  /// A card on a wide screen: its heading, then its columns of blocks side
  /// by side, wrapping onto further lines when the card is too narrow for
  /// them all, then its footer.
  Widget _wideCard(_ShownCard card, double width) {
    final inner = width - 2 * (_cardPadding + _cardBorder);
    final columns = _columns(card);
    final mins = _columnMins(card, columns);
    final lines = _blockLines(mins, inner);
    final untitled = widget.untitled && card.card.zone == GFPanelZone.front;

    final children = <Widget>[if (!untitled) _cardHeading(card.card)];
    var start = 0;
    for (final count in lines) {
      final end = start + count;
      if (children.isNotEmpty) {
        children.add(SizedBox(height: _m.compact ? 6 : 12));
      }
      children.add(_blockLine(
        card,
        columns.sublist(start, end),
        mins.sublist(start, end),
        inner,
      ));
      start = end;
    }
    final footer = card.card.footer?.call(context);
    if (footer != null) {
      children.addAll([SizedBox(height: _m.compact ? 6 : 12), footer]);
    }
    // The card's name heads its explanations in the module's help dialog.
    return GFHelpSection(
      title: card.card.title,
      child: Container(
      padding: EdgeInsets.fromLTRB(
        _cardPadding,
        untitled || _m.compact ? _cardPadding : 12,
        _cardPadding,
        _cardPadding,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFF1B1B24),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF2A2A36), width: _cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
      ),
    );
  }

  /// A card's heading: its title in small capitals.
  Widget _cardHeading(GFPanelCard card) {
    return Text(
      card.title.toUpperCase(),
      style: TextStyle(
        color: const Color(0xFF9D9DB0),
        fontSize: _m.compact ? 10 : 11,
        letterSpacing: 0.9,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  /// The bar that opens and closes the fine-tuning panel, naming the cards
  /// it holds so a closed panel still says what is inside.
  Widget _fineTuningBar(List<_ShownCard> fine) {
    final open = _memory.fineOpen;
    final names = fine.map((c) => c.card.title).join(' · ');
    return Material(
      color: const Color(0xFF14141B),
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => setState(() => _memory.fineOpen = !open),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: _m.compact ? 30 : 44),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              children: [
                Text(
                  widget.fineTuningLabel,
                  style: const TextStyle(
                    color: Color(0xFFE2E2EA),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    names,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xFF8E8EA2),
                      fontSize: 13,
                    ),
                  ),
                ),
                AnimatedRotation(
                  turns: open ? 0.5 : 0.0,
                  duration: const Duration(milliseconds: 150),
                  child: const Icon(
                    Icons.expand_more,
                    size: 20,
                    color: Color(0xFFB9B9C8),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Narrow layout ─────────────────────────────────────────────────────────

  /// One tab per card, front cards first; a single card needs no tabs.
  Widget _buildNarrow(double width) {
    final metrics = _m;
    final cards = [
      ..._cards(GFPanelZone.front, metrics, width),
      ..._cards(GFPanelZone.fine, metrics, width),
    ];
    if (cards.isEmpty) return const SizedBox.shrink();
    final selected = _selectedCard(cards);
    final lines = _tabLines(selected, width);
    final header = widget.narrowHeader?.call(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (header != null) ...[header, SizedBox(height: _m.compact ? 4 : 8)],
        if (cards.length > 1) _tabBar(cards, selected),
        for (var i = 0; i < lines.length; i++)
          Container(
            padding: EdgeInsets.symmetric(vertical: metrics.blockPadding),
            decoration: i == 0
                ? null
                : const BoxDecoration(
                    border: Border(top: BorderSide(color: Color(0xFF262631))),
                  ),
            // The tab's name heads its explanations in the help dialog.
            child: GFHelpSection(title: selected.card.title, child: lines[i]),
          ),
        ...[selected.card.footer?.call(context)].whereType<Widget>(),
      ],
    );
  }

  /// The selected tab's content, one widget per line under its rule.
  ///
  /// On a phone every block takes a line of its own. Tabs [width] wide
  /// enough for cards (an unfolded Fold, which gets tabs for its short
  /// screen) put blocks side by side as a wide card does, so Riff's
  /// Ringing and Howl share a line instead of stacking.
  List<Widget> _tabLines(_ShownCard card, double width) {
    if (width < _wideBreakpoint) {
      return [for (final b in card.blocks) b.builder(context, width)];
    }
    final columns = _columns(card);
    final mins = _columnMins(card, columns);
    final widgets = <Widget>[];
    var start = 0;
    for (final count in _blockLines(mins, width)) {
      final end = start + count;
      widgets.add(_blockLine(
        card,
        columns.sublist(start, end),
        mins.sublist(start, end),
        width,
      ));
      start = end;
    }
    return widgets;
  }

  /// The remembered tab's card, or the first one when it is gone (hidden by
  /// a condition) or none was picked yet.
  _ShownCard _selectedCard(List<_ShownCard> cards) {
    final key = _memory.tab;
    for (final card in cards) {
      if (card.card.id == key) return card;
    }
    return cards.first;
  }

  /// The row of tabs, scrolling sideways when the names do not fit.
  Widget _tabBar(List<_ShownCard> cards, _ShownCard selected) {
    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFF262631))),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final card in cards) _tab(card.card, card == selected),
          ],
        ),
      ),
    );
  }

  /// One tab: the card's name, underlined in the accent when selected.
  Widget _tab(GFPanelCard card, bool selected) {
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        onTap: () => setState(() => _memory.tab = card.id),
        child: Container(
          // 40 px rather than Material's 48 (30 in compact mode): the tabs
          // sit between the module's header and its content, and every
          // pixel there pushes the controls down a phone screen.
          constraints: BoxConstraints(minHeight: _m.tabHeight),
          padding: EdgeInsets.symmetric(horizontal: _m.compact ? 10 : 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: selected ? Colors.orange : Colors.transparent,
                width: _m.compact ? 2 : 3,
              ),
            ),
          ),
          child: Text(
            card.title,
            style: TextStyle(
              color: selected ? Colors.white : const Color(0xFF9D9DB0),
              fontSize: _m.tabFont,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
            ),
          ),
        ),
      ),
    );
  }
}
