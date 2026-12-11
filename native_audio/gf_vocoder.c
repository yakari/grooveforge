// gf_vocoder.c — The Vocoder module's signal engine. See gf_vocoder.h.
//
// The algorithm is the one audio_input.c ran as global state, moved into an
// instance unchanged in what it sounds like: same bands, same envelopes, same
// carrier shapes, same levels. Three things are new:
//
//   - the sample rate is the stream's, not a fixed 48 kHz;
//   - each key's pitch goes through a tuning table, so Xen's microtonal
//     scales reach the Vocoder;
//   - changing Sharpness rebuilds the band filters without clearing their
//     memory, which used to click.

#include "gf_vocoder.h"
#include "gf_harmony.h"

#include <math.h>
#include <stdbool.h>
#include <stdlib.h>
#include <string.h>

#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif

// ── Building blocks ──────────────────────────────────────────────────────────

/// A two-pole band-pass filter (biquad), with its two samples of memory.
typedef struct {
    float a0, a1, a2, b1, b2;
    float z1, z2;
} Biquad;

/// One band: the filter that measures it in the voice, the matching filter
/// that shapes the synth, and the band's current loudness in the voice.
typedef struct {
    Biquad modFilter;
    Biquad carFilter;
    float envelope;
} Band;

/// One held (or releasing) note of the synth.
typedef struct {
    bool  active;         ///< Key still down.
    int   midiKey;
    float frequency;      ///< Hz, tuning table applied.
    float phase, phase2, phase3;  ///< The three unison copies, 0..1.
    float velocity;       ///< 0..127.
    float envelope;       ///< 1 while held, ramps to 0 over the release.
    int   releaseSamples; ///< Samples of release left; 0 once silent.
    float filterState;    ///< Choral mode's gentle low-pass.
} Voice;

/// Samples a released note takes to fade (~5 ms at 48 kHz).
#define RELEASE_SAMPLES 240

/// Autocorrelation pitch tracker settings (Harmony mode): a 1024-sample
/// window, and lags covering 80 Hz to 1 kHz at 48 kHz.
#define ACF_WINDOW  1024
#define ACF_MAX_LAG 600
#define ACF_MIN_LAG 48

/// Lowest sung pitch worth harmonising. Below this the tracker has almost
/// certainly locked onto rumble, and every voice would land in the wrong key.
#define HARMONY_MIN_PITCH_HZ 60.0f

struct gf_vocoder {
    float sampleRate;
    int   maxBlock;

    // Settings.
    int   mode;
    float noiseMix;       ///< Breath, scaled ×10 as the engine always did.
    float envRelease;     ///< Band envelope release coefficient.
    float qFactor;        ///< Band sharpness, 2..30.
    float gateThreshold;
    float inputGain;

    // Expression.
    float pitchBendFactor;
    float vibratoDepth;   ///< 0..1 from the mod wheel.
    float lfoPhase;

    // Tuning: cents away from equal temperament, per MIDI note.
    float tuningCents[128];

    Voice voices[GF_VOCODER_MAX_POLYPHONY];
    Band  bands[GF_VOCODER_NUM_BANDS];

    // Filter-bank modes' memory.
    float dcPrevIn, dcPrevOut;      ///< Rumble filter on the voice.
    float squelchEnv;
    float sibZ1, sibZ2;             ///< High-pass that keeps the consonants.

    // Harmony mode.
    gf_harmony* harmony;
    float* harmonyIn;
    float* harmonyOut;
    float  acfBuffer[ACF_WINDOW];
    int    acfCounter;
    float  pitchHz;                 ///< Smoothed sung pitch.
    float  harmonyDcX1, harmonyDcY1;
    float  harmonyGateEnv, harmonyGateGain;

    // Meters.
    float inPeak, outPeak;
};

// ── Small helpers ────────────────────────────────────────────────────────────

/// Gentle soft clipper (a cheap tanh), used as the filter-bank modes' limiter.
static float soft_clip(float x) {
    if (x <= -1.0f) return -1.0f;
    if (x >= 1.0f) return 1.0f;
    return x - (x * x * x) / 3.0f;
}

/// Band-pass coefficients for centre [f0] and sharpness [q] at [sr]. Only the
/// coefficients change: the filter's memory is kept, so retuning the bands
/// while a voice is sounding does not click.
static void set_bandpass(Biquad* f, float f0, float q, float sr) {
    const float w0 = 2.0f * (float)M_PI * f0 / sr;
    const float alpha = sinf(w0) / (2.0f * q);
    const float b0 = 1.0f + alpha;
    f->a0 = alpha / b0;
    f->a1 = 0.0f;
    f->a2 = -alpha / b0;
    f->b1 = (-2.0f * cosf(w0)) / b0;
    f->b2 = (1.0f - alpha) / b0;
}

