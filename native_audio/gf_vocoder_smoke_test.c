// gf_vocoder_smoke_test.c — Offline checks for the Vocoder module.
//
// The Vocoder is an insert effect (gfpa_dsp.cpp) driving the gf_vocoder
// engine. These checks go through the same C API the host uses:
//
//   1. A held key sounds at its pitch.
//   2. A tuning table moves it, held note included: Xen's microtonal scales
//      reach the Vocoder.
//   3. With no key held it stays silent, whatever the voice does.
//   4. The voice can come from a microphone reader instead of the input.
//   5. Two instances do not share notes: the module used to be one global.
//
// The "voice" is white noise: it lights every band, so the output is the
// carrier itself, whose period is easy to measure.
//
// Build: see CMakeLists.txt — target "gf_vocoder_smoke_test".
// Run  : ./build/gf_vocoder_smoke_test

#include "gfpa_dsp.h"

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif

#define SR    48000
#define BLOCK 256

static int g_failures = 0;

static void report(const char* name, int ok, const char* detail) {
    printf("   %-58s %s\n", name, ok ? "PASS" : "FAIL");
    if (detail && detail[0]) printf("      %s\n", detail);
    if (!ok) g_failures++;
}

/// Deterministic white noise in [-amp, amp].
static unsigned g_seed = 12345u;
static float noise(float amp) {
    g_seed = g_seed * 1664525u + 1013904223u;
    return amp * (((float)(g_seed >> 8) / 8388608.0f) * 2.0f - 1.0f);
}

/// A Vocoder in Saw mode with the gate open.
static GfpaDspHandle makeVocoder(void) {
    GfpaDspHandle h = gfpa_dsp_create("com.grooveforge.vocoder", SR, 4096);
    if (!h) return NULL;
    gfpa_dsp_set_param(h, "waveform", 0);
    gfpa_dsp_set_param(h, "gateThreshold", 0);
    gfpa_dsp_set_param(h, "bandwidth", 0.2);
    return h;
}

/// Runs [seconds] of noise voice through [h]; keeps the last [keep] output
/// samples in [tail] and returns the output's peak over the run.
static double run(GfpaDspHandle h, double seconds, float voiceAmp,
                  float* tail, int keep) {
    GfpaInsertFn fn = gfpa_dsp_insert_fn(h);
    void* ud = gfpa_dsp_userdata(h);
    static float in[BLOCK], outL[BLOCK], outR[BLOCK];
    const int blocks = (int)(SR * seconds) / BLOCK;
    double peak = 0;
    int written = 0;
    for (int b = 0; b < blocks; b++) {
        for (int i = 0; i < BLOCK; i++) in[i] = noise(voiceAmp);
        fn(in, in, outL, outR, BLOCK, ud);
        for (int i = 0; i < BLOCK; i++) {
            if (fabs(outL[i]) > peak) peak = fabs(outL[i]);
            const int from = blocks * BLOCK - keep;
            const int at = b * BLOCK + i;
            if (tail && at >= from) tail[written++] = outL[i];
        }
    }
    return peak;
}

/// The strongest frequency of [x] between [loHz] and [hiHz], scanned in
/// 0.05 Hz steps (a DFT evaluated at each step). The window keeps the scan
/// on the fundamental: a saw is full of harmonics.
static double pitchOf(const float* x, int n, double loHz, double hiHz) {
    double bestHz = loHz, bestMag = -1;
    for (double hz = loHz; hz <= hiHz; hz += 0.05) {
        const double w = 2.0 * M_PI * hz / SR;
        double re = 0, im = 0;
        for (int i = 0; i < n; i++) {
            // A Hann window, so the neighbouring harmonics do not leak in.
            const double win = 0.5 - 0.5 * cos(2.0 * M_PI * i / (n - 1));
            re += x[i] * win * cos(w * i);
            im -= x[i] * win * sin(w * i);
        }
        const double mag = re * re + im * im;
        if (mag > bestMag) { bestMag = mag; bestHz = hz; }
    }
    return bestHz;
}

