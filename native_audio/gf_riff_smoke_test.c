// gf_riff_smoke_test.c — Offline checks for Riff, the modelled guitar.
//
// What it guards:
//
//   1. **Tuning.** Every note of a piano's range, A0 to C8 (the low string
//      takes what lies below the low E, the high one what lies past the
//      24th fret), plays in tune at 44.1, 48 and 96 kHz. Pitch is measured from the
//      audio, not read back from the engine.
//   2. **Decay.** Strings ring for the time the Sustain control sets, high
//      notes shorter than low ones; palm mute shortens them a lot.
//   3. **Bends** reach the set range, and bending or muting a ringing
//      string never clicks.
//   4. **Strings.** Notes go to the strings a guitarist would use: a C chord
//      lands in open position, one note per string; a seventh note steals a
//      string; the same note picked again reuses its string without piling
//      up energy.
//   4d. **Pick noise.** A picked note carries the pick's click and scrape,
//      which a hammer-on does not; the noises stay at the attack and leave
//      the note's level alone; picking a ringing string rattles.
//   4e. **Fret-hand mute.** A dead note is a short "chk" with its attack
//      intact; ghost notes follow the velocity threshold; turning the
//      switch on stops what rings without a click; a dead note never
//      slurs or feeds back.
//   4f. **Fret buzz.** A little buzzes only hard notes; the buzz stops once
//      the swing no longer reaches the frets; full buzz reaches soft notes;
//      the note stays in tune.
//   4g. **Finger noise.** Letting go of a held fretted note on a wound
//      string squeaks now and then, at varied levels; staccato notes
//      rarely, open strings never, and never while a key is down; the
//      slide control squeaks with its speed but not on a jump; lifting off
//      a fretted note ticks, an open string does not.
//   4h. **Recorded noises.** A noise bank read from a SoundFont the test
//      writes itself: its slides, finger noises and pick attacks are found;
//      with Noise samples on they replace the synthesized noises (a lift, a
//      pick, a ribbon sweep that stops on release); without a bank the
//      synthesized ones play, unchanged.
//   5. **Release and sustain pedal.**
//   6. **Pickups** play at about the same loudness.
//   6b. **Acoustic guitars.** Folk and Classical play at about the electric's
//      loudness and in tune, nylon is darker than steel, Body brings out the
//      box's low resonances, and switching guitar on ringing strings never
//      clicks.
//   6c. **Noises only.** The strings fall silent and their noises remain:
//      nothing at all with every noise control at 0, a pick at the attack,
//      fret buzz for as long as the string swings wide.
//   7. **Robustness and cost**: random playing with every control at its
//      extremes stays finite and bounded; six ringing strings are cheap.
//
// Build: see CMakeLists.txt — target "gf_riff_smoke_test".
// Run  : ./scripts/run_smoke_tests.sh riff

#include "gf_riff.h"
#include "gf_riff_samples.h"

#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif

#define SR 48000

static int g_failures = 0;

/// The recorded noises of section 4h, kept for the random playing of
/// section 7 (NULL until 4h runs).
static gf_riff_noise_bank* g_bank = NULL;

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

static float* render(gf_riff* r, int n) {
    float* out = malloc(sizeof(float) * (size_t)n);
    for (int done = 0; done < n; done += 256) {
        const int len = n - done < 256 ? n - done : 256;
        gf_riff_process(r, out + done, len);
    }
    return out;
}

/// Period of [x] near [expect] samples, by autocorrelation: the peak at a
/// multiple of the period long enough for sub-cent precision, refined by a
/// parabola through its three points.
static double measure_period(const float* x, int n, double expect) {
    const int mult = (int)ceil(1200.0 / expect);
    const double lag0 = expect * mult;
    // Search ±3% but never as far as the neighbouring multiple.
    const double span = fmin(0.03 * lag0, 0.4 * expect);
    const int lo = (int)(lag0 - span), hi = (int)(lag0 + span) + 1;
    const int win = n - hi - 1;
    double best = -1e30;
    int at = lo;
    double c[3];
    for (int lag = lo; lag <= hi; ++lag) {
        double s = 0;
        for (int i = 0; i < win; ++i) s += (double)x[i] * x[i + lag];
        if (s > best) { best = s; at = lag; }
    }
    for (int k = -1; k <= 1; ++k) {
        double s = 0;
        for (int i = 0; i < win; ++i) s += (double)x[i] * x[i + at + k];
        c[k + 1] = s;
    }
    const double den = c[0] - 2 * c[1] + c[2];
    const double off = den != 0 ? 0.5 * (c[0] - c[2]) / den : 0.0;
    return (at + off) / mult;
}

/// Power of [x] at [hz], through a Hann window. The phasor is advanced by
/// multiplication, so a scan costs no trigonometry per sample.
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