static float run_biquad(Biquad* f, float in) {
    in += 1e-15f; // keeps the filter out of denormal numbers, which are slow
    const float out = in * f->a0 + f->z1;
    f->z1 = in * f->a1 - out * f->b1 + f->z2;
    f->z2 = in * f->a2 - out * f->b2;
    return out;
}

/// Spreads the bands from 80 Hz to 12 kHz, evenly on a log scale (the way
/// the ear hears pitch), at the current sharpness. Bands above the Nyquist
/// frequency are clamped just below it.
static void build_bands(gf_vocoder* v) {
    const float minFreq = 80.0f;
    const float maxFreq = 12000.0f;
    const float nyquistGuard = v->sampleRate * 0.45f;
    for (int b = 0; b < GF_VOCODER_NUM_BANDS; ++b) {
        float freq = minFreq * powf(maxFreq / minFreq,
                                    (float)b / (GF_VOCODER_NUM_BANDS - 1));
        if (freq > nyquistGuard) freq = nyquistGuard;
        set_bandpass(&v->bands[b].modFilter, freq, v->qFactor, v->sampleRate);
        set_bandpass(&v->bands[b].carFilter, freq, v->qFactor, v->sampleRate);
    }
}

/// The pitch of [key] in Hz, tuning table applied.
static float key_frequency(const gf_vocoder* v, int key) {
    const float semis = (float)(key - 69) + v->tuningCents[key & 127] / 100.0f;
    return 440.0f * powf(2.0f, semis / 12.0f);
}

static float random_phase(void) {
    return (float)rand() / (float)RAND_MAX;
}

static bool voice_sounding(const Voice* o) {
    return o->active || o->releaseSamples > 0;
}

// ── Lifecycle ────────────────────────────────────────────────────────────────

gf_vocoder* gf_vocoder_create(float sample_rate, int max_block) {
    if (sample_rate <= 0.0f || max_block <= 0) return NULL;
    gf_vocoder* v = (gf_vocoder*)calloc(1, sizeof(gf_vocoder));
    if (!v) return NULL;

    v->sampleRate = sample_rate;
    v->maxBlock   = max_block;
    v->harmony    = gf_harmony_create(max_block);
    v->harmonyIn  = (float*)calloc((size_t)max_block, sizeof(float));
    v->harmonyOut = (float*)calloc((size_t)max_block, sizeof(float));
    if (!v->harmony || !v->harmonyIn || !v->harmonyOut) {
        gf_vocoder_destroy(v);
        return NULL;
    }

    // The defaults the module has always started with.
    v->pitchBendFactor = 1.0f;
    v->pitchHz = 150.0f;
    v->gateThreshold = 0.01f;
    v->inputGain = 1.0f;
    gf_vocoder_set_knobs(v, 0.05f, 0.4f, 0.5f);
    return v;
}

void gf_vocoder_destroy(gf_vocoder* v) {
    if (!v) return;
    if (v->harmony) gf_harmony_destroy(v->harmony);
    free(v->harmonyIn);
    free(v->harmonyOut);
    free(v);
}

void gf_vocoder_set_sample_rate(gf_vocoder* v, float sample_rate) {
    if (!v || sample_rate <= 0.0f || sample_rate == v->sampleRate) return;
    v->sampleRate = sample_rate;
    build_bands(v);
    // Held notes keep their pitch; the oscillators advance by Hz / rate, so
    // nothing else needs to change.
}

// ── Settings ─────────────────────────────────────────────────────────────────

void gf_vocoder_set_mode(gf_vocoder* v, int mode) {
    if (!v) return;
    if (mode < 0) mode = 0;
    if (mode > GF_VOCODER_MODE_HARMONY) mode = GF_VOCODER_MODE_HARMONY;
    if (mode == GF_VOCODER_MODE_HARMONY && v->mode != mode) {
        // Coming into Harmony: start the pitch-shifters from clean rather
        // than replaying whatever they held last time.
        gf_harmony_reset(v->harmony);
    }
    v->mode = mode;
}

