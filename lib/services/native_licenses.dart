import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

/// Licences of the native code compiled into the app, added to the list
/// the Credits dialog opens (Flutter's licence page). Dart packages are
/// listed there on their own; C and C++ code built into the native
/// libraries is not, so each one whose licence asks for its notice to ship
/// with the binaries is registered here.
///
/// The texts are read from the vendored sources themselves (declared as
/// assets in pubspec.yaml), so the notice shown is the one in the tree.
void registerNativeLicenses() {
  LicenseRegistry.addLicense(_ymfm);
}

/// ymfm by Aaron Giles (BSD-3-Clause): the YM2612 and YM3812 cores of the
/// Chip module.
Stream<LicenseEntry> _ymfm() async* {
  final text =
      await rootBundle.loadString('native_audio/third_party/ymfm/LICENSE');
  yield LicenseEntryWithLineBreaks(const ['ymfm'], text);
}
