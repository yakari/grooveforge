// gf_chip.c — Chip: see gf_chip.h for what it plays and why.
//
// Layout of the code:
//   1. Chip data: waveform tables, DAC curves, period registers, noise.
//   2. The band-limited stepped oscillator and the box-filtered noise.
//   3. Voices: note on/off, one-note-at-a-time and polyphony.
//   4. The frame tick: envelope, arpeggio, vibrato, glide, sweep, kit.
//   5. Rendering, output filters, the public API.
//   6. The FM chips: their voices are channels of a ymfm chip (gf_chip_fm),
//      their drums FM patches. Sections 3-5 call into it where they differ.
//   7. The 6581: each voice runs a gf_chip_sid_voice at audio rate; the frame
//      moves its pitch and pulse width.

#include "gf_chip.h"

#include <math.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif

/// Peak level of one voice at full volume: eight voices at full level still
/// stay near full scale before the soft ceiling.
#define VOICE_GAIN 0.3f

/// Voices of the PSG chips with polyphony on (the FM chips use their own
/// channel count).
#define PSG_VOICES 8

/// Output level of a PSG chip with polyphony on: -6 dB of headroom. Four
/// pulses held together would otherwise reach the soft ceiling and eight
/// would be squashed by it. A fixed level rather than one following the
/// notes held: no pumping when a chord comes and goes. The FM chips and the
/// kit already stay under the ceiling and keep their level.
#define POLY_HEADROOM 0.5f

/// How many notes the one-voice mode remembers, to fall back on when the
/// last one is released.
#define HELD_MAX 16

/// Envelope levels a released note loses per frame (16 levels in all), so a
/// released note fades in about five frames instead of clicking off.
#define RELEASE_PER_FRAME 3.0f

/// Fastest pitch sweep, semitones a second, at sweep = ±1.
#define SWEEP_MAX_ST 120.0

/// Vibrato: full depth in semitones, and rate.
#define VIB_DEPTH_ST 0.75
#define VIB_HZ 6.0

/// Longest glide, seconds, at glide = 1.
#define GLIDE_MAX_S 0.3

/// The AY-3-8910's one-shot envelope shapes last this long, and its repeated
/// ones cycle at these rates, when they do not follow the note.
#define AY_ONESHOT_S 0.4
#define AY_SAW_HZ 8.0
#define AY_TRI_HZ 4.0

// ─── 1. Chip data ───────────────────────────────────────────────────────────

/// The 2A03's four duty sequences, 8 steps each (1 = high).
static const unsigned char k_nes_duty[4][8] = {
    {0, 1, 0, 0, 0, 0, 0, 0},
    {0, 1, 1, 0, 0, 0, 0, 0},
    {0, 1, 1, 1, 1, 0, 0, 0},
    {1, 0, 0, 1, 1, 1, 1, 1},
};

/// The LR35902's duty sequences.
static const unsigned char k_gb_duty[4][8] = {
    {0, 0, 0, 0, 0, 0, 0, 1},
    {1, 0, 0, 0, 0, 0, 0, 1},
    {1, 0, 0, 0, 0, 1, 1, 1},
    {0, 1, 1, 1, 1, 1, 1, 0},
};

/// The 2A03's noise timer periods (NTSC), in CPU cycles: index 0 is the
/// highest noise, 15 the lowest.
static const int k_nes_noise_period[16] = {
    4, 8, 16, 32, 64, 96, 128, 160, 202, 254, 380, 508, 762, 1016, 2034, 4068
};

/// The AY-3-8910's volume DAC: logarithmic, about 3 dB a level at the top
/// (measured levels as published with the ayumi emulator, normalised).
static const float k_ay_dac[16] = {
    0.0f, 0.00999f, 0.01445f, 0.02105f, 0.03070f, 0.04555f, 0.06449f, 0.10736f,
    0.12658f, 0.20498f, 0.29221f, 0.37284f, 0.49253f, 0.63532f, 0.80558f, 1.0f
};

/// Clocks of the chips, Hz.
#define NES_CPU_HZ 1789773.0
#define GB_CLOCK_HZ 4194304.0
#define SN_CLOCK_HZ 3579545.0
#define AY_CLOCK_HZ 1000000.0

/// How a voice makes its sound, from the chip and the channel.
typedef enum {
    KIND_PULSE_NES,
    KIND_PULSE_GB,
    KIND_TRIANGLE,
    KIND_WAVE,
    KIND_SQUARE_SN,
    KIND_SQUARE_AY,
    KIND_NOISE,
    KIND_TONE_NOISE,
    KIND_KIT,
    KIND_FM,
    KIND_SID,
} voice_kind;

/// One General MIDI drum, built from a tone that falls in pitch and a noise.
/// Times in milliseconds; levels 0-1.
typedef struct {
    float hz0, hz1;      ///< The tone starts at hz0 and falls towards hz1.
    float sweep_ms;      ///< Time constant of that fall.
    float tone_ms;       ///< Time constant of the tone's fade.
    float tone_lvl;      ///< 0 = no tone.
    int   noise_note;    ///< The key the noise plays as on the noise channel.
    float noise_ms;      ///< Time constant of the noise's fade.
    float noise_lvl;     ///< 0 = no noise.
    int   choke;         ///< Drums with the same non-zero group cut each other
                         ///< (an open hat closed by the closed hat).
    int   metal;         ///< 1 = the noise register's short loop (2A03,
                         ///< LR35902) or periodic mode (SN76489): a pitched,
                         ///< metallic ring for cymbals and bells. Heard as
                         ///< a bare beep on the ride, its bell and the
                         ///< tambourine: those keep the white noise.
    int   pulse;         ///< 1 = the tone on a narrow pulse instead of the
                         ///< chip's bass wave: brighter, for bells and whistles.
    float trill;         ///< Semitones the tone jumps up every other frame
                         ///< (a whistle's warble); 0 = steady.
    int   gate;          ///< 1 = the noise on every other frame only: the
                         ///< flutter of a clap.
    float rasp_hz;       ///< Teeth per second: the noise cut on and off at
                         ///< this rate, between frames (the scrape of a
                         ///< guiro, too quick for every other frame); 0 = off.
} drum;

/// How much longer an FM drum's modulator releases than its carrier, in
/// gf_chip_fm_op's 0-1 units (see fm_drum_patch).
#define MOD_RELEASE_LAG 0.4f

/// One drum of the FM kit: a modulator into a carrier, the carrier's pitch
/// falling from hz0 to hz1. Feedback on the modulator turns it to noise, for
/// snares and cymbals; high ratios give the metal of the hats. Levels and
/// times are gf_chip_fm_op's 0-1 units.
typedef struct {
    float hz0, hz1;     ///< The carrier starts at hz0 and falls towards hz1.
    float sweep_ms;     ///< Time constant of that fall.
    float len_ms;       ///< The key is held this long, then released.
    int   mod_ratio;
    float mod_level, mod_decay;
    int   car_ratio;
    float car_decay;
    float bite;         ///< Feedback on the modulator.
    float release;
    float level;        ///< The carrier's level, 0-1; 0 (left out) = full.
                        ///< A ride under the kick, as a drummer plays it.
    float rasp_hz;      ///< Teeth per second, as in [drum]: the carrier
                        ///< muted and unmuted between frames; 0 = off.
    int   opn_as_is;    ///< 1 = played on the YM2612 as tuned on the YM3812,
                        ///< without FM_KIT_OPN_DECAY / FM_KIT_OPN_MOD:
                        ///< preferred by ear for these (snares, toms, congas,
                        ///< agogos, guiro, muted cuica).
} fm_drum;

/// The mini band-limited oscillator: a phase counted in table steps, and the
/// sample held back one step so a jump can be smoothed on both its sides.
typedef struct {
    double phase;
    float pending;
} osc;

/// A noise shift register, clocked at its own rate, box-filtered.
typedef struct {
    uint32_t reg;
    double pos;    ///< Fraction of the current shift period elapsed.
    float out;     ///< Current output, ±1.
} noise;

/// One playing note.
typedef struct {
    int active;       ///< 1 while it makes sound, fade-out included.
    int fading;       ///< 1 = finished, ramping its gain to zero.
    int releasing;    ///< 1 = key released, envelope running down.
    int note;         ///< The key that plays it (the base of an arpeggio).
    float velf;       ///< Velocity, 0-1.
    unsigned age;     ///< For stealing the oldest voice.

    int env_pos;      ///< Next step of the volume envelope.
    float level;      ///< Envelope level reached, 0-15.
    int arp_pos;      ///< Next arpeggio step.
    unsigned frames;  ///< Frames since the note started (vibrato's clock).
    double glide_off; ///< Semitones still to glide, falling to 0.
    double glide_step;///< Semitones the glide covers per frame.
    double sweep_off; ///< Semitones swept so far.
    int silenced;     ///< Swept out of the chip's range: silent until retriggered.
    double ay_t;      ///< Seconds since the note started (AY envelope's clock).

    const float* table; ///< The stepped wave it plays, bipolar.
    int table_len;
    double inc;       ///< Table steps per sample.
    double hz;        ///< Frequency after the period register (tests).
    double noise_sps; ///< Noise shifts per sample.
    float g_tone, g_tone_target;   ///< Smoothed gains.
    float g_noise, g_noise_target;

    const drum* drum; ///< Kit only.
    const fm_drum* fdrum; ///< Kit on an FM chip: the FM drum it plays.
    double kit_ms;    ///< Kit: milliseconds since the hit.
    double rasp_left; ///< Kit, rasping drum: samples until the noise (or
                      ///< the FM carrier) next turns on or off.
    int rasp_open;    ///< Kit, rasping drum: 1 while the tooth sounds.
    float rasp_gain;  ///< Kit, rasping drum: the frame's noise gain, given
                      ///< back when the next tooth opens.

    osc o;
    noise n;
    gf_chip_sid_voice sv; ///< 6581 Voice channel: the chip's voice.
    float sid_pw;     ///< 6581: this frame's pulse width, PWM included.
} voice;

struct gf_chip {
    float sr;
    gf_chip_params p;
    voice_kind kind;
    gf_chip_fm* fm;       ///< The FM chips; voice i plays on its channel i.
    gf_chip_dac_player dac; ///< The YM2612's sampled drums (see dac_active).

    voice v[GF_CHIP_VOICES];
    unsigned age;
    int held[HELD_MAX];   ///< Keys held, oldest first (one-voice mode).
    int held_n;
    double last_pitch;    ///< Last note started, for the glide.
    int has_last;

    float bend;           ///< -1..1.
    float tuning[128];    ///< Cents per key.
    int tuned;            ///< 1 when any tuning offset is set.

    double frame_left;    ///< Samples until the next frame.
    double frame_len;     ///< Samples per frame.
    float smooth_k;       ///< Gain smoothing coefficient.

    // Tables, bipolar (-1..1), rebuilt by set_params.
    float pulse_nes[4][8], pulse_gb[4][8], triangle[32], wave[32];
    float square[2], ay_follow[32];
    float smooth_tri[64]; ///< 6581 kit: the chip's fine triangle, not stepped.
    float vol_curve[GF_CHIP_MODEL_COUNT][16];

    // Output filters: two high-passes, a low-pass, a DC blocker.
    float hp1_a, hp2_a, lp_b, dc_a;
    float hp1_x, hp1_y, hp2_x, hp2_y, lp_y, dc_x, dc_y;
    int use_hp1, use_hp2, use_lp;

    // The FM kit's tone filter: a two-pole low-pass (see KIT_LP_HZ).
    float klp_b0, klp_b1, klp_b2, klp_a1, klp_a2;
    float klp_x1, klp_x2, klp_y1, klp_y2;

    // Polyphony headroom: the level and where it glides to.
    float poly_gain, poly_target, poly_k;
};

/// Frequency of a MIDI pitch (fractional), Hz.
static double pitch_hz(double semis) { return 440.0 * pow(2.0, (semis - 69.0) / 12.0); }

static int clampi(int x, int lo, int hi) { return x < lo ? lo : (x > hi ? hi : x); }

/// 1 for the FM chips.
static int is_fm_model(int model) { return model == GF_CHIP_YM2612 || model == GF_CHIP_YM3812; }

/// 1 when ymfm makes the sound: an FM chip, on its FM channel or its kit.
static int fm_backed(const gf_chip* c) { return is_fm_model(c->p.model); }

/// 1 when the YM2612's kit plays its drums as samples on the DAC.
static int dac_active(const gf_chip* c) {
    return c->p.model == GF_CHIP_YM2612 && c->p.channel == GF_CHIP_CH_KIT && c->p.dac;
}

/// DAC playback rates, Hz, for gf_chip_params.dac_rate.
static const double k_dac_rates[4] = {8000.0, 13000.0, 17000.0, 26000.0};

