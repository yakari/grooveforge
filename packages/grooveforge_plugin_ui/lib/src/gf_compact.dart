import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

/// Tells the widgets under it whether the app runs in compact display mode.
///
/// Compact mode is a user preference for people who want as many modules as
/// possible on one screen: smaller knobs and selectors, tighter cards, and
/// the explanatory sentences folded into a "?" button ([GFHelpText]). The
/// host app puts one [GFCompact] above its whole UI; a widget without one
/// above it (a test, a plugin previewed on its own) gets the standard look.
class GFCompact extends InheritedWidget {
  /// Creates the scope; [compact] true switches its subtree to compact mode.
  const GFCompact({super.key, required this.compact, required super.child});

  /// Whether compact display mode is on.
  final bool compact;

  /// Whether compact mode is on for [context]; false without a scope.
  static bool of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<GFCompact>()?.compact ??
      false;

  @override
  bool updateShouldNotify(GFCompact oldWidget) => compact != oldWidget.compact;
}

/// One explanation gathered by a [GFHelpScope]: what it explains ([title])
/// and the explanation itself.
@immutable
class GFHelpEntry {
  /// Creates an entry for [text], titled [title] when given, found in the
  /// card [section] and its block [subsection] when known.
  const GFHelpEntry(this.text, {this.title, this.section, this.subsection});

  /// The explanation.
  final String text;

  /// The name of what [text] explains (a pad's label), or null.
  final String? title;

  /// The card the explanation sits in (Riff's "Noises"), or null.
  final String? section;

  /// The block of that card (its "Sliding hand"), or null.
  final String? subsection;

  @override
  bool operator ==(Object other) =>
      other is GFHelpEntry &&
      other.text == text &&
      other.title == title &&
      other.section == section &&
      other.subsection == subsection;

  @override
  int get hashCode => Object.hash(text, title, section, subsection);
}

/// Names the card the [GFHelpText]s under it belong to, so the module's
/// help dialog can head their explanations with it.
class GFHelpSection extends InheritedWidget {
  /// Creates the section [title] around [child].
  const GFHelpSection({super.key, required this.title, required super.child});

  /// The card's name.
  final String title;

  @override
  bool updateShouldNotify(GFHelpSection oldWidget) => title != oldWidget.title;
}

/// Names the block of a card the [GFHelpText]s under it belong to: a
/// second level of heading in the module's help dialog.
class GFHelpSubsection extends InheritedWidget {
  /// Creates the subsection [title] around [child].
  const GFHelpSubsection({
    super.key,
    required this.title,
    required super.child,
  });

  /// The block's name.
  final String title;

  @override
  bool updateShouldNotify(GFHelpSubsection oldWidget) =>
      title != oldWidget.title;
}

/// Gathers the explanations of one module in compact mode, so they take no
/// line of their own: every [GFHelpText] (and every captioned
/// [GFPadToggle]) under the scope hands its sentence to it and draws
/// nothing, and a [GFHelpScopeButton] (in the module's header) opens them
/// all in one dialog.
///
/// Only what is built registers: an unopened tab or a closed fine-tuning
/// panel adds nothing, so the dialog explains what is on screen.
class GFHelpScope extends StatefulWidget {
  /// Creates the scope around [child].
  const GFHelpScope({super.key, required this.child});

  /// The module: its header and its panel.
  final Widget child;

  /// The nearest scope's state, or null outside any scope. Does not make
  /// [context] depend on it: the entries change through a notifier.
  static GFHelpScopeState? maybeOf(BuildContext context) => context
      .getInheritedWidgetOfExactType<_GFHelpScopeMarker>()
      ?.state;

  @override
  State<GFHelpScope> createState() => GFHelpScopeState();
}

