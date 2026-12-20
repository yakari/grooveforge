// gf_chip_smoke_test.c — Offline checks for Chip, the sound chips.
//
// What it guards:
//
//   1. **Tuning.** Every tonal channel of every chip (2A03 pulses at each
//      duty and its triangle, the LR35902 pulse and wave, the SN76489 and
//      AY-3-8910 squares) plays in tune at 44.1, 48 and 96 kHz, measured
//      from the audio, with authentic pitch off.
//   2. **Authentic pitch.** With it on, a note lands where the chip's period
//      register puts it, audibly flat or sharp up high; a tuning table turns
//      it off; microtonal offsets are heard.
//   3. **Aliasing.** A high, thin pulse keeps its aliases far below a naive
//      stepped wave's.
//   4. **Frames.** The envelope moves once per frame, holds or loops; the
//      arpeggio steps through its chord one frame at a time; a released note
//      fades in a few frames.
//   5. **Voices.** One voice plays the newest key and falls back to the one
//      still held; eight voices play a chord; the glide and the sweep move
//      the pitch, a sweep out of range falls silent.
//   6. **Noise.** The 2A03's short noise repeats, its long one does not; the
//      SN76489's periodic noise plays in tune.
//   7. **AY-3-8910.** Its envelope at the note's pitch plays in tune; its
//      one-shot fall dies while the key is held.
//   8. **Kit.** A kick falls in pitch and dies; hats choke each other; one
//      voice keeps the kit to one drum at a time; the 2A03 kick keeps a body
//      through that chip's output filters.
//   9. **Robustness and cost**: random playing with every control at its
//      extremes stays finite and bounded; eight voices are cheap.
//  10. **FM chips.** The YM2612 and YM3812 play in tune through their
//      F-numbers and follow a tuning table; one voice is as loud as one of
//      the other chips'; velocity and Brillance do what they say; the
//      resampler keeps the chip's images out; polyphony is the chip's own
//      channel count; released notes free their channel and a quiet chip
//      stops costing; a repeated key restarts the envelopes; the arpeggio
//      steps a frame at a time; the FM kit falls, chokes and sounds on both
//      chips; every channel at once stays cheap.
//  11. **6581.** Its waves play in tune, authentic pitch lands on its
//      frequency register; saw, pulse and sync keep their aliases low; the
//      ADSR runs at the chip's times; the filter darkens, brightens, opens
//      with the envelope and, all types on, lets everything through; ring
//      modulation makes inharmonic partials, sync keeps the note's pitch;
//      combined waves are quieter on the 6581 than on the 8580; the PWM
//      brings in the even harmonics; eight voices with every feature on
//      stay cheap; its kit sounds.
//
// Build: see CMakeLists.txt — target "gf_chip_smoke_test".
// Run  : ./scripts/run_smoke_tests.sh chip

#include "gf_chip.h"
#include "gf_fft.h"

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif

#define SR 48000

static int g_failures = 0;

static void report(const char* name, int ok, const char* detail) {
    printf("   %-58s %s\n", name, ok ? "PASS" : "FAIL");
    if (detail && detail[0]) printf("      %s\n", detail);
    if (!ok) g_failures++;
}

static double note_hz(double n) { return 440.0 * pow(2.0, (n - 69.0) / 12.0); }

static double rms(const float* x, int n) {
    double s = 0;
    for (int i = 0; i < n; ++i) s += (double)x[i] * x[i];
    return sqrt(s / (n > 0 ? n : 1));
}

static double db(double x) { return 20.0 * log10(x + 1e-30); }

/// Renders [n] samples in blocks of 256, as a host would.
static float* render(gf_chip* c, int n) {
    float* out = malloc(sizeof(float) * (size_t)n);
    for (int done = 0; done < n; done += 256) {
        const int len = n - done < 256 ? n - done : 256;
        gf_chip_process(c, out + done, len);
    }
    return out;
}

/// Renders and throws away [n] samples.
static void skip(gf_chip* c, int n) { free(render(c, n)); }

/// Settings for measuring: flat envelope, exact pitch, no machine filters.
static gf_chip_params plain(int model, int channel) {
    gf_chip_params p;
    gf_chip_default_params(&p);
    p.model = model;
    p.channel = channel;
    memset(p.env, 15, sizeof(p.env));
    p.authentic_pitch = 0;
    p.output_filter = 0;
    p.dac = 0;  // the YM2612's kit measured as FM; section 14 turns the DAC on
    return p;
}

static gf_chip* make(double rate, const gf_chip_params* p) {
    gf_chip* c = gf_chip_create((float)rate);
    gf_chip_set_params(c, p);
    return c;
}

/// Power of [x] at [hz], through [win].
static double dft_power(const float* x, const double* win, int n, double hz, double rate) {
    const double w = 2 * M_PI * hz / rate, cw = cos(w), sw = sin(w);
    double re = 0, im = 0, pc = 1, ps = 0;
    for (int i = 0; i < n; ++i) {
        const double v = x[i] * win[i];
        re += v * pc;
        im += v * ps;
        const double t = pc * cw - ps * sw;
        ps = pc * sw + ps * cw;
        pc = t;
    }
    return re * re + im * im;
}

/// Where, in cents from [hz], the fundamental of [x] sits: a Hann-windowed
/// DFT scanned a cent at a time over ±40 cents, then a twentieth of a cent.
static double fundamental_cents(const float* x, int n, double hz, double rate) {
    double* win = malloc(sizeof(double) * (size_t)n);
    for (int i = 0; i < n; ++i) win[i] = 0.5 - 0.5 * cos(2 * M_PI * i / n);
    double best = -1, at = 0;
    for (double c = -40.0; c <= 40.0; c += 1.0) {
        const double pw = dft_power(x, win, n, hz * pow(2.0, c / 1200.0), rate);
        if (pw > best) { best = pw; at = c; }
    }
    const double coarse = at;
    for (double c = coarse - 1.0; c <= coarse + 1.0; c += 0.05) {
        const double pw = dft_power(x, win, n, hz * pow(2.0, c / 1200.0), rate);
        if (pw > best) { best = pw; at = c; }
    }
    free(win);
    return at;
}

/// Cents between what [p] plays for [note] and [hz], after 0.1 s.
static double pitch_error(double rate, const gf_chip_params* p, int note, double hz) {
    gf_chip* c = make(rate, p);
    gf_chip_note_on(c, note, 100);
    skip(c, (int)(0.1 * rate));
    const int n = (int)(0.4 * rate);
    float* x = render(c, n);
    const double e = fundamental_cents(x, n, hz, rate);
    free(x);
    gf_chip_destroy(c);
    return e;
}

// ─── 1. Tuning ──────────────────────────────────────────────────────────────

/// One tonal channel, named for the report.
typedef struct { const char* name; int model, channel, duty; } tonal;

static void test_tuning(void) {
    printf("\n1. Tuning (authentic pitch off)\n");
    const tonal chans[] = {
        {"2A03 pulse 12.5 %", GF_CHIP_2A03, GF_CHIP_CH_PULSE, 0},
        {"2A03 pulse 25 %", GF_CHIP_2A03, GF_CHIP_CH_PULSE, 1},
        {"2A03 pulse 50 %", GF_CHIP_2A03, GF_CHIP_CH_PULSE, 2},
        {"2A03 pulse 75 %", GF_CHIP_2A03, GF_CHIP_CH_PULSE, 3},
        {"2A03 triangle", GF_CHIP_2A03, GF_CHIP_CH_TRIANGLE, 0},
        {"LR35902 pulse 25 %", GF_CHIP_LR35902, GF_CHIP_CH_PULSE, 1},
        {"LR35902 wave (sine)", GF_CHIP_LR35902, GF_CHIP_CH_WAVE, 0},
        {"SN76489 square", GF_CHIP_SN76489, GF_CHIP_CH_SQUARE, 0},
        {"AY-3-8910 square", GF_CHIP_AY8910, GF_CHIP_CH_SQUARE, 0},
    };
    const double rates[] = {44100, 48000, 96000};
    for (size_t k = 0; k < sizeof(chans) / sizeof(chans[0]); ++k) {
        gf_chip_params p = plain(chans[k].model, chans[k].channel);
        p.duty = chans[k].duty;
        double worst = 0;
        int worst_note = 0;
        for (int r = 0; r < 3; ++r) {
            for (int note = 33; note <= 105; note += 8) {
                const double e = fabs(pitch_error(rates[r], &p, note, note_hz(note)));
                if (e > worst) { worst = e; worst_note = note; }
            }
        }
        char d[128];
        snprintf(d, sizeof d, "worst %.2f cents (note %d), A1 to A7 at 44.1/48/96 kHz", worst, worst_note);
        report(chans[k].name, worst < 1.0, d);
    }
}

// ─── 2. Authentic pitch and tuning ──────────────────────────────────────────

static void test_authentic(void) {
    printf("\n2. Authentic pitch, tuning tables\n");
    char d[160];
    // 2A03 pulse, A7: P = round(1789773 / (16 * 3520) - 1) = 31.
    gf_chip_params p = plain(GF_CHIP_2A03, GF_CHIP_CH_PULSE);
    p.authentic_pitch = 1;
    const double nes_a7 = 1789773.0 / (16.0 * 32.0);
    const double e1 = pitch_error(SR, &p, 105, nes_a7);
    const double off = 1200.0 * log2(nes_a7 / note_hz(105));
    snprintf(d, sizeof d, "%.2f cents from the register's %.1f Hz, which is %.1f cents from A7", e1, nes_a7, off);
    report("2A03 A7 lands on its period register", fabs(e1) < 1.0 && fabs(off) > 5.0, d);

    // SN76489, A6: N = round(3579545 / (32 * 1760)) = 64.
    p = plain(GF_CHIP_SN76489, GF_CHIP_CH_SQUARE);
    p.authentic_pitch = 1;
    const double sn = 3579545.0 / (32.0 * 64.0);
    const double e2 = pitch_error(SR, &p, 93, sn);
    snprintf(d, sizeof d, "%.2f cents from %.2f Hz", e2, sn);
    report("SN76489 A6 lands on its period register", fabs(e2) < 1.0, d);

    // A tuning table: +50 cents on A4 plays a quarter tone up, and authentic
    // pitch steps aside.
    p = plain(GF_CHIP_2A03, GF_CHIP_CH_PULSE);
    p.authentic_pitch = 1;
    float cents[128] = {0};
    cents[69] = 50.0f;
    gf_chip* c = make(SR, &p);
    gf_chip_set_tuning(c, cents);
    gf_chip_note_on(c, 69, 100);
    skip(c, SR / 10);
    float* x = render(c, (int)(0.4 * SR));
    const double e3 = fundamental_cents(x, (int)(0.4 * SR), note_hz(69.5), SR);
    free(x);
    gf_chip_destroy(c);
    snprintf(d, sizeof d, "%.2f cents from A4 + 50 cents", e3);
    report("tuning table: +50 cents heard, register bypassed", fabs(e3) < 1.0, d);
}

// ─── 3. Aliasing ────────────────────────────────────────────────────────────

/// Share of [x]'s power, in dB, that lies away from the harmonics of [hz]
/// below 20 kHz: the aliases, folded back from above half the sample rate.
static double alias_db(const float* x, double hz) {
    const int n = 16384;
    gf_fft f;
    gf_fft_init(&f, n);
    float* buf = calloc((size_t)n * 2, sizeof(float));
    for (int i = 0; i < n; ++i) {
        // Blackman-Harris: side lobes below -92 dB, so leakage does not pass
        // for aliasing.
        const double a = 2 * M_PI * i / (n - 1);
        const double w = 0.35875 - 0.48829 * cos(a) + 0.14128 * cos(2 * a) - 0.01168 * cos(3 * a);
        buf[2 * i] = (float)(x[i] * w);
    }
    gf_fft_execute(&f, buf, 0);
    const double bin = (double)SR / n;
    double sig = 0, alias = 0;
    for (int k = 1; k < n / 2; ++k) {
        const double fk = k * bin;
        if (fk < 20.0 || fk > 20000.0) continue;
        const double pw = (double)buf[2 * k] * buf[2 * k] + (double)buf[2 * k + 1] * buf[2 * k + 1];
        const double h = fk / hz;
        const int near = fabs(h - floor(h + 0.5)) * hz < 6.0 * bin;
        if (near) sig += pw; else alias += pw;
    }
    free(buf);
    gf_fft_free(&f);
    return 10.0 * log10(alias / sig + 1e-30);
}