/// The DAC's level against the FM drums: a full-scale sample at one FM
/// channel's peak would stand well above them.
#define DAC_LEVEL 0.8f

/// The FM kit's algorithm: a modulator into a carrier (the YM2612's
/// algorithm 4 uses operators 1 and 2 that way; the YM3812's FM link).
static int fm_kit_alg(const gf_chip* c) { return c->p.model == GF_CHIP_YM3812 ? 0 : 4; }

/// The ymfm chip [p] plays: the YM2612 with or without its DAC's grain (the
/// clean one is its CMOS successor, the YM3438), or the YM3812.
static int fm_kind(const gf_chip_params* p) {
    if (p->model == GF_CHIP_YM3812) return GF_CHIP_FM_YM3812;
    return p->fm_grain ? GF_CHIP_FM_YM2612 : GF_CHIP_FM_YM3438;
}

/// Fills the volume curve of each chip: the level a 4-bit volume makes.
static void build_vol_curves(gf_chip* c) {
    for (int n = 0; n < 16; ++n) {
        // 2A03: its pulse mixer is not linear; 95.88/(8128/n + 100), scaled
        // so level 15 is 1 (nesdev wiki, "APU Mixer").
        const double nes = n ? 95.88 / (8128.0 / n + 100.0) : 0.0;
        const double nes15 = 95.88 / (8128.0 / 15.0 + 100.0);
        c->vol_curve[GF_CHIP_2A03][n] = (float)(nes / nes15);
        // LR35902: a linear 4-bit DAC.
        c->vol_curve[GF_CHIP_LR35902][n] = n / 15.0f;
        // SN76489: 2 dB of attenuation per step, the last step silent.
        c->vol_curve[GF_CHIP_SN76489][n] = n ? (float)pow(10.0, -(15 - n) * 2.0 / 20.0) : 0.0f;
        // AY-3-8910: its own logarithmic DAC.
        c->vol_curve[GF_CHIP_AY8910][n] = k_ay_dac[n];
        // The FM chips set their levels in their own registers; this curve
        // only keeps the table whole.
        c->vol_curve[GF_CHIP_YM2612][n] = n / 15.0f;
        c->vol_curve[GF_CHIP_YM3812][n] = n / 15.0f;
        // 6581: its master volume is linear; its kit steps through it.
        c->vol_curve[GF_CHIP_SID6581][n] = n / 15.0f;
    }
}

/// Rebuilds the stepped tables that depend on the parameters.
static void build_tables(gf_chip* c) {
    for (int d = 0; d < 4; ++d) {
        for (int i = 0; i < 8; ++i) {
            c->pulse_nes[d][i] = k_nes_duty[d][i] ? 1.0f : -1.0f;
            c->pulse_gb[d][i] = k_gb_duty[d][i] ? 1.0f : -1.0f;
        }
    }
    // The 2A03 triangle: 15 down to 0, then 0 up to 15, 32 steps.
    for (int i = 0; i < 32; ++i) {
        const int v = i < 16 ? 15 - i : i - 16;
        c->triangle[i] = v / 7.5f - 1.0f;
    }
    for (int i = 0; i < GF_CHIP_WAVE_LEN; ++i) c->wave[i] = clampi(c->p.wave[i], 0, 15) / 7.5f - 1.0f;
    c->square[0] = 1.0f;
    c->square[1] = -1.0f;
    for (int i = 0; i < 64; ++i) {
        const int v = i < 32 ? 31 - i : i - 32;
        c->smooth_tri[i] = v / 15.5f - 1.0f;
    }

    // The AY envelope at the note's pitch: one cycle of the shape per period
    // of the note, through the AY's DAC. With the square tone on (the Square
    // channel), the tone gates the second half, as the chip's mixer does.
    const int gate = c->p.channel == GF_CHIP_CH_SQUARE;
    for (int i = 0; i < 32; ++i) {
        int v = c->p.ay_shape == GF_CHIP_AY_TRIANGLE ? (i < 16 ? 15 - i : i - 16) : 15 - (i >> 1);
        if (gate && i >= 16) v = 0;
        c->ay_follow[i] = 2.0f * k_ay_dac[v] - 1.0f;
    }
}

/// Puts [hz] through the chip's period register when authentic pitch is on:
/// the chip can only divide its clock by whole numbers, so most notes land a
/// little off, more so up high. Outside the register's range the pitch is
/// played as asked.
static double quantize(const gf_chip* c, voice_kind kind, double hz) {
    if (!c->p.authentic_pitch || c->tuned || hz <= 0) return hz;
    double reg, out;
    switch (kind) {
    case KIND_PULSE_NES:   // f = cpu / (16 (P+1)), P 11 bits
        reg = floor(NES_CPU_HZ / (16.0 * hz) - 0.5);
        if (reg < 8 || reg > 2047) return hz;
        return NES_CPU_HZ / (16.0 * (reg + 1));
    case KIND_TRIANGLE:    // f = cpu / (32 (P+1))
        reg = floor(NES_CPU_HZ / (32.0 * hz) - 0.5);
        if (reg < 2 || reg > 2047) return hz;
        return NES_CPU_HZ / (32.0 * (reg + 1));
    case KIND_PULSE_GB:    // f = 131072 / (2048 - x)
        reg = floor(2048.0 - 131072.0 / hz + 0.5);
        if (reg < 0 || reg > 2047) return hz;
        return 131072.0 / (2048.0 - reg);
    case KIND_WAVE:        // f = 65536 / (2048 - x)
        reg = floor(2048.0 - 65536.0 / hz + 0.5);
        if (reg < 0 || reg > 2047) return hz;
        return 65536.0 / (2048.0 - reg);
    case KIND_SQUARE_SN:   // f = clock / (32 N), N 10 bits
        reg = floor(SN_CLOCK_HZ / (32.0 * hz) + 0.5);
        if (reg < 1 || reg > 1023) return hz;
        return SN_CLOCK_HZ / (32.0 * reg);
    case KIND_SQUARE_AY:
    case KIND_TONE_NOISE:  // f = clock / (16 TP), TP 12 bits
        reg = floor(AY_CLOCK_HZ / (16.0 * hz) + 0.5);
        if (reg < 1 || reg > 4095) return hz;
        out = AY_CLOCK_HZ / (16.0 * reg);
        return out;
    case KIND_SID:         // f = reg · clock / 2^24, 16 bits
        return gf_chip_sid_quantize(hz);
    default:
        return hz;
    }
}

/// Noise shifts per second for [key] on [model], before bends: the key picks
/// one of the chip's noise rates (C3 and up on table chips), and the
/// SN76489's noise follows the key's own pitch.
static double noise_rate(int model, double key) {
    const int k = (int)floor(key + 0.5);
    switch (model) {
    case GF_CHIP_2A03:
    case GF_CHIP_SID6581:  // its kit's noise spans the same range
        return NES_CPU_HZ / k_nes_noise_period[15 - clampi(k - 48, 0, 15)];
    case GF_CHIP_LR35902: {
        // 524288 / r / 2^(s+1): divisor r and shift s, spaced about half an
        // octave apart (j = 0 is the highest).
        const int j = 15 - clampi(k - 48, 0, 15);
        const int r = 2 + (j & 1), s = j >> 1;
        return GB_CLOCK_HZ / 8.0 / r / (double)(1 << (s + 1));
    }
    case GF_CHIP_SN76489:
        // Clocked from tone 3: 16 shifts per period of the note, so the
        // periodic noise (one bit circling 16 cells) sounds at the note.
        return 16.0 * pitch_hz(key);
    default:
        // AY: clock / (16 NP), NP 1-31.
        return AY_CLOCK_HZ / (16.0 * (31 - clampi(k - 48, 0, 30)));
    }
}

/// Shifts the noise register once and returns its output bit, each chip
/// with its own taps and length.
static int lfsr_step(uint32_t* r, int model, int mode) {
    uint32_t fb;
    switch (model) {
    case GF_CHIP_2A03:  // 15 bits; taps 0 and 1, or 0 and 6 (93-step "short")
        fb = (*r ^ (*r >> (mode ? 6 : 1))) & 1u;
        *r = (*r >> 1) | (fb << 14);
        return !(*r & 1u);
    case GF_CHIP_LR35902:  // 15 bits, taps 0 and 1; 7-bit mode copies into bit 6
        fb = (*r ^ (*r >> 1)) & 1u;
        *r = (*r >> 1) | (fb << 14);
        if (mode) *r = (*r & ~(1u << 6)) | (fb << 6);
        return !(*r & 1u);
    case GF_CHIP_SN76489:  // 16 bits; white: taps 0 and 3; periodic: bit 0 alone
        fb = mode ? (*r & 1u) : ((*r ^ (*r >> 3)) & 1u);
        *r = (*r >> 1) | (fb << 15);
        return (int)(*r & 1u);
    case GF_CHIP_SID6581:  // 23 bits, taps 22 and 17, shifting left
        fb = ((*r >> 22) ^ (*r >> 17)) & 1u;
        *r = ((*r << 1) | fb) & 0x7FFFFFu;
        return (int)((*r >> 22) & 1u);
    default:  // AY: 17 bits, taps 0 and 3
        fb = (*r ^ (*r >> 3)) & 1u;
        *r = (*r >> 1) | (fb << 16);
        return (int)(*r & 1u);
    }
}

/// The value a register starts from: never zero, which would stick.
static uint32_t lfsr_seed(int model) {
    if (model == GF_CHIP_SID6581) return 0x7FFFF8u;
    return model == GF_CHIP_SN76489 ? 0x8000u : 1u;
}