/// The state of a [GFHelpScope]: the registered explanations, in the order
/// their widgets were first built (top to bottom, left to right).
class GFHelpScopeState extends State<GFHelpScope> {
  /// The explanations, published after each frame that changed them.
  final ValueNotifier<List<GFHelpEntry>> entries =
      ValueNotifier<List<GFHelpEntry>>(const []);

  /// Each registrant's entry, in registration order.
  final Map<Object, GFHelpEntry> _byOwner = {};

  /// Whether a post-frame publication is already scheduled.
  bool _publishScheduled = false;

  /// Records [entry] for [owner], replacing its previous one.
  void register(Object owner, GFHelpEntry entry) {
    if (_byOwner[owner] == entry) return;
    _byOwner[owner] = entry;
    _schedulePublish();
  }

  /// Forgets [owner]'s entry.
  void unregister(Object owner) {
    if (_byOwner.remove(owner) == null) return;
    _schedulePublish();
  }

  /// Publishes after the frame: registration happens while building, and
  /// the header listening to [entries] must not be rebuilt mid-build.
  void _schedulePublish() {
    if (_publishScheduled) return;
    _publishScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _publishScheduled = false;
      if (!mounted) return;
      final next = List<GFHelpEntry>.unmodifiable(_byOwner.values);
      if (!listEquals(next, entries.value)) entries.value = next;
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void dispose() {
    entries.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _GFHelpScopeMarker(state: this, child: widget.child);
}

/// Carries a [GFHelpScopeState] down the tree.
class _GFHelpScopeMarker extends InheritedWidget {
  const _GFHelpScopeMarker({required this.state, required super.child});

  final GFHelpScopeState state;

  @override
  bool updateShouldNotify(_GFHelpScopeMarker oldWidget) =>
      state != oldWidget.state;
}

/// An explanatory sentence of a panel.
///
/// In the standard look it is the sentence itself, in the panel's muted
/// caption style. In compact mode it takes no room: under a [GFHelpScope]
/// it hands the sentence to the module's "?" button, and without one it
/// shrinks to a small "?" of its own.
class GFHelpText extends StatefulWidget {
  /// Creates the help for [text], titled [title] in its dialog when given.
  const GFHelpText(
    this.text, {
    super.key,
    this.title,
    this.fontSize = 12,
    this.color = const Color(0xFF9D9DB0),
  });

  /// The explanation.
  final String text;

  /// The dialog's title in compact mode: the name of what the text explains.
  final String? title;

  /// Font size of the sentence in the standard look.
  final double fontSize;

  /// Colour of the sentence in the standard look.
  final Color color;

  @override
  State<GFHelpText> createState() => _GFHelpTextState();
}

class _GFHelpTextState extends State<GFHelpText> {
  /// The scope this sentence registered with, to leave it on dispose.
  GFHelpScopeState? _scope;

  @override
  Widget build(BuildContext context) {
    final compact = GFCompact.of(context);
    final scope = compact ? GFHelpScope.maybeOf(context) : null;
    _moveTo(scope);
    if (!compact) {
      return Text(
        widget.text,
        style: TextStyle(
          color: widget.color,
          fontSize: widget.fontSize,
          height: 1.45,
        ),
      );
    }
    if (scope != null) {
      scope.register(
        this,
        GFHelpEntry(
          widget.text,
          title: widget.title,
          section: context.getInheritedWidgetOfExactType<GFHelpSection>()?.title,
          subsection:
              context.getInheritedWidgetOfExactType<GFHelpSubsection>()?.title,
        ),
      );
      return const SizedBox.shrink();
    }
    return Align(
      alignment: Alignment.centerLeft,
      child: GFHelpButton(text: widget.text, title: widget.title),
    );
  }

  /// Leaves the previous scope when the sentence moved or compact mode
  /// went off.
  void _moveTo(GFHelpScopeState? scope) {
    if (_scope == scope) return;
    _scope?.unregister(this);
    _scope = scope;
  }

  @override
  void dispose() {
    _scope?.unregister(this);
    super.dispose();
  }
}

/// The module header's "?" in compact mode: opens every explanation its
/// [GFHelpScope] gathered, and draws nothing while there are none.
class GFHelpScopeButton extends StatelessWidget {
  /// Creates the button; it needs a [GFHelpScope] above it.
  const GFHelpScopeButton({super.key, this.tooltip});

  /// The button's tooltip.
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final scope = GFHelpScope.maybeOf(context);
    if (scope == null) return const SizedBox.shrink();
    return ValueListenableBuilder<List<GFHelpEntry>>(
      valueListenable: scope.entries,
      builder: (context, entries, _) {
        if (entries.isEmpty) return const SizedBox.shrink();
        return GFHelpButton(
          entries: entries,
          title: tooltip,
        );
      },
    );
  }
}

/// The compact mode's "?" button: a 22 px circle, with a 32 px touch area,
/// that opens [text] (or every one of [entries]) in a dialog.
class GFHelpButton extends StatelessWidget {
  /// Creates the button for [text] or [entries], with an optional [title].
  const GFHelpButton({super.key, this.text, this.entries, this.title})
      : assert(text != null || entries != null);

