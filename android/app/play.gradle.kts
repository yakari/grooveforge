// Google Play only. Applied by build.gradle.kts when the build passes
// `-P play=true` (the release workflow does it for the Play bundle, alongside
// `--dart-define=GF_PLAY_STORE=true`). Every other build, F-Droid's and the
// GitHub APK, never reads this file.
//
// This is where Google Play Billing will go (a "tip" in-app purchase, since
// Play does not allow an outside donation link): the
// com.android.billingclient dependency, and the Kotlin code under
// src/play/kotlin added as a source directory. That library is not free
// software, so F-Droid's recipe deletes this file and src/play (its `rm:`
// list) before building and scanning.
//
// For now it only announces itself, so the -P play=true wiring can be checked
// before any billing code exists.

println("GrooveForge: Google Play build (play.gradle.kts applied)")
