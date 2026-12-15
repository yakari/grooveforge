# Google Play only

Code under this folder is compiled into the Google Play bundle only, through
`android/app/play.gradle.kts`, which `build.gradle.kts` applies when the build
passes `-P play=true`.

It is meant for Google Play Billing (a "tip" in-app purchase): Play does not
allow an outside donation link, and the billing library is not free software.
F-Droid's build recipe deletes this folder and `play.gradle.kts` (its `rm:`
list) before building, so nothing here may be needed by any other build.

Nothing is here yet. The folder exists so the F-Droid recipe can list it
before any billing code lands: `rm:` fails a build when a path is missing.
