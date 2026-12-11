/// Dart FFI bindings to the native Dart VST host library. This
/// translation mirrors the C API defined in dart_vst_host.h. It
/// provides low‑level functions for creating a host, loading VST
/// plug‑ins and processing audio. Higher level classes are defined
/// in host.dart which wrap these bindings in a safer API.
library;

import 'dart:ffi';
import 'dart:io';
import 'package:ffi/ffi.dart';

// Type definitions matching the C API signatures. Each typedef
// corresponds to a C function pointer. See dart_vst_host.h for
// documentation on each function.
typedef _HostCreateC = Pointer<Void> Function(Double, Int32);
typedef _HostDestroyC = Void Function(Pointer<Void>);

typedef _LoadC = Pointer<Void> Function(Pointer<Void>, Pointer<Utf8>, Pointer<Utf8>);
typedef _UnloadC = Void Function(Pointer<Void>);

typedef _ResumeC = Int32 Function(Pointer<Void>, Double, Int32);
typedef _SuspendC = Int32 Function(Pointer<Void>);

typedef _SetTransportC = Void Function(Double, Int32, Int32, Int32, Double, Int32);

typedef _ProcessStereoC = Int32 Function(
  Pointer<Void>,
  Pointer<Float>, Pointer<Float>,
  Pointer<Float>, Pointer<Float>,
  Int32);

typedef _NoteC = Int32 Function(Pointer<Void>, Int32, Int32, Float);

typedef _ParamCountC = Int32 Function(Pointer<Void>);
typedef _ParamInfoC = Int32 Function(Pointer<Void>, Int32, Pointer<Int32>, Pointer<Utf8>, Int32, Pointer<Utf8>, Int32);
typedef _GetParamC = Float Function(Pointer<Void>, Int32);
typedef _SetParamC = Int32 Function(Pointer<Void>, Int32, Float);

/// Wrapper around the dynamic library providing access to the C
/// functions. Users generally should not use this directly; instead
/// use the VstHost and VstPlugin classes in host.dart which manage
/// resources safely.
class NativeBindings {
  final DynamicLibrary lib;

  NativeBindings(this.lib);

  late final Pointer<Utf8> Function() dvhGetVersion =
      lib.lookupFunction<Pointer<Utf8> Function(), Pointer<Utf8> Function()>('dvh_get_version');

  late final Pointer<Void> Function(double, int) dvhCreateHost =
      lib.lookupFunction<_HostCreateC, Pointer<Void> Function(double, int)>('dvh_create_host');

  late final void Function(Pointer<Void>) dvhDestroyHost =
      lib.lookupFunction<_HostDestroyC, void Function(Pointer<Void>)>('dvh_destroy_host');

  late final Pointer<Void> Function(Pointer<Void>, Pointer<Utf8>, Pointer<Utf8>) dvhLoadPlugin =
      lib.lookupFunction<_LoadC, Pointer<Void> Function(Pointer<Void>, Pointer<Utf8>, Pointer<Utf8>)>('dvh_load_plugin');

  late final void Function(Pointer<Void>) dvhUnloadPlugin =
      lib.lookupFunction<_UnloadC, void Function(Pointer<Void>)>('dvh_unload_plugin');

  late final int Function(Pointer<Void>, double, int) dvhResume =
      lib.lookupFunction<_ResumeC, int Function(Pointer<Void>, double, int)>('dvh_resume');

  late final int Function(Pointer<Void>) dvhSuspend =
      lib.lookupFunction<_SuspendC, int Function(Pointer<Void>)>('dvh_suspend');

  late final void Function(double, int, int, int, double, int) dvhSetTransport =
      lib.lookupFunction<_SetTransportC, void Function(double, int, int, int, double, int)>('dvh_set_transport');

  late final int Function(Pointer<Void>, Pointer<Float>, Pointer<Float>, Pointer<Float>, Pointer<Float>, int) dvhProcessStereoF32 =
      lib.lookupFunction<_ProcessStereoC, int Function(Pointer<Void>, Pointer<Float>, Pointer<Float>, Pointer<Float>, Pointer<Float>, int)>('dvh_process_stereo_f32');

  late final int Function(Pointer<Void>, int, int, double) dvhNoteOn =
      lib.lookupFunction<_NoteC, int Function(Pointer<Void>, int, int, double)>('dvh_note_on');

  late final int Function(Pointer<Void>, int, int, double) dvhNoteOff =
      lib.lookupFunction<_NoteC, int Function(Pointer<Void>, int, int, double)>('dvh_note_off');