static void test_aliasing(void) {
    printf("\n3. Aliasing\n");
    const int note = 96;  // C7, 2093 Hz
    const double hz = note_hz(note);
    gf_chip_params p = plain(GF_CHIP_2A03, GF_CHIP_CH_PULSE);
    p.duty = 0;
    gf_chip* c = make(SR, &p);
    gf_chip_note_on(c, note, 127);
    skip(c, SR / 10);
    float* x = render(c, 16384);
    const double ours = alias_db(x, hz);
    free(x);
    gf_chip_destroy(c);

    // The same wave stepped naively, for comparison.
    static const int seq[8] = {0, 1, 0, 0, 0, 0, 0, 0};
    float* naive = malloc(sizeof(float) * 16384);
    for (int i = 0; i < 16384; ++i) {
        const double ph = fmod(i * hz * 8.0 / SR, 8.0);
        naive[i] = seq[(int)ph] ? 0.3f : -0.3f;
    }
    const double raw = alias_db(naive, hz);
    free(naive);
    char d[128];
    snprintf(d, sizeof d, "aliases %.1f dB under the harmonics (naive steps: %.1f dB)", -ours, -raw);
    report("2A03 pulse 12.5 % at C7, 48 kHz", ours < -30.0 && ours < raw - 10.0, d);
}

// ─── 4. Frames ──────────────────────────────────────────────────────────────

/// Peak level of each of [frames] frames of a held note.
static void frame_peaks(gf_chip* c, int frames, double* peaks) {
    const int len = SR / 60;
    for (int f = 0; f < frames; ++f) {
        float* x = render(c, len);
        double pk = 0;
        // Skip the first millisecond: the gain glides there.
        for (int i = 48; i < len; ++i) pk = fmax(pk, fabs(x[i]));
        peaks[f] = pk;
        free(x);
    }
}

static void test_frames(void) {
    printf("\n4. Frames: envelope, arpeggio, release\n");
    char d[200];
    static const unsigned char pluck[16] = {15, 13, 11, 9, 7, 5, 4, 3, 2, 2, 2, 2, 2, 2, 2, 2};
    static const unsigned char echo[16] = {15, 10, 6, 3, 15, 10, 6, 3, 15, 10, 6, 3, 15, 10, 6, 3};

    // Decaying envelope: each frame no louder than the one before, and the
    // last step held.
    gf_chip_params p = plain(GF_CHIP_LR35902, GF_CHIP_CH_PULSE);
    p.duty = 2;
    memcpy(p.env, pluck, 16);
    gf_chip* c = make(SR, &p);
    gf_chip_note_on(c, 69, 127);
    double pk[24];
    frame_peaks(c, 24, pk);
    int falls = 1;
    for (int f = 1; f < 24; ++f) falls &= pk[f] <= pk[f - 1] * 1.02 + 1e-6;
    const double held = pk[23] / pk[0];
    snprintf(d, sizeof d, "frame 0 %.3f, frame 8 %.3f, frame 23 %.3f (step 2 of 15: %.3f)", pk[0], pk[8], pk[23], held);
    report("envelope falls frame by frame and holds its last step", falls && fabs(held - 2.0 / 15.0) < 0.03, d);
    gf_chip_destroy(c);

    // Looping envelope: comes back every 4 frames here.
    memcpy(p.env, echo, 16);
    p.env_loop = 1;
    c = make(SR, &p);
    gf_chip_note_on(c, 69, 127);
    frame_peaks(c, 24, pk);
    snprintf(d, sizeof d, "frames 0/16/20: %.3f %.3f %.3f, frame 3: %.3f", pk[0], pk[16], pk[20], pk[3]);
    report("looped envelope comes round again", fabs(pk[16] - pk[0]) < 0.02 && fabs(pk[20] - pk[0]) < 0.02 && pk[3] < 0.4 * pk[0], d);
    gf_chip_destroy(c);

    // Arpeggio: C major, one note per frame.
    p = plain(GF_CHIP_2A03, GF_CHIP_CH_PULSE);
    p.arp = 1;
    c = make(SR, &p);
    gf_chip_note_on(c, 60, 100);
    int ok = 1;
    char seen[96] = "";
    for (int f = 0; f < 6; ++f) {
        const double hz = gf_chip_debug_voice_hz(c, 0);
        const int want = 60 + (int[]){0, 4, 7}[f % 3];
        ok &= fabs(1200.0 * log2(hz / note_hz(want))) < 0.5;
        char one[16];
        snprintf(one, sizeof one, "%.0f ", hz);
        strncat(seen, one, sizeof seen - strlen(seen) - 1);
        skip(c, SR / 60);
    }
    snprintf(d, sizeof d, "Hz per frame: %s", seen);
    report("arpeggio steps C E G, one per frame", ok, d);
    gf_chip_destroy(c);

    // Held-notes arpeggio: the keys held, lowest first.
    p.arp_len = 0;
    c = make(SR, &p);
    gf_chip_note_on(c, 67, 100);
    gf_chip_note_on(c, 60, 100);
    gf_chip_note_on(c, 64, 100);
    seen[0] = 0;
    double hzs[6];
    for (int f = 0; f < 6; ++f) {
        skip(c, SR / 60);
        hzs[f] = gf_chip_debug_voice_hz(c, 0);
    }
    // Whatever step it starts on, it climbs C E G and wraps.
    int climbs = 0;
    for (int f = 0; f < 5; ++f) climbs += hzs[f + 1] > hzs[f];
    snprintf(d, sizeof d, "%.0f %.0f %.0f %.0f %.0f %.0f Hz", hzs[0], hzs[1], hzs[2], hzs[3], hzs[4], hzs[5]);
    report("held-notes arpeggio climbs through the held keys", climbs == 3 || climbs == 4, d);
    gf_chip_destroy(c);

    // Release: silent and free within a few frames.
    p = plain(GF_CHIP_2A03, GF_CHIP_CH_PULSE);
    c = make(SR, &p);
    gf_chip_note_on(c, 69, 127);
    skip(c, SR / 5);
    gf_chip_note_off(c, 69);
    float* x = render(c, (int)(0.15 * SR));
    // Only the DC blocker may still be settling, as an AC-coupled output
    // does: a slow drift under 10 Hz. Measure what is audible, the change
    // from one sample to the next.
    double tail = 0;
    const int t0 = (int)(0.12 * SR), tn = (int)(0.03 * SR);
    for (int i = t0; i < t0 + tn; ++i) tail += (double)(x[i] - x[i - 1]) * (x[i] - x[i - 1]);
    tail = sqrt(tail / tn);
    free(x);
    snprintf(d, sizeof d, "audible level 120 ms after release %.1f dB, voices %d", db(tail), gf_chip_debug_active_voices(c));
    report("released note fades out within 120 ms", tail < 1e-5 && gf_chip_debug_active_voices(c) == 0, d);
    gf_chip_destroy(c);
}

// ─── 5. Voices, glide, sweep ────────────────────────────────────────────────

/// Peak of [n] held notes from C4 up on [model]'s pulse with [voices].
static double held_peak(int model, int voices, int n) {
    static const int notes[] = {60, 64, 67, 71, 72, 76, 79, 83};
    gf_chip_params p = plain(model, GF_CHIP_CH_PULSE);
    p.duty = 2;
    p.voices = voices;
    gf_chip* c = make(SR, &p);
    for (int i = 0; i < n; ++i) gf_chip_note_on(c, notes[i], 100);
    skip(c, SR / 10);
    float* x = render(c, SR);
    double pk = 0;
    for (int i = 0; i < SR; ++i) pk = fabs(x[i]) > pk ? fabs(x[i]) : pk;
    free(x);
    gf_chip_destroy(c);
    return pk;
}

/// Polyphony on a PSG chip has 6 dB of headroom: a note plays 6 dB lower
/// than with one voice, four held notes stay under the soft ceiling's knee
/// (0.7), and eight barely reach into it.
static void test_poly_headroom(void) {
    char d[200];
    const double mono = held_peak(GF_CHIP_2A03, 1, 1);
    const double poly1 = held_peak(GF_CHIP_2A03, 8, 1);
    snprintf(d, sizeof d, "one note: %.3f with one voice, %.3f with eight (%.1f dB)", mono, poly1, db(poly1 / mono));
    report("polyphony: a note plays 6 dB lower than with one voice", fabs(db(poly1 / mono) + 6.0) < 0.5, d);
    const double nes4 = held_peak(GF_CHIP_2A03, 8, 4), gb4 = held_peak(GF_CHIP_LR35902, 8, 4);
    const double nes8 = held_peak(GF_CHIP_2A03, 8, 8), gb8 = held_peak(GF_CHIP_LR35902, 8, 8);
    snprintf(d, sizeof d, "4 notes: 2A03 %.2f, LR35902 %.2f; 8 notes: %.2f, %.2f", nes4, gb4, nes8, gb8);
    report("polyphony: 4 notes under the soft ceiling, 8 barely into it",
           nes4 < 0.7 && gb4 < 0.7 && nes8 < 0.9 && gb8 < 0.9, d);
}

static void test_voices(void) {
    printf("\n5. Voices, glide, sweep\n");
    char d[200];
    gf_chip_params p = plain(GF_CHIP_2A03, GF_CHIP_CH_PULSE);
    gf_chip* c = make(SR, &p);
    gf_chip_note_on(c, 60, 100);
    gf_chip_note_on(c, 64, 100);
    skip(c, SR / 30);
    const double hz2 = gf_chip_debug_voice_hz(c, 0);
    const int one = gf_chip_debug_active_voices(c);
    gf_chip_note_off(c, 64);
    skip(c, SR / 30);
    const double hz1 = gf_chip_debug_voice_hz(c, 0);
    snprintf(d, sizeof d, "voices %d, %.1f Hz, after releasing E: %.1f Hz", one, hz2, hz1);
    report("one voice: newest key plays, falls back to the held one",
           one == 1 && fabs(hz2 - note_hz(64)) < 0.1 && fabs(hz1 - note_hz(60)) < 0.1, d);
    gf_chip_destroy(c);

    p.voices = 8;
    c = make(SR, &p);
    gf_chip_note_on(c, 60, 100);
    gf_chip_note_on(c, 64, 100);
    gf_chip_note_on(c, 67, 100);
    skip(c, SR / 30);
    snprintf(d, sizeof d, "voices %d", gf_chip_debug_active_voices(c));
    report("eight voices: a chord plays three voices", gf_chip_debug_active_voices(c) == 3, d);
    gf_chip_destroy(c);

    test_poly_headroom();

    // Glide over 300 ms: halfway after a fraction, there after 400 ms.
    p = plain(GF_CHIP_2A03, GF_CHIP_CH_PULSE);
    p.glide = 1.0f;
    c = make(SR, &p);
    gf_chip_note_on(c, 60, 100);
    skip(c, SR / 10);
    gf_chip_note_on(c, 72, 100);
    skip(c, SR / 10);
    const double mid = gf_chip_debug_voice_hz(c, 0);
    skip(c, (int)(0.3 * SR));
    const double end = gf_chip_debug_voice_hz(c, 0);
    snprintf(d, sizeof d, "100 ms in: %.1f Hz, 400 ms in: %.1f Hz (C4 %.1f, C5 %.1f)", mid, end, note_hz(60), note_hz(72));
    report("glide moves between the notes, then lands",
           mid > note_hz(60) * 1.05 && mid < note_hz(72) * 0.95 && fabs(end - note_hz(72)) < 0.1, d);
    gf_chip_destroy(c);

    // Sweep up: climbs every frame, then falls silent out of range.
    p = plain(GF_CHIP_2A03, GF_CHIP_CH_PULSE);
    p.sweep = 1.0f;
    c = make(SR, &p);
    gf_chip_note_on(c, 60, 100);
    skip(c, SR / 20);
    const double a = gf_chip_debug_voice_hz(c, 0);
    skip(c, SR / 20);
    const double b = gf_chip_debug_voice_hz(c, 0);
    skip(c, SR);
    float* x = render(c, SR / 10);
    const double after = rms(x, SR / 10);
    free(x);
    snprintf(d, sizeof d, "%.0f Hz, then %.0f Hz, then %.1f dB once out of range", a, b, db(after));
    report("sweep climbs, then mutes out of range", b > a * 1.2 && after < 1e-4, d);
    gf_chip_destroy(c);
}

// ─── 6. Noise ───────────────────────────────────────────────────────────────

/// Normalised autocorrelation of [x] at [lag].
static double autocorr(const float* x, int n, int lag) {
    double s = 0, e = 0;
    for (int i = 0; i + lag < n; ++i) { s += (double)x[i] * x[i + lag]; e += (double)x[i] * x[i]; }
    return s / (e + 1e-30);
}

