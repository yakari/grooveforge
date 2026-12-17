import 'drum_generator_engine.dart';
import 'rack_state.dart';

/// Connects the Drum Generator to the rack for its "Plays on" option.
///
/// A drum slot with a target ([DrumGeneratorPluginInstance.targetSlotId],
/// usually a Chip on its drum kit) plays every hit through
/// [RackState.replayLoopNote], on the target's channel: the hit is neither
/// snapped to a scale nor recorded by the MIDI Looper, like the hits played
/// on the slot's own soundfont. A target that leaves the rack leaves the
/// drums silent until another is picked; the panel says so.
///
/// Called once, where the rack is created.
void connectDrumsToRack(RackState rack, DrumGeneratorEngine drums) {
  drums.onNote = rack.replayLoopNote;
}
