import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import '../models/audio_latency_status.dart';

// ── AAudio bus slot ID constants ──────────────────────────────────────────────
//
// These mirror the OBOE_BUS_SLOT_* #defines in oboe_stream_android.h.
// GF Keyboard slots use FluidSynth sfIds (assigned sequentially from 1) as
// their bus slot IDs.  Instrument slots are placed at 100+ to guarantee they
// never collide with any sfId regardless of how many soundfonts are loaded.

/// AAudio bus slot ID for the Theremin.  Matches OBOE_BUS_SLOT_THEREMIN (100).
const int kBusSlotTheremin = 100;

/// AAudio bus slot ID for the Stylophone.  Matches OBOE_BUS_SLOT_STYLOPHONE (101).
const int kBusSlotStylophone = 101;

/// AAudio bus slot ID for the Live Input source.  Unique integer above the
/// other instrument slots so it never collides with a FluidSynth sfId.
const int kBusSlotLiveInput = 103;

/// First of the four AAudio bus slots for Riff guitars (104–107).  Matches
/// OBOE_BUS_SLOT_RIFF_FIRST; one per guitar in the native pool.
const int kBusSlotRiffFirst = 104;

/// How many Riff guitars can play at once (kRiffSlots in gfpa_riff_pool.h).
const int kMaxRiffGuitars = 4;

/// First of the eight AAudio bus slots for Chip instruments (108–115).
/// Matches OBOE_BUS_SLOT_CHIP_FIRST; one per chip in the native pool.
const int kBusSlotChipFirst = 108;

/// How many Chips can play at once (kChipSlots in gfpa_chip_pool.h).
const int kMaxChips = 8;



// ── Native function type definitions ─────────────────────────────────────────

/// Native signature for gfpa_dsp_create.
typedef _GfpaDspCreateNative = Pointer<Void> Function(
    Pointer<Utf8> pluginId, Int32 sampleRate, Int32 blockSize);

/// Dart binding for gfpa_dsp_create.
typedef _GfpaDspCreate = Pointer<Void> Function(
    Pointer<Utf8> pluginId, int sampleRate, int blockSize);

/// Native signature for gfpa_dsp_set_param.
typedef _GfpaDspSetParamNative = Void Function(
    Pointer<Void> handle, Pointer<Utf8> paramId, Double value);

/// Dart binding for gfpa_dsp_set_param.
typedef _GfpaDspSetParam = void Function(
    Pointer<Void> handle, Pointer<Utf8> paramId, double value);

/// Native signature for gfpa_dsp_set_bypass.
typedef _GfpaDspSetBypassNative = Void Function(
    Pointer<Void> handle, Bool bypassed);

/// Dart binding for gfpa_dsp_set_bypass.
typedef _GfpaDspSetBypass = void Function(
    Pointer<Void> handle, bool bypassed);

/// Native signature for gfpa_dsp_get_readout.
typedef _GfpaDspGetReadoutNative = Double Function(
    Pointer<Void> handle, Pointer<Utf8> readoutId);

/// Dart binding for gfpa_dsp_get_readout.
typedef _GfpaDspGetReadout = double Function(
    Pointer<Void> handle, Pointer<Utf8> readoutId);

/// Native signature for gfpa_dsp_load_ir.
typedef _GfpaDspLoadIrNative = Int32 Function(
    Pointer<Void> handle, Pointer<Float> samples, Int32 n, Double sampleRate);

/// Dart binding for gfpa_dsp_load_ir.
typedef _GfpaDspLoadIr = int Function(
    Pointer<Void> handle, Pointer<Float> samples, int n, double sampleRate);

/// Native signature for gfpa_riff_note_on / gfpa_riff_control_change.
typedef _GfpaRiffTwoIntNative = Void Function(Pointer<Void>, Int32, Int32);

/// Dart binding for gfpa_riff_note_on / gfpa_riff_control_change.
typedef _GfpaRiffTwoInt = void Function(Pointer<Void>, int, int);

/// Native signature for gfpa_riff_note_off.
typedef _GfpaRiffOneIntNative = Void Function(Pointer<Void>, Int32);

/// Dart binding for gfpa_riff_note_off.
typedef _GfpaRiffOneInt = void Function(Pointer<Void>, int);

/// Native signature for gfpa_riff_pitch_bend.
typedef _GfpaRiffBendNative = Void Function(Pointer<Void>, Double);

/// Dart binding for gfpa_riff_pitch_bend.
typedef _GfpaRiffBend = void Function(Pointer<Void>, double);

/// Native signature for gfpa_riff_set_tuning.
typedef _GfpaRiffTuningNative = Void Function(Pointer<Void>, Pointer<Double>);