static void testPitchAndTuning(void) {
    printf("── Test 1-2: a held key sounds at its pitch, and follows the tuning\n");
    GfpaDspHandle h = makeVocoder();
    if (!h) { report("vocoder created", 0, ""); return; }
    static float tail[8192];

    gfpa_vocoder_note_on(h, 57, 100);                 // A3, 220 Hz
    run(h, 1.0, 0.02f, tail, 8192);
    const double equal = pitchOf(tail, 8192, 190.0, 260.0);
    char d[160];
    snprintf(d, sizeof d, "A3 measured %.1f Hz (220.0 expected)", equal);
    report("A3 plays at 220 Hz", fabs(equal - 220.0) < 2.0, d);

    // A quarter tone up on A only, while the key stays down.
    double cents[128] = {0};
    cents[57] = 50.0;
    gfpa_vocoder_set_tuning(h, cents);
    run(h, 1.0, 0.02f, tail, 8192);
    const double tuned = pitchOf(tail, 8192, 190.0, 260.0);
    const double want = 220.0 * pow(2.0, 50.0 / 1200.0);
    snprintf(d, sizeof d, "held A3 retuned +50 cents: %.1f Hz (%.1f expected)", tuned, want);
    report("a held note moves with the tuning", fabs(tuned - want) < 2.0, d);

    gfpa_vocoder_set_tuning(h, NULL);
    run(h, 0.5, 0.02f, tail, 8192);
    const double back = pitchOf(tail, 8192, 190.0, 260.0);
    snprintf(d, sizeof d, "back to equal temperament: %.1f Hz", back);
    report("NULL returns to equal temperament", fabs(back - 220.0) < 2.0, d);
    gfpa_dsp_destroy(h);
}

static void testSilentWithoutNotes(void) {
    printf("── Test 3: no key held, no sound\n");
    GfpaDspHandle h = makeVocoder();
    const double idle = run(h, 0.5, 0.5f, NULL, 0);
    gfpa_vocoder_note_on(h, 60, 100);
    const double playing = run(h, 0.5, 0.5f, NULL, 0);
    gfpa_vocoder_note_off(h, 60);
    run(h, 0.1, 0.5f, NULL, 0);                       // the release
    const double released = run(h, 0.5, 0.5f, NULL, 0);
    char d[160];
    snprintf(d, sizeof d, "peak idle %.4f, playing %.3f, released %.4f",
             idle, playing, released);
    report("silent until a key, and after it",
           idle == 0.0 && playing > 0.05 && released == 0.0, d);
    gfpa_dsp_destroy(h);
}

/// A stand-in microphone: noise, always available.
static int fakeMic(float* dst, int32_t frames, int32_t contiguous, uint32_t* state) {
    (void)contiguous; (void)state;
    for (int i = 0; i < frames; i++) dst[i] = noise(0.3f);
    return 1;
}

static void testMicReader(void) {
    printf("── Test 4: the voice can be read from the microphone\n");
    GfpaDspHandle h = makeVocoder();
    gfpa_vocoder_note_on(h, 60, 100);
    const double fromSilentInput = run(h, 0.3, 0.0f, NULL, 0);
    gfpa_vocoder_set_mic_reader(h, (intptr_t)(void*)fakeMic);
    const double fromMic = run(h, 0.3, 0.0f, NULL, 0);
    gfpa_vocoder_set_mic_reader(h, 0);
    run(h, 0.3, 0.0f, NULL, 0);
    const double backToInput = run(h, 0.3, 0.0f, NULL, 0);
    char d[160];
    snprintf(d, sizeof d, "silent input %.4f, mic %.3f, input again %.4f",
             fromSilentInput, fromMic, backToInput);
    report("a reader replaces the input, and can be removed",
           fromSilentInput < 1e-3 && fromMic > 0.05 && backToInput < 1e-3, d);
    gfpa_dsp_destroy(h);
}

static void testInstancesAreSeparate(void) {
    printf("── Test 5: two Vocoders do not share their notes\n");
    GfpaDspHandle a = makeVocoder();
    GfpaDspHandle b = makeVocoder();
    gfpa_vocoder_note_on(a, 60, 100);
    const double pa = run(a, 0.3, 0.3f, NULL, 0);
    const double pb = run(b, 0.3, 0.3f, NULL, 0);
    char d[160];
    snprintf(d, sizeof d, "with the key: %.3f, without: %.4f", pa, pb);
    report("a key held on one is not heard on the other", pa > 0.05 && pb == 0.0, d);
    gfpa_dsp_destroy(a);
    gfpa_dsp_destroy(b);
}

int main(void) {
    printf("gf_vocoder_smoke_test — Vocoder module offline checks\n\n");
    testPitchAndTuning();
    testSilentWithoutNotes();
    testMicReader();
    testInstancesAreSeparate();
    printf("\n");
    if (g_failures == 0) {
        printf("ALL TESTS PASSED\n");
        return 0;
    }
    printf("%d TEST(S) FAILED\n", g_failures);
    return 1;
}