void gf_vocoder_set_knobs(gf_vocoder* v, float noise_mix, float env_release,
                          float bandwidth) {
    if (!v) return;
    // Breath, scaled up to where the hiss is audible.
    v->noiseMix = noise_mix * 10.0f;
    // Response: 0 is a very slow release (0.0001), 1 a very fast one (0.05).
    v->envRelease = 0.0001f + env_release * 0.0499f;
    // Sharpness: Q from 2 (blurry, overlapping bands) to 30 (narrow, robotic).
    const float q = 2.0f + bandwidth * 28.0f;
    if (q != v->qFactor) {
        v->qFactor = q;
        build_bands(v);
    }
}

void gf_vocoder_set_gate(gf_vocoder* v, float threshold) {
    if (!v) return;
    if (threshold < 0.0f) threshold = 0.0f;
    if (threshold > 0.5f) threshold = 0.5f;
    v->gateThreshold = threshold;
}

void gf_vocoder_set_input_gain(gf_vocoder* v, float gain) {
    if (!v) return;
    if (gain < 0.0f) gain = 0.0f;
    v->inputGain = gain;
}

// ── Notes and expression ─────────────────────────────────────────────────────

void gf_vocoder_note_on(gf_vocoder* v, int key, int velocity) {
    if (!v || key < 0 || key > 127) return;
    // First a silent voice; when all sixteen are busy the note is dropped,
    // as the module always did.
    for (int i = 0; i < GF_VOCODER_MAX_POLYPHONY; ++i) {
        Voice* o = &v->voices[i];
        if (voice_sounding(o)) continue;
        o->active = true;
        o->midiKey = key;
        o->frequency = key_frequency(v, key);
        o->velocity = (float)velocity;
        // Random starting phases, so a chord's notes do not all start on the
        // same edge and click together.
        o->phase  = random_phase();
        o->phase2 = random_phase();
        o->phase3 = random_phase();
        o->envelope = 1.0f;
        o->releaseSamples = 0;
        o->filterState = 0.0f;
        return;
    }
}

void gf_vocoder_note_off(gf_vocoder* v, int key) {
    if (!v) return;
    for (int i = 0; i < GF_VOCODER_MAX_POLYPHONY; ++i) {
        Voice* o = &v->voices[i];
        if (o->active && o->midiKey == key) {
            o->active = false;
            o->releaseSamples = RELEASE_SAMPLES;
        }
    }
}

void gf_vocoder_all_notes_off(gf_vocoder* v) {
    if (!v) return;
    for (int i = 0; i < GF_VOCODER_MAX_POLYPHONY; ++i) {
        Voice* o = &v->voices[i];
        if (!o->active) continue;
        o->active = false;
        o->releaseSamples = RELEASE_SAMPLES;
    }
}

void gf_vocoder_pitch_bend(gf_vocoder* v, int raw) {
    if (!v) return;
    const float semitones = (((float)raw - 8192.0f) / 8192.0f) * 2.0f;
    v->pitchBendFactor = powf(2.0f, semitones / 12.0f);
}

void gf_vocoder_control_change(gf_vocoder* v, int cc, int value) {
    if (!v) return;
    // CC 1, the mod wheel: vibrato depth, up to about a semitone at 5.5 Hz.
    if (cc == 1) v->vibratoDepth = (float)value / 127.0f;
}

void gf_vocoder_set_tuning(gf_vocoder* v, const double* cents) {
    if (!v) return;
    for (int k = 0; k < 128; ++k) {
        v->tuningCents[k] = cents ? (float)cents[k] : 0.0f;
    }
    // Held notes move with the scale, as a retuned keyboard's do.
    for (int i = 0; i < GF_VOCODER_MAX_POLYPHONY; ++i) {
        Voice* o = &v->voices[i];
        if (voice_sounding(o)) o->frequency = key_frequency(v, o->midiKey);
    }
}

// ── The carrier ──────────────────────────────────────────────────────────────

/// Advances the three unison copies of [o] by one sample at [freq] Hz, each
/// detuned by the given ratio.
static void advance_phases(Voice* o, float freq, float sr,
                           float detuneDown, float detuneUp) {
    o->phase  += freq / sr;
    o->phase2 += freq * detuneDown / sr;
    o->phase3 += freq * detuneUp / sr;
    if (o->phase  >= 1.0f) o->phase  -= 1.0f;
    if (o->phase2 >= 1.0f) o->phase2 -= 1.0f;
    if (o->phase3 >= 1.0f) o->phase3 -= 1.0f;
}

