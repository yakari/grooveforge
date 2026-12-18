// gfpa_dsp.cpp — Native C++ DSP implementations for GFPA effect plugins.
//
// Built-in descriptor effects implemented here:
//   Reverb     — Freeverb (8 comb + 4 allpass per channel)
//   Delay      — Stereo ping-pong with optional BPM sync
//   Wah        — Chamberlin SVF bandpass + LFO
//   EQ         — 4-band (low shelf, 2× peaking, high shelf) biquad chain
//   Compressor — Feed-forward RMS compressor with attack/release
//   Chorus     — Stereo chorus/flanger with LFO and cross-feedback
//   Harmonizer — Up to 4 phase-vocoder-pitched harmony voices + dry mix
//   Autotune   — Pitch correction to a key and scale (delay-line shifter)
//   Amp        — Guitar amp: drive pedal, preamp, tone stack, cabinet (gf_amp)
//
// Audio-thread guarantees:
//   - All buffers are pre-allocated in each effect's constructor.
//   - Parameters are stored in std::atomic<float> and accessed via .load()
//     inside process(), so Dart-side writes never block the audio thread.
//   - No heap allocation, no logging, no locks inside any process() method.

#include "../include/gfpa_dsp.h"
#include "gf_amp.h"
#include "gf_autotune.h"
#include "gf_harmony.h"
#include "gf_vocoder.h"
#include "gf_pitch.h"
#include "gf_phase_vocoder.h"
#include "gfpa_riff_pool.h"
#include "gfpa_chip_pool.h"
#include "../include/gfpa_graph.h"

#include <algorithm>
#include <atomic>
#include <cmath>
#include <cstring>
#include <string>
#include <unordered_map>
#include <vector>

// ── Global BPM ───────────────────────────────────────────────────────────────

/// Global BPM shared across all GFPA effect instances.
/// Written from Dart via gfpa_set_bpm(); read atomically on the audio thread.
static std::atomic<float> g_gfpa_bpm{120.0f};

extern "C" void gfpa_set_bpm(double bpm) {
    g_gfpa_bpm.store(static_cast<float>(bpm));
}

// ── Stream sample rate ───────────────────────────────────────────────────────

/// The rate the audio stream actually runs at, published by whichever backend
/// opened it (JACK, miniaudio, AAudio). 0 until a stream has opened.
///
/// Effects cannot take the rate from their creator: the Dart side creates
/// them before it knows the rate, and on Android the stream can reopen at a
/// different one when the output device changes. An effect working at the
/// wrong rate is not subtly off — every time in ms and every frequency in Hz
/// is scaled by the ratio, and the pitch trackers name notes a semitone and a
/// half too high on a 44.1 kHz device. So each instance compares its rate
/// with this one before every block and follows it.
static std::atomic<float> g_gfpa_sample_rate{0.0f};

extern "C" void gfpa_set_sample_rate(double sampleRate) {
    g_gfpa_sample_rate.store(static_cast<float>(sampleRate),
                             std::memory_order_relaxed);
}

/// The live stream rate for gfpa_riff.cpp, which follows it the same way.
float gfpa_stream_sample_rate() {
    return g_gfpa_sample_rate.load(std::memory_order_relaxed);
}

// ── Constants ────────────────────────────────────────────────────────────────

static constexpr float kPi    = 3.14159265358979f;
static constexpr float kTwoPi = 2.0f * kPi;

/// Beat-division lookup table (same values as the Dart side).
/// Index:  0=2bars, 1=1bar, 2=1/2, 3=1/4, 4=1/8, 5=1/16.
/// Value: number of quarter-note beats per one LFO/delay cycle.
static constexpr float kBeatDivs[6] = {8.0f, 4.0f, 2.0f, 1.0f, 0.5f, 0.25f};

/// Clamp an integer beat-division index to the valid range [0,5].
static inline int clampBeatDiv(float v) {
    int i = static_cast<int>(v + 0.5f);
    return i < 0 ? 0 : (i > 5 ? 5 : i);
}

// ── Wet/Dry blend helper ─────────────────────────────────────────────────────

/// Mix dry and wet signals: out = dry*(1-mix) + wet*mix.
/// [mix] is in [0,1] where 0 = all dry, 1 = all wet.
static void blendWetDry(
    const float* dryL, const float* dryR,
    const float* wetL, const float* wetR,
    float* outL, float* outR,
    float mix, int32_t n)
{
    const float w = mix, d = 1.0f - mix;
    for (int32_t i = 0; i < n; ++i) {
        outL[i] = dryL[i] * d + wetL[i] * w;
        outR[i] = dryR[i] * d + wetR[i] * w;
    }
}

// ── Freeverb ─────────────────────────────────────────────────────────────────
//
// Classic Schroeder–Freeverb topology:
//   8 parallel comb filters → 4 series all-pass filters (per channel).
// L and R channels use slightly different delay line lengths (+23 samples)
// to decorrelate the reverb tail for a stereo spread effect.

/// One comb filter in the Freeverb network.
/// Implements a feedback comb with a one-pole low-pass in the feedback loop
/// (the "damping" characteristic that makes reverb sound more natural).
struct CombFilter {
    std::vector<float> buf; ///< Circular delay-line buffer.
    int   pos{0};           ///< Current write position.
    float feedback{0.5f};   ///< Feedback gain (controls reverb tail length).
    float damp1{0.5f};      ///< Low-pass coefficient (damp1 = damping * 0.4).
    float damp2{0.5f};      ///< Complementary: 1 - damp1.
    float state{0.0f};      ///< One-pole filter memory.

    explicit CombFilter(int len) : buf(len, 0.0f) {}

    /// Process one sample through this comb filter.
    float process(float in) {
        float out    = buf[pos];
        // One-pole low-pass on the feedback signal — attenuates high frequencies
        // on each recirculation, simulating acoustic absorption.
        state        = out * damp2 + state * damp1;
        buf[pos]     = in + state * feedback;
        if (++pos >= static_cast<int>(buf.size())) pos = 0;
        return out;
    }
};

/// All-pass filter used in the Freeverb diffusion stage.
/// Spreads transient energy across time to smooth the reverb onset.
struct AllpassFilter {
    std::vector<float> buf; ///< Circular delay-line buffer.
    int pos{0};             ///< Current write position.

    explicit AllpassFilter(int len) : buf(len, 0.0f) {}

    /// Process one sample through this all-pass section.
    float process(float in) {
        float out = buf[pos] - in;
        buf[pos]  = in + buf[pos] * 0.5f; // fixed 0.5 coefficient (Freeverb default)
        if (++pos >= static_cast<int>(buf.size())) pos = 0;
        return out;
    }
};

/// Complete Freeverb stereo reverberator.
struct FreeverbEffect {
    /// 8 comb filters per channel — primary reverb tail.
    CombFilter  combL[8];
    CombFilter  combR[8];
    /// 4 all-pass sections per channel — diffusion / smoothing.
    AllpassFilter apL[4];
    AllpassFilter apR[4];

    /// Pre-allocated wet signal buffers (no heap alloc in process()).
    std::vector<float> tmpL, tmpR;

    /// Reverb parameters (atomic for thread-safe Dart→audio updates).
    std::atomic<float> roomSize{0.5f};  ///< 0=small, 1=large.
    std::atomic<float> damping{0.5f};   ///< 0=bright tail, 1=dull tail.
    std::atomic<float> width{1.0f};     ///< 0=mono, 1=full stereo.
    std::atomic<float> mix{0.33f};      ///< Wet ratio 0–1 (stored as fraction).

    explicit FreeverbEffect(int32_t blockSize)
        : combL{CombFilter(1116),CombFilter(1188),CombFilter(1277),CombFilter(1356),
                CombFilter(1422),CombFilter(1491),CombFilter(1557),CombFilter(1617)}
        , combR{CombFilter(1139),CombFilter(1211),CombFilter(1300),CombFilter(1379),
                CombFilter(1445),CombFilter(1514),CombFilter(1580),CombFilter(1640)}
        , apL{AllpassFilter(556),AllpassFilter(441),AllpassFilter(341),AllpassFilter(225)}
        , apR{AllpassFilter(579),AllpassFilter(464),AllpassFilter(364),AllpassFilter(248)}
        , tmpL(blockSize, 0.0f), tmpR(blockSize, 0.0f)
    {
        _updateCombParams(0.5f, 0.5f);
    }

    /// Apply a parameter change. [id] is the string key from the .gfpd file.
    /// [v] is the physical (denormalized) value.
    void setParam(const char* id, float v) {
        if      (strcmp(id, "room_size") == 0) { roomSize.store(v); _updateCombParams(v, damping.load()); }
        else if (strcmp(id, "damping")   == 0) { damping.store(v);  _updateCombParams(roomSize.load(), v); }
        else if (strcmp(id, "width")     == 0)   width.store(v);
        else if (strcmp(id, "mix")       == 0)   mix.store(v / 100.0f);
    }

    /// Recalculate comb filter feedback and damping coefficients.
    /// Called whenever room_size or damping changes.
    void _updateCombParams(float r, float d) {
        // Map room_size [0,1] → feedback gain [0.84, 1.12].
        // Higher feedback = longer reverb tail.
        float fb = r * 0.28f + 0.84f;
        float d1 = d * 0.4f;          // damping coefficient
        float d2 = 1.0f - d1;         // complementary (pass-through portion)
        for (int i = 0; i < 8; ++i) {
            combL[i].feedback = combR[i].feedback = fb;
            combL[i].damp1    = combR[i].damp1    = d1;
            combL[i].damp2    = combR[i].damp2    = d2;
        }
    }

    /// Process one block of stereo audio. Allocation-free.
    void process(const float* inL, const float* inR,
                 float* outL, float* outR, int32_t n)
    {
        const float w  = width.load();
        // Width controls the side-to-side spread of the reverb:
        //   w1 = weight of same-channel reverb output
        //   w2 = weight of cross-channel reverb output (stereo spread)
        const float w1 = w / 2.0f + 0.5f;
        const float w2 = (1.0f - w) / 2.0f;

        for (int32_t i = 0; i < n; ++i) {
            // Sum both input channels to a mono feed for the reverb network.
            // Scale by 0.015 to keep levels in line with the input amplitude.
            float mono = (inL[i] + inR[i]) * 0.015f;

            // Run all 8 parallel comb filters and accumulate their outputs.
            float accL = 0.0f, accR = 0.0f;
            for (int j = 0; j < 8; ++j) {
                accL += combL[j].process(mono);
                accR += combR[j].process(mono);
            }
            // Diffuse with 4 all-pass filters in series.
            for (int j = 0; j < 4; ++j) {
                accL = apL[j].process(accL);
                accR = apR[j].process(accR);
            }
            // Apply stereo width matrix.
            tmpL[i] = accL * w1 + accR * w2;
            tmpR[i] = accR * w1 + accL * w2;
        }
        blendWetDry(inL, inR, tmpL.data(), tmpR.data(), outL, outR, mix.load(), n);
    }
};

// ── Biquad filter (Audio EQ Cookbook) ────────────────────────────────────────
//
// Transposed Direct Form II state (lower round-off error than DF1).
// Separate state variables per channel (sXL for left, sXR for right).
// Reference: R.Bristow-Johnson, "Cookbook formulae for audio EQ biquad filters".

/// General biquad filter with pre-computed coefficients.
/// Supports low-shelf, high-shelf, and peaking shapes.
struct BiquadFilter {
    /// Filter state (TDF2) — left channel.
    float s1L{0}, s2L{0};
    /// Filter state (TDF2) — right channel.
    float s1R{0}, s2R{0};
    /// Coefficients (normalised: a0=1).
    float b0{1}, b1{0}, b2{0}, a1{0}, a2{0};