  /// MIDI expression: `(plugin, channel 0-15, a, b)`. See `dvh_midi_cc`,
  /// `dvh_pitch_bend` and `dvh_channel_pressure` in dart_vst_host.h.
  late final int Function(Pointer<Void>, int, int, int) dvhMidiCc =
      lib.lookupFunction<Int32 Function(Pointer<Void>, Int32, Int32, Int32),
          int Function(Pointer<Void>, int, int, int)>('dvh_midi_cc');
  late final int Function(Pointer<Void>, int, int) dvhPitchBend =
      lib.lookupFunction<Int32 Function(Pointer<Void>, Int32, Int32),
          int Function(Pointer<Void>, int, int)>('dvh_pitch_bend');
  late final int Function(Pointer<Void>, int, int) dvhChannelPressure =
      lib.lookupFunction<Int32 Function(Pointer<Void>, Int32, Int32),
          int Function(Pointer<Void>, int, int)>('dvh_channel_pressure');

  late final int Function(Pointer<Void>) dvhParamCount =
      lib.lookupFunction<_ParamCountC, int Function(Pointer<Void>)>('dvh_param_count');

  late final int Function(Pointer<Void>, int, Pointer<Int32>, Pointer<Utf8>, int, Pointer<Utf8>, int) dvhParamInfo =
      lib.lookupFunction<_ParamInfoC, int Function(Pointer<Void>, int, Pointer<Int32>, Pointer<Utf8>, int, Pointer<Utf8>, int)>('dvh_param_info');

  late final double Function(Pointer<Void>, int) dvhGetParam =
      lib.lookupFunction<_GetParamC, double Function(Pointer<Void>, int)>('dvh_get_param_normalized');

  late final int Function(Pointer<Void>, int, double) dvhSetParam =
      lib.lookupFunction<_SetParamC, int Function(Pointer<Void>, int, double)>('dvh_set_param_normalized');

  // JACK audio client management (Linux only, stubs on other platforms).
  late final void Function(Pointer<Void>, Pointer<Void>) dvhAudioAddPlugin =
      lib.lookupFunction<
          Void Function(Pointer<Void>, Pointer<Void>),
          void Function(Pointer<Void>, Pointer<Void>)
      >('dvh_audio_add_plugin');

  late final void Function(Pointer<Void>, Pointer<Void>) dvhAudioRemovePlugin =
      lib.lookupFunction<
          Void Function(Pointer<Void>, Pointer<Void>),
          void Function(Pointer<Void>, Pointer<Void>)
      >('dvh_audio_remove_plugin');

  late final void Function(Pointer<Void>) dvhAudioClearPlugins =
      lib.lookupFunction<
          Void Function(Pointer<Void>),
          void Function(Pointer<Void>)
      >('dvh_audio_clear_plugins');

  late final int Function(Pointer<Void>, Pointer<Utf8>) dvhStartJackClient =
      lib.lookupFunction<
          Int32 Function(Pointer<Void>, Pointer<Utf8>),
          int Function(Pointer<Void>, Pointer<Utf8>)
      >('dvh_start_jack_client');

  late final void Function(Pointer<Void>) dvhStopJackClient =
      lib.lookupFunction<
          Void Function(Pointer<Void>),
          void Function(Pointer<Void>)
      >('dvh_stop_jack_client');

  /// Return the cumulative XRUN count since the JACK client was started.
  late final int Function(Pointer<Void>) dvhJackGetXrunCount =
      lib.lookupFunction<
          Int32 Function(Pointer<Void>),
          int Function(Pointer<Void>)
      >('dvh_jack_get_xrun_count');

  // Audio graph routing (Phase 5.4).
  // dvh_set_processing_order: set topological processing order.
  late final void Function(Pointer<Void>, Pointer<Pointer<Void>>, int) dvhSetProcessingOrder =
      lib.lookupFunction<
          Void Function(Pointer<Void>, Pointer<Pointer<Void>>, Int32),
          void Function(Pointer<Void>, Pointer<Pointer<Void>>, int)
      >('dvh_set_processing_order');

  // dvh_route_audio: route from_plugin output → to_plugin input.
  late final void Function(Pointer<Void>, Pointer<Void>, Pointer<Void>) dvhRouteAudio =
      lib.lookupFunction<
          Void Function(Pointer<Void>, Pointer<Void>, Pointer<Void>),
          void Function(Pointer<Void>, Pointer<Void>, Pointer<Void>)
      >('dvh_route_audio');