/// Dart binding for gfpa_riff_set_tuning.
typedef _GfpaRiffTuning = void Function(Pointer<Void>, Pointer<Double>);

/// Native signature for gfpa_riff_bus_render_fn.
typedef _GfpaRiffLoadBankNative = Int32 Function(Pointer<Utf8>);
typedef _GfpaRiffLoadBank = int Function(Pointer<Utf8>);
typedef _GfpaRiffFnNative = IntPtr Function(Pointer<Void>);

/// Dart binding for gfpa_riff_bus_render_fn.
typedef _GfpaRiffFn = int Function(Pointer<Void>);

/// Native signature for gfpa_dsp_clear_ir.
typedef _GfpaDspClearIrNative = Int32 Function(Pointer<Void> handle);

/// Dart binding for gfpa_dsp_clear_ir.
typedef _GfpaDspClearIr = int Function(Pointer<Void> handle);

/// Native signature for gfpa_dsp_destroy.
typedef _GfpaDspDestroyNative = Void Function(Pointer<Void> handle);

/// Dart binding for gfpa_dsp_destroy.
typedef _GfpaDspDestroy = void Function(Pointer<Void> handle);

/// Native signature for gfpa_android_remove_insert.
typedef _GfpaAndroidRemoveInsertNative = Void Function(Pointer<Void> handle);

/// Dart binding for gfpa_android_remove_insert.
typedef _GfpaAndroidRemoveInsert = void Function(Pointer<Void> handle);

/// Native signature for gfpa_android_clear_all_inserts.
typedef _GfpaAndroidClearAllInsertsNative = Void Function();

/// Dart binding for gfpa_android_clear_all_inserts.
typedef _GfpaAndroidClearAllInserts = void Function();

/// Native signature for gfpa_android_set_chain_for_slot (Phase H).
typedef _GfpaAndroidSetChainForSlotNative = Void Function(
    Int32 busSlotId, Pointer<Pointer<Void>> dspHandles, Int32 handleCount);

/// Dart binding for gfpa_android_set_chain_for_slot.
typedef _GfpaAndroidSetChainForSlot = void Function(
    int busSlotId, Pointer<Pointer<Void>> dspHandles, int handleCount);

/// Native signature for gfpa_android_set_bpm.
typedef _GfpaAndroidSetBpmNative = Void Function(Double bpm);

/// Dart binding for gfpa_android_set_bpm.
typedef _GfpaAndroidSetBpm = void Function(double bpm);

// ── oboe_stream_android bindings ──────────────────────────────────────────────

/// Routed-device id reported while the direct USB output is the clock
/// (OBOE_ROUTED_DEVICE_USB_DIRECT in oboe_stream_android.h).
const int kRoutedDeviceUsbDirect = -2;

/// AudioSourceRenderFn native type: void (*)(float*, float*, int32, void*).
///
/// This is the render callback signature for all bus sources (keyboards,
/// Theremin, Stylophone, Vocoder).  The function pointer value comes from
/// audio_input.so via [thereminBusRenderFnAddr()].
typedef _AudioSourceRenderFnNative =
    Void Function(Pointer<Float>, Pointer<Float>, Int32, Pointer<Void>);

/// Native signature for oboe_stream_add_source.
typedef _OboeStreamAddSourceNative = Void Function(
    Pointer<NativeFunction<_AudioSourceRenderFnNative>>, // renderFn
    Pointer<Void>,                                       // userdata
    Int32);                                              // busSlotId

/// Dart binding for oboe_stream_add_source.
typedef _OboeStreamAddSource = void Function(
    Pointer<NativeFunction<_AudioSourceRenderFnNative>>,
    Pointer<Void>,
    int);

/// AudioTapFn native type: void (*)(const float*, int32).
///
/// The rack's output is handed to a function of this shape every block. The
/// pointer value comes from `gf_reh_rack_tap_fn_addr()` in libaudio_input.so.
typedef _AudioTapFnNative = Void Function(Pointer<Float>, Int32);

/// Native signature for oboe_stream_set_rack_tap.
typedef _OboeStreamSetRackTapNative =
    Void Function(Pointer<NativeFunction<_AudioTapFnNative>>);

/// Dart binding for oboe_stream_set_rack_tap.
typedef _OboeStreamSetRackTap =
    void Function(Pointer<NativeFunction<_AudioTapFnNative>>);

/// Native signature for oboe_stream_set_output_tap.
typedef _OboeStreamSetOutputTapNative =
    Void Function(Pointer<NativeFunction<_AudioTapFnNative>>);

