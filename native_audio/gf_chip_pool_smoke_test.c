// gf_chip_pool_smoke_test.c — Chip through the GFPA C API, as the app drives
// it.
//
// gf_chip_smoke_test.c checks the chips themselves; this one checks the
// plumbing between them and the audio backends (packages/.../gfpa_chip.cpp),
// which reaches a Chip through the same gfpa_riff_* calls as a Riff guitar:
//
//   1. A note pushed from the "Dart side" is heard on the next render.
//   2. Settings sent through gfpa_dsp_set_param reach the chip: the chip,
//      the channel, one point of the drawn envelope, the volume, and an FM
//      operator's settings by their `opN_` ids.
//   3. Eight Chips can play at once, beside a Riff; a ninth is refused.
//   4. A removed Chip's render function stays callable and is silent, and
//      a reused pool slot starts silent with the default settings.
//   5. Bypass mutes it; it follows the stream's sample rate.
//
// Build: see CMakeLists.txt — target "gf_chip_pool_smoke_test".
// Run  : ./scripts/run_smoke_tests.sh chip

#include "gfpa_dsp.h"

#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

void gfpa_set_sample_rate(double sampleRate);

typedef void (*RenderFn)(float* outL, float* outR, int32_t frames);

#define BLOCK 256

static int g_failures = 0;

static void report(const char* name, int ok, const char* detail) {
    printf("   %-58s %s\n", name, ok ? "PASS" : "FAIL");
    if (detail && detail[0]) printf("      %s\n", detail);
    if (!ok) g_failures++;
}

/// RMS of [blocks] blocks rendered through [fn].
static double render_rms(RenderFn fn, int blocks) {
    float l[BLOCK], r[BLOCK];
    double s = 0;
    for (int b = 0; b < blocks; ++b) {
        fn(l, r, BLOCK);
        for (int i = 0; i < BLOCK; ++i) s += (double)l[i] * l[i];
    }
    return sqrt(s / (blocks * BLOCK));
}

static RenderFn fn_of(GfpaDspHandle h) { return (RenderFn)(intptr_t)gfpa_riff_render_fn(h); }

static GfpaDspHandle new_chip(void) { return gfpa_dsp_create("com.grooveforge.chip", 48000, 8192); }

/// Sets every step of the drawn envelope to [level] (a held note).
static void flat_envelope(GfpaDspHandle h, double level) {
    char id[16];
    for (int i = 0; i < 16; ++i) {
        snprintf(id, sizeof id, "env_%d", i);
        gfpa_dsp_set_param(h, id, level);
    }
}

