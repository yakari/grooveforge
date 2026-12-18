// gf_chip_sid.c — One voice of the 6581: see gf_chip_sid.h.
//
// Layout of the code:
//   1. The envelope: the chip's rate table and its slowing counter.
//   2. The oscillator: the wave read from the phase, the events that make
//      it jump (wrap, pulse edge, the second oscillator's top bit and wrap),
//      each jump band-limited.
//   3. The noise register.
//   4. The filter and the render loop.

#include "gf_chip_sid.h"

#include <math.h>

#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif

/// The chip's clock on a PAL machine, Hz.
#define SID_CLOCK_HZ 985248.0

/// The noise register's value after a reset.
#define LFSR_RESET 0x7FFFF8u

/// The filter's coefficients are recomputed this often, in samples: often
/// enough for a 2 ms attack opening the filter, rarely enough to stay cheap.
#define COEF_EVERY 16

/// Combined waves come out of the chip quieter than single ones: much
/// quieter on the 6581, a little on the 8580.
#define COMBINED_6581 0.6f
#define COMBINED_8580 0.9f

/// Envelope stages.
enum { ENV_ATTACK = 0, ENV_DECAY, ENV_RELEASE };

// ─── 1. The envelope ────────────────────────────────────────────────────────

/// Chip clock cycles per envelope step, for each of the sixteen rates. An
/// attack climbs 255 steps (2 ms to 8 s); a decay or a release falls as
/// many, slowed down the lower it gets (see exp_period), which makes it
/// last about three times longer (6 ms to 24 s).
static const int k_rate_period[16] = {
    9, 32, 63, 95, 149, 220, 267, 313, 392, 977, 1954, 3126, 3907, 11720, 19532, 31251
};

/// How many rate steps a decay or release step takes at counter level
/// [env]: the chip's piecewise approximation of an exponential fall.
static int exp_period(int env) {
    if (env > 93) return 1;
    if (env > 54) return 2;
    if (env > 26) return 4;
    if (env > 14) return 8;
    if (env > 6) return 16;
    return 30;
}

/// The rate the envelope steps at in its current stage.
static int stage_period(const gf_chip_sid_voice* v, const gf_chip_sid_patch* p) {
    const int r = v->state == ENV_ATTACK ? p->attack : (v->state == ENV_DECAY ? p->decay : p->release);
    return k_rate_period[r < 0 ? 0 : (r > 15 ? 15 : r)];
}

/// One step of the envelope: up in the attack, down (slowing) in the decay
/// until the sustain level, down in the release until silence.
static void env_tick(gf_chip_sid_voice* v, const gf_chip_sid_patch* p) {
    if (v->state == ENV_ATTACK) {
        if (++v->env >= 255) {
            v->env = 255;
            v->state = ENV_DECAY;
            v->exp_cnt = 0;
        }
        return;
    }
    // The sustain level: sixteen steps of 17, so 15 is the very top.
    const int floor_lvl = v->state == ENV_DECAY ? (p->sustain & 15) * 17 : 0;
    if (v->env <= floor_lvl) return;
    if (++v->exp_cnt < exp_period(v->env)) return;
    v->exp_cnt = 0;
    v->env--;
}

/// Runs the envelope over one sample: [cycles] of the chip's clock.
static void env_run(gf_chip_sid_voice* v, const gf_chip_sid_patch* p, double cycles) {
    v->rate_acc += cycles;
    for (int guard = 0; guard < 64; ++guard) {
        const int period = stage_period(v, p);
        if (v->rate_acc < period) return;
        v->rate_acc -= period;
        env_tick(v, p);
    }
    v->rate_acc = 0.0;  // a rate far faster than the sample rate: caught up
}

// ─── 2. The oscillator ──────────────────────────────────────────────────────

/// The noise register's output as the chip's top eight wave bits read it.
static int noise8(uint32_t r) {
    return (int)(((r >> 13) & 0x80) | ((r >> 12) & 0x40) | ((r >> 9) & 0x20) | ((r >> 7) & 0x10) |
                 ((r >> 6) & 0x08) | ((r >> 3) & 0x04) | ((r >> 1) & 0x02) | (r & 0x01));
}