/// The General MIDI drum kit, keys 35 to 87 (General MIDI 2 adds 82-87),
/// each built from a tone and a noise, the way trackers draw drums.
/// Columns: tone from hz0 to hz1, its fall (ms), its fade (ms), its level;
/// the noise's key, fade (ms) and level; choke group, metal, pulse, trill,
/// gate, rasp (see [drum]).
#define GM_KIT_FIRST 35
#define GM_KIT_LAST 87
static const drum k_gm_kit[GM_KIT_LAST - GM_KIT_FIRST + 1] = {
    //                          hz0   hz1  fall  fade  lvl  nkey nfade  nlvl ch mt pu trill g rasp
    [35 - GM_KIT_FIRST] = {130, 40, 30, 140, 1.0f, 50, 8, 0.30f},           // Bass drum 2
    [36 - GM_KIT_FIRST] = {150, 45, 25, 120, 1.0f, 50, 8, 0.35f},           // Kick
    [37 - GM_KIT_FIRST] = {420, 380, 10, 12, 0.5f, 74, 10, 0.80f},          // Side stick
    [38 - GM_KIT_FIRST] = {200, 150, 30, 50, 0.6f, 62, 110, 1.00f},         // Snare
    [39 - GM_KIT_FIRST] = {0, 0, 1, 1, 0.0f, 60, 70, 1.00f, 0, 0, 0, 0, 1}, // Clap
    [40 - GM_KIT_FIRST] = {240, 180, 20, 40, 0.5f, 63, 80, 1.00f},          // Electric snare
    [41 - GM_KIT_FIRST] = {110, 66, 90, 200, 1.0f, 55, 12, 0.25f},          // Low floor tom
    [42 - GM_KIT_FIRST] = {0, 0, 1, 1, 0.0f, 76, 28, 0.70f, 1},             // Closed hat
    [43 - GM_KIT_FIRST] = {130, 78, 90, 190, 1.0f, 55, 12, 0.25f},          // High floor tom
    [44 - GM_KIT_FIRST] = {0, 0, 1, 1, 0.0f, 76, 18, 0.50f, 1},             // Pedal hat
    [45 - GM_KIT_FIRST] = {150, 90, 90, 180, 1.0f, 55, 12, 0.25f},          // Low tom
    [46 - GM_KIT_FIRST] = {0, 0, 1, 1, 0.0f, 76, 240, 0.55f, 1},            // Open hat
    [47 - GM_KIT_FIRST] = {175, 105, 90, 170, 1.0f, 55, 12, 0.25f},         // Low-mid tom
    [48 - GM_KIT_FIRST] = {200, 120, 90, 160, 1.0f, 55, 12, 0.25f},         // High-mid tom
    [49 - GM_KIT_FIRST] = {0, 0, 1, 1, 0.0f, 68, 700, 0.55f},               // Crash
    [50 - GM_KIT_FIRST] = {230, 138, 90, 150, 1.0f, 55, 12, 0.25f},         // High tom
    [51 - GM_KIT_FIRST] = {2600, 2600, 1, 60, 0.12f, 58, 380, 0.09f, 0, 0, 1},   // Ride
    [52 - GM_KIT_FIRST] = {0, 0, 1, 1, 0.0f, 61, 450, 0.50f, 0, 1},              // China
    [53 - GM_KIT_FIRST] = {900, 900, 1, 150, 0.30f, 60, 80, 0.12f, 0, 0, 1},      // Ride bell
    [54 - GM_KIT_FIRST] = {0, 0, 1, 1, 0.0f, 78, 60, 0.60f},                     // Tambourine
    [55 - GM_KIT_FIRST] = {0, 0, 1, 1, 0.0f, 74, 300, 0.55f},                    // Splash
    [56 - GM_KIT_FIRST] = {420, 420, 1, 30, 0.8f, 0, 1, 0.0f, 0, 0, 1},          // Cowbell
    [57 - GM_KIT_FIRST] = {0, 0, 1, 1, 0.0f, 66, 800, 0.55f},                    // Crash 2
    [58 - GM_KIT_FIRST] = {0, 0, 1, 1, 0.0f, 62, 450, 0.70f, 0, 1, 0, 0, 1},     // Vibraslap
    [59 - GM_KIT_FIRST] = {2300, 2300, 1, 50, 0.07f, 57, 350, 0.12f, 0, 0, 1},   // Ride 2
    [60 - GM_KIT_FIRST] = {500, 450, 12, 31, 1.0f, 60, 8, 0.25f},                // High bongo
    [61 - GM_KIT_FIRST] = {390, 350, 12, 23, 1.0f, 58, 8, 0.25f},                // Low bongo
    [62 - GM_KIT_FIRST] = {520, 380, 8, 19, 1.0f, 62, 10, 0.45f},                // Muted conga
    [63 - GM_KIT_FIRST] = {330, 300, 20, 60, 1.0f, 56, 8, 0.15f},                // Open conga
    [64 - GM_KIT_FIRST] = {230, 210, 20, 55, 1.0f, 54, 8, 0.15f},                // Low conga
    [65 - GM_KIT_FIRST] = {430, 400, 10, 70, 0.9f, 63, 50, 0.40f, 0, 1},         // High timbale
    [66 - GM_KIT_FIRST] = {330, 300, 10, 66, 0.9f, 62, 44, 0.40f, 0, 1},         // Low timbale
    [67 - GM_KIT_FIRST] = {900, 900, 1, 120, 0.8f, 0, 1, 0.0f, 0, 0, 1},         // High agogo
    [68 - GM_KIT_FIRST] = {680, 680, 1, 130, 0.8f, 0, 1, 0.0f, 0, 0, 1},         // Low agogo
    [69 - GM_KIT_FIRST] = {0, 0, 1, 1, 0.0f, 76, 45, 0.55f},                     // Cabasa
    [70 - GM_KIT_FIRST] = {0, 0, 1, 1, 0.0f, 79, 22, 0.50f},                     // Maracas
    [71 - GM_KIT_FIRST] = {2300, 2300, 1, 150, 0.8f, 0, 1, 0.0f, 0, 0, 1, 0.6f}, // Short whistle
    [72 - GM_KIT_FIRST] = {2300, 2300, 1, 600, 0.8f, 0, 1, 0.0f, 0, 0, 1, 0.6f}, // Long whistle
    [73 - GM_KIT_FIRST] = {0, 0, 1, 1, 0.0f, 74, 45, 0.80f, 0, 0, 0, 0, 0, 90},  // Short guiro
    [74 - GM_KIT_FIRST] = {0, 0, 1, 1, 0.0f, 74, 250, 0.80f, 0, 0, 0, 0, 0, 70}, // Long guiro
    [75 - GM_KIT_FIRST] = {2200, 2200, 1, 16, 1.0f, 0, 1, 0.0f},                 // Claves
    [76 - GM_KIT_FIRST] = {1750, 1650, 8, 45, 1.0f, 0, 1, 0.0f},                 // High wood block
    [77 - GM_KIT_FIRST] = {1250, 1180, 8, 55, 1.0f, 0, 1, 0.0f},                 // Low wood block
    [78 - GM_KIT_FIRST] = {520, 700, 40, 70, 0.9f, 0, 1, 0.0f},                  // Muted cuica
    [79 - GM_KIT_FIRST] = {420, 880, 90, 160, 0.9f, 0, 1, 0.0f},                 // Open cuica
    [80 - GM_KIT_FIRST] = {3500, 3500, 1, 70, 0.6f, 63, 40, 0.15f, 2, 1},        // Muted triangle
    [81 - GM_KIT_FIRST] = {3500, 3500, 1, 500, 0.6f, 63, 300, 0.12f, 2, 1},      // Open triangle
    [82 - GM_KIT_FIRST] = {0, 0, 1, 1, 0.0f, 78, 35, 0.50f},                     // Shaker
    [83 - GM_KIT_FIRST] = {0, 0, 1, 1, 0.0f, 79, 220, 0.55f, 0, 0, 0, 0, 1},     // Jingle bell
    [84 - GM_KIT_FIRST] = {3200, 1700, 160, 400, 0.5f, 0, 1, 0.0f, 0, 0, 1},     // Bell tree
    [85 - GM_KIT_FIRST] = {1500, 1450, 5, 22, 0.8f, 70, 12, 0.50f},              // Castanets
    [86 - GM_KIT_FIRST] = {95, 75, 40, 90, 1.0f, 48, 10, 0.20f},                 // Muted surdo
    [87 - GM_KIT_FIRST] = {95, 70, 50, 320, 1.0f, 48, 10, 0.20f},                // Open surdo
};

/// The drum a General MIDI key plays on [model]. Keys outside the kit play
/// a tom tuned by key.
static const drum* drum_for(int key, int model) {
    // The 2A03's kick: a quick fall from 220 to 55 Hz on the triangle, with
    // a low burst of noise. A longer fall from higher up sounds like a
    // laser; the kit skips the 440 Hz output stage, so the low body stays.
    static const drum kick_nes = {220, 55, 18, 110, 1.0f, 46, 8, 0.45f, 0, 0, 0, 0.0f, 0};
    if ((key == 35 || key == 36) && model == GF_CHIP_2A03) return &kick_nes;
    if (key >= GM_KIT_FIRST && key <= GM_KIT_LAST) return &k_gm_kit[key - GM_KIT_FIRST];
    // The six toms, low to high: below the kit the lowest, above it the
    // highest.
    static const int toms[6] = {41, 43, 45, 47, 48, 50};
    return &k_gm_kit[toms[key < GM_KIT_FIRST ? 0 : 5] - GM_KIT_FIRST];
}

// ─── 2. Oscillator and noise ────────────────────────────────────────────────

/// Two-sample polynomial BLEP: the correction that turns an instant jump of
/// height [d] into a band-limited one. [x] is how far, in samples, the jump
/// lies before the current sample (0-1). The sample before the jump gets
/// +d/2·x², the one after −d/2·(1−x)²: both meet halfway at the jump.
static inline void blep(osc* o, float* now, float d, double x) {
    o->pending += 0.5f * d * (float)(x * x);
    *now -= 0.5f * d * (float)((1.0 - x) * (1.0 - x));
}

/// Next sample of a stepped table [t] of [len] steps, advanced [inc] steps
/// per sample, band-limited at every step it crosses. One sample late.
static inline float osc_next(osc* o, const float* t, int len, double inc) {
    float out = o->pending;
    if (inc <= 0.0 || inc >= len * 0.5) {
        // At or above half the sample rate the note cannot be played.
        o->pending = 0.0f;
        return out;
    }
    double p = o->phase + inc;
    float corr = 0.0f;
    // Each step boundary crossed during this sample is a jump to smooth.
    for (int b = (int)o->phase + 1; b <= p; ++b) {
        const float d = t[b % len] - t[(b - 1) % len];
        if (d != 0.0f) blep(o, &corr, d, (p - b) / inc);
    }
    while (p >= len) p -= len;
    o->phase = p;
    out = o->pending;
    o->pending = t[(int)p] + corr;
    return out;
}

/// Next sample of a noise register shifting [sps] times per sample: the
/// average of its output over the sample, which filters out the shifts the
/// sample rate cannot carry.
static inline float noise_next(noise* s, double sps, int model, int mode) {
    if (sps <= 0.0) return 0.0f;
    double remain = 1.0, acc = 0.0;
    double t = (1.0 - s->pos) / sps;  // samples until the next shift
    for (int guard = 0; t < remain && guard < 1024; ++guard) {
        acc += s->out * t;
        remain -= t;
        s->out = lfsr_step(&s->reg, model, mode) ? 1.0f : -1.0f;
        s->pos = 0.0;
        t = 1.0 / sps;
    }
    acc += s->out * remain;
    s->pos += remain * sps;
    return (float)acc;
}

// ─── 3. Voices ──────────────────────────────────────────────────────────────

/// How the chosen chip and channel make sound.
static voice_kind kind_of(const gf_chip_params* p) {
    switch (p->channel) {
    case GF_CHIP_CH_PULSE: return p->model == GF_CHIP_LR35902 ? KIND_PULSE_GB : KIND_PULSE_NES;
    case GF_CHIP_CH_SQUARE: return p->model == GF_CHIP_AY8910 ? KIND_SQUARE_AY : KIND_SQUARE_SN;
    case GF_CHIP_CH_TRIANGLE: return KIND_TRIANGLE;
    case GF_CHIP_CH_WAVE: return KIND_WAVE;
    case GF_CHIP_CH_NOISE: return KIND_NOISE;
    case GF_CHIP_CH_TONE_NOISE: return KIND_TONE_NOISE;
    case GF_CHIP_CH_FM: return KIND_FM;
    case GF_CHIP_CH_VOICE: return KIND_SID;
    default: return KIND_KIT;
    }
}

/// 1 when notes play one at a time: one voice asked for, or the arpeggio on
/// (it is one voice running through the chord).
static int one_voice(const gf_chip* c) {
    if (c->kind == KIND_KIT) return c->p.voices <= 1;
    return c->p.voices <= 1 || c->p.arp;
}

/// The output level for the polyphony in use: [POLY_HEADROOM] on a PSG
/// tone channel playing several notes, full otherwise.
static float poly_headroom(const gf_chip* c) {
    if (c->kind == KIND_KIT || fm_backed(c) || one_voice(c)) return 1.0f;
    return POLY_HEADROOM;
}

/// Voices in use: one, or as many as asked (at most PSG_VOICES), or every
/// channel of an FM chip.
static int voice_count(const gf_chip* c) {
    if (one_voice(c)) return 1;
    // The DAC takes the YM2612's sixth channel away from FM.
    if (dac_active(c)) return gf_chip_fm_channels(fm_kind(&c->p)) - 1;
    if (fm_backed(c)) return gf_chip_fm_channels(fm_kind(&c->p));
    return clampi(c->p.voices, 1, PSG_VOICES);
}

/// The voice a new note takes: a free one, else a released one, else the
/// oldest.
static voice* pick_voice(gf_chip* c) {
    const int n = voice_count(c);
    voice* best = &c->v[0];
    for (int i = 0; i < n; ++i) if (!c->v[i].active) return &c->v[i];
    for (int i = 0; i < n; ++i) if (c->v[i].releasing || c->v[i].fading) return &c->v[i];
    for (int i = 1; i < n; ++i) if (c->v[i].age < best->age) best = &c->v[i];
    return best;
}

/// Starts the fade to silence of [v]; it frees itself once silent.
static void fade_out(voice* v) {
    v->fading = 1;
    v->g_tone_target = 0.0f;
    v->g_noise_target = 0.0f;
}

static void voice_frame(gf_chip* c, voice* v);
static int ay_env_on(const gf_chip* c);
static void fm_start(gf_chip* c, voice* v, int legato);
static void fm_voice_frame(gf_chip* c, voice* v);
static void dac_stop(gf_chip* c);
static const fm_drum* fm_drum_for(int key);
static void fm_choke(gf_chip* c, voice* v, int ch);
static void fm_rasp(gf_chip* c, voice* v);
static void sid_frame(gf_chip* c, voice* v);

/// Channel of the FM chip that voice [v] plays on.
static int voice_index(const gf_chip* c, const voice* v) { return (int)(v - c->v); }

/// Stops [v] quickly: a fade on the PSG chips; on an FM chip, a key off,
/// the channel's own release finishing it (a choked drum's at once).
static void stop_voice(gf_chip* c, voice* v) {
    if (!fm_backed(c)) {
        fade_out(v);
        return;
    }
    const int ch = voice_index(c, v);
    if (v->fdrum) fm_choke(c, v, ch);
    gf_chip_fm_key(c->fm, ch, 0);
    v->releasing = 1;
}

/// Pitch, in semitones, a voice playing [key] sounds at (before effects).
static double key_pitch(const gf_chip* c, int key) {
    return key + c->tuning[clampi(key, 0, 127)] / 100.0;
}

