import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The user's display density: the standard look, or compact mode.
///
/// Compact mode shrinks the module panels, the slot headers and the top of
/// the rack so that several modules fit one screen: smaller knobs and
/// selectors, explanations folded into a "?" button, the MIDI controller
/// list behind a header button instead of a card. The app hands the value
/// down to every widget through `GFCompact` (grooveforge_plugin_ui).
class DisplayDensity extends ChangeNotifier {
  /// Shared-preferences key of the setting.
  static const String _compactKey = 'display_compact';

  bool _compact = false;

  /// Loads the saved setting; until it arrives the standard look shows.
  DisplayDensity() {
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
    final saved = prefs.getBool(_compactKey) ?? false;
    if (saved == _compact) return;
    _compact = saved;
    notifyListeners();
  }
}