/// Dart binding for oboe_stream_set_output_tap.
typedef _OboeStreamSetOutputTap =
    void Function(Pointer<NativeFunction<_AudioTapFnNative>>);

/// Native signature for oboe_stream_set_monitor_source.
typedef _OboeStreamSetMonitorSourceNative = Void Function(
    Pointer<NativeFunction<_AudioSourceRenderFnNative>>);

/// Dart binding for oboe_stream_set_monitor_source.
typedef _OboeStreamSetMonitorSource = void Function(
    Pointer<NativeFunction<_AudioSourceRenderFnNative>>);

/// Native signature for oboe_stream_remove_source.
typedef _OboeStreamRemoveSourceNative = Void Function(Int32 busSlotId);

/// Dart binding for oboe_stream_remove_source.
typedef _OboeStreamRemoveSource = void Function(int busSlotId);

// ── GfpaAndroidBindings ───────────────────────────────────────────────────────

/// FFI bindings for the GFPA Android DSP functions exported from
/// `libnative-lib.so` (the `flutter_midi_pro` native library).
///
/// On Android, `libnative-lib.so` bundles both FluidSynth audio and the
/// GFPA DSP insert chain (reverb, delay, wah, EQ, compressor, chorus).
/// This class provides Dart access to the insert-chain management API and
/// to the core DSP create/set-param/destroy lifecycle.
///
/// Usage:
/// ```dart
/// final h = GfpaAndroidBindings.instance.createDsp('com.grooveforge.reverb');
/// GfpaAndroidBindings.instance.gfpaDspSetParam(h, 'mix', 0.4);
/// GfpaAndroidBindings.instance.gfpaAndroidSetChainForSlot(busSlot, [h]);
/// // … later …
/// GfpaAndroidBindings.instance.gfpaAndroidRemoveInsert(h);
/// GfpaAndroidBindings.instance.gfpaDspDestroy(h);
/// ```
class GfpaAndroidBindings {
  /// Singleton accessor.  Initialised once on first access.
  static final GfpaAndroidBindings instance = GfpaAndroidBindings._();

  GfpaAndroidBindings._() {
    // Open the shared library that contains both the Flutter MIDI Pro JNI
    // entry points and the GFPA DSP insert-chain symbols.
    _lib = DynamicLibrary.open('libnative-lib.so');
  }

  late final DynamicLibrary _lib;

  /// The library holding the GFPA symbols, for the `.gfpd` graph builder.
  DynamicLibrary get library => _lib;

  // ── Lazy FFI bindings ────────────────────────────────────────────────────

  /// Create a native GFPA DSP instance for [pluginId].
  ///
  /// Returns nullptr for unrecognised plugin IDs.
  late final _GfpaDspCreate _gfpaDspCreate =
      _lib.lookupFunction<_GfpaDspCreateNative, _GfpaDspCreate>(
          'gfpa_dsp_create');

  /// Set a DSP parameter using its string ID and physical (denormalised) value.
  ///
  /// Thread-safe: may be called from the Dart isolate while the Oboe thread
  /// runs — the native implementation uses std::atomic internally.
  late final _GfpaDspSetParam _gfpaDspSetParam =
      _lib.lookupFunction<_GfpaDspSetParamNative, _GfpaDspSetParam>(
          'gfpa_dsp_set_param');

  /// Set the bypass state of a native GFPA DSP instance.
  ///
  /// Thread-safe: uses `std::atomic<bool>` internally. When bypassed, the
  /// insert callback copies input to output unchanged (zero CPU cost on
  /// the audio thread — single relaxed atomic bool load).
  late final _GfpaDspSetBypass _gfpaDspSetBypass =
      _lib.lookupFunction<_GfpaDspSetBypassNative, _GfpaDspSetBypass>(
          'gfpa_dsp_set_bypass');

  /// Read a value an effect publishes for its panel (the Autotune's note).
  late final _GfpaDspGetReadout _gfpaDspGetReadout =
      _lib.lookupFunction<_GfpaDspGetReadoutNative, _GfpaDspGetReadout>(
          'gfpa_dsp_get_readout');

  /// Load a cabinet impulse response into an Amp instance.
  late final _GfpaDspLoadIr _gfpaDspLoadIr =
      _lib.lookupFunction<_GfpaDspLoadIrNative, _GfpaDspLoadIr>(
          'gfpa_dsp_load_ir');

  /// Riff guitar: the recorded noises of a SoundFont, for every guitar.
  late final _GfpaRiffLoadBank _gfpaRiffLoadNoiseBank =
      _lib.lookupFunction<_GfpaRiffLoadBankNative, _GfpaRiffLoadBank>(
          'gfpa_riff_load_noise_bank');