static void test_noise(void) {
    printf("\n6. Noise\n");
    char d[200];
    // 2A03 at its slowest rate (period 4068: 440 shifts a second). The short
    // sequence is 93 shifts long; the long one, 32767.
    const double shifts = 1789773.0 / 4068.0;
    const int lag = (int)floor(93.0 * SR / shifts + 0.5);
    double r[2];
    for (int mode = 0; mode < 2; ++mode) {
        gf_chip_params p = plain(GF_CHIP_2A03, GF_CHIP_CH_NOISE);
        p.noise_mode = mode;
        gf_chip* c = make(SR, &p);
        gf_chip_note_on(c, 48, 127);
        skip(c, SR / 10);
        float* x = render(c, 3 * lag);
        r[mode] = autocorr(x, 3 * lag, lag);
        free(x);
        gf_chip_destroy(c);
    }
    snprintf(d, sizeof d, "correlation one short period apart: short %.2f, long %.2f", r[1], r[0]);
    report("2A03 short noise repeats, long noise does not", r[1] > 0.9 && fabs(r[0]) < 0.3, d);

    gf_chip_params p = plain(GF_CHIP_SN76489, GF_CHIP_CH_NOISE);
    p.noise_mode = 1;
    const double e = pitch_error(SR, &p, 57, note_hz(57));
    snprintf(d, sizeof d, "%.2f cents from A3", e);
    report("SN76489 periodic noise plays in tune", fabs(e) < 2.0, d);
}

// ─── 7. AY-3-8910 ───────────────────────────────────────────────────────────

static void test_ay(void) {
    printf("\n7. AY-3-8910 hardware envelope\n");
    char d[200];
    gf_chip_params p = plain(GF_CHIP_AY8910, GF_CHIP_CH_SQUARE);
    p.ay_env = 1;
    p.ay_shape = GF_CHIP_AY_SAW;
    p.ay_follow = 1;
    const double e = pitch_error(SR, &p, 45, note_hz(45));
    snprintf(d, sizeof d, "%.2f cents from A2", e);
    report("envelope at the note's pitch: the buzzer plays in tune", fabs(e) < 1.0, d);

    p.ay_shape = GF_CHIP_AY_FALL;
    gf_chip* c = make(SR, &p);
    gf_chip_note_on(c, 57, 127);
    float* x = render(c, SR / 2);
    const double early = rms(x + SR / 50, SR / 20);
    const double late = rms(x + (int)(0.43 * SR), SR / 20);
    free(x);
    gf_chip_destroy(c);
    snprintf(d, sizeof d, "%.1f dB early, %.1f dB after 430 ms, key held", db(early), db(late));
    report("one-shot fall dies while the key is held", early > 0.05 && late < 1e-3, d);
}

// ─── 8. Kit ─────────────────────────────────────────────────────────────────

/// RMS of [key] on [model]'s kit over [n] samples, [from] samples after
/// the hit, with the machine's output filters.
static double kit_rms(int model, int key, int from, int n) {
    gf_chip_params p = plain(model, GF_CHIP_CH_KIT);
    p.output_filter = 1;
    gf_chip* c = make(SR, &p);
    gf_chip_note_on(c, key, 110);
    if (from > 0) skip(c, from);
    float* x = render(c, n);
    double s = 0;
    for (int i = 0; i < n; ++i) s += (double)x[i] * x[i];
    free(x);
    gf_chip_destroy(c);
    return sqrt(s / n);
}

/// [key]'s body on [model]: 20 to 120 ms after the hit, past its attack.
static double kit_body(int model, int key) { return kit_rms(model, key, SR / 50, SR / 10); }

static void test_kit(void) {
    printf("\n8. Kit\n");
    char d[200];
    gf_chip_params p = plain(GF_CHIP_2A03, GF_CHIP_CH_KIT);
    p.voices = 8;
    gf_chip* c = make(SR, &p);
    gf_chip_note_on(c, 36, 127);
    const double h0 = gf_chip_debug_voice_hz(c, 0);
    skip(c, SR / 20);
    const double h1 = gf_chip_debug_voice_hz(c, 0);
    gf_chip_note_off(c, 36);  // ignored: drums ring out
    skip(c, SR);
    snprintf(d, sizeof d, "%.0f Hz, then %.0f Hz after 50 ms; voices after 1 s: %d", h0, h1, gf_chip_debug_active_voices(c));
    report("kick falls in pitch and dies by itself", h1 < h0 * 0.6 && gf_chip_debug_active_voices(c) == 0, d);

    gf_chip_note_on(c, 46, 127);  // open hat
    skip(c, SR / 50);
    gf_chip_note_on(c, 42, 127);  // closed hat chokes it
    skip(c, SR / 50);
    const int hats = gf_chip_debug_active_voices(c);
    gf_chip_note_on(c, 38, 127);  // a snare does not
    skip(c, SR / 100);
    const int with_snare = gf_chip_debug_active_voices(c);
    snprintf(d, sizeof d, "voices: hats %d, with a snare %d", hats, with_snare);
    report("closed hat chokes the open hat, not the snare", hats == 1 && with_snare == 2, d);
    gf_chip_destroy(c);

    p.voices = 1;
    c = make(SR, &p);
    gf_chip_note_on(c, 36, 127);
    gf_chip_note_on(c, 38, 127);
    skip(c, SR / 100);
    snprintf(d, sizeof d, "voices %d", gf_chip_debug_active_voices(c));
    report("one voice: one tone drum at a time, as on the chip", gf_chip_debug_active_voices(c) == 1, d);

    // A hat is noise only: it takes the chip's noise channel and leaves the
    // kick ringing, as a tracker plays them.
    gf_chip_note_on(c, 36, 127);
    gf_chip_note_on(c, 42, 127);
    skip(c, SR / 100);
    snprintf(d, sizeof d, "voices %d", gf_chip_debug_active_voices(c));
    report("one voice: a hat over a kick does not cut it", gf_chip_debug_active_voices(c) == 2, d);
    gf_chip_destroy(c);

    // Every General MIDI drum, 35 to 87, sounds on every square-wave chip.
    int quiet = 0, worst_key = 0, worst_model = 0;
    double worst = 1;
    const int psg_kits[] = {GF_CHIP_2A03, GF_CHIP_LR35902, GF_CHIP_SN76489, GF_CHIP_AY8910, GF_CHIP_SID6581};
    for (size_t mi = 0; mi < sizeof(psg_kits) / sizeof(psg_kits[0]); ++mi) {
        const int m = psg_kits[mi];
        for (int key = 35; key <= 87; ++key) {
            const double r = kit_rms(m, key, 0, SR / 20);
            if (r < 0.01) quiet++;
            if (r < worst) { worst = r; worst_key = key; worst_model = m; }
        }
    }
    snprintf(d, sizeof d, "quietest: key %d on chip %d at %.1f dB over its first 50 ms", worst_key, worst_model, 20 * log10(worst));
    report("every drum, 35 to 87, sounds on every chip", quiet == 0, d);

    // Through the 2A03's own output filters (high-passes at 90 and 440 Hz),
    // the kick must keep a body, not shrink to a click: from 20 to 120 ms,
    // within 6 dB of the snare's.
    const double kick = kit_body(GF_CHIP_2A03, 36);
    const double snare = kit_body(GF_CHIP_2A03, 38);
    snprintf(d, sizeof d, "kick %.1f dB against the snare, 20 to 120 ms after the hit", 20 * log10(kick / snare));
    report("2A03 kick keeps its body through the machine filters", kick > snare * 0.5, d);
}

// ─── 9. Robustness and cost ─────────────────────────────────────────────────

static void test_robustness(void) {
    printf("\n9. Robustness and cost\n");
    char d[200];
    srand(7);
    gf_chip* c = gf_chip_create(SR);
    double peak = 0;
    int finite = 1;
    float buf[256];
    for (int block = 0; block < 20 * SR / 256; ++block) {
        if (block % 40 == 0) {
            // Every control to a random value, extremes included.
            gf_chip_params p;
            gf_chip_default_params(&p);
            p.model = rand() % GF_CHIP_MODEL_COUNT;
            p.channel = rand() % GF_CHIP_CHANNEL_COUNT;
            p.duty = rand() % 4;
            p.noise_mode = rand() % 2;
            for (int i = 0; i < GF_CHIP_WAVE_LEN; ++i) p.wave[i] = (unsigned char)(rand() % 16);
            for (int i = 0; i < GF_CHIP_ENV_LEN; ++i) p.env[i] = (unsigned char)(rand() % 16);
            p.env_loop = rand() % 2;
            p.volume = (rand() % 3) * 0.5f;
            p.vibrato = (rand() % 3) * 0.5f;
            p.glide = (rand() % 3) * 0.5f;
            p.sweep = (rand() % 3 - 1) * 1.0f;
            p.arp = rand() % 2;
            p.arp_len = rand() % 4;
            p.tick_hz = rand() % 2 ? 50 : 60;
            p.ay_env = rand() % 2;
            p.ay_shape = rand() % GF_CHIP_AY_SHAPE_COUNT;
            p.ay_follow = rand() % 2;
            p.voices = 1 + rand() % 8;
            p.authentic_pitch = rand() % 2;
            p.output_filter = rand() % 2;
            p.kit_pitch = (float)(rand() % 25 - 12);
            p.fm.alg = rand() % 8;
            p.fm.bright = (rand() % 3) * 0.5f;
            p.fm.bite = (rand() % 3) * 0.5f;
            for (int k = 0; k < GF_CHIP_FM_OPS; ++k) {
                p.fm.op[k].ratio = rand() % 16;
                p.fm.op[k].level = (rand() % 3) * 0.5f;
                p.fm.op[k].attack = (rand() % 3) * 0.5f;
                p.fm.op[k].decay = (rand() % 3) * 0.5f;
                p.fm.op[k].sustain = (rand() % 3) * 0.5f;
                p.fm.op[k].release = (rand() % 3) * 0.5f;
                p.fm.op[k].wave = rand() % 4;
            }
            p.fm_grain = rand() % 2;
            p.sid.waves = rand() % 16;
            p.sid.pw = (rand() % 3) * 0.45f + 0.03f;
            p.sid.pwm_depth = (rand() % 3) * 0.5f;
            p.sid.pwm_rate = (rand() % 3) * 0.5f;
            p.sid.sync = rand() % 2;
            p.sid.ring = rand() % 2;
            p.sid.semis = rand() % 25;
            p.sid.attack = rand() % 16;
            p.sid.decay = rand() % 16;
            p.sid.sustain = rand() % 16;
            p.sid.release = rand() % 16;
            p.sid.filter = rand() % 8;
            p.sid.cutoff = (rand() % 3) * 0.5f;
            p.sid.resonance = (rand() % 3) * 0.5f;
            p.sid.filter_env = (rand() % 3 - 1) * 1.0f;
            p.sid.model8580 = rand() % 2;
            p.voices = rand() % 2 ? 1 : GF_CHIP_VOICES;
            gf_chip_set_params(c, &p);
        }
        if (rand() % 4 == 0) gf_chip_note_on(c, rand() % 128, 1 + rand() % 127);
        if (rand() % 5 == 0) gf_chip_note_off(c, rand() % 128);
        if (rand() % 30 == 0) gf_chip_pitch_bend(c, (rand() % 3 - 1) * 1.0f);
        if (rand() % 400 == 0) gf_chip_set_sample_rate(c, rand() % 2 ? 44100.0f : 48000.0f);
        gf_chip_process(c, buf, 256);
        for (int i = 0; i < 256; ++i) {
            if (!isfinite(buf[i])) finite = 0;
            peak = fmax(peak, fabs(buf[i]));
        }
    }
    gf_chip_destroy(c);
    snprintf(d, sizeof d, "20 s of random playing, peak %.3f", peak);
    report("random playing stays finite and under full scale", finite && peak <= 1.0, d);

    // Cost: eight voices on the 32-step wave, high notes (the most steps to
    // smooth per sample), plus a noise.
    gf_chip_params p = plain(GF_CHIP_LR35902, GF_CHIP_CH_WAVE);
    p.voices = 8;
    p.vibrato = 1.0f;
    c = make(SR, &p);
    for (int k = 0; k < 8; ++k) gf_chip_note_on(c, 84 + k * 2, 100);
    const int secs = 10;
    const clock_t t0 = clock();
    for (int block = 0; block < secs * SR / 256; ++block) gf_chip_process(c, buf, 256);
    const double used = (double)(clock() - t0) / CLOCKS_PER_SEC;
    gf_chip_destroy(c);
    snprintf(d, sizeof d, "%.1f ms of CPU for %d s of audio: %.0fx real time", used * 1000.0, secs, secs / used);
    report("eight high voices cost under 1 % of a core", secs / used > 100.0, d);
}