  // dvh_clear_routes: remove all audio routing rules.
  late final void Function(Pointer<Void>) dvhClearRoutes =
      lib.lookupFunction<
          Void Function(Pointer<Void>),
          void Function(Pointer<Void>)
      >('dvh_clear_routes');

  // dvh_set_external_render: register a non-VST3 render function as the audio
  // source for a VST3 plugin's input (e.g. Theremin DSP → Reverb effect).
  // [fn] is a Pointer to a C function with signature:
  //   void render(float* outL, float* outR, int32_t frames)
  late final void Function(
    Pointer<Void>, Pointer<Void>,
    Pointer<NativeFunction<Void Function(Pointer<Float>, Pointer<Float>, Int32)>>,
  ) dvhSetExternalRender = lib.lookupFunction<
      Void Function(
        Pointer<Void>, Pointer<Void>,
        Pointer<NativeFunction<Void Function(Pointer<Float>, Pointer<Float>, Int32)>>,
      ),
      void Function(
        Pointer<Void>, Pointer<Void>,
        Pointer<NativeFunction<Void Function(Pointer<Float>, Pointer<Float>, Int32)>>,
      )
  >('dvh_set_external_render');

  // dvh_clear_external_render: remove external render for a plugin.
  late final void Function(Pointer<Void>, Pointer<Void>) dvhClearExternalRender =
      lib.lookupFunction<
          Void Function(Pointer<Void>, Pointer<Void>),
          void Function(Pointer<Void>, Pointer<Void>)
      >('dvh_clear_external_render');

  // dvh_add_master_render: register a render fn as a master-mix contributor.
  // The fn is called each audio block and its stereo output is mixed into the
  // master bus alongside VST3 plugin outputs. Deduplicated on the C side.
  late final void Function(
    Pointer<Void>,
    Pointer<NativeFunction<Void Function(Pointer<Float>, Pointer<Float>, Int32)>>,
  ) dvhAddMasterRender = lib.lookupFunction<
      Void Function(
        Pointer<Void>,
        Pointer<NativeFunction<Void Function(Pointer<Float>, Pointer<Float>, Int32)>>,
      ),
      void Function(
        Pointer<Void>,
        Pointer<NativeFunction<Void Function(Pointer<Float>, Pointer<Float>, Int32)>>,
      )
  >('dvh_add_master_render');

  // dvh_set_monitor_render: render a fn on the monitor bus — heard on the
  // rack's device, but never part of what the rack tap reports. Pass nullptr
  // to clear.
  late final void Function(
    Pointer<Void>,
    Pointer<NativeFunction<Void Function(Pointer<Float>, Pointer<Float>, Int32)>>,
  ) dvhSetMonitorRender = lib.lookupFunction<
      Void Function(
        Pointer<Void>,
        Pointer<NativeFunction<Void Function(Pointer<Float>, Pointer<Float>, Int32)>>,
      ),
      void Function(
        Pointer<Void>,
        Pointer<NativeFunction<Void Function(Pointer<Float>, Pointer<Float>, Int32)>>,
      )
  >('dvh_set_monitor_render');

  // dvh_set_rack_tap: send the rack's mono output to a fn every block. Pass
  // nullptr to stop.
  late final void Function(
    Pointer<Void>,
    Pointer<NativeFunction<Void Function(Pointer<Float>, Int32)>>,
  ) dvhSetRackTap = lib.lookupFunction<
      Void Function(
        Pointer<Void>,
        Pointer<NativeFunction<Void Function(Pointer<Float>, Int32)>>,
      ),
      void Function(
        Pointer<Void>,
        Pointer<NativeFunction<Void Function(Pointer<Float>, Int32)>>,
      )
  >('dvh_set_rack_tap');

  // dvh_remove_master_render: remove a previously registered master-mix fn.
  late final void Function(
    Pointer<Void>,
    Pointer<NativeFunction<Void Function(Pointer<Float>, Pointer<Float>, Int32)>>,
  ) dvhRemoveMasterRender = lib.lookupFunction<
      Void Function(
        Pointer<Void>,
        Pointer<NativeFunction<Void Function(Pointer<Float>, Pointer<Float>, Int32)>>,
      ),
      void Function(
        Pointer<Void>,
        Pointer<NativeFunction<Void Function(Pointer<Float>, Pointer<Float>, Int32)>>,
      )
  >('dvh_remove_master_render');

  // ── GFPA native DSP API ────────────────────────────────────────────────────
  //
  // Bindings for the GFPA DSP effect instances defined in gfpa_dsp.h.
  // These are used by VstHostService to create/destroy per-slot native effects
  // and to wire them into the JACK master-insert chain.

