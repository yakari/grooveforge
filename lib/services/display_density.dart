import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The user's display density: the standard look, or compact mode.
///
/// Compact mode shrinks the module panels, the slot headers and the top of
/// the rack so that several modules fit one screen: smaller knobs and
/// selectors, explanations folded into a "?" button, the MIDI controller
/// list behind a header button instead of a card. The app hands the value
/// down to every widget through `GFCompact` (grooveforge_plugin_ui).
///
/// Until the user picks one in Preferences, the density follows the device:
/// compact on a phone, a foldable included even unfolded, standard on a
/// tablet or a computer ([isHandsetDevice]). Once picked, the choice is
/// saved and kept.
class DisplayDensity extends ChangeNotifier {
  /// Shared-preferences key of the setting.
  static const String _compactKey = 'display_compact';

  bool _compact = false;

  /// Tells whether this device is a phone, for the default density.
  final Future<bool> Function() _isHandset;

  /// Loads the saved setting, or the device's default when there is none;
  /// until it arrives the standard look shows. [isHandset] stands in for
  /// [isHandsetDevice] in tests.
  DisplayDensity({Future<bool> Function()? isHandset})
      : _isHandset = isHandset ?? isHandsetDevice {
    _load();
  }

  /// Whether compact mode is on.
  bool get compact => _compact;

  /// Turns compact mode on or off, and saves the choice.
  Future<void> setCompact(bool value) async {
    if (value == _compact) return;
    _compact = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_compactKey, value);
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getBool(_compactKey) ?? await _isHandset();
    if (saved == _compact) return;
    _compact = saved;
    notifyListeners();
  }
}

/// Whether this device is held in the hand like a phone: what the display
/// defaults follow.
///
/// Not the window's width: an unfolded Galaxy Z Fold is as wide as a small
/// tablet, but held and used as a phone. So:
/// - Android asks the system ([MainActivity.isHandset]): a foldable, by its
///   hinge sensor, or a screen under 600 dp on its smallest side;
/// - iOS: a screen under 600 dp on its smallest side (an iPhone, not an
///   iPad);
/// - a computer or the web: never.
Future<bool> isHandsetDevice() async {
  if (kIsWeb) return false;
  switch (defaultTargetPlatform) {
    case TargetPlatform.android:
      try {
        const channel =
            MethodChannel('com.grooveforge.grooveforge/audio_config');
        return await channel.invokeMethod<bool>('isHandset') ?? false;
      } on PlatformException {
        return false;
      } on MissingPluginException {
        return false;
      }
    case TargetPlatform.iOS:
      final view = PlatformDispatcher.instance.implicitView;
      if (view == null) return false;
      final size = view.physicalSize / view.devicePixelRatio;
      return size.shortestSide < 600;
    default:
      return false;
  }
}