/// The wave's value, -1..1, at phase [pc] with the pulse high or not ([hi])
/// and the second oscillator's top bit [msbm]. Noise alone gives 0 here:
/// it is added box-filtered by the render loop.
static float wave_value(const gf_chip_sid_voice* v, const gf_chip_sid_patch* p, double pc, int hi, int msbm) {
    const int w = p->waves & 15;
    if (w == 0 || w == GF_CHIP_SID_NOISE) return 0.0f;
    // The triangle is the saw folded on the phase's top bit; ring
    // modulation folds it on that bit XOR the second oscillator's.
    const int msbc = pc >= 0.5;
    const double f = 2.0 * pc - msbc;  // 0..1 within each half, 1 at the end
    const double tri = (msbc ^ (p->ring ? msbm : 0)) ? 1.0 - f : f;
    if (w == GF_CHIP_SID_TRI) return (float)(2.0 * tri - 1.0);
    if (w == GF_CHIP_SID_SAW) return (float)(2.0 * pc - 1.0);
    if (w == GF_CHIP_SID_PULSE) return hi ? 1.0f : -1.0f;
    // Several waves: the chip ANDs their twelve bits together.
    int bits = 0xFFF;
    if (w & GF_CHIP_SID_TRI) bits &= (int)(tri * 4095.0 + 0.5);
    if (w & GF_CHIP_SID_SAW) bits &= (int)(pc * 4095.0 + 0.5);
    if (w & GF_CHIP_SID_PULSE) bits &= hi ? 0xFFF : 0;
    if (w & GF_CHIP_SID_NOISE) bits &= noise8(v->lfsr) << 4;
    const float scale = p->model8580 ? COMBINED_8580 : COMBINED_6581;
    return (bits / 2047.5f - 1.0f) * scale;
}

/// Two-sample polynomial BLEP, as in gf_chip.c: a jump of [d] that happened
/// [x] samples before the end of this sample. The sample held back gets
/// +d/2·x², the new one −d/2·(1−x)².
static void blep(gf_chip_sid_voice* v, float* now, float d, double x) {
    v->pending += 0.5f * d * (float)(x * x);
    *now -= 0.5f * d * (float)((1.0 - x) * (1.0 - x));
}

/// The events that make the wave jump within a sample.
enum { EV_NONE = 0, EV_WRAP, EV_PULSE, EV_MOD_HALF, EV_MOD_WRAP };

/// Moves the oscillators through one sample, handling each event on the
/// way in time order and band-limiting the jump it makes. [fc] and [fm] are
/// cycles per sample of the heard and of the second oscillator (0 = off).
/// Returns the correction for the new sample.
static float osc_advance(gf_chip_sid_voice* v, const gf_chip_sid_patch* p, double fc, double fm, float pw) {
    float corr = 0.0f;
    double t = 0.0;
    for (int guard = 0; guard < 8; ++guard) {
        const double rem = 1.0 - t;
        double dt = rem;
        int ev = EV_NONE;
        // The next event: whichever comes first.
        double d = (1.0 - v->pc) / fc;
        if (d < dt) { dt = d; ev = EV_WRAP; }
        if (v->hi) {
            d = (pw - v->pc) / fc;
            if (d < dt) { dt = d; ev = EV_PULSE; }
        }
        if (fm > 0.0) {
            if (v->pm < 0.5) {
                d = (0.5 - v->pm) / fm;
                if (d < dt) { dt = d; ev = EV_MOD_HALF; }
            }
            d = (1.0 - v->pm) / fm;
            if (d < dt) { dt = d; ev = EV_MOD_WRAP; }
        }
        if (dt < 0.0) dt = 0.0;
        v->pc += fc * dt;
        v->pm += fm * dt;
        t += dt;
        if (ev == EV_NONE) break;

        // The value just before the event, the event, the value after.
        const int msbm = v->pm >= 0.5 && ev != EV_MOD_HALF;
        const float before = wave_value(v, p, ev == EV_WRAP ? 1.0 : v->pc, v->hi, ev == EV_MOD_WRAP ? 1 : msbm);
        switch (ev) {
        case EV_WRAP: v->pc = 0.0; v->hi = 1; break;
        case EV_PULSE: v->pc = pw; v->hi = 0; break;
        case EV_MOD_HALF: v->pm = 0.5; break;
        default:
            v->pm = 0.0;
            // Sync: the heard wave restarts with the second oscillator.
            if (p->sync) { v->pc = 0.0; v->hi = 1; }
            break;
        }
        const float after = wave_value(v, p, v->pc, v->hi, v->pm >= 0.5);
        if (after != before) blep(v, &corr, after - before, 1.0 - t);
    }
    return corr;
}

