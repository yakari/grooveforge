import 'package:flutter/foundation.dart';

/// Where this build of GrooveForge is distributed, and what that allows.
///
/// Google Play and the App Store forbid linking to an outside donation page
/// from inside the app (a donation to the developer must go through their own
/// billing). F-Droid, the GitHub releases and the web demo have no such rule.
///
/// The Play Store bundle is the only build that has to opt out: the release
/// workflow builds it with `--dart-define=GF_PLAY_STORE=true`. Every other
/// build, F-Droid's included, keeps the default, so F-Droid's build recipe
/// needs no change.
const bool kPlayStoreBuild = bool.fromEnvironment('GF_PLAY_STORE');

/// The developer's Liberapay page.
const String kLiberapayUrl = 'https://liberapay.com/yakari';

/// The published website (English; French pages are under `fr/`).
const String kWebsiteUrl = 'https://yakari.github.io/grooveforge/';

/// The website's home page in [languageCode] when the site has it (English
/// and French), in English otherwise.
String websiteUrlFor(String languageCode) =>
    languageCode == 'fr' ? '${kWebsiteUrl}fr/' : kWebsiteUrl;

/// Package name Android reports as the installer of an app that came from
/// Google Play.
const String kPlayStoreInstaller = 'com.android.vending';

/// Whether the app may show a link to [kLiberapayUrl].
///
/// False on the Play Store build and on iOS, whose only distribution channel
/// is the App Store. Read [defaultTargetPlatform] rather than `dart:io` so the
/// check also compiles for the web demo.
///
/// [installerStore] is the store that installed the app, as `PackageInfo`
/// reports it (null when it was sideloaded, as a GitHub APK is). A Play
/// install hides the link even when the bundle was built without
/// [kPlayStoreBuild], so a release built by hand cannot leak it to Play.
bool donationLinkAllowed({required String? installerStore}) {
  if (kPlayStoreBuild) return false;
  if (installerStore == kPlayStoreInstaller) return false;
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) return false;
  return true;
}