/// Sets up [v] to play [note]. [legato] keeps its phase and envelope going
/// (a note slurred from the one before in one-voice mode).
static void start_voice(gf_chip* c, voice* v, int note, float velf, int legato) {
    const double target = key_pitch(c, note);
    const double from = legato ? key_pitch(c, v->note) + v->glide_off : c->last_pitch;
    const double frames = c->p.glide * GLIDE_MAX_S * c->p.tick_hz;
    const int was_active = v->active && !v->fading;

    if (c->kind != KIND_KIT) v->drum = NULL;
    v->note = note;
    v->velf = velf;
    v->age = ++c->age;
    v->active = 1;
    v->fading = 0;
    v->releasing = 0;
    v->silenced = 0;
    v->glide_off = (c->has_last && frames >= 1.0) ? from - target : 0.0;
    v->glide_step = frames >= 1.0 ? v->glide_off / frames : 0.0;
    if (!legato) {
        v->env_pos = 0;
        v->arp_pos = 0;
        v->frames = 0;
        v->sweep_off = 0.0;
        v->ay_t = 0.0;
        v->kit_ms = 0.0;
        v->rasp_open = 1;
        v->rasp_left = 0.0;  // set by rasp_arm once the drum is known
        // A note on an idle channel starts its wave from the top, as writing
        // the chip's period register does; a busy one keeps its phase.
        if (!was_active) v->o.phase = 0.0;
    }
    c->last_pitch = target;
    c->has_last = 1;
    if (fm_backed(c)) {
        fm_start(c, v, legato);
        return;
    }
    if (c->kind == KIND_SID && !legato) {
        // An idle voice starts from silence with its wave at the top; a
        // busy one attacks again from where its envelope is.
        if (!was_active) gf_chip_sid_voice_reset(&v->sv);
        gf_chip_sid_gate(&v->sv, 1);
    }
    voice_frame(c, v);
}

/// Removes [note] from the held keys.
static void held_remove(gf_chip* c, int note) {
    int w = 0;
    for (int i = 0; i < c->held_n; ++i) if (c->held[i] != note) c->held[w++] = c->held[i];
    c->held_n = w;
}

/// Adds [note] to the held keys, newest last.
static void held_push(gf_chip* c, int note) {
    held_remove(c, note);
    if (c->held_n == HELD_MAX) {
        memmove(c->held, c->held + 1, sizeof(int) * (HELD_MAX - 1));
        c->held_n--;
    }
    c->held[c->held_n++] = note;
}

/// The voice drum [d] plays on. In one-voice mode the square-wave chips
/// play their drums as trackers do, on two of the chip's channels: a drum
/// with a tone takes the tone channel, a noise-only one the noise channel,
/// so a hat over a kick does not cut it. Otherwise, any free voice.
static voice* kit_lane(gf_chip* c, const drum* d) {
    if (!one_voice(c) || fm_backed(c)) return pick_voice(c);
    return &c->v[d->tone_lvl > 0.0f ? 0 : 1];
}

/// Plays [note] as a sample on the YM2612's DAC. Returns 0 when the key has
/// no sample (latin percussion, bells): it stays FM.
static int dac_hit(gf_chip* c, int note, float velf) {
    gf_chip_dac_hit h;
    if (!dac_active(c) || !gf_chip_dac_key(note, &h)) return 0;
    // The kit's pitch knob plays the samples faster or slower, as a sound
    // driver did by changing its playback step.
    const float speed = h.speed * (float)pow(2.0, c->p.kit_pitch / 12.0);
    const gf_chip_dac_sample s = gf_chip_dac_sample_of(c->p.dac_kit, h.sound);
    gf_chip_dac_play(&c->dac, s, speed, h.gain * velf * DAC_LEVEL, h.choke);
    gf_chip_fm_wake(c->fm);
    return 1;
}

/// Share of each tooth of a rasping drum that sounds: a short scrape, then
/// a gap.
#define RASP_OPEN 0.4

/// Teeth per second of [v]'s drum (see drum.rasp_hz); 0 for any other note.
static float voice_rasp_hz(const gf_chip* c, const voice* v) {
    if (c->kind != KIND_KIT) return 0.0f;
    if (v->fdrum) return v->fdrum->rasp_hz;
    return v->drum ? v->drum->rasp_hz : 0.0f;
}

/// Samples [v]'s current rasp phase lasts: the sounding part of a tooth
/// while it is open, the gap otherwise.
static double rasp_span(const gf_chip* c, const voice* v) {
    const double tooth = c->sr / voice_rasp_hz(c, v);
    return tooth * (v->rasp_open ? RASP_OPEN : 1.0 - RASP_OPEN);
}

/// Starts a kit drum. Hats choke each other.
static void hit_drum(gf_chip* c, int note, float velf) {
    if (dac_hit(c, note, velf)) return;
    const drum* d = drum_for(note, c->p.model);
    if (d->choke) {
        for (int i = 0; i < GF_CHIP_VOICES; ++i) {
            voice* o = &c->v[i];
            if (o->active && !o->fading && o->drum && o->drum->choke == d->choke) stop_voice(c, o);
        }
    }
    voice* v = kit_lane(c, d);
    v->drum = d;
    v->fdrum = fm_backed(c) ? fm_drum_for(note) : NULL;
    start_voice(c, v, note, velf, 0);
    if (voice_rasp_hz(c, v) > 0.0f) v->rasp_left = rasp_span(c, v);
}

/// Begins the release of [v]: the envelope runs down from where it is (on
/// an FM chip, the chip's own release).
static void release_voice(gf_chip* c, voice* v) {
    if (v->drum) return;  // drums ring out on their own
    v->releasing = 1;
    if (fm_backed(c)) gf_chip_fm_key(c->fm, voice_index(c, v), 0);
    if (c->kind == KIND_SID) gf_chip_sid_gate(&v->sv, 0);
}

// ─── 4. The frame ───────────────────────────────────────────────────────────

/// The key a voice plays this frame: its own, or the next arpeggio step.
static int frame_key(gf_chip* c, voice* v) {
    if (!c->p.arp || c->kind == KIND_KIT) return v->note;
    if (c->p.arp_len <= 0) {
        // Held-notes arpeggio: the keys held, lowest first.
        if (c->held_n == 0) return v->note;
        int sorted[HELD_MAX];
        memcpy(sorted, c->held, sizeof(int) * (size_t)c->held_n);
        for (int i = 1; i < c->held_n; ++i)
            for (int j = i; j > 0 && sorted[j - 1] > sorted[j]; --j) {
                const int t = sorted[j]; sorted[j] = sorted[j - 1]; sorted[j - 1] = t;
            }
        return sorted[v->arp_pos++ % c->held_n];
    }
    const int len = clampi(c->p.arp_len, 1, GF_CHIP_ARP_MAX);
    return v->note + c->p.arp_steps[v->arp_pos++ % len];
}

/// Envelope level for this frame, 0-15, and the envelope moved on a step.
static float frame_level(gf_chip* c, voice* v) {
    if (v->releasing) {
        v->level -= RELEASE_PER_FRAME;
        return v->level > 0.0f ? v->level : 0.0f;
    }
    const float e = c->p.env[clampi(v->env_pos, 0, GF_CHIP_ENV_LEN - 1)];
    if (++v->env_pos >= GF_CHIP_ENV_LEN) v->env_pos = c->p.env_loop ? 0 : GF_CHIP_ENV_LEN - 1;
    // The triangle has no volume on the 2A03, so velocity cannot touch it.
    const float vel = c->kind == KIND_TRIANGLE ? 1.0f : v->velf;
    v->level = floorf(e * vel + 0.5f);
    // With the AY's own envelope, env[] is not used: a release then runs
    // down from full.
    if (ay_env_on(c)) v->level = 15.0f;
    return v->level;
}

/// Semitones the effects add this frame: bend, vibrato, glide, sweep.
static double frame_effects(gf_chip* c, voice* v) {
    const double t = v->frames / (double)c->p.tick_hz;
    // An FM chip vibrates through its own LFO (gf_chip_fm_patch.vibrato).
    const double vib = fm_backed(c) ? 0.0 : c->p.vibrato * VIB_DEPTH_ST * sin(2.0 * M_PI * VIB_HZ * t);
    const double s = c->p.sweep;
    const double fx = c->bend * c->p.bend_range + vib + v->glide_off + v->sweep_off;
    // The glide closes in, the sweep runs on.
    if (fabs(v->glide_off) <= fabs(v->glide_step)) v->glide_off = 0.0;
    else v->glide_off -= v->glide_step;
    v->sweep_off += (s < 0 ? -1.0 : 1.0) * SWEEP_MAX_ST * s * s / c->p.tick_hz;
    v->frames++;
    return fx;
}

/// The wave table a tonal voice plays.
static void pick_table(gf_chip* c, voice* v) {
    const int d = clampi(c->p.duty, 0, 3);
    switch (c->kind) {
    case KIND_PULSE_NES: v->table = c->pulse_nes[d]; v->table_len = 8; break;
    case KIND_PULSE_GB: v->table = c->pulse_gb[d]; v->table_len = 8; break;
    case KIND_TRIANGLE: v->table = c->triangle; v->table_len = 32; break;
    case KIND_WAVE: v->table = c->wave; v->table_len = 32; break;
    default: v->table = c->square; v->table_len = 2; break;
    }
    if (c->p.model == GF_CHIP_AY8910 && c->p.ay_env && c->p.ay_follow &&
        c->p.ay_shape >= GF_CHIP_AY_SAW) {
        v->table = c->ay_follow;
        v->table_len = 32;
    }
}

/// 1 when the AY hardware envelope, not env[], sets this voice's volume.
static int ay_env_on(const gf_chip* c) {
    return c->p.model == GF_CHIP_AY8910 && c->p.ay_env &&
           (c->kind == KIND_SQUARE_AY || c->kind == KIND_TONE_NOISE);
}

/// 1 when the AY envelope is the waveform itself, at the note's pitch.
static int ay_follows(const gf_chip* c) {
    return ay_env_on(c) && c->p.ay_follow && c->p.ay_shape >= GF_CHIP_AY_SAW;
}

/// The wave [d]'s tone plays on: the chip's own bass wave (triangle on the
/// 2A03, a half pulse on the LR35902, a square elsewhere), or for a bright
/// drum a quarter pulse where the chip has one.
static void pick_kit_table(gf_chip* c, voice* v, const drum* d) {
    const int model = c->p.model;
    if (model == GF_CHIP_2A03) {
        v->table = d->pulse ? c->pulse_nes[1] : c->triangle;
        v->table_len = d->pulse ? 8 : 32;
    } else if (model == GF_CHIP_SID6581) {
        // The 6581's triangle is twelve bits fine: no steps to hear.
        v->table = d->pulse ? c->pulse_nes[1] : c->smooth_tri;
        v->table_len = d->pulse ? 8 : 64;
    } else if (model == GF_CHIP_LR35902) {
        v->table = c->pulse_gb[d->pulse ? 1 : 2];
        v->table_len = 8;
    } else {
        v->table = c->square;
        v->table_len = 2;
    }
}

/// The volume step, 0-15, whose loudness on [curve] is nearest [amp] (a
/// linear amplitude, 1 = step 15). Chips whose volume steps are in
/// decibels (SN76489, AY-3-8910) then sound their drums as loud as the
/// linear ones do, rather than 20 dB down at half level.
static int kit_step(const float* curve, double amp) {
    if (amp <= 0.0) return 0;
    int best = 0;
    double err = amp;  // step 0 is silence
    for (int n = 1; n < 16; ++n) {
        const double e = fabs(curve[n] - amp);
        if (e < err) { err = e; best = n; }
    }
    return best;
}

/// The noise key drum noise [key] plays at on [model]. The AY's top noise
/// periods shift several times per output sample, which averages most of
/// the noise away: its hats and shakers stop at the brightest period that
/// still carries.
static int kit_noise_key(int model, int key) {
    return model == GF_CHIP_AY8910 && key > 74 ? 74 : key;
}

/// The noise level of kit drum [d] on [model]. The SN76489's and the AY's
/// steps of 2 dB leave their open hat and crashes louder than on the other
/// chips, by ear: those play about 5 dB lower there, and so do the China
/// and the splash, the other long cymbals (the China's ring, played at
/// full level for most of a second, was heard as a shrill buzz over a
/// whole imported song). The ride plays softer on the 2A03 and the
/// LR35902.
static float kit_noise_lvl(int model, const drum* d) {
    const int db_steps = model == GF_CHIP_SN76489 || model == GF_CHIP_AY8910;
    const int loud = d == &k_gm_kit[46 - GM_KIT_FIRST] || d == &k_gm_kit[49 - GM_KIT_FIRST]
                  || d == &k_gm_kit[52 - GM_KIT_FIRST] || d == &k_gm_kit[55 - GM_KIT_FIRST]
                  || d == &k_gm_kit[57 - GM_KIT_FIRST];
    if (db_steps && loud) return d->noise_lvl * 0.55f;
    // The 2A03's and LR35902's noise is harsher than the other chips': their
    // ride's hiss drowns its ping unless it is pulled back.
    const int harsh = model == GF_CHIP_2A03 || model == GF_CHIP_LR35902;
    if (harsh && d == &k_gm_kit[51 - GM_KIT_FIRST]) return d->noise_lvl * 0.65f;
    return d->noise_lvl;
}

