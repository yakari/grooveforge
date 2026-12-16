# Google Play only

Code under this folder is compiled into the Google Play bundle only, through
`android/app/play.gradle`, which `build.gradle.kts` applies when the build
passes `-P play=true`.

It holds Google Play Billing (optional "tip" in-app purchases): Play does not
allow an outside donation link, and the billing library is not free software.
F-Droid's build recipe deletes this folder and `play.gradle` (its `rm:`
list) before building, so nothing here may be needed by any other build.

- `kotlin/.../play/PlayTipsPlugin.kt`: the billing code, on the method channel
  `com.grooveforge/play_tips` (Dart side: `lib/services/play_tips.dart`).
  MainActivity finds it by name, so the other builds compile without it.
- `proguard-rules.pro`: keeps that class from R8, since nothing references it
  by type.
