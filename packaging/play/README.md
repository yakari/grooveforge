# Google Play store listing

Texts pasted by hand into Play Console (Grow users > Store presence > Main
store listing). They are not in `fastlane/` because F-Droid reads that
folder, and the full description here talks about Play's optional tips,
which the F-Droid build does not have.

- `short_description.<lang>.txt`: 80 characters max, same as fastlane's.
- `full_description.<lang>.txt`: 4000 characters max. Fastlane's text, minus
  one Xen paragraph to make room, with a closing paragraph about the tips.

Keep them in step with `fastlane/metadata/android/<lang>/` when the feature
list changes. The listing images are in fastlane (`images/icon.png`,
`images/featureGraphic.png`), shared with F-Droid.
