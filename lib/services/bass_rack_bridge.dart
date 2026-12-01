import '../models/bass_generator_plugin_instance.dart';
import '../models/plugin_instance.dart';
import 'bass_generator_engine.dart';
import 'rack_state.dart';

/// Connects the Bass Generator to the rack, without any cable.
///
/// - **Playing**: every bass note goes to the instrument the slot plays on
///   through [RackState.replayLoopNote], which neither snaps it nor reports
///   it to the MIDI Looper (the bass would otherwise be recorded twice).
/// - **Removal**: deleting a Bass Generator slot ends its notes and drops
///   its session. Deleting its instrument leaves it silent, with a warning
///   on its panel.
///
/// Called once, where both services are created, after the looper's own
/// bridge: it keeps the removal handler already installed.
void connectBassToRack(RackState rack, BassGeneratorEngine bass) {
  bass.onNote = rack.replayLoopNote;
  final previous = rack.onPluginRemoved;
  rack.onPluginRemoved = (PluginInstance removed) {
    previous?.call(removed);
    if (removed is BassGeneratorPluginInstance) bass.removeSession(removed.id);
  };
}
