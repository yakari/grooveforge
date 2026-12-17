// Web-only stub for GfpaAndroidBindings — selected when dart.library.js_interop
// is available (i.e., Flutter web and Wasm targets).
//
// The Android AAudio/Oboe DSP pipeline is unavailable in the browser sandbox,
// so every method is a silent no-op.  Handles are represented as plain [int]
// (memory addresses) instead of dart:ffi Pointer<Void>, since dart:ffi is not
// available on web.

import 'dart:typed_data';

import '../models/audio_latency_status.dart';

// ── AAudio bus slot ID constants ──────────────────────────────────────────────
//
// Mirrored here so code that imports this stub (e.g. gfpa_theremin_slot_ui)
// can reference the constants without a platform guard.

/// AAudio bus slot ID for the Theremin.  Matches OBOE_BUS_SLOT_THEREMIN (100).
const int kBusSlotTheremin = 100;

/// AAudio bus slot ID for the Stylophone.  Matches OBOE_BUS_SLOT_STYLOPHONE (101).
const int kBusSlotStylophone = 101;



/// AAudio bus slot ID for the Live Input source. Web stub — unused at runtime.
const int kBusSlotLiveInput = 103;

/// First of the four AAudio bus slots for Riff guitars (mirrors native).
const int kBusSlotRiffFirst = 104;

/// How many Riff guitars can play at once (mirrors native).
const int kMaxRiffGuitars = 4;

/// First of the eight AAudio bus slots for Chip instruments (108–115).
/// Matches OBOE_BUS_SLOT_CHIP_FIRST; one per chip in the native pool.
const int kBusSlotChipFirst = 108;

/// How many Chips can play at once (kChipSlots in gfpa_chip_pool.h).
const int kMaxChips = 8;

/// Mirrors the native constant; never returned on web.
const int kRoutedDeviceUsbDirect = -2;

/// Web stub that mirrors the [GfpaAndroidBindings] public API.
///
/// All methods are no-ops — the Android AAudio bus and GFPA DSP chain are not
/// available in the browser.  Handles are plain [int] (0 = null handle).
class GfpaAndroidBindings {
  /// Singleton accessor.
  static final GfpaAndroidBindings instance = GfpaAndroidBindings._();

  GfpaAndroidBindings._();

  /// Not supported on web — returns 0 (null handle).
  int createDsp(String pluginId, {int sampleRate = 48000, int blockSize = 4096}) => 0;

  /// Not supported on web — no-op.
  void gfpaDspSetParam(int handle, String paramId, double physicalValue) {}

  /// Not supported on web — no-op.
  void gfpaDspSetBypass(int handle, bool bypassed) {}

  /// Not supported on web — nothing is ever published.
  double gfpaDspGetReadout(int handle, String readoutId) => double.nan;

  /// Not supported on web — nothing is loaded.
  bool gfpaDspLoadIr(int handle, Float32List samples, double sampleRate) =>
      false;

  /// Not supported on web — nothing is loaded.
  bool gfpaDspClearIr(int handle) => false;

  /// Not supported on web — Riff is native only.
  int gfpaRiffLoadNoiseBank(String sf2Path) => 0;

  /// Not supported on web — Riff is native only.
  int gfpaRiffLoadClassicalBank(String sf2Path) => 0;

  /// Not supported on web — Riff is native only.
  void gfpaRiffNoteOn(int handle, int note, int velocity) {}

  /// Not supported on web — Riff is native only.
  void gfpaRiffNoteOff(int handle, int note) {}

  /// Not supported on web — Riff is native only.
  void gfpaRiffPitchBend(int handle, double bend) {}

  /// Not supported on web — Riff is native only.
  void gfpaRiffControlChange(int handle, int cc, int value) {}

  /// Not supported on web — Riff is native only.
  int gfpaRiffBusRenderFn(int handle) => 0;

  /// Not supported on web — no-op.
  void gfpaDspDestroy(int handle) {}

  /// Not supported on web — no-op.
  void gfpaAndroidRemoveInsert(int handle) {}

  /// Not supported on web — no-op.
  void gfpaAndroidClearAllInserts() {}

  /// Not supported on web — no-op. Signature mirrors the native side so
  /// call sites that conditionally import this file type-check.
  void gfpaAndroidSetChainForSlot(int busSlotId, List<int> dspHandles) {}

  /// Not supported on web — no-op.
  void gfpaAndroidSetBpm(double bpm) {}

  /// Not supported on web — no-op.
  void oboeStreamAddSource(int renderFnAddr, int busSlotId) {}

  /// Not supported on web — no-op.
  void oboeStreamRemoveSource(int busSlotId) {}

  /// No-op on web: there is no AAudio bus and no rack output to tap.
  void oboeStreamSetRackTap(int tapFnAddr) {}
  void oboeStreamSetOutputTap(int tapFnAddr) {}

  /// No-op on web: there is no AAudio bus to monitor on.
  void oboeStreamSetMonitorSource(int monitorFnAddr) {}

  /// No output routing on web — always 0 (no stream).
  int oboeStreamGetRoutedDeviceId() => 0;

  /// No AAudio bus on web, so nothing can be degraded or latched.
  AudioLatencyStatus oboeStreamGetLatencyStatus() =>
      AudioLatencyStatus.unavailable;

  /// No-op on web: there are no latches to clear.
  void oboeStreamClearLatencyLatches() {}
}
