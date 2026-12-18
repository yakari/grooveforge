// gf_chip_fm.h — The FM chips of the Chip module, through ymfm.
//
// Two Yamaha FM chips, emulated by ymfm (Aaron Giles, BSD-3, vendored in
// third_party/ymfm):
//
//   - **YM2612** (OPN2): six channels of four operators, eight algorithms.
//     Its 9-bit DAC has a discontinuity around zero (the "ladder effect")
//     that colours quiet notes; the YM3438, its CMOS successor, plays the
//     same registers without it. The "grain" switch picks one or the other.
//   - **YM3812** (OPL2): nine channels of two operators, four waveforms per
//     operator.
//
// FM in one paragraph. An operator is a sine oscillator with its own
// envelope. Wired into another, it does not add to the sound: it bends the
// other's phase, and that bend makes new harmonics. The operators heard are
// the carriers; the ones bending them are the modulators. The louder a
// modulator, the brighter the carrier. An algorithm is one way of wiring the
// operators. Feedback wires operator 1 into itself: from a sine to a saw to
// noise.
//
// What this file adds to ymfm:
//
//   - The patch in friendly units (ratio, level 0-1, times 0-1) turned into
//     the chips' registers, with velocity on the carriers and the Brillance
//     macro on the modulators.
//   - Pitch to F-number and block, the chips' own way of storing pitch: the
//     quantisation is the chip's, a fraction of a cent at worst.
//   - A resampler from the chip's own rate (53 267 Hz for the YM2612, 49 716
//     Hz for the YM3812) to the device's: a 32-tap Kaiser-windowed sinc, with
//     its cut-off below both Nyquist frequencies.
//   - Idle detection. ymfm computes every channel on every sample, sounding
//     or not (a silent YM2612 costs nearly as much as a playing one), so a
//     chip whose operators have all decayed stops being clocked until the
//     next note.
//
// Real-time safety: the three chips (YM2612, YM3438, YM3812) are all built
// by gf_chip_fm_create; nothing after it allocates, locks or logs.

#ifndef GF_CHIP_FM_H
#define GF_CHIP_FM_H

#include "gf_chip_dac.h"