/// Whether [model] draws its drums' tone on a bare square: the SN76489
/// and the AY-3-8910 have no softer wave.
static int square_kit(int model) {
    return model == GF_CHIP_SN76489 || model == GF_CHIP_AY8910;
}

/// The pitch, in Hz, the tone of kit drum [d] falls to on [model]. A
/// square at a kick's 40 Hz buzzes rather than thumps (heard as a hard
/// techno kick under a whole imported song), so the square chips stop
/// their kicks at 65 Hz, where the square still reads as a thump.
static double kit_tone_floor(int model, const drum* d) {
    if (!square_kit(model)) return d->hz1;
    return d->hz1 < 65.0f ? 65.0 : d->hz1;
}

/// The time constant, in ms, of the tone's fade of kit drum [d] on
/// [model]. The square chips' volume steps are 2 dB apart, so a low tone
/// lingers there at a level the linear chips have already cut: their kicks
/// fade 40 % faster, to end with the others'.
static double kit_tone_ms(int model, const drum* d) {
    if (!square_kit(model) || d->hz1 >= 65.0f) return d->tone_ms;
    return d->tone_ms * 0.6;
}

/// A kit drum's frame: its tone falls (or rises) in pitch, both parts fade
/// by steps; a trill or a gate flips every other frame.
static void kit_frame(gf_chip* c, voice* v) {
    const drum* d = v->drum;
    const double t = v->kit_ms;
    const double ratio = pow(2.0, c->p.kit_pitch / 12.0);
    const float* curve = c->vol_curve[c->p.model];
    const float tl = (float)kit_step(curve, d->tone_lvl * v->velf * exp(-t / kit_tone_ms(c->p.model, d)));
    float nl = (float)kit_step(curve, kit_noise_lvl(c->p.model, d) * v->velf * exp(-t / d->noise_ms));
    // Which frame of the drum this is: trills and gates flip on odd ones.
    const int odd = (int)floor(t * c->p.tick_hz / 1000.0 + 0.5) & 1;

    v->kit_ms += 1000.0 / c->p.tick_hz;
    if (tl <= 0 && nl <= 0 && t > 0) {
        fade_out(v);
        return;
    }
    if (d->gate && odd) nl = 0.0f;
    pick_kit_table(c, v, d);
    const double floor_hz = kit_tone_floor(c->p.model, d);
    double hz = (floor_hz + (d->hz0 - floor_hz) * exp(-t / d->sweep_ms)) * ratio;
    if (d->trill > 0.0f && odd) hz *= pow(2.0, d->trill / 12.0);
    v->hz = hz;
    v->inc = hz * v->table_len / c->sr;
    v->noise_sps = d->noise_lvl > 0 ? noise_rate(c->p.model, kit_noise_key(c->p.model, d->noise_note)) * ratio / c->sr : 0.0;
    v->g_tone_target = curve[(int)tl] * VOICE_GAIN;
    v->g_noise_target = curve[(int)nl] * VOICE_GAIN;
    // A rasping drum keeps the frame's noise for its next tooth.
    if (d->rasp_hz > 0.0f) {
        v->rasp_gain = v->g_noise_target;
        if (!v->rasp_open) v->g_noise_target = 0.0f;
    }
}

/// Everything a voice does once per frame.
static void voice_frame(gf_chip* c, voice* v) {
    if (!v->active || v->fading) return;
    if (fm_backed(c)) {
        fm_voice_frame(c, v);
        return;
    }
    if (c->kind == KIND_KIT) {
        kit_frame(c, v);
        return;
    }
    if (c->kind == KIND_SID) {
        sid_frame(c, v);
        return;
    }
    const float lvl = frame_level(c, v);
    if (v->releasing && lvl <= 0.0f) {
        fade_out(v);
        return;
    }
    const int key = frame_key(c, v);
    const double semis = key_pitch(c, key) + frame_effects(c, v);
    const float* curve = c->vol_curve[c->p.model];

    // The noise: the key picks the rate, the effects bend it.
    if (c->kind == KIND_NOISE || c->kind == KIND_TONE_NOISE) {
        const double extra = semis - key_pitch(c, key);
        const double base = c->kind == KIND_TONE_NOISE ? noise_rate(GF_CHIP_AY8910, key) : noise_rate(c->p.model, key);
        v->noise_sps = base * pow(2.0, extra / 12.0) / c->sr;
    } else {
        v->noise_sps = 0.0;
    }

    // The tone, through the chip's period register.
    if (c->kind != KIND_NOISE) {
        pick_table(c, v);
        const double hz = quantize(c, c->kind, pitch_hz(semis));
        // A sweep that runs the note out of the chip's range mutes it.
        if (c->p.sweep != 0.0f && (hz < 16.0 || hz > 12000.0)) v->silenced = 1;
        v->hz = v->silenced ? 0.0 : hz;
        v->inc = v->hz * v->table_len / c->sr;
    } else {
        v->hz = 0.0;
        v->inc = 0.0;
    }

    // Volume. With the AY envelope the render loop sets it per sample.
    if (ay_follows(c)) {
        v->g_tone_target = VOICE_GAIN * v->velf * (v->releasing ? lvl / 15.0f : 1.0f);
    } else if (!ay_env_on(c)) {
        v->g_tone_target = curve[(int)lvl] * VOICE_GAIN;
    }
    v->g_noise_target = c->kind == KIND_NOISE ? curve[(int)lvl] * VOICE_GAIN : 0.0f;
    if (c->kind == KIND_NOISE) v->g_tone_target = 0.0f;
}

/// One frame for every voice.
static void frame(gf_chip* c) {
    for (int i = 0; i < GF_CHIP_VOICES; ++i) voice_frame(c, &c->v[i]);
}

// ─── 5. Rendering ───────────────────────────────────────────────────────────

/// The AY hardware envelope's level at [t] seconds, when it does not follow
/// the note: one-shot fall or rise, or a slow repeated saw or triangle.
static int ay_level_at(int shape, double t) {
    double ph;
    switch (shape) {
    case GF_CHIP_AY_FALL:
        return clampi(15 - (int)(t / AY_ONESHOT_S * 16.0), 0, 15);
    case GF_CHIP_AY_RISE:
        return clampi((int)(t / AY_ONESHOT_S * 16.0), 0, 15);
    case GF_CHIP_AY_SAW:
        ph = t * AY_SAW_HZ - floor(t * AY_SAW_HZ);
        return 15 - (int)(ph * 16.0);
    default:
        ph = t * AY_TRI_HZ - floor(t * AY_TRI_HZ);
        return ph < 0.5 ? 15 - (int)(ph * 32.0) : clampi((int)((ph - 0.5) * 32.0), 0, 15);
    }
}

static void render_sid_voice(gf_chip* c, voice* v, float* out, int n);

/// Adds [n] samples of voice [v] to [out].
static void render_voice(gf_chip* c, voice* v, float* out, int n) {
    if (c->kind == KIND_SID) {
        render_sid_voice(c, v, out, n);
        return;
    }
    const int model = c->p.model;
    // A kit drum picks its own noise mode: the short loop rings like metal.
    const int mode = (c->kind == KIND_KIT && v->drum) ? v->drum->metal : c->p.noise_mode;
    const int ay_slow = ay_env_on(c) && !ay_follows(c);
    const double dt = 1.0 / c->sr;
    const int has_tone = c->kind != KIND_NOISE;
    const int has_noise = c->kind == KIND_NOISE || c->kind == KIND_TONE_NOISE || c->kind == KIND_KIT;
    const int nmodel = c->kind == KIND_TONE_NOISE ? GF_CHIP_AY8910 : model;

    for (int i = 0; i < n; ++i) {
        if (ay_slow) {
            // The AY's own envelope moves at audio rate, through its DAC.
            const float rel = v->releasing ? v->level / 15.0f : 1.0f;
            v->g_tone_target = k_ay_dac[ay_level_at(c->p.ay_shape, v->ay_t)] * v->velf * rel * VOICE_GAIN;
            v->ay_t += dt;
        }
        v->g_tone += (v->g_tone_target - v->g_tone) * c->smooth_k;
        v->g_noise += (v->g_noise_target - v->g_noise) * c->smooth_k;
        const float tone = has_tone ? osc_next(&v->o, v->table, v->table_len, v->inc) : 0.0f;
        const float nz = has_noise ? noise_next(&v->n, v->noise_sps, nmodel, mode) : 0.0f;
        float s;
        if (c->kind == KIND_TONE_NOISE) {
            // The AY's mixer: the channel is high only when tone and noise
            // both are.
            s = ((tone + 1.0f) * (nz + 1.0f) * 0.5f - 1.0f) * v->g_tone;
        } else {
            s = tone * v->g_tone + nz * v->g_noise;
        }
        out[i] += s;
    }
    if (v->fading && v->g_tone < 1e-5f && v->g_noise < 1e-5f) {
        v->active = 0;
        v->fading = 0;
        v->drum = NULL;
    }
}

/// One-pole high-pass coefficient for [hz].
static float hp_coef(float sr, float hz) {
    const float rc = 1.0f / (2.0f * (float)M_PI * hz);
    return rc / (rc + 1.0f / sr);
}

/// One-pole low-pass coefficient for [hz].
static float lp_coef(float sr, float hz) {
    const float rc = 1.0f / (2.0f * (float)M_PI * hz);
    const float dt = 1.0f / sr;
    return dt / (rc + dt);
}

/// Sets the machine's output filters. The 2A03's are documented (nesdev
/// wiki, "APU Mixer": high-passes at 90 and 440 Hz, a low-pass at 14 kHz);
/// the others are approximations of their machines' output stages.
static void set_filters(gf_chip* c) {
    const float nyq = c->sr * 0.45f;
    float hp1 = 0, hp2 = 0, lp = 0;
    switch (c->p.model) {
    case GF_CHIP_2A03:
        // The 440 Hz stage takes 14 dB off the kit's kicks and toms and
        // leaves only the triangle's stair-step buzz: the kit skips it.
        hp1 = 90; hp2 = c->kind == KIND_KIT ? 0 : 440; lp = 14000;
        break;
    case GF_CHIP_LR35902: hp1 = 30; lp = 0; break;
    case GF_CHIP_SN76489: hp1 = 30; lp = 15000; break;
    case GF_CHIP_YM2612: hp1 = 20; lp = 8000; break;
    case GF_CHIP_YM3812: hp1 = 20; lp = 10000; break;
    case GF_CHIP_SID6581: hp1 = 16; lp = 15000; break;
    default: hp1 = 30; lp = 10000; break;
    }
    c->use_hp1 = c->p.output_filter && hp1 > 0;
    c->use_hp2 = c->p.output_filter && hp2 > 0;
    c->use_lp = c->p.output_filter && lp > 0 && lp < nyq;
    if (c->use_hp1) c->hp1_a = hp_coef(c->sr, hp1);
    if (c->use_hp2) c->hp2_a = hp_coef(c->sr, hp2);
    if (c->use_lp) c->lp_b = lp_coef(c->sr, lp);
    // Always: a 10 Hz DC blocker, since pulses at 12.5 % sit off centre.
    c->dc_a = hp_coef(c->sr, 10.0f);
}

/// Zero for a filter state decayed below hearing. Left alone it would sink
/// into denormal numbers, which some processors handle a hundred times more
/// slowly, so a chip at rest would cost more than one playing.
static inline float settle(float x) { return fabsf(x) < 1e-15f ? 0.0f : x; }

/// The output stage on one sample: filters, volume, a soft ceiling.
static float output_stage(gf_chip* c, float x) {
    float y = settle(c->dc_a * (c->dc_y + x - c->dc_x));
    c->dc_x = x;
    c->dc_y = y;
    if (c->use_hp1) {
        const float h = settle(c->hp1_a * (c->hp1_y + y - c->hp1_x));
        c->hp1_x = y; c->hp1_y = h; y = h;
    }
    if (c->use_hp2) {
        const float h = settle(c->hp2_a * (c->hp2_y + y - c->hp2_x));
        c->hp2_x = y; c->hp2_y = h; y = h;
    }
    if (c->use_lp) {
        c->lp_y = settle(c->lp_y + c->lp_b * (y - c->lp_y));
        y = c->lp_y;
    }
    c->poly_gain += c->poly_k * (c->poly_target - c->poly_gain);
    y *= c->p.volume * c->poly_gain;
    // Soft ceiling above 0.7: many voices together bend instead of clipping.
    const float a = fabsf(y);
    if (a > 0.7f) y = (y > 0 ? 1.0f : -1.0f) * (0.7f + 0.3f * tanhf((a - 0.7f) / 0.3f));
    return y;
}

