import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../models/audio_port_id.dart';
import '../services/audio_graph.dart';
import '../services/rack_state.dart';
import 'patch_cable_edits.dart';
import 'patch_cable_overlay.dart';
import 'patch_harmony_links.dart';
import 'rack/slot_back_panel_widget.dart';

/// A jack a cable's end could be moved to: [port] on the module [slotId].
typedef PatchJack = ({String slotId, AudioPortId port});

/// Whether a jack can take the cable's end, and if not, why.
enum PatchJackStatus {
  /// The end is plugged here already.
  current,

  /// The jack takes the cable.
  free,

  /// A cable with these very ends already exists.
  taken,

  /// The cable would feed a module back into itself.
  loop,
}

/// Every jack, across the rack in its order, where one end of [cable] could
/// be plugged instead: compatible outputs for its start ([moveStart] true),
/// compatible inputs for its end. Jacks of the module at the other end are
/// left out, a cable from a module into itself being of no use.
List<(PatchJack, PatchJackStatus)> patchCableEndChoices(
  AudioGraph graph,
  RackState rack,
  PatchCable cable, {
  required bool moveStart,
}) {
  final fixedSlot = moveStart ? cable.toSlotId : cable.fromSlotId;
  final existing = {for (final c in allPatchCables(graph, rack.plugins)) c.id};
  final choices = <(PatchJack, PatchJackStatus)>[];
  for (final plugin in rack.plugins) {
    if (plugin.id == fixedSlot) continue;
    for (final port in SlotBackPanelWidget.portsFor(plugin)) {
      final fits =
          moveStart
              ? port.isOutput && port.compatibleWith(cable.toPort)
              : port.isInput && cable.fromPort.compatibleWith(port);
      if (!fits) continue;
      final jack = (slotId: plugin.id, port: port);
      // A MIDI end between modules with nothing to say to each other (Xen
      // into Riff) is no choice at all: left out rather than greyed.
      if (_isUseless(rack, cable, jack, moveStart)) continue;
      choices.add(
        (jack, _status(graph, rack, cable, jack, moveStart, existing)),
      );
    }
  }
  return choices;
}

/// Whether moving [cable]'s end to [jack] would make a MIDI cable that
/// carries nothing the receiving module can use.
bool _isUseless(
  RackState rack,
  PatchCable cable,
  PatchJack jack,
  bool moveStart,
) {
  if (!jack.port.isMidi) return false;
  final fromSlot = moveStart ? jack.slotId : cable.fromSlotId;
  final toSlot = moveStart ? cable.toSlotId : jack.slotId;
  return midiCableKindIn(rack, fromSlot, toSlot) == MidiCableKind.none;
}

/// Whether [jack] can take the moved end of [cable]; [existing] holds the
/// ids of the cables already in the patch.
PatchJackStatus _status(
  AudioGraph graph,
  RackState rack,
  PatchCable cable,
  PatchJack jack,
  bool moveStart,
  Set<String> existing,
) {
  final fromSlot = moveStart ? jack.slotId : cable.fromSlotId;
  final fromPort = moveStart ? jack.port : cable.fromPort;
  final toSlot = moveStart ? cable.toSlotId : jack.slotId;
  final toPort = moveStart ? cable.toPort : jack.port;
  final id = patchCableIdIn(rack, fromSlot, fromPort, toSlot, toPort);
  if (id == cable.id) return PatchJackStatus.current;
  if (existing.contains(id)) return PatchJackStatus.taken;
  if (patchCableWouldLoop(graph, rack, fromSlot, fromPort, toSlot)) {
    return PatchJackStatus.loop;
  }
  return PatchJackStatus.free;
}

/// Asks where to plug one end of [cable] instead: its start when
/// [moveStart] is true, its end otherwise. Lists the compatible jacks by
/// module name; those that cannot take it are shown greyed with the
/// reason. Returns the jack picked, or null when the user backs out.
Future<PatchJack?> showPatchCableEndPicker(
  BuildContext context, {
  required AudioGraph graph,
  required RackState rack,
  required PatchCable cable,
  required bool moveStart,
}) {
  final choices = patchCableEndChoices(
    graph,
    rack,
    cable,
    moveStart: moveStart,
  );
  return showModalBottomSheet<PatchJack>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder:
        (sheetContext) => _PatchCableEndSheet(
          rack: rack,
          moveStart: moveStart,
          choices: choices,
        ),
  );
}

/// The list of jacks offered by [showPatchCableEndPicker].
class _PatchCableEndSheet extends StatelessWidget {
  const _PatchCableEndSheet({
    required this.rack,
    required this.moveStart,
    required this.choices,
  });

  final RackState rack;
  final bool moveStart;
  final List<(PatchJack, PatchJackStatus)> choices;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final others = choices.where((c) => c.$2 != PatchJackStatus.current);
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.7,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(
                moveStart
                    ? l10n.patchCableMoveStartTitle
                    : l10n.patchCableMoveEndTitle,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            if (others.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                child: Text(l10n.patchCableNoOtherJack),
              )
            else
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final (jack, status) in choices)
                      _tile(context, l10n, jack, status),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// One jack: the module's name, the jack's label and, when it cannot
  /// take the cable, why.
  Widget _tile(
    BuildContext context,
    AppLocalizations l10n,
    PatchJack jack,
    PatchJackStatus status,
  ) {
    final label = jack.port.localizedLabel(l10n);
    final reason = switch (status) {
      PatchJackStatus.current => l10n.patchCableJackCurrent,
      PatchJackStatus.taken => l10n.patchCableJackTaken,
      PatchJackStatus.loop => l10n.patchCableJackLoop,
      PatchJackStatus.free => null,
    };
    final enabled = status == PatchJackStatus.free;
    return ListTile(
      enabled: enabled,
      leading: Icon(Icons.circle, size: 14, color: jack.port.color),
      title: Text(patchModuleName(l10n, rack, jack.slotId)),
      subtitle: Text(reason == null ? label : '$label · $reason'),
      trailing:
          status == PatchJackStatus.current ? const Icon(Icons.check) : null,
      onTap: enabled ? () => Navigator.of(context).pop(jack) : null,
    );
  }
}