  /// Create a native DSP instance for the given pluginId.
  /// Returns nullptr for unrecognised IDs.
  late final Pointer<Void> Function(Pointer<Utf8>, int, int) gfpaDspCreate =
      lib.lookupFunction<
          Pointer<Void> Function(Pointer<Utf8>, Int32, Int32),
          Pointer<Void> Function(Pointer<Utf8>, int, int)
      >('gfpa_dsp_create');

  /// Set a physical (denormalized) parameter value on a DSP instance.
  late final void Function(Pointer<Void>, Pointer<Utf8>, double) gfpaDspSetParam =
      lib.lookupFunction<
          Void Function(Pointer<Void>, Pointer<Utf8>, Double),
          void Function(Pointer<Void>, Pointer<Utf8>, double)
      >('gfpa_dsp_set_param');

  /// Read a value a DSP instance publishes for its panel; NaN when unknown.
  late final double Function(Pointer<Void>, Pointer<Utf8>) gfpaDspGetReadout =
      lib.lookupFunction<
          Double Function(Pointer<Void>, Pointer<Utf8>),
          double Function(Pointer<Void>, Pointer<Utf8>)
      >('gfpa_dsp_get_readout');

  /// Load a cabinet impulse response into an Amp instance (gfpa_dsp_load_ir).
  /// Returns 0 on success, -1 when the handle is not an Amp or the IR is
  /// unusable.
  late final int Function(Pointer<Void>, Pointer<Float>, int, double)
      gfpaDspLoadIr = lib.lookupFunction<
          Int32 Function(Pointer<Void>, Pointer<Float>, Int32, Double),
          int Function(Pointer<Void>, Pointer<Float>, int, double)
      >('gfpa_dsp_load_ir');

  /// Remove an Amp instance's cabinet impulse response (gfpa_dsp_clear_ir).
  /// Returns 0 on success, -1 when the handle is not an Amp.
  late final int Function(Pointer<Void>) gfpaDspClearIr = lib.lookupFunction<
      Int32 Function(Pointer<Void>),
      int Function(Pointer<Void>)
  >('gfpa_dsp_clear_ir');

  /// Riff guitar: load the recorded noises of a SoundFont for every guitar
  /// (gfpa_riff_load_noise_bank). Returns how many recordings were found.
  late final int Function(Pointer<Utf8>) gfpaRiffLoadNoiseBank =
      lib.lookupFunction<
          Int32 Function(Pointer<Utf8>),
          int Function(Pointer<Utf8>)
      >('gfpa_riff_load_noise_bank');

  /// Riff guitar: load the recorded notes of a nylon SoundFont for the
  /// classical guitar's HD mode (gfpa_riff_load_classical_bank). Returns how
  /// many notes were found.
  late final int Function(Pointer<Utf8>) gfpaRiffLoadClassicalBank =
      lib.lookupFunction<
          Int32 Function(Pointer<Utf8>),
          int Function(Pointer<Utf8>)
      >('gfpa_riff_load_classical_bank');

  /// Riff guitar: pick a note (gfpa_riff_note_on). Queued for the audio
  /// thread; a no-op on a handle that is not a Riff.
  late final void Function(Pointer<Void>, int, int) gfpaRiffNoteOn =
      lib.lookupFunction<
          Void Function(Pointer<Void>, Int32, Int32),
          void Function(Pointer<Void>, int, int)
      >('gfpa_riff_note_on');

  /// Riff guitar: let go of a note (gfpa_riff_note_off).
  late final void Function(Pointer<Void>, int) gfpaRiffNoteOff =
      lib.lookupFunction<
          Void Function(Pointer<Void>, Int32),
          void Function(Pointer<Void>, int)
      >('gfpa_riff_note_off');

  /// Riff guitar: pitch bend in [-1, 1] (gfpa_riff_pitch_bend).
  late final void Function(Pointer<Void>, double) gfpaRiffPitchBend =
      lib.lookupFunction<
          Void Function(Pointer<Void>, Double),
          void Function(Pointer<Void>, double)
      >('gfpa_riff_pitch_bend');

  /// Riff guitar: microtonal tuning, 128 cents or null (gfpa_riff_set_tuning).
  late final void Function(Pointer<Void>, Pointer<Double>) gfpaRiffSetTuning =
      lib.lookupFunction<
          Void Function(Pointer<Void>, Pointer<Double>),
          void Function(Pointer<Void>, Pointer<Double>)
      >('gfpa_riff_set_tuning');

