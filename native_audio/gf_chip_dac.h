// gf_chip_dac.h — The YM2612's sampled drums, for the Chip module.
//
// The YM2612 has a sixth way to make sound besides FM: its DAC. Setting it
// on turns channel 6 into an 8-bit sample player, which the sound drivers of
// 16-bit consoles fed one byte at a time from the CPU. That is where their
// punchy kicks and snares came from, while the FM played the tune.
//
// This file holds the two halves of that:
//
//   - **The kits.** Three kits (Rock, Electro, Heavy) of ten drums each,
//     made by Chip itself the first time a Chip is created: drum-machine
//     synthesis (falling sines, filtered noise, clusters of square waves
//     for the metal), stored as signed 8-bit samples at 26 kHz. Nothing is
//     taken from a game or a sample library.
//   - **The player.** Up to three samples mixed in software and written to
//     the DAC at its own rate (8 to 26 kHz), held between two DAC ticks.
//     Read at a lower rate, a sample skips its in-between points: the
//     grainier, darker sound of the early drivers. With one sample at a
//     time, as those drivers had, a new hit cuts the one before.
//
// Which General MIDI keys are sampled: kicks, snares, side stick, clap,
// toms (one sample, played faster for the higher toms), hi-hats, crashes,
// splash, china and rides. The other keys (hand drums, bells, whistles)
// stay on the FM kit.
//
// Real-time safety: gf_chip_dac_build allocates nothing (the kits live in a
// static pool) and runs once, outside the audio thread, from
// gf_chip_create. Everything else runs on the audio thread and neither
// allocates nor locks.

#ifndef GF_CHIP_DAC_H
#define GF_CHIP_DAC_H

#ifdef __cplusplus
extern "C" {
#endif

/// The kits, in the panel's order.
#define GF_CHIP_DAC_KITS 3

/// The rate the kits are made at, Hz: the fastest the panel offers.
#define GF_CHIP_DAC_SOURCE_HZ 26000

/// Samples the player mixes at most.
#define GF_CHIP_DAC_VOICES 3

/// The sounds of a kit.
typedef enum {
    GF_CHIP_DAC_KICK = 0,
    GF_CHIP_DAC_SNARE,
    GF_CHIP_DAC_SNARE2,     ///< The electric snare: brighter, shorter.
    GF_CHIP_DAC_SIDE,       ///< Side stick.
    GF_CHIP_DAC_CLAP,
    GF_CHIP_DAC_TOM,        ///< One tom; the keys play it at their pitch.
    GF_CHIP_DAC_HAT_CLOSED,
    GF_CHIP_DAC_HAT_OPEN,
    GF_CHIP_DAC_CRASH,
    GF_CHIP_DAC_RIDE,
    GF_CHIP_DAC_SOUND_COUNT
} gf_chip_dac_sound;

/// One sample of a kit: signed 8-bit points at GF_CHIP_DAC_SOURCE_HZ.
typedef struct {
    const signed char* data;
    int len;
} gf_chip_dac_sample;

/// How a General MIDI key plays on the DAC.
typedef struct {
    int   sound;    ///< gf_chip_dac_sound.
    float speed;    ///< Playback speed: 1 = as made, 2 = an octave up.
    float gain;     ///< 0-1, before velocity.
    int   choke;    ///< Samples of the same non-zero group cut each other
                    ///< (a closed hat stops an open one).
} gf_chip_dac_hit;

/// Makes the kits, once. Later calls return at once. Call it outside the
/// audio thread, before any player reads a sample.
void gf_chip_dac_build(void);

/// Sample [sound] of [kit] (clamped). Empty before gf_chip_dac_build.
gf_chip_dac_sample gf_chip_dac_sample_of(int kit, int sound);

/// How [key] plays on the DAC; 0 when the key stays on the FM kit.
int gf_chip_dac_key(int key, gf_chip_dac_hit* out);

/// One sample playing.
typedef struct {
    const signed char* data;
    int    len;
    double pos;     ///< Position in source points.
    float  speed;
    float  gain;
    int    choke;
    unsigned age;   ///< For replacing the oldest when all are busy.
} gf_chip_dac_voice;

/// The software mixer the sound driver ran, feeding the DAC.
typedef struct {
    gf_chip_dac_voice v[GF_CHIP_DAC_VOICES];
    int    voices;  ///< 1 (a new hit cuts the last) or GF_CHIP_DAC_VOICES.
    double rate;    ///< DAC ticks per second.
    double clock;   ///< Fraction of a DAC tick elapsed.
    int    value;   ///< The byte the DAC holds, -128..127.
    unsigned age;
} gf_chip_dac_player;

/// Silences [p] and sets it to one voice at 13 kHz.
void gf_chip_dac_player_reset(gf_chip_dac_player* p);

/// Sets how many samples mix (1 or more, at most GF_CHIP_DAC_VOICES) and the
/// DAC's rate in Hz (4-26 kHz). Samples playing go on.
void gf_chip_dac_player_set(gf_chip_dac_player* p, int voices, double rate);

/// Starts sample [s] at [speed] and [gain] (velocity included). A hit with
/// a choke group stops the samples of its group.
void gf_chip_dac_play(gf_chip_dac_player* p, gf_chip_dac_sample s, float speed, float gain, int choke);

/// The DAC's byte for the next chip sample, [chip_rate] being the chip's
/// own rate: a new mix on each DAC tick, held in between.
int gf_chip_dac_next(gf_chip_dac_player* p, double chip_rate);

/// 1 while a sample plays or the DAC holds a value other than silence.
int gf_chip_dac_busy(const gf_chip_dac_player* p);

/// Samples playing. For tests.
int gf_chip_dac_debug_playing(const gf_chip_dac_player* p);

#ifdef __cplusplus
}
#endif

#endif // GF_CHIP_DAC_H
