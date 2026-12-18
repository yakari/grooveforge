// gfpa_chip_pool.h — Internal: the pool of Chip instruments behind the GFPA C API.
//
// Chip (native_audio/gf_chip.h) is an instrument, like Riff: one rack slot is
// one channel of one sound chip, the way a tracker instrument is. It borrows
// the GFPA DSP handle (gfpa_dsp_create("com.grooveforge.chip")) for its
// knobs, saved state and CC mappings, and its sound comes from a render
// function the host registers as a source.
//
// It is a pool for the reasons gfpa_riff_pool.h gives: the desktop render
// signature has no user data, and a render may race the removal of its rack
// slot. So the chips live in fixed slots that are never freed, each with its
// own trampoline, and a free slot renders silence.
//
// Threads. acquire/release/set_param/the event pushes run on the Dart isolate;
// the render functions run on the audio thread. MIDI events cross through a
// single-producer, single-consumer ring per slot; parameters through atomics
// and a sequence counter, so the chip only rebuilds its tables when a knob
// actually moved.

#ifndef GFPA_CHIP_POOL_H
#define GFPA_CHIP_POOL_H

#include <cstdint>

/// Number of Chip instruments that can play at once: enough for a whole
/// console (two pulses, a triangle, a noise, a drum kit) with room to spare.
constexpr int kChipSlots = 8;

/// Takes a free pool slot and readies its chip at [sampleRate] (used only
/// when no stream is open yet). Returns the slot, or -1 when all are taken or
/// memory ran out. Dart isolate only.
int gfpa_chip_acquire(float sampleRate);

/// Gives pool slot [slot] back. Its render goes silent at once. Dart isolate.
void gfpa_chip_release(int slot);

/// Sets a knob by its descriptor id (physical value, as the host sends it;
/// see assets/plugins/chip.gfpd for the ids and their ranges).
void gfpa_chip_slot_set_param(int slot, const char* id, float value);

/// Silences slot [slot]'s output while [muted] (the slot's bypass switch).
void gfpa_chip_slot_set_muted(int slot, bool muted);

// MIDI, queued for the audio thread. Dart isolate only.
void gfpa_chip_slot_note_on(int slot, int note, int velocity);
void gfpa_chip_slot_note_off(int slot, int note);
void gfpa_chip_slot_pitch_bend(int slot, float bend);   // -1..1
void gfpa_chip_slot_control_change(int slot, int cc, int value);

/// Microtonal tuning: 128 cents, one per MIDI note, or NULL for equal
/// temperament. Copied before returning. Dart isolate only.
void gfpa_chip_slot_set_tuning(int slot, const double* cents);

/// Render function for the desktop hosts: void (float* L, float* R, int32_t n).
void* gfpa_chip_slot_render_fn(int slot);

/// Render function for the Android bus: void (float* L, float* R, int n, void*).
void* gfpa_chip_slot_bus_render_fn(int slot);

#endif // GFPA_CHIP_POOL_H