    /// Compute low-shelf coefficients.
    /// [freq] = shelf corner Hz, [gainDb] = boost/cut in dB, [sr] = sample rate.
    void computeLowShelf(float freq, float gainDb, float sr) {
        float A    = powf(10.0f, gainDb / 40.0f);
        float w0   = kTwoPi * freq / sr;
        float cosw = cosf(w0);
        float sinw = sinf(w0);
        // Shelf slope S=1: alpha = sin(w0)/2 * sqrt(2).
        float alpha = sinw / 2.0f * sqrtf(2.0f);
        float sqA  = sqrtf(A);
        float a0   = (A+1) + (A-1)*cosw + 2*sqA*alpha;
        b0 = A * ((A+1) - (A-1)*cosw + 2*sqA*alpha) / a0;
        b1 = 2 * A * ((A-1) - (A+1)*cosw) / a0;
        b2 = A * ((A+1) - (A-1)*cosw - 2*sqA*alpha) / a0;
        a1 = -2 * ((A-1) + (A+1)*cosw) / a0;
        a2 = ((A+1) + (A-1)*cosw - 2*sqA*alpha) / a0;
    }

    /// Compute high-shelf coefficients.
    void computeHighShelf(float freq, float gainDb, float sr) {
        float A    = powf(10.0f, gainDb / 40.0f);
        float w0   = kTwoPi * freq / sr;
        float cosw = cosf(w0);
        float sinw = sinf(w0);
        float alpha = sinw / 2.0f * sqrtf(2.0f);
        float sqA  = sqrtf(A);
        float a0   = (A+1) - (A-1)*cosw + 2*sqA*alpha;
        b0 = A * ((A+1) + (A-1)*cosw + 2*sqA*alpha) / a0;
        b1 = -2 * A * ((A-1) + (A+1)*cosw) / a0;
        b2 = A * ((A+1) + (A-1)*cosw - 2*sqA*alpha) / a0;
        a1 = 2 * ((A-1) - (A+1)*cosw) / a0;
        a2 = ((A+1) - (A-1)*cosw - 2*sqA*alpha) / a0;
    }

    /// Compute peaking EQ band coefficients.
    /// [q] controls the bandwidth: higher Q = narrower band.
    void computePeaking(float freq, float q, float gainDb, float sr) {
        float A     = powf(10.0f, gainDb / 40.0f);
        float w0    = kTwoPi * freq / sr;
        float alpha = sinf(w0) / (2.0f * q);
        float cosw  = cosf(w0);
        float a0    = 1.0f + alpha / A;
        b0 = (1.0f + alpha * A) / a0;
        b1 = -2.0f * cosw / a0;
        b2 = (1.0f - alpha * A) / a0;
        a1 = b1;
        a2 = (1.0f - alpha / A) / a0;
    }

    /// Process one sample through the TDF2 structure.
    /// [s1], [s2] are the channel's state variables (passed by reference).
    inline float tick(float x, float& s1, float& s2) {
        float y = b0 * x + s1;
        s1      = b1 * x - a1 * y + s2;
        s2      = b2 * x - a2 * y;
        return y;
    }

    /// Process one block of stereo audio in-place.
    void processBlock(const float* inL, const float* inR,
                      float* outL, float* outR, int32_t n) {
        for (int32_t i = 0; i < n; ++i) {
            outL[i] = tick(inL[i], s1L, s2L);
            outR[i] = tick(inR[i], s1R, s2R);
        }
    }
};

// ── 4-Band Parametric EQ ─────────────────────────────────────────────────────

/// Four-band parametric EQ: low-shelf → low-mid peaking → hi-mid peaking → hi-shelf.
/// All bands are chained in series on the output buffers.
struct EqEffect {
    BiquadFilter eq1; ///< Band 1: low-shelf.
    BiquadFilter eq2; ///< Band 2: low-mid peaking.
    BiquadFilter eq3; ///< Band 3: high-mid peaking.
    BiquadFilter eq4; ///< Band 4: high-shelf.

    // Physical parameters (atomic for thread safety).
    std::atomic<float> lowFreq{100.0f},  lowGain{0.0f};
    std::atomic<float> lmidFreq{500.0f}, lmidQ{1.0f},   lmidGain{0.0f};
    std::atomic<float> hmidFreq{2500.f}, hmidQ{1.0f},   hmidGain{0.0f};
    std::atomic<float> highFreq{8000.f}, highGain{0.0f};

    /// Stored for coefficient re-computation. Atomic because the Dart
    /// thread rebuilds bands from setParam while the audio thread may be
    /// following a rate change.
    std::atomic<float> sampleRate;

    explicit EqEffect(float sr) : sampleRate(sr) {
        _rebuildEq1(); _rebuildEq2(); _rebuildEq3(); _rebuildEq4();
    }

    /// Follows a stream rate change: every band's coefficients depend on it.
    void setSampleRate(float sr) {
        sampleRate.store(sr);
        _rebuildEq1(); _rebuildEq2(); _rebuildEq3(); _rebuildEq4();
    }

    /// Update a parameter. [id] is the .gfpd string key; [v] is physical value.
    void setParam(const char* id, float v) {
        if      (strcmp(id,"low_freq")  ==0) { lowFreq.store(v);  _rebuildEq1(); }
        else if (strcmp(id,"low_gain")  ==0) { lowGain.store(v);  _rebuildEq1(); }
        else if (strcmp(id,"lmid_freq") ==0) { lmidFreq.store(v); _rebuildEq2(); }
        else if (strcmp(id,"lmid_q")    ==0) { lmidQ.store(v);    _rebuildEq2(); }
        else if (strcmp(id,"lmid_gain") ==0) { lmidGain.store(v); _rebuildEq2(); }
        else if (strcmp(id,"hmid_freq") ==0) { hmidFreq.store(v); _rebuildEq3(); }
        else if (strcmp(id,"hmid_q")    ==0) { hmidQ.store(v);    _rebuildEq3(); }
        else if (strcmp(id,"hmid_gain") ==0) { hmidGain.store(v); _rebuildEq3(); }
        else if (strcmp(id,"high_freq") ==0) { highFreq.store(v); _rebuildEq4(); }
        else if (strcmp(id,"high_gain") ==0) { highGain.store(v); _rebuildEq4(); }
    }

    /// Process one block: chain all four bands in series.
    void process(const float* inL, const float* inR,
                 float* outL, float* outR, int32_t n)
    {
        eq1.processBlock(inL,   inR,   outL, outR, n);
        eq2.processBlock(outL,  outR,  outL, outR, n);
        eq3.processBlock(outL,  outR,  outL, outR, n);
        eq4.processBlock(outL,  outR,  outL, outR, n);
    }

private:
    void _rebuildEq1() { eq1.computeLowShelf (lowFreq.load(),  lowGain.load(),  sampleRate.load()); }
    void _rebuildEq2() { eq2.computePeaking  (lmidFreq.load(), lmidQ.load(),   lmidGain.load(), sampleRate.load()); }
    void _rebuildEq3() { eq3.computePeaking  (hmidFreq.load(), hmidQ.load(),   hmidGain.load(), sampleRate.load()); }
    void _rebuildEq4() { eq4.computeHighShelf(highFreq.load(), highGain.load(), sampleRate.load()); }
};

// ── Ping-Pong Delay ──────────────────────────────────────────────────────────
//
// Stereo ping-pong: the left feedback feeds the right delay line and vice versa.
// This causes the repeated echoes to alternate between the left and right channels,
// creating a bouncing spatial effect.

/// Stereo ping-pong delay with optional BPM synchronisation.
struct DelayEffect {
    // NOTE: maxDelaySamples and sampleRate MUST be declared before bufL/bufR
    // — C++ initializes members in declaration order.
    int32_t maxDelaySamples;         ///< Pre-allocated buffer length.
    float   sampleRate;
    std::vector<float> bufL, bufR;  ///< Left and right delay lines.
    int32_t writePos{0};             ///< Current write head.

    // Physical parameters.
    std::atomic<float> timeMs{375.0f};    ///< Delay time in ms [1, 2000].
    std::atomic<float> feedback{0.40f};   ///< Feedback ratio [0, 1].
    std::atomic<float> bpmSync{0.0f};     ///< 0=time, 1=BPM.
    std::atomic<float> beatDiv{2.0f};     ///< Beat-division index [0, 5].
    std::atomic<float> mix{0.40f};        ///< Wet ratio [0, 1].

    std::vector<float> tmpL, tmpR; ///< Wet output before blend.

    DelayEffect(float sr, int32_t block)
        : maxDelaySamples(static_cast<int32_t>(sr * 2.0f) + 1)
        , sampleRate(sr)
        , bufL(maxDelaySamples, 0.0f)
        , bufR(maxDelaySamples, 0.0f)
        , tmpL(block, 0.0f), tmpR(block, 0.0f)
    {}

    /// Follows a stream rate change. The line keeps the length it was built
    /// with; `process` already clamps a delay that no longer fits.
    void setSampleRate(float sr) { sampleRate = sr; }

    /// Compute delay in samples, accounting for BPM-sync mode.
    int32_t _delaySamples() const {
        if (bpmSync.load() > 0.5f) {
            // BPM sync: delay period = one beat-division at current tempo.
            float rateHz = (g_gfpa_bpm.load() / 60.0f)
                         / kBeatDivs[clampBeatDiv(beatDiv.load())];
            float ms = 1000.0f / rateHz;
            return static_cast<int32_t>(ms * sampleRate / 1000.0f);
        }
        return static_cast<int32_t>(timeMs.load() * sampleRate / 1000.0f);
    }

    void setParam(const char* id, float v) {
        if      (strcmp(id,"time")     ==0) timeMs.store(v);
        else if (strcmp(id,"feedback") ==0) feedback.store(v / 100.0f);
        else if (strcmp(id,"bpm_sync") ==0) bpmSync.store(v);
        else if (strcmp(id,"beat_div") ==0) beatDiv.store(v);
        else if (strcmp(id,"mix")      ==0) mix.store(v / 100.0f);
    }

    /// Process one block. Allocation-free.
    void process(const float* inL, const float* inR,
                 float* outL, float* outR, int32_t n)
    {
        int32_t delay = _delaySamples();
        // Clamp delay to valid range to prevent buffer over-reads.
        if (delay <= 0)                  delay = 1;
        if (delay >= maxDelaySamples)    delay = maxDelaySamples - 1;

        const float fb = feedback.load();
        for (int32_t i = 0; i < n; ++i) {
            int32_t readPos = (writePos - delay + maxDelaySamples) % maxDelaySamples;
            float delL = bufL[readPos];
            float delR = bufR[readPos];
            // Cross-feed: each channel feeds the opposite channel's delay line.
            bufL[writePos] = inL[i] + delR * fb;
            bufR[writePos] = inR[i] + delL * fb;
            tmpL[i] = delL;
            tmpR[i] = delR;
            if (++writePos >= maxDelaySamples) writePos = 0;
        }
        blendWetDry(inL, inR, tmpL.data(), tmpR.data(), outL, outR, mix.load(), n);
    }
};

// ── Wah filter (Chamberlin SVF bandpass + LFO or pedal) ──────────────────────
//
// The Chamberlin State Variable Filter (SVF) exposes three simultaneous
// outputs (low, band, high pass) per call. We use the bandpass output, which
// creates the characteristic "wah" tone sweep.
// The sweep source modulates the filter's cutoff frequency exponentially so
// the sweep sounds perceptually uniform across the audible range. That source
// is either the internal LFO (auto mode) or the pedal position (manual mode),
// and both travel the same range: [depth] × 2 octaves either side of [center].

/// How long the filter takes to catch up with a pedal move, in seconds.
///
/// A MIDI CC only has 128 positions, so an unsmoothed pedal makes the filter
/// jump in audible steps ("zipper noise"). 15 ms glides across those steps
/// while staying well under what a foot or a hand can feel as lag.
static constexpr float kWahPedalSmoothingSec = 0.015f;