  /// Riff guitar: the recorded notes of a nylon SoundFont, for the classical
  /// guitar's HD mode.
  late final _GfpaRiffLoadBank _gfpaRiffLoadClassicalBank =
      _lib.lookupFunction<_GfpaRiffLoadBankNative, _GfpaRiffLoadBank>(
          'gfpa_riff_load_classical_bank');

  /// Riff guitar MIDI entry points and its AAudio-bus render function.
  late final _GfpaRiffTwoInt _gfpaRiffNoteOn =
      _lib.lookupFunction<_GfpaRiffTwoIntNative, _GfpaRiffTwoInt>(
          'gfpa_riff_note_on');
  late final _GfpaRiffOneInt _gfpaRiffNoteOff =
      _lib.lookupFunction<_GfpaRiffOneIntNative, _GfpaRiffOneInt>(
          'gfpa_riff_note_off');
  late final _GfpaRiffBend _gfpaRiffPitchBend =
      _lib.lookupFunction<_GfpaRiffBendNative, _GfpaRiffBend>(
          'gfpa_riff_pitch_bend');
  late final _GfpaRiffTuning _gfpaRiffSetTuning =
      _lib.lookupFunction<_GfpaRiffTuningNative, _GfpaRiffTuning>(
          'gfpa_riff_set_tuning');
  late final _GfpaRiffTwoInt _gfpaRiffControlChange =
      _lib.lookupFunction<_GfpaRiffTwoIntNative, _GfpaRiffTwoInt>(
          'gfpa_riff_control_change');
  late final _GfpaRiffFn _gfpaRiffBusRenderFn =
      _lib.lookupFunction<_GfpaRiffFnNative, _GfpaRiffFn>(
          'gfpa_riff_bus_render_fn');

  /// Vocoder MIDI entry points, mic reader and meters.
  late final _GfpaRiffTwoInt _gfpaVocoderNoteOn =
      _lib.lookupFunction<_GfpaRiffTwoIntNative, _GfpaRiffTwoInt>(
          'gfpa_vocoder_note_on');
  late final _GfpaRiffOneInt _gfpaVocoderNoteOff =
      _lib.lookupFunction<_GfpaRiffOneIntNative, _GfpaRiffOneInt>(
          'gfpa_vocoder_note_off');
  late final void Function(Pointer<Void>) _gfpaVocoderAllNotesOff =
      _lib.lookupFunction<Void Function(Pointer<Void>),
          void Function(Pointer<Void>)>('gfpa_vocoder_all_notes_off');
  late final _GfpaRiffOneInt _gfpaVocoderPitchBend =
      _lib.lookupFunction<_GfpaRiffOneIntNative, _GfpaRiffOneInt>(
          'gfpa_vocoder_pitch_bend');
  late final _GfpaRiffTwoInt _gfpaVocoderControlChange =
      _lib.lookupFunction<_GfpaRiffTwoIntNative, _GfpaRiffTwoInt>(
          'gfpa_vocoder_control_change');
  late final _GfpaRiffTuning _gfpaVocoderSetTuning =
      _lib.lookupFunction<_GfpaRiffTuningNative, _GfpaRiffTuning>(
          'gfpa_vocoder_set_tuning');
  late final void Function(Pointer<Void>, int) _gfpaVocoderSetMicReader =
      _lib.lookupFunction<Void Function(Pointer<Void>, IntPtr),
          void Function(Pointer<Void>, int)>('gfpa_vocoder_set_mic_reader');
  late final double Function(Pointer<Void>) _gfpaVocoderTakeInputPeak =
      _lib.lookupFunction<Float Function(Pointer<Void>),
          double Function(Pointer<Void>)>('gfpa_vocoder_take_input_peak');
  late final double Function(Pointer<Void>) _gfpaVocoderTakeOutputPeak =
      _lib.lookupFunction<Float Function(Pointer<Void>),
          double Function(Pointer<Void>)>('gfpa_vocoder_take_output_peak');

  /// Remove an Amp instance's cabinet impulse response.
  late final _GfpaDspClearIr _gfpaDspClearIr =
      _lib.lookupFunction<_GfpaDspClearIrNative, _GfpaDspClearIr>(
          'gfpa_dsp_clear_ir');

  /// Destroy a native GFPA DSP instance and free its resources.
  ///
  /// The caller must call [gfpaAndroidRemoveInsert] before destroying the
  /// handle to prevent a dangling function pointer on the audio thread.
  late final _GfpaDspDestroy _gfpaDspDestroy =
      _lib.lookupFunction<_GfpaDspDestroyNative, _GfpaDspDestroy>(
          'gfpa_dsp_destroy');

