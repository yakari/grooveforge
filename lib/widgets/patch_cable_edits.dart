import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;

import '../audio/routing_plan.dart' show BackendCapabilities;
import '../audio/routing_plan_builder.dart'
    show wouldCauseSharedStatefulEffect, wouldExceedEffectFanIn;
import '../l10n/app_localizations.dart';
import '../models/audio_port_id.dart';
import '../services/audio_graph.dart';
import '../services/rack_state.dart';
import 'patch_cable_overlay.dart';
import 'patch_harmony_links.dart';
import 'rack/gfpa_label.dart';

/// Why a cable was not plugged in. Each kind becomes a message the patch
/// view shows the user (see [patchRefusalText]).
sealed class PatchRefusal {
  const PatchRefusal();
}

/// The cable would close a loop: a module feeding its own input.
class PatchCycleRefusal extends PatchRefusal {
  const PatchCycleRefusal();
}

/// The cable would make one stateful effect (a reverb, a delay…) receive
/// two different signal paths, which the audio engine cannot run on a
/// single instance. [effectSlotId] is the effect concerned.
class PatchSharedEffectRefusal extends PatchRefusal {
  const PatchSharedEffectRefusal(this.effectSlotId);
  final String effectSlotId;
}

/// The cable would give an effect a second source on a backend that runs
/// an effect for one source only (Android): the second would play dry.
/// [effectSlotId] is the effect concerned.
class PatchEffectFanInRefusal extends PatchRefusal {
  const PatchEffectFanInRefusal(this.effectSlotId);
  final String effectSlotId;
}

/// A MIDI cable between two modules that have nothing to say to each other:
/// Jam Mode or Xen into an instrument that follows no scale, a module other
/// than a keyboard into Jam Mode, notes into the Autotune.
class PatchHarmonyRefusal extends PatchRefusal {
  const PatchHarmonyRefusal(this.fromSlotId, this.toSlotId);
  final String fromSlotId;
  final String toSlotId;
}

/// Any other rule of the audio graph, such as the same cable twice.
/// [message] is the graph's own wording, shown as is.
class PatchOtherRefusal extends PatchRefusal {
  const PatchOtherRefusal(this.message);
  final String message;
}

/// Plugs a cable from [fromSlotId]'s output [fromPort] into [toSlotId]'s
/// input [toPort], wherever such a cable is stored: an [AudioGraph]
/// connection for notes and audio, the modules' fields for a harmony link
/// (see patch_harmony_links.dart).
///
/// [caps] is the audio backend whose limits apply; null means the one this
/// device runs ([patchBackendCapabilities]). Tests pass one explicitly.
///
/// Returns null once plugged, or why it was refused; nothing changes then.
PatchRefusal? connectPatchCable(
  AudioGraph graph,
  RackState rack, {
  required String fromSlotId,
  required AudioPortId fromPort,
  required String toSlotId,
  required AudioPortId toPort,
  BackendCapabilities? caps,
}) {
  if (fromPort.isMidi) {
    final kind = midiCableKindIn(rack, fromSlotId, toSlotId);
    if (kind == MidiCableKind.none) {
      return PatchHarmonyRefusal(fromSlotId, toSlotId);
    }
    if (kind != MidiCableKind.notes) {
      connectHarmonyLink(rack, kind, fromSlotId, toSlotId);
      return null;
    }
  }
  final conflict = _sharedEffectConflict(
    graph,
    rack,
    fromSlotId,
    fromPort,
    toSlotId,
    toPort,
  );
  if (conflict != null) return PatchSharedEffectRefusal(conflict);
  final fanIn = wouldExceedEffectFanIn(
    plugins: rack.plugins,
    graph: graph,
    caps: caps ?? patchBackendCapabilities(),
    fromSlotId: fromSlotId,
    fromPort: fromPort,
    toSlotId: toSlotId,
    toPort: toPort,
  );
  if (fanIn != null) return PatchEffectFanInRefusal(fanIn);
  try {
    graph.connect(fromSlotId, fromPort, toSlotId, toPort);
    return null;
  } on ArgumentError catch (e) {
    final message = '${e.message}';
    return message.contains('ycle')
        ? const PatchCycleRefusal()
        : PatchOtherRefusal(message);
  }
}