/// Where, in cents from [hz], the fundamental of [x] sits: the peak of a
/// windowed DFT scanned 1 cent at a time over ±30 cents, then a twentieth of
/// a cent around the best. A DFT at the note, rather than a period count,
/// because a stiff string's upper harmonics run sharp and would pull any
/// method that looks at the whole waveform.
static double fundamental_cents(const float* x, int n, double hz, double rate) {
    double* win = malloc(sizeof(double) * (size_t)n);
    for (int i = 0; i < n; ++i) win[i] = 0.5 - 0.5 * cos(2 * M_PI * i / n);
    double best = -1, at = 0;
    for (double c = -30.0; c <= 30.0; c += 1.0) {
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

/// Cents between the pitch heard and [note], after the attack settles.
/// [humanize] 0 measures the engine's own tuning, without the deliberate
/// spread between strings.
static double tuning_error_h(double rate, int note, gf_riff_params* p, int humanize) {
    gf_riff* r = gf_riff_create((float)rate);
    gf_riff_debug_set_humanize(r, humanize);
    if (p) gf_riff_set_params(r, p);
    gf_riff_note_on(r, note, 50);
    // Measured once the pick's glide has settled but while the note still
    // rings: the top of a piano's range dies within a third of a second,
    // so the window follows the note's own decay time.
    const double t60 = 2.0 * pow(10.0, 0.7) * pow(note_hz(40) / note_hz(note), 0.9);
    const double start = fmin(0.35, 0.2 * t60);
    // At least 40 periods: below the low E a third of a second holds barely
    // ten, too few for a sub-cent reading.
    const double span = fmax(0.35, 40.0 / note_hz(note));
    const int n = (int)((start + span) * rate);
    float* out = render(r, n);
    const int from = (int)(start * rate);
    const double cents = fundamental_cents(out + from, n - from, note_hz(note), rate);
    free(out);
    gf_riff_destroy(r);
    return cents;
}

static double tuning_error(double rate, int note, gf_riff_params* p) {
    return tuning_error_h(rate, note, p, 0);
}

/// Cents between the pitch heard for [note] and [target_cents] off equal
/// temperament, with [table] as the guitar's microtonal tuning (NULL: equal
/// temperament). With [late], the table arrives while the note already
/// rings, as when a Xen scale is changed mid-note.
static double microtonal_error(int note, const float* table, double target_cents, int late) {
    gf_riff* r = gf_riff_create(SR);
    gf_riff_debug_set_humanize(r, 0);
    if (!late) gf_riff_set_tuning(r, table);
    gf_riff_note_on(r, note, 50);
    const int n = (int)(0.8 * SR), from = (int)(0.35 * SR);
    float* first = render(r, SR / 10);
    free(first);
    if (late) gf_riff_set_tuning(r, table);
    float* out = render(r, n);
    const double hz = note_hz(note) * pow(2.0, target_cents / 1200.0);
    const double cents = fundamental_cents(out + from, n - from, hz, SR);
    free(out);
    gf_riff_destroy(r);
    return cents;
}

/// The Xen module's tuning table: a key moved by its cents, its neighbours
/// left alone, and the table followed by a note already ringing.
static void test_microtonal(void) {
    float rast[128] = {0};
    rast[64] = -50.0f;   // Rast on C: E a quarter tone flat
    char d[96];
    double e = microtonal_error(64, rast, -50.0, 0);
    snprintf(d, sizeof d, "%.2f cents off E4 - 50", e);
    report("a retuned key sounds a quarter tone flat", fabs(e) < 2.5, d);
    e = microtonal_error(65, rast, 0.0, 0);
    snprintf(d, sizeof d, "%.2f cents off F4", e);
    report("the keys around it stay in equal temperament", fabs(e) < 2.5, d);
    e = microtonal_error(64, rast, -50.0, 1);
    snprintf(d, sizeof d, "%.2f cents off E4 - 50", e);
    report("a ringing note follows a new table", fabs(e) < 2.5, d);
    e = microtonal_error(64, NULL, 0.0, 0);
    snprintf(d, sizeof d, "%.2f cents off E4", e);
    report("no table is equal temperament", fabs(e) < 2.5, d);
}

// ── 1. Tuning ───────────────────────────────────────────────────────────────

static void test_tuning(void) {
    printf("\n1. Tuning\n");
    static const double rates[] = {44100, 48000, 96000};
    for (int k = 0; k < 3; ++k) {
        double worst = 0;
        int worst_note = 0;
        for (int note = GF_RIFF_NOTE_MIN; note <= GF_RIFF_NOTE_MAX; ++note) {
            const double e = fabs(tuning_error(rates[k], note, NULL));
            if (e > worst) { worst = e; worst_note = note; }
        }
        char name[64], d[96];
        snprintf(name, sizeof name, "every note in tune at %.1f kHz", rates[k] / 1000);
        snprintf(d, sizeof d, "worst %.2f cents (MIDI %d)", worst, worst_note);
        // 2.5 cents, half of what the ear notices and about how close a
        // real guitar stays in tune. Measured over seconds the engine is
        // within a quarter of a cent; at the two ends of a piano's range the
        // glide a pick leaves has not settled inside the window. A missing
        // delay compensation, the failure this guards, is tens of cents.
        report(name, worst < 2.5, d);
    }
    // As played, the strings sit a hair apart, as on a real guitar, but no
    // further than a careful player would tolerate.
    double lo = 1e9, hi = -1e9;
    for (int s = 0; s < GF_RIFF_STRINGS; ++s) {
        static const int open[] = {40, 45, 50, 55, 59, 64};
        const double e = tuning_error_h(SR, open[s] + 5, NULL, 1);
        lo = fmin(lo, e);
        hi = fmax(hi, e);
    }
    char d2[96];
    snprintf(d2, sizeof d2, "fifth fret of each string: %.2f to %.2f cents", lo, hi);
    report("as played, strings sit a hair apart, within 2 cents", hi - lo > 0.2 && lo > -2.0 && hi < 2.0, d2);
    // A stiff wound string's 10th harmonic runs sharp: about 9.5 cents on
    // the low E (B = 1.1e-4). Found from the audio by scanning a DFT, one
    // tenth of a cent at a time, around ten times the fundamental.
    {
        gf_riff* r = gf_riff_create(SR);
        gf_riff_debug_set_humanize(r, 0);
        gf_riff_params p;
        gf_riff_default_params(&p);
        p.pickup = GF_RIFF_PICKUP_NECK;   // hears the 10th well
        gf_riff_set_params(r, &p);
        gf_riff_note_on(r, 40, 60);
        const int n = (int)(1.2 * SR), from = SR / 5;
        float* out = render(r, n);
        const double h10 = 10.0 * note_hz(40);
        double best = -1, at = 0;
        for (double c = -40.0; c <= 40.0; c += 0.1) {
            const double w = 2 * M_PI * h10 * pow(2.0, c / 1200.0) / SR;
            double re = 0, im = 0;
            for (int i = from; i < n; ++i) {
                const double win = 0.5 - 0.5 * cos(2 * M_PI * (i - from) / (n - from));
                re += out[i] * win * cos(w * i);
                im += out[i] * win * sin(w * i);
            }
            if (re * re + im * im > best) { best = re * re + im * im; at = c; }
        }
        free(out);
        gf_riff_destroy(r);
        char d[80];
        snprintf(d, sizeof d, "10th harmonic of the low E %.1f cents sharp (real strings: ~9.5)", at);
        report("wound strings are stiff: upper harmonics run sharp", at > 6.0 && at < 13.0, d);
    }

    // A keyboard's whole range plays at pitch: below the low E on the low
    // string, past the 24th fret on the high one. No octave jumps inside a
    // piano's range; only beyond it does a note fold back.
    gf_riff* r = gf_riff_create(SR);
    gf_riff_note_on(r, 39, 80);   // D#2, just below the low E
    gf_riff_note_on(r, 89, 80);   // F6, just past the 24th fret
    int low = 0, high = 0;
    low = gf_riff_string_note(r, 0) == 39;
    high = gf_riff_string_note(r, GF_RIFF_STRINGS - 1) == 89;
    report("notes past the guitar's range play at pitch, no octave jump", low && high, "");
    gf_riff_destroy(r);
    r = gf_riff_create(SR);
    gf_riff_note_on(r, 12, 80);   // C0, below a piano
    gf_riff_note_on(r, 120, 80);  // C9, above a piano
    int folded_low = 0, folded_high = 0;
    for (int s = 0; s < GF_RIFF_STRINGS; ++s) {
        folded_low |= gf_riff_string_note(r, s) == 24;
        folded_high |= gf_riff_string_note(r, s) == 108;
    }
    report("only notes past a piano's range fold by octaves", folded_low && folded_high, "");
    gf_riff_destroy(r);
}

// ── 2. Decay ────────────────────────────────────────────────────────────────

/// Decay time of [note], seconds: a straight line fitted to the level, in
/// dB, over 50 ms windows late enough that the fundamental dominates. A
/// fit rather than two points, because the two planes of the string beat
/// slowly and two windows could land anywhere in that swell.
static double measure_t60(gf_riff_params* p, int note, double expect) {
    gf_riff* r = gf_riff_create(SR);
    gf_riff_set_params(r, p);
    gf_riff_note_on(r, note, 90);
    const double t1 = fmax(0.1, 0.2 * expect), t2 = t1 + 0.5 * expect;
    const int n = (int)((t2 + 0.1) * SR);
    float* out = render(r, n);
    const int w = SR / 20;
    double sx = 0, sy = 0, sxx = 0, sxy = 0;
    int m = 0;
    for (double t = t1; t < t2; t += 0.05, ++m) {
        const double y = db(rms(out + (int)(t * SR), w));
        sx += t; sy += y; sxx += t * t; sxy += t * y;
    }
    const double slope = (m * sxy - sx * sy) / (m * sxx - sx * sx);   // dB/s
    free(out);
    gf_riff_destroy(r);
    return -60.0 / slope;
}

static double expected_t60(double sustain, int note) {
    return 2.0 * pow(10.0, sustain) * pow(note_hz(40) / note_hz(note), 0.9);
}

static void test_decay(void) {
    printf("\n2. Decay\n");
    gf_riff_params p;
    gf_riff_default_params(&p);
    static const int notes[] = {40, 52, 64, 76};
    double worst = 0;
    char d[160] = "";
    for (int i = 0; i < 4; ++i) {
        const double want = expected_t60(p.sustain, notes[i]);
        const double got = measure_t60(&p, notes[i], want);
        const double ratio = got / want;
        worst = fmax(worst, fabs(log(ratio)));
        char part[40];
        snprintf(part, sizeof part, "%d: %.1f/%.1f s  ", notes[i], got, want);
        strncat(d, part, sizeof d - strlen(d) - 1);
    }
    report("strings ring for the time Sustain sets (within 25%)", worst < log(1.25), d);

    const double open = measure_t60(&p, 45, expected_t60(p.sustain, 45));
    p.palm_mute = 1.0f;
    const double muted = measure_t60(&p, 45, 0.12);
    p.palm_mute = 1.0f;
    p.sustain = 1.0f;
    const double muted_long = measure_t60(&p, 45, 0.12);
    snprintf(d, sizeof d, "A string: %.2f s open, %.2f s palm-muted, %.2f s at full sustain",
             open, muted, muted_long);
    report("full palm mute cuts the ring to ~0.12 s, whatever the sustain",
           muted > 0.08 && muted < 0.18 && muted_long > 0.08 && muted_long < 0.18, d);
}

// ── 3. Bends and live controls ──────────────────────────────────────────────

/// Largest sample-to-sample step in [x].
static double worst_step(const float* x, int n) {
    double w = 0;
    for (int i = 1; i < n; ++i) w = fmax(w, fabs(x[i] - x[i - 1]));
    return w;
}

/// Plays a ringing A, runs [event] each block from block 40 to 80, and
/// returns the largest step after the event starts relative to the largest
/// before it. A clean change stays near or below 1.
static double click_ratio(void (*event)(gf_riff*, int block)) {
    gf_riff* r = gf_riff_create(SR);
    gf_riff_note_on(r, 57, 100);
    const int blk = 256, blocks = 120;
    float* out = malloc(sizeof(float) * blk * blocks);
    for (int b = 0; b < blocks; ++b) {
        if (b >= 40 && b < 80) event(r, b - 40);
        gf_riff_process(r, out + b * blk, blk);
    }
    const double before = worst_step(out + 20 * blk, 20 * blk);
    const double after = worst_step(out + 40 * blk, 80 * blk);
    free(out);
    gf_riff_destroy(r);
    return after / before;
}

/// The bend jumps straight to the top, as a coarse pitch wheel or a ribbon
/// tapped at its end sends it: the engine has to glide, not leap.
static void bend_up(gf_riff* r, int k) { if (k == 0) gf_riff_pitch_bend(r, 1.0f); }

static void palm_on(gf_riff* r, int k) {
    gf_riff_params p;
    gf_riff_default_params(&p);
    p.palm_mute = k == 0 ? 1.0f : 1.0f;
    gf_riff_set_params(r, &p);
}

static void sweep_controls(gf_riff* r, int k) {
    gf_riff_params p;
    gf_riff_default_params(&p);
    p.pickup = k / 10;          // every pickup in turn
    p.humbucker = k % 2;
    p.tone = (float)(k % 7) / 6.0f;
    gf_riff_set_params(r, &p);
}

static void test_bends(void) {
    printf("\n3. Bends and live controls\n");
    gf_riff_params p;
    gf_riff_default_params(&p);
    char d[96];
    for (int range = 2; range <= 12; range += 10) {
        p.bend_range = (float)range;
        gf_riff* r = gf_riff_create(SR);
        gf_riff_set_params(r, &p);
        gf_riff_pitch_bend(r, 1.0f);
        gf_riff_note_on(r, 57, 50);
        const int n = (int)(0.7 * SR);
        float* out = render(r, n);
        const double expect = SR / note_hz(57);
        const double per = measure_period(out + SR / 3, n - SR / 3, expect / pow(2.0, range / 12.0));
        const double cents = 1200.0 * log2(expect / per);
        snprintf(d, sizeof d, "%.1f cents for a full bend (range %d semitones)", cents, range);
        char name[64];
        snprintf(name, sizeof name, "a full bend reaches the range (%d semitones)", range);
        report(name, fabs(cents - 100.0 * range) < 3.0, d);
        free(out);
        gf_riff_destroy(r);
    }
    double c = click_ratio(bend_up);
    snprintf(d, sizeof d, "largest step %.2fx the steady state", c);
    report("bending a ringing string does not click", c < 1.2, d);
    c = click_ratio(palm_on);
    snprintf(d, sizeof d, "largest step %.2fx the steady state", c);
    report("palm-muting a ringing string does not click", c < 1.2, d);
    c = click_ratio(sweep_controls);
    snprintf(d, sizeof d, "largest step %.2fx the steady state", c);
    report("switching pickups and tone while it rings does not click", c < 1.5, d);
}

// ── 4. Strings ──────────────────────────────────────────────────────────────

static void test_strings(void) {
    printf("\n4. Strings\n");
    gf_riff* r = gf_riff_create(SR);
    static const int chord[] = {48, 52, 55, 60, 64};   // C major, open position
    for (int i = 0; i < 5; ++i) gf_riff_note_on(r, chord[i], 90);
    float buf[256];
    gf_riff_process(r, buf, 256);
    int found = 0, max_fret = 0, used = 0;
    char d[128] = "";
    for (int s = 0; s < GF_RIFF_STRINGS; ++s) {
        const int note = gf_riff_string_note(r, s);
        if (note < 0) continue;
        used++;
        for (int i = 0; i < 5; ++i) found += note == chord[i];
        if (gf_riff_string_fret(r, s) > max_fret) max_fret = gf_riff_string_fret(r, s);
        char part[24];
        snprintf(part, sizeof part, "s%d:fret %d  ", s + 1, gf_riff_string_fret(r, s));
        strncat(d, part, sizeof d - strlen(d) - 1);
    }
    report("a C chord takes five strings, in open position",
           used == 5 && found == 5 && max_fret <= 3, d);

    // Same note again: same string, no build-up of energy.
    gf_riff_destroy(r);
    r = gf_riff_create(SR);
    const int blk = SR / 10;
    float* out = malloc(sizeof(float) * blk * 20);
    for (int k = 0; k < 20; ++k) {
        gf_riff_note_on(r, 50, 100);
        gf_riff_process(r, out + k * blk, blk);
    }
    int strings_used = 0;
    for (int s = 0; s < GF_RIFF_STRINGS; ++s) strings_used += gf_riff_string_note(r, s) >= 0;
    const double first = worst_step(out, blk) > 0 ? rms(out, blk) : 0;
    const double last = rms(out + 19 * blk, blk);
    snprintf(d, sizeof d, "level of the 20th pick %.1f dB from the first, %d string(s)",
             db(last) - db(first), strings_used);
    report("re-picking a note reuses its string without piling up",
           strings_used == 1 && last < 1.3 * first, d);
    free(out);
    gf_riff_destroy(r);

    // Seven held notes on six strings: the first picked is stolen.
    r = gf_riff_create(SR);
    static const int seven[] = {40, 45, 50, 55, 59, 64, 69};
    for (int i = 0; i < 7; ++i) {
        gf_riff_note_on(r, seven[i], 90);
        gf_riff_process(r, buf, 256);
    }
    int has69 = 0, has40 = 0, active = 0;
    for (int s = 0; s < GF_RIFF_STRINGS; ++s) {
        const int note = gf_riff_string_note(r, s);
        active += note >= 0;
        has69 |= note == 69;
        has40 |= note == 40;
    }
    report("a seventh held note takes a string, six still sound",
           has69 && has40 && active == 6, "");
    gf_riff_destroy(r);
}

// ── 4b. Close notes and legato ──────────────────────────────────────────────

/// Number of strings sounding, and whether one of them plays [note].
static int strings_playing(const gf_riff* r, int note, int* has) {
    int n = 0;
    *has = 0;
    for (int s = 0; s < GF_RIFF_STRINGS; ++s) {
        const int v = gf_riff_string_note(r, s);
        n += v >= 0;
        *has |= v == note;
    }
    return n;
}

/// Level of [note]'s fundamental in [x], dB (arbitrary reference).
static double note_db(const float* x, int n, int note) {
    double* win = malloc(sizeof(double) * (size_t)n);
    for (int i = 0; i < n; ++i) win[i] = 0.5 - 0.5 * cos(2 * M_PI * i / n);
    const double pw = dft_power(x, win, n, note_hz(note), SR);
    free(win);
    return 10.0 * log10(pw + 1e-30);
}

/// Strikes [a] and [b] together and returns how far apart, in dB, their
/// fundamentals sound half a second later; 99 when they share a string.
static double pair_gap(int a, int b) {
    gf_riff* r = gf_riff_create(SR);
    gf_riff_debug_set_humanize(r, 0);
    gf_riff_note_on(r, a, 100);
    gf_riff_note_on(r, b, 100);
    float* out = render(r, SR);
    int has;
    const int used = strings_playing(r, a, &has);
    const double gap = fabs(note_db(out + SR / 2, SR / 2, a) - note_db(out + SR / 2, SR / 2, b));
    free(out);
    gf_riff_destroy(r);
    return used == 2 ? gap : 99.0;
}

/// A guitar with legato on, [first] held and ringing for a fifth of a second.
static gf_riff* legato_guitar(int first, int by_pedal) {
    gf_riff* r = gf_riff_create(SR);
    gf_riff_debug_set_humanize(r, 0);
    gf_riff_params p;
    gf_riff_default_params(&p);
    p.legato = by_pedal ? 0 : 1;
    gf_riff_set_params(r, &p);
    if (by_pedal) gf_riff_legato_pedal(r, 1);
    gf_riff_note_on(r, first, 100);
    free(render(r, SR / 5));
    return r;
}

/// Whether, with the Legato switch on, a close note (C4 then D4) played
/// [gap] seconds after the first key was let go is slurred. Told by the
/// pick: Pick noise moves between the two notes, and only a picked note
/// takes it, so a slurred one renders bit for bit the same either way.
/// A negative [gap] keeps the first key down.
static int slurred_after(double gap) {
    float* out[2];
    const int n = SR / 5;
    for (int k = 0; k < 2; ++k) {
        gf_riff* r = gf_riff_create(SR);
        gf_riff_debug_set_humanize(r, 0);
        gf_riff_params p;
        gf_riff_default_params(&p);
        p.legato = 1;
        p.pick_noise = 0.0f;
        gf_riff_set_params(r, &p);
        gf_riff_note_on(r, 60, 100);
        free(render(r, SR / 5));
        if (gap >= 0.0) {
            gf_riff_note_off(r, 60);
            if (gap > 0.0) free(render(r, (int)(gap * SR)));
        }
        p.pick_noise = (float)k;
        gf_riff_set_params(r, &p);
        gf_riff_note_on(r, 62, 100);
        out[k] = render(r, n);
        gf_riff_destroy(r);
    }
    int same = 1;
    for (int i = 0; i < n; ++i) same &= out[0][i] == out[1][i];
    free(out[0]);
    free(out[1]);
    return same;
}

static void test_legato(void) {
    printf("\n4b. Close notes and legato\n");
    char d[128];
    // Notes only one string reaches on a real guitar: a free string plays
    // the second one out of its range instead of cutting the first off.
    static const int pairs[][2] = {{40, 41}, {33, 35}, {86, 88}, {59, 60}};
    double worst = 0;
    for (int k = 0; k < 4; ++k) worst = fmax(worst, pair_gap(pairs[k][0], pairs[k][1]));
    snprintf(d, sizeof d, "fundamentals at most %.1f dB apart (E2+F2, A1+B1, D6+E6, B3+C4)", worst);
    report("two close notes both sound, even where one string reaches both", worst < 10.0, d);

    // Hammer-on: the string moves to the new note without a second string.
    for (int by_pedal = 0; by_pedal <= 1; ++by_pedal) {
        gf_riff* r = legato_guitar(60, by_pedal);
        gf_riff_note_on(r, 62, 100);
        float* out = render(r, SR / 2);
        int has62;
        const int used = strings_playing(r, 62, &has62);
        const double cents = fundamental_cents(out + SR / 10, SR / 2 - SR / 10, note_hz(62), SR);
        snprintf(d, sizeof d, "%d string(s), the hammered note %.1f cents off", used, cents);
        report(by_pedal ? "the legato pedal (CC 68) hammers on as well"
                        : "legato: a close note hammers on, on the same string",
               used == 1 && has62 && fabs(cents) < 3.0, d);
        free(out);

        if (by_pedal) { gf_riff_destroy(r); break; }
        // Pull-off: letting go of the top key falls back to the held one.
        gf_riff_note_off(r, 62);
        out = render(r, SR / 2);
        int has60;
        const int used2 = strings_playing(r, 60, &has60);
        const double c2 = fundamental_cents(out + SR / 10, SR / 2 - SR / 10, note_hz(60), SR);
        const double ring = rms(out + SR / 4, SR / 4);
        snprintf(d, sizeof d, "%d string(s), %.1f cents off, still ringing at %.1f dB",
                 used2, c2, db(ring));
        report("releasing the hammered key pulls off to the one held",
               used2 == 1 && has60 && fabs(c2) < 3.0 && db(ring) > -60.0, d);
        free(out);
        gf_riff_destroy(r);
    }

    // The hammer does not click: its first 5 ms take no larger steps than
    // the hammered note once it has settled. The tap and the energy put back
    // into the string (see SLUR_SUSTAIN) are part of the note, not a spike.
    {
        // Two seconds in, so the string has decayed and the slur has a
        // good deal of energy to put back.
        gf_riff* r = legato_guitar(57, 0);
        free(render(r, 2 * SR));
        gf_riff_note_on(r, 59, 100);
        float* after = render(r, SR / 10);
        const int onset = SR / 200, settled = SR / 50;
        const double c = worst_step(after, onset) / worst_step(after + settled, SR / 10 - settled);
        snprintf(d, sizeof d, "largest step in the first 5 ms %.2fx the settled note's", c);
        report("a hammer-on does not click", c < 1.0, d);
        free(after);
        gf_riff_destroy(r);
    }

    // Lifting the lower finger under a hammered note changes nothing heard,
    // and the top key's release then damps the string: nothing to pull to.
    {
        gf_riff* r = legato_guitar(60, 0);
        gf_riff_note_on(r, 62, 100);
        free(render(r, SR / 10));
        gf_riff_note_off(r, 60);
        free(render(r, SR / 10));
        int has62;
        const int still = strings_playing(r, 62, &has62) == 1 && has62;
        gf_riff_note_off(r, 62);
        float* out = render(r, SR / 2);
        const double tail = rms(out + SR / 4, SR / 4);
        report("lifting the lower finger first leaves the hammered note",
               still && db(tail) < -60.0, "");
        free(out);
        gf_riff_destroy(r);
    }

    // A long legato run keeps its level: the open B string pedalled under
    // hammer-ons and pull-offs from the 12th, 10th and 9th frets, four notes
    // a second, each key let go as the next goes down, for six seconds. The
    // open B at the end must sound about as loud as just after the pick;
    // without the slurs' energy it ended 9 dB down.
    {
        gf_riff* r = legato_guitar(59, 0);
        static const int run[] = {71, 59, 69, 59, 68, 59, 69, 59};
        const int step = SR / 4, steps = 24;
        float* out = malloc(sizeof(float) * (size_t)step);
        double last_b = 0.0;
        int prev = 59;
        for (int k = 0; k < steps; ++k) {
            const int next = run[k % 8];
            gf_riff_note_off(r, prev);
            gf_riff_note_on(r, next, 100);
            prev = next;
            for (int done = 0; done < step; done += 256) {
                const int len = step - done < 256 ? step - done : 256;
                gf_riff_process(r, out + done, len);
            }
            if (next == 59) last_b = rms(out, step);
        }
        free(out);
        gf_riff_destroy(r);
        // The same open B just after its pick, for reference.
        r = gf_riff_create(SR);
        gf_riff_debug_set_humanize(r, 0);
        gf_riff_note_on(r, 59, 100);
        float* pick = render(r, step);
        const double first_b = rms(pick, step);
        free(pick);
        gf_riff_destroy(r);
        snprintf(d, sizeof d, "open B after six seconds of slurs %.1f dB from its pick",
                 db(last_b) - db(first_b));
        report("a long hammer-on / pull-off run keeps its level",
               db(last_b) - db(first_b) > -5.0, d);
    }

    // The same riff moved to C4, as a keyboard player plays it: the pedal is
    // now fretted (1st fret of the B string), not open, and the run climbs
    // to its 13th fret. Every note stays on the pedal's string.
    {
        gf_riff* r = legato_guitar(60, 0);
        static const int run[] = {64, 60, 67, 60, 68, 60, 72, 60, 70, 60, 69, 60};
        int prev = 60, worst = 1;
        for (int k = 0; k < 12; ++k) {
            gf_riff_note_off(r, prev);
            gf_riff_note_on(r, run[k], 100);
            prev = run[k];
            free(render(r, SR / 10));
            int has;
            const int used = strings_playing(r, run[k], &has);
            if (!has || used > worst) worst = has ? used : 99;
        }
        snprintf(d, sizeof d, "at most %d string(s) sounding during the run", worst);
        report("legato: Thunderstruck from C4 stays on one string", worst == 1, d);
        gf_riff_destroy(r);
    }

    // Overlap legato: slurs only a key pressed while the previous one, alone,
    // is still down.
    {
        static const char* names[] = {
            "overlap: a note pressed over the held one hammers on",
            "overlap: a detached note is picked on its own string",
            "overlap: a melody over a held chord keeps every chord note",
        };
        for (int k = 0; k < 3; ++k) {
            gf_riff* r = gf_riff_create(SR);
            gf_riff_params p;
            gf_riff_default_params(&p);
            p.legato_overlap = 1;
            gf_riff_set_params(r, &p);
            if (k == 2) {
                gf_riff_note_on(r, 48, 100);
                gf_riff_note_on(r, 52, 100);
                gf_riff_note_on(r, 55, 100);
            } else {
                gf_riff_note_on(r, 60, 100);
            }
            free(render(r, SR / 5));
            if (k == 1) gf_riff_note_off(r, 60);
            gf_riff_note_on(r, k == 2 ? 57 : 65, 100);
            free(render(r, SR / 50));
            int has;
            const int used = strings_playing(r, k == 2 ? 57 : 65, &has);
            const int want = k == 0 ? 1 : (k == 1 ? 2 : 4);
            snprintf(d, sizeof d, "%d string(s) sounding, %d expected", used, want);
            report(names[k], used == want && has, d);
            gf_riff_destroy(r);
        }
    }

    // Legato needs the finger still on the string: a key let go a moment
    // before the next lands is still legato, a clear gap is picked.
    report("legato: a close note over the held key slurs", slurred_after(-1.0), "");
    report("legato: letting go 20 ms before the next key still slurs",
           slurred_after(0.02), "");
    report("legato: a note played 80 ms after letting go is picked",
           !slurred_after(0.08), "");

    // What legato leaves alone: a chord, a wide jump, and legato off.
    static const char* names[] = {
        "legato: notes struck together still form a chord",
        "legato: a jump past an octave is picked on another string",
        "without legato a close note is picked on its own string",
    };
    for (int k = 0; k < 3; ++k) {
        gf_riff* r = gf_riff_create(SR);
        gf_riff_params p;
        gf_riff_default_params(&p);
        p.legato = k < 2;
        gf_riff_set_params(r, &p);
        gf_riff_note_on(r, 60, 100);
        if (k != 0) free(render(r, SR / 5));
        float buf[128];
        gf_riff_process(r, buf, 128);   // under 3 ms: a hand's chord
        gf_riff_note_on(r, k == 1 ? 74 : 62, 100);
        gf_riff_process(r, buf, 128);
        int has;
        report(names[k], strings_playing(r, 60, &has) == 2 && has, "");
        gf_riff_destroy(r);
    }
}

// ── 4c. Pedal sustain and feedback ──────────────────────────────────────────

/// Level of [hz] in [x] (n samples), dB, searched ±1% so a string that
/// settles a few cents sharp is still found.
static double peak_near_db(const float* x, int n, double hz) {
    double* win = malloc(sizeof(double) * (size_t)n);
    for (int i = 0; i < n; ++i) win[i] = 0.5 - 0.5 * cos(2 * M_PI * i / n);
    double best = 0.0;
    for (double f = hz * 0.99; f <= hz * 1.01; f += hz * 0.0005) {
        best = fmax(best, dft_power(x, win, n, f, SR));
    }
    free(win);
    return 10.0 * log10(best / ((double)n * n) + 1e-30);
}

/// Holds [note] with [feedback] on harmonic selection [harm] (and the
/// pedal down when [pedal]) for [secs] seconds and returns the level, dB,
/// of frequency [hz] in the last quarter second; the output's peak goes in
/// [peak].
static double hold_level(int note, float feedback, int harm, int pedal, double secs,
                         double hz, float* peak) {
    gf_riff* r = gf_riff_create(SR);
    gf_riff_debug_set_humanize(r, 0);
    gf_riff_params p;
    gf_riff_default_params(&p);
    p.feedback = feedback;
    p.fb_harmonic = harm;
    gf_riff_set_params(r, &p);
    if (pedal) gf_riff_sustain_pedal(r, 1);
    gf_riff_note_on(r, note, 100);
    const int n = (int)(secs * SR);
    float* out = render(r, n);
    *peak = 0.0f;
    for (int i = 0; i < n; ++i) *peak = fmaxf(*peak, fabsf(out[i]));
    const double lvl = peak_near_db(out + n - SR / 4, SR / 4, hz);
    free(out);
    gf_riff_destroy(r);
    return lvl;
}

static void test_feedback(void) {
    printf("\n4c. Pedal sustain and feedback\n");
    char d[128];
    float peak;
    // The pedal makes a held note ring longer than holding it alone.
    const double held = hold_level(52, 0.0f, 1, 0, 3.0, note_hz(52), &peak);
    const double pedalled = hold_level(52, 0.0f, 1, 1, 3.0, note_hz(52), &peak);
    snprintf(d, sizeof d, "after 3 s: %.1f dB with the pedal, %.1f dB held alone",
             pedalled, held);
    report("the pedal makes a note ring longer than holding it", pedalled - held > 15.0, d);

    // Feedback: the octave of a held E3 blooms and holds, while the same
    // note without feedback has died away; the output stays bounded.
    const double fb_on = hold_level(52, 1.0f, 1, 0, 8.0, 2 * note_hz(52), &peak);
    const float fb_peak = peak;
    const double fb_off = hold_level(52, 0.0f, 1, 0, 8.0, 2 * note_hz(52), &peak);
    snprintf(d, sizeof d, "octave after 8 s: %.1f dB with feedback, %.1f dB without; peak %.2f",
             fb_on, fb_off, fb_peak);
    report("feedback: a held note's octave blooms and holds",
           fb_on - fb_off > 60.0 && fb_peak < 0.5f, d);

    // Every harmonic choice holds, from the low E to the top of the neck.
    static const int notes[] = {40, 52, 64, 76, 88};
    double worst = 1e9;
    int worst_note = 0, worst_harm = 0;
    for (int k = 0; k < 5; ++k) {
        for (int harm = 0; harm < 4; ++harm) {
            int n = harm + 1;
            while (n > 1 && n * note_hz(notes[k]) > 3000.0) n--;
            const double lvl = hold_level(notes[k], 1.0f, harm, 0, 6.0, n * note_hz(notes[k]), &peak);
            if (lvl < worst) { worst = lvl; worst_note = notes[k]; worst_harm = harm; }
        }
    }
    snprintf(d, sizeof d, "weakest after 6 s: %.1f dB (note %d, harmonic choice %d)",
             worst, worst_note, worst_harm);
    report("feedback holds on every string and harmonic choice", worst > -45.0, d);

    // Letting go, or the palm, stops the feedback: the string dies as usual.
    {
        gf_riff* r = gf_riff_create(SR);
        gf_riff_params p;
        gf_riff_default_params(&p);
        p.feedback = 1.0f;
        gf_riff_set_params(r, &p);
        gf_riff_note_on(r, 52, 100);
        free(render(r, 2 * SR));
        gf_riff_note_off(r, 52);
        float* out = render(r, SR);
        const double tail = rms(out + SR / 2, SR / 2);
        free(out);
        p.palm_mute = 1.0f;
        gf_riff_set_params(r, &p);
        gf_riff_note_on(r, 52, 100);
        out = render(r, 2 * SR);
        const double muted = rms(out + SR, SR);
        free(out);
        gf_riff_destroy(r);
        snprintf(d, sizeof d, "%.1f dB after letting go, %.1f dB palm-muted", db(tail), db(muted));
        report("letting go or the palm mute stops the feedback",
               db(tail) < -70.0 && db(muted) < -70.0, d);
    }
}

// ── 5. Release and sustain pedal ────────────────────────────────────────────

/// Level 0.3 s after letting go of the key, in dB relative to the same note
/// still held at that moment. [release] 0 keeps the key down throughout.
static double level_after(int pedal, int release) {
    gf_riff* r = gf_riff_create(SR);
    gf_riff_sustain_pedal(r, pedal);
    gf_riff_note_on(r, 52, 100);
    float* a = render(r, SR / 2);
    if (release) gf_riff_note_off(r, 52);
    float* b = render(r, SR / 2);
    const double after = rms(b + (int)(0.3 * SR), SR / 10);
    free(a);
    free(b);
    gf_riff_destroy(r);
    return db(after);
}

static double level_after_release(int pedal) {
    return level_after(pedal, 1) - level_after(pedal, 0);
}

static void test_release(void) {
    printf("\n5. Release and sustain pedal\n");
    char d[64];
    double l = level_after_release(0);
    snprintf(d, sizeof d, "%.0f dB 0.3 s after the key is let go", l);
    report("letting go of a key damps the string", l < -40.0, d);
    l = level_after_release(1);
    snprintf(d, sizeof d, "%.1f dB from a held note, 0.3 s after the key is let go", l);
    report("with the sustain pedal down it keeps ringing", fabs(l) < 0.5, d);
}

// ── 6. Pickups ──────────────────────────────────────────────────────────────

static double strum_level(int pickup, int humbucker) {
    gf_riff_params p;
    gf_riff_default_params(&p);
    p.pickup = pickup;
    p.humbucker = humbucker;
    gf_riff* r = gf_riff_create(SR);
    gf_riff_set_params(r, &p);
    static const int open_chord[] = {40, 47, 52, 56, 59, 64};   // E major
    for (int i = 0; i < 6; ++i) gf_riff_note_on(r, open_chord[i], 90);
    float* out = render(r, SR);
    const double l = db(rms(out, SR));
    free(out);
    gf_riff_destroy(r);
    return l;
}

static void test_pickups(void) {
    printf("\n6. Pickups\n");
    double lo = 1e9, hi = -1e9;
    char d[160] = "";
    static const char* names[] = {"neck", "middle", "bridge", "neck+bridge"};
    for (int hb = 0; hb <= 1; ++hb) {
        for (int k = 0; k < GF_RIFF_PICKUP_COUNT; ++k) {
            const double l = strum_level(k, hb);
            lo = fmin(lo, l);
            hi = fmax(hi, l);
            if (hb) continue;
            char part[32];
            snprintf(part, sizeof part, "%s %.1f  ", names[k], l);
            strncat(d, part, sizeof d - strlen(d) - 1);
        }
    }
    char d2[200];
    snprintf(d2, sizeof d2, "%sdB; spread %.1f dB incl. humbuckers", d, hi - lo);
    report("every pickup plays at about the same level (within 6 dB)", hi - lo < 6.0, d2);
}

// ── 6b. Acoustic guitars ────────────────────────────────────────────────────

/// An E major chord on guitar [guitar] with Body at [body], [secs] long, at
/// velocity [vel].
static float* acoustic_strum(int guitar, float body, int vel, double secs) {
    gf_riff_params p;
    gf_riff_default_params(&p);
    p.guitar = guitar;
    p.body = body;
    gf_riff* r = gf_riff_create(SR);
    gf_riff_set_params(r, &p);
    static const int open_chord[] = {40, 47, 52, 56, 59, 64};
    for (int i = 0; i < 6; ++i) gf_riff_note_on(r, open_chord[i], vel);
    float* out = render(r, (int)(secs * SR));
    gf_riff_destroy(r);
    return out;
}

/// Share of [x]'s energy between [lo] and [hi] Hz, dB: the DFT bins there
/// against the whole signal (Parseval). [n] = SR / 2, so a bin is 2 Hz.
static double band_share_db(const float* x, double lo, double hi) {
    const int n = SR / 2;
    double band = 0, all = 0;
    for (int i = 0; i < n; ++i) all += (double)x[i] * x[i];
    for (double f = lo; f < hi; f += 2.0) {
        double re = 0, im = 0;
        const double w = 2.0 * M_PI * f / SR;
        for (int i = 0; i < n; ++i) { re += x[i] * cos(w * i); im += x[i] * sin(w * i); }
        band += re * re + im * im;
    }
    return 10.0 * log10(2.0 * band / (n * all));
}

static double hf_db(const float* x, int start, double secs);

/// Level, dB, of [note]'s fundamental on the folk guitar at Body 100 against
/// Body 0.
static double body_lift(int note) {
    double share[2];
    for (int k = 0; k < 2; ++k) {
        gf_riff_params p;
        gf_riff_default_params(&p);
        p.guitar = GF_RIFF_GUITAR_FOLK;
        p.body = (float)k;
        gf_riff* r = gf_riff_create(SR);
        gf_riff_debug_set_humanize(r, 0);
        gf_riff_set_params(r, &p);
        gf_riff_note_on(r, note, 90);
        float* x = render(r, SR / 2);
        share[k] = band_share_db(x, note_hz(note) - 4.0, note_hz(note) + 4.0)
                 + db(rms(x, SR / 2));
        free(x);
        gf_riff_destroy(r);
    }
    return share[1] - share[0];
}

static void guitar_cycle(gf_riff* r, int k) {
    gf_riff_params p;
    gf_riff_default_params(&p);
    p.guitar = (k / 10) % GF_RIFF_GUITAR_COUNT;
    gf_riff_set_params(r, &p);
}

static void test_acoustic(void) {
    printf("\n6b. Acoustic guitars\n");
    static const char* names[] = {"electric", "folk", "classical"};
    double level[3], bright[3], peak = 0;
    for (int g = 0; g < GF_RIFF_GUITAR_COUNT; ++g) {
        float* x = acoustic_strum(g, 0.6f, 90, 1.0);
        level[g] = db(rms(x, SR));
        bright[g] = hf_db(x, 0, 1.0) - level[g];
        free(x);
        float* hard = acoustic_strum(g, 1.0f, 127, 1.0);
        for (int i = 0; i < SR; ++i) peak = fmax(peak, fabs(hard[i]));
        free(hard);
    }
    char d[160];
    snprintf(d, sizeof d, "%s %.1f  %s %.1f  %s %.1f dB", names[0], level[0], names[1], level[1],
             names[2], level[2]);
    const double spread = fmax(fabs(level[1] - level[0]), fabs(level[2] - level[0]));
    report("folk and classical play at about the electric's level (6 dB)", spread < 6.0, d);
    snprintf(d, sizeof d, "peak %.2f (%.1f dBFS) at velocity 127, full Body", peak, db(peak));
    report("a full acoustic chord at maximum velocity stays below full scale", peak < 1.0, d);
    snprintf(d, sizeof d, "energy above 2 kHz: folk %.1f dB, classical %.1f dB", bright[1], bright[2]);
    report("nylon is darker than steel", bright[2] < bright[1] - 3.0, d);

    // Body: a G2 (98 Hz) sits on the folk body's air mode, an A2 (110 Hz)
    // between it and the top's first mode. Turning Body up must lift the
    // fundamental on the mode far more than the one between modes (the
    // whole is kept at the same level, so the one between modes drops).
    const double on_mode = body_lift(43), off_mode = body_lift(45);
    snprintf(d, sizeof d, "fundamental lifted %.1f dB on the air mode (G2), %.1f dB off it (A2)",
             on_mode, off_mode);
    report("Body brings out the box's resonances", on_mode > off_mode + 3.0, d);

    double worst = 0;
    int worst_note = 0, worst_g = 0;
    static const int notes[] = {40, 45, 52, 57, 64, 69, 76, 84};
    for (int g = GF_RIFF_GUITAR_FOLK; g < GF_RIFF_GUITAR_COUNT; ++g) {
        gf_riff_params p;
        gf_riff_default_params(&p);
        p.guitar = g;
        for (int k = 0; k < 8; ++k) {
            const double e = fabs(tuning_error(SR, notes[k], &p));
            if (e > worst) { worst = e; worst_note = notes[k]; worst_g = g; }
        }
    }
    snprintf(d, sizeof d, "worst %.2f cents (MIDI %d, %s)", worst, worst_note, names[worst_g]);
    report("acoustic guitars play in tune", worst < 2.5, d);

    const double click = click_ratio(guitar_cycle);
    snprintf(d, sizeof d, "largest step %.2fx the note's own", click);
    report("switching guitar on a ringing string does not click", click < 2.0, d);
}

// ── 6c. Noises only ─────────────────────────────────────────────────────────

/// RMS, dB, of a hard E chord on the folk guitar over [from, to] seconds,
/// with Noises only set to [only], Pick noise, Finger noise and Fret buzz as
/// given.
static double noises_db(int only, float pick, float finger, float buzz, double from, double to) {
    gf_riff_params p;
    gf_riff_default_params(&p);
    p.guitar = GF_RIFF_GUITAR_FOLK;
    p.noises_only = only;
    p.pick_noise = pick;
    p.finger_noise = finger;
    p.fret_buzz = buzz;
    gf_riff* r = gf_riff_create(SR);
    gf_riff_set_params(r, &p);
    free(render(r, SR / 4));    // let the switch settle (it fades over ~20 ms)
    static const int open_chord[] = {40, 47, 52, 56, 59, 64};
    for (int i = 0; i < 6; ++i) gf_riff_note_on(r, open_chord[i], 120);
    float* x = render(r, (int)(to * SR));
    const int a = (int)(from * SR);
    const double l = db(rms(x + a, (int)(to * SR) - a));
    free(x);
    gf_riff_destroy(r);
    return l;
}

static void noises_on(gf_riff* r, int k) {
    gf_riff_params p;
    gf_riff_default_params(&p);
    p.noises_only = k >= 10;
    gf_riff_set_params(r, &p);
}

static void test_noises_only(void) {
    printf("\n6c. Noises only\n");
    char d[160];
    const double full = noises_db(0, 0.5f, 0.3f, 0.0f, 0.0, 0.05);
    const double none = noises_db(1, 0.0f, 0.0f, 0.0f, 0.0, 0.5);
    snprintf(d, sizeof d, "%.1f dB against %.1f dB with the strings", none, full);
    report("with every noise at 0 nothing is heard", none < full - 80.0, d);
    const double pick = noises_db(1, 1.0f, 0.0f, 0.0f, 0.0, 0.05);
    const double tail = noises_db(1, 1.0f, 0.0f, 0.0f, 0.2, 0.5);
    snprintf(d, sizeof d, "attack %.1f dB, 0.2-0.5 s %.1f dB, strings %.1f dB", pick, tail, full);
    report("the pick is heard at the attack, below the strings, then stops",
           pick > full - 40.0 && pick < full && tail < pick - 30.0, d);
    const double quiet = noises_db(1, 0.0f, 0.0f, 0.0f, 0.05, 0.4);
    const double buzz = noises_db(1, 0.0f, 0.0f, 0.8f, 0.05, 0.4);
    snprintf(d, sizeof d, "0.05-0.4 s: %.1f dB with Fret buzz, %.1f dB without", buzz, quiet);
    report("fret buzz goes on while the strings swing wide", buzz > quiet + 40.0, d);
    const double click = click_ratio(noises_on);
    snprintf(d, sizeof d, "largest step %.2fx the note's own", click);
    report("switching to noises only does not click", click < 1.0, d);
}

// ── 7. Robustness and cost ──────────────────────────────────────────────────

/// Peak of [secs] seconds of random playing at [rate] from [seed]: random
/// notes, releases, bends of up to an octave, vibrato, the pedal, and every
/// switch flipped at random, Feedback full when [feedback]. 1e30 when a
/// sample is not finite.
static double random_play_peak(double rate, unsigned seed, int secs, int feedback) {
    srand(seed);
    gf_riff* r = gf_riff_create((float)rate);
    gf_riff_set_noise_bank(r, g_bank);
    gf_riff_params p;
    float buf[256];
    double peak = 0;
    for (int b = 0; b < (int)(secs * rate / 256); ++b) {
        if (b % 8 == 0) {
            gf_riff_default_params(&p);
            p.palm_mute = (float)(rand() % 2);
            p.pick_pos = (float)(rand() % 2);
            p.pickup = rand() % 4;
            p.humbucker = rand() % 2;
            p.tone = (float)(rand() % 2);
            p.sustain = (float)(rand() % 2);
            p.attack = (float)(rand() % 2);
            p.bend_range = 12.0f;
            p.legato = rand() % 2;
            p.legato_overlap = rand() % 2;
            p.pedal_sustain = (float)(rand() % 2);
            p.feedback = feedback ? 1.0f : (float)(rand() % 2);
            p.fb_harmonic = rand() % 4;
            p.pick_noise = (float)(rand() % 2);
            p.fret_mute = rand() % 4 == 0;
            p.ghost_velocity = rand() % 2 ? 0 : rand() % 128;
            p.fret_buzz = (float)(rand() % 2);
            p.finger_noise = (float)(rand() % 2);
            p.finger_slide = (float)(rand() % 100) / 99.0f;
            p.slide_auto = rand() % 2;
            p.guitar = rand() % GF_RIFF_GUITAR_COUNT;
            p.body = (float)(rand() % 2);
            p.noises_only = rand() % 4 == 0;
            p.noise_samples = rand() % 2;
            gf_riff_set_params(r, &p);
            gf_riff_pitch_bend(r, (float)(rand() % 3) - 1.0f);
            gf_riff_vibrato(r, (float)(rand() % 2));
            gf_riff_sustain_pedal(r, rand() % 2);
        }
        const int note = 20 + rand() % 100;
        if (rand() % 3 == 0) gf_riff_note_on(r, note, 1 + rand() % 127);
        if (rand() % 3 == 0) gf_riff_note_off(r, 20 + rand() % 100);
        if (rand() % 200 == 0) gf_riff_all_notes_off(r);
        gf_riff_process(r, buf, 256);
        for (int i = 0; i < 256; ++i) {
            if (!isfinite(buf[i])) { gf_riff_destroy(r); return 1e30; }
            peak = fmax(peak, fabs(buf[i]));
        }
    }
    gf_riff_destroy(r);
    return peak;
}

static void test_robustness(void) {
    printf("\n7. Robustness and cost\n");
    const double peak = random_play_peak(SR, 7, 20, 0);
    const int finite = peak < 1e29;
    // The same at high rates, where a re-pick's damping and a short loop
    // last more samples: quick re-picks dropping in pitch once blew up there.
    double high = 0;
    static const double rates[] = {96000, 192000};
    for (int k = 0; k < 2; ++k) {
        for (unsigned seed = 1; seed <= 4; ++seed) {
            high = fmax(high, random_play_peak(rates[k], seed, 10, 1));
        }
    }
    char dh[96];
    snprintf(dh, sizeof dh, "worst peak %.2f over 8 runs at 96 and 192 kHz, feedback full", high);
    // Normal playing peaks under 0.9 here (a full chord at velocity 127
    // reaches about 0.9); the old fold reached 2 to 35.
    report("random playing at high sample rates stays bounded", high < 1.5, dh);
    char d[96];
    snprintf(d, sizeof d, "peak %.2f over 20 s of random playing", peak);
    report("random playing at extreme settings stays finite and bounded",
           finite && peak < 4.0, d);

    // Headroom: six strings struck as hard as MIDI allows.
    gf_riff* r = gf_riff_create(SR);
    gf_riff_params p;
    float buf[256];
    static const int e_chord[] = {40, 47, 52, 56, 59, 64};
    for (int i = 0; i < 6; ++i) gf_riff_note_on(r, e_chord[i], 127);
    float* strum = render(r, SR);
    double top = 0;
    for (int i = 0; i < SR; ++i) top = fmax(top, fabs(strum[i]));
    snprintf(d, sizeof d, "peak %.2f (%.1f dBFS)", top, db(top));
    report("a full chord at maximum velocity stays below full scale",
           top < 1.0 && top > 0.25, d);
    free(strum);
    gf_riff_destroy(r);

    // Six strings ringing for ten seconds.
    r = gf_riff_create(SR);
    gf_riff_default_params(&p);
    p.sustain = 1.0f;
    gf_riff_set_params(r, &p);
    static const int open_chord[] = {40, 47, 52, 56, 59, 64};
    for (int i = 0; i < 6; ++i) gf_riff_note_on(r, open_chord[i], 100);
    const clock_t t0 = clock();
    for (int b = 0; b < 10 * SR / 256; ++b) gf_riff_process(r, buf, 256);
    const double secs = (double)(clock() - t0) / CLOCKS_PER_SEC;
    snprintf(d, sizeof d, "10 s of six ringing strings in %.3f s (%.0fx real time)",
             secs, 10.0 / secs);
    report("cheap enough for a phone", secs < 0.5, d);

    gf_riff_set_sample_rate(r, 44100.0f);
    gf_riff_process(r, buf, 256);
    report("a rate change silences the strings", rms(buf, 256) == 0.0, "");
    gf_riff_destroy(r);
}

// ── 4d. Pick noise ──────────────────────────────────────────────────────────

/// Energy, dB, above 2 kHz in the [secs] from [start]. Two RBJ high-passes
/// (Q 0.707) run over [x] from the top.
static double hf_db(const float* x, int start, double secs) {
    const double w0 = 2.0 * M_PI * 2000.0 / SR, al = sin(w0) / (2.0 * 0.7071);
    const double a0 = 1.0 + al, c = cos(w0);
    const double b0 = (1.0 + c) / 2.0 / a0, b1 = -(1.0 + c) / a0, b2 = b0;
    const double a1 = -2.0 * c / a0, a2 = (1.0 - al) / a0;
    double x1[2] = {0}, x2[2] = {0}, y1[2] = {0}, y2[2] = {0}, e = 0.0;
    const int end = start + (int)(secs * SR);
    for (int i = 0; i < end; ++i) {
        double v = x[i];
        for (int k = 0; k < 2; ++k) {
            const double y = b0 * v + b1 * x1[k] + b2 * x2[k] - a1 * y1[k] - a2 * y2[k];
            x2[k] = x1[k]; x1[k] = v; y2[k] = y1[k]; y1[k] = y;
            v = y;
        }
        if (i >= start) e += v * v;
    }
    return 10.0 * log10(e / (end - start) + 1e-30);
}

/// Energy above 2 kHz in the 15 ms from [start]: where the pick's click and
/// scrape live.
static double onset_hf_db(const float* x, int start) { return hf_db(x, start, 0.015); }

/// Jump in energy above 2 kHz, dB, when a second note (E4 to F#4) comes
/// 0.3 s after the first: its first 15 ms against the 15 ms just before it,
/// so the first string ringing on does not count. Hammered on with
/// [legato], picked without; [noise] is the Pick noise control.
static double second_note_hf(float noise, int legato) {
    gf_riff* r = gf_riff_create(SR);
    gf_riff_debug_set_humanize(r, 0);
    gf_riff_params p;
    gf_riff_default_params(&p);
    p.pick_noise = noise;
    p.legato = legato;
    gf_riff_set_params(r, &p);
    gf_riff_note_on(r, 64, 100);
    const int lead = (int)(0.3 * SR), tail = SR / 10;
    float* x = malloc(sizeof(float) * (size_t)(lead + tail));
    float* a = render(r, lead);
    memcpy(x, a, sizeof(float) * (size_t)lead);
    free(a);
    gf_riff_note_on(r, 66, 100);
    float* b = render(r, tail);
    memcpy(x + lead, b, sizeof(float) * (size_t)tail);
    free(b);
    const double jump = onset_hf_db(x, lead) - onset_hf_db(x, lead - (int)(0.015 * SR));
    free(x);
    gf_riff_destroy(r);
    return jump;
}

/// Level, dB, of one picked note from 50 to 150 ms: the note itself, after
/// the attack's noises are over.
static double body_db(float noise) {
    gf_riff* r = gf_riff_create(SR);
    gf_riff_debug_set_humanize(r, 0);
    gf_riff_params p;
    gf_riff_default_params(&p);
    p.pick_noise = noise;
    gf_riff_set_params(r, &p);
    gf_riff_note_on(r, 52, 100);
    float* x = render(r, (int)(0.15 * SR));
    const int a = (int)(0.05 * SR);
    const double v = db(rms(x + a, (int)(0.1 * SR)));
    free(x);
    gf_riff_destroy(r);
    return v;
}

/// Energy above 2 kHz, dB, in the first 3 ms of a re-pick of a ringing low
/// E: the damping before the new pick starts, when the old note is stopped
/// by the pick and (with Pick noise) rattles against it.
static double repick_hf(float noise) {
    gf_riff* r = gf_riff_create(SR);
    gf_riff_debug_set_humanize(r, 0);
    gf_riff_params p;
    gf_riff_default_params(&p);
    p.pick_noise = 0.0f;   // the first pick the same both times
    gf_riff_set_params(r, &p);
    gf_riff_note_on(r, 40, 120);
    free(render(r, (int)(0.2 * SR)));
    p.pick_noise = noise;
    gf_riff_set_params(r, &p);
    gf_riff_note_on(r, 40, 100);
    float* x = render(r, SR / 10);
    const double hf = hf_db(x, 0, 0.003);
    free(x);
    gf_riff_destroy(r);
    return hf;
}

static void test_pick_noise(void) {
    printf("\n4d. Pick noise\n");
    char d[160];
    const double pick = second_note_hf(0.5f, 0), slurred = second_note_hf(0.5f, 1);
    const double pick0 = second_note_hf(0.0f, 0), slurred0 = second_note_hf(0.0f, 1);
    const double gap = pick - slurred, gap0 = pick0 - slurred0;
    snprintf(d, sizeof d, "jump above 2 kHz, pick minus hammer-on: %+.1f dB (Pick noise 50%%), "
             "%+.1f dB (off)", gap, gap0);
    // Measured: +6.9 dB at 50 %, +4.2 dB off (the burst alone is a little
    // brighter than a finger's). The scrape was 6.6 times louder when this
    // was written (+8.4 dB); a recorded guitar's attack set it lower.
    report("a picked note has a click a hammer-on does not", gap > 6.0 && gap > gap0 + 2.0, d);

    // The first note is picked the same way both times, then Pick noise
    // moves before the hammer-on: a slur that took any of it would differ.
    float* h[2];
    for (int k = 0; k < 2; ++k) {
        gf_riff* r = gf_riff_create(SR);
        gf_riff_debug_set_humanize(r, 0);
        gf_riff_params p;
        gf_riff_default_params(&p);
        p.pick_noise = 0.0f;
        p.legato = 1;
        gf_riff_set_params(r, &p);
        gf_riff_note_on(r, 64, 100);
        free(render(r, (int)(0.3 * SR)));
        p.pick_noise = (float)k;
        gf_riff_set_params(r, &p);
        gf_riff_note_on(r, 66, 100);
        gf_riff_note_off(r, 66);   // and a pull-off back to E4
        h[k] = render(r, SR / 5);
        gf_riff_destroy(r);
    }
    double diff = 0.0;
    for (int i = 0; i < SR / 5; ++i) diff = fmax(diff, fabs(h[0][i] - h[1][i]));
    free(h[0]);
    free(h[1]);
    snprintf(d, sizeof d, "largest difference, Pick noise off vs full: %g", diff);
    report("hammer-ons and pull-offs carry no pick noise", diff == 0.0, d);

    const double b0 = body_db(0.0f), b1 = body_db(1.0f);
    snprintf(d, sizeof d, "50-150 ms after the pick: %.1f dB off, %.1f dB full", b0, b1);
    report("the noises stay at the attack: the note's level barely moves",
           fabs(b1 - b0) < 3.0, d);

    const double r0 = repick_hf(0.0f), r1 = repick_hf(1.0f);
    snprintf(d, sizeof d, "first 3 ms of a re-pick, above 2 kHz: %.1f dB off, %.1f dB full",
             r0, r1);
    report("picking a ringing string rattles against the pick", r1 > r0 + 6.0, d);
}

// ── 4e. Fret-hand mute ──────────────────────────────────────────────────────

/// Levels, dB, of one note: its first 15 ms ([onset]) and 100-200 ms after
/// it starts ([late]). [fret_mute], [ghost] and [palm] set the controls.
static void mute_levels(int note, int velocity, int fret_mute, int ghost, float palm,
                        double* onset, double* late) {
    gf_riff* r = gf_riff_create(SR);
    gf_riff_debug_set_humanize(r, 0);
    gf_riff_params p;
    gf_riff_default_params(&p);
    p.fret_mute = fret_mute;
    p.ghost_velocity = ghost;
    p.palm_mute = palm;
    gf_riff_set_params(r, &p);
    // Let the palm settle on the strings before the note.
    free(render(r, SR / 10));
    gf_riff_note_on(r, note, velocity);
    float* x = render(r, SR / 5);
    *onset = db(rms(x, (int)(0.015 * SR)));
    *late = db(rms(x + SR / 10, SR / 10));
    free(x);
    gf_riff_destroy(r);
}

/// Turns Fret mute on at the event's first block.
static void fret_mute_on(gf_riff* r, int k) {
    if (k != 0) return;
    gf_riff_params p;
    gf_riff_default_params(&p);
    p.fret_mute = 1;
    gf_riff_set_params(r, &p);
}

static void test_fret_mute(void) {
    printf("\n4e. Fret-hand mute\n");
    char d[200];
    double on_n, late_n, on_d, late_d, on_p, late_p;
    mute_levels(45, 100, 0, 0, 0.0f, &on_n, &late_n);
    mute_levels(45, 100, 1, 0, 0.0f, &on_d, &late_d);
    mute_levels(45, 100, 0, 0, 1.0f, &on_p, &late_p);
    snprintf(d, sizeof d, "100-200 ms: %.1f dB ringing, %.1f palm-muted, %.1f dead; "
             "first 15 ms: %.1f ringing, %.1f dead", late_n, late_p, late_d, on_n, on_d);
    report("a dead note is a short chk, far shorter than a palm mute",
           late_d < late_n - 40.0 && late_d < late_p - 20.0 && on_d > on_n - 8.0, d);

    // Ghost notes: under the threshold dead, played firmly; over it, normal.
    double on_g, late_g, on_hi, late_hi, on_soft, late_soft;
    mute_levels(45, 10, 0, 40, 0.0f, &on_g, &late_g);
    mute_levels(45, 100, 0, 40, 0.0f, &on_hi, &late_hi);
    mute_levels(45, 10, 0, 0, 0.0f, &on_soft, &late_soft);
    snprintf(d, sizeof d, "threshold 40: velocity 10 at %.1f dB late (onset %.1f, %.1f for a "
             "dead note at 100), velocity 100 at %.1f dB late", late_g, on_g, on_d, late_hi);
    report("ghost notes: soft keys play a firm chk, hard keys ring",
           late_g < late_n - 40.0 && on_g > on_d - 6.0 && fabs(late_hi - late_n) < 1.0, d);
    snprintf(d, sizeof d, "threshold off: velocity 10 at %.1f dB late, dead note %.1f",
             late_soft, late_d);
    report("with the threshold off, soft notes ring", late_soft > late_d + 20.0, d);

    // Turning the switch on stops a ringing chord, without a click.
    gf_riff* r = gf_riff_create(SR);
    static const int chord[] = {40, 47, 52, 56, 59, 64};
    for (int i = 0; i < 6; ++i) gf_riff_note_on(r, chord[i], 100);
    float* a = render(r, SR / 2);
    const double before = db(rms(a + SR / 4, SR / 4));
    free(a);
    fret_mute_on(r, 0);
    float* b = render(r, SR / 4);
    const double after = db(rms(b + (int)(0.15 * SR), SR / 10));
    free(b);
    gf_riff_destroy(r);
    const double click = click_ratio(fret_mute_on);
    snprintf(d, sizeof d, "chord %.1f dB, %.1f dB 150-250 ms after; largest step %.2fx steady",
             before, after, click);
    report("turning Fret mute on stops what rings, without a click",
           after < before - 40.0 && click < 1.2, d);

    // Legato on, Fret mute on: the next close note is picked, not slurred.
    r = gf_riff_create(SR);
    gf_riff_params p;
    gf_riff_default_params(&p);
    p.legato = 1;
    p.fret_mute = 1;
    gf_riff_set_params(r, &p);
    gf_riff_note_on(r, 64, 100);
    free(render(r, SR / 50));
    gf_riff_note_on(r, 66, 100);
    free(render(r, SR / 50));
    int still64 = 0;
    for (int i = 0; i < GF_RIFF_STRINGS; ++i) still64 |= gf_riff_string_note(r, i) == 64;
    gf_riff_destroy(r);
    report("a dead note never slurs: the next note is picked on its own string", still64,
           "");

    // Feedback full, the key held: a dead string stays dead.
    r = gf_riff_create(SR);
    gf_riff_default_params(&p);
    p.fret_mute = 1;
    p.feedback = 1.0f;
    gf_riff_set_params(r, &p);
    gf_riff_note_on(r, 52, 100);
    free(render(r, 2 * SR));
    float* c = render(r, SR / 2);
    const double fb = db(rms(c, SR / 2));
    free(c);
    gf_riff_destroy(r);
    snprintf(d, sizeof d, "held dead note with Feedback full, after 2 s: %.1f dB", fb);
    report("a dead string never feeds back", fb < -100.0, d);
}

// ── 4f. Fret buzz ───────────────────────────────────────────────────────────

/// Share of the energy above 2 kHz, dB, in [secs] seconds from [start] of
/// a low E at [velocity] with Fret buzz at [buzz]: where the sizzle shows.
static double buzz_share(float buzz, int velocity, double start, double secs) {
    gf_riff* r = gf_riff_create(SR);
    gf_riff_debug_set_humanize(r, 0);
    gf_riff_params p;
    gf_riff_default_params(&p);
    p.fret_buzz = buzz;
    gf_riff_set_params(r, &p);
    gf_riff_note_on(r, 40, velocity);
    const int a = (int)(start * SR), n = (int)(secs * SR);
    float* x = render(r, a + n);
    const double hf = hf_db(x, a, secs);
    const double all = db(rms(x + a, n));
    free(x);
    gf_riff_destroy(r);
    return hf - all;
}

/// How much what Fret buzz adds to [note] (velocity 110, 0.1-0.4 s, above
/// 2 kHz) repeats from one period to the next: the normalised correlation
/// of that added signal with itself one period later, searched within 3%
/// for the stiff string's stretched partials. A buzz pitched on the note
/// comes close to 1; a hiss stays low (white noise in its place: 0.25).
static double buzz_periodicity(int note, float buzz) {
    const int n = SR / 2;
    float* x[2];
    for (int k = 0; k < 2; ++k) {
        gf_riff* r = gf_riff_create(SR);
        gf_riff_debug_set_humanize(r, 0);
        gf_riff_params p;
        gf_riff_default_params(&p);
        p.fret_buzz = k ? buzz : 0.0f;
        gf_riff_set_params(r, &p);
        gf_riff_note_on(r, note, 110);
        x[k] = render(r, n);
        gf_riff_destroy(r);
    }
    // The added part, high-passed at 2 kHz (two RBJ sections).
    const double w0 = 2.0 * M_PI * 2000.0 / SR, al = sin(w0) / (2.0 * 0.7071);
    const double a0 = 1.0 + al, c = cos(w0);
    const double b0 = (1.0 + c) / 2.0 / a0, b1 = -(1.0 + c) / a0, b2 = b0;
    const double a1 = -2.0 * c / a0, a2 = (1.0 - al) / a0;
    double x1[2] = {0}, x2[2] = {0}, y1[2] = {0}, y2[2] = {0};
    float* dd = malloc(sizeof(float) * (size_t)n);
    for (int i = 0; i < n; ++i) {
        double v = (double)x[1][i] - x[0][i];
        for (int k = 0; k < 2; ++k) {
            const double y = b0 * v + b1 * x1[k] + b2 * x2[k] - a1 * y1[k] - a2 * y2[k];
            x2[k] = x1[k]; x1[k] = v; y2[k] = y1[k]; y1[k] = y;
            v = y;
        }
        dd[i] = (float)v;
    }
    const double period = SR / note_hz(note);
    const int from = SR / 10, to = (int)(0.4 * SR);
    double best = -1.0;
    for (int lag = (int)(0.97 * period); lag <= (int)(1.03 * period) + 1; ++lag) {
        double num = 0, d1 = 0, d2 = 0;
        for (int i = from; i < to; ++i) {
            num += (double)dd[i] * dd[i + lag];
            d1 += (double)dd[i] * dd[i];
            d2 += (double)dd[i + lag] * dd[i + lag];
        }
        best = fmax(best, num / sqrt(d1 * d2 + 1e-30));
    }
    free(dd);
    free(x[0]);
    free(x[1]);
    return best;
}

static void test_fret_buzz(void) {
    printf("\n4f. Fret buzz\n");
    char d[200];
    // A little: only the hard note reaches the frets.
    const double hard0 = buzz_share(0.0f, 110, 0.02, 0.1), hard3 = buzz_share(0.3f, 110, 0.02, 0.1);
    const double soft0 = buzz_share(0.0f, 60, 0.02, 0.1), soft3 = buzz_share(0.3f, 60, 0.02, 0.1);
    snprintf(d, sizeof d, "above 2 kHz, Fret buzz 30%%: hard low E %+.1f dB, soft one %+.1f dB",
             hard3 - hard0, soft3 - soft0);
    report("a little fret buzz touches only hard notes",
           hard3 - hard0 > 5.0 && fabs(soft3 - soft0) < 0.5, d);

    // The buzz lasts while the swing still reaches the frets, then stops:
    // after 2 s a hard low E at 60% no longer touches them.
    const double late0 = buzz_share(0.0f, 110, 2.0, 0.2), late6 = buzz_share(0.6f, 110, 2.0, 0.2);
    const double early6 = buzz_share(0.6f, 110, 0.02, 0.1);
    snprintf(d, sizeof d, "Fret buzz 60%%, hard low E: %+.1f dB at the attack, %+.1f dB after 2 s",
             early6 - hard0, late6 - late0);
    report("the buzz stops once the note no longer reaches the frets",
           early6 - hard0 > 5.0 && late6 - late0 < 3.0, d);

    // Full: even a soft note buzzes, and keeps buzzing.
    const double soft10 = buzz_share(1.0f, 60, 0.02, 0.1);
    const double softlate0 = buzz_share(0.0f, 60, 1.0, 0.2), softlate10 = buzz_share(1.0f, 60, 1.0, 0.2);
    snprintf(d, sizeof d, "Fret buzz full, soft low E: %+.1f dB at the attack, %+.1f dB after 1 s",
             soft10 - soft0, softlate10 - softlate0);
    report("full fret buzz reaches soft notes and lasts",
           soft10 - soft0 > 8.0 && softlate10 - softlate0 > 8.0, d);

    // Pitched on the note, not a hiss: each slap comes back once a period.
    const double per_e = buzz_periodicity(40, 0.6f), per_a = buzz_periodicity(45, 0.6f);
    snprintf(d, sizeof d, "what the buzz adds repeats period to period at %.2f (E2), %.2f (A2); "
             "a hiss: 0.25", per_e, per_a);
    report("the buzz is pitched on the note, not a hiss", per_e > 0.5 && per_a > 0.5, d);

    // In tune, even at full buzz: the slap changes the tone, not the note.
    gf_riff_params p;
    gf_riff_default_params(&p);
    p.fret_buzz = 1.0f;
    static const int notes[] = {40, 45, 52, 64, 76};
    double worst = 0.0;
    for (int k = 0; k < 5; ++k) worst = fmax(worst, fabs(tuning_error(SR, notes[k], &p)));
    snprintf(d, sizeof d, "worst %.2f cents over E2, A2, E3, E4, E5 at full buzz", worst);
    report("fret buzz keeps the notes in tune", worst < 3.0, d);
}

// ── 4g. Finger noise ────────────────────────────────────────────────────────

/// What Finger noise adds, dB, in the 100 ms after key [a] is let go, held
/// 0.4 s: the lift off it. -300 when it adds nothing at all. Slide auto is
/// off: only the lift is measured.
static double lift_added(int a) {
    const int lead = (int)(0.4 * SR), n = SR / 10;
    float* x[2];
    for (int k = 0; k < 2; ++k) {
        gf_riff* r = gf_riff_create(SR);
        gf_riff_debug_set_humanize(r, 0);
        gf_riff_params p;
        gf_riff_default_params(&p);
        p.finger_noise = (float)k;
        p.slide_auto = 0;
        gf_riff_set_params(r, &p);
        gf_riff_note_on(r, a, 100);
        free(render(r, lead));
        gf_riff_note_off(r, a);
        x[k] = render(r, n);
        gf_riff_destroy(r);
    }
    double e = 0.0;
    for (int i = 0; i < n; ++i) {
        const double v = (double)x[1][i] - x[0][i];
        e += v * v;
    }
    free(x[0]);
    free(x[1]);
    return e > 0.0 ? 10.0 * log10(e / n) : -300.0;
}

#define SLIDE_PHRASES 24

/// Plays [note] SLIDE_PHRASES times, held [hold] s then let go for [gap] s,
/// with Slide auto on and off at full Finger noise, and stores in [added]
/// what Slide auto adds to each gap, dB (-300 for nothing). Returns how many
/// gaps squeaked.
static int slide_gaps(int note, double hold, double gap, double* added) {
    const int nh = (int)(hold * SR), ng = (int)(gap * SR);
    gf_riff* r[2];
    for (int k = 0; k < 2; ++k) {
        r[k] = gf_riff_create(SR);
        gf_riff_debug_set_humanize(r[k], 0);
        gf_riff_params p;
        gf_riff_default_params(&p);
        p.finger_noise = 1.0f;
        p.slide_auto = k;
        gf_riff_set_params(r[k], &p);
    }
    int squeaks = 0;
    for (int j = 0; j < SLIDE_PHRASES; ++j) {
        float* x[2];
        for (int k = 0; k < 2; ++k) {
            gf_riff_note_on(r[k], note, 100);
            free(render(r[k], nh));
            gf_riff_note_off(r[k], note);
            x[k] = render(r[k], ng);
        }
        double e = 0.0;
        for (int i = 0; i < ng; ++i) {
            const double v = (double)x[1][i] - x[0][i];
            e += v * v;
        }
        added[j] = e > 0.0 ? 10.0 * log10(e / ng) : -300.0;
        if (added[j] > -70.0) squeaks++;
        free(x[0]);
        free(x[1]);
    }
    gf_riff_destroy(r[0]);
    gf_riff_destroy(r[1]);
    return squeaks;
}

/// A slide control move: at [ms], the control reads [value] (0-127).
typedef struct { int ms; int value; } slide_step;

/// A real gesture on an Alesis Vortex ribbon, captured with aseqdump: one
/// sweep down its length in 370 ms. The ribbon sends bursts of values every
/// ~32 ms, and falls back to 0 when the finger lifts.
static const slide_step k_vortex_sweep[] = {
    {0, 126}, {34, 124}, {34, 123}, {65, 120}, {65, 119}, {65, 118}, {101, 115},
    {102, 113}, {102, 112}, {102, 111}, {102, 109}, {130, 107}, {130, 105},
    {130, 104}, {130, 103}, {130, 101}, {130, 100}, {162, 97}, {162, 96},
    {162, 95}, {162, 93}, {162, 92}, {162, 91}, {162, 89}, {194, 86}, {194, 85},
    {194, 84}, {194, 82}, {194, 81}, {194, 80}, {194, 78}, {226, 76}, {226, 75},
    {226, 74}, {226, 73}, {226, 72}, {226, 71}, {226, 70}, {226, 69}, {226, 68},
    {272, 66}, {272, 65}, {272, 64}, {272, 63}, {272, 61}, {272, 60}, {272, 59},
    {272, 58}, {272, 56}, {304, 54}, {304, 52}, {304, 51}, {304, 50}, {304, 49},
    {304, 47}, {304, 46}, {304, 45}, {304, 44}, {336, 41}, {336, 40}, {336, 38},
    {336, 37}, {336, 36}, {336, 35}, {336, 33}, {336, 32}, {336, 31}, {368, 28},
    {368, 27}, {368, 26}, {368, 24}, {368, 23}, {369, 22}, {369, 20}, {369, 19},
    {369, 18}, {369, 0},
};

/// Plays [n] slide control moves with no note, at Finger noise [amount], in
/// 128-sample blocks as a host would (each block sees the last value that
/// arrived before it), after 0.2 s at the first value. Returns the output
/// from the first move on, [len] samples, which the caller frees. When
/// [hz] is not NULL, stores there the mean ridge rate over [probe_a,
/// probe_b) samples.
static float* slide_replay_probe(const slide_step* steps, int n, float amount, int len,
                                 double* hz, int probe_a, int probe_b) {
    gf_riff* r = gf_riff_create(SR);
    gf_riff_params p;
    gf_riff_default_params(&p);
    p.finger_noise = amount;
    p.finger_slide = steps[0].value / 127.0f;
    gf_riff_set_params(r, &p);
    free(render(r, SR / 5));
    float* x = (float*)calloc((size_t)len + 128, sizeof(float));
    double sum = 0.0;
    int count = 0;
    int k = 0;
    for (int pos = 0; pos < len; pos += 128) {
        while (k < n && steps[k].ms * (SR / 1000) <= pos) {
            p.finger_slide = steps[k++].value / 127.0f;
        }
        gf_riff_set_params(r, &p);
        gf_riff_process(r, x + pos, 128);
        if (hz && pos >= probe_a && pos < probe_b) {
            sum += gf_riff_debug_slide_hz(r);
            count++;
        }
    }
    if (hz) *hz = count ? sum / count : 0.0;
    gf_riff_destroy(r);
    return x;
}

/// The same, without measuring the ridge rate.
static float* slide_replay(const slide_step* steps, int n, float amount, int len) {
    return slide_replay_probe(steps, n, amount, len, NULL, 0, 0);
}

/// Level of [x] over [a, b), dB; -300 for silence.
static double span_db(const float* x, int a, int b) {
    double e = 0.0;
    for (int i = a; i < b; ++i) e += (double)x[i] * x[i];
    return e > 0.0 ? 10.0 * log10(e / (b - a)) : -300.0;
}

/// A steady sweep from [from] to [to] (0-127) over [ms], sent like the
/// Vortex: a burst every 32 ms. Fills [steps] and returns their count.
static int steady_sweep(slide_step* steps, int from, int to, int ms) {
    int n = 0;
    for (int t = 0; t <= ms; t += 32) {
        steps[n].ms = t;
        steps[n].value = from + (to - from) * t / ms;
        n++;
    }
    return n;
}

static void test_finger_noise(void) {
    printf("\n4g. Finger noise\n");
    char d[240];
    double added[SLIDE_PHRASES];

    // A chord held, then let go: the hand moves on, and now and then
    // squeaks, never twice alike.
    const int held = slide_gaps(43, 0.4, 0.35, added);
    double lo = 0.0, hi = -300.0;
    for (int j = 0; j < SLIDE_PHRASES; ++j) {
        if (added[j] <= -70.0) continue;
        lo = fmin(lo, added[j]);
        hi = fmax(hi, added[j]);
    }
    snprintf(d, sizeof d, "G2 on the low E held 0.4 s, let go: %d of %d gaps squeak, "
             "%.1f to %.1f dB", held, SLIDE_PHRASES, lo, hi);
    report("letting go of a held fretted note squeaks now and then",
           held >= 6 && held <= 18 && hi - lo > 3.0, d);

    // Staccato: the hand stays put.
    const int stab = slide_gaps(43, 0.04, 0.6, added);
    snprintf(d, sizeof d, "G2 held 40 ms: %d of %d gaps squeak", stab, SLIDE_PHRASES);
    report("staccato notes rarely squeak", stab <= 6, d);

    // No finger on a wound string: nothing to squeak.
    const int open = slide_gaps(40, 0.4, 0.35, added);
    snprintf(d, sizeof d, "open low E: %d of %d gaps squeak", open, SLIDE_PHRASES);
    report("an open string never squeaks", open == 0, d);

    // While a key is down, the hand is on the neck: never a squeak, even
    // through a chord change with a key held across it.
    {
        double e = 0.0;
        float* x[2];
        for (int k = 0; k < 2; ++k) {
            gf_riff* r = gf_riff_create(SR);
            gf_riff_params p;
            gf_riff_default_params(&p);
            p.finger_noise = 1.0f;
            p.slide_auto = k;
            gf_riff_set_params(r, &p);
            gf_riff_note_on(r, 43, 100);
            gf_riff_note_on(r, 50, 100);
            free(render(r, SR / 2));
            gf_riff_note_on(r, 55, 100);
            gf_riff_note_off(r, 43);
            gf_riff_note_off(r, 50);
            gf_riff_note_on(r, 48, 100);
            x[k] = render(r, SR / 2);
            gf_riff_destroy(r);
        }
        for (int i = 0; i < SR / 2; ++i) {
            const double v = (double)x[1][i] - x[0][i];
            e += v * v;
        }
        free(x[0]);
        free(x[1]);
        snprintf(d, sizeof d, "chord change with a key held: %s",
                 e == 0.0 ? "bit-exact" : "differs");
        report("no squeak while a key is still down", e == 0.0, d);
    }

    // The slide control, fed a real Vortex gesture: it squeaks all along,
    // with no gap at its bursts, and stops when the ribbon falls to 0.
    {
        const int n = (int)(sizeof k_vortex_sweep / sizeof k_vortex_sweep[0]);
        const int len = SR;   // the 370 ms gesture, then silence
        // The first burst after stillness lands silently (a finger set
        // down), and the speed window fills over the next 64 ms.
        const int frame = SR / 50, a = SR * 130 / 1000, b = SR * 360 / 1000;
        double hz;
        float* x = slide_replay_probe(k_vortex_sweep, n, 1.0f, len, &hz, a, b);
        double lo = 0.0, hi = -300.0;
        for (int i = a; i + frame <= b; i += frame) {
            const double f = span_db(x, i, i + frame);
            lo = fmin(lo, f);
            hi = fmax(hi, f);
        }
        const double after = span_db(x, SR * 700 / 1000, len);
        snprintf(d, sizeof d, "Vortex sweep in 370 ms: 20 ms frames %.1f to %.1f dB, ridges "
                 "at %.0f Hz; from 330 ms after the finger lifts: %.0f dB", lo, hi, hz, after);
        report("a real ribbon sweep squeaks steadily and stops on release",
               hi > -45.0 && hi - lo < 8.0 && hz > 1000.0 && hz < 2200.0 && after < -200.0, d);
        free(x);
    }

    // Faster is higher: the ridge rate follows the speed.
    {
        slide_step st[64];
        const int ns = steady_sweep(st, 10, 110, 600);
        // Past the silent first burst and the window filling, before the end.
        double hs, hf;
        float* slow = slide_replay_probe(st, ns, 1.0f, SR, &hs, SR * 15 / 100, SR * 55 / 100);
        const int nf = steady_sweep(st, 10, 110, 250);
        float* fast = slide_replay_probe(st, nf, 1.0f, SR, &hf, SR * 12 / 100, SR * 24 / 100);
        // 100/127 of the control in 0.6 s and in 0.25 s, at SLIDE_HZ_PER_SPEED.
        const double ws = 520.0 * (100.0 / 127.0) / 0.6, wf = 520.0 * (100.0 / 127.0) / 0.25;
        snprintf(d, sizeof d, "sweep in 600 ms: ridges at %.0f Hz (want %.0f); in 250 ms: "
                 "%.0f Hz (want %.0f)", hs, ws, hf, wf);
        report("the ridge rate follows the slide's speed",
               fabs(hs / ws - 1.0) < 0.2 && fabs(hf / wf - 1.0) < 0.2, d);
        free(slow);
        free(fast);
    }

    // A jump, or Finger noise at 0, is silent.
    {
        const slide_step jump[] = {{0, 20}, {32, 24}, {64, 110}};
        float* x = slide_replay(jump, 3, 1.0f, SR / 2);
        const slide_step move[] = {{0, 10}, {32, 20}, {64, 30}, {96, 40}};
        float* y = slide_replay(move, 4, 0.0f, SR / 2);
        const double j = span_db(x, 0, SR / 2), o = span_db(y, 0, SR / 2);
        snprintf(d, sizeof d, "a jump across the ribbon: %.0f dB; a slide at Finger noise 0: "
                 "%.0f dB", j, o);
        report("a jump or Finger noise at 0 is silent", j < -200.0 && o < -200.0, d);
        free(x);
        free(y);
    }

    // Lifting off: a fretted note ticks, an open one has no finger to lift.
    const double fretted = lift_added(41), open_lift = lift_added(40);
    snprintf(d, sizeof d, "letting go of F2 (fret 1): %.1f dB added; of the open E: %.1f dB",
             fretted, open_lift);
    report("lifting a finger off a fretted note ticks, an open string does not",
           fretted > -66.0 && open_lift < -200.0, d);
}

// ── 4h. Recorded noises ─────────────────────────────────────────────────────

/// Appends [n] bytes of [data] to [buf] at [*len].
static void put(uint8_t* buf, size_t* len, const void* data, size_t n) {
    memcpy(buf + *len, data, n);
    *len += n;
}

static void put_u32(uint8_t* buf, size_t* len, uint32_t v) {
    const uint8_t b[4] = {(uint8_t)v, (uint8_t)(v >> 8), (uint8_t)(v >> 16), (uint8_t)(v >> 24)};
    put(buf, len, b, 4);
}

static void put_u16(uint8_t* buf, size_t* len, uint16_t v) {
    const uint8_t b[2] = {(uint8_t)v, (uint8_t)(v >> 8)};
    put(buf, len, b, 2);
}

/// Appends a chunk [id] holding [n] bytes of [data].
static void put_chunk(uint8_t* buf, size_t* len, const char* id, const void* data, size_t n) {
    put(buf, len, id, 4);
    put_u32(buf, len, (uint32_t)n);
    put(buf, len, data, n);
}

/// A 20-byte name field.
static void put_name(uint8_t* buf, size_t* len, const char* name) {
    char field[20] = {0};
    strncpy(field, name, 19);
    put(buf, len, field, 20);
}

/// Writes a minimal SoundFont 2 with four noises a guitar pack would hold:
/// a chord slide (ChSld_a1, 0.3 s), finger noise (FngDrt_1, 0.2 s), and two
/// pick attacks (0.1 s) mapped to keys 41 and 64 by an instrument named
/// "Kof_Ws", as the Studio FG460s pack has them. Returns 0 on failure.
/// Length of the test soundfont's recorded note, samples (1 s at 44.1 kHz).
#define HD_TEST_LEN 44100

static int write_noise_sf2(const char* path) {
    static const char* names[5] = {"ChSld_a1", "FngDrt_1", "1_Fa_Kz", "6_Mi_Kz", "4La_2"};
    static const int lens[5] = {13230, 8820, 4410, 4410, HD_TEST_LEN};
    // Sample data: decaying noise, each sample followed by 46 zero samples
    // as the format asks. The fifth is a note for HD mode: a 220.5 Hz tone
    // (200 samples a period at 44.1 kHz) with its last 400 samples looped.
    static uint8_t smpl[2 * (13230 + 8820 + 4410 + 4410 + HD_TEST_LEN + 5 * 46)];
    size_t sl = 0;
    uint32_t starts[5];
    unsigned seed = 12345;
    for (int k = 0; k < 5; ++k) {
        starts[k] = (uint32_t)(sl / 2);
        for (int i = 0; i < lens[k] + 46; ++i) {
            seed = seed * 1664525u + 1013904223u;
            int16_t v;
            if (k == 4) {
                const float ph = 2.0f * (float)M_PI * (float)i / 200.0f;
                v = i < lens[k] ? (int16_t)(12000.0f * (sinf(ph) + 0.3f * sinf(2.0f * ph))) : 0;
            } else {
                const float env = i < lens[k] ? expf(-4.0f * (float)i / (float)lens[k]) : 0.0f;
                v = (int16_t)(env * 12000.0f * ((float)(int32_t)seed / 2147483648.0f));
            }
            put_u16(smpl, &sl, (uint16_t)v);
        }
    }
    // pdta tables.
    static uint8_t shdr[6 * 46], inst[3 * 22], ibag[4 * 4], igen[9 * 4];
    size_t hl = 0, il = 0, bl = 0, gl = 0;
    for (int k = 0; k < 6; ++k) {
        put_name(shdr, &hl, k < 5 ? names[k] : "EOS");
        const uint32_t st = k < 5 ? starts[k] : 0, en = k < 5 ? starts[k] + (uint32_t)lens[k] : 0;
        put_u32(shdr, &hl, st);
        put_u32(shdr, &hl, en);
        put_u32(shdr, &hl, k == 4 ? en - 400 : st);
        put_u32(shdr, &hl, en);
        put_u32(shdr, &hl, 44100);
        const uint8_t pitch[2] = {60, 0};
        put(shdr, &hl, pitch, 2);
        put_u16(shdr, &hl, 0);
        put_u16(shdr, &hl, 1);   // mono
    }
    put_name(inst, &il, "Kof_Ws");
    put_u16(inst, &il, 0);
    put_name(inst, &il, "Nrm_Pr");
    put_u16(inst, &il, 2);
    put_name(inst, &il, "EOI");
    put_u16(inst, &il, 3);
    const uint16_t bag_gen[4] = {0, 2, 4, 9};
    for (int z = 0; z < 4; ++z) { put_u16(ibag, &bl, bag_gen[z]); put_u16(ibag, &bl, 0); }
    // Kof_Ws zone 0: key 41 -> sample 2; zone 1: key 64 -> sample 3.
    put_u16(igen, &gl, 43); put_u16(igen, &gl, (uint16_t)(41 | (41 << 8)));
    put_u16(igen, &gl, 53); put_u16(igen, &gl, 2);
    put_u16(igen, &gl, 43); put_u16(igen, &gl, (uint16_t)(64 | (64 << 8)));
    put_u16(igen, &gl, 53); put_u16(igen, &gl, 3);
    // Nrm_Pr: key 57 (A3), looped, root 57, tuned 4 cents down (the tone is
    // 3.9 cents sharp of 220 Hz), sample 4.
    put_u16(igen, &gl, 43); put_u16(igen, &gl, (uint16_t)(57 | (57 << 8)));
    put_u16(igen, &gl, 54); put_u16(igen, &gl, 1);
    put_u16(igen, &gl, 58); put_u16(igen, &gl, 57);
    put_u16(igen, &gl, 52); put_u16(igen, &gl, (uint16_t)(int16_t)-4);
    put_u16(igen, &gl, 53); put_u16(igen, &gl, 4);

    static uint8_t sdta[sizeof smpl + 16], pdta[sizeof shdr + sizeof inst + sizeof ibag + sizeof igen + 64];
    size_t dl = 0, pl = 0;
    put(sdta, &dl, "sdta", 4);
    put_chunk(sdta, &dl, "smpl", smpl, sl);
    put(pdta, &pl, "pdta", 4);
    put_chunk(pdta, &pl, "inst", inst, il);
    put_chunk(pdta, &pl, "ibag", ibag, bl);
    put_chunk(pdta, &pl, "igen", igen, gl);
    put_chunk(pdta, &pl, "shdr", shdr, hl);

    FILE* f = fopen(path, "wb");
    if (!f) return 0;
    uint8_t head[12];
    size_t n = 0;
    put(head, &n, "RIFF", 4);
    put_u32(head, &n, (uint32_t)(4 + 8 + dl + 8 + pl));
    put(head, &n, "sfbk", 4);
    int ok = fwrite(head, 1, n, f) == n;
    uint8_t lh[8];
    size_t m = 0;
    put(lh, &m, "LIST", 4);
    put_u32(lh, &m, (uint32_t)dl);
    ok = ok && fwrite(lh, 1, 8, f) == 8 && fwrite(sdta, 1, dl, f) == dl;
    m = 0;
    put(lh, &m, "LIST", 4);
    put_u32(lh, &m, (uint32_t)pl);
    ok = ok && fwrite(lh, 1, 8, f) == 8 && fwrite(pdta, 1, pl, f) == pl;
    fclose(f);
    return ok;
}

/// Writes a nylon soundfont shaped like the FreePats one to [path]: a single
/// instrument, "Classical guitar", whose one zone spans keys 55-59 (G3-B3)
/// with an unlooped 1 s note at A3 (the 220.5 Hz tone, tuned 4 cents down).
static int write_nylon_sf2(const char* path) {
    static uint8_t smpl[2 * (HD_TEST_LEN + 46)];
    size_t sl = 0;
    for (int i = 0; i < HD_TEST_LEN + 46; ++i) {
        const float ph = 2.0f * (float)M_PI * (float)i / 200.0f;
        const int16_t v = i < HD_TEST_LEN ? (int16_t)(12000.0f * sinf(ph)) : 0;
        put_u16(smpl, &sl, (uint16_t)v);
    }
    static uint8_t shdr[2 * 46], inst[2 * 22], ibag[2 * 4], igen[4 * 4];
    size_t hl = 0, il = 0, bl = 0, gl = 0;
    for (int k = 0; k < 2; ++k) {
        put_name(shdr, &hl, k == 0 ? "A3" : "EOS");
        const uint32_t en = k == 0 ? HD_TEST_LEN : 0;
        put_u32(shdr, &hl, 0);
        put_u32(shdr, &hl, en);
        put_u32(shdr, &hl, 0);       // loop points over the whole note, as
        put_u32(shdr, &hl, en);      // FreePats has them: the zone ignores them
        put_u32(shdr, &hl, 44100);
        const uint8_t pitch[2] = {57, 0};
        put(shdr, &hl, pitch, 2);
        put_u16(shdr, &hl, 0);
        put_u16(shdr, &hl, 1);
    }
    put_name(inst, &il, "Classical guitar");
    put_u16(inst, &il, 0);
    put_name(inst, &il, "EOI");
    put_u16(inst, &il, 1);
    put_u16(ibag, &bl, 0); put_u16(ibag, &bl, 0);
    put_u16(ibag, &bl, 4); put_u16(ibag, &bl, 0);
    put_u16(igen, &gl, 43); put_u16(igen, &gl, (uint16_t)(55 | (59 << 8)));
    put_u16(igen, &gl, 58); put_u16(igen, &gl, 57);
    put_u16(igen, &gl, 52); put_u16(igen, &gl, (uint16_t)(int16_t)-4);
    put_u16(igen, &gl, 53); put_u16(igen, &gl, 0);

    static uint8_t sdta[sizeof smpl + 16], pdta[sizeof shdr + sizeof inst + sizeof ibag + sizeof igen + 64];
    size_t dl = 0, pl = 0;
    put(sdta, &dl, "sdta", 4);
    put_chunk(sdta, &dl, "smpl", smpl, sl);
    put(pdta, &pl, "pdta", 4);
    put_chunk(pdta, &pl, "inst", inst, il);
    put_chunk(pdta, &pl, "ibag", ibag, bl);
    put_chunk(pdta, &pl, "igen", igen, gl);
    put_chunk(pdta, &pl, "shdr", shdr, hl);
    FILE* f = fopen(path, "wb");
    if (!f) return 0;
    uint8_t head[12];
    size_t n = 0;
    put(head, &n, "RIFF", 4);
    put_u32(head, &n, (uint32_t)(4 + 8 + dl + 8 + pl));
    put(head, &n, "sfbk", 4);
    int ok = fwrite(head, 1, n, f) == n;
    uint8_t lh[8];
    size_t m = 0;
    put(lh, &m, "LIST", 4);
    put_u32(lh, &m, (uint32_t)dl);
    ok = ok && fwrite(lh, 1, 8, f) == 8 && fwrite(sdta, 1, dl, f) == dl;
    m = 0;
    put(lh, &m, "LIST", 4);
    put_u32(lh, &m, (uint32_t)pl);
    ok = ok && fwrite(lh, 1, 8, f) == 8 && fwrite(pdta, 1, pl, f) == pl;
    fclose(f);
    return ok;
}

/// A guitar with [bank], Noise samples [on], every noise at full, and the
/// strings silenced (Noises only) so only noises are heard.
static gf_riff* noise_guitar(const gf_riff_noise_bank* bank, int on) {
    gf_riff_params p;
    gf_riff_default_params(&p);
    p.noises_only = 1;
    p.noise_samples = on;
    p.pick_noise = 1.0f;
    p.finger_noise = 1.0f;
    p.slide_auto = 0;
    gf_riff* r = gf_riff_create(SR);
    gf_riff_debug_set_humanize(r, 0);
    gf_riff_set_noise_bank(r, bank);
    gf_riff_set_params(r, &p);
    free(render(r, SR / 4));   // let Noises only settle
    return r;
}

/// RMS, dB, of a picked G2 (fret 3, low E) held 0.3 s then let go, over the
/// pick (first 0.1 s) and over the lift (0.1 s from the release), and how
/// many recordings were playing at the pick and at the lift.
static void pick_and_lift(const gf_riff_noise_bank* bank, int on, double* pick_db,
                          double* lift_db, int* pick_voices, int* lift_voices) {
    gf_riff* r = noise_guitar(bank, on);
    // Counted 10 ms in: the test's pick attack lasts 0.1 s.
    gf_riff_note_on(r, 43, 110);
    free(render(r, SR / 100));
    *pick_voices = gf_riff_debug_sample_voices(r);
    float* a = render(r, SR / 10);
    free(render(r, SR / 5));
    gf_riff_note_off(r, 43);
    float* b = render(r, SR / 10);
    *lift_voices = gf_riff_debug_sample_voices(r);
    *pick_db = db(rms(a, SR / 10));
    *lift_db = db(rms(b, SR / 10));
    free(a);
    free(b);
    gf_riff_destroy(r);
}

/// The Vortex sweep replayed on the slide control of a guitar with [bank]:
/// RMS, dB, while the finger moves (100-350 ms), and from 150 ms after it
/// lifts.
static void ribbon_with_bank(const gf_riff_noise_bank* bank, double* moving, double* after) {
    gf_riff* r = noise_guitar(bank, 1);
    gf_riff_params p;
    gf_riff_default_params(&p);
    p.noises_only = 1;
    p.noise_samples = 1;
    p.finger_noise = 1.0f;
    p.slide_auto = 0;
    const int n = (int)(sizeof k_vortex_sweep / sizeof k_vortex_sweep[0]);
    const int len = SR * 7 / 10;
    float* out = malloc(sizeof(float) * (size_t)len);
    int step = 0;
    for (int done = 0; done < len; done += 64) {
        const int ms = done * 1000 / SR;
        while (step < n && k_vortex_sweep[step].ms <= ms) {
            p.finger_slide = (float)k_vortex_sweep[step].value / 127.0f;
            gf_riff_set_params(r, &p);
            step++;
        }
        gf_riff_process(r, out + done, 64);
    }
    *moving = db(rms(out + SR / 10, SR / 4));
    *after = db(rms(out + SR * 52 / 100, SR * 18 / 100));
    free(out);
    gf_riff_destroy(r);
}

/// Frequency of [x] ([n] samples), Hz, from its rising zero crossings,
/// interpolated.
static double crossing_hz(const float* x, int n) {
    double first = -1.0, last = -1.0;
    int count = 0;
    for (int i = 1; i < n; ++i) {
        if (x[i - 1] < 0.0f && x[i] >= 0.0f) {
            const double t = (i - 1) + x[i - 1] / (double)(x[i - 1] - x[i]);
            if (first < 0.0) first = t; else count++;
            last = t;
        }
    }
    return count > 0 ? SR * count / (last - first) : 0.0;
}

/// A folk guitar in HD mode with [bank], noises off, humanizing off.
static gf_riff* hd_guitar(const gf_riff_noise_bank* bank, int guitar, int hd) {
    gf_riff_params p;
    gf_riff_default_params(&p);
    p.guitar = guitar;
    p.hd = hd;
    p.pick_noise = 0.0f;
    p.finger_noise = 0.0f;
    p.slide_auto = 0;
    gf_riff* r = gf_riff_create(SR);
    gf_riff_debug_set_humanize(r, 0);
    gf_riff_set_noise_bank(r, bank);
    gf_riff_set_params(r, &p);
    free(render(r, SR / 4));   // let the strings' fade settle
    return r;
}

/// HD mode: the strings are the soundfont's notes, played by Riff's hands.
static void test_hd(const gf_riff_noise_bank* bank) {
    char d[200];
    // A3 is recorded (220.5 Hz, tuned 4 cents down: 220 Hz); B3 is not and
    // plays the A3 recording two semitones up.
    gf_riff* r = hd_guitar(bank, GF_RIFF_GUITAR_FOLK, 1);
    gf_riff_note_on(r, 57, 90);
    float* x = render(r, SR / 2);
    const double a3 = crossing_hz(x + SR / 10, SR / 4);
    const int voices = gf_riff_debug_hd_voices(r);
    free(x);
    gf_riff_note_off(r, 57);
    free(render(r, SR / 10));
    gf_riff_note_on(r, 59, 90);
    x = render(r, SR / 2);
    const double b3 = crossing_hz(x + SR / 10, SR / 4);
    free(x);
    snprintf(d, sizeof d, "A3 %.2f Hz (220.00), B3 %.2f Hz (246.94), %d string(s) sounding",
             a3, b3, voices);
    report("HD plays the recorded note, in tune, and shifts it for unrecorded keys",
           voices == 1 && fabs(1200.0 * log2(a3 / 220.0)) < 2.0
           && fabs(1200.0 * log2(b3 / 246.94)) < 2.0, d);

    // A bend glides the recording: two semitones up.
    gf_riff_pitch_bend(r, 1.0f);
    x = render(r, SR / 2);
    const double bent = crossing_hz(x + SR / 5, SR / 4);
    free(x);
    gf_riff_pitch_bend(r, 0.0f);
    snprintf(d, sizeof d, "B3 bent up 2: %.2f Hz (277.18)", bent);
    report("a bend glides the recorded note", fabs(1200.0 * log2(bent / 277.18)) < 5.0, d);

    // Letting go damps it as a lifted finger damps a string; the recording
    // loops, so only the damping can stop it.
    x = render(r, SR / 10);
    const double held = db(rms(x, SR / 10));
    free(x);
    gf_riff_note_off(r, 59);
    free(render(r, SR / 2));
    x = render(r, SR / 10);
    const double gone = db(rms(x, SR / 10));
    free(x);
    snprintf(d, sizeof d, "held %.1f dB, 0.5 s after the release %.1f dB, %d still sounding",
             held, gone, gf_riff_debug_hd_voices(r));
    report("a released note is damped and stops", held > -60.0 && gone < held - 40.0
           && gf_riff_debug_hd_voices(r) == 0, d);

    // A held note keeps sounding past the end of its recording (the loop).
    gf_riff_note_on(r, 57, 90);
    free(render(r, SR * 3 / 2));
    x = render(r, SR / 10);
    const double looped = db(rms(x, SR / 10));
    free(x);
    snprintf(d, sizeof d, "1.5 s into a 1 s recording: %.1f dB", looped);
    report("a held note loops past its recording's end", looped > -60.0, d);
    gf_riff_destroy(r);

    // On another guitar, or switched off, HD changes nothing.
    gf_riff* e0 = hd_guitar(bank, GF_RIFF_GUITAR_ELECTRIC, 0);
    gf_riff* e1 = hd_guitar(bank, GF_RIFF_GUITAR_ELECTRIC, 1);
    gf_riff_note_on(e0, 57, 90);
    gf_riff_note_on(e1, 57, 90);
    float* xa = render(e0, SR / 2);
    float* xb = render(e1, SR / 2);
    report("HD is ignored on the electric guitar",
           memcmp(xa, xb, sizeof(float) * (SR / 2)) == 0 && gf_riff_debug_hd_voices(e1) == 0,
           "bit-exact with HD off");
    free(xa);
    free(xb);
    gf_riff_destroy(e0);
    gf_riff_destroy(e1);

    // The classical guitar plays a nylon soundfont shaped like FreePats'.
    const char* path = "gf_riff_smoke_nylon.sf2";
    gf_riff_noise_bank* nylon = write_nylon_sf2(path) ? gf_riff_noise_bank_load(path) : NULL;
    remove(path);
    const int shaped = nylon && nylon->n_notes == 1 && nylon->notes[0][55].data
                    && nylon->notes[0][59].data == nylon->notes[0][57].data
                    && nylon->notes[0][57].loop_end == nylon->notes[0][57].loop_start;
    snprintf(d, sizeof d, "%d recording(s); keys 55-59 share it, no loop: %s",
             nylon ? nylon->n_notes : -1, shaped ? "yes" : "no");
    report("a one-instrument soundfont gives its zones as notes", shaped, d);
    if (!nylon) return;
    gf_riff* c = hd_guitar(NULL, GF_RIFF_GUITAR_CLASSICAL, 1);
    gf_riff_set_classical_bank(c, nylon);
    gf_riff_note_on(c, 59, 90);
    x = render(c, SR / 2);
    const double b3c = crossing_hz(x + SR / 10, SR / 4);
    const int sounding = gf_riff_debug_hd_voices(c);
    free(x);
    free(render(c, SR));   // held past the recording's end: it rings out
    snprintf(d, sizeof d, "B3 %.2f Hz (246.94), %d sounding; 1.5 s in, %d",
             b3c, sounding, gf_riff_debug_hd_voices(c));
    report("the classical guitar plays it in HD, and an unlooped note ends",
           sounding == 1 && fabs(1200.0 * log2(b3c / 246.94)) < 2.0
           && gf_riff_debug_hd_voices(c) == 0, d);
    gf_riff_destroy(c);
    gf_riff_noise_bank_free(nylon);
}

static void test_recorded_noises(void) {
    printf("\n4h. Recorded noises\n");
    char d[200];
    const char* path = "gf_riff_smoke_noises.sf2";
    gf_riff_noise_bank* bank = write_noise_sf2(path) ? gf_riff_noise_bank_load(path) : NULL;
    remove(path);
    const int found = bank && bank->n_slides == 1 && bank->n_lifts == 1 && bank->n_picks == 2
                   && bank->pick_key[0] == 41 && bank->pick_key[1] == 64 && bank->n_notes == 1;
    snprintf(d, sizeof d, "slides %d, finger noises %d, pick attacks %d (keys %d, %d), notes %d",
             bank ? bank->n_slides : -1, bank ? bank->n_lifts : -1, bank ? bank->n_picks : -1,
             bank && bank->n_picks > 0 ? bank->pick_key[0] : -1,
             bank && bank->n_picks > 1 ? bank->pick_key[1] : -1, bank ? bank->n_notes : -1);
    report("a soundfont's slides, finger noises, pick attacks and notes are read", found, d);
    const char* junk = "gf_riff_smoke_junk.bin";
    FILE* jf = fopen(junk, "wb");
    if (jf) { fputs("RIFF not a soundfont at all", jf); fclose(jf); }
    const int rejected = gf_riff_noise_bank_load(junk) == NULL
                      && gf_riff_noise_bank_load("/nonexistent.sf2") == NULL;
    remove(junk);
    report("a file that is not a soundfont gives no bank", rejected, "");
    if (!bank) return;

    double sp, sl, rp, rl;
    int spv, slv, rpv, rlv;
    pick_and_lift(bank, 0, &sp, &sl, &spv, &slv);
    pick_and_lift(bank, 1, &rp, &rl, &rpv, &rlv);
    snprintf(d, sizeof d, "pick %.1f dB (recorded) / %.1f dB (synthesized); lift %.1f / %.1f dB; "
             "recordings playing: %d at the pick, %d at the lift (0, %d synthesized)",
             rp, sp, rl, sl, rpv, rlv, spv + slv);
    report("Noise samples plays the recorded pick and lift instead",
           rpv == 1 && rlv >= 1 && spv + slv == 0 && rp > -90.0 && rl > -90.0, d);

    // Without a bank, Noise samples changes nothing.
    gf_riff* a = noise_guitar(NULL, 0);
    gf_riff* b = noise_guitar(NULL, 1);
    gf_riff_note_on(a, 43, 110);
    gf_riff_note_on(b, 43, 110);
    float* xa = render(a, SR / 2);
    float* xb = render(b, SR / 2);
    report("without a bank the synthesized noises play, unchanged",
           memcmp(xa, xb, sizeof(float) * (SR / 2)) == 0, "bit-exact with Noise samples off");
    free(xa);
    free(xb);
    gf_riff_destroy(a);
    gf_riff_destroy(b);

    double moving, after;
    ribbon_with_bank(bank, &moving, &after);
    snprintf(d, sizeof d, "while the finger moves %.1f dB; from 150 ms after it lifts %.1f dB",
             moving, after);
    report("the ribbon plays the recorded slide while moving, then stops",
           moving > -70.0 && after < moving - 40.0, d);
    test_hd(bank);
    g_bank = bank;   // kept for section 7, freed at the end
}

int main(void) {
    printf("Riff guitar smoke test\n");
    test_tuning();
    test_microtonal();
    test_decay();
    test_bends();
    test_strings();
    test_legato();
    test_pick_noise();
    test_fret_mute();
    test_fret_buzz();
    test_finger_noise();
    test_recorded_noises();
    test_feedback();
    test_release();
    test_pickups();
    test_acoustic();
    test_noises_only();
    test_robustness();
    gf_riff_noise_bank_free(g_bank);
    printf("\n%s (%d failure%s)\n", g_failures ? "FAILED" : "ALL PASSED",
           g_failures, g_failures == 1 ? "" : "s");
    return g_failures ? 1 : 0;
}