  /// Riff guitar: a MIDI controller (gfpa_riff_control_change).
  late final void Function(Pointer<Void>, int, int) gfpaRiffControlChange =
      lib.lookupFunction<
          Void Function(Pointer<Void>, Int32, Int32),
          void Function(Pointer<Void>, int, int)
      >('gfpa_riff_control_change');

  /// Vocoder: start a note (gfpa_vocoder_note_on). Queued for the audio
  /// thread; a no-op on a handle that is not a Vocoder.
  late final void Function(Pointer<Void>, int, int) gfpaVocoderNoteOn =
      lib.lookupFunction<
          Void Function(Pointer<Void>, Int32, Int32),
          void Function(Pointer<Void>, int, int)
      >('gfpa_vocoder_note_on');

  /// Vocoder: release a note (gfpa_vocoder_note_off).
  late final void Function(Pointer<Void>, int) gfpaVocoderNoteOff =
      lib.lookupFunction<
          Void Function(Pointer<Void>, Int32),
          void Function(Pointer<Void>, int)
      >('gfpa_vocoder_note_off');

  /// Vocoder: release every note (gfpa_vocoder_all_notes_off).
  late final void Function(Pointer<Void>) gfpaVocoderAllNotesOff =
      lib.lookupFunction<
          Void Function(Pointer<Void>),
          void Function(Pointer<Void>)
      >('gfpa_vocoder_all_notes_off');

  /// Vocoder: pitch bend, the 14-bit MIDI word (gfpa_vocoder_pitch_bend).
  late final void Function(Pointer<Void>, int) gfpaVocoderPitchBend =
      lib.lookupFunction<
          Void Function(Pointer<Void>, Int32),
          void Function(Pointer<Void>, int)
      >('gfpa_vocoder_pitch_bend');

  /// Vocoder: a MIDI controller (gfpa_vocoder_control_change).
  late final void Function(Pointer<Void>, int, int) gfpaVocoderControlChange =
      lib.lookupFunction<
          Void Function(Pointer<Void>, Int32, Int32),
          void Function(Pointer<Void>, int, int)
      >('gfpa_vocoder_control_change');

  /// Vocoder: microtonal tuning, 128 cents or null (gfpa_vocoder_set_tuning).
  late final void Function(Pointer<Void>, Pointer<Double>) gfpaVocoderSetTuning =
      lib.lookupFunction<
          Void Function(Pointer<Void>, Pointer<Double>),
          void Function(Pointer<Void>, Pointer<Double>)
      >('gfpa_vocoder_set_tuning');

  /// Vocoder: read the voice from the microphone through a reader function
  /// address, or 0 for its input (gfpa_vocoder_set_mic_reader).
  late final void Function(Pointer<Void>, int) gfpaVocoderSetMicReader =
      lib.lookupFunction<
          Void Function(Pointer<Void>, IntPtr),
          void Function(Pointer<Void>, int)
      >('gfpa_vocoder_set_mic_reader');

  /// Vocoder: loudest voice sample since the last call
  /// (gfpa_vocoder_take_input_peak).
  late final double Function(Pointer<Void>) gfpaVocoderTakeInputPeak =
      lib.lookupFunction<
          Float Function(Pointer<Void>),
          double Function(Pointer<Void>)
      >('gfpa_vocoder_take_input_peak');

  /// Vocoder: loudest output sample since the last call
  /// (gfpa_vocoder_take_output_peak).
  late final double Function(Pointer<Void>) gfpaVocoderTakeOutputPeak =
      lib.lookupFunction<
          Float Function(Pointer<Void>),
          double Function(Pointer<Void>)
      >('gfpa_vocoder_take_output_peak');

  /// Riff guitar: the address of its desktop render function
  /// (gfpa_riff_render_fn), 0 when the handle is not a Riff.
  late final int Function(Pointer<Void>) gfpaRiffRenderFn =
      lib.lookupFunction<
          IntPtr Function(Pointer<Void>),
          int Function(Pointer<Void>)
      >('gfpa_riff_render_fn');

  /// Set the bypass state of a DSP instance.
  ///
  /// When bypassed (true), the insert callback copies input to output unchanged.
  /// Thread-safe: uses std::atomic<bool> internally.
  late final void Function(Pointer<Void>, bool) gfpaDspSetBypass =
      lib.lookupFunction<
          Void Function(Pointer<Void>, Bool),
          void Function(Pointer<Void>, bool)
      >('gfpa_dsp_set_bypass');

