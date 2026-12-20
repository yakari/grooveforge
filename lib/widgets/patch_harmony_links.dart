import 'package:flutter/material.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart'
    show GFEffectPlugin, GFMidiDescriptorPlugin, GFPluginRegistry;

import '../models/audio_port_id.dart';
import '../models/autotune_pitch.dart';
import '../models/gfpa_plugin_instance.dart';
import '../models/grooveforge_keyboard_plugin.dart';
import '../models/plugin_instance.dart';
import '../models/looper_plugin_instance.dart';
import '../services/generator_routing.dart';
import '../services/rack_state.dart';

/// Harmony links: the MIDI cables that carry chords and scales rather than
/// notes to play.
///
/// Jam Mode and Xen have only MIDI jacks. What a MIDI cable does depends on
/// the modules at its ends:
///
/// - a keyboard's MIDI OUT into Jam Mode, Xen or the Audio Harmonizer: the
///   module follows that keyboard's chords (Jam Mode's master, Xen's tonic,
///   the voices of the Audio Harmonizer). This is a **chord link**.
/// - Jam Mode's or Xen's MIDI OUT into a keyboard, the Vocoder, Riff, the
///   Autotune or the Audio Harmonizer: that module follows the scale. From Xen, a
///   keyboard, the Vocoder or Riff is locked to the scale and retuned to its
///   intonation, always both. This is a **scale link**.
///
/// Harmony links are not [AudioGraph] connections. They are stored in the
/// modules' own fields (`masterSlotId`, `targetSlotIds`), which the
/// modules' panels edit too, so the cable
/// and the panel can never disagree. It also keeps them out of the graph's
/// loop check: a keyboard driving Xen and locked by it (the factory rack) is
/// a loop in the drawing only — no note goes round it.

/// Jam Mode's plugin id.
const kJamModePluginId = 'com.grooveforge.jammode';

/// Xen's plugin id.
const kXenPluginId = 'com.grooveforge.xen';

/// The Audio Harmonizer, which takes both kinds of harmony link.
const _kAudioHarmonizerId = 'com.grooveforge.audio_harmonizer';

/// Colour of the links of Jam Mode and of the Audio Harmonizer's chord.
const kHarmonyLinkColor = Color(0xFFAA44FF); // purple

/// Colour of Xen's links, which can also carry a tuning.
const kXenLinkColor = Color(0xFF00E5C0); // teal

/// Suffix that tells a harmony link's id from an [AudioGraph] connection's.
const _kHarmonyIdSuffix = '#harmony';

/// Whether [p] is Jam Mode or Xen: a module that hands out a scale.
bool isScaleSource(PluginInstance? p) =>
    p is GFpaPluginInstance &&
    (p.pluginId == kJamModePluginId || p.pluginId == kXenPluginId);

/// Whether [p] can follow a scale from Jam Mode or Xen: a keyboard, Riff,
/// Chip, or
/// an audio effect that tunes to a scale. The Vocoder is not one: it plays
/// the notes of the keyboard cabled into it, already in the scale.
bool takesScale(PluginInstance? p) {
  if (p is GrooveForgeKeyboardPlugin) return true;
  if (p is! GFpaPluginInstance) return false;
  return isPoolInstrumentId(p.pluginId) ||
      kScaleFollowingAudioEffects.contains(p.pluginId);
}

/// Whether [p] can be retuned by Xen: a keyboard, Riff or Chip. The Vocoder takes
/// the tuning of the keyboard cabled into it instead.
bool takesTuning(PluginInstance? p) =>
    p is GrooveForgeKeyboardPlugin ||
    (p is GFpaPluginInstance && isPoolInstrumentId(p.pluginId));

/// Whether [p] follows the chords of a keyboard patched into its MIDI IN.
bool takesChordsByCable(PluginInstance? p) =>
    isScaleSource(p) ||
    (p is GFpaPluginInstance && p.pluginId == _kAudioHarmonizerId);

/// Whether [p]'s chords can drive Jam Mode, Xen or the Audio Harmonizer.
bool givesChords(PluginInstance? p) => p is GrooveForgeKeyboardPlugin;

