import '../models/bass_generator_plugin_instance.dart';
import '../models/plugin_instance.dart';
import 'audio_graph.dart';
import 'bass_generator_engine.dart';
import 'generator_routing.dart';
import 'rack_state.dart';

/// Connects the Bass Generator to the rack, through its MIDI OUT.
///
/// - **Playing**: every bass note goes to each instrument the slot's MIDI
///   OUT is cabled into, through [RackState.replayLoopNote], which neither
///   snaps it nor reports it to the MIDI Looper (the bass would otherwise
///   be recorded twice). Cabled nowhere, the bass is silent.
/// - **Cables**: when they change, notes left sounding on an instrument no
///   longer cabled are ended there.
/// - **Removal**: deleting a Bass Generator slot ends its notes and drops
///   its session. Deleting its instrument leaves it silent, with a warning
///   on its panel.
///
/// Called once, where both services are created, after the looper's own
/// bridge: it keeps the removal handler already installed.
void connectBassToRack(
  RackState rack,
  BassGeneratorEngine bass,
  AudioGraph graph,
) {
  bass.onNote = rack.replayLoopNote;
  bass.targetsOf = (slotId) => generatorTargets(rack, slotId);
  graph.addListener(bass.routingChanged);
  final previous = rack.onPluginRemoved;
  rack.onPluginRemoved = (PluginInstance removed) {
    previous?.call(removed);
    if (removed is BassGeneratorPluginInstance) bass.removeSession(removed.id);
  };
}
