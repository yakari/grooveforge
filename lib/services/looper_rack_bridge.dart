import '../models/loop_track.dart';
import '../models/looper_plugin_instance.dart';
import '../models/plugin_instance.dart';
import 'looper_engine.dart';
import 'rack_state.dart';

/// Connects the MIDI Looper to the rack, both ways, without any cable.
///
/// - **Recording**: every note an instrument plays reaches
///   [RackState.onSlotNoteVoiced] (after its MIDI FX and scale snapping) and
///   is handed to [LooperEngine.recordFromSource] under that instrument.
/// - **Playback**: every note a loop track fires is played back on the
///   instrument the track belongs to ([RackState.replayLoopNote]), which never
///   reports it back to the looper — a loop cannot record itself.
/// - **Removal**: deleting the looper slot drops its session; deleting an
///   instrument clears a "record only this one" choice that named it.
///
/// Called once, where both services are created (the app's providers, or a
/// test), so it works whether or not the rack screen is on screen.
void connectLooperToRack(RackState rack, LooperEngine looper) {
  rack.onSlotNoteVoiced = looper.recordFromSource;
  rack.onPluginRemoved = (PluginInstance removed) {
    if (removed is LooperPluginInstance) {
      looper.removeSession(removed.id);
    } else {
      looper.forgetSource(removed.id);
    }
  };
  looper.onMidiPlayback = (LoopTrack track, int status, int key, int vel) {
    final slotId = track.sourceSlotId;
    if (slotId == null) return; // orphan track: kept, but silent
    rack.replayLoopNote(slotId, status, key, vel);
  };
}