  /// Return the static insert callback function pointer for this DSP instance.
  /// The type is treated as Pointer(Void) since Dart FFI cannot store function
  /// pointers in typed fields directly; the native side casts it correctly.
  late final Pointer<Void> Function(Pointer<Void>) gfpaDspInsertFn =
      lib.lookupFunction<
          Pointer<Void> Function(Pointer<Void>),
          Pointer<Void> Function(Pointer<Void>)
      >('gfpa_dsp_insert_fn');

  /// Return the userdata pointer to pass alongside the insert callback.
  late final Pointer<Void> Function(Pointer<Void>) gfpaDspUserdata =
      lib.lookupFunction<
          Pointer<Void> Function(Pointer<Void>),
          Pointer<Void> Function(Pointer<Void>)
      >('gfpa_dsp_userdata');

  /// Destroy a DSP instance and free all associated resources.
  late final void Function(Pointer<Void>) gfpaDspDestroy =
      lib.lookupFunction<
          Void Function(Pointer<Void>),
          void Function(Pointer<Void>)
      >('gfpa_dsp_destroy');

  /// Set the global BPM for BPM-synced effects (delay, wah, chorus).
  late final void Function(double) gfpaSetBpm =
      lib.lookupFunction<Void Function(Double), void Function(double)>('gfpa_set_bpm');

  // ── GFPA master-insert chain ───────────────────────────────────────────────

  /// Phase H — atomic master insert chain commit.
  ///
  /// Takes flat C arrays of sources / effect fn pointers / effect
  /// userdatas and installs a complete chain in one native call. No
  /// merge heuristic runs: the caller (the Dart plan builder) has
  /// already guaranteed that each effectUserdata is unique across
  /// chains, so the native side just appends the chain as-is.
  ///
  /// Both the sources array and the effects array are typed as
  /// `Pointer<Pointer<Void>>` at the FFI boundary (the same size and
  /// ABI as a true array of function pointers). The native side casts
  /// each entry back to the correct function-pointer type. Keeping the
  /// FFI binding weakly typed here lets us populate the array from
  /// `gfpaDspInsertFn(...)` which returns `Pointer<Void>` — otherwise
  /// we would have to `.cast<NativeFunction<…>>()` every single entry.
  late final void Function(
    Pointer<Void>,
    Pointer<Pointer<Void>>,
    int,
    Pointer<Pointer<Void>>,
    Pointer<Pointer<Void>>,
    int,
  ) dvhSetMasterInsertChain = lib.lookupFunction<
      Void Function(
        Pointer<Void>,
        Pointer<Pointer<Void>>,
        Int32,
        Pointer<Pointer<Void>>,
        Pointer<Pointer<Void>>,
        Int32,
      ),
      void Function(
        Pointer<Void>,
        Pointer<Pointer<Void>>,
        int,
        Pointer<Pointer<Void>>,
        Pointer<Pointer<Void>>,
        int,
      )
  >('dvh_set_master_insert_chain');

  /// Remove all inserts for a specific source render function.
  late final void Function(
    Pointer<Void>,
    Pointer<NativeFunction<Void Function(Pointer<Float>, Pointer<Float>, Int32)>>,
  ) dvhRemoveMasterInsert = lib.lookupFunction<
      Void Function(
        Pointer<Void>,
        Pointer<NativeFunction<Void Function(Pointer<Float>, Pointer<Float>, Int32)>>,
      ),
      void Function(
        Pointer<Void>,
        Pointer<NativeFunction<Void Function(Pointer<Float>, Pointer<Float>, Int32)>>,
      )
  >('dvh_remove_master_insert');

  /// Remove the insert matching [dspHandle] from all source chains and drain.
  /// Must be called BEFORE gfpa_dsp_destroy to prevent use-after-free crashes.
  late final void Function(Pointer<Void>, Pointer<Void>) dvhRemoveMasterInsertByHandle =
      lib.lookupFunction<
          Void Function(Pointer<Void>, Pointer<Void>),
          void Function(Pointer<Void>, Pointer<Void>)
      >('dvh_remove_master_insert_by_handle');

  /// Remove all registered master inserts (all fan-in chains).
  late final void Function(Pointer<Void>) dvhClearMasterInserts =
      lib.lookupFunction<
          Void Function(Pointer<Void>),
          void Function(Pointer<Void>)
      >('dvh_clear_master_inserts');

  /// Remove all registered master render contributors.
  late final void Function(Pointer<Void>) dvhClearMasterRenders =
      lib.lookupFunction<
          Void Function(Pointer<Void>),
          void Function(Pointer<Void>)
      >('dvh_clear_master_renders');