/// Wah filter: SVF bandpass swept by an LFO (optionally BPM-synced) or by hand.
struct WahEffect {
    // SVF state variables (per channel).
    float lowL{0}, bandL{0};
    float lowR{0}, bandR{0};
    float lfoPhase{0.0f}; ///< LFO phase in [0,1).
    /// Pedal position the filter is actually at, in [-1, 1]. Chases [pedal]
    /// so a stepped controller still produces a continuous sweep.
    float pedalSmoothed{0.0f};

    float sampleRate;

    // Physical parameters.
    std::atomic<float> center{1200.0f};   ///< Center frequency Hz [200, 4000].
    std::atomic<float> resonance{5.0f};   ///< Q / resonance [0.5, 20].
    std::atomic<float> rate{1.0f};        ///< LFO rate Hz [0.1, 10].
    std::atomic<float> depth{0.8f};       ///< LFO modulation depth [0, 1].
    std::atomic<float> waveform{0.0f};    ///< 0=sine, 1=triangle, 2=saw.
    std::atomic<float> bpmSync{0.0f};
    std::atomic<float> beatDiv{2.0f};
    std::atomic<float> mix{1.0f};         ///< Wet ratio [0, 1].
    std::atomic<float> mode{0.0f};        ///< 0=auto (LFO), 1=manual (pedal).
    std::atomic<float> pedal{0.5f};       ///< Pedal position [0, 1]; 0=heel, 1=toe.

    std::vector<float> tmpL, tmpR;

    WahEffect(float sr, int32_t block)
        : sampleRate(sr), tmpL(block, 0.0f), tmpR(block, 0.0f)
    {}

    /// Follows a stream rate change; the LFO and filter read it every sample.
    void setSampleRate(float sr) { sampleRate = sr; }

    void setParam(const char* id, float v) {
        if      (strcmp(id,"center")    ==0) center.store(v);
        else if (strcmp(id,"resonance") ==0) resonance.store(v);
        else if (strcmp(id,"rate")      ==0) rate.store(v);
        else if (strcmp(id,"depth")     ==0) depth.store(v);
        else if (strcmp(id,"waveform")  ==0) waveform.store(v);
        else if (strcmp(id,"bpm_sync")  ==0) bpmSync.store(v);
        else if (strcmp(id,"beat_div")  ==0) beatDiv.store(v);
        else if (strcmp(id,"mix")       ==0) mix.store(v / 100.0f);
        else if (strcmp(id,"mode")      ==0) mode.store(v);
        else if (strcmp(id,"pedal")     ==0) pedal.store(v / 100.0f);
    }

    /// Evaluate the LFO for the current phase.
    /// [wf]: 0=sine (smooth), 1=triangle (linear), 2=sawtooth (rising ramp).
    float _lfo(float phase, int wf) {
        switch (wf) {
            case 1:  return phase < 0.5f ? 4.0f*phase - 1.0f : 3.0f - 4.0f*phase; // triangle
            case 2:  return phase * 2.0f - 1.0f;                                    // saw
            default: return sinf(kTwoPi * phase);                                   // sine
        }
    }

    /// Return the LFO rate in Hz, accounting for BPM sync.
    float _rateHz() const {
        return (bpmSync.load() > 0.5f)
            ? (g_gfpa_bpm.load() / 60.0f) / kBeatDivs[clampBeatDiv(beatDiv.load())]
            : rate.load();
    }

    /// Process one block. Allocation-free.
    void process(const float* inL, const float* inR,
                 float* outL, float* outR, int32_t n)
    {
        const float c        = center.load();
        const float q        = resonance.load();
        const float d        = depth.load();
        const float rHz      = _rateHz();
        const int   wf       = static_cast<int>(waveform.load() + 0.5f);
        const float phaseInc = rHz / sampleRate;
        const float qInv     = 1.0f / q;
        const bool  manual   = mode.load() > 0.5f;
        // Pedal travel [0, 1] recentred on [-1, 1], the range the LFO covers:
        // heel down = bottom of the sweep, toe down = top, halfway = center.
        const float pedalTarget = pedal.load() * 2.0f - 1.0f;
        // One-pole smoothing coefficient for the pedal (see the constant).
        const float pedalCoef =
            1.0f - expf(-1.0f / (kWahPedalSmoothingSec * sampleRate));

        for (int32_t i = 0; i < n; ++i) {
            // The pedal keeps tracking in auto mode too, so switching to
            // manual starts from where the pedal is, not from a stale spot.
            pedalSmoothed += (pedalTarget - pedalSmoothed) * pedalCoef;
            // The sweep source modulates center frequency exponentially:
            //   fc = center * 2^(sweep * depth * 2)
            // This maps it linearly to musical pitch intervals (octaves).
            float sweep = manual ? pedalSmoothed : _lfo(lfoPhase, wf);
            float fc = c * powf(2.0f, sweep * d * 2.0f);
            if (fc < 20.0f)    fc = 20.0f;
            if (fc > 20000.0f) fc = 20000.0f;
            // Chamberlin SVF frequency coefficient.
            float f = 2.0f * sinf(kPi * fc / sampleRate);

            // Left channel — bandpass output selected.
            float hpL = inL[i] - qInv * bandL - lowL;
            bandL = f * hpL + bandL;
            lowL  = f * bandL + lowL;
            tmpL[i] = bandL;

            // Right channel.
            float hpR = inR[i] - qInv * bandR - lowR;
            bandR = f * hpR + bandR;
            lowR  = f * bandR + lowR;
            tmpR[i] = bandR;

            lfoPhase += phaseInc;
            if (lfoPhase >= 1.0f) lfoPhase -= 1.0f;
        }
        blendWetDry(inL, inR, tmpL.data(), tmpR.data(), outL, outR, mix.load(), n);
    }
};

// ── Feed-forward RMS Compressor ───────────────────────────────────────────────
//
// Detects signal level using a simple absolute-value envelope follower
// (approximates RMS without sqrt for efficiency). Applies gain reduction
// when the level exceeds [threshold]. Attack/release determine how fast the
// gain reduction engages and recovers.

/// Dynamics compressor with configurable threshold, ratio, attack and release.
struct CompressorEffect {
    float envL{0}, envR{0}; ///< Per-channel envelope state.
    float sampleRate;

    std::atomic<float> threshold{-18.0f}; ///< dB [-60, 0].
    std::atomic<float> ratio{4.0f};        ///< [1, 20].
    std::atomic<float> attackMs{10.0f};    ///< ms [0.1, 200].
    std::atomic<float> releaseMs{100.0f};  ///< ms [10, 2000].
    std::atomic<float> makeupDb{0.0f};     ///< Makeup gain dB [0, 24].

    explicit CompressorEffect(float sr) : sampleRate(sr) {}

    /// Follows a stream rate change; attack and release are derived per block.
    void setSampleRate(float sr) { sampleRate = sr; }

    void setParam(const char* id, float v) {
        if      (strcmp(id,"threshold") ==0) threshold.store(v);
        else if (strcmp(id,"ratio")     ==0) ratio.store(v);
        else if (strcmp(id,"attack")    ==0) attackMs.store(v);
        else if (strcmp(id,"release")   ==0) releaseMs.store(v);
        else if (strcmp(id,"makeup")    ==0) makeupDb.store(v);
    }

    /// Process one block. Allocation-free; computes gain sample-by-sample.
    void process(const float* inL, const float* inR,
                 float* outL, float* outR, int32_t n)
    {
        // Pre-compute per-block constants to avoid repeated atomic loads.
        const float attCoeff = expf(-1.0f / (sampleRate * attackMs.load() / 1000.0f));
        const float relCoeff = expf(-1.0f / (sampleRate * releaseMs.load() / 1000.0f));
        const float thrLin   = powf(10.0f, threshold.load() / 20.0f);
        const float rat      = ratio.load();
        const float makeup   = powf(10.0f, makeupDb.load() / 20.0f);

        for (int32_t i = 0; i < n; ++i) {
            // Absolute-value envelope follower — attack on rising edges, release on falling.
            float rmsL = fabsf(inL[i]);
            float rmsR = fabsf(inR[i]);
            envL = (rmsL > envL) ? attCoeff * envL + (1.0f-attCoeff)*rmsL : relCoeff * envL;
            envR = (rmsR > envR) ? attCoeff * envR + (1.0f-attCoeff)*rmsR : relCoeff * envR;

            // Gain computer: reduce by (1 - 1/ratio) for each dB above threshold.
            auto computeGain = [&](float env) -> float {
                if (env <= thrLin || env <= 1e-6f) return 1.0f;
                float dBover = 20.0f * log10f(env / thrLin);
                float dBred  = dBover * (1.0f - 1.0f / rat);
                return powf(10.0f, -dBred / 20.0f);
            };

            outL[i] = inL[i] * computeGain(envL) * makeup;
            outR[i] = inR[i] * computeGain(envR) * makeup;
        }
    }
};

// ── Stereo Chorus / Flanger ───────────────────────────────────────────────────
//
// Modulated delay lines with cross-feedback create chorus (longer delay) or
// flanger (very short delay) effects. L and R channels use LFOs that start
// 180° apart for a natural stereo widening feel.

/// Stereo chorus with optional BPM synchronisation.
struct ChorusEffect {
    // NOTE: maxDelaySamples and sampleRate MUST be declared before bufL/bufR
    // because C++ initializes members in declaration order, and the buffers
    // depend on maxDelaySamples in the constructor initializer list.
    int32_t maxDelaySamples;
    float sampleRate;
    std::vector<float> bufL, bufR;  ///< Per-channel modulated delay lines.
    int32_t writePos{0};
    float lfoPhaseL{0.0f};  ///< LFO phase for L (starts at 0°).
    float lfoPhaseR{0.5f};  ///< LFO phase for R (starts at 180° — stereo spread).

    std::atomic<float> rate{0.5f};       ///< LFO rate Hz [0.1, 10].
    std::atomic<float> depth{0.5f};      ///< Modulation depth [0, 1].
    std::atomic<float> delayMs{20.0f};   ///< Base delay ms [5, 50].
    std::atomic<float> feedback{0.0f};   ///< Cross-feedback ratio [0, 1].
    std::atomic<float> bpmSync{0.0f};
    std::atomic<float> beatDiv{3.0f};
    std::atomic<float> mix{0.5f};        ///< Wet ratio [0, 1].

    std::vector<float> tmpL, tmpR;

    ChorusEffect(float sr, int32_t block)
        : maxDelaySamples(static_cast<int32_t>(sr * 0.1f) + 1) // max 100 ms
        , sampleRate(sr)
        , bufL(maxDelaySamples, 0.0f)
        , bufR(maxDelaySamples, 0.0f)
        , tmpL(block, 0.0f), tmpR(block, 0.0f)
    {}

    /// Follows a stream rate change. The line keeps the length it was built
    /// with; `process` keeps the modulated delay inside it.
    void setSampleRate(float sr) { sampleRate = sr; }

    void setParam(const char* id, float v) {
        if      (strcmp(id,"rate")     ==0) rate.store(v);
        else if (strcmp(id,"depth")    ==0) depth.store(v);
        else if (strcmp(id,"delay")    ==0) delayMs.store(v);
        else if (strcmp(id,"feedback") ==0) feedback.store(v / 100.0f);
        else if (strcmp(id,"bpm_sync") ==0) bpmSync.store(v);
        else if (strcmp(id,"beat_div") ==0) beatDiv.store(v);
        else if (strcmp(id,"mix")      ==0) mix.store(v / 100.0f);
    }

    float _rateHz() const {
        return (bpmSync.load() > 0.5f)
            ? (g_gfpa_bpm.load() / 60.0f) / kBeatDivs[clampBeatDiv(beatDiv.load())]
            : rate.load();
    }

    /// Linearly interpolate into the circular buffer at a fractional read position.
    float _readInterp(const std::vector<float>& buf, float delaySamples) {
        float fpos = static_cast<float>(writePos) - delaySamples;
        while (fpos < 0.0f) fpos += static_cast<float>(maxDelaySamples);
        int   i0   = static_cast<int>(fpos) % maxDelaySamples;
        int   i1   = (i0 + 1) % maxDelaySamples;
        float frac = fpos - static_cast<int>(fpos);
        return buf[i0] * (1.0f - frac) + buf[i1] * frac;
    }

