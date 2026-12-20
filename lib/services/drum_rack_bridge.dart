import 'audio_graph.dart';
import 'drum_generator_engine.dart';
import 'generator_routing.dart';
import 'rack_state.dart';

/// Connects the Drum Generator to the rack, through its MIDI OUT.
///
/// A drum slot whose MIDI OUT is cabled into instruments (usually a Chip on
/// its drum kit) plays every hit on each of them through
/// [RackState.replayLoopNote], on their channels: the hit is neither
/// snapped to a scale nor recorded by the MIDI Looper, like the hits played
/// on the slot's own soundfont. Cabled nowhere, it plays that soundfont.
/// When the cables change, hits left sounding on an instrument no longer
/// cabled are ended there.
///
/// Called once, where the rack is created.
void connectDrumsToRack(
  RackState rack,
  DrumGeneratorEngine drums,
  AudioGraph graph,
) {
  drums.onNote = rack.replayLoopNote;
  drums.targetsOf = (slotId) => generatorTargets(rack, slotId);
  graph.addListener(drums.routingChanged);
}