/// The FM kit's cymbals and hats come from a modulator fed back into
/// noise: noise up to the chip's own Nyquist, 26 kHz, that pierces the ears
/// above 10 kHz. A two-pole low-pass at this frequency, on the all-FM kit,
/// keeps their sizzle and takes that edge off (the sampled kit's sounds stop
/// at 13 kHz by nature).
#define KIT_LP_HZ 7000.0

/// Sets the FM kit's low-pass for the current rate (RBJ cookbook,
/// Butterworth Q).
static void set_kit_lp(gf_chip* c) {
    const double hz = KIT_LP_HZ < c->sr * 0.45 ? KIT_LP_HZ : c->sr * 0.45;
    const double w = 2.0 * M_PI * hz / c->sr, al = sin(w) / (2.0 * 0.7071), cw = cos(w);
    const double a0 = 1.0 + al;
    c->klp_b0 = c->klp_b2 = (float)((1.0 - cw) / 2.0 / a0);
    c->klp_b1 = (float)((1.0 - cw) / a0);
    c->klp_a1 = (float)(-2.0 * cw / a0);
    c->klp_a2 = (float)((1.0 - al) / a0);
}

/// Runs [n] samples of [out] through the FM kit's low-pass.
static void kit_lp(gf_chip* c, float* out, int n) {
    for (int i = 0; i < n; ++i) {
        const float x = out[i];
        const float y = c->klp_b0 * x + c->klp_b1 * c->klp_x1 + c->klp_b2 * c->klp_x2
                      - c->klp_a1 * c->klp_y1 - c->klp_a2 * c->klp_y2;
        c->klp_x2 = c->klp_x1; c->klp_x1 = x;
        c->klp_y2 = c->klp_y1; c->klp_y1 = settle(y);
        out[i] = c->klp_y1;
    }
}

/// Renders up to the next frame boundary.
static void render_span(gf_chip* c, float* out, int n) {
    memset(out, 0, sizeof(float) * (size_t)n);
    if (fm_backed(c)) {
        gf_chip_fm_render(c->fm, out, n);
        // The sampled kit keeps its own treble, as approved by ear.
        if (c->kind == KIND_KIT && !dac_active(c)) kit_lp(c, out, n);
    } else {
        for (int i = 0; i < GF_CHIP_VOICES; ++i) {
            if (c->v[i].active) render_voice(c, &c->v[i], out, n);
        }
    }
    for (int i = 0; i < n; ++i) out[i] = output_stage(c, out[i]);
}

// ─── Public API ─────────────────────────────────────────────────────────────

/// Recomputes what depends on the sample rate.
static void rate_changed(gf_chip* c) {
    c->frame_len = c->sr / (double)clampi(c->p.tick_hz, 50, 60);
    if (c->frame_left > c->frame_len) c->frame_left = c->frame_len;
    // Gains glide over about half a millisecond: the chip's level steps stay
    // steps, without clicking.
    c->smooth_k = 1.0f - expf(-1.0f / (0.0005f * c->sr));
    set_kit_lp(c);
    // The polyphony headroom glides over 30 ms, so switching polyphony
    // while notes ring does not click.
    c->poly_k = 1.0f - expf(-1.0f / (0.03f * c->sr));
    set_filters(c);
}

gf_chip* gf_chip_create(float sample_rate) {
    if (!(sample_rate >= 8000.0f && sample_rate <= 192000.0f)) return NULL;
    gf_chip* c = calloc(1, sizeof(gf_chip));
    if (!c) return NULL;
    c->fm = gf_chip_fm_create(sample_rate);
    if (!c->fm) {
        free(c);
        return NULL;
    }
    c->sr = sample_rate;
    gf_chip_default_params(&c->p);
    c->kind = kind_of(&c->p);
    for (int m = 0; m < GF_CHIP_VOICES; ++m) {
        c->v[m].n.reg = lfsr_seed(c->p.model);
        c->v[m].n.out = 1.0f;
        c->v[m].table = c->square;
        c->v[m].table_len = 2;
        gf_chip_sid_voice_reset(&c->v[m].sv);
    }
    build_vol_curves(c);
    build_tables(c);
    rate_changed(c);
    c->poly_target = c->poly_gain = poly_headroom(c);
    // The DAC's kits are drawn once, for every Chip.
    gf_chip_dac_build();
    dac_stop(c);
    // The frame clock starts a whole frame away, so a first note keeps its
    // first envelope step for a full frame.
    c->frame_left = c->frame_len;
    return c;
}

void gf_chip_destroy(gf_chip* c) {
    if (!c) return;
    gf_chip_fm_destroy(c->fm);
    free(c);
}

void gf_chip_default_params(gf_chip_params* p) {
    static const unsigned char pluck[GF_CHIP_ENV_LEN] = {15, 14, 12, 11, 10, 9, 8, 8, 7, 7, 6, 6, 6, 6, 6, 6};
    memset(p, 0, sizeof(*p));
    p->model = GF_CHIP_2A03;
    p->channel = GF_CHIP_CH_PULSE;
    p->duty = 1;
    for (int i = 0; i < GF_CHIP_WAVE_LEN; ++i)
        p->wave[i] = (unsigned char)clampi((int)floor(7.5 + 7.5 * sin(2 * M_PI * i / GF_CHIP_WAVE_LEN) + 0.5), 0, 15);
    memcpy(p->env, pluck, sizeof(pluck));
    p->volume = 0.8f;
    p->arp_steps[0] = 0;
    p->arp_steps[1] = 4;
    p->arp_steps[2] = 7;
    p->arp_len = 3;
    p->tick_hz = 60;
    p->ay_shape = GF_CHIP_AY_SAW;
    p->ay_follow = 1;
    p->voices = 1;
    p->authentic_pitch = 1;
    p->output_filter = 1;
    p->bend_range = 2.0f;
    // The FM patch: an electric piano, two modulator-carrier pairs, the
    // first modulator at fourteen times the note for the tine's ping.
    static const gf_chip_fm_op piano[GF_CHIP_FM_OPS] = {
    //  ratio level attack decay sustain release wave detune extinction keys tremolo
        {14, 0.35f, 0.0f, 0.35f, 0.0f, 0.4f, 0, 0, 0.0f, 0, 0},
        {1, 1.0f, 0.0f, 0.55f, 0.35f, 0.45f, 0, 1, 0.35f, 1, 0},
        {1, 0.55f, 0.0f, 0.3f, 0.2f, 0.4f, 0, -1, 0.0f, 0, 0},
        {1, 0.9f, 0.0f, 0.55f, 0.35f, 0.45f, 0, -1, 0.35f, 1, 0},
    };
    p->fm.alg = 4;
    p->fm.bright = 0.45f;
    p->fm.bite = 0.1f;
    p->fm.lfo_rate = 3;
    p->fm.tremolo = 0.4f;
    p->fm.vibrato = 0.0f;
    memcpy(p->fm.op, piano, sizeof(piano));
    p->fm_grain = 1;
    p->dac = 1;
    p->dac_rate = 1;
    p->dac_mix = 1;
    // The 6581: a plain pulse, a short decay to a held level, no filter.
    p->sid.waves = GF_CHIP_SID_PULSE;
    p->sid.pw = 0.5f;
    p->sid.pwm_rate = 0.4f;
    p->sid.semis = 12;
    p->sid.decay = 8;
    p->sid.sustain = 10;
    p->sid.release = 7;
    p->sid.cutoff = 0.6f;
    p->sid.resonance = 0.3f;
}

int gf_chip_has_channel(int model, int channel) {
    switch (channel) {
    case GF_CHIP_CH_PULSE: return model == GF_CHIP_2A03 || model == GF_CHIP_LR35902;
    case GF_CHIP_CH_SQUARE: return model == GF_CHIP_SN76489 || model == GF_CHIP_AY8910;
    case GF_CHIP_CH_TRIANGLE: return model == GF_CHIP_2A03;
    case GF_CHIP_CH_WAVE: return model == GF_CHIP_LR35902;
    case GF_CHIP_CH_TONE_NOISE: return model == GF_CHIP_AY8910;
    case GF_CHIP_CH_NOISE: return model >= 0 && model <= GF_CHIP_AY8910;
    case GF_CHIP_CH_KIT: return model >= 0 && model < GF_CHIP_MODEL_COUNT;
    case GF_CHIP_CH_FM: return is_fm_model(model);
    case GF_CHIP_CH_VOICE: return model == GF_CHIP_SID6581;
    default: return 0;
    }
}

/// The first channel of [model]: what a channel it lacks falls back to.
static int first_channel(int model) {
    if (is_fm_model(model)) return GF_CHIP_CH_FM;
    if (model == GF_CHIP_SID6581) return GF_CHIP_CH_VOICE;
    return (model == GF_CHIP_SN76489 || model == GF_CHIP_AY8910) ? GF_CHIP_CH_SQUARE : GF_CHIP_CH_PULSE;
}

/// Hands the DAC to the player, with the rate and mix asked, or gives
/// channel 6 back to FM.
static void dac_apply(gf_chip* c) {
    gf_chip_dac_player_set(&c->dac, c->p.dac_mix ? GF_CHIP_DAC_VOICES : 1, k_dac_rates[clampi(c->p.dac_rate, 0, 3)]);
    gf_chip_fm_set_dac(c->fm, dac_active(c) ? &c->dac : NULL);
}

/// Silences the DAC's samples at once.
static void dac_stop(gf_chip* c) {
    gf_chip_dac_player_reset(&c->dac);
    dac_apply(c);
}

/// Silences every voice at once, with no fade: a switch to or from an FM
/// chip, whose voices live in another engine.
static void drop_voices(gf_chip* c) {
    for (int i = 0; i < GF_CHIP_VOICES; ++i) {
        voice* v = &c->v[i];
        v->active = v->fading = v->releasing = 0;
        v->g_tone = v->g_noise = v->g_tone_target = v->g_noise_target = 0.0f;
        v->drum = NULL;
        v->fdrum = NULL;
    }
    gf_chip_fm_reset(c->fm);
    dac_stop(c);
}

void gf_chip_set_params(gf_chip* c, const gf_chip_params* p) {
    const int old_model = c->p.model, old_kind = c->kind;
    const int old_fm = is_fm_model(old_model);
    const int old_fmk = old_fm ? fm_kind(&c->p) : -1;
    const int old_dac = dac_active(c);
    c->p = *p;
    c->p.model = clampi(c->p.model, 0, GF_CHIP_MODEL_COUNT - 1);
    if (!gf_chip_has_channel(c->p.model, c->p.channel)) c->p.channel = first_channel(c->p.model);
    c->p.tick_hz = c->p.tick_hz == 50 ? 50 : 60;
    c->p.voices = clampi(c->p.voices, 1, GF_CHIP_VOICES);
    c->p.ay_shape = clampi(c->p.ay_shape, 0, GF_CHIP_AY_SHAPE_COUNT - 1);
    c->kind = kind_of(&c->p);
    // On an FM chip the Vibrato knob drives the chip's own LFO.
    c->p.fm.vibrato = c->p.vibrato;
    const int new_fmk = fm_backed(c) ? fm_kind(&c->p) : -1;
    // Another chip or channel is another instrument: stop what plays.
    // The DAC turned on or off moves channel 6 between FM and the samples.
    if (c->p.model != old_model || (int)c->kind != old_kind || new_fmk != old_fmk || dac_active(c) != old_dac) {
        if (old_fm || new_fmk >= 0) {
            drop_voices(c);
        } else {
            for (int i = 0; i < GF_CHIP_VOICES; ++i) {
                if (c->v[i].active) fade_out(&c->v[i]);
            }
        }
        for (int i = 0; i < GF_CHIP_VOICES; ++i) c->v[i].n.reg = lfsr_seed(c->p.model);
        c->held_n = 0;
    }
    if (new_fmk >= 0) {
        gf_chip_fm_select(c->fm, new_fmk);
        // A turned knob reaches the notes already playing.
        if (c->kind == KIND_FM) {
            for (int i = 0; i < GF_CHIP_VOICES; ++i) {
                if (c->v[i].active) gf_chip_fm_set_patch(c->fm, i, &c->p.fm, c->v[i].velf);
            }
        }
    }
    dac_apply(c);
    build_tables(c);
    rate_changed(c);
    c->poly_target = poly_headroom(c);
}

void gf_chip_set_sample_rate(gf_chip* c, float sample_rate) {
    if (!(sample_rate >= 8000.0f && sample_rate <= 192000.0f)) return;
    // Voices keep their pitch: only their steps per sample change.
    const double ratio = c->sr / sample_rate;
    c->sr = sample_rate;
    rate_changed(c);
    gf_chip_fm_set_rate(c->fm, sample_rate);
    for (int i = 0; i < GF_CHIP_VOICES; ++i) {
        c->v[i].inc *= ratio;
        c->v[i].noise_sps *= ratio;
    }
}