    /// Process one block. Allocation-free.
    void process(const float* inL, const float* inR,
                 float* outL, float* outR, int32_t n)
    {
        const float rHz      = _rateHz();
        const float phaseInc = rHz / sampleRate;
        float baseDelay = delayMs.load() * sampleRate / 1000.0f;
        float modDepth  = depth.load() * baseDelay * 0.5f;
        // After a switch to a higher rate than the line was sized for, the
        // swing could reach past its end; scale it back to fit.
        const float reach = static_cast<float>(maxDelaySamples - 2);
        if (baseDelay + modDepth > reach) {
            const float fit = reach / (baseDelay + modDepth);
            baseDelay *= fit;
            modDepth  *= fit;
        }
        const float fb        = feedback.load();

        for (int32_t i = 0; i < n; ++i) {
            // Sinusoidal LFO — modulates the delay time to create pitch variation.
            float modL = sinf(kTwoPi * lfoPhaseL);
            float modR = sinf(kTwoPi * lfoPhaseR);
            float delL = baseDelay + modL * modDepth;
            float delR = baseDelay + modR * modDepth;

            float wetL = _readInterp(bufL, delL);
            float wetR = _readInterp(bufR, delR);

            // Cross-feedback: L feeds back through R delay and vice versa,
            // enhancing stereo widening.
            bufL[writePos] = inL[i] + wetR * fb;
            bufR[writePos] = inR[i] + wetL * fb;

            tmpL[i] = wetL;
            tmpR[i] = wetR;

            lfoPhaseL += phaseInc;
            lfoPhaseR += phaseInc;
            if (lfoPhaseL >= 1.0f) lfoPhaseL -= 1.0f;
            if (lfoPhaseR >= 1.0f) lfoPhaseR -= 1.0f;

            if (++writePos >= maxDelaySamples) writePos = 0;
        }
        blendWetDry(inL, inR, tmpL.data(), tmpR.data(), outL, outR, mix.load(), n);
    }
};

// ── Harmonizer ────────────────────────────────────────────────────────────────
//
// Up to four pitch-shifted harmony voices mixed against the dry signal.
//
// The signal engine — the phase vocoders, the latency banking that lets a
// frame-quantised vocoder fill whole audio blocks, the headroom stage that
// stops the summed voices clipping, the per-voice restart — lives in
// `gf_harmony`, shared with the vocoder's harmonizer mode. What stays here is
// the part that is specific to being an insert effect: the parameter surface,
// the dry/wet crossfade, and the stereo handling.
struct HarmonizerEffect {
    static constexpr int kMaxVoices = GF_HARMONY_MAX_VOICES;

    int32_t blockSize;

    /// Tracks the pitch of the incoming signal, for Scale Lock.
    ///
    /// A MIDI harmonizer can snap to a scale because it is told the note. An
    /// audio one is not, so it has to hear it: "a third above" is four
    /// semitones over C major and three over D minor, and picking between
    /// them needs to know which note is being sung.
    gf_pitch* pitch = nullptr;

    /// One engine per channel. Each is mono; the right one idles whenever
    /// the source turns out to be mono, which is most of the time.
    gf_harmony* harmonyL = nullptr;
    gf_harmony* harmonyR = nullptr;

    /// Harmony for this block, before the dry/wet crossfade.
    std::vector<float> wetL;
    std::vector<float> wetR;

    /// Whether the previous block took the mono shortcut. A source that
    /// turns from mono to stereo (or back) changes which engines are being
    /// fed, so both restart — otherwise the right channel would suddenly be
    /// asked for harmony it has no input backlog for.
    bool lastMono = true;

    /// Stream rate, for the length of the voices' fade.
    float sampleRate;

    /// How loud the harmony voices are right now, 0..1. Audio thread only.
    ///
    /// Follows [voicesMuted] with a short ramp rather than jumping, because
    /// cutting a voice mid-cycle is a click.
    float voiceLevel = 1.0f;

    /// Whether the engines were reset after fading out, so they are not run
    /// again until the voices come back. Audio thread only.
    bool voicesIdle = false;

    /// How long the voices take to fade in or out. Long enough not to click,
    /// short enough that a new chord's voices are there with its first note.
    static constexpr float kVoiceFadeSeconds = 0.010f;

    // Atomic parameters. All written by Dart, read on the audio thread.
    std::atomic<float> voiceCount{2.0f};       // 1..4
    std::atomic<float> voiceSemitones[kMaxVoices] = {
        std::atomic<float>(7.0f),   // perfect fifth
        std::atomic<float>(12.0f),  // octave
        std::atomic<float>(4.0f),   // major third
        std::atomic<float>(-5.0f),  // perfect fourth down
    };
    std::atomic<float> voiceMix[kMaxVoices] = {
        std::atomic<float>(0.7f),
        std::atomic<float>(0.7f),
        std::atomic<float>(0.5f),
        std::atomic<float>(0.5f),
    };
    std::atomic<float> dryWet{0.5f}; // 0 = dry only, 1 = wet only

    /// Scale Lock: when on, each voice's interval bends to the nearest note
    /// of the host's active scale instead of staying a fixed semitone count.
    std::atomic<float> scaleLock{0.0f};

    /// The active scale as a 12-bit pitch-class mask, bit 0 = C. Pushed by
    /// the host whenever the Xen or Jam Mode scale changes; all twelve bits
    /// set (chromatic) means snapping cannot change anything.
    std::atomic<int> scaleMask{0xFFF};

    /// Whether the harmony voices are switched off, leaving only the dry
    /// signal. Host state, not a parameter: the host sets it while a single
    /// key is held on the keyboard patched into the module's MIDI IN, when
    /// the user has asked for "one key mutes the voices". Saving it would
    /// reopen a project with its voices silenced by a key nobody is holding.
    std::atomic<bool> voicesMuted{false};

    /// The chord currently patched into CHORD IN, as a 12-bit pitch-class
    /// mask; 0 when no chord source is cabled.
    ///
    /// A chord is a stronger statement than a scale, so it takes over rather
    /// than refining: instead of bending each voice's dialled interval to the
    /// nearest allowed note, the voices simply take the chord's tones in
    /// order upward from the note being sung. The host holds the last chord
    /// until a new one is played, so the harmony stays put when the keyboard
    /// is released.

    HarmonizerEffect(float sr, int32_t block)
        : blockSize(block)
        , sampleRate(sr)
        , wetL(block, 0.0f)
        , wetR(block, 0.0f)
    {
        harmonyL = gf_harmony_create(block);
        harmonyR = gf_harmony_create(block);
        pitch    = gf_pitch_create(sr);
    }

    /// Follows a stream rate change. The pitch tracker and the voices' fade
    /// care; the phase vocoders shift by ratios, which mean the same thing at
    /// any rate.
    void setSampleRate(float sr) {
        sampleRate = sr;
        gf_pitch_set_sample_rate(pitch, sr);
    }

    ~HarmonizerEffect() {
        gf_harmony_destroy(harmonyL);
        gf_harmony_destroy(harmonyR);
        gf_pitch_destroy(pitch);
    }

    void setParam(const char* id, float v) {
        if      (strcmp(id, "voice_count")      == 0) voiceCount.store(v);
        else if (strcmp(id, "voice1_semitones") == 0) voiceSemitones[0].store(v);
        else if (strcmp(id, "voice2_semitones") == 0) voiceSemitones[1].store(v);
        else if (strcmp(id, "voice3_semitones") == 0) voiceSemitones[2].store(v);
        else if (strcmp(id, "voice4_semitones") == 0) voiceSemitones[3].store(v);
        else if (strcmp(id, "voice1_mix")       == 0) voiceMix[0].store(v);
        else if (strcmp(id, "voice2_mix")       == 0) voiceMix[1].store(v);
        else if (strcmp(id, "voice3_mix")       == 0) voiceMix[2].store(v);
        else if (strcmp(id, "voice4_mix")       == 0) voiceMix[3].store(v);
        else if (strcmp(id, "dry_wet")          == 0) dryWet.store(v);
        else if (strcmp(id, "scale_lock")       == 0) scaleLock.store(v);
        // Not a descriptor parameter: the host pushes the active scale here
        // whenever it changes. Keeping it out of the descriptor keeps it out
        // of the saved project too, where a stale scale would be worse than
        // none.
        else if (strcmp(id, "scale_mask")       == 0) scaleMask.store((int)v);
        // Host state too, for the same reason: see [voicesMuted].
        else if (strcmp(id, "voices_muted")     == 0) voicesMuted.store(v >= 0.5f);
    }

    void process(const float* inL, const float* inR,
                 float* outL, float* outR, int32_t n)
    {
        if (!harmonyL || !harmonyR) return;

        // Voices muted and already faded out: only the dry signal is left,
        // and running the vocoders would be work nobody hears.
        if (voicesIdle && voicesMuted.load(std::memory_order_relaxed)) {
            processDryOnly(inL, inR, outL, outR, n);
            return;
        }
        voicesIdle = false;

        // Snapshot atomics once so the block sees a stable value.
        const float dw      = dryWet.load(std::memory_order_relaxed);
        const float dryGain = 1.0f - dw;

        // Scale Lock needs to know what note is coming in, so the tracker
        // sees the signal before the voices are configured. Only when the
        // lock is on: tracking pitch nobody asked about is work for nothing.
        const bool wantPitch =
                scaleLock.load(std::memory_order_relaxed) >= 0.5f;
        if (pitch && wantPitch) gf_pitch_process(pitch, inL, n);
        pushVoiceParams();

        // Mono-input shortcut: when inL and inR are bit-identical (Live
        // Input Source passthrough, mono keyboard, theremin, stylophone),
        // the right engine would compute the exact same FFTs as the left —
        // pure waste. Detect it once per block and run one engine, which
        // halves the phase-vocoder load for mono sources.
        const bool mono =
            (inL == inR) ||
            (std::memcmp(inL, inR,
                         static_cast<size_t>(n) * sizeof(float)) == 0);

        if (mono != lastMono) {
            gf_harmony_reset(harmonyL);
            gf_harmony_reset(harmonyR);
            lastMono = mono;
        }

        // The voices' level over this block, ramping towards muted or not.
        // Both channels must follow the same ramp, so it is computed once
        // into the left channel's pass and replayed for the right one.
        const float startLevel = voiceLevel;
        const float target =
                voicesMuted.load(std::memory_order_relaxed) ? 0.0f : 1.0f;
        const float step = 1.0f / (kVoiceFadeSeconds * sampleRate);

        gf_harmony_process(harmonyL, inL, wetL.data(), n);
        mixChannel(inL, wetL.data(), outL, n, dryGain, dw, startLevel, target, step);

        if (mono) {
            // Same input, same harmony — reuse the left result rather than
            // running a second set of vocoders over identical samples.
            std::memcpy(outR, outL, static_cast<size_t>(n) * sizeof(float));
        } else {
            gf_harmony_process(harmonyR, inR, wetR.data(), n);
            mixChannel(inR, wetR.data(), outR, n, dryGain, dw, startLevel, target, step);
        }

        voiceLevel = rampLevel(startLevel, target, step, n);

        // Faded right out: restart the engines from clean so the voices do
        // not replay a stale tail when they come back, and stop running them.
        if (voiceLevel <= 0.0f && target <= 0.0f) {
            gf_harmony_reset(harmonyL);
            gf_harmony_reset(harmonyR);
            voicesIdle = true;
        }
    }

private:
    /// Where a linear ramp from [level] towards [target], moving [step] per
    /// sample, stands after [n] samples.
    static float rampLevel(float level, float target, float step, int32_t n) {
        const float moved = step * (float)n;
        if (level < target) return std::min(target, level + moved);
        return std::max(target, level - moved);
    }

