// gf_chip_dac.c — The YM2612's sampled drums: see gf_chip_dac.h.
//
// Layout of the code:
//   1. Synthesis helpers: noise, filters, the metal cluster.
//   2. The drums, one function each, shaped by a kit's settings.
//   3. The three kits and the static pool they are made into.
//   4. The General MIDI key map.
//   5. The player: software mixer and DAC clock.

#include "gf_chip_dac.h"

#include <math.h>
#include <string.h>

#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif

#define SRC ((double)GF_CHIP_DAC_SOURCE_HZ)

// ─── 1. Synthesis helpers ───────────────────────────────────────────────────

/// A repeatable noise: the same kits on every run and every machine.
typedef struct { unsigned int s; } rng;

/// Next noise value, -1..1.
static double noise(rng* r) {
    r->s = r->s * 1664525u + 1013904223u;
    return (double)(r->s >> 8) / 8388608.0 - 1.0;
}

/// A second-order filter (RBJ's cookbook), run one sample at a time.
typedef struct { double b0, b1, b2, a1, a2, x1, x2, y1, y2; } biquad;

/// A band-pass at [hz] of quality [q], peak gain 1.
static biquad band_pass(double hz, double q) {
    const double w = 2.0 * M_PI * hz / SRC, al = sin(w) / (2.0 * q), a0 = 1.0 + al;
    biquad f = {al / a0, 0.0, -al / a0, -2.0 * cos(w) / a0, (1.0 - al) / a0, 0, 0, 0, 0};
    return f;
}

/// A high-pass at [hz] of quality [q].
static biquad high_pass(double hz, double q) {
    const double w = 2.0 * M_PI * hz / SRC, al = sin(w) / (2.0 * q), c = cos(w), a0 = 1.0 + al;
    biquad f = {(1.0 + c) / 2.0 / a0, -(1.0 + c) / a0, (1.0 + c) / 2.0 / a0, -2.0 * c / a0, (1.0 - al) / a0, 0, 0, 0, 0};
    return f;
}

static double run(biquad* f, double x) {
    const double y = f->b0 * x + f->b1 * f->x1 + f->b2 * f->x2 - f->a1 * f->y1 - f->a2 * f->y2;
    f->x2 = f->x1; f->x1 = x;
    f->y2 = f->y1; f->y1 = y;
    return y;
}

/// Soft saturation of [x] by [drive] (1 = none), keeping full scale at 1.
static double saturate(double x, double drive) {
    if (drive <= 1.0) return x;
    return tanh(drive * x) / tanh(drive);
}

/// The metal of hats and cymbals: six square waves at inharmonic ratios,
/// the classic drum machine's trick, scaled by [scale].
static double cluster(double t, double scale) {
    static const double hz[6] = {205.3, 304.4, 369.6, 522.7, 540.0, 800.0};
    double sum = 0.0;
    for (int k = 0; k < 6; ++k) {
        const double ph = t * hz[k] * scale;
        sum += (ph - floor(ph)) < 0.5 ? 1.0 : -1.0;
    }
    return sum / 6.0;
}

// ─── 2. The drums ───────────────────────────────────────────────────────────

/// What sets one kit apart from another.
typedef struct {
    double kick_hz0, kick_hz1, kick_sweep_ms, kick_ms, kick_click, kick_drive;
    double snare_hz, snare_tone_ms, snare_noise_ms, snare_noise_hz, snare_noise, snare_drive;
    double clap_hz, clap_ms;
    double tom_hz0, tom_hz1, tom_ms, tom_drive;
    double hat_hz, hat_closed_ms, hat_open_ms, metal_scale;
    double crash_ms, ride_ms;
} kit_shape;