/// One sample of one note of the synth, in the current mode.
static float render_voice(gf_vocoder* v, Voice* o, float pitchFactor) {
    const float freq = o->frequency * pitchFactor;
    switch (v->mode) {
        case 0: {
            // Saw: three copies, 5 cents apart, for body and intelligibility.
            const float s1 = o->phase  * 2.0f - 1.0f;
            const float s2 = o->phase2 * 2.0f - 1.0f;
            const float s3 = o->phase3 * 2.0f - 1.0f;
            advance_phases(o, freq, v->sampleRate, 0.9971f, 1.0029f);
            return (s1 + s2 * 0.7f + s3 * 0.7f) * (1.0f / 2.4f);
        }
        case 1: {
            // Square: three copies, 8 cents apart.
            const float s1 = (o->phase  < 0.5f) ? 1.0f : -1.0f;
            const float s2 = (o->phase2 < 0.5f) ? 1.0f : -1.0f;
            const float s3 = (o->phase3 < 0.5f) ? 1.0f : -1.0f;
            advance_phases(o, freq, v->sampleRate, 0.9954f, 1.0046f);
            return (s1 + s2 * 0.6f + s3 * 0.6f) * (1.0f / 2.2f);
        }
        default: {
            // Choral: three short pulses, like vocal folds snapping shut,
            // 10 cents apart, softened by a low-pass for warmth.
            const float r1 = (o->phase  < 0.08f) ? 2.0f : -0.2f;
            const float r2 = (o->phase2 < 0.08f) ? 2.0f : -0.2f;
            const float r3 = (o->phase3 < 0.08f) ? 2.0f : -0.2f;
            const float mix = (r1 + r2 + r3) * 0.33f;
            o->filterState += 0.3f * (mix - o->filterState);
            advance_phases(o, freq, v->sampleRate, 0.994f, 1.006f);
            return o->filterState;
        }
    }
}

/// Moves a released note's fade on by one sample.
static void step_release(Voice* o) {
    if (o->active || o->releaseSamples <= 0) return;
    o->envelope -= 1.0f / (float)RELEASE_SAMPLES;
    o->releaseSamples--;
    if (o->envelope <= 0.0f) { o->envelope = 0.0f; o->releaseSamples = 0; }
}

/// Moves a released note's fade on by a whole block (Harmony mode).
static void step_release_block(Voice* o, int frames) {
    if (o->active || o->releaseSamples <= 0) return;
    const int steps = (frames < o->releaseSamples) ? frames : o->releaseSamples;
    o->envelope -= (float)steps / (float)RELEASE_SAMPLES;
    o->releaseSamples -= steps;
    if (o->envelope <= 0.0f) { o->envelope = 0.0f; o->releaseSamples = 0; }
}

static int count_sounding(const gf_vocoder* v) {
    int n = 0;
    for (int i = 0; i < GF_VOCODER_MAX_POLYPHONY; ++i) {
        if (voice_sounding(&v->voices[i])) n++;
    }
    return n;
}

// ── Filter-bank modes (Saw, Square, Choral) ──────────────────────────────────

/// Removes rumble and DC from the voice (a gentle high-pass).
static float rumble_filter(gf_vocoder* v, float in) {
    const float out = in - v->dcPrevIn + 0.95f * v->dcPrevOut;
    v->dcPrevIn = in;
    v->dcPrevOut = out;
    return out;
}

/// The voice's hiss (a high-pass), kept so consonants come through.
static float sibilance(gf_vocoder* v, float in) {
    const float b0 = 0.65f, b1 = -1.3f, b2 = 0.65f, a1 = -0.8f, a2 = 0.2f;
    const float out = in * b0 + v->sibZ1;
    v->sibZ1 = in * b1 - out * a1 + v->sibZ2;
    v->sibZ2 = in * b2 - out * a2;
    return out;
}

/// Follows the loudness of each band of the voice sample [voice].
static void follow_bands(gf_vocoder* v, float voice) {
    for (int b = 0; b < GF_VOCODER_NUM_BANDS; ++b) {
        Band* band = &v->bands[b];
        const float level = fabsf(run_biquad(&band->modFilter, voice));
        // Fast attack, release set by Response.
        const float k = (level > band->envelope) ? 0.01f : v->envRelease;
        band->envelope = band->envelope * (1.0f - k) + level * k;
        if (band->envelope < 1e-6f) band->envelope = 0.0f;
    }
}

