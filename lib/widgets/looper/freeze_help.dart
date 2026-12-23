import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/drum_song_form.dart';
import '../song_form_editor.dart' show blockColor;

/// Light blue of everything frozen: the freeze button, the "frozen" mark,
/// the help's numbers.
const Color kFreezeColor = Color(0xFF9FE3FF);

/// Green of a generator's own line, as its band on the grid shows it.
const Color kGeneratorColor = Color(0xFFC9F5DE);

const Color _kSheetBg = Color(0xFF1C1C26);
const Color _kCardBg = Color(0xFF16161E);
const Color _kCardBorder = Color(0xFF2A2A36);
const Color _kText = Color(0xFFD6D6E0);
const Color _kMuted = Color(0xFF9D9DB0);

/// Opens the help on freezing a generator's line into notes: a bottom
/// sheet of four cards, one at a time, on phones; the four cards side by
/// side in a dialog on wider screens (Rule 1). Written for young
/// musicians: what a generator does, what freezing writes, what changes,
/// and how to go back.
Future<void> showFreezeHelp(BuildContext context) {
  final wide = MediaQuery.sizeOf(context).width >= 900;
  if (wide) {
    return showDialog<void>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: _kSheetBg,
        insetPadding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1240),
          child: const FreezeHelp(wide: true),
        ),
      ),
    );
  }
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: _kSheetBg,
    builder: (context) => const FractionallySizedBox(
      heightFactor: 0.88,
      child: FreezeHelp(wide: false),
    ),
  );
}

/// The help itself: a title, then the four cards. [wide] lays them out
/// two by two; otherwise one card shows at a time, with Previous / Next.
class FreezeHelp extends StatefulWidget {
  /// Whether the four cards show together.
  final bool wide;

  /// Creates the help.
  const FreezeHelp({super.key, required this.wide});

  @override
  State<FreezeHelp> createState() => _FreezeHelpState();
}

class _FreezeHelpState extends State<FreezeHelp> {
  /// The card shown on a phone, from 0.
  int _page = 0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cards = _cards(l10n);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, widget.wide ? 22 : 14, 20, 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(context, l10n),
          const SizedBox(height: 18),
          if (widget.wide) _grid(cards) else Expanded(child: _pager(cards)),
          const SizedBox(height: 14),
          if (widget.wide)
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(
                style: _primary,
                onPressed: () => Navigator.of(context).pop(),
                child: Text(l10n.freezeHelpDone),
              ),
            )
          else
            _footer(context, l10n, cards.length),
        ],
      ),
    );
  }

  /// The four cards: a title, a sketch and the words under it.
  List<_HelpCard> _cards(AppLocalizations l10n) => [
        _HelpCard(l10n.freezeHelpImproviseTitle, const _BandSketch(),
            l10n.freezeHelpImproviseBody),
        _HelpCard(l10n.freezeHelpWriteTitle, const _FreezeSketch(),
            l10n.freezeHelpWriteBody),
        _HelpCard(l10n.freezeHelpChangesTitle, const _DetachSketch(),
            l10n.freezeHelpChangesBody),
        _HelpCard(l10n.freezeHelpBackTitle, const _BackSketch(),
            l10n.freezeHelpBackBody),
      ];

  /// Snowflake, title and subtitle, and a close button.
  Widget _header(BuildContext context, AppLocalizations l10n) {
    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: kFreezeColor.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(10),
          ),
          child: const Icon(Icons.ac_unit, color: kFreezeColor),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.freezeHelpTitle,
                  style: const TextStyle(
                      color: Colors.white, fontSize: 19, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(l10n.freezeHelpSubtitle,
                  style: const TextStyle(color: _kMuted, fontSize: 13)),
            ],
          ),
        ),
        IconButton(
          tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
          icon: const Icon(Icons.close, color: _kText),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }

  /// The cards two by two.
  Widget _grid(List<_HelpCard> cards) {
    Widget row(int a) => IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _card(a, cards[a], boxed: true)),
              const SizedBox(width: 16),
              Expanded(child: _card(a + 1, cards[a + 1], boxed: true)),
            ],
          ),
        );
    return Flexible(
      child: SingleChildScrollView(
        child: Column(children: [row(0), const SizedBox(height: 16), row(2)]),
      ),
    );
  }

  /// One card at a time. A card taller than the sheet (large text) scrolls.
  Widget _pager(List<_HelpCard> cards) => SingleChildScrollView(
        key: ValueKey(_page),
        child: _card(_page, cards[_page], boxed: false),
      );

  /// Card [index]: its number, title, sketch and words.
  Widget _card(int index, _HelpCard card, {required bool boxed}) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: const BoxDecoration(color: kFreezeColor, shape: BoxShape.circle),
              child: Text('${index + 1}',
                  style: const TextStyle(
                      color: Color(0xFF0B0B10), fontSize: 13, fontWeight: FontWeight.w700)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(card.title,
                  style: const TextStyle(
                      color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        card.sketch,
        const SizedBox(height: 12),
        Text(card.body, style: const TextStyle(color: _kText, fontSize: 14, height: 1.5)),
      ],
    );
    if (!boxed) return content;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _kCardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _kCardBorder),
      ),
      child: content,
    );
  }

  /// Previous, the dots that say which card shows, and Next (Got it on
  /// the last card).
  Widget _footer(BuildContext context, AppLocalizations l10n, int count) {
    final last = _page == count - 1;
    return Row(
      children: [
        Visibility(
          visible: _page > 0,
          maintainSize: true,
          maintainAnimation: true,
          maintainState: true,
          // An arrow alone: on a 360 px phone, "Previous" in words and
          // "Next" would leave the dots no room.
          child: IconButton.outlined(
            tooltip: l10n.freezeHelpPrevious,
            style: IconButton.styleFrom(
              foregroundColor: Colors.white,
              minimumSize: const Size(48, 48),
              side: const BorderSide(color: Color(0xFF363644)),
            ),
            onPressed: () => setState(() => _page--),
            icon: const Icon(Icons.arrow_back),
          ),
        ),
        Expanded(
          child: Semantics(
            label: l10n.freezeHelpCard(_page + 1, count),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < count; i++)
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    width: i == _page ? 22 : 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: i == _page ? kFreezeColor : const Color(0xFF4A4A58),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
              ],
            ),
          ),
        ),
        FilledButton(
          style: _primary,
          onPressed: () => last
              ? Navigator.of(context).pop()
              : setState(() => _page++),
          child: Text(last ? l10n.freezeHelpDone : l10n.freezeHelpNext),
        ),
      ],
    );
  }

  /// The light blue main button.
  static final ButtonStyle _primary = FilledButton.styleFrom(
    backgroundColor: kFreezeColor,
    foregroundColor: const Color(0xFF0B0B10),
    minimumSize: const Size(120, 48),
    textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
  );
}

