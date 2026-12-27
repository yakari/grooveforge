import '../models/loop_track.dart';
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
/// - **Sound tracks**: see [connectSoundTracksToRack].
/// - **Removal**: deleting an instrument clears a "record only this one"
///   choice that named it. The looper itself is not a slot: it belongs to
///   the project and never leaves.
///
/// Called once, where both services are created (the app's providers, or a
/// test), so it works whether or not the rack screen is on screen.
void connectLooperToRack(RackState rack, LooperEngine looper) {
  rack.onSlotNoteVoiced = looper.recordFromSource;
  rack.onPluginRemoved = (PluginInstance removed) {
    looper.forgetSource(removed.id);
  };
  looper.onMidiPlayback = (LoopTrack track, int status, int key, int vel) {
    final slotId = track.sourceSlotId;
    if (slotId == null) return; // orphan track: kept, but silent
    rack.replayLoopNote(slotId, status, key, vel);
  };
  looper.bendRangeOf = rack.pitchBendRangeOf;
  connectSoundTracksToRack(rack, looper);
}

/// Keeps the rack's hidden instances in step with the looper's sound
/// tracks (spec section 10), both ways:
///
/// - **Sounds to engines**: every change of the library or its tracks makes
///   the rack run one hidden Chip per sound track, set to its sound
///   ([RackState.syncSoundVoices]).
/// - **Engines to sounds**: a knob turned on a hidden instance's panel
///   changes the library sound, and so every other track that plays it.
void connectSoundTracksToRack(RackState rack, LooperEngine looper) {
  void sync() => rack.syncSoundVoices(looper.soundVoices);
  looper.addListener(sync);
  sync();
  rack.onSoundVoiceEdited = (String voiceId, Map<String, dynamic> params) {
    final sound = looper.soundOfTrack(voiceId);
    if (sound != null) looper.setSoundParams(sound.id, params);
  };
}