    /// Mixes one channel: the dry input at [dryGain], plus the harmony at
    /// [wetGain] scaled by the voices' level as it ramps from [level] to
    /// [target].
    static void mixChannel(const float* in, const float* wet, float* out,
                           int32_t n, float dryGain, float wetGain,
                           float level, float target, float step) {
        for (int32_t i = 0; i < n; ++i) {
            level = (level < target) ? std::min(target, level + step)
                                     : std::max(target, level - step);
            out[i] = in[i] * dryGain + wet[i] * wetGain * level;
        }
    }

    /// The dry signal alone, at the level the dry/wet mix gives it: what the
    /// module sounds like with its voices muted.
    void processDryOnly(const float* inL, const float* inR,
                        float* outL, float* outR, int32_t n) {
        const float dryGain = 1.0f - dryWet.load(std::memory_order_relaxed);
        for (int32_t i = 0; i < n; ++i) {
            outL[i] = inL[i] * dryGain;
            outR[i] = inR[i] * dryGain;
        }
    }

    /// Nearest note of [mask] to [note], searching downwards first.
    ///
    /// Down-first tie-breaking matches Western harmonic convention and the
    /// MIDI Harmonizer's Scale Lock, so the two modules agree when they are
    /// handed the same scale.
    static int snapToScale(int note, int mask) {
        if (mask == 0) return note;                     // no scale: chromatic
        const auto inScale = [mask](int n) {
            return (mask & (1 << (((n % 12) + 12) % 12))) != 0;
        };
        if (inScale(note)) return note;
        for (int d = 1; d <= 6; ++d) {
            if (inScale(note - d)) return note - d;
            if (inScale(note + d)) return note + d;
        }
        return note;                                    // empty mask
    }

    /// Forwards the knob values to both engines, bending the intervals to the
    /// active scale when Scale Lock is on.
    ///
    /// A chord played on a patched keyboard does not appear here: the host
    /// writes it into the voice parameters as ordinary interval values, so by
    /// the time the DSP sees it there is nothing to distinguish it from a
    /// value someone dialled in. That is deliberate — it is what lets the
    /// controls keep showing the chord and stay editable afterwards.
    void pushVoiceParams() {
        int active = (int)voiceCount.load(std::memory_order_relaxed);
        if (active < 1) active = 1;
        if (active > kMaxVoices) active = kMaxVoices;

        // Snapping needs a note to measure from. With no confident pitch —
        // silence, a consonant, two notes at once — the intervals stay
        // exactly as the bars set them, which is the behaviour these modes
        // replace rather than an error.
        const float inNote = pitch ? gf_pitch_midi_note(pitch) : -1.0f;
        const bool haveNote = inNote >= 0.0f;
        const int base = haveNote ? (int)lroundf(inNote) : 0;

        const bool scaleLocked =
                haveNote && scaleLock.load(std::memory_order_relaxed) >= 0.5f;

        gf_harmony_set_voice_count(harmonyL, active);
        gf_harmony_set_voice_count(harmonyR, active);

        const int scale = scaleMask.load(std::memory_order_relaxed);

        for (int v = 0; v < kMaxVoices; ++v) {
            float semis = voiceSemitones[v].load(std::memory_order_relaxed);
            const float mix = voiceMix[v].load(std::memory_order_relaxed);

            if (scaleLocked) {
                // Snap the *destination* note, then shift by the difference.
                // Shifting relatively rather than to an absolute pitch is
                // what keeps the singer's own intonation and vibrato in the
                // harmony instead of auto-tuning it flat.
                const int target = snapToScale(base + (int)lroundf(semis), scale);
                semis = (float)(target - base);
            }

            gf_harmony_set_voice(harmonyL, v, semis, mix);
            gf_harmony_set_voice(harmonyR, v, semis, mix);
        }
    }
};

// ── Autotune ──────────────────────────────────────────────────────────────────
//
// Pitch correction for a sung line. The signal engine — tracker, target
// choice, retune smoothing, the delay-line shifter — lives in `gf_autotune`.
// What stays here is the insert-effect side: the parameter surface, choosing
// between the panel's own key/scale and a patched one, the dry/wet mix, and
// publishing what the corrector hears for the panel's note display.
struct AutotuneEffect {
    int32_t blockSize;
    gf_autotune* tuner = nullptr;

    /// Corrected signal for this block, before the dry/wet mix.
    std::vector<float> wetL;
    std::vector<float> wetR;

    // Atomic parameters, in the descriptor's physical units. Written by Dart,
    // read once per block on the audio thread.
    std::atomic<float> key{0.0f};          // 0 = C .. 11 = B
    std::atomic<float> scale{0.0f};        // gf_autotune_scale index
    std::atomic<float> strength{100.0f};   // %
    std::atomic<float> retuneMs{0.0f};     // ms
    std::atomic<float> humanize{0.0f};     // %
    std::atomic<float> flexTune{0.0f};     // %
    std::atomic<float> transpose{0.0f};    // semitones
    std::atomic<float> mix{100.0f};        // %

    /// The scale patched into SCALE IN, as a 12-bit pitch-class mask. Pushed
    /// by the host, never saved. 0xFFF means nothing is patched, in which
    /// case the panel's own Key and Scale apply.
    std::atomic<int> scaleMask{0xFFF};

    // What the corrector heard during the last block, for the panel.
    std::atomic<float> inputNote{-1.0f};
    std::atomic<float> targetNote{-1.0f};
    std::atomic<float> correction{0.0f};

    AutotuneEffect(float sampleRate, int32_t block)
        : blockSize(block)
        , wetL(block, 0.0f)
        , wetR(block, 0.0f)
    {
        tuner = gf_autotune_create(sampleRate);
    }

    ~AutotuneEffect() { gf_autotune_destroy(tuner); }

    /// Follows a stream rate change.
    void setSampleRate(float sr) { gf_autotune_set_sample_rate(tuner, sr); }

    void setParam(const char* id, float v) {
        if      (strcmp(id, "key")        == 0) key.store(v);
        else if (strcmp(id, "scale")      == 0) scale.store(v);
        else if (strcmp(id, "strength")   == 0) strength.store(v);
        else if (strcmp(id, "retune")     == 0) retuneMs.store(v);
        else if (strcmp(id, "humanize")   == 0) humanize.store(v);
        else if (strcmp(id, "flex_tune")  == 0) flexTune.store(v);
        else if (strcmp(id, "transpose")  == 0) transpose.store(v);
        else if (strcmp(id, "mix")        == 0) mix.store(v);
        // Host state, not a descriptor parameter — see HarmonizerEffect.
        else if (strcmp(id, "scale_mask") == 0) scaleMask.store((int)v);
    }

    /// Returns a value published for the panel, or NaN for an unknown [id].
    double readout(const char* id) const {
        if (strcmp(id, "input_note")  == 0) return inputNote.load();
        if (strcmp(id, "target_note") == 0) return targetNote.load();
        if (strcmp(id, "correction")  == 0) return correction.load();
        return std::nan("");
    }

    void process(const float* inL, const float* inR,
                 float* outL, float* outR, int32_t n)
    {
        if (!tuner) {
            std::memcpy(outL, inL, sizeof(float) * static_cast<size_t>(n));
            std::memcpy(outR, inR, sizeof(float) * static_cast<size_t>(n));
            return;
        }
        pushParams();

        // Mono sources (a microphone through Live Input, most instruments)
        // arrive as two identical channels; correcting one and copying it
        // halves the interpolation work.
        const bool mono =
            (inL == inR) ||
            (std::memcmp(inL, inR, static_cast<size_t>(n) * sizeof(float)) == 0);

        const float wet = mix.load(std::memory_order_relaxed) / 100.0f;
        int32_t done = 0;
        while (done < n) {
            // The wet buffers were sized for blockSize; a larger block is
            // corrected in pieces rather than overrunning them.
            const int32_t len = (n - done < blockSize) ? (n - done) : blockSize;
            processPiece(inL + done, inR + done, outL + done, outR + done,
                         len, mono, wet);
            done += len;
        }
        publishReadouts();
    }

private:
    /// Corrects and mixes one piece no longer than [blockSize].
    void processPiece(const float* inL, const float* inR,
                      float* outL, float* outR,
                      int32_t n, bool mono, float wet)
    {
        const float dry = 1.0f - wet;
        gf_autotune_process(tuner, inL, mono ? nullptr : inR,
                            wetL.data(), mono ? nullptr : wetR.data(), n);

        for (int32_t i = 0; i < n; ++i) outL[i] = inL[i] * dry + wetL[i] * wet;
        if (mono) {
            std::memcpy(outR, outL, static_cast<size_t>(n) * sizeof(float));
            return;
        }
        for (int32_t i = 0; i < n; ++i) outR[i] = inR[i] * dry + wetR[i] * wet;
    }

    /// The scale to correct towards: a patched one wins over the panel's.
    int effectiveMask() const {
        const int patched = scaleMask.load(std::memory_order_relaxed) & 0xFFF;
        if (patched != 0 && patched != 0xFFF) return patched;
        return gf_autotune_scale_mask(
                (int)lroundf(scale.load(std::memory_order_relaxed)),
                (int)lroundf(key.load(std::memory_order_relaxed)));
    }

    /// Converts the panel's units (percentages, ms) to the engine's.
    void pushParams() {
        gf_autotune_params p;
        p.scale_mask = effectiveMask();
        p.strength   = strength.load(std::memory_order_relaxed) / 100.0f;
        p.retune_ms  = retuneMs.load(std::memory_order_relaxed);
        p.humanize   = humanize.load(std::memory_order_relaxed) / 100.0f;
        p.flex       = flexTune.load(std::memory_order_relaxed) / 100.0f;
        p.transpose  = transpose.load(std::memory_order_relaxed);
        gf_autotune_set_params(tuner, &p);
    }

    void publishReadouts() {
        inputNote.store(gf_autotune_input_note(tuner), std::memory_order_relaxed);
        targetNote.store((float)gf_autotune_target_note(tuner), std::memory_order_relaxed);
        correction.store(gf_autotune_correction(tuner), std::memory_order_relaxed);
    }
};

// ── Guitar amp ────────────────────────────────────────────────────────────────

/// Guitar amp simulator. The DSP lives in gf_amp.c; this adapter holds the
/// panel's parameters as atomics, converts them to the engine's units once
/// per block, and runs the amp in mono.
struct AmpEffect {
    int32_t blockSize;
    gf_amp* amp = nullptr;

    /// Mono input and output for one piece of a block.
    std::vector<float> mono;

    /// IR hand-over between the Dart isolate and the audio thread. The Dart
    /// side builds an IR and parks it in [pendingIr]; the audio thread takes
    /// it when the amp is free to start a crossfade. The IR it replaces comes
    /// back through [retiredIr] for the Dart side to free, since freeing
    /// memory on the audio thread is not allowed. Whoever exchange()s a
    /// pointer out owns it, so neither side ever frees what the other uses.
    std::atomic<gf_amp_ir*> pendingIr{nullptr};
    std::atomic<gf_amp_ir*> retiredIr{nullptr};
    /// Set by [clearIr] on the Dart side; the audio thread then removes the IR.
    std::atomic<bool> clearRequested{false};

    // Atomic parameters, in the descriptor's physical units.
    std::atomic<float> driveOn{0.0f};
    std::atomic<float> driveMode{0.0f};   // gf_amp_drive_mode
    std::atomic<float> drive{50.0f};      // %
    std::atomic<float> driveTone{50.0f};  // %
    std::atomic<float> ampOn{1.0f};
    std::atomic<float> ampModel{0.0f};    // gf_amp_model
    std::atomic<float> gain{40.0f};       // %
    std::atomic<float> bass{5.0f};        // 0..10
    std::atomic<float> middle{5.0f};      // 0..10
    std::atomic<float> treble{5.0f};      // 0..10
    std::atomic<float> cabOn{1.0f};
    std::atomic<float> cabType{1.0f};     // gf_amp_cab
    std::atomic<float> levelDb{0.0f};     // dB