/// A tone whose pitch falls from hz0 to hz1, fading over [ms]: kicks and
/// toms. A click of noise marks the attack.
static void drum_tone(double* out, int n, double hz0, double hz1, double sweep_ms, double ms,
                      double click, double drive, rng* r) {
    double ph = 0.0;
    biquad hp = high_pass(1500.0, 0.7);
    for (int i = 0; i < n; ++i) {
        const double t = i / SRC * 1000.0;
        const double hz = hz1 + (hz0 - hz1) * exp(-t / sweep_ms);
        ph += hz / SRC;
        const double body = sin(2.0 * M_PI * ph) * exp(-t / ms);
        const double tick = run(&hp, noise(r)) * click * exp(-t / 2.5);
        out[i] = saturate(body + tick, drive);
    }
}

/// A snare: two tones of the drum's shell and the wires' noise through a
/// band-pass.
static void snare(double* out, int n, const kit_shape* k, double bright, rng* r) {
    biquad bp = band_pass(k->snare_noise_hz * bright, 0.9);
    biquad hp = high_pass(600.0 * bright, 0.7);
    for (int i = 0; i < n; ++i) {
        const double t = i / SRC * 1000.0;
        const double hz = k->snare_hz * bright;
        const double tone = (sin(2.0 * M_PI * hz * i / SRC) + 0.5 * sin(2.0 * M_PI * hz * 1.72 * i / SRC)) * exp(-t / k->snare_tone_ms);
        const double wires = run(&hp, run(&bp, noise(r)) * 2.5) * exp(-t / (k->snare_noise_ms / bright));
        out[i] = saturate(0.55 * tone * (1.0 - k->snare_noise) + wires * k->snare_noise * 1.6, k->snare_drive);
    }
}

/// A side stick: a short knock, wood and a little noise.
static void side_stick(double* out, int n, rng* r) {
    biquad bp = band_pass(2600.0, 1.5);
    for (int i = 0; i < n; ++i) {
        const double t = i / SRC * 1000.0;
        out[i] = (sin(2.0 * M_PI * 430.0 * i / SRC) * 0.8 + run(&bp, noise(r)) * 2.0) * exp(-t / 14.0);
    }
}

/// A clap: three quick bursts of band-passed noise, then the room's tail.
static void clap(double* out, int n, const kit_shape* k, rng* r) {
    biquad bp = band_pass(k->clap_hz, 1.3);
    for (int i = 0; i < n; ++i) {
        const double t = i / SRC * 1000.0;
        double env = 0.0;
        for (int b = 0; b < 3; ++b) {
            const double tb = t - b * 9.0;
            if (tb >= 0.0) env += exp(-tb / 2.5);
        }
        if (t >= 22.0) env += 0.8 * exp(-(t - 22.0) / k->clap_ms);
        out[i] = run(&bp, noise(r)) * 3.0 * env;
    }
}

/// A hi-hat or a cymbal: the metal cluster and noise, high-passed, fading
/// over [ms] after an attack of [attack_ms].
static void metal(double* out, int n, double hp_hz, double scale, double noise_mix, double ms,
                  double attack_ms, rng* r) {
    biquad hp1 = high_pass(hp_hz, 0.8), hp2 = high_pass(hp_hz * 0.8, 0.7);
    for (int i = 0; i < n; ++i) {
        const double t = i / SRC * 1000.0;
        const double src = cluster(t / 1000.0, scale) * (1.0 - noise_mix) + noise(r) * noise_mix;
        const double rise = attack_ms > 0.0 && t < attack_ms ? t / attack_ms : 1.0;
        out[i] = run(&hp2, run(&hp1, src)) * rise * exp(-t / ms);
    }
}

/// A ride: the cluster rung lower and longer, with a bell-like ping.
static void ride(double* out, int n, const kit_shape* k, rng* r) {
    metal(out, n, 4200.0, k->metal_scale * 0.9, 0.25, k->ride_ms, 0.0, r);
    for (int i = 0; i < n; ++i) {
        const double t = i / SRC * 1000.0;
        out[i] += 0.25 * sin(2.0 * M_PI * 2650.0 * i / SRC) * exp(-t / (k->ride_ms * 0.6));
    }
}