void gf_chip_reset(gf_chip* c) {
    for (int i = 0; i < GF_CHIP_VOICES; ++i) {
        voice* v = &c->v[i];
        v->active = v->fading = v->releasing = 0;
        v->g_tone = v->g_noise = v->g_tone_target = v->g_noise_target = 0.0f;
        v->o.pending = 0.0f;
        v->drum = NULL;
        v->fdrum = NULL;
        gf_chip_sid_voice_reset(&v->sv);
    }
    gf_chip_fm_reset(c->fm);
    dac_stop(c);
    c->held_n = 0;
    c->hp1_x = c->hp1_y = c->hp2_x = c->hp2_y = c->lp_y = c->dc_x = c->dc_y = 0.0f;
    c->klp_x1 = c->klp_x2 = c->klp_y1 = c->klp_y2 = 0.0f;
}

void gf_chip_note_on(gf_chip* c, int note, int velocity) {
    if (note < 0 || note > 127) return;
    if (velocity <= 0) {
        gf_chip_note_off(c, note);
        return;
    }
    const float velf = clampi(velocity, 1, 127) / 127.0f;
    if (c->kind == KIND_KIT) {
        hit_drum(c, note, velf);
        return;
    }
    if (!one_voice(c)) {
        start_voice(c, pick_voice(c), note, velf, 0);
        return;
    }
    // One voice: the newest key plays; the envelope restarts, as a tracker
    // retriggers its instrument.
    held_push(c, note);
    start_voice(c, &c->v[0], note, velf, 0);
}

void gf_chip_note_off(gf_chip* c, int note) {
    if (c->kind == KIND_KIT) return;
    if (!one_voice(c)) {
        for (int i = 0; i < GF_CHIP_VOICES; ++i) {
            voice* v = &c->v[i];
            if (v->active && !v->releasing && !v->fading && v->note == note) release_voice(c, v);
        }
        return;
    }
    held_remove(c, note);
    voice* v = &c->v[0];
    if (!v->active || v->releasing || v->note != note) return;
    // Back to the key still held, slurred, or let the note go.
    if (c->held_n > 0) start_voice(c, v, c->held[c->held_n - 1], v->velf, 1);
    else release_voice(c, v);
}

void gf_chip_all_notes_off(gf_chip* c) {
    for (int i = 0; i < GF_CHIP_VOICES; ++i) {
        voice* v = &c->v[i];
        if (!v->active) continue;
        if (v->drum) stop_voice(c, v);
        else release_voice(c, v);
    }
    c->held_n = 0;
}

void gf_chip_pitch_bend(gf_chip* c, float bend) {
    c->bend = bend < -1.0f ? -1.0f : (bend > 1.0f ? 1.0f : bend);
}

void gf_chip_set_tuning(gf_chip* c, const float* cents) {
    c->tuned = 0;
    for (int i = 0; i < 128; ++i) {
        c->tuning[i] = cents ? cents[i] : 0.0f;
        if (c->tuning[i] != 0.0f) c->tuned = 1;
    }
}

/// Opens or closes the tooth of rasping drum [v], and times the next one.
static void rasp_flip(gf_chip* c, voice* v) {
    v->rasp_open = !v->rasp_open;
    v->rasp_left += rasp_span(c, v);
    if (v->fdrum) {
        fm_rasp(c, v);
        return;
    }
    v->g_noise_target = v->rasp_open ? v->rasp_gain : 0.0f;
}

/// Samples until the next tooth of any rasping drum opens or closes; [cap]
/// if none comes sooner.
static int next_rasp(const gf_chip* c, int cap) {
    for (int i = 0; i < GF_CHIP_VOICES; ++i) {
        const voice* v = &c->v[i];
        if (!v->active || v->fading || voice_rasp_hz(c, v) <= 0.0f) continue;
        const int left = (int)ceil(v->rasp_left);
        if (left < cap) cap = left;
    }
    return cap;
}

/// Moves every rasping drum's clock on by [run] samples, flipping the teeth
/// that are due.
static void advance_rasp(gf_chip* c, int run) {
    for (int i = 0; i < GF_CHIP_VOICES; ++i) {
        voice* v = &c->v[i];
        if (!v->active || v->fading || voice_rasp_hz(c, v) <= 0.0f) continue;
        v->rasp_left -= run;
        while (v->rasp_left <= 0.0) rasp_flip(c, v);
    }
}

void gf_chip_process(gf_chip* c, float* out, int n) {
    int done = 0;
    while (done < n) {
        // Render up to the next frame (or the next guiro tooth), then run
        // it on the exact sample it falls on.
        int run = (int)ceil(c->frame_left);
        if (run > n - done) run = n - done;
        if (c->kind == KIND_KIT) run = next_rasp(c, run);
        if (run < 1) run = 1;
        render_span(c, out + done, run);
        if (c->kind == KIND_KIT) advance_rasp(c, run);
        c->frame_left -= run;
        done += run;
        if (c->frame_left <= 0.0) {
            frame(c);
            c->frame_left += c->frame_len;
        }
    }
}

// ─── 6. The FM chips ────────────────────────────────────────────────────────

/// The FM kit, keys 35 to 87 like [k_gm_kit]: a modulator into a carrier.
/// Columns: carrier from hz0 to hz1, its fall (ms), how long the key is
/// held (ms); modulator ratio, level, decay; carrier ratio, decay; feedback
/// (bite) and release, in gf_chip_fm_op's 0-1 units; then level, rasp and
/// opn_as_is (see [fm_drum]).
static const fm_drum k_fm_kit[GM_KIT_LAST - GM_KIT_FIRST + 1] = {
    //                          hz0   hz1  fall  len  mod: r  lvl   dec  car: r  dec  bite  rel
    [35 - GM_KIT_FIRST] = {130, 40, 35, 70, 1, 0.5f, 0.25f, 1, 0.55f, 0.0f, 0.35f},     // Bass drum 2
    [36 - GM_KIT_FIRST] = {150, 45, 30, 60, 1, 0.5f, 0.25f, 1, 0.5f, 0.0f, 0.3f},       // Kick
    [37 - GM_KIT_FIRST] = {420, 380, 10, 20, 3, 0.6f, 0.15f, 1, 0.2f, 0.3f, 0.1f},      // Side stick
    [38 - GM_KIT_FIRST] = {220, 170, 30, 60, 1, 0.9f, 0.35f, 1, 0.35f, 1.0f, 0.25f, 0.0f, 0.0f, 1},    // Snare
    [39 - GM_KIT_FIRST] = {300, 300, 1, 40, 7, 0.95f, 0.3f, 1, 0.3f, 1.0f, 0.2f},       // Clap
    [40 - GM_KIT_FIRST] = {250, 190, 25, 50, 1, 0.9f, 0.3f, 1, 0.3f, 1.0f, 0.2f, 0.0f, 0.0f, 1},       // Electric snare
    [41 - GM_KIT_FIRST] = {110, 66, 90, 120, 1, 0.35f, 0.4f, 1, 0.55f, 0.0f, 0.35f, 0.0f, 0.0f, 1},    // Low floor tom
    [42 - GM_KIT_FIRST] = {1100, 1100, 1, 25, 15, 1.0f, 0.12f, 9, 0.12f, 1.0f, 0.08f},  // Closed hat
    [43 - GM_KIT_FIRST] = {130, 78, 90, 120, 1, 0.35f, 0.4f, 1, 0.55f, 0.0f, 0.35f, 0.0f, 0.0f, 1},    // High floor tom
    [44 - GM_KIT_FIRST] = {1100, 1100, 1, 30, 15, 1.0f, 0.1f, 9, 0.1f, 1.0f, 0.08f},    // Pedal hat
    [45 - GM_KIT_FIRST] = {150, 90, 90, 120, 1, 0.35f, 0.4f, 1, 0.55f, 0.0f, 0.35f, 0.0f, 0.0f, 1},    // Low tom
    [46 - GM_KIT_FIRST] = {1100, 1100, 1, 220, 15, 1.0f, 0.5f, 9, 0.5f, 1.0f, 0.3f, 0.75f},  // Open hat
    [47 - GM_KIT_FIRST] = {175, 105, 90, 120, 1, 0.35f, 0.4f, 1, 0.55f, 0.0f, 0.35f, 0.0f, 0.0f, 1},   // Low-mid tom
    [48 - GM_KIT_FIRST] = {200, 120, 90, 120, 1, 0.35f, 0.4f, 1, 0.55f, 0.0f, 0.35f, 0.0f, 0.0f, 1},   // High-mid tom
    [49 - GM_KIT_FIRST] = {800, 800, 1, 450, 13, 0.9f, 0.85f, 7, 0.8f, 1.0f, 0.6f, 0.6f},     // Crash
    [50 - GM_KIT_FIRST] = {230, 138, 90, 120, 1, 0.35f, 0.4f, 1, 0.55f, 0.0f, 0.35f, 0.0f, 0.0f, 1},   // High tom
    [51 - GM_KIT_FIRST] = {1300, 1300, 1, 300, 11, 0.7f, 0.6f, 5, 0.6f, 0.7f, 0.5f, 0.8f},    // Ride
    [52 - GM_KIT_FIRST] = {600, 600, 1, 450, 11, 1.0f, 0.85f, 3, 0.8f, 1.0f, 0.6f, 0.55f},    // China
    [53 - GM_KIT_FIRST] = {1050, 1050, 1, 250, 7, 0.6f, 0.55f, 1, 0.65f, 0.2f, 0.55f, 0.75f},  // Ride bell
    [54 - GM_KIT_FIRST] = {2000, 2000, 1, 40, 15, 0.8f, 0.2f, 11, 0.2f, 1.0f, 0.1f},    // Tambourine
    [55 - GM_KIT_FIRST] = {1000, 1000, 1, 250, 13, 0.9f, 0.5f, 7, 0.5f, 1.0f, 0.4f, 0.8f},    // Splash
    [56 - GM_KIT_FIRST] = {540, 540, 1, 100, 5, 0.5f, 0.3f, 1, 0.25f, 0.0f, 0.02f},       // Cowbell
    [57 - GM_KIT_FIRST] = {700, 700, 1, 550, 13, 0.9f, 0.9f, 7, 0.85f, 1.0f, 0.65f, 0.6f},    // Crash 2
    [58 - GM_KIT_FIRST] = {500, 500, 1, 400, 13, 0.9f, 0.7f, 3, 0.7f, 1.0f, 0.5f},      // Vibraslap
    [59 - GM_KIT_FIRST] = {1150, 1150, 1, 280, 11, 0.7f, 0.6f, 5, 0.6f, 0.7f, 0.5f, 0.8f},    // Ride 2
    [60 - GM_KIT_FIRST] = {500, 450, 12, 110, 1, 0.3f, 0.2f, 1, 0.3f, 0.0f, 0.02f},      // High bongo
    [61 - GM_KIT_FIRST] = {390, 350, 12, 80, 1, 0.3f, 0.2f, 1, 0.22f, 0.0f, 0.02f},      // Low bongo
    [62 - GM_KIT_FIRST] = {520, 380, 8, 60, 1, 0.5f, 0.15f, 1, 0.18f, 0.0f, 0.02f},     // Muted conga
    [63 - GM_KIT_FIRST] = {330, 300, 20, 200, 1, 0.3f, 0.25f, 1, 0.32f, 0.0f, 0.02f, 0.0f, 0.0f, 1},     // Open conga
    [64 - GM_KIT_FIRST] = {230, 210, 20, 180, 1, 0.3f, 0.25f, 1, 0.3f, 0.0f, 0.02f, 0.0f, 0.0f, 1},     // Low conga
    [65 - GM_KIT_FIRST] = {430, 400, 10, 230, 3, 0.5f, 0.3f, 1, 0.35f, 0.3f, 0.02f},       // High timbale
    [66 - GM_KIT_FIRST] = {330, 300, 10, 210, 3, 0.5f, 0.3f, 1, 0.34f, 0.3f, 0.02f},      // Low timbale
    [67 - GM_KIT_FIRST] = {900, 900, 1, 90, 3, 0.45f, 0.4f, 1, 0.55f, 0.0f, 0.4f},      // High agogo
    [68 - GM_KIT_FIRST] = {680, 680, 1, 90, 3, 0.45f, 0.4f, 1, 0.55f, 0.0f, 0.4f},      // Low agogo
    [69 - GM_KIT_FIRST] = {3000, 3000, 1, 35, 15, 0.9f, 0.15f, 13, 0.15f, 1.0f, 0.1f},  // Cabasa
    [70 - GM_KIT_FIRST] = {3500, 3500, 1, 20, 15, 0.9f, 0.1f, 13, 0.1f, 1.0f, 0.08f},   // Maracas
    [71 - GM_KIT_FIRST] = {2300, 2300, 1, 100, 1, 0.0f, 0.0f, 1, 0.9f, 0.0f, 0.2f},     // Short whistle
    [72 - GM_KIT_FIRST] = {2300, 2300, 1, 450, 1, 0.0f, 0.0f, 1, 0.9f, 0.0f, 0.2f},     // Long whistle
    [73 - GM_KIT_FIRST] = {800, 800, 1, 120, 15, 1.0f, 0.3f, 5, 0.3f, 1.0f, 0.15f, 0.0f, 0.0f, 1},     // Short guiro
    [74 - GM_KIT_FIRST] = {1300, 1300, 1, 330, 15, 1.0f, 0.5f, 5, 0.5f, 1.0f, 0.2f, 0.0f, 70},  // Long guiro
    [75 - GM_KIT_FIRST] = {2500, 2500, 1, 30, 1, 0.0f, 0.0f, 1, 0.28f, 0.0f, 0.05f},    // Claves
    [76 - GM_KIT_FIRST] = {1750, 1650, 8, 20, 3, 0.3f, 0.15f, 1, 0.25f, 0.0f, 0.15f},   // High wood block
    [77 - GM_KIT_FIRST] = {1250, 1180, 8, 20, 3, 0.3f, 0.15f, 1, 0.3f, 0.0f, 0.15f},    // Low wood block
    [78 - GM_KIT_FIRST] = {520, 700, 40, 50, 1, 0.4f, 0.3f, 1, 0.4f, 0.0f, 0.25f, 0.0f, 0.0f, 1},      // Muted cuica
    [79 - GM_KIT_FIRST] = {260, 400, 90, 140, 1, 0.4f, 0.4f, 1, 0.6f, 0.0f, 0.4f},      // Open cuica
    [80 - GM_KIT_FIRST] = {3500, 3500, 1, 40, 1, 0.1f, 0.3f, 1, 0.4f, 0.0f, 0.2f},      // Muted triangle
    [81 - GM_KIT_FIRST] = {3500, 3500, 1, 400, 1, 0.1f, 0.6f, 1, 0.8f, 0.0f, 0.6f},     // Open triangle
    [82 - GM_KIT_FIRST] = {3000, 3000, 1, 30, 15, 0.9f, 0.15f, 13, 0.15f, 1.0f, 0.1f},  // Shaker
    [83 - GM_KIT_FIRST] = {2600, 2600, 1, 200, 11, 0.8f, 0.5f, 9, 0.5f, 1.0f, 0.4f},    // Jingle bell
    [84 - GM_KIT_FIRST] = {3200, 1700, 160, 350, 3, 0.4f, 0.6f, 1, 0.7f, 0.0f, 0.6f},   // Bell tree
    [85 - GM_KIT_FIRST] = {1500, 1450, 5, 12, 5, 0.6f, 0.1f, 1, 0.15f, 0.4f, 0.1f},     // Castanets
    [86 - GM_KIT_FIRST] = {95, 75, 40, 50, 1, 0.35f, 0.25f, 1, 0.5f, 0.0f, 0.25f},      // Muted surdo
    [87 - GM_KIT_FIRST] = {80, 50, 40, 110, 1, 0.35f, 0.3f, 1, 0.5f, 0.0f, 0.3f},      // Open surdo
};