    AmpEffect(float sampleRate, int32_t block)
        : blockSize(block > 0 ? block : 256)
        , mono(static_cast<size_t>(block > 0 ? block : 256), 0.0f)
    {
        amp = gf_amp_create(sampleRate);
    }

    /// Destroyed off the audio thread, after the insert was removed. The amp
    /// frees the IRs it holds; the two hand-over slots are freed here.
    ~AmpEffect() {
        gf_amp_ir_destroy(pendingIr.exchange(nullptr));
        gf_amp_ir_destroy(retiredIr.exchange(nullptr));
        gf_amp_destroy(amp);
    }

    /// Prepares a cabinet impulse response and queues it for the audio
    /// thread. Called from the Dart isolate: all the heavy work (trimming,
    /// resampling, FFTs) happens here, and the audio thread only swaps a
    /// pointer at the start of its next block.
    ///
    /// Returns 0 on success, -1 if the IR is unusable (empty, silent, odd
    /// rate) or memory ran out.
    int loadIr(const float* samples, int32_t n, double rate) {
        const double live = g_gfpa_sample_rate.load(std::memory_order_relaxed);
        gf_amp_ir* ir = gf_amp_ir_create(samples, n, rate, live);
        if (!ir) return -1;
        // An IR queued earlier that the audio thread never picked up (two
        // loads within one block) is replaced. exchange() makes this thread
        // its sole owner, so freeing it here is safe.
        gf_amp_ir_destroy(pendingIr.exchange(ir));
        // The IR the previous load replaced, if the audio thread has handed
        // it back by now.
        gf_amp_ir_destroy(retiredIr.exchange(nullptr));
        return 0;
    }

    /// Removes the cabinet impulse response. Called from the Dart isolate: an
    /// IR queued but not yet picked up is dropped here, and the audio thread
    /// fades out the one playing before handing it back through [retiredIr].
    void clearIr() {
        gf_amp_ir_destroy(pendingIr.exchange(nullptr));
        gf_amp_ir_destroy(retiredIr.exchange(nullptr));
        clearRequested.store(true, std::memory_order_release);
    }

    /// Follows a stream rate change.
    void setSampleRate(float sr) { gf_amp_set_sample_rate(amp, sr); }

    void setParam(const char* id, float v) {
        if      (strcmp(id, "drive_on")   == 0) driveOn.store(v);
        else if (strcmp(id, "drive_mode") == 0) driveMode.store(v);
        else if (strcmp(id, "drive")      == 0) drive.store(v);
        else if (strcmp(id, "drive_tone") == 0) driveTone.store(v);
        else if (strcmp(id, "amp_on")     == 0) ampOn.store(v);
        else if (strcmp(id, "amp_model")  == 0) ampModel.store(v);
        else if (strcmp(id, "gain")       == 0) gain.store(v);
        else if (strcmp(id, "bass")       == 0) bass.store(v);
        else if (strcmp(id, "middle")     == 0) middle.store(v);
        else if (strcmp(id, "treble")     == 0) treble.store(v);
        else if (strcmp(id, "cab_on")     == 0) cabOn.store(v);
        else if (strcmp(id, "cab_type")   == 0) cabType.store(v);
        else if (strcmp(id, "level")      == 0) levelDb.store(v);
    }

    void process(const float* inL, const float* inR,
                 float* outL, float* outR, int32_t n)
    {
        if (!amp) {
            std::memcpy(outL, inL, sizeof(float) * static_cast<size_t>(n));
            std::memcpy(outR, inR, sizeof(float) * static_cast<size_t>(n));
            return;
        }
        takePendingIr();
        pushParams();
        int32_t done = 0;
        while (done < n) {
            // The mono buffer was sized for blockSize; a larger block is
            // processed in pieces rather than overrunning it.
            const int32_t len = (n - done < blockSize) ? (n - done) : blockSize;
            processPiece(inL + done, inR + done, outL + done, outR + done, len);
            done += len;
        }
        handBackRetiredIr();
    }

private:
    /// Audio thread: starts using a queued IR, unless the amp is still busy
    /// with the previous swap — the IR then waits for a later block.
    void takePendingIr() {
        // A removal first, so a load queued after it wins.
        if (clearRequested.exchange(false, std::memory_order_acquire)) {
            gf_amp_clear_ir(amp);
        }
        if (gf_amp_ir_busy(amp)) return;
        if (pendingIr.load(std::memory_order_relaxed) == nullptr) return;
        // Always accepted: the amp was just found not busy, and only this
        // thread makes it busy.
        gf_amp_set_ir(amp, pendingIr.exchange(nullptr));
    }

    /// Audio thread: passes an IR the amp is done with to the Dart side.
    /// Only the audio thread stores into [retiredIr], and only when it is
    /// empty, so nothing is overwritten.
    void handBackRetiredIr() {
        if (retiredIr.load(std::memory_order_acquire) != nullptr) return;
        gf_amp_ir* r = gf_amp_take_retired_ir(amp);
        if (r) retiredIr.store(r, std::memory_order_release);
    }

    /// A guitar is mono: the two channels are averaged (a mono source sent as
    /// two identical channels comes through unchanged), amped once, and the
    /// result sent to both sides.
    void processPiece(const float* inL, const float* inR,
                      float* outL, float* outR, int32_t n)
    {
        float* m = mono.data();
        for (int32_t i = 0; i < n; ++i) m[i] = 0.5f * (inL[i] + inR[i]);
        gf_amp_process(amp, m, m, n);
        std::memcpy(outL, m, static_cast<size_t>(n) * sizeof(float));
        std::memcpy(outR, m, static_cast<size_t>(n) * sizeof(float));
    }

    static int toggle(const std::atomic<float>& v) {
        return v.load(std::memory_order_relaxed) > 0.5f ? 1 : 0;
    }

    static int index(const std::atomic<float>& v) {
        return static_cast<int>(lroundf(v.load(std::memory_order_relaxed)));
    }

    /// Converts the panel's units (percent, 0-10 knobs) to the engine's 0..1.
    void pushParams() {
        gf_amp_params p;
        p.drive_on   = toggle(driveOn);
        p.drive_mode = index(driveMode);
        p.drive      = drive.load(std::memory_order_relaxed) / 100.0f;
        p.drive_tone = driveTone.load(std::memory_order_relaxed) / 100.0f;
        p.amp_on     = toggle(ampOn);
        p.amp_model  = index(ampModel);
        p.gain       = gain.load(std::memory_order_relaxed) / 100.0f;
        p.bass       = bass.load(std::memory_order_relaxed) / 10.0f;
        p.middle     = middle.load(std::memory_order_relaxed) / 10.0f;
        p.treble     = treble.load(std::memory_order_relaxed) / 10.0f;
        p.cab_on     = toggle(cabOn);
        p.cab_type   = index(cabType);
        p.level_db   = levelDb.load(std::memory_order_relaxed);
        gf_amp_set_params(amp, &p);
    }
};

// ── Vocoder ──────────────────────────────────────────────────────────────────
//
// The Vocoder module: a synth that talks. The voice comes in on the module's
// audio input, the notes on its MIDI input, and what comes out is the synth
// shaped by the voice. The signal engine is `gf_vocoder`; this wrapper is the
// part specific to living in the rack: settings and notes sent from Dart,
// applied on the audio thread, and where the voice is read from.
//
// The voice is normally the module's input. When the source cabled into it is
// the Live Input, the host hands it a reader for the microphone instead
// (gfpa_vocoder_set_mic_reader): the Live Input delays its sound by ~64 ms to
// survive Android's large capture bursts, and 64 ms between singing and
// hearing the synth is too late to play with. Read directly, the filter-bank
// modes take the freshest samples, as the module always did.
struct VocoderEffect {
    /// One note or controller, queued by Dart for the audio thread.
    struct Event {
        enum Kind : int32_t { NoteOn, NoteOff, AllOff, Bend, Cc } kind;
        int32_t a;
        int32_t b;
    };
    static constexpr uint32_t kQueue = 256;   ///< Power of two.

    gf_vocoder* engine = nullptr;
    int32_t blockSize;
    std::vector<float> modBuf;   ///< The voice for this block.
    std::vector<float> outBuf;   ///< The engine's mono output.

    // Events: single producer (Dart isolate), single consumer (audio thread).
    Event queue[kQueue];
    std::atomic<uint32_t> head{0};
    std::atomic<uint32_t> tail{0};

    // Settings, written by Dart and picked up by the audio thread.
    std::atomic<int>   mode{0};
    std::atomic<float> noiseMix{0.05f}, envRelease{0.4f}, bandwidth{0.5f};
    std::atomic<float> gate{0.01f}, inputGain{1.0f};
    std::atomic<uint32_t> settingsSerial{1};
    uint32_t appliedSettings = 0;   ///< Audio thread only.

    // Tuning: Dart writes the table then bumps the serial; the audio thread
    // copies it when the serial moves. A table written while the audio thread
    // copies it can come out half old, half new for one block, which is
    // inaudible and cheaper than a lock.
    std::atomic<double> pendingCents[128];
    std::atomic<uint32_t> tuningSerial{0};
    uint32_t appliedTuning = 0;     ///< Audio thread only.
    double centsScratch[128];       ///< Audio thread only.

    /// Reads the microphone straight from the capture ring, or 0 for the
    /// module's own input. See gfpa_vocoder_set_mic_reader.
    std::atomic<GfpaMicReadFn> micReader{nullptr};
    uint32_t micState[2] = {0, 0};  ///< The reader's cursor; audio thread only.

    // Meters, the loudest sample since the panel last read them.
    std::atomic<float> inPeak{0.0f}, outPeak{0.0f};

    VocoderEffect(float sampleRate, int32_t block)
        : blockSize(block), modBuf(block, 0.0f), outBuf(block, 0.0f)
    {
        engine = gf_vocoder_create(sampleRate, block);
        for (auto& c : pendingCents) c.store(0.0);
    }

    ~VocoderEffect() { gf_vocoder_destroy(engine); }

    void setSampleRate(float sr) { gf_vocoder_set_sample_rate(engine, sr); }

    void setParam(const char* id, float v) {
        if      (strcmp(id, "waveform")       == 0) mode.store((int)lroundf(v));
        else if (strcmp(id, "noiseMix")       == 0) noiseMix.store(v);
        else if (strcmp(id, "envRelease")     == 0) envRelease.store(v);
        else if (strcmp(id, "bandwidth")      == 0) bandwidth.store(v);
        else if (strcmp(id, "gateThreshold")  == 0) gate.store(v);
        else if (strcmp(id, "inputGain")      == 0) inputGain.store(v);
        else return;
        settingsSerial.fetch_add(1, std::memory_order_release);
    }

    /// Queues an event; dropped when 256 are already waiting, which only a
    /// stalled audio thread could cause.
    void push(Event::Kind kind, int32_t a, int32_t b) {
        const uint32_t h = head.load(std::memory_order_relaxed);
        if (h - tail.load(std::memory_order_acquire) >= kQueue) return;
        queue[h & (kQueue - 1)] = Event{kind, a, b};
        head.store(h + 1, std::memory_order_release);
    }

    void setTuning(const double* cents) {
        for (int k = 0; k < 128; ++k) pendingCents[k].store(cents ? cents[k] : 0.0);
        tuningSerial.fetch_add(1, std::memory_order_release);
    }