/// One card's title, sketch and words.
class _HelpCard {
  final String title;
  final Widget sketch;
  final String body;
  const _HelpCard(this.title, this.sketch, this.body);
}

// ── Sketches ──────────────────────────────────────────────────────────────────

/// Drum steps of a few parts, as rows of hits over 16 steps (hi-hat,
/// snare, kick), to draw what a line plays.
const Map<String, List<List<int>>> _kSteps = {
  'intro': [[0, 4, 8, 12], [], [0, 8]],
  'verse': [[0, 2, 4, 6, 8, 10, 12, 14], [4, 12], [0, 8, 10]],
  'chorus': [[0, 2, 4, 6, 8, 10, 12, 14], [4, 12], [0, 3, 8, 10]],
  'bridge': [[2, 6, 10, 14], [12], [0]],
  'fill': [[0, 2, 4, 6], [8, 10, 11, 12, 13, 14, 15], [0, 8]],
};

/// Paints [steps] as small squares; [wobble] moves each hit a little up or
/// down, the way a generator varies from bar to bar.
class _StepsPainter extends CustomPainter {
  final List<List<int>> steps;
  final Color color;
  final int wobble;

  const _StepsPainter(this.steps, this.color, {this.wobble = -1});

  @override
  void paint(Canvas canvas, Size size) {
    const dot = 3.0;
    final rowGap = (size.height - dot) / 2;
    for (final (row, hits) in steps.indexed) {
      final paint = Paint()..color = row == 0 ? color.withValues(alpha: 0.65) : color;
      for (final s in hits) {
        final dy = wobble < 0 ? 0.0 : ((s * 7 + row * 3 + wobble) % 5 - 2) * 0.8;
        canvas.drawRect(
          Rect.fromLTWH(s / 16 * size.width + 1, row * rowGap + dy, dot, dot),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_StepsPainter old) => false;
}

/// A generator's line, as the grid shows it: a striped band whose four
/// bars each vary a little.
class _BandSketch extends StatelessWidget {
  const _BandSketch();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
      decoration: generatorBandDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.freezeHelpBandName,
              style: const TextStyle(
                  color: kGeneratorColor, fontSize: 12, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Row(
            children: [
              for (var bar = 0; bar < 4; bar++) ...[
                if (bar > 0) const SizedBox(width: 8),
                Expanded(
                  child: SizedBox(
                    height: 26,
                    child: CustomPaint(
                      painter: _StepsPainter(_kSteps['verse']!, kGeneratorColor, wobble: bar * 5),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// The striped look of a generator's line, shared by the grid's band.
BoxDecoration generatorBandDecoration({Color border = const Color(0xFF2F3A35)}) =>
    BoxDecoration(
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: border),
      gradient: const LinearGradient(
        colors: [Color(0xFF17201C), Color(0xFF17201C), Color(0xFF141B18), Color(0xFF141B18)],
        stops: [0, 0.5, 0.5, 1],
        tileMode: TileMode.repeated,
        end: Alignment(-0.9, 0),
      ),
    );

/// A clip of [kind]'s colour, named [name], drawing [steps].
class _ClipBox extends StatelessWidget {
  final DrumBlockKind kind;
  final String name;
  final List<List<int>> steps;
  final Widget? foot;
  final bool faded;
  final bool dashed;

  const _ClipBox(this.kind, this.name, this.steps,
      {this.foot, this.faded = false, this.dashed = false});

  @override
  Widget build(BuildContext context) {
    final color = blockColor(kind);
    return Opacity(
      opacity: faded ? 0.5 : 1,
      child: Container(
        padding: const EdgeInsets.fromLTRB(7, 5, 7, 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.25),
          borderRadius: BorderRadius.circular(8),
          border: dashed
              ? Border.all(color: Colors.white54, width: 1.5)
              : Border(top: BorderSide(color: color, width: 3)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            SizedBox(
              height: 22,
              width: double.infinity,
              child: CustomPaint(painter: _StepsPainter(steps, Colors.white)),
            ),
            if (foot != null) ...[const SizedBox(height: 3), foot!],
          ],
        ),
      ),
    );
  }
}

/// The four part clips a frozen drum line gets.
class _PartClips extends StatelessWidget {
  final bool faded;
  const _PartClips({this.faded = false});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final parts = [
      (DrumBlockKind.intro, l10n.songFormKindIntro, 'intro'),
      (DrumBlockKind.verse, l10n.songFormKindVerse, 'verse'),
      (DrumBlockKind.chorus, l10n.songFormKindChorus, 'chorus'),
      (DrumBlockKind.bridge, l10n.songFormKindBridge, 'bridge'),
    ];
    return Row(
      children: [
        for (final (i, (kind, name, steps)) in parts.indexed) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(child: _ClipBox(kind, name, _kSteps[steps]!, faded: faded)),
        ],
      ],
    );
  }
}

/// The band, an arrow "Freeze into notes", and the clips it writes.
class _FreezeSketch extends StatelessWidget {
  const _FreezeSketch();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      children: [
        const _BandSketch(),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.ac_unit, size: 14, color: kFreezeColor),
              const SizedBox(width: 6),
              Text(l10n.looperFreezeGo,
                  style: const TextStyle(
                      color: kFreezeColor, fontSize: 12, fontWeight: FontWeight.w700)),
              const SizedBox(width: 6),
              const Icon(Icons.arrow_downward, size: 16, color: kFreezeColor),
            ],
          ),
        ),
        const _PartClips(),
      ],
    );
  }
}

/// Three choruses: the first two linked, the third detached with its fill.
class _DetachSketch extends StatelessWidget {
  const _DetachSketch();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    Widget tag(IconData icon, String text, Color color) => Row(
          children: [
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 3),
            Flexible(
              child: Text(text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w600)),
            ),
          ],
        );
    final chorus = l10n.songFormKindChorus;
    return Row(
      children: [
        for (var n = 1; n <= 3; n++) ...[
          if (n > 1) const SizedBox(width: 6),
          Expanded(
            child: _ClipBox(
              DrumBlockKind.chorus,
              l10n.looperSongBlockName(chorus, n),
              _kSteps[n < 3 ? 'chorus' : 'fill']!,
              dashed: n == 3,
              foot: n < 3
                  ? tag(Icons.link, l10n.freezeHelpLinked, Colors.white70)
                  : tag(Icons.link_off, l10n.freezeHelpOwnFill, const Color(0xFFFFD8A6)),
            ),
          ),
        ],
      ],
    );
  }
}

/// The band back, and the clips under it, muted.
class _BackSketch extends StatelessWidget {
  const _BackSketch();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _BandSketch(),
        const SizedBox(height: 8),
        Row(
          children: [
            const Icon(Icons.volume_off, size: 13, color: kFreezeColor),
            const SizedBox(width: 6),
            Expanded(
              child: Text(l10n.freezeHelpKeptAside,
                  style: const TextStyle(color: kFreezeColor, fontSize: 11)),
            ),
          ],
        ),
        const SizedBox(height: 6),
        const _PartClips(faded: true),
      ],
    );
  }
}