  /// Remove a DSP handle from whichever per-keyboard chain it belongs to.
  ///
  /// Searches all chains.  No-op if the handle is not currently registered.
  late final _GfpaAndroidRemoveInsert _gfpaAndroidRemoveInsert = _lib
      .lookupFunction<_GfpaAndroidRemoveInsertNative, _GfpaAndroidRemoveInsert>(
          'gfpa_android_remove_insert');

  /// Clear every insert from every per-keyboard chain.
  ///
  /// Should be called at the start of each [syncAudioRouting] rebuild so that
  /// stale registrations from prior configurations are cleared.
  late final _GfpaAndroidClearAllInserts _gfpaAndroidClearAllInserts = _lib
      .lookupFunction<_GfpaAndroidClearAllInsertsNative,
          _GfpaAndroidClearAllInserts>('gfpa_android_clear_all_inserts');

  /// Phase H — atomic chain commit for one Oboe bus slot.
  ///
  /// Replaces the entire per-slot insert chain with a new ordered
  /// list of DSP handles in a single FFI call. Preferred entry point
  /// for the plan-driven routing adapter.
  late final _GfpaAndroidSetChainForSlot _gfpaAndroidSetChainForSlot = _lib
      .lookupFunction<_GfpaAndroidSetChainForSlotNative,
          _GfpaAndroidSetChainForSlot>('gfpa_android_set_chain_for_slot');

  /// Forward the current transport BPM to all BPM-synced GFPA effects.
  ///
  /// Stores the value atomically; the Oboe thread reads it without locking.
  late final _GfpaAndroidSetBpm _gfpaAndroidSetBpm =
      _lib.lookupFunction<_GfpaAndroidSetBpmNative, _GfpaAndroidSetBpm>(
          'gfpa_android_set_bpm');

  /// Register a generic audio source on the shared AAudio bus.
  ///
  /// [renderFnAddr] — raw address of an AudioSourceRenderFn-compatible C
  ///   function (e.g. from [thereminBusRenderFnAddr()]).
  /// [busSlotId]    — unique slot identifier (see OBOE_BUS_SLOT_* constants).
  ///   The same ID is used to look up the GFPA insert chain for this source.
  late final _OboeStreamAddSource _oboeStreamAddSource =
      _lib.lookupFunction<_OboeStreamAddSourceNative, _OboeStreamAddSource>(
          'oboe_stream_add_source');

  /// Which Android device the output stream is routed to.
  late final int Function() _oboeStreamGetRoutedDeviceId = _lib
      .lookup<NativeFunction<Int32 Function()>>(
          'oboe_stream_get_routed_device_id')
      .asFunction();

  /// OBOE_LATENCY_* bits describing the output path right now.
  late final int Function() _oboeStreamGetLatencyStatus = _lib
      .lookup<NativeFunction<Int32 Function()>>(
          'oboe_stream_get_latency_status')
      .asFunction();

  /// Buffer latency in microseconds, negative when no stream is open.
  late final int Function() _oboeStreamGetBufferLatencyUs = _lib
      .lookup<NativeFunction<Int32 Function()>>(
          'oboe_stream_get_buffer_latency_us')
      .asFunction();

  /// Clears the sticky degradation latches and reopens the stream.
  late final void Function() _oboeStreamClearLatencyLatches = _lib
      .lookup<NativeFunction<Void Function()>>(
          'oboe_stream_clear_latency_latches')
      .asFunction();

  /// Render a C function on the monitor source, after the tap has read the
  /// rack.
  late final _OboeStreamSetMonitorSource _oboeStreamSetMonitorSource =
      _lib.lookupFunction<_OboeStreamSetMonitorSourceNative,
          _OboeStreamSetMonitorSource>('oboe_stream_set_monitor_source');

  /// Send the rack's mixed output to a C function every audio block.
  late final _OboeStreamSetRackTap _oboeStreamSetRackTap =
      _lib.lookupFunction<_OboeStreamSetRackTapNative, _OboeStreamSetRackTap>(
          'oboe_stream_set_rack_tap');

  late final _OboeStreamSetOutputTap _oboeStreamSetOutputTap =
      _lib.lookupFunction<_OboeStreamSetOutputTapNative,
          _OboeStreamSetOutputTap>('oboe_stream_set_output_tap');

  /// Unregister an audio source from the AAudio bus.
  ///
  /// Blocks until any in-flight audio callback snapshot that captured this
  /// source has fully completed before returning.
  late final _OboeStreamRemoveSource _oboeStreamRemoveSource =
      _lib.lookupFunction<_OboeStreamRemoveSourceNative, _OboeStreamRemoveSource>(
          'oboe_stream_remove_source');