    void process(const float* inL, const float* inR,
                 float* outL, float* outR, int32_t n)
    {
        if (!engine) {
            std::memset(outL, 0, sizeof(float) * (size_t)n);
            std::memset(outR, 0, sizeof(float) * (size_t)n);
            return;
        }
        applySettings();
        applyTuning();
        drainEvents();

        // Blocks larger than the buffers are run in pieces.
        int32_t done = 0;
        while (done < n) {
            const int32_t chunk = std::min(n - done, blockSize);
            readVoice(inL + done, inR + done, chunk);
            gf_vocoder_process(engine, modBuf.data(), outBuf.data(), chunk);
            std::memcpy(outL + done, outBuf.data(), sizeof(float) * (size_t)chunk);
            std::memcpy(outR + done, outBuf.data(), sizeof(float) * (size_t)chunk);
            done += chunk;
        }
        publishPeaks();
    }

private:
    void applySettings() {
        const uint32_t serial = settingsSerial.load(std::memory_order_acquire);
        if (serial == appliedSettings) return;
        appliedSettings = serial;
        gf_vocoder_set_mode(engine, mode.load(std::memory_order_relaxed));
        gf_vocoder_set_knobs(engine,
                             noiseMix.load(std::memory_order_relaxed),
                             envRelease.load(std::memory_order_relaxed),
                             bandwidth.load(std::memory_order_relaxed));
        gf_vocoder_set_gate(engine, gate.load(std::memory_order_relaxed));
        gf_vocoder_set_input_gain(engine, inputGain.load(std::memory_order_relaxed));
    }

    void applyTuning() {
        const uint32_t serial = tuningSerial.load(std::memory_order_acquire);
        if (serial == appliedTuning) return;
        appliedTuning = serial;
        for (int k = 0; k < 128; ++k) {
            centsScratch[k] = pendingCents[k].load(std::memory_order_relaxed);
        }
        gf_vocoder_set_tuning(engine, centsScratch);
    }

    void drainEvents() {
        const uint32_t h = head.load(std::memory_order_acquire);
        uint32_t t = tail.load(std::memory_order_relaxed);
        for (; t != h; ++t) {
            const Event& e = queue[t & (kQueue - 1)];
            switch (e.kind) {
                case Event::NoteOn:  gf_vocoder_note_on(engine, e.a, e.b); break;
                case Event::NoteOff: gf_vocoder_note_off(engine, e.a); break;
                case Event::AllOff:  gf_vocoder_all_notes_off(engine); break;
                case Event::Bend:    gf_vocoder_pitch_bend(engine, e.a); break;
                case Event::Cc:      gf_vocoder_control_change(engine, e.a, e.b); break;
            }
        }
        tail.store(t, std::memory_order_release);
    }

    /// Fills [modBuf] with [n] frames of voice: from the microphone when a
    /// reader is set, otherwise the module's input folded to mono. Harmony
    /// pitch-shifts the voice itself, so it asks the reader for a continuous
    /// stream; the other modes take the freshest samples.
    void readVoice(const float* inL, const float* inR, int32_t n) {
        const GfpaMicReadFn reader = micReader.load(std::memory_order_acquire);
        if (reader) {
            const int contiguous =
                mode.load(std::memory_order_relaxed) == GF_VOCODER_MODE_HARMONY;
            if (!reader(modBuf.data(), n, contiguous, micState)) {
                std::memset(modBuf.data(), 0, sizeof(float) * (size_t)n);
            }
            return;
        }
        for (int32_t i = 0; i < n; ++i) modBuf[i] = 0.5f * (inL[i] + inR[i]);
    }

    void publishPeaks() {
        float in = 0.0f, out = 0.0f;
        gf_vocoder_take_peaks(engine, &in, &out);
        if (in > inPeak.load(std::memory_order_relaxed)) inPeak.store(in);
        if (out > outPeak.load(std::memory_order_relaxed)) outPeak.store(out);
    }
};

// ── Plugin instance wrapper ───────────────────────────────────────────────────

/// Discriminator for the union inside GfpaDspInstance.
enum class GfpaEffectType {
    Reverb, Delay, Wah, Eq, Compressor, Chorus, Harmonizer, Autotune, Amp,
    /// The Vocoder: voice in on the audio input, notes from MIDI.
    Vocoder,
    /// Not an effect: the Riff guitar, an instrument that only borrows the
    /// handle for its knobs. Its sound comes from gfpa_riff_render_fn.
    Riff,
    /// Not an effect either: a Chip instrument (native_audio/gf_chip.h), one
    /// channel of a sound chip. Same pool pattern as Riff (gfpa_chip.cpp).
    Chip,
    /// The graph of a user `.gfpd`, built by gfpa_graph.cpp.
    Graph
};

/// Opaque wrapper that holds one GFPA effect instance and its type tag.
///
/// The [insertCb] static method is used as the [GfpaInsertFn] callback;
/// it dispatches to the correct effect using the instance pointer as userdata.
struct GfpaDspInstance {
    GfpaEffectType type;

    /// When true, the insert callback copies input to output unchanged
    /// (the effect is bypassed).  Written from the Dart isolate via
    /// gfpa_dsp_set_bypass(); read on the audio thread in insertCb().
    std::atomic<bool> bypassed{false};

    /// The rate the effect is currently configured for. Only the audio
    /// thread changes it, via followStreamRate().
    float sampleRate = 48000.0f;

    /// Re-targets the effect when the stream's rate differs from its own.
    /// One float compare per block when nothing changed.
    void followStreamRate() {
        const float live = g_gfpa_sample_rate.load(std::memory_order_relaxed);
        if (live <= 0.0f || live == sampleRate) return;
        sampleRate = live;
        switch (type) {
            case GfpaEffectType::Reverb:     break;   // tuned in samples; no rate
            case GfpaEffectType::Delay:      delay->setSampleRate(live);      break;
            case GfpaEffectType::Wah:        wah->setSampleRate(live);        break;
            case GfpaEffectType::Eq:         eq->setSampleRate(live);         break;
            case GfpaEffectType::Compressor: compressor->setSampleRate(live); break;
            case GfpaEffectType::Chorus:     chorus->setSampleRate(live);     break;
            case GfpaEffectType::Harmonizer: harmonizer->setSampleRate(live); break;
            case GfpaEffectType::Autotune:   autotune->setSampleRate(live);   break;
            case GfpaEffectType::Amp:        amp->setSampleRate(live);        break;
            case GfpaEffectType::Vocoder:    vocoder->setSampleRate(live);    break;
            case GfpaEffectType::Riff:       break;   // the pool follows it
            case GfpaEffectType::Chip:       break;   // the pool follows it
            case GfpaEffectType::Graph:      break;   // its nodes follow it
        }
    }

    /// Untagged union — only the field matching [type] is valid.
    union {
        FreeverbEffect*   reverb;
        DelayEffect*      delay;
        WahEffect*        wah;
        EqEffect*         eq;
        CompressorEffect* compressor;
        ChorusEffect*     chorus;
        HarmonizerEffect* harmonizer;
        AutotuneEffect*   autotune;
        AmpEffect*        amp;
        VocoderEffect*    vocoder;
        int               riffSlot;   ///< Index in the Riff pool.
        int               chipSlot;   ///< Index in the Chip pool.
        GfpaGraph*        graph;      ///< A user `.gfpd` graph.
    };

    /// Static C-callable insert callback dispatched to the correct effect.
    ///
    /// If the instance is bypassed, the input is copied directly to the output
    /// with no DSP processing — zero latency, zero CPU cost.
    static void insertCb(const float* inL, const float* inR,
                         float* outL, float* outR,
                         int32_t frames, void* ud)
    {
        auto* inst = static_cast<GfpaDspInstance*>(ud);

        // Bypass: pass-through input unchanged.
        if (inst->bypassed.load(std::memory_order_relaxed)) {
            std::memcpy(outL, inL, sizeof(float) * static_cast<size_t>(frames));
            std::memcpy(outR, inR, sizeof(float) * static_cast<size_t>(frames));
            return;
        }

        inst->followStreamRate();

        switch (inst->type) {
            case GfpaEffectType::Reverb:
                inst->reverb->process(inL, inR, outL, outR, frames); break;
            case GfpaEffectType::Delay:
                inst->delay->process(inL, inR, outL, outR, frames);  break;
            case GfpaEffectType::Wah:
                inst->wah->process(inL, inR, outL, outR, frames);    break;
            case GfpaEffectType::Eq:
                inst->eq->process(inL, inR, outL, outR, frames);     break;
            case GfpaEffectType::Compressor:
                inst->compressor->process(inL, inR, outL, outR, frames); break;
            case GfpaEffectType::Chorus:
                inst->chorus->process(inL, inR, outL, outR, frames); break;
            case GfpaEffectType::Harmonizer:
                inst->harmonizer->process(inL, inR, outL, outR, frames); break;
            case GfpaEffectType::Autotune:
                inst->autotune->process(inL, inR, outL, outR, frames); break;
            case GfpaEffectType::Amp:
                inst->amp->process(inL, inR, outL, outR, frames); break;
            case GfpaEffectType::Vocoder:
                inst->vocoder->process(inL, inR, outL, outR, frames); break;
            case GfpaEffectType::Riff:
            case GfpaEffectType::Chip:
                // An instrument is never inserted on another source's path;
                // pass through rather than silence it if one ever is.
                std::memcpy(outL, inL, sizeof(float) * static_cast<size_t>(frames));
                std::memcpy(outR, inR, sizeof(float) * static_cast<size_t>(frames));
                break;
            case GfpaEffectType::Graph:
                gfpa_graph_run(inst->graph, inL, inR, outL, outR, frames); break;
        }
    }
};

// ── C API implementation ──────────────────────────────────────────────────────

/// Wraps a user `.gfpd` graph so the host handles it like a built-in effect.
/// See gfpa_graph.h.
GfpaDspHandle gfpa_dsp_wrap_graph(GfpaGraph* graph, float sampleRate) {
    auto* inst = new GfpaDspInstance();
    inst->type = GfpaEffectType::Graph;
    inst->graph = graph;
    inst->sampleRate = sampleRate;
    return static_cast<GfpaDspHandle>(inst);
}

