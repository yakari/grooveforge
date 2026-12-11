import 'package:flutter/material.dart';

import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/audio_looper_plugin_instance.dart';
import '../../models/bass_generator_plugin_instance.dart';
import '../../models/drum_generator_plugin_instance.dart';
import '../../models/plugin_instance.dart';
import '../../services/audio_looper_engine.dart';
import '../../services/bass_generator_engine.dart';
import '../../services/drum_generator_engine.dart';
import '../../services/rack_state.dart';

/// The pieces of a rack slot's frame shared by its two faces: the front
/// (controls) and the back (jacks and cables). Both faces use them, so a
/// module looks like the same unit whichever side the player is looking at.

/// The header band: tinted with the module's [family] colour and set apart
/// from the panel under it by a line of the same colour.
BoxDecoration rackHeaderBand(Color family) => BoxDecoration(
      color: family.withValues(alpha: 0.13),
      border: Border(
        bottom: BorderSide(color: family.withValues(alpha: 0.35)),
      ),
    );

/// The family's 3 px stripe down a module's whole left edge, on either
/// face: where a module starts and ends, and what kind it is.
///
/// Meant as the last child of the slot's [Stack].
class RackFamilyStripe extends StatelessWidget {
  const RackFamilyStripe({super.key, required this.color});

  /// The module family's colour.
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 0,
      top: 0,
      bottom: 0,
      width: 3,
      child: ColoredBox(color: color),
    );
  }
}

/// The button in a module's header that turns the whole rack around.
///
/// On the front it shows the back, where the jacks and cables are; on the
/// back it shows the front, where the controls are. Its icons are the app
/// bar toggle's, so both buttons read as the same action. The
/// tooltip says which face comes next, so the button reads the same on a
/// phone (long press) and on a desktop (hover).
class RackFaceFlipButton extends StatelessWidget {
  const RackFaceFlipButton({
    super.key,
    required this.toBack,
    required this.onPressed,
  });

  /// True on the front panel: the button shows the back.
  final bool toBack;

  /// Turns the rack around.
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return IconButton(
      icon: Icon(
        // The same icons as the app bar's patch view toggle.
        toBack ? Icons.cable_outlined : Icons.view_agenda_outlined,
        size: 18,
        color: Colors.white54,
      ),
      tooltip: toBack ? l10n.rackFlipToBack : l10n.rackFlipToFront,
      // Tight, like the header's other icons: on a narrow phone every dp
      // it takes comes off the module's name.
      padding: const EdgeInsets.symmetric(horizontal: 2),
      constraints: const BoxConstraints(minWidth: 28, minHeight: 32),
      onPressed: onPressed,
    );
  }
}

/// Asks before removing the module [slotId] from the rack, then removes it.
///
/// Shared by both faces: the front header (its × button or ⋮ menu) and the
/// back header's × button.
void confirmRemoveModule(BuildContext context, String slotId) {
  final l10n = AppLocalizations.of(context)!;
  final rack = context.read<RackState>();
  showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: Colors.grey[900],
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text(
        l10n.rackRemovePlugin,
        style: const TextStyle(color: Colors.white),
      ),
      content: Text(
        l10n.rackRemovePluginConfirm,
        style: const TextStyle(color: Colors.white70),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(l10n.cancelButton),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: Colors.redAccent,
            foregroundColor: Colors.white,
          ),
          onPressed: () {
            Navigator.pop(ctx);
            rack.removePlugin(slotId);
          },
          child: Text(l10n.rackRemove),
        ),
      ],
    ),
  );
}

/// The × in a module's back header: removes the module, after asking.
///
/// The back has no ⋮ menu, so the button stays on a phone too; tight, like
/// [RackFaceFlipButton], so the name keeps its room.
class RackRemoveButton extends StatelessWidget {
  const RackRemoveButton({super.key, required this.slotId});

  /// The module to remove.
  final String slotId;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.close, size: 18, color: Colors.white38),
      tooltip: AppLocalizations.of(context)!.rackRemovePlugin,
      padding: const EdgeInsets.symmetric(horizontal: 2),
      constraints: const BoxConstraints(minWidth: 28, minHeight: 32),
      onPressed: () => confirmRemoveModule(context, slotId),
    );
  }
}

/// Adds a copy of [plugin] right under it (see [RackState.duplicatePlugin]),
/// then starts what the copy plays with, as the add menu does for a new
/// module: a drum or bass session, an audio looper clip.
///
/// With every MIDI channel taken, says so instead.
void duplicateModule(BuildContext context, PluginInstance plugin) {
  final l10n = AppLocalizations.of(context)!;
  final result = context.read<RackState>().duplicatePlugin(
    plugin.id,
    copyName: l10n.rackDuplicateCopyName,
  );
  if (result.outcome == DuplicateOutcome.noFreeChannel) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(l10n.rackAddNoFreeMidiChannel)),
    );
    return;
  }
  final copy = result.copy;
  if (copy is DrumGeneratorPluginInstance) {
    context.read<DrumGeneratorEngine>().ensureSession(copy.id, copy);
  } else if (copy is BassGeneratorPluginInstance) {
    context.read<BassGeneratorEngine>().ensureSession(copy.id, copy);
  } else if (copy is AudioLooperPluginInstance) {
    context.read<AudioLooperEngine>().createClip(copy.id);
  }
}