/// Silences quiet input when no note is held, so the room does not leak
/// through on its own.
static float squelch(gf_vocoder* v, float voice, bool notesHeld) {
    if (notesHeld) {
        v->squelchEnv = fabsf(voice);
        return voice;
    }
    const float level = fabsf(voice);
    const float k = (level > v->squelchEnv) ? 0.05f : 0.002f;
    v->squelchEnv = v->squelchEnv * (1.0f - k) + level * k;
    if (v->squelchEnv < 0.003f) { v->squelchEnv = 0.0f; return 0.0f; }
    return voice;
}

static void process_filter_bank(gf_vocoder* v, const float* mod, float* out, int n) {
    const bool notesHeld = count_sounding(v) > 0;
    // Each mode's carrier comes out at a different level; these bring them
    // to the same loudness, as do the hiss levels below.
    static const float modeScale[3] = {18.0f, 15.0f, 20.0f};
    static const float sibScale[3]  = {4.5f, 4.5f, 2.5f};

    for (int i = 0; i < n; ++i) {
        // Vibrato: a 5.5 Hz wobble, deep as the mod wheel says.
        v->lfoPhase += 5.5f / v->sampleRate;
        if (v->lfoPhase >= 1.0f) v->lfoPhase -= 1.0f;
        const float lfo = sinf(v->lfoPhase * 6.2831853f);
        const float pitchFactor =
            v->pitchBendFactor * (1.0f + lfo * v->vibratoDepth * 0.05946f);

        float voice = mod[i] * v->inputGain;
        const float level = fabsf(voice);
        if (level > v->inPeak) v->inPeak = level;

        // The synth: every sounding note summed.
        float synth = 0.0f;
        if (notesHeld) {
            for (int k = 0; k < GF_VOCODER_MAX_POLYPHONY; ++k) {
                Voice* o = &v->voices[k];
                if (!voice_sounding(o)) continue;
                step_release(o);
                synth += render_voice(v, o, pitchFactor) *
                         (o->velocity / 127.0f) * o->envelope * 0.8f;
            }
        }

        // The voice: rumble off, gated, squelched when nothing plays.
        voice = rumble_filter(v, voice);
        if (fabsf(voice) < v->gateThreshold) voice = 0.0f;
        voice = squelch(v, voice, notesHeld);

        follow_bands(v, voice);
        const float hiss = sibilance(v, voice);

        float sample = 0.0f;
        if (notesHeld) {
            // Each band of the synth, as loud as that band of the voice.
            for (int b = 0; b < GF_VOCODER_NUM_BANDS; ++b) {
                sample += run_biquad(&v->bands[b].carFilter, synth) *
                          v->bands[b].envelope;
            }
            sample *= modeScale[v->mode];
            sample += hiss * v->noiseMix * sibScale[v->mode];
        }

        sample = soft_clip(sample) * 0.95f;
        if (fabsf(sample) > v->outPeak) v->outPeak = fabsf(sample);
        out[i] = sample;
    }
}

// ── Harmony mode ─────────────────────────────────────────────────────────────

/// Tracks the sung pitch with an autocorrelation over [n] voice samples:
/// the lag at which the signal best matches a shifted copy of itself is one
/// period of the note.
static void track_pitch(gf_vocoder* v, const float* mod, int n) {
    for (int i = 0; i < n; ++i) {
        v->acfBuffer[v->acfCounter++] = mod[i];
        if (v->acfCounter < ACF_WINDOW) continue;
        v->acfCounter = 0;

        // The lag range is fixed in samples for 48 kHz; scale it to the rate.
        const float rateScale = v->sampleRate / 48000.0f;
        int minLag = (int)(ACF_MIN_LAG * rateScale);
        int maxLag = (int)(ACF_MAX_LAG * rateScale);
        if (maxLag > ACF_WINDOW - 1) maxLag = ACF_WINDOW - 1;
        if (minLag < 1) minLag = 1;

        float best = -1.0f;
        int bestLag = -1;
        for (int lag = minLag; lag < maxLag; ++lag) {
            float corr = 0.0f;
            for (int j = 0; j < ACF_WINDOW - lag; ++j) {
                corr += v->acfBuffer[j] * v->acfBuffer[j + lag];
            }
            if (corr > best) { best = corr; bestLag = lag; }
        }
        if (bestLag > 0) {
            const float hz = v->sampleRate / (float)bestLag;
            v->pitchHz = v->pitchHz * 0.9f + hz * 0.1f;
        }
    }
}