// ─── 3. The kits ────────────────────────────────────────────────────────────

/// Rock: a tight acoustic-style kit. Electro: the long boom and crisp metal
/// of a drum machine. Heavy: everything driven hard, darker and bigger.
static const kit_shape k_kits[GF_CHIP_DAC_KITS] = {
    // kick: hz0 hz1 sweep ms click drive | snare: hz tone noise noise_hz mix drive
    // clap: hz ms | tom: hz0 hz1 ms drive | hat: hz closed open metal | crash ride
    {160, 55, 30, 170, 0.35, 1.3, 190, 70, 150, 3600, 0.6, 1.4, 1300, 110, 160, 95, 150, 1.2,
     7500, 32, 230, 1.0, 520, 600},
    {120, 46, 45, 330, 0.08, 1.0, 180, 45, 190, 5000, 0.7, 1.0, 1150, 160, 190, 145, 165, 1.0,
     8800, 26, 260, 1.35, 600, 560},
    {210, 48, 28, 210, 0.55, 3.2, 160, 85, 230, 2600, 0.65, 2.6, 950, 150, 130, 70, 205, 2.0,
     6200, 40, 300, 0.85, 700, 700},
};

/// Each sound's length, ms: every kit's fits in it.
static const int k_len_ms[GF_CHIP_DAC_SOUND_COUNT] = {
    600, 400, 300, 90, 420, 600, 120, 700, 1800, 1500,
};

/// Each sound's peak, of full scale: hats and cymbals sit under the kick and
/// snare, as a drummer plays them.
static const double k_peak[GF_CHIP_DAC_SOUND_COUNT] = {
    1.0, 0.95, 0.9, 0.6, 0.85, 0.95, 0.5, 0.5, 0.45, 0.42,
};

/// Points in one kit.
#define KIT_POINTS (600 + 400 + 300 + 90 + 420 + 600 + 120 + 700 + 1800 + 1500) * GF_CHIP_DAC_SOURCE_HZ / 1000

/// The kits: one static pool, filled once.
static signed char g_pool[GF_CHIP_DAC_KITS][KIT_POINTS];
static gf_chip_dac_sample g_samples[GF_CHIP_DAC_KITS][GF_CHIP_DAC_SOUND_COUNT];
static int g_built = 0;

/// The working buffer a drum is drawn into, the longest drum's size.
static double g_scratch[1800 * GF_CHIP_DAC_SOURCE_HZ / 1000];

/// Draws sound [s] of kit [k] into [out] (n points).
static void draw(int kit, int s, double* out, int n) {
    const kit_shape* k = &k_kits[kit];
    rng r = {0x5EEDu + (unsigned)(kit * 977 + s * 131)};
    switch (s) {
    case GF_CHIP_DAC_KICK:
        drum_tone(out, n, k->kick_hz0, k->kick_hz1, k->kick_sweep_ms, k->kick_ms, k->kick_click, k->kick_drive, &r);
        break;
    case GF_CHIP_DAC_SNARE: snare(out, n, k, 1.0, &r); break;
    case GF_CHIP_DAC_SNARE2: snare(out, n, k, 1.35, &r); break;
    case GF_CHIP_DAC_SIDE: side_stick(out, n, &r); break;
    case GF_CHIP_DAC_CLAP: clap(out, n, k, &r); break;
    case GF_CHIP_DAC_TOM:
        // A firm click and extra drive: the low toms play slowed down,
        // which softens their attack.
        drum_tone(out, n, k->tom_hz0, k->tom_hz1, 60.0, k->tom_ms, 0.4, k->tom_drive * 1.6, &r);
        break;
    case GF_CHIP_DAC_HAT_CLOSED: metal(out, n, k->hat_hz, k->metal_scale, 0.35, k->hat_closed_ms, 0.0, &r); break;
    case GF_CHIP_DAC_HAT_OPEN: metal(out, n, k->hat_hz, k->metal_scale, 0.35, k->hat_open_ms, 0.0, &r); break;
    case GF_CHIP_DAC_CRASH: metal(out, n, 3500.0, k->metal_scale * 1.3, 0.6, k->crash_ms, 3.0, &r); break;
    default: ride(out, n, k, &r); break;
    }
}