// ─── 10. FM chips ───────────────────────────────────────────────────────────

/// An FM patch that plays one pure sine: operator 1 alone, every operator a
/// carrier (algorithm 7 on the YM2612, additive on the YM3812), no feedback,
/// a full sustain. [ratio] is operator 1's multiple.
static gf_chip_params fm_sine(int model, int ratio) {
    gf_chip_params p = plain(model, GF_CHIP_CH_FM);
    memset(p.fm.op, 0, sizeof(p.fm.op));
    p.fm.alg = model == GF_CHIP_YM3812 ? 1 : 7;
    p.fm.bright = 0.5f;
    p.fm.bite = 0.0f;
    p.fm.op[0].ratio = ratio;
    p.fm.op[0].level = 1.0f;
    p.fm.op[0].sustain = 1.0f;
    p.fm.op[0].decay = 0.5f;
    p.fm.op[0].release = 0.3f;
    return p;
}

/// Peak of [n] samples.
static double peak_of(const float* x, int n) {
    double pk = 0;
    for (int i = 0; i < n; ++i) pk = fmax(pk, fabs(x[i]));
    return pk;
}

/// Spectral centroid of [x] (16384 samples), Hz: where its energy sits.
static double centroid(const float* x) {
    const int n = 16384;
    gf_fft f;
    gf_fft_init(&f, n);
    float* buf = calloc((size_t)n * 2, sizeof(float));
    for (int i = 0; i < n; ++i) buf[2 * i] = (float)(x[i] * (0.5 - 0.5 * cos(2 * M_PI * i / n)));
    gf_fft_execute(&f, buf, 0);
    double num = 0, den = 0;
    for (int k = 1; k < n / 2; ++k) {
        const double pw = (double)buf[2 * k] * buf[2 * k] + (double)buf[2 * k + 1] * buf[2 * k + 1];
        num += pw * k * (double)SR / n;
        den += pw;
    }
    free(buf);
    gf_fft_free(&f);
    return num / (den + 1e-30);
}

static void test_fm_tuning(void) {
    printf("\n10. FM chips\n");
    char d[200];
    const int models[2] = {GF_CHIP_YM2612, GF_CHIP_YM3812};
    const char* names[2] = {"YM2612 sine in tune, A1 to A7", "YM3812 sine in tune, A1 to A7"};
    const double rates[] = {44100, 48000, 96000};
    for (int m = 0; m < 2; ++m) {
        gf_chip_params p = fm_sine(models[m], 1);
        double worst = 0;
        int worst_note = 0;
        for (int r = 0; r < 3; ++r) {
            for (int note = 33; note <= 105; note += 8) {
                const double e = fabs(pitch_error(rates[r], &p, note, note_hz(note)));
                if (e > worst) { worst = e; worst_note = note; }
            }
        }
        snprintf(d, sizeof d, "worst %.2f cents (note %d) at 44.1/48/96 kHz, F-number included", worst, worst_note);
        report(names[m], worst < 2.0, d);
    }

    // Microtonal offsets reach the pitch register.
    gf_chip_params p = fm_sine(GF_CHIP_YM2612, 1);
    float cents[128] = {0};
    cents[69] = 50.0f;
    gf_chip* c = make(SR, &p);
    gf_chip_set_tuning(c, cents);
    gf_chip_note_on(c, 69, 100);
    skip(c, SR / 10);
    float* x = render(c, (int)(0.4 * SR));
    const double e = fundamental_cents(x, (int)(0.4 * SR), 440.0 * pow(2.0, 50.0 / 1200.0), SR);
    free(x);
    gf_chip_destroy(c);
    snprintf(d, sizeof d, "A4 + 50 cents plays %.2f cents from A4 + 50", e);
    report("YM2612 follows a tuning table", fabs(e) < 2.0, d);
}

static void test_fm_level(void) {
    char d[200];
    const int models[2] = {GF_CHIP_YM2612, GF_CHIP_YM3812};
    for (int m = 0; m < 2; ++m) {
        gf_chip_params p = fm_sine(models[m], 1);
        p.volume = 1.0f;
        gf_chip* c = make(SR, &p);
        gf_chip_note_on(c, 69, 127);
        skip(c, SR / 10);
        float* x = render(c, SR / 5);
        const double one = peak_of(x, SR / 5);
        free(x);
        gf_chip_destroy(c);
        snprintf(d, sizeof d, "one full carrier peaks at %.3f (a PSG voice: 0.30)", one);
        report(m ? "YM3812 voice level matches the other chips" : "YM2612 voice level matches the other chips",
               one > 0.24 && one < 0.36, d);
    }

    // Velocity turns the carriers down, not the modulators.
    gf_chip_params p = fm_sine(GF_CHIP_YM2612, 1);
    double lv[2];
    for (int k = 0; k < 2; ++k) {
        gf_chip* c = make(SR, &p);
        gf_chip_note_on(c, 69, k ? 40 : 127);
        skip(c, SR / 10);
        float* x = render(c, SR / 5);
        lv[k] = rms(x, SR / 5);
        free(x);
        gf_chip_destroy(c);
    }
    snprintf(d, sizeof d, "velocity 40 is %.1f dB under 127", db(lv[1] / lv[0]));
    report("velocity sets an FM note's level", lv[1] < lv[0] * 0.6, d);

    // Brillance: the same patch, brighter with the modulators up.
    gf_chip_params ep;
    gf_chip_default_params(&ep);
    ep.model = GF_CHIP_YM2612;
    ep.channel = GF_CHIP_CH_FM;
    ep.output_filter = 0;
    double cent[2];
    for (int k = 0; k < 2; ++k) {
        ep.fm.bright = k ? 0.9f : 0.1f;
        gf_chip* c = make(SR, &ep);
        gf_chip_note_on(c, 57, 127);
        skip(c, SR / 50);
        float* x = render(c, 16384);
        cent[k] = centroid(x);
        free(x);
        gf_chip_destroy(c);
    }
    snprintf(d, sizeof d, "spectral centroid %.0f Hz dull, %.0f Hz bright", cent[0], cent[1]);
    report("Brillance moves the energy up", cent[1] > cent[0] * 1.3, d);
}

static void test_fm_resampler(void) {
    char d[200];
    // Operator 1 at fifteen times C6 (1047 Hz): 15.7 kHz. Its image off the
    // chip's own rate (53 267 Hz) sits at 37.6 kHz and would fold to 10.4
    // kHz at 48 kHz; the resampler must keep it down. The clean YM3438, so
    // the YM2612's DAC distortion (its own, wanted) does not blur the reading.
    gf_chip_params p = fm_sine(GF_CHIP_YM2612, 15);
    p.fm_grain = 0;
    gf_chip* c = make(SR, &p);
    gf_chip_note_on(c, 84, 127);
    skip(c, SR / 10);
    const double hz = gf_chip_debug_voice_hz(c, 0) * 15.0;
    const int n = 16384;
    float* x = render(c, n);
    gf_chip_destroy(c);
    double* win = malloc(sizeof(double) * (size_t)n);
    for (int i = 0; i < n; ++i) {
        const double a = 2 * M_PI * i / (n - 1);
        win[i] = 0.35875 - 0.48829 * cos(a) + 0.14128 * cos(2 * a) - 0.01168 * cos(3 * a);
    }
    const double image = SR - (7670453.0 / 144.0 - hz);
    const double rel = 10.0 * log10(dft_power(x, win, n, image, SR) / dft_power(x, win, n, hz, SR));
    free(win);
    free(x);
    snprintf(d, sizeof d, "a %.0f Hz sine: its image at %.0f Hz is %.1f dB under it", hz, image, rel);
    report("resampler keeps the chip's images out", rel < -70.0, d);
}

static void test_fm_voices(void) {
    char d[200];
    // Polyphony is the chip's own: six channels, or nine.
    const int models[2] = {GF_CHIP_YM2612, GF_CHIP_YM3812};
    const int want[2] = {6, 9};
    for (int m = 0; m < 2; ++m) {
        gf_chip_params p = fm_sine(models[m], 1);
        p.voices = GF_CHIP_VOICES;
        gf_chip* c = make(SR, &p);
        for (int k = 0; k < 9; ++k) gf_chip_note_on(c, 48 + k * 3, 100);
        skip(c, SR / 50);
        const int n = gf_chip_debug_active_voices(c);
        gf_chip_destroy(c);
        snprintf(d, sizeof d, "nine keys down: %d voices", n);
        report(m ? "YM3812 plays nine notes, one per channel" : "YM2612 plays six notes, one per channel", n == want[m], d);
    }

    // A released note frees its channel once the chip's release ends, and
    // a silent chip stops costing.
    gf_chip_params p = fm_sine(GF_CHIP_YM2612, 1);
    p.fm.op[0].release = 0.2f;
    gf_chip* c = make(SR, &p);
    gf_chip_note_on(c, 60, 100);
    skip(c, SR / 10);
    gf_chip_note_off(c, 60);
    const int during = gf_chip_debug_active_voices(c);
    skip(c, SR);
    const int after = gf_chip_debug_active_voices(c);
    float* x = render(c, SR / 10);
    const double tail = peak_of(x, SR / 10);
    free(x);
    const int secs = 10;
    float buf[256];
    clock_t t0 = clock();
    for (int b = 0; b < secs * SR / 256; ++b) gf_chip_process(c, buf, 256);
    const double idle = (double)(clock() - t0) / CLOCKS_PER_SEC;
    gf_chip_destroy(c);
    snprintf(d, sizeof d, "voices %d at the key off, %d one second later; then silent (peak %.1e), %.0fx real time",
             during, after, tail, secs / idle);
    report("released FM notes free their channel; a quiet chip idles", during == 1 && after == 0 && tail < 1e-6 && secs / idle > 1000.0, d);

    // Mono: the same key again restarts the envelopes, even on a sounding
    // channel (the chip needs to see the key go off).
    p = fm_sine(GF_CHIP_YM2612, 1);
    p.fm.op[0].decay = 0.3f;
    p.fm.op[0].sustain = 0.1f;
    c = make(SR, &p);
    gf_chip_note_on(c, 60, 127);
    x = render(c, SR / 2);
    const double settled = rms(x + SR / 2 - SR / 20, SR / 20);
    free(x);
    gf_chip_note_on(c, 60, 127);
    x = render(c, SR / 20);
    const double again = rms(x, SR / 50);
    free(x);
    gf_chip_destroy(c);
    snprintf(d, sizeof d, "settled at %.1f dB, %.1f dB right after the same key again", db(settled), db(again));
    report("a repeated key restarts the FM envelopes", again > settled * 2.0, d);

    // The arpeggio moves the pitch register once a frame.
    p = fm_sine(GF_CHIP_YM3812, 1);
    p.arp = 1;
    c = make(SR, &p);
    gf_chip_note_on(c, 60, 100);
    double seen[3];
    for (int k = 0; k < 3; ++k) {
        seen[k] = gf_chip_debug_voice_hz(c, 0);
        skip(c, SR / 60);
    }
    gf_chip_destroy(c);
    const double up1 = 1200.0 * log2(seen[1] / seen[0]), up2 = 1200.0 * log2(seen[2] / seen[0]);
    snprintf(d, sizeof d, "frames at +0, +%.0f, +%.0f cents", up1, up2);
    report("FM arpeggio steps through its chord a frame at a time", fabs(up1 - 400) < 5 && fabs(up2 - 700) < 5, d);
}

/// One kit drum alone on [model], polyphony on, machine filters as the
/// player hears them: how long it rings (ms until its 10 ms level falls
/// 30 dB under its peak) and its peak level in dB.
static void drum_shape(int model, int key, double* ring_ms, double* peak_db) {
    gf_chip_params p;
    gf_chip_default_params(&p);
    p.model = model;
    p.channel = GF_CHIP_CH_KIT;
    p.voices = GF_CHIP_VOICES;
    gf_chip* c = make(SR, &p);
    gf_chip_note_on(c, key, 100);
    const int n = SR * 3 / 2, win = SR / 100;
    float* x = render(c, n);
    double env[150], top = 0;
    int at = 0;
    for (int w = 0; w < n / win; ++w) {
        env[w] = rms(x + w * win, win);
        if (env[w] > top) { top = env[w]; at = w; }
    }
    int end = n / win;
    for (int w = at; w < n / win; ++w) {
        if (env[w] < top * 0.0316) { end = w; break; }
    }
    *ring_ms = end * 10.0;
    *peak_db = db(top);
    free(x);
    gf_chip_destroy(c);
}

