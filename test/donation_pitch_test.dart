import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge/services/donation_pitch.dart';

/// Checks the pitch files shipped in assets/donation, so a hand edit that
/// breaks the format fails here rather than in Preferences.
void main() {
  for (final language in DonationPitches.languages) {
    group('pitches_$language.yaml', () {
      late DonationPitches pitches;

      setUpAll(() {
        final file = File('assets/donation/pitches_$language.yaml');
        pitches = DonationPitches.fromYaml(file.readAsStringSync());
      });

      test('has phrases, templates and items', () {
        expect(pitches.phrases, isNotEmpty);
        expect(pitches.templates, isNotEmpty);
        expect(pitches.items, isNotEmpty);
      });

      test('every template has exactly one {item}', () {
        for (final template in pitches.templates) {
          expect('{item}'.allMatches(template).length, 1, reason: template);
        }
      });

      test('phrases and items have no placeholder left', () {
        for (final line in [...pitches.phrases, ...pitches.items]) {
          expect(line.contains('{'), isFalse, reason: line);
        }
      });

      test('no template puts de or à before an item', () {
        // French items carry their own article: "de {item}" would give
        // "de le …" or "de des …".
        final contraction = RegExp(r"\b(de|à|d')\s*\{item\}");
        for (final template in pitches.templates) {
          expect(contraction.hasMatch(template), isFalse, reason: template);
        }
      });

      test('draws give finished lines, phrases included', () {
        final random = Random(42);
        final drawn = [for (var i = 0; i < 300; i++) pitches.draw(random)!];
        expect(drawn.every((line) => !line.contains('{')), isTrue);
        expect(drawn.any(pitches.phrases.contains), isTrue);
      });
    });
  }

  test('a file with only phrases still draws', () {
    final pitches = DonationPitches.fromYaml('phrases:\n  - Hello\n');
    expect(pitches.draw(Random(1)), 'Hello');
  });

  test('an empty or malformed file draws nothing', () {
    expect(DonationPitches.fromYaml('').draw(Random(1)), isNull);
    expect(DonationPitches.fromYaml('phrases: 3').draw(Random(1)), isNull);
  });
}
