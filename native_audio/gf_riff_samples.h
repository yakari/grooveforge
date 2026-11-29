// gf_riff_samples.h — Recorded guitar noises for Riff, read from a soundfont.
//
// Riff synthesizes its noises (the squeak of fingers sliding on the wound
// strings, the tick of a finger lifting, the pick's attack). A soundfont
// that recorded them on a real guitar sounds truer; the Studio FG460s II Pro
// Guitar Pack (Mitrofanis George Gemitros, CC BY 4.0) has all three:
//
//   - chord slides: samples named "ChSld_*", a hand sliding along the neck;
//   - finger noise: "FngDrt_*", fingers leaving the strings;
//   - pick attacks: the zones of the instrument "Kof_Ws", one short sample per
//     key, which that soundfont layers over its notes;
//   - the notes themselves, for Riff's HD mode: every key from E2 to C6,
//     each recorded on the string a guitarist would play it on, at four
//     strengths (instruments "Hbr_Pr", "Sft_Pr", "Nrm_Pr", "Hrd_Pr", the
//     velocity layers of its "FG460s Pure Gtr" preset). About 27 MB, kept
//     as 16-bit samples.
//
// A soundfont without those instruments, such as the FreePats Spanish
// Classical Guitar (CC0), gives its notes from its first instrument instead:
// one velocity layer, zones that may span several keys, recordings that may
// not loop (they then ring to their end).
//
// gf_riff_noise_bank_load reads only those samples out of the file. The bank
// is then handed to every guitar (gf_riff_set_noise_bank) and read, never
// written, by the audio thread.
//
// Real-time safety: loading allocates and reads the file; never call it on
// the audio thread. A loaded bank is immutable.

#ifndef GF_RIFF_SAMPLES_H
#define GF_RIFF_SAMPLES_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/// Most samples of each kind kept.
#define GF_RIFF_BANK_MAX 64

/// One recorded sound, mono.
typedef struct {
    float* data;     ///< Samples, -1..1.
    int    len;      ///< Length in samples.
    float  rate;     ///< Recording sample rate, Hz.
} gf_riff_sample;

/// Velocity layers of the recorded notes.
#define GF_RIFF_LAYERS 4

/// One recorded note, mono, 16-bit as in the file.
typedef struct {
    int16_t* data;   ///< Samples, NULL when the key has no recording.
    int   owns;      ///< Whether this key frees [data]: a zone spanning several
                     ///< keys shares one recording between them.
    int   len;       ///< Length in samples.
    int   loop_start, loop_end;  ///< Sustain loop, in samples; none when equal.
    float rate;      ///< Recording sample rate, Hz.
    /// Pitch the recording plays at when read at its own rate, in MIDI
    /// semitones (the zone's root key less its tuning corrections).
    float pitch;
} gf_riff_note;

/// The noises Riff can play from a soundfont.
typedef struct gf_riff_noise_bank {
    gf_riff_sample slides[GF_RIFF_BANK_MAX];   ///< Hand sliding along the neck.
    int n_slides;
    gf_riff_sample lifts[GF_RIFF_BANK_MAX];    ///< Fingers leaving the strings.
    int n_lifts;
    gf_riff_sample picks[GF_RIFF_BANK_MAX];    ///< Pick attacks, by key.
    int pick_key[GF_RIFF_BANK_MAX];            ///< MIDI key of each pick attack.
    int n_picks;
    /// Recorded notes by velocity layer and MIDI key (see GF_RIFF_LAYERS).
    gf_riff_note notes[GF_RIFF_LAYERS][128];
    /// Highest velocity (1-127) each layer plays, as the preset maps them.
    int layer_top[GF_RIFF_LAYERS];
    int n_notes;     ///< Recordings loaded, over every layer.
} gf_riff_noise_bank;

/// Reads the noise samples out of the SoundFont 2 file at [path]. Returns
/// NULL when the file cannot be read, is not a SoundFont, or holds none of
/// the noises above.
gf_riff_noise_bank* gf_riff_noise_bank_load(const char* path);

/// Frees a bank. Only once no guitar can read it any more.
void gf_riff_noise_bank_free(gf_riff_noise_bank* bank);

#ifdef __cplusplus
}
#endif

#endif // GF_RIFF_SAMPLES_H