/// 1 and 2: a note is heard, and the settings reach the chip.
static void check_notes_and_settings(GfpaDspHandle a, RenderFn fa) {
    char d[128];
    const double before = render_rms(fa, 4);
    gfpa_riff_note_on(a, 69, 100);
    const double after = render_rms(fa, 20);
    snprintf(d, sizeof d, "rms %.5f before the note, %.4f after", before, after);
    report("a queued note is heard on the next render", before == 0.0 && after > 0.01, d);

    // A held envelope, then the volume: 20 % against 100 %.
    flat_envelope(a, 15.0);
    gfpa_dsp_set_param(a, "volume", 100.0);
    render_rms(fa, 8);
    const double loud = render_rms(fa, 8);
    gfpa_dsp_set_param(a, "volume", 20.0);
    render_rms(fa, 8);
    const double quiet = render_rms(fa, 8);
    snprintf(d, sizeof d, "%.1f dB between Volume 100 and 20 %%", 20 * log10(loud / quiet));
    report("the Volume and the drawn envelope reach the chip", loud / quiet > 3.0, d);

    // Switching to the kit stops the held note; a kick is heard.
    gfpa_dsp_set_param(a, "volume", 100.0);
    gfpa_dsp_set_param(a, "chip", 1.0);      // LR35902
    gfpa_dsp_set_param(a, "channel", 6.0);   // Drums
    render_rms(fa, 40);
    const double settled = render_rms(fa, 4);
    gfpa_riff_note_on(a, 36, 120);
    const double kick = render_rms(fa, 8);
    snprintf(d, sizeof d, "rms %.5f once switched, %.4f on the kick", settled, kick);
    report("a change of channel stops the note; the kit plays", settled < 1e-3 && kick > 0.01, d);

    // The YM2612's FM channel: a note sounds; operator 1 turned off (every
    // operator a carrier, so it alone is heard) silences it.
    gfpa_dsp_set_param(a, "chip", 4.0);      // YM2612
    gfpa_dsp_set_param(a, "channel", 7.0);   // FM
    gfpa_dsp_set_param(a, "fm_alg", 7.0);
    for (int k = 2; k <= 4; ++k) {
        char id[16];
        snprintf(id, sizeof id, "op%d_level", k);
        gfpa_dsp_set_param(a, id, 0.0);
    }
    gfpa_dsp_set_param(a, "op1_sustain", 100.0);
    gfpa_dsp_set_param(a, "op1_level", 100.0);
    gfpa_riff_note_on(a, 69, 120);
    render_rms(fa, 8);
    const double fm = render_rms(fa, 8);
    gfpa_dsp_set_param(a, "op1_level", 0.0);
    render_rms(fa, 8);
    const double off = render_rms(fa, 8);
    snprintf(d, sizeof d, "rms %.4f playing, %.6f with operator 1 at 0", fm, off);
    // The YM2612's DAC keeps a small offset even in silence, which the DC
    // blocker takes a moment to remove: judged against the note's level.
    report("the FM channel plays; operator settings reach it by id", fm > 0.05 && off < fm * 0.01, d);
    gfpa_riff_note_off(a, 69);
    gfpa_dsp_set_param(a, "op1_level", 35.0);

    // The 6581's voice: a note sounds; switching its only wave off
    // silences it (a voice with no wave is silent on the chip).
    gfpa_dsp_set_param(a, "chip", 6.0);      // 6581
    gfpa_dsp_set_param(a, "channel", 8.0);   // Voice
    gfpa_dsp_set_param(a, "sid_saw", 1.0);
    gfpa_dsp_set_param(a, "sid_pulse", 0.0);
    gfpa_dsp_set_param(a, "sid_sustain", 15.0);
    gfpa_riff_note_on(a, 57, 120);
    render_rms(fa, 8);
    const double sid = render_rms(fa, 8);
    gfpa_dsp_set_param(a, "sid_saw", 0.0);
    render_rms(fa, 8);
    const double mute = render_rms(fa, 8);
    snprintf(d, sizeof d, "rms %.4f playing, %.6f with no wave", sid, mute);
    report("the 6581 voice plays; its settings reach it by id", sid > 0.02 && mute < sid * 0.01, d);
    gfpa_riff_note_off(a, 57);
    gfpa_dsp_set_param(a, "sid_pulse", 1.0);
    gfpa_dsp_set_param(a, "sid_sustain", 10.0);

    // The YM2612's sampled drums: the kit chosen by id changes the kick's
    // tail (Electro's boom lasts longer than Rock's).
    gfpa_dsp_set_param(a, "chip", 4.0);      // YM2612
    gfpa_dsp_set_param(a, "channel", 6.0);   // Drums
    gfpa_dsp_set_param(a, "dac", 1.0);
    double tails[2];
    for (int kit = 0; kit < 2; ++kit) {
        gfpa_dsp_set_param(a, "dac_kit", (double)kit);
        gfpa_riff_note_on(a, 36, 120);
        render_rms(fa, 40);
        tails[kit] = render_rms(fa, 40);
        render_rms(fa, 200);
    }
    snprintf(d, sizeof d, "kick tail rms: Rock %.4f, Electro %.4f", tails[0], tails[1]);
    report("the YM2612's sampled kits are picked by id", tails[0] > 0.0005 && tails[1] > tails[0] * 1.5, d);
    gfpa_dsp_set_param(a, "dac_kit", 0.0);
    gfpa_dsp_set_param(a, "channel", 0.0);   // back to a pulse
    gfpa_dsp_set_param(a, "chip", 0.0);
}