/// What a MIDI cable from [from] into [to] would be.
enum MidiCableKind {
  /// Notes to play or transform: an [AudioGraph] connection.
  notes,

  /// [to] follows [from]'s chords.
  chord,

  /// [to] follows [from]'s scale.
  scale,

  /// Nothing [to] can use: refused.
  none,
}

/// Whether [to] can play what a Drum or Bass Generator sends: an instrument.
/// Not a MIDI FX (the generators' notes skip MIDI FX, as loops do), not an
/// audio effect, Jam Mode or Xen, not the MIDI Looper or another generator.
bool takesGeneratorNotes(PluginInstance? to) {
  if (to == null || to is LooperPluginInstance || isNoteGenerator(to)) {
    return false;
  }
  if (to is! GFpaPluginInstance) return true;
  if (isScaleSource(to)) return false;
  final registered = GFPluginRegistry.instance.findById(to.pluginId);
  if (registered is GFMidiDescriptorPlugin) return false;
  // Riff and Chip have effect-style descriptors but are instruments.
  if (isPoolInstrumentId(to.pluginId)) return true;
  return registered is! GFEffectPlugin;
}

/// Classifies a MIDI cable from [from] into [to] (see the library doc).
MidiCableKind midiCableKind(PluginInstance? from, PluginInstance? to) {
  if (isNoteGenerator(from)) {
    return takesGeneratorNotes(to) ? MidiCableKind.notes : MidiCableKind.none;
  }
  if (isScaleSource(from)) {
    final xen = (from as GFpaPluginInstance).pluginId == kXenPluginId;
    final usable = takesScale(to) || (xen && takesTuning(to));
    return usable ? MidiCableKind.scale : MidiCableKind.none;
  }
  if (takesChordsByCable(to)) {
    return givesChords(from) ? MidiCableKind.chord : MidiCableKind.none;
  }
  // The Autotune takes a scale only: no notes go into it.
  if (to is GFpaPluginInstance &&
      kScaleFollowingAudioEffects.contains(to.pluginId)) {
    return MidiCableKind.none;
  }
  return MidiCableKind.notes;
}

/// The module with id [id] in [rack], if any.
PluginInstance? _slot(RackState rack, String id) =>
    rack.plugins.where((p) => p.id == id).firstOrNull;

/// What a MIDI cable from [fromSlotId] into [toSlotId] would be in [rack].
MidiCableKind midiCableKindIn(
  RackState rack,
  String fromSlotId,
  String toSlotId,
) => midiCableKind(_slot(rack, fromSlotId), _slot(rack, toSlotId));

/// The id of the harmony link from [fromSlotId] into [toSlotId].
String harmonyLinkId(String fromSlotId, String toSlotId) =>
    '$fromSlotId:midiOut>$toSlotId:midiIn$_kHarmonyIdSuffix';

/// The id a cable from [fromSlotId]'s [fromPort] into [toSlotId]'s [toPort]
/// has, or would have once plugged: a harmony link's, or a graph
/// connection's.
String patchCableIdIn(
  RackState rack,
  String fromSlotId,
  AudioPortId fromPort,
  String toSlotId,
  AudioPortId toPort,
) {
  final kind =
      fromPort.isMidi ? midiCableKindIn(rack, fromSlotId, toSlotId) : null;
  if (kind == MidiCableKind.chord || kind == MidiCableKind.scale) {
    return harmonyLinkId(fromSlotId, toSlotId);
  }
  // The graph's own id, which spells ports by their wire name.
  return '$fromSlotId:${fromPort.wireName}>$toSlotId:${toPort.wireName}';
}

/// Whether [cableId] names a harmony link rather than a graph connection.
bool isHarmonyLinkId(String cableId) => cableId.endsWith(_kHarmonyIdSuffix);

/// One harmony link as the patch view draws it.
class PatchHarmonyCable {
  /// A link from [fromSlotId]'s MIDI OUT into [toSlotId]'s MIDI IN.
  PatchHarmonyCable({
    required this.fromSlotId,
    required this.toSlotId,
    required this.color,
  }) : id = harmonyLinkId(fromSlotId, toSlotId);

