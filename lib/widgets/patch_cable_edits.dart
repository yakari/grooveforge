import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;

import '../audio/routing_plan.dart' show BackendCapabilities;
import '../audio/routing_plan_builder.dart'
    show wouldCauseSharedStatefulEffect, wouldExceedEffectFanIn;
import '../l10n/app_localizations.dart';
import '../models/audio_port_id.dart';
import '../models/gfpa_plugin_instance.dart';
import '../services/audio_graph.dart';
import '../services/rack_state.dart';
import 'patch_cable_overlay.dart';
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

/// Any other rule of the audio graph, such as the same cable twice.
/// [message] is the graph's own wording, shown as is.
class PatchOtherRefusal extends PatchRefusal {
  const PatchOtherRefusal(this.message);
  final String message;
}

/// Plugs a cable from [fromSlotId]'s output [fromPort] into [toSlotId]'s
/// input [toPort], wherever such a cable is stored: an [AudioGraph]
/// connection for MIDI and audio, the modules' routing fields for data.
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
  if (fromPort.isDataPort) {
    _connectDataCable(rack, fromSlotId, fromPort, toSlotId, toPort);
    return null;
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
/// Only MIDI and audio cables can: data cables carry no signal back.
bool patchCableWouldLoop(
  AudioGraph graph,
  String fromSlotId,
  AudioPortId fromPort,
  String toSlotId,
) {
  if (fromPort.isDataPort) return false;
  return fromSlotId == toSlotId || graph.wouldCreateCycle(fromSlotId, toSlotId);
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
  if (_isMidiPort(fromPort) || _isMidiPort(toPort)) return null;
  return wouldCauseSharedStatefulEffect(
    plugins: rack.plugins,
    graph: graph,
    fromSlotId: fromSlotId,
    fromPort: fromPort,
    toSlotId: toSlotId,
    toPort: toPort,
  );
}

bool _isMidiPort(AudioPortId port) =>
    port == AudioPortId.midiIn || port == AudioPortId.midiOut;

/// Writes a data cable into the modules' routing fields.
///
/// Data cables mirror [GFpaPluginInstance.masterSlotId],
/// [GFpaPluginInstance.targetSlotIds] and
/// [GFpaPluginInstance.tuningTargetSlotIds], keeping the patch view and the
/// module dropdowns in sync. Jam Mode and Xen share the chord and scale
/// jacks, so the source slot's plugin decides which mutation runs.
void _connectDataCable(
  RackState rack,
  String fromSlotId,
  AudioPortId fromPort,
  String toSlotId,
  AudioPortId toPort,
) {
  if (fromPort == AudioPortId.chordOut && toPort == AudioPortId.chordIn) {
    // Chord cable: name the keyboard that drives the receiving module's
    // harmony — the Jam master, the tonic source of a Xen slot, or the
    // chord an Audio Harmonizer voices itself on.
    rack.setJamModeMaster(toSlotId, fromSlotId);
    rack.setXenMaster(toSlotId, fromSlotId);
    rack.setChordSource(toSlotId, fromSlotId);
  } else if (fromPort == AudioPortId.scaleOut &&
      toPort == AudioPortId.scaleIn) {
    // Scale cable: lock this keyboard to the source module's scale.
    if (_isXenSlot(rack, fromSlotId)) {
      rack.addXenTarget(fromSlotId, toSlotId);
    } else {
      rack.addJamModeTarget(fromSlotId, toSlotId);
    }
  } else if (fromPort == AudioPortId.tuningOut &&
      toPort == AudioPortId.tuningIn) {
    // Tuning cable: retune this instrument's keys to the scale's own
    // intonation. Independent of the scale cable above by design.
    rack.addXenTuningTarget(fromSlotId, toSlotId);
  }
}

/// True when [slotId] holds a Xen module.
bool _isXenSlot(RackState rack, String slotId) {
  for (final p in rack.plugins) {
    if (p.id != slotId) continue;
    return p is GFpaPluginInstance && p.pluginId == 'com.grooveforge.xen';
  }
  return false;
}
