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
//     key, which that soundfont layers over its notes.
//
// gf_riff_noise_bank_load reads only those samples out of the file. The bank
// is then handed to every guitar (gf_riff_set_noise_bank) and read, never
// written, by the audio thread.
//
// Real-time safety: loading allocates and reads the file; never call it on
// the audio thread. A loaded bank is immutable.

#ifndef GF_RIFF_SAMPLES_H
#define GF_RIFF_SAMPLES_H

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

/// The noises Riff can play from a soundfont.
typedef struct gf_riff_noise_bank {
    gf_riff_sample slides[GF_RIFF_BANK_MAX];   ///< Hand sliding along the neck.
    int n_slides;
    gf_riff_sample lifts[GF_RIFF_BANK_MAX];    ///< Fingers leaving the strings.
    int n_lifts;
    gf_riff_sample picks[GF_RIFF_BANK_MAX];    ///< Pick attacks, by key.
    int pick_key[GF_RIFF_BANK_MAX];            ///< MIDI key of each pick attack.
    int n_picks;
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