/// Cleans the voice for pitch-shifting into [v->harmonyIn]: input gain, a
/// very low DC blocker (the voice itself is what is heard, so it keeps its
/// body), and a gate that ramps its gain rather than zeroing samples, which
/// on a signal being shifted would punch a flat spot in every wave.
static void prepare_harmony_input(gf_vocoder* v, const float* mod, int n) {
    const float envRelease = 1.0f - expf(-1.0f / (0.050f * v->sampleRate));
    const float gainSmooth = 1.0f - expf(-1.0f / (0.005f * v->sampleRate));
    for (int i = 0; i < n; ++i) {
        float s = mod[i] * v->inputGain;
        if (fabsf(s) > v->inPeak) v->inPeak = fabsf(s);

        const float dc = s - v->harmonyDcX1 + 0.999f * v->harmonyDcY1;
        v->harmonyDcX1 = s;
        v->harmonyDcY1 = dc;

        const float a = fabsf(dc);
        if (a > v->harmonyGateEnv) v->harmonyGateEnv = a;
        else v->harmonyGateEnv += (a - v->harmonyGateEnv) * envRelease;
        const float target = (v->harmonyGateEnv > v->gateThreshold) ? 1.0f : 0.0f;
        v->harmonyGateGain += (target - v->harmonyGateGain) * gainSmooth;

        v->harmonyIn[i] = dc * v->harmonyGateGain;
    }
}

/// Points one pitch-shifted copy of the voice at each held key, measured
/// from the sung pitch: hold a fifth above and it stays a fifth above as the
/// voice moves. Keys past the engine's four voices are dropped.
static void assign_harmony_voices(gf_vocoder* v) {
    int assigned = 0;
    for (int i = 0; i < GF_VOCODER_MAX_POLYPHONY &&
                    assigned < GF_HARMONY_MAX_VOICES; ++i) {
        const Voice* o = &v->voices[i];
        if (!voice_sounding(o)) continue;
        const float target = o->frequency * v->pitchBendFactor;
        if (target <= 0.0f) continue;
        const float semis = 12.0f * log2f(target / v->pitchHz);
        const float level = (o->velocity / 127.0f) * o->envelope;
        gf_harmony_set_voice(v->harmony, assigned, semis, level);
        assigned++;
    }
    for (int k = assigned; k < GF_HARMONY_MAX_VOICES; ++k) {
        gf_harmony_set_voice(v->harmony, k, 0.0f, 0.0f);
    }
}

static void process_harmony(gf_vocoder* v, const float* mod, float* out, int n) {
    if (count_sounding(v) > 0) track_pitch(v, mod, n);
    prepare_harmony_input(v, mod, n);

    // Nothing to shift from: a harmony built on a wrong reference pitch is
    // worse than none.
    if (v->pitchHz < HARMONY_MIN_PITCH_HZ) {
        memset(out, 0, (size_t)n * sizeof(float));
    } else {
        assign_harmony_voices(v);
        gf_harmony_process(v->harmony, v->harmonyIn, v->harmonyOut, n);
        // A clamp, not the soft clipper: gf_harmony already keeps its sum at
        // unity, and the clipper would colour every peak.
        for (int i = 0; i < n; ++i) {
            float s = v->harmonyOut[i];
            if (s > 1.0f) s = 1.0f;
            if (s < -1.0f) s = -1.0f;
            if (fabsf(s) > v->outPeak) v->outPeak = fabsf(s);
            out[i] = s;
        }
    }
    for (int k = 0; k < GF_VOCODER_MAX_POLYPHONY; ++k) {
        step_release_block(&v->voices[k], n);
    }
}

// ── Entry point ──────────────────────────────────────────────────────────────

void gf_vocoder_process(gf_vocoder* v, const float* mod, float* out, int n) {
    if (!v || !mod || !out || n <= 0) return;
    // Larger blocks are run in pieces the engine was sized for.
    while (n > 0) {
        const int chunk = (n < v->maxBlock) ? n : v->maxBlock;
        if (v->mode == GF_VOCODER_MODE_HARMONY) {
            process_harmony(v, mod, out, chunk);
        } else {
            process_filter_bank(v, mod, out, chunk);
        }
        mod += chunk;
        out += chunk;
        n -= chunk;
    }
}

void gf_vocoder_take_peaks(gf_vocoder* v, float* in_peak, float* out_peak) {
    if (!v) return;
    if (in_peak) *in_peak = v->inPeak;
    if (out_peak) *out_peak = v->outPeak;
    v->inPeak = 0.0f;
    v->outPeak = 0.0f;
}