/// Teeth of the long guiro on [model] in its first 200 ms: rises of its
/// 1 ms level through half the loudest around it, while it still sounds.
static int guiro_teeth(int model) {
    gf_chip_params p;
    gf_chip_default_params(&p);
    p.model = model;
    p.channel = GF_CHIP_CH_KIT;
    p.voices = GF_CHIP_VOICES;
    gf_chip* c = make(SR, &p);
    gf_chip_note_on(c, 74, 110);
    const int win = SR / 1000, wins = 200;
    float* x = render(c, win * wins);
    double env[200], top = 0;
    for (int w = 0; w < wins; ++w) {
        env[w] = rms(x + w * win, win);
        if (env[w] > top) top = env[w];
    }
    // Against the loudest of the 20 ms around: the scrape fades as it goes.
    int teeth = 0;
    for (int w = 1; w < wins; ++w) {
        double local = 0;
        for (int k = w - 10; k <= w + 10; ++k) {
            if (k >= 0 && k < wins && env[k] > local) local = env[k];
        }
        if (local < top * 0.03) continue;
        if (env[w - 1] < local * 0.5 && env[w] >= local * 0.5) ++teeth;
    }
    free(x);
    gf_chip_destroy(c);
    return teeth;
}

/// A guiro is a scrape over ridges: its noise (or FM carrier) cut on and
/// off at 70 teeth a second, quicker than every other frame (30 a second),
/// which sounded too sparse.
static void test_guiro_rasp(void) {
    char d[200];
    int lo = 1000, hi = 0, lo_model = 0;
    for (int m = 0; m < GF_CHIP_MODEL_COUNT; ++m) {
        const int t = guiro_teeth(m);
        if (t < lo) { lo = t; lo_model = m; }
        if (t > hi) hi = t;
    }
    snprintf(d, sizeof d, "%d to %d teeth in 200 ms (fewest on chip %d), 14 expected", lo, hi, lo_model);
    report("the long guiro rasps at about 70 teeth a second", lo >= 11 && hi <= 16, d);
}

/// The hand drums and bells of a salsa ring briefly, as played: a long
/// ring smears a fast montuno. Measured against the General MIDI
/// soundfont's (open conga 190 ms, bongos 70-100 ms, cowbell 90 ms,
/// timbales 210-230 ms), with some room for each chip's volume steps. And
/// the jazz ride sits well under the kick, where a drummer plays it.
static void test_latin_and_ride(void) {
    static const struct { int key; double max_ms; const char* name; } kKeys[] = {
        {75, 120, "claves"}, {56, 160, "cowbell"}, {60, 200, "high bongo"},
        {61, 160, "low bongo"}, {62, 140, "muted conga"}, {63, 320, "open conga"},
        {64, 300, "low conga"}, {65, 400, "high timbale"}, {66, 400, "low timbale"},
    };
    char d[240];
    int worst_key = 0, worst_model = 0;
    double worst = 0;
    for (int m = 0; m < GF_CHIP_MODEL_COUNT; ++m) {
        for (size_t k = 0; k < sizeof kKeys / sizeof kKeys[0]; ++k) {
            double ms, pk;
            drum_shape(m, kKeys[k].key, &ms, &pk);
            const double over = ms / kKeys[k].max_ms;
            if (over > worst) { worst = over; worst_key = (int)k; worst_model = m; }
        }
    }
    snprintf(d, sizeof d, "longest against its bar: %s on chip %d, %.0f %% of its limit",
             kKeys[worst_key].name, worst_model, worst * 100);
    report("latin percussion rings briefly on every chip", worst <= 1.0, d);

    double gap_min = 1e9;
    int gap_model = 0;
    for (int m = 0; m < GF_CHIP_MODEL_COUNT; ++m) {
        double ms, kick, ride;
        drum_shape(m, 36, &ms, &kick);
        drum_shape(m, 51, &ms, &ride);
        if (kick - ride < gap_min) { gap_min = kick - ride; gap_model = m; }
    }
    snprintf(d, sizeof d, "smallest gap: %.1f dB on chip %d", gap_min, gap_model);
    report("the ride sits at least 10 dB under the kick", gap_min >= 10.0, d);

    // The FM crashes once rang louder than the kick, a harsh metal over the
    // groove: they stay under it, as a drummer plays them.
    gap_min = 1e9;
    int gap_key = 0;
    const int fm_models[2] = {GF_CHIP_YM2612, GF_CHIP_YM3812};
    const int cymbals[4] = {49, 52, 55, 57};
    for (int m = 0; m < 2; ++m) {
        double ms, kick, cym;
        drum_shape(fm_models[m], 36, &ms, &kick);
        for (int k = 0; k < 4; ++k) {
            drum_shape(fm_models[m], cymbals[k], &ms, &cym);
            if (kick - cym < gap_min) { gap_min = kick - cym; gap_model = fm_models[m]; gap_key = cymbals[k]; }
        }
    }
    snprintf(d, sizeof d, "smallest gap: %.1f dB, key %d on chip %d", gap_min, gap_key, gap_model);
    report("FM cymbals sit at least 8 dB under the kick", gap_min >= 8.0, d);
}

static void test_fm_kit(void) {
    char d[200];
    gf_chip_params p = plain(GF_CHIP_YM2612, GF_CHIP_CH_KIT);
    p.voices = GF_CHIP_VOICES;
    gf_chip* c = make(SR, &p);
    gf_chip_note_on(c, 36, 127);
    const double h0 = gf_chip_debug_voice_hz(c, 0);
    skip(c, SR / 20);
    const double h1 = gf_chip_debug_voice_hz(c, 0);
    float* x = render(c, SR / 10);
    const double body = rms(x, SR / 10);
    free(x);
    skip(c, SR);
    snprintf(d, sizeof d, "%.0f Hz, then %.0f Hz after 50 ms, %.1f dB; voices after 1 s: %d",
             h0, h1, db(body), gf_chip_debug_active_voices(c));
    report("FM kick falls in pitch and dies by itself", h1 < h0 * 0.6 && body > 0.01 && gf_chip_debug_active_voices(c) == 0, d);

    gf_chip_note_on(c, 46, 127);
    skip(c, SR / 50);
    gf_chip_note_on(c, 42, 127);
    skip(c, SR / 5);
    const int hats = gf_chip_debug_active_voices(c);
    gf_chip_destroy(c);
    snprintf(d, sizeof d, "voices 200 ms after the closed hat: %d", hats);
    report("FM closed hat chokes the open hat", hats == 0, d);

    // Every drum of the kit sounds, on both chips.
    const int models[2] = {GF_CHIP_YM2612, GF_CHIP_YM3812};
    int quiet = 0, worst_key = 0;
    double worst = 1;
    for (int m = 0; m < 2; ++m) {
        p.model = models[m];
        for (int key = 35; key <= 87; ++key) {
            c = make(SR, &p);
            gf_chip_note_on(c, key, 127);
            x = render(c, SR / 20);
            const double r = rms(x, SR / 20);
            free(x);
            gf_chip_destroy(c);
            if (r < 0.01) quiet++;
            if (r < worst) { worst = r; worst_key = key; }
        }
    }
    snprintf(d, sizeof d, "quietest: key %d at %.1f dB over its first 50 ms", worst_key, db(worst));
    report("every FM drum sounds on both chips", quiet == 0, d);
}

/// Share of [x]'s power above [hz], dB (the first 16384 samples).
static double share_above(const float* x, double hz) {
    const int n = 16384;
    gf_fft f;
    gf_fft_init(&f, n);
    float* buf = calloc((size_t)n * 2, sizeof(float));
    for (int i = 0; i < n; ++i) buf[2 * i] = (float)(x[i] * (0.5 - 0.5 * cos(2 * M_PI * i / (n - 1))));
    gf_fft_execute(&f, buf, 0);
    double all = 0, above = 0;
    for (int k = 1; k < n / 2; ++k) {
        const double pw = (double)buf[2 * k] * buf[2 * k] + (double)buf[2 * k + 1] * buf[2 * k + 1];
        all += pw;
        if (k * (double)SR / n > hz) above += pw;
    }
    free(buf);
    gf_fft_free(&f);
    return 10.0 * log10(above / (all + 1e-30) + 1e-30);
}

/// The FM kit's hats and cymbals once had a quarter of their power above
/// 10 kHz, noise that pierced the ears: the kit's low-pass keeps it near
/// the sampled kit's share.
static void test_fm_kit_treble(void) {
    char d[200];
    const int models[2] = {GF_CHIP_YM2612, GF_CHIP_YM3812};
    const int keys[6] = {42, 46, 49, 52, 55, 57};
    double worst = -1e9;
    int worst_key = 0, worst_model = 0;
    for (int m = 0; m < 2; ++m) {
        for (int k = 0; k < 6; ++k) {
            gf_chip_params p = plain(models[m], GF_CHIP_CH_KIT);
            p.voices = GF_CHIP_VOICES;
            gf_chip* c = make(SR, &p);
            gf_chip_note_on(c, keys[k], 110);
            float* x = render(c, 16384);
            const double share = share_above(x, 10000.0);
            free(x);
            gf_chip_destroy(c);
            if (share > worst) { worst = share; worst_key = keys[k]; worst_model = models[m]; }
        }
    }
    snprintf(d, sizeof d, "most treble: key %d on chip %d, %.1f dB of its power above 10 kHz", worst_key, worst_model, worst);
    report("FM hats and cymbals keep their treble tame", worst <= -12.0, d);
}

/// Share of [x]'s power within 60 Hz of its strongest frequency, from
/// [a] to [b] seconds: near 1 for a pure tone, small for noise.
static double tone_share(const float* x, double a, double b) {
    const int n = 65536;
    const int from = (int)(a * SR), len = (int)((b - a) * SR) < n ? (int)((b - a) * SR) : n;
    gf_fft f;
    gf_fft_init(&f, n);
    float* buf = calloc((size_t)n * 2, sizeof(float));
    for (int i = 0; i < len; ++i) buf[2 * i] = (float)(x[from + i] * (0.5 - 0.5 * cos(2 * M_PI * i / (len - 1))));
    gf_fft_execute(&f, buf, 0);
    const double bin = (double)SR / n;
    double all = 0, top = 0;
    int k_top = 1;
    for (int k = 1; k < n / 2; ++k) {
        const double pw = (double)buf[2 * k] * buf[2 * k] + (double)buf[2 * k + 1] * buf[2 * k + 1];
        all += pw;
        if (pw > top) { top = pw; k_top = k; }
    }
    const int span = (int)(60.0 / bin);
    double near = 0;
    for (int k = k_top - span; k <= k_top + span; ++k) {
        if (k < 1 || k >= n / 2) continue;
        near += (double)buf[2 * k] * buf[2 * k] + (double)buf[2 * k + 1] * buf[2 * k + 1];
    }
    free(buf);
    gf_fft_free(&f);
    return near / (all + 1e-30);
}

/// A cymbal's tail once turned into one pure high note for two seconds, a
/// whistle: its modulator, fading into a sine, left the carrier clean. The
/// modulator now lets go after the carrier, and the tail stays noise.
static void test_fm_cymbal_tail(void) {
    char d[200];
    const int models[2] = {GF_CHIP_YM2612, GF_CHIP_YM3812};
    const int keys[3] = {49, 52, 57};
    double worst = 0;
    int worst_key = 0, worst_model = 0;
    for (int m = 0; m < 2; ++m) {
        for (int k = 0; k < 3; ++k) {
            gf_chip_params p = plain(models[m], GF_CHIP_CH_KIT);
            p.voices = GF_CHIP_VOICES;
            // Without the grain: the YM2612's grain cuts the tail short once
            // its ladder takes over (test_fm_grain_tail), which would leave
            // too little tail to measure here.
            p.fm_grain = 0;
            gf_chip* c = make(SR, &p);
            gf_chip_note_on(c, keys[k], 110);
            float* x = render(c, SR * 3);
            const double share = tone_share(x, 0.8, 2.5);
            free(x);
            gf_chip_destroy(c);
            if (share > worst) { worst = share; worst_key = keys[k]; worst_model = models[m]; }
        }
    }
    snprintf(d, sizeof d, "most tonal tail: key %d on chip %d, %.0f %% in one tone", worst_key, worst_model, worst * 100);
    report("FM cymbal tails stay noise, not a whistle", worst <= 0.3, d);
}