  /// The explanation the dialog shows.
  final String? text;

  /// Several explanations, each under its own title.
  final List<GFHelpEntry>? entries;

  /// The dialog's title, and the button's tooltip.
  final String? title;

  @override
  Widget build(BuildContext context) {
    final list = entries ?? [GFHelpEntry(text!)];
    return Tooltip(
      message: title ?? list.first.title ?? list.first.text,
      child: InkResponse(
        onTap: () => showGFHelp(context, entries: list, title: title),
        radius: 18,
        child: SizedBox(
          width: 32,
          height: 32,
          child: Center(
            child: Container(
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFF4A4A5A)),
              ),
              child: const Text(
                '?',
                style: TextStyle(
                  color: Color(0xFF9D9DB0),
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Shows [entries] in a plain dialog with an OK button: the compact mode's
/// help. Each entry with a title starts with it in bold.
Future<void> showGFHelp(
  BuildContext context, {
  required List<GFHelpEntry> entries,
  String? title,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: title == null ? null : Text(title),
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: _helpChildren(ctx, entries),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: Text(MaterialLocalizations.of(ctx).okButtonLabel),
        ),
      ],
    ),
  );
}

/// The help dialog's content: each card's name as a heading, each block's
/// name under it, then their explanations, in the order they are drawn.
List<Widget> _helpChildren(BuildContext context, List<GFHelpEntry> entries) {
  final theme = Theme.of(context);
  final children = <Widget>[];
  String? section;
  String? subsection;
  for (final entry in entries) {
    if (entry.section != null && entry.section != section) {
      section = entry.section;
      subsection = null;
      children.add(Padding(
        padding: EdgeInsets.only(top: children.isEmpty ? 0 : 20, bottom: 6),
        child: Text(
          section!,
          style: theme.textTheme.titleMedium?.copyWith(
            color: Colors.orange,
            fontWeight: FontWeight.w700,
          ),
        ),
      ));
    }
    if (entry.subsection != null && entry.subsection != subsection) {
      subsection = entry.subsection;
      children.add(Padding(
        padding: EdgeInsets.only(top: children.isEmpty ? 0 : 10, bottom: 4),
        child: Text(
          subsection!,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        ),
      ));
    } else if (children.isNotEmpty) {
      children.add(const SizedBox(height: 10));
    }
    children.add(_helpParagraph(entry));
  }
  return children;
}

/// One explanation of the help dialog: its title in bold, then its text.
Widget _helpParagraph(GFHelpEntry entry) {
  return Text.rich(
    TextSpan(
      children: [
        if (entry.title != null)
          TextSpan(
            text: '${entry.title}\n',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        TextSpan(text: entry.text),
      ],
    ),
    style: const TextStyle(height: 1.5),
  );
}
