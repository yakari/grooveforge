import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge/constants/distribution.dart';

/// Checks which installs may show the Liberapay link. The test binary is
/// built without GF_PLAY_STORE, like the GitHub and F-Droid builds.
void main() {
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  test('a sideloaded Android install (GitHub APK) shows the link', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(donationLinkAllowed(installerStore: null), isTrue);
  });

  test('an F-Droid install shows the link', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(donationLinkAllowed(installerStore: 'org.fdroid.fdroid'), isTrue);
  });

  test('a Play Store install hides the link', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(donationLinkAllowed(installerStore: kPlayStoreInstaller), isFalse);
  });

  test('iOS hides the link', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(donationLinkAllowed(installerStore: null), isFalse);
  });

  test('desktop shows the link', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    expect(donationLinkAllowed(installerStore: null), isTrue);
  });

  test('the Play build flag is off unless the build passes it', () {
    expect(kPlayStoreBuild, isFalse);
  });
}
