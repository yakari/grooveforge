import 'gf_localized_text.dart';
import 'gf_plugin_descriptor.dart';

// ─────────────────────────────────────────────────────────────
//  Panel layout model (`ui: layout: panel`)
// ─────────────────────────────────────────────────────────────
//
// A module panel is a *front panel* — what is played or changed during a
// song, always visible — plus a collapsible *fine-tuning* panel holding
// everything else. Each part is made of cards (the descriptor's groups), and
// each card of blocks: an optional subtitle, some controls and an optional
// one-sentence caption. On a wide screen a card's blocks sit side by side; on
// a phone each card becomes a tab and its blocks stack.
//
// The types below describe that structure and the rules that make it react
// to the plugin's state: hide what does not apply, lock a choice that cannot
// change, and pick the caption that matches the current settings.

/// Reads a parameter's current raw (un-normalised) value by its descriptor
/// id, or returns null when the descriptor has no such parameter.
///
/// Every condition below is evaluated through one of these, so the model
/// stays free of any plugin instance or engine.
typedef GFRawValueOf = double? Function(String paramId);

/// Which part of a module's panel a group (a card) belongs to.
enum GFPanelZone {
  /// Always visible: what the player plays or changes during a song.
  front,

  /// Behind the collapsible "Fine tuning" bar: set once, then left alone.
  fine,
}

/// A condition made of parameter ranges that must **all** hold, e.g. "Folk
/// or Classical guitar, and simulated strings" for Riff's body knob.
///
/// Each range is a [GFGroupActiveWhen], the same `param` / `atLeast` /
/// `atMost` triple `activeWhen` already uses, so `.gfpd` authors learn a
/// single syntax. A condition with no range always holds.
class GFCondition {
  /// The ranges, all of which must hold.
  final List<GFGroupActiveWhen> ranges;

  const GFCondition(this.ranges);

  /// Whether every range holds for the current parameter values.
  ///
  /// A range naming a parameter the plugin does not have counts as holding
  /// (see [GFGroupActiveWhen.matches]): a typo in a `.gfpd` shows a control
  /// rather than hiding it with no way to tell why.
  bool holds(GFRawValueOf rawValueOf) =>
      ranges.every((range) => range.matches(rawValueOf));
}

/// One sentence explaining a block or a control, optionally shown only in
/// some states.
///
/// A block lists several, first match wins: Riff's strings selector explains
/// why it is locked on the electric guitar, what the recorded strings are
/// once they are chosen, and otherwise invites the player to try them.
class GFCaption {
  /// The sentence in the default language (see [GFLocalizedText.defaultText]).
  final String text;

  /// The sentence in every language the `.gfpd` provides, or null when it
  /// was written as a plain string.
  final GFLocalizedText? localizedText;

  /// When this caption applies, or null for "always" (the fallback entry,
  /// usually written last).
  final GFCondition? when;

  const GFCaption({required this.text, this.localizedText, this.when});

  /// [text] in [languageCode], falling back to the default text.
  String textIn(String languageCode) =>
      localizedText?.resolve(languageCode) ?? text;

  /// Whether this caption applies to the current parameter values.
  bool appliesTo(GFRawValueOf rawValueOf) => when?.holds(rawValueOf) ?? true;
}

/// "While [when] holds, this control cannot change: it shows [value]."
///
/// For a choice that does not exist in some state, shown greyed out on the
/// value that does apply, with a caption saying why. Riff's electric guitar
/// has no recordings, so its strings selector is locked on Simulated.
class GFControlLock {
  /// When the control is locked.
  final GFCondition when;

  /// The raw value the control shows while locked.
  final double value;

  const GFControlLock({required this.when, required this.value});
}

/// A block inside a card: an optional subtitle, its controls and the
/// sentence that explains them.
///
/// A group written with a plain `controls:` list is one block without a
/// subtitle; `blocks:` splits a group into several, which a wide screen lays
/// side by side.
class GFDescriptorBlock {
  /// The block's subtitle, or null for none.
  ///
  /// Holds the default text when the `.gfpd` gives it in several languages;
  /// use [labelIn] for the player's language.
  final String? label;

  /// The subtitle in every language the `.gfpd` provides, or null.
  final GFLocalizedText? localizedLabel;

  /// The block's controls, in display order.
  final List<GFDescriptorControl> controls;

  /// The block's captions, first applicable one shown (see [captionFor]).
  /// Empty when the block needs no explanation.
  final List<GFCaption> captions;

  /// When the block is shown, or null for always. A hidden block takes no
  /// room: it is not drawn dimmed.
  final GFCondition? visibleWhen;

  /// Whether a wide screen puts this block under another one, in the same
  /// column, instead of beside it. It keeps a card narrow enough to share
  /// its row. `below: true` puts it under the previous block; `below: <n>`
  /// under the group's block [belowBlock] (counted from 0), so a phone,
  /// which stacks every block in declared order anyway, keeps that order:
  /// the Amp's output follows its preamp on a phone but sits under its
  /// model on a desktop.
  final bool below;

  /// The index of the block this one goes [below], or null for the
  /// previous one.
  final int? belowBlock;

  /// At most this many knobs per row on a wide screen, or null for as many
  /// as fit. Two rows of two keep the Amp's preamp narrow; a phone keeps
  /// its own rows.
  final int? knobsPerRow;

  const GFDescriptorBlock({
    required this.controls,
    this.label,
    this.localizedLabel,
    this.captions = const [],
    this.visibleWhen,
    this.below = false,
    this.belowBlock,
    this.knobsPerRow,
  });

  /// [label] in [languageCode], or null when the block has no subtitle.
  String? labelIn(String languageCode) =>
      localizedLabel?.resolve(languageCode) ?? label;

  /// Whether the block is shown for the current parameter values.
  bool isVisible(GFRawValueOf rawValueOf) =>
      visibleWhen?.holds(rawValueOf) ?? true;

  /// The first caption that applies to the current parameter values, or
  /// null when none does (or the block has none).
  GFCaption? captionFor(GFRawValueOf rawValueOf) {
    for (final caption in captions) {
      if (caption.appliesTo(rawValueOf)) return caption;
    }
    return null;
  }
}
