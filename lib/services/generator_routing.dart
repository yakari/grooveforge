import '../models/audio_port_id.dart';
import '../models/bass_generator_plugin_instance.dart';
import '../models/drum_generator_plugin_instance.dart';
import '../models/plugin_instance.dart';
import 'audio_graph.dart';
import 'rack_state.dart';

/// Where the Drum and Bass Generators play: down the cables of their MIDI
/// OUT.
///
/// A generator makes notes, like a keyboard, so it says where they go the
/// way a keyboard does: with a MIDI cable into an instrument. It can be
/// cabled into several instruments, which all play every note. A Drum
/// Generator cabled nowhere plays its own soundfont; a Bass Generator has
/// no sound of its own and stays silent.
///
/// The cable is the only record of the route. The "Plays on" menu on the
/// generators' panels is a shortcut that lays or lifts that cable
/// ([setGeneratorTarget]).

/// Whether [p] is a Drum or a Bass Generator.
bool isNoteGenerator(PluginInstance? p) =>
    p is DrumGeneratorPluginInstance || p is BassGeneratorPluginInstance;

/// The ids of the instruments the generator [slotId]'s MIDI OUT is cabled
/// into, in cable order. Empty for an unknown slot or one cabled nowhere.
List<String> generatorTargets(RackState rack, String slotId) {
  final slot = rack.plugins.where((p) => p.id == slotId).firstOrNull;
  if (slot == null) return const [];
  return [for (final t in rack.cabledInstruments(slot)) t.id];
}

/// Makes [targetId] the one instrument the generator [slotId] plays on:
/// lifts every cable of its MIDI OUT, then lays one into [targetId]'s MIDI
/// IN. A null [targetId] lifts them only (the Drum Generator then plays its
/// own soundfont).
///
/// Returns false, with the cables as they were, when the graph refuses the
/// new cable (it would close a loop).
bool setGeneratorTarget(AudioGraph graph, String slotId, String? targetId) {
  final old = [
    for (final c in graph.connectionsFrom(slotId))
      if (c.fromPort == AudioPortId.midiOut) c,
  ];
  if (targetId != null &&
      old.length == 1 &&
      old.single.toSlotId == targetId) {
    return true;
  }
  for (final c in old) {
    graph.disconnect(c.id);
  }
  if (targetId == null) return true;
  try {
    graph.connect(slotId, AudioPortId.midiOut, targetId, AudioPortId.midiIn);
    return true;
  } on ArgumentError {
    for (final c in old) {
      graph.connect(c.fromSlotId, c.fromPort, c.toSlotId, c.toPort);
    }
    return false;
  }
}