/// The FM drum a General MIDI key plays, keyed like drum_for.
static const fm_drum* fm_drum_for(int key) {
    if (key >= GM_KIT_FIRST && key <= GM_KIT_LAST) return &k_fm_kit[key - GM_KIT_FIRST];
    return &k_fm_kit[(key < GM_KIT_FIRST ? 41 : 50) - GM_KIT_FIRST];
}

/// The YM2612 kit's decay knobs, as a share of the table's (see
/// fm_drum_patch).
#define FM_KIT_OPN_DECAY 0.75f
/// What the YM2612 kit adds to each modulator's level.
#define FM_KIT_OPN_MOD 0.2f

/// The patch of FM drum [d]: operator 1 modulating operator 2, the others
/// silent. On the YM2612 that is algorithm 4 (1 into 2, 3 into 4) with 3
/// and 4 at zero; on the YM3812, its FM connection.
static void fm_drum_patch(const gf_chip* c, const fm_drum* d, gf_chip_fm_patch* out) {
    memset(out, 0, sizeof(*out));
    out->alg = fm_kit_alg(c);
    out->bright = 0.5f;
    out->bite = d->bite;
    // The modulator lets go more slowly than the carrier: a modulator fed
    // back into noise turns back into a sine as it fades, and the carrier
    // left with a quiet one whistles a pure high note (a cymbal's tail).
    const float mod_release = d->release + MOD_RELEASE_LAG < 1.0f ? d->release + MOD_RELEASE_LAG : 1.0f;
    // The kit was tuned on the YM3812. With the same knobs, the YM2612's
    // decays ring about twice as long and its modulator is weaker, which
    // leaves its percussion without a strike: a shorter decay and a
    // stronger modulator bring it to the YM3812's measured envelope and
    // brightness.
    // Kept off the drums that sounded better without it, and off the whole
    // kit under the sampled drums, which plays its FM sounds unfiltered
    // (see render_span): there the stronger modulator only added treble.
    const int opn = c->p.model == GF_CHIP_YM2612 && !d->opn_as_is && !dac_active(c);
    const float decay_k = opn ? FM_KIT_OPN_DECAY : 1.0f;
    float mod_level = d->mod_level + (opn ? FM_KIT_OPN_MOD : 0.0f);
    if (mod_level > 1.0f) mod_level = 1.0f;
    const gf_chip_fm_op mod = {d->mod_ratio, mod_level, 0.0f, d->mod_decay * decay_k, 0.0f, mod_release, 0, 0, 0.0f, 0, 0};
    const float level = d->level > 0.0f ? d->level : 1.0f;
    const gf_chip_fm_op car = {d->car_ratio, level, 0.0f, d->car_decay * decay_k, 0.0f, d->release, 0, 0, 0.0f, 0, 0};
    out->op[0] = mod;
    out->op[1] = car;
}

/// Rewrites drum [v]'s patch with the fastest release, so the key off that
/// follows cuts it short: an open hat closed by the closed hat.
static void fm_choke(gf_chip* c, voice* v, int ch) {
    gf_chip_fm_patch cut;
    fm_drum_patch(c, v->fdrum, &cut);
    for (int k = 0; k < GF_CHIP_FM_OPS; ++k) cut.op[k].release = 0.0f;
    gf_chip_fm_set_patch(c->fm, ch, &cut, v->velf);
}

/// Mutes or unmutes rasping FM drum [v]'s carrier, at its tooth's edge: a
/// level of zero silences the operator at once, its envelope running on.
static void fm_rasp(gf_chip* c, voice* v) {
    gf_chip_fm_patch p;
    fm_drum_patch(c, v->fdrum, &p);
    if (!v->rasp_open) p.op[1].level = 0.0f;
    gf_chip_fm_set_patch(c->fm, voice_index(c, v), &p, v->velf);
}

/// Starts [v] on its FM channel: the patch (the drum's on the kit), the
/// pitch, then the key. A slurred note keeps its envelopes and only moves
/// its pitch.
static void fm_start(gf_chip* c, voice* v, int legato) {
    const int ch = voice_index(c, v);
    if (!legato) {
        if (c->kind == KIND_KIT) {
            gf_chip_fm_patch drum_patch;
            fm_drum_patch(c, v->fdrum, &drum_patch);
            gf_chip_fm_set_patch(c->fm, ch, &drum_patch, v->velf);
        } else {
            gf_chip_fm_set_patch(c->fm, ch, &c->p.fm, v->velf);
        }
    }
    fm_voice_frame(c, v);
    if (!legato) gf_chip_fm_key(c->fm, ch, 1);
}

/// An FM drum's frame: its carrier's pitch falls, its key lifts on time.
static void fm_kit_frame(gf_chip* c, voice* v, int ch) {
    const fm_drum* d = v->fdrum;
    const double t = v->kit_ms;
    const double ratio = pow(2.0, c->p.kit_pitch / 12.0);
    const double hz = (d->hz1 + (d->hz0 - d->hz1) * exp(-t / d->sweep_ms)) * ratio;
    v->hz = gf_chip_fm_set_hz(c->fm, ch, hz);
    v->kit_ms += 1000.0 / c->p.tick_hz;
    if (!v->releasing && t >= d->len_ms) {
        gf_chip_fm_key(c->fm, ch, 0);
        v->releasing = 1;
    }
}

/// An FM voice's frame: the arpeggio and the effects move the channel's
/// pitch register; the chip runs the envelopes. A released voice frees its
/// channel once the chip has let it fall silent.
static void fm_voice_frame(gf_chip* c, voice* v) {
    const int ch = voice_index(c, v);
    // A drum is over once its carriers are: its modulator, slower on
    // purpose (see MOD_RELEASE_LAG), is no longer heard.
    const int over = v->fdrum ? gf_chip_fm_carriers_silent(c->fm, ch, fm_kit_alg(c))
                              : gf_chip_fm_channel_silent(c->fm, ch);
    // On the YM2612 with its grain, a fading note or cymbal turns into the
    // DAC ladder's buzz, at its carrier's pitch: cut it once it does.
    if (v->releasing) gf_chip_fm_end_tail(c->fm, ch, v->fdrum ? fm_kit_alg(c) : c->p.fm.alg);
    if (v->releasing && over) {
        v->active = 0;
        v->releasing = 0;
        v->drum = NULL;
        v->fdrum = NULL;
        return;
    }
    if (c->kind == KIND_KIT) {
        if (v->fdrum) fm_kit_frame(c, v, ch);
        return;
    }
    const int key = frame_key(c, v);
    const double hz = pitch_hz(key_pitch(c, key) + frame_effects(c, v));
    // A sweep that runs the note out of the chip's range mutes it.
    if (c->p.sweep != 0.0f && (hz < 16.0 || hz > 12000.0)) v->silenced = 1;
    if (v->silenced) {
        v->hz = 0.0;
        if (!v->releasing) stop_voice(c, v);
        return;
    }
    v->hz = gf_chip_fm_set_hz(c->fm, ch, hz);
}

int gf_chip_debug_dac_playing(const gf_chip* c) { return gf_chip_dac_debug_playing(&c->dac); }

int gf_chip_debug_active_voices(const gf_chip* c) {
    int n = 0;
    for (int i = 0; i < GF_CHIP_VOICES; ++i) n += c->v[i].active;
    return n;
}

double gf_chip_debug_voice_hz(const gf_chip* c, int i) {
    if (i < 0 || i >= GF_CHIP_VOICES || !c->v[i].active) return 0.0;
    return c->v[i].hz;
}

// ─── 7. The 6581 ────────────────────────────────────────────────────────────

/// A 6581 voice's frame: the arpeggio and the effects move its pitch, the
/// PWM its pulse width. The envelope and the filter run at audio rate.
static void sid_frame(gf_chip* c, voice* v) {
    const int key = frame_key(c, v);
    const double t = v->frames / (double)c->p.tick_hz;
    const double hz = quantize(c, KIND_SID, pitch_hz(key_pitch(c, key) + frame_effects(c, v)));
    // A sweep that runs the note out of the chip's range mutes it.
    if (c->p.sweep != 0.0f && (hz < 16.0 || hz > 12000.0)) v->silenced = 1;
    v->hz = v->silenced ? 0.0 : hz;
    v->sid_pw = gf_chip_sid_pw_at(&c->p.sid, t);
    v->g_tone_target = VOICE_GAIN * v->velf;
}

/// Samples a 6581 voice renders between two steps of its fade gain.
#define SID_CHUNK 32

/// Adds [n] samples of 6581 voice [v] to [out]. The voice's gain glides
/// chunk by chunk, so a voice stopped or stolen fades instead of clicking;
/// a released voice frees itself once its envelope is silent.
static void render_sid_voice(gf_chip* c, voice* v, float* out, int n) {
    float tmp[SID_CHUNK];
    for (int done = 0; done < n; done += SID_CHUNK) {
        const int len = n - done < SID_CHUNK ? n - done : SID_CHUNK;
        memset(tmp, 0, sizeof(float) * (size_t)len);
        gf_chip_sid_render(&v->sv, &c->p.sid, v->hz, v->sid_pw, c->sr, 1.0f, tmp, len);
        for (int i = 0; i < len; ++i) {
            v->g_tone += (v->g_tone_target - v->g_tone) * c->smooth_k;
            out[done + i] += tmp[i] * v->g_tone;
        }
    }
    const int ended = v->releasing && gf_chip_sid_silent(&v->sv);
    if (ended || (v->fading && v->g_tone < 1e-5f)) {
        v->active = 0;
        v->fading = 0;
        v->releasing = 0;
    }
}
