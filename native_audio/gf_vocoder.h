// gf_vocoder.h — The Vocoder module's signal engine, one instance per slot.
//
// A vocoder makes a synth "talk": the voice (the modulator) is split into 32
// frequency bands, the loudness of each band is followed over time, and the
// same 32 bands of a synth chord (the carrier) are turned up and down to
// match. What comes out has the synth's pitch and the voice's words.
//
// Four modes:
//   0  Saw     — three detuned sawtooth copies per note
//   1  Square  — three detuned square waves per note
//   2  Choral  — three detuned glottal pulses, warm and ensemble-like
//   3  Harmony — no synth: the voice itself is pitch-shifted onto every held
//                key (gf_harmony), for singers who need help staying in tune
//
// This used to live inside audio_input.c as global state, which meant one
// vocoder for the whole app: two Vocoder modules shared every setting and
// every held note. Here everything lives in an instance.
//
// The engine does not know where its voice comes from. It is handed a block
// of modulator samples; the host decides whether those are the module's audio
// input or the microphone read directly (see gfpa_dsp.cpp).
//
// Threading: an instance is used by one thread at a time. The host queues
// notes and settings from the UI and applies them on the audio thread before
// each block. Real-time safety: after gf_vocoder_create, nothing allocates.

#ifndef GF_VOCODER_H
#define GF_VOCODER_H

#ifdef __cplusplus
extern "C" {
#endif

/// Most notes held at once.
#define GF_VOCODER_MAX_POLYPHONY 16

/// Number of frequency bands the voice is split into.
#define GF_VOCODER_NUM_BANDS 32

/// The Harmony mode's index, which needs a continuous modulator stream.
#define GF_VOCODER_MODE_HARMONY 3

typedef struct gf_vocoder gf_vocoder;

/// Builds an engine for [sample_rate] that will never be handed more than
/// [max_block] frames at once. Returns NULL when out of memory.
gf_vocoder* gf_vocoder_create(float sample_rate, int max_block);

/// Frees an engine. NULL is ignored.
void gf_vocoder_destroy(gf_vocoder* v);

/// Follows a stream rate change: the band filters are rebuilt for it.
void gf_vocoder_set_sample_rate(gf_vocoder* v, float sample_rate);

/// Mode 0..3 (see the header comment).
void gf_vocoder_set_mode(gf_vocoder* v, int mode);

/// The module's knobs, each 0..1 as the panel stores them.
/// - [noise_mix]   Breath: how much of the voice's hiss is added, which
///                 makes consonants intelligible.
/// - [env_release] Response: how fast the bands follow the voice.
/// - [bandwidth]   Sharpness: how narrow the bands are (wider is smoother,
///                 narrower is more robotic).
void gf_vocoder_set_knobs(gf_vocoder* v, float noise_mix, float env_release,
                          float bandwidth);

/// Gate: voice samples quieter than [threshold] (0..0.5 amplitude) are
/// treated as silence, so room noise does not make the synth mumble.
void gf_vocoder_set_gate(gf_vocoder* v, float threshold);

/// Sensitivity: a gain (0..20) applied to the voice before anything else.
void gf_vocoder_set_input_gain(gf_vocoder* v, float gain);

/// Starts [key] (MIDI note 0..127) at [velocity] (1..127). The pitch follows
/// the tuning table, so a key retuned by Xen plays its microtonal pitch.
void gf_vocoder_note_on(gf_vocoder* v, int key, int velocity);

/// Releases every voice playing [key].
void gf_vocoder_note_off(gf_vocoder* v, int key);

/// Releases every voice at once (transport stop, cable removed).
void gf_vocoder_all_notes_off(gf_vocoder* v);

/// Pitch bend as the 14-bit MIDI word (0..16383, centre 8192), ±2 semitones.
void gf_vocoder_pitch_bend(gf_vocoder* v, int raw);

/// A MIDI controller. CC 1 (mod wheel) sets the vibrato depth.
void gf_vocoder_control_change(gf_vocoder* v, int cc, int value);

/// Retunes the keys: [cents] holds 128 deviations from equal temperament,
/// one per MIDI note; NULL returns to equal temperament. Notes already held
/// move to their new pitch, as a retuned keyboard's do.
void gf_vocoder_set_tuning(gf_vocoder* v, const double* cents);

/// Renders [n] frames into [out] (mono) from [n] frames of voice in [mod].
///
/// The filter-bank modes tolerate a modulator that skips or repeats a few
/// samples between blocks; Harmony does not, so it must be fed a continuous
/// stream.
void gf_vocoder_process(gf_vocoder* v, const float* mod, float* out, int n);

/// The loudest voice and output samples since the last call, then reset.
void gf_vocoder_take_peaks(gf_vocoder* v, float* in_peak, float* out_peak);

#ifdef __cplusplus
}
#endif

#endif // GF_VOCODER_H