/// Brings [x] to [peak] of full scale, fades its last 15 ms to silence (no
/// click at its end) and stores it as signed 8-bit points.
static void quantise(const double* x, int n, double peak, signed char* out) {
    double top = 1e-9;
    for (int i = 0; i < n; ++i) top = fmax(top, fabs(x[i]));
    const int fade = (int)(0.015 * SRC);
    for (int i = 0; i < n; ++i) {
        double v = x[i] / top * peak;
        if (i > n - fade) v *= (double)(n - i) / fade;
        const long q = lround(v * 127.0);
        out[i] = (signed char)(q > 127 ? 127 : (q < -128 ? -128 : q));
    }
}

void gf_chip_dac_build(void) {
    // Called from gf_chip_create, which the hosts run on one thread; the
    // kits come out the same every time, so a second build would only
    // write the same bytes again.
    if (g_built) return;
    for (int kit = 0; kit < GF_CHIP_DAC_KITS; ++kit) {
        signed char* at = g_pool[kit];
        for (int s = 0; s < GF_CHIP_DAC_SOUND_COUNT; ++s) {
            const int n = k_len_ms[s] * GF_CHIP_DAC_SOURCE_HZ / 1000;
            draw(kit, s, g_scratch, n);
            quantise(g_scratch, n, k_peak[s], at);
            g_samples[kit][s].data = at;
            g_samples[kit][s].len = n;
            at += n;
        }
    }
    g_built = 1;
}

gf_chip_dac_sample gf_chip_dac_sample_of(int kit, int sound) {
    kit = kit < 0 ? 0 : (kit >= GF_CHIP_DAC_KITS ? GF_CHIP_DAC_KITS - 1 : kit);
    sound = sound < 0 ? 0 : (sound >= GF_CHIP_DAC_SOUND_COUNT ? GF_CHIP_DAC_SOUND_COUNT - 1 : sound);
    return g_samples[kit][sound];
}

// ─── 4. The key map ─────────────────────────────────────────────────────────

int gf_chip_dac_key(int key, gf_chip_dac_hit* out) {
    // Toms: the six General MIDI toms, a few semitones apart, low to high.
    static const int toms[6] = {41, 43, 45, 47, 48, 50};
    static const float tom_speed[6] = {0.63f, 0.71f, 0.79f, 0.89f, 1.0f, 1.12f};
    gf_chip_dac_hit h = {GF_CHIP_DAC_KICK, 1.0f, 1.0f, 0};
    for (int i = 0; i < 6; ++i) {
        if (key != toms[i]) continue;
        h.sound = GF_CHIP_DAC_TOM;
        h.speed = tom_speed[i];
        *out = h;
        return 1;
    }
    switch (key) {
    case 35: h.speed = 0.9f; break;                               // Bass drum 2
    case 36: break;                                               // Kick
    case 37: h.sound = GF_CHIP_DAC_SIDE; break;
    case 38: h.sound = GF_CHIP_DAC_SNARE; break;
    case 39: h.sound = GF_CHIP_DAC_CLAP; break;
    case 40: h.sound = GF_CHIP_DAC_SNARE2; break;
    case 42: h.sound = GF_CHIP_DAC_HAT_CLOSED; h.choke = 1; break;
    case 44: h.sound = GF_CHIP_DAC_HAT_CLOSED; h.speed = 0.9f; h.gain = 0.7f; h.choke = 1; break;  // Pedal hat
    case 46: h.sound = GF_CHIP_DAC_HAT_OPEN; h.choke = 1; break;
    case 49: h.sound = GF_CHIP_DAC_CRASH; break;
    case 57: h.sound = GF_CHIP_DAC_CRASH; h.speed = 0.9f; break;  // Crash 2
    case 52: h.sound = GF_CHIP_DAC_CRASH; h.speed = 0.8f; h.gain = 0.85f; break;  // China
    case 55: h.sound = GF_CHIP_DAC_CRASH; h.speed = 1.3f; h.gain = 0.75f; break;  // Splash
    case 51: h.sound = GF_CHIP_DAC_RIDE; break;
    case 59: h.sound = GF_CHIP_DAC_RIDE; h.speed = 0.94f; break;  // Ride 2
    default: return 0;
    }
    *out = h;
    return 1;
}