  // macOS specific audio management
  /// Start the miniaudio playback thread (macOS CoreAudio, Windows WASAPI).
  /// The native backend picks the platform backend automatically — this
  /// one function is used on both desktops. Linux uses dvhStartJackClient.
  late final int Function(Pointer<Void>) dvhStartDesktopAudio =
      lib.lookupFunction<Int32 Function(Pointer<Void>), int Function(Pointer<Void>)>('dvh_start_desktop_audio');

  /// Stop the miniaudio playback thread (macOS + Windows).
  late final void Function(Pointer<Void>) dvhStopDesktopAudio =
      lib.lookupFunction<Void Function(Pointer<Void>), void Function(Pointer<Void>)>('dvh_stop_desktop_audio');

  // Parameter unit/group API.
  late final int Function(Pointer<Void>, int) dvhParamUnitId =
      lib.lookupFunction<Int32 Function(Pointer<Void>, Int32),
          int Function(Pointer<Void>, int)>('dvh_param_unit_id');

  late final int Function(Pointer<Void>) dvhUnitCount =
      lib.lookupFunction<Int32 Function(Pointer<Void>),
          int Function(Pointer<Void>)>('dvh_unit_count');

  late final int Function(Pointer<Void>, int, Pointer<Utf8>, int) dvhUnitName =
      lib.lookupFunction<
          Int32 Function(Pointer<Void>, Int32, Pointer<Utf8>, Int32),
          int Function(Pointer<Void>, int, Pointer<Utf8>, int)>('dvh_unit_name');

  // Plugin editor GUI (X11 on Linux, stubs elsewhere).
  late final int Function(Pointer<Void>, Pointer<Utf8>) dvhOpenEditor =
      lib.lookupFunction<
          IntPtr Function(Pointer<Void>, Pointer<Utf8>),
          int Function(Pointer<Void>, Pointer<Utf8>)
      >('dvh_open_editor');

  late final void Function(Pointer<Void>) dvhCloseEditor =
      lib.lookupFunction<
          Void Function(Pointer<Void>),
          void Function(Pointer<Void>)
      >('dvh_close_editor');

  late final int Function(Pointer<Void>) dvhEditorIsOpen =
      lib.lookupFunction<
          Int32 Function(Pointer<Void>),
          int Function(Pointer<Void>)
      >('dvh_editor_is_open');

  // macOS specific editor
  late final int Function(Pointer<Void>, Pointer<Utf8>) dvhMacOpenEditor =
      lib.lookupFunction<IntPtr Function(Pointer<Void>, Pointer<Utf8>), int Function(Pointer<Void>, Pointer<Utf8>)>('dvh_mac_open_editor');

  late final void Function(Pointer<Void>) dvhMacCloseEditor =
      lib.lookupFunction<Void Function(Pointer<Void>), void Function(Pointer<Void>)>('dvh_mac_close_editor');

  late final int Function(Pointer<Void>) dvhMacEditorIsOpen =
      lib.lookupFunction<Int32 Function(Pointer<Void>), int Function(Pointer<Void>)>('dvh_mac_editor_is_open');

  // ── Audio Looper bindings (audio_looper.h) ──────────────────────────────

  late final int Function(Pointer<Void>, double, int) alooperCreate =
      lib.lookupFunction<
          Int32 Function(Pointer<Void>, Float, Int32),
          int Function(Pointer<Void>, double, int)
      >('dvh_alooper_create');

  late final void Function(Pointer<Void>, int) alooperDestroy =
      lib.lookupFunction<
          Void Function(Pointer<Void>, Int32),
          void Function(Pointer<Void>, int)
      >('dvh_alooper_destroy');

  late final void Function(Pointer<Void>, int, int) alooperSetState =
      lib.lookupFunction<
          Void Function(Pointer<Void>, Int32, Int32),
          void Function(Pointer<Void>, int, int)
      >('dvh_alooper_set_state');

  late final int Function(Pointer<Void>, int) alooperGetState =
      lib.lookupFunction<
          Int32 Function(Pointer<Void>, Int32),
          int Function(Pointer<Void>, int)
      >('dvh_alooper_get_state');

  late final void Function(int) alooperClearData =
      lib.lookupFunction<
          Void Function(Int32),
          void Function(int)
      >('dvh_alooper_clear_data');

  late final void Function(Pointer<Void>, int, double) alooperSetVolume =
      lib.lookupFunction<
          Void Function(Pointer<Void>, Int32, Float),
          void Function(Pointer<Void>, int, double)
      >('dvh_alooper_set_volume');

