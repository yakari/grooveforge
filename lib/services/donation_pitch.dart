import 'dart:math';

import 'package:flutter/services.dart' show AssetBundle;
import 'package:yaml/yaml.dart';

/// The humorous lines shown next to the Liberapay button in Preferences, for
/// one language.
///
/// They live in `assets/donation/pitches_<language>.yaml` so they can be
/// edited without touching code; that file's header explains the format. A
/// line is either a hand-written [phrases] entry or a [templates] entry whose
/// `{item}` is replaced by one of the [items].
class DonationPitches {
  /// Creates the lists for one language. [templates] and [items] are used
  /// together, so both must be non-empty for combinations to be drawn.
  const DonationPitches({
    required this.phrases,
    required this.templates,
    required this.items,
  });

  /// Complete lines, shown as they are.
  final List<String> phrases;

  /// Lines with an `{item}` placeholder.
  final List<String> templates;

  /// What replaces `{item}` in a template.
  final List<String> items;

  /// One draw in [phraseShare] gives a hand-written phrase, the others a
  /// template filled with an item. There are far more combinations than
  /// phrases, so without this the phrases would almost never come up.
  static const int phraseShare = 3;

  /// The languages that have a pitch file. Others fall back to English.
  static const Set<String> languages = {'en', 'fr'};

  /// Parses a pitch file. Missing lists are read as empty.
  factory DonationPitches.fromYaml(String source) {
    final doc = loadYaml(source);
    final map = doc is YamlMap ? doc : YamlMap();
    return DonationPitches(
      phrases: _stringList(map['phrases']),
      templates: _stringList(map['templates']),
      items: _stringList(map['items']),
    );
  }

  /// Loads the pitch file for [languageCode] from [bundle], or the English
  /// one when that language has none.
  static Future<DonationPitches> load(
    AssetBundle bundle,
    String languageCode,
  ) async {
    final language = languages.contains(languageCode) ? languageCode : 'en';
    final source =
        await bundle.loadString('assets/donation/pitches_$language.yaml');
    return DonationPitches.fromYaml(source);
  }

  /// Draws one line with [random], or null when the file has nothing usable
  /// (the caller then shows its fixed subtitle).
  String? draw(Random random) {
    final canCombine = templates.isNotEmpty && items.isNotEmpty;
    if (phrases.isEmpty && !canCombine) return null;

    // Phrase when the dice say so, or when there is nothing to combine.
    final pickPhrase = phrases.isNotEmpty &&
        (!canCombine || random.nextInt(phraseShare) == 0);
    if (pickPhrase) return phrases[random.nextInt(phrases.length)];

    final template = templates[random.nextInt(templates.length)];
    final item = items[random.nextInt(items.length)];
    return template.replaceAll('{item}', item);
  }

  /// Reads a YAML list as trimmed, non-empty strings; anything else is
  /// ignored so a stray entry in the file cannot break Preferences.
  static List<String> _stringList(Object? node) {
    if (node is! YamlList) return const [];
    return [
      for (final entry in node)
        if (entry != null && entry.toString().trim().isNotEmpty)
          entry.toString().trim(),
    ];
  }
}