// ─── 5. The player ──────────────────────────────────────────────────────────

void gf_chip_dac_player_reset(gf_chip_dac_player* p) {
    memset(p, 0, sizeof(*p));
    p->voices = 1;
    p->rate = 13000.0;
}

void gf_chip_dac_player_set(gf_chip_dac_player* p, int voices, double rate) {
    p->voices = voices < 1 ? 1 : (voices > GF_CHIP_DAC_VOICES ? GF_CHIP_DAC_VOICES : voices);
    p->rate = rate < 4000.0 ? 4000.0 : (rate > SRC ? SRC : rate);
}

/// The voice a new hit takes: with one voice, the only one (the old sample
/// is cut, as the early drivers did); otherwise a free one, else the oldest.
static gf_chip_dac_voice* pick(gf_chip_dac_player* p) {
    if (p->voices <= 1) return &p->v[0];
    gf_chip_dac_voice* best = &p->v[0];
    for (int i = 0; i < p->voices; ++i) {
        if (!p->v[i].data) return &p->v[i];
        if (p->v[i].age < best->age) best = &p->v[i];
    }
    return best;
}

void gf_chip_dac_play(gf_chip_dac_player* p, gf_chip_dac_sample s, float speed, float gain, int choke) {
    if (!s.data || s.len <= 0) return;
    if (choke) {
        for (int i = 0; i < GF_CHIP_DAC_VOICES; ++i) {
            if (p->v[i].data && p->v[i].choke == choke) p->v[i].data = NULL;
        }
    }
    gf_chip_dac_voice* v = pick(p);
    v->data = s.data;
    v->len = s.len;
    v->pos = 0.0;
    v->speed = speed > 0.0f ? speed : 1.0f;
    v->gain = gain;
    v->choke = choke;
    v->age = ++p->age;
}

/// The mix for one DAC tick: each sample at its point, scaled, added, and
/// clipped to the DAC's byte as a software mixer did.
static int mix_tick(gf_chip_dac_player* p) {
    float sum = 0.0f;
    for (int i = 0; i < GF_CHIP_DAC_VOICES; ++i) {
        gf_chip_dac_voice* v = &p->v[i];
        if (!v->data) continue;
        sum += v->data[(int)v->pos] * v->gain;
        // A lower DAC rate takes bigger steps through the sample: same
        // pitch, fewer points.
        v->pos += v->speed * SRC / p->rate;
        if (v->pos >= v->len) v->data = NULL;
    }
    const long q = lroundf(sum);
    return (int)(q > 127 ? 127 : (q < -128 ? -128 : q));
}

int gf_chip_dac_next(gf_chip_dac_player* p, double chip_rate) {
    p->clock += p->rate / chip_rate;
    if (p->clock >= 1.0) {
        p->clock -= floor(p->clock);
        p->value = mix_tick(p);
    }
    return p->value;
}

int gf_chip_dac_busy(const gf_chip_dac_player* p) {
    return p->value != 0 || gf_chip_dac_debug_playing(p) > 0;
}

int gf_chip_dac_debug_playing(const gf_chip_dac_player* p) {
    int n = 0;
    for (int i = 0; i < GF_CHIP_DAC_VOICES; ++i) n += p->v[i].data != NULL;
    return n;
}