/// Moves one end of [cable]: plugs it from [fromSlotId]'s [fromPort] into
/// [toSlotId]'s [toPort] instead, in one step.
///
/// The old cable comes out first, so the rules see the patch as it will
/// be. When the new cable is refused the old one goes back in, and the
/// refusal is returned.
PatchRefusal? reroutePatchCable(
  AudioGraph graph,
  RackState rack,
  PatchCable cable, {
  required String fromSlotId,
  required AudioPortId fromPort,
  required String toSlotId,
  required AudioPortId toPort,
}) {
  disconnectPatchCable(graph, rack, cable.id);
  final refusal = connectPatchCable(
    graph,
    rack,
    fromSlotId: fromSlotId,
    fromPort: fromPort,
    toSlotId: toSlotId,
    toPort: toPort,
  );
  if (refusal == null) return null;
  // Put the cable back where it was.
  connectPatchCable(
    graph,
    rack,
    fromSlotId: cable.fromSlotId,
    fromPort: cable.fromPort,
    toSlotId: cable.toSlotId,
    toPort: cable.toPort,
  );
  return refusal;
}

/// The audio backend this device routes cables through: Oboe on Android,
/// the desktop host everywhere else. Only its limits matter here, and the
/// desktop hosts share them.
BackendCapabilities patchBackendCapabilities() {
  final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  return android ? BackendCapabilities.oboe : BackendCapabilities.jack;
}

/// Whether a cable from [fromSlotId] to [toSlotId] would close a loop.
/// A harmony link never does: no note goes round it, and it is not stored
/// in the graph (a keyboard drives Xen, and Xen locks the keyboard).
bool patchCableWouldLoop(
  AudioGraph graph,
  RackState rack,
  String fromSlotId,
  AudioPortId fromPort,
  String toSlotId,
) {
  if (fromSlotId == toSlotId) return true;
  if (fromPort.isMidi &&
      midiCableKindIn(rack, fromSlotId, toSlotId) != MidiCableKind.notes) {
    return false;
  }
  return graph.wouldCreateCycle(fromSlotId, toSlotId, fromPort: fromPort);
}

/// The message the patch view shows for [refusal].
String patchRefusalText(
  AppLocalizations l10n,
  RackState rack,
  PatchRefusal refusal,
) {
  return switch (refusal) {
    PatchCycleRefusal() => l10n.connectionCycleError,
    PatchSharedEffectRefusal(:final effectSlotId) => l10n
        .connectionSharedEffectError(patchModuleName(l10n, rack, effectSlotId)),
    PatchEffectFanInRefusal(:final effectSlotId) => l10n
        .connectionEffectFanInError(patchModuleName(l10n, rack, effectSlotId)),
    PatchHarmonyRefusal(:final fromSlotId, :final toSlotId) =>
      l10n.connectionHarmonyError(
        patchModuleName(l10n, rack, fromSlotId),
        patchModuleName(l10n, rack, toSlotId),
      ),
    PatchOtherRefusal(:final message) => message,
  };
}

/// The name a module shows in its header, or its id if it is gone.
String patchModuleName(AppLocalizations l10n, RackState rack, String slotId) {
  final plugin = rack.plugins.where((p) => p.id == slotId).firstOrNull;
  return plugin == null ? slotId : gfpaSlotHeaderName(l10n, plugin);
}

/// The effect slot an audio cable would over-subscribe, if any.
///
/// Runs the routing plan builder's own dedup pass, so a cable it returns
/// a slot for would have been dropped silently at sync time. MIDI cables
/// never go through the effect chains and are not checked.
String? _sharedEffectConflict(
  AudioGraph graph,
  RackState rack,
  String fromSlotId,
  AudioPortId fromPort,
  String toSlotId,
  AudioPortId toPort,
) {
  if (fromPort.isMidi || toPort.isMidi) return null;
  return wouldCauseSharedStatefulEffect(
    plugins: rack.plugins,
    graph: graph,
    fromSlotId: fromSlotId,
    fromPort: fromPort,
    toSlotId: toSlotId,
    toPort: toPort,
  );
}