// ─── 3. The noise ───────────────────────────────────────────────────────────

/// One shift of the 23-bit register: taps 22 and 17.
static void lfsr_shift(gf_chip_sid_voice* v) {
    const uint32_t r = v->lfsr;
    const uint32_t fb = ((r >> 22) ^ (r >> 17)) & 1u;
    v->lfsr = ((r << 1) | fb) & 0x7FFFFFu;
    v->nout = noise8(v->lfsr) / 127.5f - 1.0f;
}

/// Runs the noise over one sample, [sps] shifts per sample, and returns
/// its average over the sample: the shifts the sample rate cannot carry
/// are filtered out.
static float noise_run(gf_chip_sid_voice* v, double sps) {
    if (sps <= 0.0) return 0.0f;
    double remain = 1.0, acc = 0.0;
    double t = (1.0 - v->npos) / sps;
    for (int guard = 0; t < remain && guard < 1024; ++guard) {
        acc += v->nout * t;
        remain -= t;
        lfsr_shift(v);
        v->npos = 0.0;
        t = 1.0 / sps;
    }
    acc += v->nout * remain;
    v->npos += remain * sps;
    return (float)acc;
}

// ─── 4. The filter and the render loop ──────────────────────────────────────

/// Zero for a filter state decayed below hearing, which would otherwise
/// sink into slow denormal numbers.
static float settle(float x) { return fabsf(x) < 1e-15f ? 0.0f : x; }

/// Recomputes the filter for this envelope level: its cutoff, moved by the
/// envelope, and its resonance. A topology-preserving state-variable filter
/// (Zavalishin, "The Art of VA Filter Design"): stable at any cutoff.
static void filter_coefs(gf_chip_sid_voice* v, const gf_chip_sid_patch* p, float sr) {
    const float lvl = v->env / 255.0f;
    // The cutoff on its log scale (0-1 = 30 Hz to 12 kHz, 8.6 octaves);
    // the envelope moves it up to 0.58 of the scale, five octaves.
    float cut = p->cutoff + p->filter_env * 0.58f * lvl;
    cut = cut < 0.0f ? 0.0f : (cut > 1.0f ? 1.0f : cut);
    float hz = 30.0f * powf(400.0f, cut);
    if (hz > 0.45f * sr) hz = 0.45f * sr;
    // Q from 0.7 (no resonance) to 5.7.
    const float q = 0.707f * powf(8.0f, p->resonance);
    const float g = tanf((float)M_PI * hz / sr);
    v->k = 1.0f / q;
    v->a1 = 1.0f / (1.0f + g * (g + v->k));
    v->a2 = g * v->a1;
    v->a3 = g * v->a2;
}

/// One sample through the filter: the types chosen, added. Band pass has a
/// peak of 1, so all three together let everything through.
static float filter_run(gf_chip_sid_voice* v, const gf_chip_sid_patch* p, float x) {
    const float v3 = x - v->ic2;
    const float v1 = v->a1 * v->ic1 + v->a2 * v3;
    const float v2 = v->ic2 + v->a2 * v->ic1 + v->a3 * v3;
    v->ic1 = settle(2.0f * v1 - v->ic1);
    v->ic2 = settle(2.0f * v2 - v->ic2);
    float y = 0.0f;
    if (p->filter & GF_CHIP_SID_LP) y += v2;
    if (p->filter & GF_CHIP_SID_BP) y += v->k * v1;
    if (p->filter & GF_CHIP_SID_HP) y += x - v->k * v1 - v2;
    // The 6581's filter saturates, more as the resonance rises.
    if (!p->model8580) {
        const float drive = 1.0f + 1.5f * p->resonance;
        y = tanhf(drive * y) / drive;
    }
    return y;
}

