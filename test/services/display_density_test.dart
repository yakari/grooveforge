// Tests for the default display density.
//
// Compact mode is the default on a phone, a foldable included even
// unfolded, and the standard look on a tablet or a computer. A choice the
// user made in Preferences is kept whatever the device.

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:grooveforge/services/display_density.dart';

/// Waits for [density] to finish loading.
Future<void> loaded(DisplayDensity density) =>
    Future<void>.delayed(const Duration(milliseconds: 10));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('with nothing saved, a phone opens in compact mode', () async {
    SharedPreferences.setMockInitialValues({});
    final density = DisplayDensity(isHandset: () async => true);
    await loaded(density);
    expect(density.compact, isTrue);
  });

  test('with nothing saved, a tablet or a computer keeps the standard look',
      () async {
    SharedPreferences.setMockInitialValues({});
    final density = DisplayDensity(isHandset: () async => false);
    await loaded(density);
    expect(density.compact, isFalse);
  });

  test("the user's choice wins over the device's default", () async {
    SharedPreferences.setMockInitialValues({'display_compact': false});
    final density = DisplayDensity(isHandset: () async => true);
    await loaded(density);
    expect(density.compact, isFalse);

    await density.setCompact(true);
    final again = DisplayDensity(isHandset: () async => false);
    await loaded(again);
    expect(again.compact, isTrue, reason: 'saved, so kept on any device');
  });

  test('a computer is no phone', () async {
    for (final platform in [
      TargetPlatform.linux,
      TargetPlatform.macOS,
      TargetPlatform.windows,
    ]) {
      debugDefaultTargetPlatformOverride = platform;
      expect(await isHandsetDevice(), isFalse, reason: '$platform');
    }
    debugDefaultTargetPlatformOverride = null;
  });
}