/// Milliseconds from the release of a chord to silence, on the YM2612 with
/// ([grain] 1) or without its DAC grain, with the default piano patch.
static double tail_ms(int grain) {
    gf_chip_params p;
    gf_chip_default_params(&p);
    p.model = GF_CHIP_YM2612;
    p.channel = GF_CHIP_CH_FM;
    p.voices = GF_CHIP_VOICES;
    p.fm_grain = grain;
    gf_chip* c = make(SR, &p);
    const int notes[3] = {60, 64, 67};
    for (int k = 0; k < 3; ++k) gf_chip_note_on(c, notes[k], 100);
    skip(c, SR);
    for (int k = 0; k < 3; ++k) gf_chip_note_off(c, notes[k]);
    float buf[256];
    int n = 0, last_loud = 0;
    while (n < SR * 4) {
        gf_chip_process(c, buf, 256);
        if (rms(buf, 256) > 1e-4) last_loud = n;  // -80 dB
        n += 256;
    }
    gf_chip_destroy(c);
    return last_loud * 1000.0 / SR;
}

/// The YM2612's DAC ladder turned every fading tail into a nasal buzz, held
/// at about -50 dB for up to 1.5 s, like a sustain pedal: the tail is cut
/// once the buzz takes over, so it ends about when the clean chip's does.
static void test_fm_grain_tail(void) {
    char d[200];
    const double clean = tail_ms(0), grain = tail_ms(1);
    snprintf(d, sizeof d, "silence %.0f ms after the release with the grain, %.0f ms without", grain, clean);
    report("YM2612 grain: no buzzing tail after the release", grain <= clean + 150.0, d);
    // The crash: its quiet end (2 to 2.5 s) sat on the ladder's buzz at
    // about -56 dB; the clean chip is near -75 dB there.
    gf_chip_params p;
    gf_chip_default_params(&p);
    p.model = GF_CHIP_YM2612;
    p.channel = GF_CHIP_CH_KIT;
    p.dac = 0;
    p.voices = GF_CHIP_VOICES;
    p.fm_grain = 1;
    gf_chip* c = make(SR, &p);
    gf_chip_note_on(c, 49, 110);
    float* x = render(c, SR * 5 / 2);
    const double end = db(rms(x + SR * 2, SR / 2));
    free(x);
    gf_chip_destroy(c);
    snprintf(d, sizeof d, "crash from 2 to 2.5 s: %.0f dB", end);
    report("YM2612 grain: no buzzing crash tail", end < -65.0, d);
}

// ─── 11. FM shaping: extinction, key scaling, detune, LFO ──────────────────

/// RMS of [x] from second [a] to second [b].
static double rms_span(const float* x, double a, double b) {
    return rms(x + (int)(a * SR), (int)((b - a) * SR));
}

/// Frequency of the pure tone in [x] between samples [a] and [b], from its
/// first and last rising zero crossings, interpolated between samples.
static double zc_hz(const float* x, int a, int b) {
    double first = -1, last = -1;
    int count = 0;
    for (int i = a + 1; i < b; ++i) {
        if (x[i - 1] < 0 && x[i] >= 0) {
            const double t = i - 1 + x[i - 1] / (x[i - 1] - x[i]);
            if (first < 0) first = t;
            last = t;
            count++;
        }
    }
    return count > 1 ? (count - 1) * (double)SR / (last - first) : 0.0;
}

/// Renders [secs] seconds of [note] held on [p].
static float* fm_hold(const gf_chip_params* p, int note, double secs) {
    gf_chip* c = make(SR, p);
    gf_chip_note_on(c, note, 127);
    float* x = render(c, (int)(secs * SR));
    gf_chip_destroy(c);
    return x;
}

/// Milliseconds a held sine on [model] takes, once released, to fall 24 dB
/// with Release at [knob]; the YM2612 without its DAC's grain, whose
/// ladder would hold the tail up. -1 when it does not within 4 s.
static double fm_release_ms(int model, float knob) {
    gf_chip_params p = fm_sine(model, 1);
    p.fm_grain = 0;
    p.fm.op[0].release = knob;
    gf_chip* c = make(SR, &p);
    gf_chip_note_on(c, 60, 127);
    skip(c, SR / 2);
    float* held = render(c, SR / 50);
    const double ref = rms(held, SR / 50);
    free(held);
    gf_chip_note_off(c, 60);
    double ms = -1;
    for (int b = 0; b < 800; ++b) {
        float* x = render(c, SR / 200);  // 5 ms
        const double v = rms(x, SR / 200);
        free(x);
        if (v < ref * 0.063) { ms = (b + 1) * 5.0; break; }
    }
    gf_chip_destroy(c);
    return ms;
}

static void test_fm_shaping(void) {
    printf("\n11. FM shaping\n");
    char d[200];

    // Extinction: a held sine keeps its level, or fades while held.
    for (int m = 0; m < 2; ++m) {
        const int model = m ? GF_CHIP_YM3812 : GF_CHIP_YM2612;
        gf_chip_params p = fm_sine(model, 1);
        float* x = fm_hold(&p, 69, 2.0);
        const double held = rms_span(x, 1.8, 2.0) / rms_span(x, 0.2, 0.4);
        free(x);
        p.fm.op[0].extinction = 0.8f;
        x = fm_hold(&p, 69, 2.0);
        const double faded = rms_span(x, 1.8, 2.0) / rms_span(x, 0.2, 0.4);
        free(x);
        snprintf(d, sizeof d, "level at 2 s against 0.3 s: %.1f dB held, %.1f dB with Extinction", db(held), db(faded));
        report(m ? "YM3812 Extinction fades a held note" : "YM2612 Extinction fades a held note",
               fabs(db(held)) < 1.0 && db(faded) < -12.0, d);
    }

    // Key scaling: a high note's envelope runs faster.
    {
        gf_chip_params p = fm_sine(GF_CHIP_YM2612, 1);
        p.fm.op[0].sustain = 0.0f;
        p.fm.op[0].decay = 0.6f;
        float* x = fm_hold(&p, 96, 1.0);
        const double plain_decay = rms_span(x, 0.4, 0.5) / rms_span(x, 0.0, 0.05);
        free(x);
        p.fm.op[0].key_scale = 3;
        x = fm_hold(&p, 96, 1.0);
        const double scaled = rms_span(x, 0.4, 0.5) / rms_span(x, 0.0, 0.05);
        free(x);
        snprintf(d, sizeof d, "C7 at 0.45 s: %.1f dB without, %.1f dB with full key scaling", db(plain_decay), db(scaled));
        report("key scaling shortens a high note's decay", db(scaled) < db(plain_decay) - 6.0, d);
    }

    // Detune: +3 sharpens, -3 flattens, by a few cents.
    {
        gf_chip_params p = fm_sine(GF_CHIP_YM2612, 1);
        double hz[3];
        for (int k = 0; k < 3; ++k) {
            p.fm.op[0].detune = (k - 1) * 3;
            float* x = fm_hold(&p, 69, 1.0);
            hz[k] = zc_hz(x, SR / 10, SR);
            free(x);
        }
        const double down = 1200 * log2(hz[0] / hz[1]), up = 1200 * log2(hz[2] / hz[1]);
        snprintf(d, sizeof d, "A4: %.1f cents at -3, %+.1f cents at +3", down, up);
        report("detune pulls an operator a hair off the note", down < -0.5 && up > 0.5 && fabs(up) < 30, d);
    }

    // Tremolo: the LFO rocks the level of the operators that take it.
    {
        gf_chip_params p = fm_sine(GF_CHIP_YM2612, 1);
        p.fm.tremolo = 1.0f;
        p.fm.lfo_rate = 3;
        double swing[2];
        for (int on = 0; on < 2; ++on) {
            p.fm.op[0].tremolo = on;
            float* x = fm_hold(&p, 69, 1.2);
            double lo = 1e9, hi = 0;
            for (double t = 0.2; t < 1.15; t += 0.01) {
                const double r = rms_span(x, t, t + 0.01);
                lo = fmin(lo, r);
                hi = fmax(hi, r);
            }
            swing[on] = db(hi / lo);
            free(x);
        }
        snprintf(d, sizeof d, "level swing: %.1f dB off, %.1f dB on", swing[0], swing[1]);
        report("tremolo moves the level of its operator only", swing[0] < 1.0 && swing[1] > 6.0, d);
    }

    // Vibrato: the Vibrato knob drives the chip's LFO.
    {
        gf_chip_params p = fm_sine(GF_CHIP_YM2612, 1);
        p.vibrato = 1.0f;
        p.fm.lfo_rate = 3;
        float* x = fm_hold(&p, 69, 1.2);
        double lo = 1e9, hi = 0;
        for (int a = SR / 5; a + SR / 50 < (int)(1.15 * SR); a += SR / 100) {
            const double h = zc_hz(x, a, a + SR / 50);
            if (h <= 0) continue;
            lo = fmin(lo, h);
            hi = fmax(hi, h);
        }
        free(x);
        const double spread = 1200 * log2(hi / lo);
        snprintf(d, sizeof d, "pitch swings over %.0f cents", spread);
        report("FM vibrato runs on the chip's LFO", spread > 20.0, d);
    }

    // Release: the same knob lasts as long on both chips (the YM2612's
    // release field runs one step faster to match the YM3812's).
    for (int k = 0; k < 2; ++k) {
        const float knob = k ? 0.5f : 0.3f;
        const double y2612 = fm_release_ms(GF_CHIP_YM2612, knob);
        const double y3812 = fm_release_ms(GF_CHIP_YM3812, knob);
        snprintf(d, sizeof d, "release %.1f: YM2612 %.0f ms, YM3812 %.0f ms to -24 dB", knob, y2612, y3812);
        report("FM release lasts as long on both chips", y2612 > 0 && fabs(y2612 / y3812 - 1.0) < 0.2, d);
    }
}

static void test_fm_cost(void) {
    char d[200];
    const int models[2] = {GF_CHIP_YM2612, GF_CHIP_YM3812};
    for (int m = 0; m < 2; ++m) {
        gf_chip_params p;
        gf_chip_default_params(&p);
        p.model = models[m];
        p.channel = GF_CHIP_CH_FM;
        p.voices = GF_CHIP_VOICES;
        p.vibrato = 1.0f;
        p.fm.op[1].sustain = p.fm.op[3].sustain = 1.0f;
        gf_chip* c = make(SR, &p);
        const int n = gf_chip_fm_channels(m ? GF_CHIP_FM_YM3812 : GF_CHIP_FM_YM2612);
        for (int k = 0; k < n; ++k) gf_chip_note_on(c, 60 + k * 2, 100);
        const int secs = 10;
        float buf[256];
        const clock_t t0 = clock();
        for (int b = 0; b < secs * SR / 256; ++b) gf_chip_process(c, buf, 256);
        const double used = (double)(clock() - t0) / CLOCKS_PER_SEC;
        gf_chip_destroy(c);
        snprintf(d, sizeof d, "%d voices: %.0fx real time", n, secs / used);
        // 2.5 %: the YM2612 runs at 50-53x on the development laptop, too
        // close to a 2 % bar for a timing that moves with the machine's load.
        report(m ? "YM3812, every channel, costs under 2.5 % of a core" : "YM2612, every channel, costs under 2.5 % of a core",
               secs / used > 40.0, d);
    }
}

// ─── 13. The 6581 ───────────────────────────────────────────────────────────

/// Settings for measuring the 6581: one wave, the envelope held full, no
/// filter, exact pitch, no machine filters.
static gf_chip_params sid_plain(int waves) {
    gf_chip_params p = plain(GF_CHIP_SID6581, GF_CHIP_CH_VOICE);
    p.sid.waves = waves;
    p.sid.attack = 0;
    p.sid.decay = 0;
    p.sid.sustain = 15;
    p.sid.release = 0;
    p.sid.filter = 0;
    p.sid.pwm_depth = 0.0f;
    return p;
}

/// Renders 16384 samples of [note] on [p], 0.1 s after the key went down.
static float* sid_take(const gf_chip_params* p, int note) {
    gf_chip* c = make(SR, p);
    gf_chip_note_on(c, note, 127);
    skip(c, SR / 10);
    float* x = render(c, 16384);
    gf_chip_destroy(c);
    return x;
}