/// 3: eight at once beside a Riff, a ninth refused.
static void check_pool_size(GfpaDspHandle a, GfpaDspHandle h[8]) {
    h[0] = a;
    for (int i = 1; i < 8; ++i) h[i] = new_chip();
    GfpaDspHandle riff = gfpa_dsp_create("com.grooveforge.riff", 48000, 8192);
    GfpaDspHandle ninth = new_chip();
    int distinct = 1;
    for (int i = 0; i < 8; ++i) {
        if (!h[i] || (riff && gfpa_riff_render_fn(h[i]) == gfpa_riff_render_fn(riff))) distinct = 0;
        for (int j = i + 1; j < 8; ++j)
            if (!h[j] || gfpa_riff_render_fn(h[i]) == gfpa_riff_render_fn(h[j])) distinct = 0;
    }
    report("eight Chips beside a Riff, each with its own render function", distinct && riff, "");
    report("a ninth Chip is refused", ninth == NULL, "");
    if (riff) gfpa_dsp_destroy(riff);
}

/// 4: removal and reuse.
static void check_reuse(GfpaDspHandle h[8]) {
    RenderFn f7 = fn_of(h[7]);
    gfpa_dsp_set_param(h[7], "volume", 5.0);
    gfpa_riff_note_on(h[7], 64, 100);
    render_rms(f7, 4);
    gfpa_dsp_destroy(h[7]);
    report("a removed Chip renders silence, not freed memory", render_rms(f7, 4) == 0.0, "");

    h[7] = new_chip();
    RenderFn fr = h[7] ? fn_of(h[7]) : NULL;
    const double fresh = fr ? render_rms(fr, 4) : 1.0;
    report("a reused slot starts silent, without the old notes", fr == f7 && fresh == 0.0, "");
    if (!fr) return;
    // Back at the default 80 %, not the 5 % its previous owner set.
    gfpa_riff_note_on(h[7], 69, 100);
    const double played = render_rms(fr, 8);
    char d[96];
    snprintf(d, sizeof d, "rms %.4f", played);
    report("and plays at the default volume", played > 0.02, d);
}

/// 5: bypass and rate.
static void check_bypass_and_rate(GfpaDspHandle a, RenderFn fa) {
    gfpa_riff_note_on(a, 60, 100);
    render_rms(fa, 2);
    gfpa_dsp_set_bypass(a, true);
    report("bypass mutes the chip", render_rms(fa, 4) == 0.0, "");
    gfpa_dsp_set_bypass(a, false);
    gfpa_set_sample_rate(44100.0);
    gfpa_riff_note_on(a, 57, 100);
    report("it follows the stream to 44.1 kHz and keeps playing", render_rms(fa, 20) > 0.005, "");
}

int main(void) {
    printf("Chip pool smoke test\n\n");
    gfpa_set_sample_rate(48000.0);

    GfpaDspHandle a = new_chip();
    RenderFn fa = a ? fn_of(a) : NULL;
    report("a Chip handle and its render function exist", a && fa, "");
    if (!a || !fa) return 1;

    check_notes_and_settings(a, fa);
    GfpaDspHandle h[8] = {0};
    check_pool_size(a, h);
    check_reuse(h);
    check_bypass_and_rate(a, fa);

    for (int i = 0; i < 8; ++i)
        if (h[i]) gfpa_dsp_destroy(h[i]);
    printf("\n%s (%d failure%s)\n", g_failures ? "FAILED" : "ALL PASSED",
           g_failures, g_failures == 1 ? "" : "s");
    return g_failures ? 1 : 0;
}
