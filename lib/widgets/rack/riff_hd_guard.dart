import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../services/audio_engine.dart';
import '../../services/sound_library.dart';
import '../sound_library_card.dart';

/// Watches a Riff slot's HD switch: turned on while the FG460s pack is not
/// installed, it offers the pack for download in a dialog. Closed without
/// downloading, HD is switched back off, so the panel never shows a switch
/// that does nothing.
///
/// Native platforms only: the web build has no sound library.
class RiffHdGuard extends StatefulWidget {
  const RiffHdGuard({
    super.key,
    required this.plugin,
    required this.descriptor,
    required this.paramNotifier,
    required this.child,
  });

  /// The slot's live plugin, whose HD parameter is read and reset.
  final GFPlugin plugin;

  /// Riff's descriptor, to find the HD parameter's id.
  final GFPluginDescriptor descriptor;

  /// Bumped on every parameter change of the slot.
  final ValueNotifier<int> paramNotifier;

  /// The slot's panel.
  final Widget child;

  @override
  State<RiffHdGuard> createState() => _RiffHdGuardState();
}

class _RiffHdGuardState extends State<RiffHdGuard> {
  /// Whether HD was on at the last parameter change.
  bool _wasOn = false;

  /// Whether the dialog is open: a second change must not open another.
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    _wasOn = _hdOn();
    widget.paramNotifier.addListener(_onParamChanged);
  }

  @override
  void didUpdateWidget(RiffHdGuard old) {
    super.didUpdateWidget(old);
    if (old.paramNotifier != widget.paramNotifier) {
      old.paramNotifier.removeListener(_onParamChanged);
      widget.paramNotifier.addListener(_onParamChanged);
      _wasOn = _hdOn();
    }
  }

  @override
  void dispose() {
    widget.paramNotifier.removeListener(_onParamChanged);
    super.dispose();
  }

  /// Id of the HD parameter, or null for a descriptor without one.
  int? get _hdParamId {
    for (final p in widget.descriptor.parameters) {
      if (p.id == 'hd') return p.paramId;
    }
    return null;
  }

  bool _hdOn() {
    final id = _hdParamId;
    return id != null && widget.plugin.getParameter(id) >= 0.5;
  }

  /// Opens the dialog when HD has just been switched on without the pack.
  void _onParamChanged() {
    final on = _hdOn();
    final turnedOn = on && !_wasOn;
    _wasOn = on;
    if (!turnedOn || _asking || kIsWeb) return;
    final engine = context.read<AudioEngine>();
    if (kFg460sFolkGuitar.isInstalledIn(engine.loadedSoundfonts)) return;
    _askForPack();
  }

  Future<void> _askForPack() async {
    _asking = true;
    final message = AppLocalizations.of(context)!.riffHdNeedsPack;
    final installed = await showSoundLibraryDialog(
      context,
      kFg460sFolkGuitar,
      message,
    );
    _asking = false;
    if (installed || !mounted) return;
    final id = _hdParamId;
    if (id == null) return;
    widget.plugin.setParameter(id, 0.0);
    _wasOn = false;
    widget.paramNotifier.value++;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