  final String id;
  final String fromSlotId;
  final String toSlotId;

  /// Purple for Jam Mode and chords, teal for Xen.
  final Color color;

  AudioPortId get fromPort => AudioPortId.midiOut;
  AudioPortId get toPort => AudioPortId.midiIn;

  /// Value equality, so the cable painter can tell "the same cables,
  /// freshly derived" from "the cables changed". Without it, each new list
  /// made the patch view repaint in a loop for as long as it was open.
  @override
  bool operator ==(Object other) =>
      other is PatchHarmonyCable && other.id == id && other.color == color;

  @override
  int get hashCode => Object.hash(id, color);
}

/// Derives the harmony links of [plugins] from the modules' fields.
///
/// Top-level and public so the derivation can be tested directly: the failure
/// it guards against is a module being silently left out, which draws
/// nothing while the link still works.
List<PatchHarmonyCable> deriveHarmonyCables(List<PluginInstance> plugins) {
  final cables = <PatchHarmonyCable>[];
  for (final plugin in plugins) {
    if (!takesChordsByCable(plugin)) continue;
    final module = plugin as GFpaPluginInstance;
    final color =
        module.pluginId == kXenPluginId ? kXenLinkColor : kHarmonyLinkColor;
    _addChordLink(module, color, cables);
    if (isScaleSource(module)) _addScaleLinks(module, color, cables);
  }
  return cables;
}

/// The chord link into [module], from its master keyboard. The song's chord
/// grid is a master with no jack: no cable to draw.
void _addChordLink(
  GFpaPluginInstance module,
  Color color,
  List<PatchHarmonyCable> cables,
) {
  final masterId = module.masterSlotId;
  if (masterId == null || masterId == kJamSongMaster) return;
  cables.add(
    PatchHarmonyCable(fromSlotId: masterId, toSlotId: module.id, color: color),
  );
}

/// The scale links out of [module]: one per target.
void _addScaleLinks(
  GFpaPluginInstance module,
  Color color,
  List<PatchHarmonyCable> cables,
) {
  for (final targetId in module.targetSlotIds) {
    cables.add(
      PatchHarmonyCable(fromSlotId: module.id, toSlotId: targetId, color: color),
    );
  }
}

/// Writes the harmony link of [kind] from [fromSlotId] into [toSlotId] into
/// the modules' fields.
void connectHarmonyLink(
  RackState rack,
  MidiCableKind kind,
  String fromSlotId,
  String toSlotId,
) {
  if (kind == MidiCableKind.chord) {
    // Only the call matching the receiving module does anything.
    rack.setJamModeMaster(toSlotId, fromSlotId);
    rack.setXenMaster(toSlotId, fromSlotId);
    rack.setChordSource(toSlotId, fromSlotId);
    return;
  }
  if (kind != MidiCableKind.scale) return;
  // Only the call matching the sending module does anything. A Xen target
  // is locked and retuned at once: a maqam needs both to be itself.
  if (takesScale(_slot(rack, toSlotId))) {
    rack.addJamModeTarget(fromSlotId, toSlotId);
  }
  rack.addXenTarget(fromSlotId, toSlotId);
}

/// Removes the harmony link [cableId] from the modules' fields.
void disconnectHarmonyLink(RackState rack, String cableId) {
  final ends = cableId.substring(0, cableId.length - _kHarmonyIdSuffix.length);
  final parts = ends.split('>');
  if (parts.length != 2) return;
  final fromSlotId = parts[0].split(':').first;
  final toSlotId = parts[1].split(':').first;
  // Each call is a no-op on the modules it does not concern, so calling
  // them all is simpler and safer than working out which link this was.
  rack.setJamModeMaster(toSlotId, null);
  rack.setXenMaster(toSlotId, null);
  rack.setChordSource(toSlotId, null);
  rack.removeJamModeTarget(fromSlotId, toSlotId);
  // Also returns the channel to equal temperament: unpatching must undo
  // the retune, not leave the synth detuned.
  rack.removeXenTarget(fromSlotId, toSlotId);
}
