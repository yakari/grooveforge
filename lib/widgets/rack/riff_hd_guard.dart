import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../services/audio_engine.dart';
import '../../services/sound_library.dart';
import '../sound_library_card.dart';

/// Watches a Riff slot's HD switch and guitar: HD on with a guitar whose
/// pack is not installed (the FG460s for the folk, the FreePats nylon for
/// the classical), it offers that pack for download in a dialog. Closed
/// without downloading, HD is switched back off, so the panel never shows
/// a switch that does nothing.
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

  /// The slot's live plugin, whose HD and guitar parameters are read.
  final GFPlugin plugin;

  /// Riff's descriptor, to find those parameters.
  final GFPluginDescriptor descriptor;

  /// Bumped on every parameter change of the slot.
  final ValueNotifier<int> paramNotifier;

  /// The slot's panel.
  final Widget child;

  @override
  State<RiffHdGuard> createState() => _RiffHdGuardState();
}

class _RiffHdGuardState extends State<RiffHdGuard> {
  /// The pack HD needed at the last parameter change, or null.
  SoundLibraryItem? _wanted;

  /// Whether the dialog is open: a second change must not open another.
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    _wanted = _packWanted();
    widget.paramNotifier.addListener(_onParamChanged);
  }

  @override
  void didUpdateWidget(RiffHdGuard old) {
    super.didUpdateWidget(old);
    if (old.paramNotifier != widget.paramNotifier) {
      old.paramNotifier.removeListener(_onParamChanged);
      widget.paramNotifier.addListener(_onParamChanged);
      _wanted = _packWanted();
    }
  }

  @override
  void dispose() {
    widget.paramNotifier.removeListener(_onParamChanged);
    super.dispose();
  }

  /// The descriptor's parameter [id], or null.
  GFDescriptorParameter? _param(String id) {
    for (final p in widget.descriptor.parameters) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// The parameter [id]'s value in its own units (the guitar: 0 electric,
  /// 1 folk, 2 classical), or null without it.
  double? _value(String id) {
    final p = _param(id);
    if (p == null) return null;
    return p.min + widget.plugin.getParameter(p.paramId) * (p.max - p.min);
  }

  /// The pack HD plays from now, or null when HD is off or on the electric.
  SoundLibraryItem? _packWanted() {
    if ((_value('hd') ?? 0) < 0.5) return null;
    return switch ((_value('guitar') ?? 0).round()) {
      1 => kFg460sFolkGuitar,
      2 => kFreePatsClassicalGuitar,
      _ => null,
    };
  }

  /// Opens the dialog when HD starts needing a pack that is not installed:
  /// switched on, or moved to the other acoustic guitar.
  void _onParamChanged() {
    final wanted = _packWanted();
    final changed = wanted != _wanted;
    _wanted = wanted;
    if (wanted == null || !changed || _asking || kIsWeb) return;
    final engine = context.read<AudioEngine>();
    if (wanted.isInstalledIn(engine.loadedSoundfonts)) return;
    _askForPack(wanted);
  }

  Future<void> _askForPack(SoundLibraryItem pack) async {
    _asking = true;
    final loc = AppLocalizations.of(context)!;
    final message =
        pack == kFreePatsClassicalGuitar
            ? loc.riffHdNeedsNylonPack
            : loc.riffHdNeedsPack;
    final installed = await showSoundLibraryDialog(context, pack, message);
    _asking = false;
    if (installed || !mounted) return;
    final hd = _param('hd');
    if (hd == null) return;
    widget.plugin.setParameter(hd.paramId, 0.0);
    _wanted = null;
    widget.paramNotifier.value++;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