extern "C" {

/// Create a native DSP instance for [pluginId].
/// Returns NULL if [pluginId] is not a recognised built-in effect.
GfpaDspHandle gfpa_dsp_create(const char* pluginId, int32_t sr, int32_t block) {
    auto* inst = new GfpaDspInstance();
    std::string id(pluginId);

    // Build at the stream's real rate when one is open; [sr] is only the
    // caller's guess for an effect created before any stream exists.
    const float live = g_gfpa_sample_rate.load(std::memory_order_relaxed);
    if (live > 0.0f) sr = static_cast<int32_t>(live);
    inst->sampleRate = static_cast<float>(sr);

    if (id == "com.grooveforge.reverb") {
        inst->type   = GfpaEffectType::Reverb;
        inst->reverb = new FreeverbEffect(block);
    } else if (id == "com.grooveforge.delay") {
        inst->type  = GfpaEffectType::Delay;
        inst->delay = new DelayEffect(static_cast<float>(sr), block);
    } else if (id == "com.grooveforge.wah") {
        inst->type = GfpaEffectType::Wah;
        inst->wah  = new WahEffect(static_cast<float>(sr), block);
    } else if (id == "com.grooveforge.eq") {
        inst->type = GfpaEffectType::Eq;
        inst->eq   = new EqEffect(static_cast<float>(sr));
    } else if (id == "com.grooveforge.compressor") {
        inst->type       = GfpaEffectType::Compressor;
        inst->compressor = new CompressorEffect(static_cast<float>(sr));
    } else if (id == "com.grooveforge.chorus") {
        inst->type   = GfpaEffectType::Chorus;
        inst->chorus = new ChorusEffect(static_cast<float>(sr), block);
    } else if (id == "com.grooveforge.audio_harmonizer") {
        inst->type       = GfpaEffectType::Harmonizer;
        inst->harmonizer = new HarmonizerEffect((float)sr, block);
    } else if (id == "com.grooveforge.autotune") {
        inst->type     = GfpaEffectType::Autotune;
        inst->autotune = new AutotuneEffect((float)sr, block);
    } else if (id == "com.grooveforge.amp") {
        inst->type = GfpaEffectType::Amp;
        inst->amp  = new AmpEffect((float)sr, block);
    } else if (id == "com.grooveforge.vocoder") {
        inst->type    = GfpaEffectType::Vocoder;
        inst->vocoder = new VocoderEffect((float)sr, block);
        if (!inst->vocoder->engine) {   // out of memory
            delete inst->vocoder;
            delete inst;
            return nullptr;
        }
    } else if (id == "com.grooveforge.riff") {
        inst->type = GfpaEffectType::Riff;
        inst->riffSlot = gfpa_riff_acquire((float)sr);
        if (inst->riffSlot < 0) {   // every guitar in the pool is taken
            delete inst;
            return nullptr;
        }
    } else if (id == "com.grooveforge.chip") {
        inst->type = GfpaEffectType::Chip;
        inst->chipSlot = gfpa_chip_acquire((float)sr);
        if (inst->chipSlot < 0) {   // every chip in the pool is taken
            delete inst;
            return nullptr;
        }
    } else {
        delete inst;
        return nullptr;
    }
    return static_cast<GfpaDspHandle>(inst);
}

/// Set a physical parameter value on a live DSP instance.
void gfpa_dsp_set_param(GfpaDspHandle handle, const char* paramId, double v) {
    auto* inst = static_cast<GfpaDspInstance*>(handle);
    float fv   = static_cast<float>(v);
    switch (inst->type) {
        case GfpaEffectType::Reverb:     inst->reverb->setParam(paramId, fv);     break;
        case GfpaEffectType::Delay:      inst->delay->setParam(paramId, fv);      break;
        case GfpaEffectType::Wah:        inst->wah->setParam(paramId, fv);        break;
        case GfpaEffectType::Eq:         inst->eq->setParam(paramId, fv);         break;
        case GfpaEffectType::Compressor: inst->compressor->setParam(paramId, fv); break;
        case GfpaEffectType::Chorus:     inst->chorus->setParam(paramId, fv);     break;
        case GfpaEffectType::Harmonizer: inst->harmonizer->setParam(paramId, fv); break;
        case GfpaEffectType::Autotune:   inst->autotune->setParam(paramId, fv);   break;
        case GfpaEffectType::Amp:        inst->amp->setParam(paramId, fv);        break;
        case GfpaEffectType::Vocoder:    inst->vocoder->setParam(paramId, fv);    break;
        case GfpaEffectType::Riff:       gfpa_riff_slot_set_param(inst->riffSlot, paramId, fv); break;
        case GfpaEffectType::Chip:       gfpa_chip_slot_set_param(inst->chipSlot, paramId, fv); break;
        case GfpaEffectType::Graph:      gfpa_graph_param(inst->graph, paramId, fv); break;
    }
}

/// Read a value an effect publishes for its panel, e.g. the note the
/// Autotune hears. NaN when the effect publishes nothing under [readoutId].
double gfpa_dsp_get_readout(GfpaDspHandle handle, const char* readoutId) {
    auto* inst = static_cast<GfpaDspInstance*>(handle);
    if (inst->type == GfpaEffectType::Autotune) {
        return inst->autotune->readout(readoutId);
    }
    return std::nan("");
}

/// Load a cabinet impulse response into the Amp. See gfpa_dsp.h.
int32_t gfpa_dsp_load_ir(GfpaDspHandle handle, const float* samples,
                         int32_t n, double sampleRate) {
    auto* inst = static_cast<GfpaDspInstance*>(handle);
    if (!inst || !samples || n <= 0) return -1;
    if (inst->type != GfpaEffectType::Amp) return -1;
    return inst->amp->loadIr(samples, n, sampleRate);
}

/// Remove the Amp's cabinet impulse response. See gfpa_dsp.h.
int32_t gfpa_dsp_clear_ir(GfpaDspHandle handle) {
    auto* inst = static_cast<GfpaDspInstance*>(handle);
    if (!inst || inst->type != GfpaEffectType::Amp) return -1;
    inst->amp->clearIr();
    return 0;
}

/// Set the bypass state of a DSP instance.
///
/// When [bypassed] is true, the insert callback copies input to output
/// unchanged (zero CPU cost, zero latency).  Thread-safe: may be called
/// from the Dart isolate while the audio thread runs.
void gfpa_dsp_set_bypass(GfpaDspHandle handle, bool bypassed) {
    auto* inst = static_cast<GfpaDspInstance*>(handle);
    inst->bypassed.store(bypassed, std::memory_order_relaxed);
    // An instrument has no input to pass through: bypassed, it goes quiet.
    if (inst->type == GfpaEffectType::Riff) gfpa_riff_slot_set_muted(inst->riffSlot, bypassed);
    if (inst->type == GfpaEffectType::Chip) gfpa_chip_slot_set_muted(inst->chipSlot, bypassed);
}

/// Return the static insert callback (shared by all instances — dispatch via userdata).
GfpaInsertFn gfpa_dsp_insert_fn(GfpaDspHandle /*handle*/) {
    return GfpaDspInstance::insertCb;
}

/// Return the userdata pointer (the instance itself).
void* gfpa_dsp_userdata(GfpaDspHandle handle) {
    return handle;
}

/// Free all resources associated with a DSP instance.
void gfpa_dsp_destroy(GfpaDspHandle handle) {
    auto* inst = static_cast<GfpaDspInstance*>(handle);
    switch (inst->type) {
        case GfpaEffectType::Reverb:     delete inst->reverb;     break;
        case GfpaEffectType::Delay:      delete inst->delay;      break;
        case GfpaEffectType::Wah:        delete inst->wah;        break;
        case GfpaEffectType::Eq:         delete inst->eq;         break;
        case GfpaEffectType::Compressor: delete inst->compressor; break;
        case GfpaEffectType::Chorus:     delete inst->chorus;     break;
        case GfpaEffectType::Harmonizer: delete inst->harmonizer; break;
        case GfpaEffectType::Autotune:   delete inst->autotune;   break;
        case GfpaEffectType::Amp:        delete inst->amp;        break;
        case GfpaEffectType::Vocoder:    delete inst->vocoder;    break;
        case GfpaEffectType::Riff:       gfpa_riff_release(inst->riffSlot); break;
        case GfpaEffectType::Chip:       gfpa_chip_release(inst->chipSlot); break;
        case GfpaEffectType::Graph:      gfpa_graph_free(inst->graph); break;
    }
    delete inst;
}

// ── Vocoder ──────────────────────────────────────────────────────────────────

/// The Vocoder behind [handle], or null when it is not one.
static VocoderEffect* vocoderOf(GfpaDspHandle handle) {
    auto* inst = static_cast<GfpaDspInstance*>(handle);
    return (inst && inst->type == GfpaEffectType::Vocoder) ? inst->vocoder : nullptr;
}

void gfpa_vocoder_note_on(GfpaDspHandle handle, int32_t note, int32_t velocity) {
    if (auto* v = vocoderOf(handle)) v->push(VocoderEffect::Event::NoteOn, note, velocity);
}

void gfpa_vocoder_note_off(GfpaDspHandle handle, int32_t note) {
    if (auto* v = vocoderOf(handle)) v->push(VocoderEffect::Event::NoteOff, note, 0);
}

void gfpa_vocoder_all_notes_off(GfpaDspHandle handle) {
    if (auto* v = vocoderOf(handle)) v->push(VocoderEffect::Event::AllOff, 0, 0);
}

void gfpa_vocoder_pitch_bend(GfpaDspHandle handle, int32_t raw) {
    if (auto* v = vocoderOf(handle)) v->push(VocoderEffect::Event::Bend, raw, 0);
}

void gfpa_vocoder_control_change(GfpaDspHandle handle, int32_t cc, int32_t value) {
    if (auto* v = vocoderOf(handle)) v->push(VocoderEffect::Event::Cc, cc, value);
}

void gfpa_vocoder_set_tuning(GfpaDspHandle handle, const double* cents) {
    if (auto* v = vocoderOf(handle)) v->setTuning(cents);
}

void gfpa_vocoder_set_mic_reader(GfpaDspHandle handle, intptr_t readerFn) {
    auto* v = vocoderOf(handle);
    if (!v) return;
    // The cursor is left as it is: a stale one is far behind the writer,
    // and the reader re-primes itself whenever it finds it so.
    v->micReader.store(reinterpret_cast<GfpaMicReadFn>(readerFn),
                       std::memory_order_release);
}

float gfpa_vocoder_take_input_peak(GfpaDspHandle handle) {
    auto* v = vocoderOf(handle);
    return v ? v->inPeak.exchange(0.0f) : 0.0f;
}

float gfpa_vocoder_take_output_peak(GfpaDspHandle handle) {
    auto* v = vocoderOf(handle);
    return v ? v->outPeak.exchange(0.0f) : 0.0f;
}

// ── Pool instruments: Riff guitar and Chip ───────────────────────────────────
//
// The gfpa_riff_* MIDI and render calls serve both pool instruments: each
// dispatches on the handle's type, so the host drives a Chip exactly as it
// drives a Riff.

/// The Riff pool slot behind [handle], or -1 when it is not a Riff.
static int riffSlotOf(GfpaDspHandle handle) {
    auto* inst = static_cast<GfpaDspInstance*>(handle);
    return (inst && inst->type == GfpaEffectType::Riff) ? inst->riffSlot : -1;
}

/// The Chip pool slot behind [handle], or -1 when it is not a Chip.
static int chipSlotOf(GfpaDspHandle handle) {
    auto* inst = static_cast<GfpaDspInstance*>(handle);
    return (inst && inst->type == GfpaEffectType::Chip) ? inst->chipSlot : -1;
}

void gfpa_riff_note_on(GfpaDspHandle handle, int32_t note, int32_t velocity) {
    gfpa_riff_slot_note_on(riffSlotOf(handle), note, velocity);
    gfpa_chip_slot_note_on(chipSlotOf(handle), note, velocity);
}

void gfpa_riff_note_off(GfpaDspHandle handle, int32_t note) {
    gfpa_riff_slot_note_off(riffSlotOf(handle), note);
    gfpa_chip_slot_note_off(chipSlotOf(handle), note);
}

void gfpa_riff_pitch_bend(GfpaDspHandle handle, double bend) {
    gfpa_riff_slot_pitch_bend(riffSlotOf(handle), static_cast<float>(bend));
    gfpa_chip_slot_pitch_bend(chipSlotOf(handle), static_cast<float>(bend));
}

void gfpa_riff_set_tuning(GfpaDspHandle handle, const double* cents) {
    gfpa_riff_slot_set_tuning(riffSlotOf(handle), cents);
    gfpa_chip_slot_set_tuning(chipSlotOf(handle), cents);
}

void gfpa_riff_control_change(GfpaDspHandle handle, int32_t cc, int32_t value) {
    gfpa_riff_slot_control_change(riffSlotOf(handle), cc, value);
    gfpa_chip_slot_control_change(chipSlotOf(handle), cc, value);
}

intptr_t gfpa_riff_render_fn(GfpaDspHandle handle) {
    void* fn = gfpa_riff_slot_render_fn(riffSlotOf(handle));
    if (!fn) fn = gfpa_chip_slot_render_fn(chipSlotOf(handle));
    return reinterpret_cast<intptr_t>(fn);
}

intptr_t gfpa_riff_bus_render_fn(GfpaDspHandle handle) {
    void* fn = gfpa_riff_slot_bus_render_fn(riffSlotOf(handle));
    if (!fn) fn = gfpa_chip_slot_bus_render_fn(chipSlotOf(handle));
    return reinterpret_cast<intptr_t>(fn);
}

int32_t gfpa_riff_load_noise_bank(const char* sf2Path) {
    return gfpa_riff_pool_load_noise_bank(sf2Path);
}

int32_t gfpa_riff_load_classical_bank(const char* sf2Path) {
    return gfpa_riff_pool_load_classical_bank(sf2Path);
}

} // extern "C"