/// Power of the [h]th harmonic of [hz] in [x] (16384 samples), against the
/// fundamental's, in dB.
static double harmonic_db(const float* x, double hz, int h) {
    const int n = 16384;
    double* win = malloc(sizeof(double) * n);
    for (int i = 0; i < n; ++i) win[i] = 0.5 - 0.5 * cos(2 * M_PI * i / n);
    const double r = dft_power(x, win, n, hz * h, SR) / (dft_power(x, win, n, hz, SR) + 1e-30);
    free(win);
    return 10.0 * log10(r + 1e-30);
}

/// Times of a lone voice's envelope, in milliseconds read every
/// millisecond: [rise] from the key going down to the top, [fall] from the
/// top to silence (the key held), and [rel] from the key going up after
/// [hold] seconds to silence.
static void sid_env_ms(const gf_chip_sid_patch* patch, double hold, double* rise, double* fall, double* rel) {
    gf_chip_sid_voice v;
    gf_chip_sid_voice_reset(&v);
    gf_chip_sid_gate(&v, 1);
    float scratch[48];
    const int up_at = (int)(hold * 1000.0);
    int top = -1;
    *rise = *fall = *rel = -1;
    for (int ms = 1; ms < 60000; ++ms) {
        if (ms == up_at) gf_chip_sid_gate(&v, 0);
        memset(scratch, 0, sizeof scratch);
        gf_chip_sid_render(&v, patch, 440.0, 0.5f, SR, 1.0f, scratch, 48);
        const float l = gf_chip_sid_level(&v);
        // The top: a fast decay may already have taken a few steps off it
        // within the millisecond.
        if (top < 0 && l >= 0.97f) { top = ms; *rise = ms; }
        if (top >= 0 && *fall < 0 && ms < up_at && l <= 0.004f) *fall = ms - top;
        if (ms >= up_at && l <= 0.004f) { *rel = ms - up_at; return; }
    }
}

static void test_sid(void) {
    printf("\n13. 6581\n");
    char d[200];

    // Each wave in tune, A1 to A7, at three rates.
    const struct { const char* name; int waves; } waves[] = {
        {"6581 triangle", GF_CHIP_SID_TRI}, {"6581 saw", GF_CHIP_SID_SAW}, {"6581 pulse 50 %", GF_CHIP_SID_PULSE},
    };
    const double rates[] = {44100, 48000, 96000};
    for (size_t k = 0; k < 3; ++k) {
        gf_chip_params p = sid_plain(waves[k].waves);
        double worst = 0;
        int worst_note = 0;
        for (int r = 0; r < 3; ++r) {
            for (int note = 33; note <= 105; note += 8) {
                const double e = fabs(pitch_error(rates[r], &p, note, note_hz(note)));
                if (e > worst) { worst = e; worst_note = note; }
            }
        }
        snprintf(d, sizeof d, "worst %.2f cents (note %d), A1 to A7 at 44.1/48/96 kHz", worst, worst_note);
        report(waves[k].name, worst < 1.0, d);
    }

    // Authentic pitch: E1 on the 16-bit register, PAL clock.
    gf_chip_params p = sid_plain(GF_CHIP_SID_SAW);
    p.authentic_pitch = 1;
    const double reg_hz = floor(note_hz(28) * 16777216.0 / 985248.0 + 0.5) * 985248.0 / 16777216.0;
    const double ea = pitch_error(SR, &p, 28, reg_hz);
    snprintf(d, sizeof d, "%.2f cents from the register's %.3f Hz (%.2f cents from E1)", ea, reg_hz, 1200.0 * log2(reg_hz / note_hz(28)));
    report("6581 E1 lands on its frequency register", fabs(ea) < 0.5, d);

    // Aliasing: saw and thin pulse at C7, sync at C6, against naive waves.
    const double c7 = note_hz(96), c6 = note_hz(84);
    p = sid_plain(GF_CHIP_SID_SAW);
    float* x = sid_take(&p, 96);
    const double saw = alias_db(x, c7);
    free(x);
    p = sid_plain(GF_CHIP_SID_PULSE);
    p.sid.pw = 0.125f;
    x = sid_take(&p, 96);
    const double pul = alias_db(x, c7);
    free(x);
    p = sid_plain(GF_CHIP_SID_SAW);
    p.sid.sync = 1;
    p.sid.semis = 19;
    x = sid_take(&p, 84);
    const double syn = alias_db(x, c6);
    free(x);
    float* naive = malloc(sizeof(float) * 16384);
    for (int i = 0; i < 16384; ++i) naive[i] = (float)(0.3 * (2.0 * fmod(i * c7 / SR, 1.0) - 1.0));
    const double saw_raw = alias_db(naive, c7);
    const double ratio = pow(2.0, 19.0 / 12.0);
    for (int i = 0; i < 16384; ++i) naive[i] = (float)(0.3 * (2.0 * fmod(fmod(i * c6 / SR, 1.0) * ratio, 1.0) - 1.0));
    const double syn_raw = alias_db(naive, c6);
    free(naive);
    snprintf(d, sizeof d, "saw %.1f dB (naive %.1f), pulse 12.5 %% %.1f dB, sync at C6 %.1f dB (naive %.1f)",
             -saw, -saw_raw, -pul, -syn, -syn_raw);
    // Sync jumps anywhere in the cycle, at C6 three octaves of harmonics
    // up: the two-sample BLEP keeps it 15 dB under naive sync.
    report("6581 saw, pulse and sync keep their aliases low", saw < -30 && pul < -30 && syn < -25 && saw < saw_raw - 10 && syn < syn_raw - 15, d);

    // The ADSR at the chip's times: attack 4 is 38 ms from silence to the
    // top; decay 6 is 204 ms from the top to silence; release 9, 750 ms.
    gf_chip_sid_patch env = p.sid;
    env.attack = 4; env.decay = 6; env.sustain = 0; env.release = 9;
    double att, dec, rel, unused;
    sid_env_ms(&env, 2.0, &att, &dec, &unused);
    env.sustain = 15; env.attack = 0;
    sid_env_ms(&env, 0.1, &unused, &unused, &rel);
    env.sustain = 10; env.decay = 0;
    gf_chip_sid_voice sv;
    gf_chip_sid_voice_reset(&sv);
    gf_chip_sid_gate(&sv, 1);
    float scratch[4800];
    memset(scratch, 0, sizeof scratch);
    gf_chip_sid_render(&sv, &env, 440.0, 0.5f, SR, 1.0f, scratch, 4800);
    const float held = gf_chip_sid_level(&sv);
    snprintf(d, sizeof d, "attack %.0f ms (38), decay %.0f ms (204), release %.0f ms (750), sustain 10 holds at %.3f (0.667)", att, dec, rel, held);
    report("6581 ADSR runs at the chip's times", fabs(att - 38) < 4 && fabs(dec - 204) < 25 && fabs(rel - 750) < 75 && fabs(held - 170.0f / 255.0f) < 0.005f, d);

    // The filter: low pass darkens a saw, high pass brightens it, all three
    // together let it through (on the clean 8580).
    p = sid_plain(GF_CHIP_SID_SAW);
    p.sid.model8580 = 1;
    p.sid.resonance = 0.0f;
    p.sid.cutoff = 0.45f;  // about 450 Hz
    gf_chip_params q = p;
    float* dry = sid_take(&q, 45);
    const double c_dry = centroid(dry), r_dry = rms(dry, 16384);
    q.sid.filter = GF_CHIP_SID_LP;
    x = sid_take(&q, 45);
    const double c_lp = centroid(x);
    free(x);
    q.sid.filter = GF_CHIP_SID_HP;
    x = sid_take(&q, 45);
    const double c_hp = centroid(x);
    free(x);
    q.sid.filter = GF_CHIP_SID_LP | GF_CHIP_SID_BP | GF_CHIP_SID_HP;
    x = sid_take(&q, 45);
    const double r_all = rms(x, 16384);
    free(x);
    free(dry);
    snprintf(d, sizeof d, "centroid: dry %.0f Hz, low pass %.0f, high pass %.0f; all three %.2f dB from dry", c_dry, c_lp, c_hp, db(r_all / r_dry));
    report("6581 filter: low darkens, high brightens, all three pass", c_lp < c_dry * 0.6 && c_hp > c_dry * 1.3 && fabs(db(r_all / r_dry)) < 0.5, d);

    // The filter envelope: closed cutoff, the envelope opening it and the
    // decay closing it again: bright at first, dark later.
    q = sid_plain(GF_CHIP_SID_SAW);
    q.sid.filter = GF_CHIP_SID_LP;
    q.sid.cutoff = 0.1f;
    q.sid.filter_env = 1.0f;
    q.sid.decay = 9;
    q.sid.sustain = 4;
    gf_chip* c = make(SR, &q);
    gf_chip_note_on(c, 45, 127);
    x = render(c, 16384);
    const double h_early = harmonic_db(x, note_hz(45), 8);
    free(x);
    skip(c, SR * 2);
    x = render(c, 16384);
    const double h_late = harmonic_db(x, note_hz(45), 8);
    free(x);
    gf_chip_destroy(c);
    snprintf(d, sizeof d, "eighth harmonic %.1f dB under the note on the attack, %.1f dB two seconds later", -h_early, -h_late);
    report("6581 filter follows the envelope", h_early > h_late + 12.0, d);

    // Resonance: a band pass rings louder at the cutoff.
    q = sid_plain(GF_CHIP_SID_SAW);
    q.sid.model8580 = 1;
    q.sid.filter = GF_CHIP_SID_LP;
    q.sid.cutoff = 0.5f;
    q.sid.resonance = 0.0f;
    x = sid_take(&q, 45);
    const double r0 = rms(x, 16384);
    free(x);
    q.sid.resonance = 1.0f;
    x = sid_take(&q, 45);
    const double r1 = rms(x, 16384);
    free(x);
    snprintf(d, sizeof d, "low pass at full resonance %.1f dB over none", db(r1 / r0));
    report("6581 resonance lifts the cutoff", r1 > r0 * 1.2, d);

    // Ring modulation: partials off the note's harmonics. Sync: the note's
    // own pitch, brighter.
    q = sid_plain(GF_CHIP_SID_TRI);
    x = sid_take(&q, 57);
    const double plain_inh = alias_db(x, note_hz(57));
    const double c_tri = centroid(x);
    free(x);
    q.sid.ring = 1;
    q.sid.semis = 7;
    x = sid_take(&q, 57);
    const double ring_inh = alias_db(x, note_hz(57));
    free(x);
    q.sid.ring = 0;
    q.sid.sync = 1;
    q.sid.semis = 19;
    const double sync_cents = pitch_error(SR, &q, 57, note_hz(57));
    x = sid_take(&q, 57);
    const double c_sync = centroid(x);
    free(x);
    snprintf(d, sizeof d, "off-harmonic share: plain %.1f dB, ring %.1f dB; sync %.2f cents off, centroid %.0f Hz (plain %.0f)",
             plain_inh, ring_inh, sync_cents, c_sync, c_tri);
    report("6581 ring is inharmonic, sync keeps the pitch and brightens", ring_inh > -15 && plain_inh < -40 && fabs(sync_cents) < 1.0 && c_sync > c_tri * 2, d);

    // Combined waves: quieter than either, more so on the 6581.
    q = sid_plain(GF_CHIP_SID_SAW);
    x = sid_take(&q, 57);
    const double r_saw = rms(x, 16384);
    free(x);
    q.sid.waves = GF_CHIP_SID_SAW | GF_CHIP_SID_PULSE;
    q.sid.pw = 0.5f;
    x = sid_take(&q, 57);
    const double r_6581 = rms(x, 16384);
    free(x);
    q.sid.model8580 = 1;
    x = sid_take(&q, 57);
    const double r_8580 = rms(x, 16384);
    free(x);
    snprintf(d, sizeof d, "saw + pulse: 6581 %.1f dB, 8580 %.1f dB, against the saw alone", db(r_6581 / r_saw), db(r_8580 / r_saw));
    report("6581 combined waves: quieter, more so than the 8580", r_6581 < r_8580 && r_8580 < r_saw * 1.05 && r_6581 > 0.01, d);

    // PWM: a 50 % pulse has no even harmonics; swinging its width brings
    // them in.
    q = sid_plain(GF_CHIP_SID_PULSE);
    q.sid.pw = 0.5f;
    x = sid_take(&q, 57);
    const double h2_still = harmonic_db(x, note_hz(57), 2);
    free(x);
    q.sid.pwm_depth = 1.0f;
    q.sid.pwm_rate = 0.5f;
    x = sid_take(&q, 57);
    const double h2_pwm = harmonic_db(x, note_hz(57), 2);
    free(x);
    snprintf(d, sizeof d, "second harmonic %.1f dB still, %.1f dB with the PWM", h2_still, h2_pwm);
    report("6581 PWM brings in the even harmonics", h2_still < -40 && h2_pwm > -25, d);

    // Noise alone: not periodic, and heard.
    q = sid_plain(GF_CHIP_SID_NOISE);
    x = sid_take(&q, 72);
    const double r_noise = rms(x, 16384);
    free(x);
    snprintf(d, sizeof d, "rms %.1f dB", db(r_noise));
    report("6581 noise sounds", r_noise > 0.05, d);

    // Voices: eight notes, freed once released.
    q = sid_plain(GF_CHIP_SID_PULSE);
    q.voices = 8;
    q.sid.release = 2;
    c = make(SR, &q);
    for (int k = 0; k < 8; ++k) gf_chip_note_on(c, 60 + k, 100);
    skip(c, SR / 10);
    const int playing = gf_chip_debug_active_voices(c);
    for (int k = 0; k < 8; ++k) gf_chip_note_off(c, 60 + k);
    skip(c, SR / 2);
    snprintf(d, sizeof d, "voices: %d playing, %d half a second after release", playing, gf_chip_debug_active_voices(c));
    report("6581 eight voices, freed once released", playing == 8 && gf_chip_debug_active_voices(c) == 0, d);
    gf_chip_destroy(c);

    // Level: a held pulse as loud as the 2A03's.
    q = sid_plain(GF_CHIP_SID_PULSE);
    x = sid_take(&q, 69);
    const double pk_sid = peak_of(x, 16384);
    free(x);
    gf_chip_params n = plain(GF_CHIP_2A03, GF_CHIP_CH_PULSE);
    n.duty = 2;
    x = sid_take(&n, 69);
    const double pk_nes = peak_of(x, 16384);
    free(x);
    snprintf(d, sizeof d, "peak %.3f against the 2A03's %.3f", pk_sid, pk_nes);
    report("6581 voice as loud as the other chips'", fabs(db(pk_sid / pk_nes)) < 3.0, d);

    // Cost: eight high voices, every wave feature and the filter moving.
    q = sid_plain(GF_CHIP_SID_SAW | GF_CHIP_SID_PULSE);
    q.voices = 8;
    q.sid.sync = 1;
    q.sid.ring = 1;
    q.sid.semis = 19;
    q.sid.pwm_depth = 1.0f;
    q.sid.filter = GF_CHIP_SID_LP | GF_CHIP_SID_BP;
    q.sid.filter_env = 1.0f;
    q.sid.decay = 6;
    q.sid.sustain = 4;
    q.vibrato = 1.0f;
    c = make(SR, &q);
    for (int k = 0; k < 8; ++k) gf_chip_note_on(c, 84 + k * 2, 100);
    float buf[256];
    const int secs = 10;
    const clock_t t0 = clock();
    for (int block = 0; block < secs * SR / 256; ++block) gf_chip_process(c, buf, 256);
    const double used = (double)(clock() - t0) / CLOCKS_PER_SEC;
    gf_chip_destroy(c);
    snprintf(d, sizeof d, "%.1f ms of CPU for %d s of audio: %.0fx real time", used * 1000.0, secs, secs / used);
    report("6581 eight voices, every feature on, stay cheap", secs / used > 40.0, d);
}