  // ── Public API ────────────────────────────────────────────────────────────

  /// Create a native DSP instance for [pluginId].
  ///
  /// Converts [pluginId] to a native UTF-8 string, calls [gfpa_dsp_create],
  /// frees the temporary string, and returns the opaque handle.
  ///
  /// [sampleRate] — output sample rate in Hz (default 48000).
  /// [blockSize]  — maximum block size in frames. Defaults to 4096, which
  ///   is the `kMaxFrames` ceiling the AAudio callback clamps every burst
  ///   to. Effects size their scratch buffers from this number once, at
  ///   construction, and then index them with the block size the callback
  ///   actually delivers — so anything smaller than the ceiling is a buffer
  ///   overrun on any device whose burst is larger. Low-latency phones do
  ///   report 96–240 frames, but a device that falls back to a non
  ///   low-latency path can hand over 1024 or more.
  ///
  /// Returns [nullptr] if [pluginId] is not recognised by the native DSP.
  Pointer<Void> createDsp(String pluginId,
      {int sampleRate = 48000, int blockSize = 4096}) {
    final nativeId = pluginId.toNativeUtf8();
    try {
      return _gfpaDspCreate(nativeId, sampleRate, blockSize);
    } finally {
      malloc.free(nativeId);
    }
  }

  /// Set a physical parameter value on an existing DSP handle.
  ///
  /// [handle]        — handle returned by [createDsp].
  /// [paramId]       — parameter string ID (e.g. "mix", "time", "depth").
  /// [physicalValue] — value in the parameter's declared range.
  void gfpaDspSetParam(Pointer<Void> handle, String paramId,
      double physicalValue) {
    final nativeParam = paramId.toNativeUtf8();
    try {
      _gfpaDspSetParam(handle, nativeParam, physicalValue);
    } finally {
      malloc.free(nativeParam);
    }
  }

  /// Set the bypass state of a native DSP instance.
  ///
  /// Zero CPU cost on the audio thread when bypassed — single relaxed
  /// atomic bool load, then memcpy of input to output.
  void gfpaDspSetBypass(Pointer<Void> handle, bool bypassed) =>
      _gfpaDspSetBypass(handle, bypassed);

  /// Read the value [readoutId] published by a native DSP instance, or NaN
  /// when the effect publishes nothing under that name.
  double gfpaDspGetReadout(Pointer<Void> handle, String readoutId) {
    final nativeId = readoutId.toNativeUtf8();
    try {
      return _gfpaDspGetReadout(handle, nativeId);
    } finally {
      malloc.free(nativeId);
    }
  }

  /// Load a speaker-cabinet impulse response into an Amp DSP instance.
  ///
  /// [samples] are mono at [sampleRate] Hz, copied to native memory for the
  /// call. The native side prepares the IR on this thread (tens of ms for a
  /// long file) and hands it to the audio thread. Returns true on success.
  bool gfpaDspLoadIr(Pointer<Void> handle, Float32List samples,
      double sampleRate) {
    final buf = malloc<Float>(samples.length);
    try {
      buf.asTypedList(samples.length).setAll(0, samples);
      return _gfpaDspLoadIr(handle, buf, samples.length, sampleRate) == 0;
    } finally {
      malloc.free(buf);
    }
  }

  /// Remove the cabinet impulse response from an Amp DSP instance; the audio
  /// thread fades it out. Returns true on success.
  bool gfpaDspClearIr(Pointer<Void> handle) => _gfpaDspClearIr(handle) == 0;

  /// Loads the recorded noises of the SoundFont at [sf2Path] for every Riff
  /// guitar. Returns how many recordings were found.
  int gfpaRiffLoadNoiseBank(String sf2Path) {
    final p = sf2Path.toNativeUtf8();
    try {
      return _gfpaRiffLoadNoiseBank(p);
    } finally {
      malloc.free(p);
    }
  }

  /// Loads the recorded notes of the nylon SoundFont at [sf2Path] for the
  /// classical guitar's HD mode. Returns how many notes were found.
  int gfpaRiffLoadClassicalBank(String sf2Path) {
    final p = sf2Path.toNativeUtf8();
    try {
      return _gfpaRiffLoadClassicalBank(p);
    } finally {
      malloc.free(p);
    }
  }

  /// Picks [note] at [velocity] on a Riff guitar; queued for the audio thread.
  void gfpaRiffNoteOn(Pointer<Void> handle, int note, int velocity) =>
      _gfpaRiffNoteOn(handle, note, velocity);