  late final void Function(Pointer<Void>, int, int) alooperSetReversed =
      lib.lookupFunction<
          Void Function(Pointer<Void>, Int32, Int32),
          void Function(Pointer<Void>, int, int)
      >('dvh_alooper_set_reversed');

  late final void Function(int) alooperClearSources =
      lib.lookupFunction<
          Void Function(Int32),
          void Function(int)
      >('dvh_alooper_clear_sources');

  late final void Function(int, Pointer<NativeFunction<Void Function(Pointer<Float>, Pointer<Float>, Int32)>>)
      alooperAddRenderSource = lib.lookupFunction<
          Void Function(Int32, Pointer<NativeFunction<Void Function(Pointer<Float>, Pointer<Float>, Int32)>>),
          void Function(int, Pointer<NativeFunction<Void Function(Pointer<Float>, Pointer<Float>, Int32)>>)
      >('dvh_alooper_add_render_source');

  late final void Function(int, int) alooperAddSourcePlugin =
      lib.lookupFunction<
          Void Function(Int32, Int32),
          void Function(int, int)
      >('dvh_alooper_add_source_plugin');

  late final void Function(int, int) alooperSetSkipBars =
      lib.lookupFunction<
          Void Function(Int32, Int32),
          void Function(int, int)
      >('dvh_alooper_set_skip_bars');

  late final void Function(int, int) alooperSetBarSync =
      lib.lookupFunction<
          Void Function(Int32, Int32),
          void Function(int, int)
      >('dvh_alooper_set_bar_sync');

  late final void Function(Pointer<Void>, int, double) alooperSetLengthBeats =
      lib.lookupFunction<
          Void Function(Pointer<Void>, Int32, Double),
          void Function(Pointer<Void>, int, double)
      >('dvh_alooper_set_length_beats');

  late final Pointer<Float> Function(Pointer<Void>, int) alooperGetDataL =
      lib.lookupFunction<
          Pointer<Float> Function(Pointer<Void>, Int32),
          Pointer<Float> Function(Pointer<Void>, int)
      >('dvh_alooper_get_data_l');

  late final Pointer<Float> Function(Pointer<Void>, int) alooperGetDataR =
      lib.lookupFunction<
          Pointer<Float> Function(Pointer<Void>, Int32),
          Pointer<Float> Function(Pointer<Void>, int)
      >('dvh_alooper_get_data_r');

  late final int Function(Pointer<Void>, int) alooperGetLength =
      lib.lookupFunction<
          Int32 Function(Pointer<Void>, Int32),
          int Function(Pointer<Void>, int)
      >('dvh_alooper_get_length');

  late final int Function(Pointer<Void>, int) alooperGetCapacity =
      lib.lookupFunction<
          Int32 Function(Pointer<Void>, Int32),
          int Function(Pointer<Void>, int)
      >('dvh_alooper_get_capacity');

  late final int Function(Pointer<Void>, int) alooperGetHead =
      lib.lookupFunction<
          Int32 Function(Pointer<Void>, Int32),
          int Function(Pointer<Void>, int)
      >('dvh_alooper_get_head');

  late final int Function(Pointer<Void>) alooperMemoryUsed =
      lib.lookupFunction<
          Int64 Function(Pointer<Void>),
          int Function(Pointer<Void>)
      >('dvh_alooper_memory_used');

  late final int Function(Pointer<Void>, int, Pointer<Float>, Pointer<Float>, int)
      alooperLoadData = lib.lookupFunction<
          Int32 Function(Pointer<Void>, Int32, Pointer<Float>, Pointer<Float>, Int32),
          int Function(Pointer<Void>, int, Pointer<Float>, Pointer<Float>, int)
      >('dvh_alooper_load_data');
}

/// Load the native library. The optional [path] may be used to point
/// directly at libdart_vst_host.{so,dylib,dll}. On platforms where
/// dynamic library lookup is provided by the process/executable, this
/// falls back accordingly.
DynamicLibrary loadDvh({String? path}) {
  if (path != null) return DynamicLibrary.open(path);
  if (Platform.isMacOS) return DynamicLibrary.open('libdart_vst_host.dylib');
  if (Platform.isLinux) return DynamicLibrary.open('libdart_vst_host.so');
  if (Platform.isWindows) return DynamicLibrary.open('dart_vst_host.dll');
  // Use process/executable fallback when available
  try {
    return DynamicLibrary.process();
  } catch (_) {}
  try {
    return DynamicLibrary.executable();
  } catch (_) {}
  throw UnsupportedError('Unable to locate native dart_vst_host library');
}