#ifdef __cplusplus
extern "C" {
#endif

/// Operators per channel, at most (the YM3812 uses the first two).
#define GF_CHIP_FM_OPS 4

/// Channels of the largest chip (the YM3812).
#define GF_CHIP_FM_MAX_CHANNELS 9

/// The chips this file runs.
typedef enum {
    GF_CHIP_FM_YM2612 = 0,  ///< OPN2 with its DAC's ladder effect.
    GF_CHIP_FM_YM3438,      ///< OPN2, CMOS: the same, clean.
    GF_CHIP_FM_YM3812,      ///< OPL2.
    GF_CHIP_FM_KIND_COUNT
} gf_chip_fm_kind;

/// One operator, in the panel's units.
typedef struct {
    int   ratio;    ///< 0 = × 0.5, 1-15 = × ratio of the note's frequency.
    float level;    ///< 0-1: silent to full. On a modulator: how bright.
    float attack;   ///< 0-1: instant to about two seconds.
    float decay;    ///< 0-1: instant to about three seconds, down to sustain.
    float sustain;  ///< 0-1: the level held while the key is down.
    float release;  ///< 0-1: instant to a long ring after the key is let go.
    int   wave;     ///< YM3812 only, 0-3: sine, half sine, absolute sine,
                    ///< quarter sine. The YM2612 plays sines.
    int   detune;   ///< YM2612 only, -3..3: a hair off the note, for the
                    ///< wide, chorusing sound of two operators pulled apart.
    float extinction; ///< 0 = the sustain holds while the key is down; more
                    ///< = it keeps fading (a piano, a plucked bass). The
                    ///< YM2612 sets how fast; the YM3812 only has on or
                    ///< off, fading at the release rate.
    int   key_scale; ///< 0-3: how much higher notes run their envelope
                    ///< faster (and, on the YM3812, play softer).
    int   tremolo;  ///< 1 = the chip's LFO rocks this operator's level.
} gf_chip_fm_op;

/// One channel's sound.
typedef struct {
    int   alg;      ///< YM2612: 0-7. YM3812: 0 = FM (1 modulates 2),
                    ///< 1 = additive (1 and 2 both heard).
    float bright;   ///< 0-1, 0.5 neutral: scales every modulator's level.
    float bite;     ///< 0-1: operator 1's feedback.
    int   lfo_rate; ///< YM2612 only, 0-7: the LFO's speed, 3.98 to 72.2 Hz.
                    ///< The YM3812's is fixed (6.1 Hz vibrato, 3.7 Hz
                    ///< tremolo).
    float tremolo;  ///< 0-1: the LFO's depth on the operators that take
                    ///< it. YM3812: below 0.5 light (1 dB), above deep
                    ///< (4.8 dB).
    float vibrato;  ///< 0-1: the LFO's pitch depth, on every operator. On
                    ///< the YM3812, any vibrato turns it on, above 0.5 deep.
    gf_chip_fm_op op[GF_CHIP_FM_OPS]; ///< Operators 1 to 4.
} gf_chip_fm_patch;

typedef struct gf_chip_fm gf_chip_fm;

/// Builds the three chips and the resampler for [out_rate] Hz. NULL when
/// memory runs out.
gf_chip_fm* gf_chip_fm_create(float out_rate);

/// Frees [f]. NULL is ignored.
void gf_chip_fm_destroy(gf_chip_fm* f);

/// Follows a new device rate. Notes keep playing.
void gf_chip_fm_set_rate(gf_chip_fm* f, float out_rate);

/// Makes [kind] the chip that plays, from silence. A no-op when it already
/// is.
void gf_chip_fm_select(gf_chip_fm* f, int kind);

/// The chip that plays.
int gf_chip_fm_kind_of(const gf_chip_fm* f);

/// Channels of [kind]: 6 or 9.
int gf_chip_fm_channels(int kind);

/// 1 when operator [op] (0-3) is heard in algorithm [alg] of [kind].
int gf_chip_fm_is_carrier(int kind, int alg, int op);

/// Silences every channel at once and clears the resampler.
void gf_chip_fm_reset(gf_chip_fm* f);

/// Writes [p] into channel [ch], at velocity [velf] (0-1: softer notes turn
/// their carriers down).
void gf_chip_fm_set_patch(gf_chip_fm* f, int ch, const gf_chip_fm_patch* p, float velf);

/// Sets channel [ch]'s pitch. Returns the frequency the chip really plays,
/// after its F-number and block, or 0 for a pitch out of its range.
double gf_chip_fm_set_hz(gf_chip_fm* f, int ch, double hz);

/// Key on (1) or off (0) for channel [ch]. A key on restarts the envelopes.
void gf_chip_fm_key(gf_chip_fm* f, int ch, int on);

/// 1 when every operator of channel [ch] has decayed to silence.
int gf_chip_fm_channel_silent(gf_chip_fm* f, int ch);

/// 1 when the operators heard in algorithm [alg] (its carriers) of channel
/// [ch] have decayed: the channel is silent, whatever its modulators still
/// do. A drum's modulator outlasts its carrier, and must not hold the
/// channel.
int gf_chip_fm_carriers_silent(gf_chip_fm* f, int ch, int alg);

/// Ends the tail of released channel [ch] (algorithm [alg]) on the YM2612
/// with its DAC grain, once its carriers have faded to where the grain's
/// ladder step drowns them: past that point the chip only buzzes, a nasal
/// drone that held on up to 1.5 s. Does nothing on the other chips, on a
/// key still down, or before that point.
void gf_chip_fm_end_tail(gf_chip_fm* f, int ch, int alg);

/// Adds [n] samples of the chip's mono output to [out].
void gf_chip_fm_render(gf_chip_fm* f, float* out, int n);

/// 1 while the chip is being clocked. For tests.
int gf_chip_fm_debug_running(const gf_chip_fm* f);

/// Hands the YM2612's channel 6 to the sampled drums of [p] (NULL gives it
/// back to FM). The player is clocked at the chip's rate from then on; it
/// stays the caller's. Ignored on the YM3812, which has no DAC.
void gf_chip_fm_set_dac(gf_chip_fm* f, gf_chip_dac_player* p);

/// Starts clocking the chip, for a sample just handed to the DAC player.
void gf_chip_fm_wake(gf_chip_fm* f);

#ifdef __cplusplus
}
#endif

#endif // GF_CHIP_FM_H