  /// Lets go of [note] on a Riff guitar.
  void gfpaRiffNoteOff(Pointer<Void> handle, int note) =>
      _gfpaRiffNoteOff(handle, note);

  /// Pitch bend in [-1, 1] on a Riff guitar.
  void gfpaRiffPitchBend(Pointer<Void> handle, double bend) =>
      _gfpaRiffPitchBend(handle, bend);

  /// Retunes a Riff guitar: 128 cents offsets, or [nullptr] for equal
  /// temperament. Copied before returning.
  void gfpaRiffSetTuning(Pointer<Void> handle, Pointer<Double> cents) =>
      _gfpaRiffSetTuning(handle, cents);

  /// A MIDI controller on a Riff guitar (vibrato, sustain, all notes off).
  void gfpaRiffControlChange(Pointer<Void> handle, int cc, int value) =>
      _gfpaRiffControlChange(handle, cc, value);

  /// Address of a Riff guitar's AAudio-bus render function, for
  /// [oboeStreamAddSource]; 0 when [handle] is not a Riff.
  int gfpaRiffBusRenderFn(Pointer<Void> handle) => _gfpaRiffBusRenderFn(handle);

  /// Starts [note] on a Vocoder; queued for the audio thread.
  void gfpaVocoderNoteOn(Pointer<Void> handle, int note, int velocity) =>
      _gfpaVocoderNoteOn(handle, note, velocity);

  /// Releases [note] on a Vocoder.
  void gfpaVocoderNoteOff(Pointer<Void> handle, int note) =>
      _gfpaVocoderNoteOff(handle, note);

  /// Releases every note on a Vocoder.
  void gfpaVocoderAllNotesOff(Pointer<Void> handle) =>
      _gfpaVocoderAllNotesOff(handle);

  /// Pitch bend on a Vocoder, the 14-bit MIDI word (8192 = centre).
  void gfpaVocoderPitchBend(Pointer<Void> handle, int raw) =>
      _gfpaVocoderPitchBend(handle, raw);

  /// A MIDI controller on a Vocoder (CC 1 = vibrato).
  void gfpaVocoderControlChange(Pointer<Void> handle, int cc, int value) =>
      _gfpaVocoderControlChange(handle, cc, value);

  /// Retunes a Vocoder: 128 cents offsets, or [nullptr]. Copied.
  void gfpaVocoderSetTuning(Pointer<Void> handle, Pointer<Double> cents) =>
      _gfpaVocoderSetTuning(handle, cents);

  /// Makes a Vocoder read its voice from the mic reader at [readerFn], or
  /// from its input when 0.
  void gfpaVocoderSetMicReader(Pointer<Void> handle, int readerFn) =>
      _gfpaVocoderSetMicReader(handle, readerFn);

  /// The Vocoder's loudest voice and output samples since the last call.
  (double, double) gfpaVocoderTakePeaks(Pointer<Void> handle) => (
        _gfpaVocoderTakeInputPeak(handle),
        _gfpaVocoderTakeOutputPeak(handle),
      );

  /// Destroy a native DSP instance.
  ///
  /// Call [gfpaAndroidRemoveInsert] first to avoid a dangling pointer on the
  /// audio thread.
  void gfpaDspDestroy(Pointer<Void> handle) => _gfpaDspDestroy(handle);

  /// Remove [handle] from whichever per-keyboard chain it belongs to.
  void gfpaAndroidRemoveInsert(Pointer<Void> handle) =>
      _gfpaAndroidRemoveInsert(handle);

  /// Clear every insert from every per-keyboard chain.
  void gfpaAndroidClearAllInserts() => _gfpaAndroidClearAllInserts();

  /// Phase H — atomic chain commit.
  ///
  /// Replaces the entire insert chain for [busSlotId] with the ordered
  /// list of [dspHandles]. Matches the desktop
  /// [VstHost.setMasterInsertChain] API: single native call, no merge
  /// heuristic, caller guarantees each handle appears in at most one
  /// chain across the whole host.
  ///
  /// Allocates a temporary native `Pointer<Pointer<Void>>` scratch
  /// array, calls into `libnative-lib.so`, and frees the array before
  /// returning.
  void gfpaAndroidSetChainForSlot(
      int busSlotId, List<Pointer<Void>> dspHandles) {
    if (dspHandles.isEmpty) {
      _gfpaAndroidSetChainForSlot(busSlotId, nullptr, 0);
      return;
    }
    final arr = calloc<Pointer<Void>>(dspHandles.length);
    try {
      for (var i = 0; i < dspHandles.length; i++) {
        arr[i] = dspHandles[i];
      }
      _gfpaAndroidSetChainForSlot(busSlotId, arr, dspHandles.length);
    } finally {
      calloc.free(arr);
    }
  }