// ─── 14. The YM2612's sampled drums ─────────────────────────────────────────

/// The YM2612's kit with its drums on the DAC: kit [kit], rate [rate]
/// (0-3), [mix] 0 = one sample at a time, 1 = three.
static gf_chip_params dac_kit(int kit, int rate, int mix) {
    gf_chip_params p = plain(GF_CHIP_YM2612, GF_CHIP_CH_KIT);
    p.voices = GF_CHIP_VOICES;
    p.dac = 1;
    p.dac_kit = kit;
    p.dac_rate = rate;
    p.dac_mix = mix;
    return p;
}

/// The first [n] samples after [key] on [p].
static float* dac_take(const gf_chip_params* p, int key, int n) {
    gf_chip* c = make(SR, p);
    gf_chip_note_on(c, key, 127);
    float* x = render(c, n);
    gf_chip_destroy(c);
    return x;
}

/// RMS of the difference of [a] and [b], against [a]'s RMS, dB.
static double diff_db(const float* a, const float* b, int n) {
    double s = 0;
    for (int i = 0; i < n; ++i) s += ((double)a[i] - b[i]) * ((double)a[i] - b[i]);
    return db(sqrt(s / n)) - db(rms(a, n));
}

/// Milliseconds until the DAC has no sample playing after [key].
static double dac_length_ms(const gf_chip_params* p, int key) {
    gf_chip* c = make(SR, p);
    gf_chip_note_on(c, key, 127);
    int n = 0;
    while (gf_chip_debug_dac_playing(c) > 0 && n < SR * 4) {
        skip(c, 256);
        n += 256;
    }
    gf_chip_destroy(c);
    return n * 1000.0 / SR;
}

static void test_dac(void) {
    printf("\n14. YM2612 sampled drums (DAC)\n");
    char d[220];
    gf_chip_params p = dac_kit(0, 1, 1);

    // A kick goes to the DAC, not to an FM channel, and ends by itself.
    gf_chip* c = make(SR, &p);
    gf_chip_note_on(c, 36, 127);
    const int on_dac = gf_chip_debug_dac_playing(c), on_fm = gf_chip_debug_active_voices(c);
    skip(c, SR / 50);
    float* x = render(c, SR / 10);
    const double body = rms(x, SR / 10);
    free(x);
    skip(c, SR);
    snprintf(d, sizeof d, "DAC %d, FM voices %d; body %.1f dB; samples after 1 s: %d",
             on_dac, on_fm, db(body), gf_chip_debug_dac_playing(c));
    report("kick plays on the DAC and ends by itself", on_dac == 1 && on_fm == 0 && body > 0.01 && gf_chip_debug_dac_playing(c) == 0, d);
    gf_chip_destroy(c);

    // At the FM kit's level: the same kick, sampled or FM, within 6 dB.
    gf_chip_params fm = plain(GF_CHIP_YM2612, GF_CHIP_CH_KIT);
    fm.voices = GF_CHIP_VOICES;
    const int keys[3] = {36, 38, 42};
    const char* names[3] = {"kick", "snare", "closed hat"};
    for (int k = 0; k < 3; ++k) {
        const int n = SR / 10;
        float* a = dac_take(&p, keys[k], n);
        float* b = dac_take(&fm, keys[k], n);
        const double gap = db(rms(a, n)) - db(rms(b, n));
        free(a);
        free(b);
        char name[80];
        snprintf(name, sizeof name, "sampled %s within 6 dB of the FM one", names[k]);
        snprintf(d, sizeof d, "%+.1f dB over the first 100 ms", gap);
        report(name, fabs(gap) <= 6.0, d);
    }

    // The three kits are three sounds.
    {
        const int n = SR / 4;
        gf_chip_params q[3] = {dac_kit(0, 3, 1), dac_kit(1, 3, 1), dac_kit(2, 3, 1)};
        float* k0 = dac_take(&q[0], 36, n);
        float* k1 = dac_take(&q[1], 36, n);
        float* k2 = dac_take(&q[2], 36, n);
        const double d01 = diff_db(k0, k1, n), d02 = diff_db(k0, k2, n), d12 = diff_db(k1, k2, n);
        free(k0); free(k1); free(k2);
        snprintf(d, sizeof d, "kick differences: Rock/Electro %.1f dB, Rock/Heavy %.1f dB, Electro/Heavy %.1f dB", d01, d02, d12);
        report("the three kits sound different", d01 > -6.0 && d02 > -6.0 && d12 > -6.0, d);
    }

    // A lower DAC rate: the same length (same pitch), another sound.
    {
        const gf_chip_params lo = dac_kit(0, 0, 1), hi = dac_kit(0, 3, 1);
        const double l_lo = dac_length_ms(&lo, 38), l_hi = dac_length_ms(&hi, 38);
        const int n = SR / 10;
        float* a = dac_take(&lo, 38, n);
        float* b = dac_take(&hi, 38, n);
        const double diff = diff_db(b, a, n);
        free(a);
        free(b);
        snprintf(d, sizeof d, "snare lasts %.0f ms at 8 kHz, %.0f ms at 26 kHz; difference %.1f dB", l_lo, l_hi, diff);
        report("DAC rate changes the grain, not the pitch", fabs(l_lo - l_hi) < 0.05 * l_hi + 12.0 && diff > -20.0, d);
    }

    // One sample at a time: a hat cuts the kick. Mixed: both play.
    for (int mix = 0; mix < 2; ++mix) {
        gf_chip_params q = dac_kit(0, 1, mix);
        c = make(SR, &q);
        gf_chip_note_on(c, 36, 127);
        skip(c, SR / 50);
        gf_chip_note_on(c, 42, 127);
        const int playing = gf_chip_debug_dac_playing(c);
        gf_chip_destroy(c);
        snprintf(d, sizeof d, "samples playing after kick + hat: %d", playing);
        report(mix ? "three mixed: the hat plays over the kick" : "one at a time: the hat cuts the kick", playing == (mix ? 2 : 1), d);
    }

    // The closed hat chokes the open one.
    c = make(SR, &p);
    gf_chip_note_on(c, 46, 127);
    skip(c, SR / 50);
    gf_chip_note_on(c, 42, 127);
    skip(c, SR / 5);
    snprintf(d, sizeof d, "samples 200 ms after the closed hat: %d", gf_chip_debug_dac_playing(c));
    report("closed hat chokes the open hat on the DAC", gf_chip_debug_dac_playing(c) == 0, d);
    gf_chip_destroy(c);

    // Latin percussion stays FM, on five channels at most: the sixth is the
    // DAC's.
    c = make(SR, &p);
    gf_chip_note_on(c, 63, 127);  // high conga
    const int conga_dac = gf_chip_debug_dac_playing(c), conga_fm = gf_chip_debug_active_voices(c);
    const int latin[8] = {60, 61, 62, 64, 65, 66, 75, 76};
    for (int k = 0; k < 8; ++k) gf_chip_note_on(c, latin[k], 127);
    const int fm_max = gf_chip_debug_active_voices(c);
    gf_chip_destroy(c);
    snprintf(d, sizeof d, "conga: DAC %d, FM %d; nine latin hits use %d FM channels", conga_dac, conga_fm, fm_max);
    report("latin percussion stays FM, on five channels", conga_dac == 0 && conga_fm == 1 && fm_max == 5, d);

    // The YM3812 has no DAC: its kit stays FM whatever the setting.
    gf_chip_params opl = dac_kit(0, 1, 1);
    opl.model = GF_CHIP_YM3812;
    c = make(SR, &opl);
    gf_chip_note_on(c, 36, 127);
    snprintf(d, sizeof d, "DAC %d, FM voices %d", gf_chip_debug_dac_playing(c), gf_chip_debug_active_voices(c));
    report("YM3812 kit ignores the DAC setting", gf_chip_debug_dac_playing(c) == 0 && gf_chip_debug_active_voices(c) == 1, d);
    gf_chip_destroy(c);

    // Cheap: a busy groove of samples over FM percussion.
    c = make(SR, &p);
    const int secs = 10;
    float buf[256];
    const int groove[8] = {36, 42, 38, 42, 36, 46, 38, 63};
    const clock_t t0 = clock();
    for (int b = 0; b < secs * SR / 256; ++b) {
        if (b % 23 == 0) gf_chip_note_on(c, groove[(b / 23) % 8], 120);
        gf_chip_process(c, buf, 256);
    }
    const double used = (double)(clock() - t0) / CLOCKS_PER_SEC;
    gf_chip_destroy(c);
    snprintf(d, sizeof d, "%.0fx real time", secs / used);
    report("sampled groove costs under 2.5 % of a core", secs / used > 40.0, d);
}

int main(void) {
    printf("Chip smoke test\n");
    test_tuning();
    test_authentic();
    test_aliasing();
    test_frames();
    test_voices();
    test_noise();
    test_ay();
    test_kit();
    test_robustness();
    test_fm_tuning();
    test_fm_level();
    test_fm_resampler();
    test_fm_voices();
    test_fm_kit();
    test_fm_kit_treble();
    test_fm_cymbal_tail();
    test_fm_grain_tail();
    test_latin_and_ride();
    test_guiro_rasp();
    test_fm_shaping();
    test_fm_cost();
    test_sid();
    test_dac();
    printf("\n%s (%d failure%s)\n", g_failures ? "FAILED" : "ALL PASSED", g_failures, g_failures == 1 ? "" : "s");
    return g_failures ? 1 : 0;
}