void gf_chip_sid_voice_reset(gf_chip_sid_voice* v) {
    v->pc = v->pm = 0.0;
    v->hi = 1;
    v->pending = 0.0f;
    v->lfsr = LFSR_RESET;
    v->npos = 0.0;
    v->nout = noise8(LFSR_RESET) / 127.5f - 1.0f;
    v->gate = 0;
    v->state = ENV_RELEASE;
    v->env = 0;
    v->rate_acc = 0.0;
    v->exp_cnt = 0;
    v->ic1 = v->ic2 = 0.0f;
    v->a1 = v->a2 = v->a3 = 0.0f;
    v->k = 1.0f;
    v->coef_left = 0;
}

void gf_chip_sid_gate(gf_chip_sid_voice* v, int on) {
    v->gate = on ? 1 : 0;
    v->state = on ? ENV_ATTACK : ENV_RELEASE;
    v->exp_cnt = 0;
}

int gf_chip_sid_silent(const gf_chip_sid_voice* v) { return !v->gate && v->env == 0; }

float gf_chip_sid_level(const gf_chip_sid_voice* v) { return v->env / 255.0f; }

float gf_chip_sid_pw_at(const gf_chip_sid_patch* p, double t) {
    const double hz = 0.1 * pow(80.0, p->pwm_rate);
    float pw = p->pw + p->pwm_depth * 0.4f * (float)sin(2.0 * M_PI * hz * t);
    return pw < 0.03f ? 0.03f : (pw > 0.97f ? 0.97f : pw);
}

double gf_chip_sid_quantize(double hz) {
    // f = register · clock / 2^24, the register sixteen bits wide.
    const double reg = floor(hz * 16777216.0 / SID_CLOCK_HZ + 0.5);
    if (reg < 1.0 || reg > 65535.0) return hz;
    return reg * SID_CLOCK_HZ / 16777216.0;
}

void gf_chip_sid_render(gf_chip_sid_voice* v, const gf_chip_sid_patch* p, double hz, float pw,
                        float sr, float gain, float* out, int n) {
    // Which oscillator plays the note: with sync the second one does, and
    // the heard one runs the distance higher.
    const double ratio = pow(2.0, (p->semis < 0 ? 0 : (p->semis > 24 ? 24 : p->semis)) / 12.0);
    const int mod = p->sync || p->ring;
    double fc = (p->sync ? hz * ratio : hz) / sr;
    double fm = mod ? (p->sync ? hz : hz * ratio) / sr : 0.0;
    // At or above half the sample rate a wave cannot be played.
    const int audible = hz > 0.0 && fc < 0.5 && fm < 0.5;
    if (!audible) fc = fm = 0.0;
    const double cycles = SID_CLOCK_HZ / sr;
    const int noise_alone = (p->waves & 15) == GF_CHIP_SID_NOISE;
    const int noise_on = (p->waves & GF_CHIP_SID_NOISE) != 0;
    // The noise shifts on bit 19 of the 24-bit phase: sixteen times a period.
    const double sps = audible ? 16.0 * fc : 0.0;

    // A pulse width moved across the phase since the last frame flips the
    // pulse at once: band-limit that jump too.
    float corr0 = 0.0f;
    if (audible && v->hi != (v->pc < pw)) {
        const float before = wave_value(v, p, v->pc, v->hi, v->pm >= 0.5);
        v->hi = v->pc < pw;
        const float after = wave_value(v, p, v->pc, v->hi, v->pm >= 0.5);
        blep(v, &corr0, after - before, 1.0);
    }

    for (int i = 0; i < n; ++i) {
        env_run(v, p, cycles);
        float now = 0.0f;
        if (audible) {
            now = osc_advance(v, p, fc, fm, pw) + corr0;
            corr0 = 0.0f;
            now += wave_value(v, p, v->pc, v->hi, v->pm >= 0.5);
        }
        // The noise: alone, filtered over the sample; mixed with other
        // waves, its register moves on and wave_value reads it raw.
        if (noise_on) {
            const float nz = noise_run(v, sps);
            if (noise_alone) now += nz;
        }
        const float s = v->pending;
        v->pending = now;

        float x = s * (v->env / 255.0f);
        if (p->filter) {
            if (--v->coef_left <= 0) {
                filter_coefs(v, p, sr);
                v->coef_left = COEF_EVERY;
            }
            x = filter_run(v, p, x);
        }
        out[i] += x * gain;
    }
}