  /// Forward [bpm] to all BPM-synced GFPA effects (delay, wah, chorus).
  void gfpaAndroidSetBpm(double bpm) => _gfpaAndroidSetBpm(bpm);

  /// Register an audio source on the shared AAudio bus.
  ///
  /// [renderFnAddr] — address of the C render callback (AudioSourceRenderFn).
  ///   Typically obtained via `theremin_bus_render_fn_addr()` from
  ///   libaudio_input.so.
  /// [busSlotId]    — unique integer slot identifier; also the GFPA chain key.
  ///   Use [kBusSlotTheremin] or [kBusSlotStylophone]
  ///   for non-keyboard sources.  These are placed at 100+ to avoid collisions
  ///   with FluidSynth sfIds, which are assigned sequentially from 1.
  void oboeStreamAddSource(int renderFnAddr, int busSlotId) {
    final fnPtr =
        Pointer<NativeFunction<_AudioSourceRenderFnNative>>.fromAddress(
            renderFnAddr);
    _oboeStreamAddSource(fnPtr, nullptr, busSlotId);
  }

  /// Unregister an audio source from the AAudio bus by its [busSlotId].
  ///
  /// Blocks until any in-flight audio callback snapshot has finished, so the
  /// caller may safely free any resources associated with this source.
  void oboeStreamRemoveSource(int busSlotId) =>
      _oboeStreamRemoveSource(busSlotId);

  /// The Android device id the output really plays to, 0 when no stream is
  /// open, or [kRoutedDeviceUsbDirect] while the direct USB output is active.
  int oboeStreamGetRoutedDeviceId() => _oboeStreamGetRoutedDeviceId();

  /// Which output path the bus is on, and whether a latch is holding it there.
  AudioLatencyStatus oboeStreamGetLatencyStatus() =>
      AudioLatencyStatus.fromNative(
        _oboeStreamGetLatencyStatus(),
        _oboeStreamGetBufferLatencyUs(),
      );

  /// Clears the sticky low-latency and exclusive-mode latches, then reopens
  /// the stream so the fast path is tried again.
  ///
  /// Returns immediately: the reopen runs on a native thread because opening
  /// an AAudio stream can block for seconds. Poll
  /// [oboeStreamGetLatencyStatus] afterwards to see the result.
  void oboeStreamClearLatencyLatches() => _oboeStreamClearLatencyLatches();

  /// Renders the C function at [monitorFnAddr] on the monitor source, or
  /// clears it when 0.
  ///
  /// Monitor audio is heard on the bus but is never part of what the rack tap
  /// reports. Used for the rehearsal engine and the latency probe, which are
  /// not rack sources: they are not cabled, not recorded, and must not land
  /// inside a take.
  void oboeStreamSetMonitorSource(int monitorFnAddr) {
    if (monitorFnAddr == 0) {
      _oboeStreamSetMonitorSource(nullptr);
      return;
    }
    _oboeStreamSetMonitorSource(
        Pointer<NativeFunction<_AudioSourceRenderFnNative>>.fromAddress(
            monitorFnAddr));
  }

  /// Sends the rack's output to the C function at [tapFnAddr] every block, or
  /// stops sending when [tapFnAddr] is 0.
  ///
  /// What arrives is the master mix without the rehearsal engine or the
  /// latency probe — the rack itself, and nothing that is only playing back.
  /// Used to record a rehearsal take from the rack rather than the room.
  void oboeStreamSetRackTap(int tapFnAddr) {
    if (tapFnAddr == 0) {
      _oboeStreamSetRackTap(nullptr);
      return;
    }
    _oboeStreamSetRackTap(
        Pointer<NativeFunction<_AudioTapFnNative>>.fromAddress(tapFnAddr));
  }

  /// Send the finished output mix to [tapFnAddr] each block, or 0 to stop.
  ///
  /// The counterpart to [oboeStreamSetRackTap], read after the monitor source
  /// rather than before it, so what it reports is what the loudspeaker is
  /// about to emit — metronome and other players included. That is what the
  /// echo canceller has to subtract from a take recorded in the same room.
  void oboeStreamSetOutputTap(int tapFnAddr) {
    if (tapFnAddr == 0) {
      _oboeStreamSetOutputTap(nullptr);
      return;
    }
    _oboeStreamSetOutputTap(
        Pointer<NativeFunction<_AudioTapFnNative>>.fromAddress(tapFnAddr));
  }
}
