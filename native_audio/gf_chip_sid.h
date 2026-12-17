// gf_chip_sid.h — The 6581, the singing chip of 8-bit home computers.
//
// An in-house model, written from the chip's published behaviour (the 6581
// and 8580 data sheets, and the measurements collected around the reSID
// emulator, whose GPL code is not used here). One voice of the chip:
//
//   - **The oscillator**: a 24-bit phase accumulator read four ways,
//     triangle, saw, pulse (with a 12-bit pulse width) and noise (a 23-bit
//     shift register clocked sixteen times per period). Several waves at
//     once are ANDed bit by bit, as the chip's output lines do: a thinner,
//     metallic sound, quieter on the 6581 than on the 8580.
//   - **Sync and ring modulation**: a second oscillator, hidden, recalls the
//     neighbouring voice the real chip borrows. Sync restarts the heard
//     wave on each period of the second one; ring modulation flips the
//     triangle with the second one's top bit, a bell-like sound. With sync,
//     the second oscillator plays the note and the heard one runs [ratio]
//     higher; otherwise the heard one plays the note and the second runs
//     [ratio] higher. The second oscillator takes no voice.
//   - **The envelope**: the chip's ADSR, an 8-bit counter stepped at one of
//     sixteen rates of the chip's clock, its decay and release slowed down
//     the lower they get (the chip's piecewise exponential).
//   - **The filter**: one state-variable filter per voice, low, band and
//     high pass, which add up when combined (low and high together make a
//     notch). The real chip has one filter for its three voices; one per
//     note keeps chords in tune with each other. The cutoff can follow the
//     envelope. On the 6581 the filter saturates as the resonance rises.
//
// Aliasing. The saw and pulse jumps, and every jump that sync and ring
// modulation make, are band-limited with the same two-sample polynomial
// BLEP as the other chips (one sample late). Combined waves are ANDed on
// the raw values, as the chip does; their small inner steps are not
// smoothed. The noise, alone, is box-filtered over each sample.
//
// Real-time safety: nothing here allocates, locks or logs.

#ifndef GF_CHIP_SID_H
#define GF_CHIP_SID_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

/// The waves, as bits of gf_chip_sid_patch.waves.
#define GF_CHIP_SID_TRI   1
#define GF_CHIP_SID_SAW   2
#define GF_CHIP_SID_PULSE 4
#define GF_CHIP_SID_NOISE 8

/// The filter types, as bits of gf_chip_sid_patch.filter.
#define GF_CHIP_SID_LP 1
#define GF_CHIP_SID_BP 2
#define GF_CHIP_SID_HP 4

/// What the player sets, in the panel's units.
typedef struct {
    int   waves;      ///< GF_CHIP_SID_* bits; 0 = silent, as on the chip.
    float pw;         ///< Pulse width, the share of the cycle spent high,
                      ///< 0.03-0.97.
    float pwm_depth;  ///< 0-1: how far the pulse width swings, up to ±0.4.
    float pwm_rate;   ///< 0-1: 0.1 to 8 Hz.
    int   sync;       ///< 1 = the heard wave restarts on each period of the
                      ///< second oscillator.
    int   ring;       ///< 1 = the triangle is flipped by the second one.
    int   semis;      ///< 0-24: the second oscillator's distance, semitones.
    int   attack;     ///< 0-15: the chip's steps, 2 ms to 8 s.
    int   decay;      ///< 0-15: 6 ms to 24 s.
    int   sustain;    ///< 0-15: the level held, in sixteenths.
    int   release;    ///< 0-15: 6 ms to 24 s.
    int   filter;     ///< GF_CHIP_SID_LP | BP | HP bits; 0 = no filter.
    float cutoff;     ///< 0-1: 30 Hz to 12 kHz, on a log scale.
    float resonance;  ///< 0-1.
    float filter_env; ///< -1..1: how far the envelope opens (>0) or
                      ///< closes (<0) the cutoff, up to five octaves.
    int   model8580;  ///< 0 = 6581 (saturating filter, weak combined
                      ///< waves), 1 = 8580 (clean).
} gf_chip_sid_patch;

/// One voice's running state.
typedef struct {
    double pc, pm;    ///< Phases of the heard and of the second oscillator,
                      ///< in cycles (0-1).
    int    hi;        ///< The pulse is high (the phase is under the width).
    float  pending;   ///< The sample held back for the BLEP.
    uint32_t lfsr;    ///< The noise register, 23 bits.
    double npos;      ///< Fraction of the current noise shift elapsed.
    float  nout;      ///< The noise's current value, -1..1.
    int    gate;      ///< 1 while the key is down.
    int    state;     ///< Envelope stage: attack, decay-sustain, release.
    int    env;       ///< The envelope counter, 0-255.
    double rate_acc;  ///< Chip clock cycles toward the next envelope step.
    int    exp_cnt;   ///< The decay and release's slowing counter.
    float  ic1, ic2;  ///< The filter's state.
    float  a1, a2, a3, k; ///< The filter's coefficients.
    int    coef_left; ///< Samples until the coefficients are recomputed.
} gf_chip_sid_voice;

/// Clears [v]: silent, phases at zero, the noise register at its reset
/// value.
void gf_chip_sid_voice_reset(gf_chip_sid_voice* v);

/// Key down (1) or up (0). Key down restarts the attack from the level the
/// envelope is at, as a tracker retriggering the voice does; a key down on
/// a voice already down also restarts it.
void gf_chip_sid_gate(gf_chip_sid_voice* v, int on);

/// 1 once a released voice's envelope has reached zero.
int gf_chip_sid_silent(const gf_chip_sid_voice* v);

/// The envelope's level, 0-1. For tests and the panel.
float gf_chip_sid_level(const gf_chip_sid_voice* v);

/// Adds [n] samples of [v] playing [hz] to [out], scaled by [gain]. [pw] is
/// this frame's pulse width (the patch's, swung by the PWM). [sr] is the
/// sample rate.
void gf_chip_sid_render(gf_chip_sid_voice* v, const gf_chip_sid_patch* p, double hz, float pw,
                        float sr, float gain, float* out, int n);

/// The pulse width at [t] seconds into a note: the patch's, swung by the
/// PWM.
float gf_chip_sid_pw_at(const gf_chip_sid_patch* p, double t);

/// Puts [hz] through the chip's 16-bit frequency register, as a PAL machine
/// clocks it: a few cents off at worst, on the lowest notes.
double gf_chip_sid_quantize(double hz);

#ifdef __cplusplus
}
#endif

#endif // GF_CHIP_SID_H
