// ── MSVC compatibility shims ─────────────────────────────────────────────────
#ifdef _MSC_VER
  #define _USE_MATH_DEFINES          // M_PI from <math.h>
  #include <stdint.h>                // int64_t, etc. (not implicit in MSVC C mode)
  #include <intrin.h>
  // Map GCC __atomic builtins to MSVC intrinsics (32-bit atomics only here).
  #define __atomic_store_n(ptr, val, order) \
      _InterlockedExchange((volatile long*)(ptr), (long)(val))
  #define __atomic_load_n(ptr, order) \
      _InterlockedCompareExchange((volatile long*)(ptr), 0, 0)
  #define __ATOMIC_RELEASE 0
  #define __ATOMIC_ACQUIRE 0
#endif

#define MA_API static
#define MINIAUDIO_IMPLEMENTATION
#include "miniaudio.h"
#include <math.h>
#include <stdio.h>
#include <stdlib.h>   // calloc/free for the latency probe buffer
#include <stdbool.h>
#include <time.h>

#ifdef __ANDROID__
#include <aaudio/AAudio.h>
#include <android/log.h>
#define LOGE(...) __android_log_print(ANDROID_LOG_ERROR, "GrooveForgeAudio", __VA_ARGS__)
#define LOGI(...) __android_log_print(ANDROID_LOG_INFO, "GrooveForgeAudio", __VA_ARGS__)
#else
#define LOGE(...) printf(__VA_ARGS__)
#define LOGI(...) printf(__VA_ARGS__)
#endif

#include "gf_aec.h"
#include "gf_latency.h"
#include "gf_rehearsal.h"
#include "gf_timestretch.h"

// Defined further down, next to the rest of the latency probe.
static void gf_probe_playback_hook(float* pOut, int frames);
static void gf_probe_capture_hook(const float* pIn, int frames);
static void gf_reh_playback_hook(float* pOut, int frames);

#define SAMPLE_RATE 48000
#define CHANNELS 1

/// Peak of the raw microphone signal, for the Preferences input meter.
static float g_inputPeak = 0.0f;

static int g_selectedCaptureDeviceIndex = -1; // -1 means default
static int g_androidDeviceId = -1; // Specific Android Device ID for AAudio

/// Refuses to open the capture device while set (Android).
///
/// Set by Dart when the microphone the user explicitly chose has been
/// unplugged. Opening a capture stream on a device id that no longer exists
/// does not fail on Android: AAudio quietly opens the default input instead,
/// which after unplugging a USB mic is the phone's own microphone. Several
/// independent places start capture (Live Input, the vocoder, rehearsals, the
/// latency probe), so the refusal lives here where they all meet rather than
/// in each of them.
static volatile int g_captureBlocked = 0;
static int g_androidOutputDeviceId = -1; // Specific Android Output Device ID for AAudio

// --- Latency Debug State ---
static volatile int g_latencyDebugEnabled = 0;
// Monotonic timestamp (ns) of the start of the most recent callback
static volatile int64_t g_lastCallbackStartNs = 0;
// Most-recent measured period between consecutive callbacks (ns)
static volatile int64_t g_lastCallbackPeriodNs = 0;
// Accumulator for rolling average over ~1s
static int64_t g_periodAccumNs = 0;
static int g_periodCount = 0;
// Approximate number of callbacks per second (updated on each measurement)
static int g_callbacksPerSec = 1;
static int g_glitchCounter = 0;
static int g_engineUnhealthy = 0;



#ifdef _WIN32
static int64_t _get_monotonic_ns(void) {
    static LARGE_INTEGER freq = {0};
    if (freq.QuadPart == 0) QueryPerformanceFrequency(&freq);
    LARGE_INTEGER counter;
    QueryPerformanceCounter(&counter);
    return (int64_t)(counter.QuadPart * 1000000000LL / freq.QuadPart);
}
#else
static int64_t _get_monotonic_ns(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (int64_t)ts.tv_sec * 1000000000LL + ts.tv_nsec;
}
#endif

// Global state
static ma_context context;
static ma_device device;          // Playback-only (was duplex)
static bool isInitialized = false;

// --- Dedicated Mic Capture Ring Buffer ---
// A separate capture device feeds a ring buffer that the playback callback
// reads from. This decouples capture from the duplex clock-alignment overhead
// that was adding 300-400ms of delay on this Samsung device.
#define MIC_RING_FRAMES 8192   // ~170ms of headroom at 48kHz (power-of-2 for fast modulo)
#define MIC_RING_MASK   (MIC_RING_FRAMES - 1)
static float          g_micRing[MIC_RING_FRAMES];
// Written by mic capture callback, read by playback callback.
// Accessed from two threads — plain volatile is sufficient for a single-producer
// single-consumer ring on ARM (store-release / load-acquire semantics).
static volatile ma_uint32 g_micWriteCursor = 0;

static ma_device g_micDevice;     // Dedicated capture device
static bool g_micDeviceRunning = false;

// --- Dedicated Mic Capture Callback ---
// This fires on a dedicated high-priority capture thread (short period = 256 frames
// = 5.3ms). Samples are pushed to g_micRing so the playback callback always
// has access to the freshest mic data without duplex clock-alignment lag.
// Defined with the rest of the Live Input state further down; the capture
// callback needs them to drive the input meter. Tentative declarations rather
// than moving the definitions, so the Live Input section stays in one piece.
static volatile float g_liveInputGainLin;
static volatile float g_liveInputPeak;

/// Rehearsal take input source. Defined with the rehearsal routing section;
/// the capture callback needs it here to know whether the microphone still
/// feeds the take. See [gf_reh_set_input_source].
#define GF_REH_INPUT_MIC  0
#define GF_REH_INPUT_RACK 1
static volatile int g_rehInputSource;

/// Whether the rack's audio device renders the engine instead of this one.
/// Defined with the rehearsal routing section; see [gf_reh_set_host_routed].
static volatile int g_rehHostRouted;

void mic_capture_callback(ma_device* pDevice, void* pOutput, const void* pInput,
                          ma_uint32 frameCount)
{
    const float* pIn = (const float*)pInput;
    if (!pIn || frameCount == 0) return;

    gf_probe_capture_hook(pIn, (int)frameCount);
    // Only when the take is being recorded from the microphone. Recording
    // from the rack still leaves the mic open — the rack's own live input may
    // be using it — but what it hears must not reach the take twice.
    if (g_rehInputSource == GF_REH_INPUT_MIC) {
        gf_reh_feed_input(pIn, (int)frameCount);
    }

    ma_uint32 writePos = g_micWriteCursor;  // snapshot
    float peak = 0.0f;
    for (ma_uint32 i = 0; i < frameCount; i++) {
        const float s = pIn[i];
        g_micRing[(writePos + i) & MIC_RING_MASK] = s;
        const float a = s < 0.0f ? -s : s;
        if (a > peak) peak = a;
    }

    // Measure here rather than in live_input_render_block, which only runs
    // when something downstream is pulling the slot. With nothing cabled the
    // meter sat at zero and there was no way to check a microphone or set its
    // gain before patching — the module looked broken. Scaled by the same
    // input gain the render path applies, so the reading matches what the
    // cable would carry.
    const float scaled = peak * g_liveInputGainLin;
    if (scaled > g_liveInputPeak) g_liveInputPeak = scaled;
    // Publish the new write position (store-release on ARM)
    __atomic_store_n(&g_micWriteCursor, (writePos + frameCount) & MIC_RING_MASK,
                     __ATOMIC_RELEASE);

    // Raw VU peak for the Preferences input meter.
    if (peak > g_inputPeak) g_inputPeak = peak;
}

/// Playback callback of this library's own output device (desktop).
///
/// It renders nothing itself any more (the Vocoder moved into the rack as an
/// effect); it outputs silence and carries the latency probe's clicks and the
/// rehearsal engine's mix when the rack's device has not taken them over.
void data_callback(ma_device* pDevice, void* pOutput, const void* pInput, ma_uint32 frameCount) {
    (void)pDevice;
    (void)pInput;
    if (g_latencyDebugEnabled) {
        int64_t now = _get_monotonic_ns();
        if (g_lastCallbackStartNs != 0) {
            int64_t period = now - g_lastCallbackStartNs;
            g_lastCallbackPeriodNs = period;
            g_periodAccumNs += period;
            g_periodCount++;

            // --- Jitter/Glitch Detection ---
            double expectedMs = (double)frameCount / SAMPLE_RATE * 1000.0;
            double actualMs = (double)period / 1e6;
            if (actualMs > expectedMs * 1.5) {
                g_glitchCounter++;
                if (g_glitchCounter > 10) g_engineUnhealthy = 1;
            } else if (g_glitchCounter > 0) {
                g_glitchCounter--;
                if (g_glitchCounter == 0) g_engineUnhealthy = 0;
            }

            double periodSec = (double)frameCount / SAMPLE_RATE;
            int cbPerSec = (int)(1.0 / periodSec + 0.5);
            if (cbPerSec < 1) cbPerSec = 1;
            g_callbacksPerSec = cbPerSec;

            if (g_periodCount >= cbPerSec) {
                g_periodAccumNs = 0;
                g_periodCount = 0;
            }
        }
        g_lastCallbackStartNs = now;
    }

    float* pOut = (float*)pOutput;
    if (pOut) memset(pOut, 0, frameCount * sizeof(float));

    // Skipped once the rack's audio device has taken these over — see
    // [gf_reh_set_host_routed]. Rendering them here as well would play
    // everything twice, out of phase, on two different devices.
    if (!g_rehHostRouted) {
        gf_probe_playback_hook(pOut, (int)frameCount);
        gf_reh_playback_hook(pOut, (int)frameCount);
    }
}

#ifdef _WIN32
  #define EXPORT __declspec(dllexport)
#else
  #define EXPORT __attribute__((visibility("default"))) __attribute__((used))
#endif


// ─── Overdub latency probe ───────────────────────────────────────────────────
//
// Measures the round trip through the app's *own* devices, which is the only
// configuration whose answer is usable: the grid lives on the playback clock,
// takes arrive on the capture clock, and the number that maps one to the other
// depends on how those two devices were opened. Measuring in a separate tool
// would answer a different question.
//
// Threading: the two hooks run on the audio threads and only append or mix —
// no allocation, no locks, no analysis. The correlation is hundreds of
// millions of operations and runs in gf_probe_poll() on the caller's thread.

/// Free-running frame counters, advanced by every callback whether a probe is
/// in flight or not. They have to run continuously, because the offset between
/// them is sampled from a third thread at the moment a run starts.
static volatile long long g_probePlayFrame = 0;
static volatile long long g_probeCapFrame  = 0;

/// Frame counter and monotonic timestamp latched at the top of each callback.
///
/// The counters alone are not comparable: each counts frames since *its own*
/// device started, and the two devices start at different moments — the output
/// bus may have been running for seconds before the microphone is opened.
/// Subtracting them then gives a difference of seconds rather than the
/// milliseconds of genuine skew, and the correlator searches in the wrong place
/// and finds nothing.
///
/// Pairing each counter with a timestamp makes them comparable: both can be
/// projected forward to a common instant, which is all the search window needs.
static volatile long long g_probePlayFrameAtT = 0;
static volatile long long g_probePlayT = 0;
static volatile long long g_probeCapFrameAtT = 0;
static volatile long long g_probeCapT = 0;

/// 0 idle, 1 running, 2 result ready, 3 failed.
static volatile int g_probeState = 0;
/// Set by the audio thread when the run has played out; consumed by poll().
static volatile int g_probeCaptureDone = 0;

static float*  g_probeChirp = NULL;
static float*  g_probeBuf = NULL;         // capture, from g_probeCapBase
static int     g_probeBufCapacity = 0;
static volatile int g_probeBufUsed = 0;
static gf_lat_emitter g_probeEm;
static long long g_probePlayBase = 0;
static long long g_probeCapBase = 0;
static gf_lat_result g_probeResult;
static float g_probeSkewMs = 0.0f;
static volatile float g_probeInPeak = 0.0f;

/// Mixes the chirp train into the playback block. Called at the end of
/// data_callback, after the rack has rendered, so the measurement sits on top
/// of whatever else is playing exactly as it would in a real session.
static void gf_probe_playback_hook(float* pOut, int frames) {
    const long long at = g_probePlayFrame;
    g_probePlayFrame = at + frames;
    g_probePlayFrameAtT = at;
    g_probePlayT = _get_monotonic_ns();
    if (g_probeState != 1 || !pOut) return;

    const int runFrames = gf_lat_run_frames(SAMPLE_RATE);
    const int tail = gf_lat_ms_to_frames(GF_LAT_MAX_ROUND_TRIP_MS, SAMPLE_RATE)
                   + SAMPLE_RATE / 5;
    gf_lat_emitter_render(&g_probeEm, pOut, frames, at - g_probePlayBase);
    if (at - g_probePlayBase > (long long)(runFrames + tail)) {
        g_probeCaptureDone = 1;
    }
}

/// Appends the capture block to the probe buffer. Called from the capture
/// device's callback.
static void gf_probe_capture_hook(const float* pIn, int frames) {
    const long long at = g_probeCapFrame;
    g_probeCapFrame = at + frames;
    g_probeCapFrameAtT = at;
    g_probeCapT = _get_monotonic_ns();
    if (g_probeState != 1 || !pIn) return;

    const long long idx = at - g_probeCapBase;
    if (idx < 0 || idx + frames > (long long)g_probeBufCapacity) return;
    float peak = g_probeInPeak;
    for (int i = 0; i < frames; i++) {
        const float v = pIn[i];
        g_probeBuf[idx + i] = v;
        const float a = v < 0.0f ? -v : v;
        if (a > peak) peak = a;
    }
    g_probeInPeak = peak;
    if (idx + frames > (long long)g_probeBufUsed) g_probeBufUsed = (int)(idx + frames);
}

/// Starts a measurement. Allocates on the calling thread — never on audio.
/// Returns 0 on success, negative on failure.
/// Renders a take at a different tempo. See gf_timestretch.h.
///
/// Exported separately from the engine because it is not an engine operation:
/// it writes a file, takes as long as it takes, and must never be called from
/// anywhere near the audio thread.
EXPORT int64_t gf_reh_get_take_offset(void) {
    return gf_reh_take_offset();
}

EXPORT void gf_reh_set_form_end(int64_t frames) {
    gf_reh_set_min_end(frames);
}

EXPORT int gf_ts_render(const char* in_path, const char* out_path, float ratio) {
    return gf_ts_render_file(in_path, out_path, ratio);
}

/// Removes the phone's own speaker out of a recorded take.
///
/// [mic_path] is the take, [ref_path] the copy of what the speaker was playing
/// while it was recorded, and [out_path] receives the cleaned version. The
/// take is left untouched, so the result can be compared against it and
/// thrown away.
///
/// [expected_delay] is this route's measured round trip in frames, the same
/// figure the take was compensated by — pass it whenever it is known, or -1.
/// Without it the canceller has to find the delay in the audio, which a
/// player only a few dB above the bleed is enough to prevent.
///
/// Like gf_ts_render it writes a file and takes as long as it takes: call it
/// from a background isolate, never from anywhere near the audio thread.
///
/// Returns 0 on success or a negative gf_aec_result. The amount of energy
/// removed, in dB, is written to [reduction_db] when that is non-NULL — zero
/// means the take had no speaker bleed in it and was copied through unchanged.
EXPORT int gf_aec_render(const char* mic_path, const char* ref_path,
                         const char* out_path, int expected_delay,
                         float* reduction_db) {
    return gf_aec_render_file(mic_path, ref_path, out_path, expected_delay,
                              reduction_db);
}

EXPORT int gf_probe_start(void) {
    if (g_probeState == 1) return -1;          // already running

    const int runFrames = gf_lat_run_frames(SAMPLE_RATE);
    const int need = runFrames
                   + gf_lat_ms_to_frames(GF_LAT_MAX_ROUND_TRIP_MS, SAMPLE_RATE)
                   + SAMPLE_RATE;
    if (!g_probeBuf || g_probeBufCapacity < need) {
        free(g_probeBuf);
        g_probeBuf = (float*)calloc((size_t)need, sizeof(float));
        if (!g_probeBuf) { g_probeBufCapacity = 0; return -2; }
        g_probeBufCapacity = need;
    }
    if (!g_probeChirp) {
        g_probeChirp = (float*)calloc((size_t)gf_lat_chirp_frames(SAMPLE_RATE),
                                      sizeof(float));
        if (!g_probeChirp) return -3;
        gf_lat_generate_chirp(g_probeChirp, SAMPLE_RATE);
    }
    gf_lat_emitter_init(&g_probeEm, g_probeChirp, SAMPLE_RATE);

    // Project both counters to one instant, a tenth of a second from now, using
    // the timestamp latched with each. Reading the raw counters instead would
    // compare "frames since the output bus started" against "frames since the
    // microphone opened" — two different origins, differing by however long the
    // user had the app open before the mic was needed.
    //
    // Only the search window depends on this, and that window is half a second
    // wide, so a few milliseconds of callback jitter here is harmless. The
    // sample-accurate answer comes from the correlation.
    // A device that has not delivered a callback yet has no timestamp to
    // project from, and projecting against zero puts the base ~38000 seconds
    // into the future — the capture never reaches it and the run reports
    // silence. Refuse instead, so the caller can wait and retry.
    if (g_probePlayT == 0 || g_probeCapT == 0) return -4;

    const long long now = _get_monotonic_ns();
    const double lead = (double)SAMPLE_RATE / 10.0;
    const double playNow = (double)g_probePlayFrameAtT
        + (double)(now - g_probePlayT) * 1e-9 * (double)SAMPLE_RATE;
    const double capNow = (double)g_probeCapFrameAtT
        + (double)(now - g_probeCapT) * 1e-9 * (double)SAMPLE_RATE;

    g_probePlayBase = (long long)(playNow + lead);
    g_probeCapBase = (long long)(capNow + lead);
    if (g_probeCapBase < 0) g_probeCapBase = 0;
    g_probeSkewMs = 1000.0f * (float)(g_probeCapBase - g_probePlayBase)
                  / (float)SAMPLE_RATE;

    g_probeBufUsed = 0;
    g_probeInPeak = 0.0f;
    g_probeCaptureDone = 0;
    g_probeState = 1;
    LOGI("[probe] start playNow=%.0f capNow=%.0f playBase=%lld capBase=%lld "
         "skew=%.1fms playT_age=%.1fms capT_age=%.1fms",
         playNow, capNow, (long long)g_probePlayBase, (long long)g_probeCapBase,
         (double)g_probeSkewMs,
         (double)(now - g_probePlayT) / 1e6, (double)(now - g_probeCapT) / 1e6);
    return 0;
}

/// Polls the run. Returns the state; when it reaches 2 the getters below are
/// valid. The correlation happens here, on the caller's thread.
EXPORT int gf_probe_poll(void) {
    if (g_probeState != 1 || !g_probeCaptureDone) return g_probeState;

    g_probeState = 3;  // pessimistic until the analysis says otherwise
    if (g_probeInPeak < 1e-4f) {
        LOGI("[probe] poll silent: bufUsed=%d capFrame=%lld capBase=%lld",
             g_probeBufUsed, (long long)g_probeCapFrame,
             (long long)g_probeCapBase);
        return g_probeState;
    }

    // Origin zero, not the skew. g_probePlayBase and g_probeCapBase name the
    // same instant on their two clocks, the emitter counts from playBase and
    // the capture buffer is indexed from capBase — so the two axes already
    // share an origin. Passing the skew here would shift the search by the
    // whole difference between the devices' start times (4.3 s on this phone),
    // sending it past the end of the buffer to find nothing.
    if (gf_lat_analyse_run(&g_probeEm, g_probeBuf, g_probeBufUsed,
                           0,
                           SAMPLE_RATE, &g_probeResult)) {
        g_probeState = 2;
    }
    LOGI("[probe] poll state=%d bufUsed=%d peak=%.4f shots=%d median=%d "
         "(%.2fms) conf=%.1f",
         g_probeState, g_probeBufUsed, (double)g_probeInPeak,
         g_probeResult.shots_found, g_probeResult.median_frames,
         (double)g_probeResult.median_ms, (double)g_probeResult.min_confidence);
    return g_probeState;
}

/// Bus-source render for the Android output path.
///
/// Android never opens the miniaudio playback device — `start_audio_capture`
/// logs "PLAYBACK device: skipped (Android uses Oboe bus)" and output goes
/// through Oboe in libnative-lib.so instead. So on Android the chirp has to be
/// emitted from here, registered as an ordinary bus source, rather than from
/// data_callback.
///
/// The bus pre-zeroes outL and outR, so this writes rather than accumulates.
/// Matches the AudioSourceRenderFn signature expected by
/// oboe_stream_add_source().
EXPORT void gf_probe_bus_render(float* outL, float* outR, int frames,
                                void* userdata) {
    (void)userdata;
    if (!outL || frames <= 0) return;
    gf_probe_playback_hook(outL, frames);
    // The measurement is mono; both ears get the same sweep so it reaches the
    // microphone at full level whichever speaker the device routes to.
    if (outR) {
        for (int i = 0; i < frames; i++) outR[i] = outL[i];
    }
}

/// Address of [gf_probe_bus_render], for oboe_stream_add_source().
EXPORT intptr_t gf_probe_bus_render_fn_addr(void) {
    return (intptr_t)&gf_probe_bus_render;
}

EXPORT void  gf_probe_cancel(void)          { g_probeState = 0; }
EXPORT float gf_probe_round_trip_ms(void)   { return g_probeResult.median_ms; }
EXPORT int   gf_probe_round_trip_frames(void){ return g_probeResult.median_frames; }
EXPORT float gf_probe_jitter_ms(void)       { return g_probeResult.jitter_ms; }
EXPORT float gf_probe_confidence(void)      { return g_probeResult.min_confidence; }
EXPORT int   gf_probe_shots_found(void)     { return g_probeResult.shots_found; }
EXPORT float gf_probe_drift_ppm(void)       { return g_probeResult.drift_ppm; }
EXPORT float gf_probe_skew_ms(void)         { return g_probeSkewMs; }
EXPORT float gf_probe_input_peak(void)      { return g_probeInPeak; }


// ─── Rehearsal engine routing ────────────────────────────────────────────────
//
// The engine itself lives in gf_rehearsal.c; this is only the plumbing that
// gets its mix to the speakers and the microphone into it. It mirrors the
// latency probe: on desktop the miniaudio playback callback mixes it in, on
// Android it registers as an Oboe bus source, because Android never opens the
// miniaudio playback device at all.

/// Set while the rehearsal screen wants audio. Keeps the render out of the
/// callback entirely the rest of the time, so the rack pays nothing for a
/// feature it is not using.
static volatile int g_rehActive = 0;

/// Whether the rack's audio device is rendering the engine instead of this
/// library's own playback device. See [gf_reh_set_host_routed].
static volatile int g_rehHostRouted = 0;

/// Where the take being recorded gets its audio from.
///
/// The microphone is the default and the only thing that works everywhere.
/// The rack is the alternative on Android: a keyboard, a soundfont, a VST or
/// anything else in the rack is recorded straight from the mix instead of
/// being played into the room and picked up again. Nothing acoustic happens,
/// so there is no round trip to compensate and nothing for the room to add.
static volatile int g_rehInputSource = GF_REH_INPUT_MIC;

/// Chooses between the microphone and the rack for the next take.
///
/// Takes effect on the next block; changing it mid-take would splice two
/// different sources into one recording, which the UI does not allow.
EXPORT void gf_reh_set_input_source(int source) {
    g_rehInputSource = (source == GF_REH_INPUT_RACK) ? GF_REH_INPUT_RACK
                                                     : GF_REH_INPUT_MIC;
}

/// Which source the next take will be recorded from.
EXPORT int gf_reh_input_source(void) { return g_rehInputSource; }

/// Receives the rack's output from the Oboe bus — see oboe_stream_set_rack_tap.
///
/// Audio-thread safe, and deliberately the same shape as the microphone path:
/// both end in [gf_reh_feed_input], so a take does not know or care which one
/// it came from. Guarded by the source flag rather than by installing and
/// removing the tap alone, so a block already in flight when the player
/// switches back to the microphone cannot land in the take.
EXPORT void gf_reh_rack_tap(const float* mono, int frames) {
    if (g_rehInputSource != GF_REH_INPUT_RACK) return;
    gf_reh_feed_input(mono, frames);
}

/// Address of [gf_reh_rack_tap], for oboe_stream_set_rack_tap().
///
/// Handed across as a number for the same reason the render callbacks are:
/// the bus lives in libnative-lib.so and the engine in libaudio_input.so, and
/// neither links the other.
EXPORT intptr_t gf_reh_rack_tap_fn_addr(void) {
    return (intptr_t)&gf_reh_rack_tap;
}

/// Receives the finished output mix from the Oboe bus — see
/// oboe_stream_set_output_tap.
///
/// Audio-thread safe. Unguarded, unlike the rack tap: the engine itself
/// decides whether a reference is being written, and a block arriving when
/// none is costs one branch in [gf_reh_feed_reference].
EXPORT void gf_reh_reference_tap(const float* mono, int frames) {
    gf_reh_feed_reference(mono, frames);
}

/// Address of [gf_reh_reference_tap], for oboe_stream_set_output_tap().
///
/// Handed across as a number for the same reason as the rack tap's.
EXPORT intptr_t gf_reh_reference_tap_fn_addr(void) {
    return (intptr_t)&gf_reh_reference_tap;
}

/// Asks the next take to save a copy of what the speaker played, to [path].
///
/// Pass NULL or an empty string for no reference, which is the default. See
/// gf_reh_set_reference_path for what the file is and why both it and the
/// take drop the same compensation from their front.
EXPORT void gf_reh_set_reference(const char* path) {
    gf_reh_set_reference_path(path);
}

/// Frames written to the last take's reference, and how many were lost to the
/// worker falling behind. A non-zero drop count means the reference no longer
/// lines up with the take after that point.
EXPORT int64_t gf_reh_reference_written(void) {
    return gf_reh_reference_frames();
}

EXPORT int64_t gf_reh_reference_lost(void) {
    return gf_reh_reference_dropped();
}

/// Scratch for the engine's mono mix. Static rather than stack-allocated
/// because the audio callback must not grow its stack, and sized to the
/// largest block either platform delivers.
#define GF_REH_MAX_BLOCK 4096
static float g_rehMixL[GF_REH_MAX_BLOCK];
static float g_rehMixR[GF_REH_MAX_BLOCK];

/// Starts the engine and routes audio to it. Idempotent.
EXPORT int gf_reh_ffi_activate(void) {
    const int rc = gf_reh_create(SAMPLE_RATE);
    if (rc != 0) return rc;
    g_rehActive = 1;
    return 0;
}

/// Stops routing. The engine keeps its tracks, so re-activating is cheap.
EXPORT void gf_reh_ffi_deactivate(void) {
    g_rehActive = 0;
}

/// Mixes the rehearsal engine into a playback block. Called from
/// data_callback on desktop and from the bus render on Android.
static void gf_reh_playback_hook(float* pOut, int frames) {
    if (!g_rehActive || !pOut || frames <= 0) return;
    int done = 0;
    while (done < frames) {
        const int n = (frames - done) > GF_REH_MAX_BLOCK
                    ? GF_REH_MAX_BLOCK : (frames - done);
        gf_reh_render(g_rehMixL, g_rehMixR, n);
        for (int i = 0; i < n; i++) pOut[done + i] += g_rehMixL[i];
        done += n;
    }
}

// ─── Desktop: rendering through the rack's audio device ─────────────────────
//
// The engine used to play through this library's own output device, which was
// simply the one already open for the keyboard synth and the vocoder. It cost
// nothing to hook into and it worked — but it is a *second* device, with its
// own clock and its own callback, running alongside the one the rack uses
// (JACK on Linux, CoreAudio or WASAPI elsewhere). Two clocks with no fixed
// offset between them is what made recording a take from the rack impossible
// anywhere but Android, where both already shared one callback.
//
// Rendering the engine from the rack's device instead puts every platform in
// Android's position: the block the rack produces and the block the engine
// records are the same instant, so a take needs no compensation and no
// guesswork. The old path stays as the fallback for a device that never
// starts — on Linux that means no JACK server, where the rack would not work
// either, but a rehearsal still should.

/// Renders the engine and the latency probe into one mono block.
///
/// Both live on the *monitor* bus rather than in the rack's mix: they are
/// heard but never recorded, which is what stops a take swallowing the
/// metronome, the imported recording and the rest of the band.
///
/// Writes rather than accumulates — the buffer is scratch handed over without
/// clearing.
static void gf_reh_monitor_mono(float* out, int frames) {
    memset(out, 0, sizeof(float) * (size_t)frames);
    gf_probe_playback_hook(out, frames);
    gf_reh_playback_hook(out, frames);
}

/// Monitor render for the desktop host. Mono, copied to both channels.
EXPORT void gf_reh_host_render(float* outL, float* outR, int frames) {
    if (!outL || frames <= 0) return;
    gf_reh_monitor_mono(outL, frames);
    if (outR) memcpy(outR, outL, sizeof(float) * (size_t)frames);
}

/// Address of [gf_reh_host_render], for dvh_set_monitor_render().
EXPORT intptr_t gf_reh_host_render_fn_addr(void) {
    return (intptr_t)&gf_reh_host_render;
}

/// The same thing for Android's Oboe bus, which passes a userdata pointer.
///
/// Two entry points rather than one because the two hosts disagree by exactly
/// one unused argument, and calling a function through the wrong signature is
/// not something to be clever about on the audio thread.
EXPORT void gf_reh_monitor_render(float* outL, float* outR, int frames,
                                  void* userdata) {
    (void)userdata;
    if (!outL || frames <= 0) return;
    gf_reh_monitor_mono(outL, frames);
    if (outR) memcpy(outR, outL, sizeof(float) * (size_t)frames);
}

/// Address of [gf_reh_monitor_render], for oboe_stream_set_monitor_source().
EXPORT intptr_t gf_reh_monitor_render_fn_addr(void) {
    return (intptr_t)&gf_reh_monitor_render;
}

/// Tells the engine the rack's device is rendering it now.
///
/// Stops this library's own playback callback from rendering it as well.
EXPORT void gf_reh_set_host_routed(int routed) {
    g_rehHostRouted = routed ? 1 : 0;
}

// ── Direct microphone reader (for the Vocoder module) ────────────────────────
//
// The Vocoder module is an insert effect in the rack (gfpa_dsp.cpp). When the
// Live Input is cabled into it, it reads the voice through this function
// rather than through the Live Input's output, which trails the microphone by
// LIVE_INPUT_PREBUFFER (~64 ms) — too late to play a vocoder with.

/// How far behind the writer a contiguous reader starts, in frames.
///
/// A phase vocoder (the Vocoder's Harmony mode) needs a continuous stream,
/// while the mic arrives in bursts on its own clock. Four 256-frame bursts
/// absorb that, at ~21 ms; this is the value the vocoder always used.
#define GF_MIC_CONTIGUOUS_PREBUFFER 1024u

/// Reads [frames] mic samples into [dst]. See GfpaMicReadFn in gfpa_dsp.h.
///
/// Not contiguous: the freshest [frames] samples, which may skip or repeat a
/// few between blocks — harmless for a modulator, and the lowest latency
/// there is. Contiguous: every sample exactly once, from a cursor kept in
/// [state] ({cursor, primed}), re-primed when it falls too far behind.
EXPORT int gf_mic_read(float* dst, int frames, int contiguous, uint32_t* state) {
    if (!dst || frames <= 0 || frames > MIC_RING_FRAMES / 2) return 0;
    const ma_uint32 writePos = __atomic_load_n(&g_micWriteCursor, __ATOMIC_ACQUIRE);

    ma_uint32 start;
    if (!contiguous || !state) {
        start = (writePos - (ma_uint32)frames) & MIC_RING_MASK;
    } else {
        if (!state[1]) {
            state[0] = (writePos - GF_MIC_CONTIGUOUS_PREBUFFER) & MIC_RING_MASK;
            state[1] = 1;
        }
        ma_uint32 available = (writePos - state[0]) & MIC_RING_MASK;
        // The writer lapped us (capture restart, a stale cursor): start again.
        if (available > (MIC_RING_FRAMES * 3u / 4u)) {
            state[0] = (writePos - GF_MIC_CONTIGUOUS_PREBUFFER) & MIC_RING_MASK;
            available = GF_MIC_CONTIGUOUS_PREBUFFER;
        }
        if (available < (ma_uint32)frames) return 0;
        start = state[0];
        state[0] = (start + (ma_uint32)frames) & MIC_RING_MASK;
    }

    for (int i = 0; i < frames; ++i) {
        dst[i] = g_micRing[(start + (ma_uint32)i) & MIC_RING_MASK];
    }
    return 1;
}

/// [gf_mic_read]'s address, handed to the Vocoder (gfpa_vocoder_set_mic_reader).
EXPORT intptr_t gf_mic_read_fn_addr(void) {
    return (intptr_t)(void*)gf_mic_read;
}

// ── Live Input Source ─────────────────────────────────────────────────────────
//
// Pure passthrough source: reads mono mic samples from the capture ring
// buffer `g_micRing` (filled by `mic_capture_callback`), applies a user-
// supplied input gain, and writes the result duplicated to both L and R
// of the caller's output buffer. No DSP, no extra buffering beyond the
// capture device latency.
//
// The underlying capture device must already be running — i.e. someone
// (usually Dart at Live Input slot attach time) must have called
// `start_audio_capture()` first. Starting capture is out of scope for
// this source because the capture is shared (rehearsals, the Vocoder's
// direct mic read) and is lifecycle-managed from Dart.
//
// Called from the JACK audio thread via the dart_vst_host render-function
// routing, like the theremin's render block. Allocation-free,
// lock-free, single atomic read on `g_micWriteCursor`.

static volatile float    g_liveInputGainLin    = 1.0f;  // linear, 0.0 = mute
static volatile int      g_liveInputMonitorMute = 1;    // 1 = local monitor muted
static volatile float    g_liveInputPeak       = 0.0f;  // for UI meter (decays)

/// Silences what Live Input feeds the rack, without touching the meter.
///
/// Set by Dart's feedback guard when the capture path is the phone's own
/// microphone and the output is the phone's own speaker: at any useful gain
/// the two a few centimetres apart howl within a second. The mic keeps being
/// read, so the meter still shows the input and nothing has to re-prime when
/// the guard lifts.
static volatile int      g_liveInputFeedbackMute = 0;

// Independent read cursor into g_micRing maintained by the live-input
// reader. Critical on Android, where mic_capture_callback delivers samples
// in 1536-frame bursts every 32 ms while the Oboe output callback pulls
// tiny 96-frame blocks every 2 ms. A naive "writePos - frames - 256"
// sample-and-holds between bursts and jumps on each burst, producing
// severe zipper/aliasing artifacts in any downstream effect.
//
// The read cursor advances monotonically by `frames` on every pull so the
// reader consumes each sample exactly once. It is primed to trail the
// writer by LIVE_INPUT_PREBUFFER frames so we never underrun between
// bursts. Access is single-threaded (the reader is always called from the
// same audio thread), so no atomics are needed.
#define LIVE_INPUT_PREBUFFER 3072u   // ~64 ms @ 48 kHz — > 1 Android mic burst

static ma_uint32 g_liveInputReadCursor = 0;
static int       g_liveInputReadPrimed = 0;

/// Sets the input gain in dB. Clamped to ±48 dB as a safety rail.
/// Called from Dart when the user drags the gain slider in the slot UI.
EXPORT void live_input_set_gain_db(float gainDb) {
    if (gainDb >  48.0f) gainDb =  48.0f;
    if (gainDb < -48.0f) gainDb = -48.0f;
    g_liveInputGainLin = powf(10.0f, gainDb / 20.0f);
}

/// Toggles the local direct-monitor mute. Reserved for a future direct
/// monitor path — the cable-routed output is never affected, so the
/// user can always hear the signal through a connected effect chain.
EXPORT void live_input_set_monitor_mute(int muted) {
    g_liveInputMonitorMute = muted ? 1 : 0;
}

/// Returns the rolling peak level of the most recent render block in
/// linear amplitude (0.0–~1.0). Decays each time it is read so the UI
/// meter falls off smoothly without needing a separate envelope tracker.
EXPORT float get_live_input_peak() {
    float p = g_liveInputPeak;
    g_liveInputPeak = p * 0.85f;  // visual decay per poll (~30 Hz)
    return p;
}

/// RT render callback: produces stereo samples from the mic ring buffer.
///
/// Signature matches DvhRenderFn: `void(float* outL, float* outR, int32_t frames)`.
///
/// Uses [g_liveInputReadCursor] — a reader-side cursor that advances
/// monotonically by `frames` each call — so each mic sample is consumed
/// exactly once even when the producer delivers samples in large bursts
/// (Android: 1536 frames every 32 ms). Falls back to silence on underrun
/// and re-primes the cursor on massive lag (e.g. capture restarted).
EXPORT void live_input_render_block(float* outL, float* outR, int frames) {
    const float gain = g_liveInputGainLin;

    ma_uint32 writePos = __atomic_load_n(&g_micWriteCursor, __ATOMIC_ACQUIRE);

    // First call after startup (or after a prime-reset below): place the
    // read cursor LIVE_INPUT_PREBUFFER samples behind the writer so there
    // is always a full mic burst in flight between writer and reader.
    if (!g_liveInputReadPrimed) {
        g_liveInputReadCursor =
            (writePos - LIVE_INPUT_PREBUFFER) & MIC_RING_MASK;
        g_liveInputReadPrimed = 1;
    }

    // Samples available between the reader and the writer, modulo the
    // ring. `(writePos - readCursor) & MASK` gives the correct distance
    // because the writer is always monotonically ahead (or equal) modulo
    // the ring size.
    ma_uint32 available =
        (writePos - g_liveInputReadCursor) & MIC_RING_MASK;

    // Catch-up: if the reader has fallen more than 3/4 of the ring
    // behind, the producer clearly wrapped past us (capture restart,
    // xrun, cold start). Re-prime to keep latency bounded.
    if (available > (MIC_RING_FRAMES * 3u / 4u)) {
        g_liveInputReadCursor =
            (writePos - LIVE_INPUT_PREBUFFER) & MIC_RING_MASK;
        available = LIVE_INPUT_PREBUFFER;
    }

    // Underrun: not enough produced samples for this pull. Emit silence
    // and leave the cursor where it is — the next pull will try again.
    if (available < (ma_uint32)frames) {
        for (int i = 0; i < frames; i++) {
            outL[i] = 0.0f;
            outR[i] = 0.0f;
        }
        return;
    }

    ma_uint32 readStart = g_liveInputReadCursor;
    float peak = 0.0f;  // fresh peak per block so the meter reflects NOW
    for (int i = 0; i < frames; i++) {
        float s = g_micRing[(readStart + (ma_uint32)i) & MIC_RING_MASK] * gain;
        float abs_s = s < 0.0f ? -s : s;
        if (abs_s > peak) peak = abs_s;
        outL[i] = s;
        outR[i] = s;  // mono duplicated — Session 2 scope
    }
    g_liveInputReadCursor = (readStart + (ma_uint32)frames) & MIC_RING_MASK;
    if (peak > g_liveInputPeak) g_liveInputPeak = peak;

    // Feedback guard: the samples were consumed (so the cursor stays in step
    // with the writer) but nothing reaches the rack.
    if (g_liveInputFeedbackMute) {
        for (int i = 0; i < frames; i++) {
            outL[i] = 0.0f;
            outR[i] = 0.0f;
        }
    }
}

/// Mutes (1) or unmutes (0) Live Input's contribution to the rack, see
/// [g_liveInputFeedbackMute]. The level meter is unaffected.
EXPORT void live_input_set_feedback_mute(int muted) {
    g_liveInputFeedbackMute = muted ? 1 : 0;
}

/// Blocks (1) or allows (0) opening the capture device, see [g_captureBlocked].
/// Blocking does not stop a running capture; Dart stops it separately.
EXPORT void audio_input_set_capture_blocked(int blocked) {
    g_captureBlocked = blocked ? 1 : 0;
}

/// The Android audio device the running capture stream is actually routed
/// to, as an AudioDeviceInfo id, or -1 when capture is not running or the
/// backend is not AAudio.
///
/// This is the real route, not the requested one: with "default" selected it
/// changes when a USB mic is unplugged, which is exactly what the feedback
/// guard has to notice.
EXPORT int audio_input_get_capture_device_id(void) {
#ifdef __ANDROID__
    if (!g_micDeviceRunning) return -1;
    if (ma_device_get_state(&g_micDevice) != ma_device_state_started) return -1;
    if (g_micDevice.pContext == NULL ||
        g_micDevice.pContext->backend != ma_backend_aaudio) {
        return -1;
    }
    AAudioStream* stream = (AAudioStream*)g_micDevice.aaudio.pStreamCapture;
    if (stream == NULL) return -1;
    return AAudioStream_getDeviceId(stream);
#else
    return -1;
#endif
}

/// AAudio-bus render wrapper for the Live Input Source.
///
/// Matches the AudioSourceRenderFn signature expected by oboe_stream_add_source()
/// in libnative-lib.so. The [userdata] parameter is unused — the live input
/// uses the global g_micRing singleton.
///
/// Registered by NativeInstrumentController when the first Live Input slot
/// is added. Feeds the shared Oboe bus on [kBusSlotLiveInput] (103) so GFPA
/// effect insert chains and the audio looper can cable directly into it
/// on Android.
EXPORT void live_input_bus_render(float* outL, float* outR, int frames, void* userdata) {
    (void)userdata;
    live_input_render_block(outL, outR, frames);
}

/// Returns the address of live_input_bus_render as an intptr_t so Dart can
/// hand it to oboe_stream_add_source() in libnative-lib.so. Same pattern as
/// theremin_bus_render_fn_addr.
EXPORT intptr_t live_input_bus_render_fn_addr(void) {
    return (intptr_t)(void*)live_input_bus_render;
}

// Initialize and start audio — separate capture + playback devices.
// This decouples the capture clock from the playback clock, eliminating the
// TimeSeries sync overhead that was adding 300-400ms of mic onset delay on Android.
EXPORT int start_audio_capture() {
    if (isInitialized) return 0;

    // The chosen microphone is unplugged: opening now would land on the
    // phone's own mic (see g_captureBlocked). Nothing is initialised, so a
    // later start after the block lifts opens normally.
    if (g_captureBlocked) {
        LOGI("GrooveForge: capture not started — the selected input is disconnected");
        return -6;
    }

    // Clear the mic ring buffer
    for (int i = 0; i < MIC_RING_FRAMES; i++) g_micRing[i] = 0.0f;
    g_micWriteCursor = 0;

    // Force the live-input reader to re-prime against the fresh writer
    // position on its next pull. Without this reset, a capture restart
    // would leave the reader cursor pointing into stale ring data and
    // playback would either underrun forever or churn on old samples.
    g_liveInputReadPrimed = 0;

    ma_result result;
    ma_context_config ctxConfig = ma_context_config_init();
    result = ma_context_init(NULL, 0, &ctxConfig, &context);
    if (result != MA_SUCCESS) {
        LOGE("Failed to initialize context: %d\n", result);
        return -1;
    }

    // ---- 1. Dedicated Capture Device (256 frames = 5.3ms per callback) ----
    // Runs independently from playback. Mic samples go to the ring buffer.
    ma_device_config capConfig = ma_device_config_init(ma_device_type_capture);
    capConfig.performanceProfile = ma_performance_profile_low_latency;
    capConfig.capture.format     = ma_format_f32;
    capConfig.capture.channels   = CHANNELS;
    capConfig.sampleRate         = SAMPLE_RATE;
    capConfig.dataCallback       = mic_capture_callback;
    capConfig.periodSizeInFrames = 256;   // 5.3ms — smallest practical buffer
    capConfig.periods            = 2;

#ifdef __ANDROID__
    // With a specific microphone selected, a disconnect must stop capture
    // rather than reopen it: miniaudio reopens with the same device id, and
    // AAudio answers a vanished id with the default input — the phone's own
    // mic. With "default" selected, following the route is the point, and the
    // Dart feedback guard covers the phone mic + speaker case.
    capConfig.aaudio.noAutoStartAfterReroute =
        (g_androidDeviceId >= 0) ? MA_TRUE : MA_FALSE;
    capConfig.aaudio.inputPreset    = ma_aaudio_input_preset_voice_performance;
    capConfig.opensl.recordingPreset = ma_opensl_recording_preset_voice_unprocessed;
#endif

    // Device selection: use the same logic as before
    ma_device_info* pCaptureDeviceInfos;
    ma_uint32 captureDeviceCount;
    ma_result devResult = ma_context_get_devices(&context, NULL, NULL, &pCaptureDeviceInfos, &captureDeviceCount);

    static ma_device_id customDeviceId;
    bool useCustomId = false;
#ifdef __ANDROID__
    if (g_androidDeviceId >= 0) {
        customDeviceId.aaudio = g_androidDeviceId;
        customDeviceId.opensl = (ma_uint32)g_androidDeviceId;
        useCustomId = true;
        LOGI("GrooveForge: Android Capture Device ID %d set to customDeviceId", g_androidDeviceId);
    }
#endif
    if (useCustomId) {
        capConfig.capture.pDeviceID = &customDeviceId;
        LOGI("GrooveForge: Opening Capture Device with specific ID: %d", g_androidDeviceId);
    } else if (devResult == MA_SUCCESS && g_selectedCaptureDeviceIndex >= 0 &&
               (ma_uint32)g_selectedCaptureDeviceIndex < captureDeviceCount) {
        capConfig.capture.pDeviceID = &pCaptureDeviceInfos[g_selectedCaptureDeviceIndex].id;
        LOGI("GrooveForge: Opening Capture Device by index: %d", g_selectedCaptureDeviceIndex);
    } else {
        capConfig.capture.pDeviceID = NULL;
        LOGI("GrooveForge: Opening Default Capture Device");
    }

    result = ma_device_init(&context, &capConfig, &g_micDevice);
    if (result == MA_SUCCESS) {
        // The rate the device actually runs at. Everything downstream reads
        // the mic ring assuming SAMPLE_RATE, so a device that delivers at a
        // different rate drains or floods the ring at a fixed rate — heard
        // as audio cutting out on a regular beat.
        LOGI("GrooveForge: mic capture granted rate=%u (app assumes %d) "
             "period=%u frames channels=%u",
             (unsigned)g_micDevice.capture.internalSampleRate, SAMPLE_RATE,
             (unsigned)g_micDevice.capture.internalPeriodSizeInFrames,
             (unsigned)g_micDevice.capture.internalChannels);
    }
    if (result != MA_SUCCESS) {
        LOGE("Failed to init capture device: %d", result);
        ma_context_uninit(&context);
        return -2;
    }
    result = ma_device_start(&g_micDevice);
    if (result != MA_SUCCESS) {
        LOGE("Failed to start capture device: %d", result);
        ma_device_uninit(&g_micDevice);
        ma_context_uninit(&context);
        return -3;
    }
    g_micDeviceRunning = true;

    ma_uint32 capFrames  = g_micDevice.capture.internalPeriodSizeInFrames;
    ma_uint32 capPeriods = g_micDevice.capture.internalPeriods;
    double capLatencyMs  = (double)(capFrames * capPeriods) / SAMPLE_RATE * 1000.0;
    // The negotiated rate, not the requested one. Everything downstream — the
    // grid, the take's WAV header, the round trip — assumes SAMPLE_RATE, so a
    // device that agreed to something else makes every take play back at the
    // ratio between the two, and this line is the only place that shows it.
    LOGI("[Latency] CAPTURE device: %u frames x %u periods = %.1fms "
         "(requested 256), internal rate %u Hz (asked %d)",
         capFrames, capPeriods, capLatencyMs,
         g_micDevice.capture.internalSampleRate, SAMPLE_RATE);

#ifdef __ANDROID__
    // On Android, all audio playback flows through the Oboe bus (keyboards,
    // theremin, stylophone, live input are all shared-bus sources
    // consumed by oboe_stream_android.cpp). The miniaudio playback device
    // below exists for desktop only — on Android it would be a second,
    // silently-running audio output that fights Oboe for the same hardware,
    // causing xruns and click/dropouts on every source. Skip it entirely.
    isInitialized = true;
    LOGI("[Latency] PLAYBACK device: skipped (Android uses Oboe bus)");
    return 0;
#else
    // ---- 2. Playback-Only Device (512 frames = 10.7ms per callback) ----
    ma_device_config playConfig = ma_device_config_init(ma_device_type_playback);
    playConfig.performanceProfile        = ma_performance_profile_low_latency;
    playConfig.playback.format           = ma_format_f32;
    playConfig.playback.channels         = CHANNELS;
    playConfig.sampleRate                = SAMPLE_RATE;
    playConfig.dataCallback              = data_callback;
    playConfig.periodSizeInFrames        = 256;  // ~5.3ms — matches capture latency
    playConfig.periods                   = 2;   // total ~10.7ms (was 512×3 = 32ms)
    playConfig.noPreSilencedOutputBuffer = MA_TRUE;
    playConfig.noClip                    = MA_TRUE;
    playConfig.performanceProfile        = ma_performance_profile_low_latency;
#ifdef __ANDROID__
    // Enable the low-latency audio path on Android.  AAUDIO_USAGE_GAME maps
    // to the "fast mixer" hardware path on most devices, reducing output
    // latency from ~30ms to ~10ms.
    playConfig.aaudio.usage = ma_aaudio_usage_game;
#endif

#ifdef __ANDROID__
    static ma_device_id customOutputDeviceId;
    bool useCustomOutputId = false;
    if (g_androidOutputDeviceId >= 0) {
        customOutputDeviceId.aaudio = g_androidOutputDeviceId;
        customOutputDeviceId.opensl = (ma_uint32)g_androidOutputDeviceId;
        useCustomOutputId = true;
        LOGI("GrooveForge: Android Playback Device ID %d set to customOutputDeviceId", g_androidOutputDeviceId);
    }
    if (useCustomOutputId) {
        playConfig.playback.pDeviceID = &customOutputDeviceId;
        LOGI("GrooveForge: Opening Playback Device with specific ID: %d", g_androidOutputDeviceId);
    } else {
        playConfig.playback.pDeviceID = NULL;
        LOGI("GrooveForge: Opening Default Playback Device");
    }
#else
    playConfig.playback.pDeviceID = NULL;
#endif

    result = ma_device_init(&context, &playConfig, &device);
    if (result != MA_SUCCESS) {
        LOGE("Failed to init playback device: %d", result);
        ma_device_stop(&g_micDevice); ma_device_uninit(&g_micDevice);
        ma_context_uninit(&context);
        return -4;
    }
    result = ma_device_start(&device);
    if (result != MA_SUCCESS) {
        LOGE("Failed to start playback device: %d", result);
        ma_device_uninit(&device);
        ma_device_stop(&g_micDevice); ma_device_uninit(&g_micDevice);
        ma_context_uninit(&context);
        return -5;
    }

    ma_uint32 playFrames  = device.playback.internalPeriodSizeInFrames;
    ma_uint32 playPeriods = device.playback.internalPeriods;
    double playLatencyMs  = (double)(playFrames * playPeriods) / SAMPLE_RATE * 1000.0;
    LOGI("[Latency] PLAYBACK device: %u frames x %u periods = %.1fms",
         playFrames, playPeriods, playLatencyMs);
    LOGI("[Latency] Est. capture overhead: %.1fms — playback overhead: %.1fms — total budget: ~%.0fms",
         capLatencyMs, playLatencyMs, capLatencyMs + playLatencyMs);
    LOGI("[Latency] TIP: enable latency debug then press a key to hear the click test (output-only check)");

    isInitialized = true;
    return 0; // Success
#endif  // __ANDROID__
}

EXPORT void stop_audio_capture() {
    if (!isInitialized) return;

    // Reset health counters immediately so that the next start_audio_capture begins
    // with a clean slate. Without this, a crash cycle (e.g. bad neutral mode) sets
    // g_engineUnhealthy = 1 and the Dart health-watcher triggers an infinite restart
    // loop that kills every note played and disrupts the whole Android audio stack.
    g_engineUnhealthy = 0;
    g_glitchCounter   = 0;

    if (g_micDeviceRunning) {
        ma_device_stop(&g_micDevice);
        ma_device_uninit(&g_micDevice);
        g_micDeviceRunning = false;
    }

#ifndef __ANDROID__
    // Desktop only — on Android the miniaudio playback device is never
    // initialised (Oboe bus owns playback), so there is nothing to stop.
    ma_device_stop(&device);
    ma_device_uninit(&device);
#endif
    ma_context_uninit(&context);

    isInitialized = false;
    g_inputPeak = 0.0f;
}

EXPORT float getInputPeakLevel() {
    float peak = g_inputPeak;
    g_inputPeak *= 0.8f; // Decaying peak for meters
    return peak;
}

// --- NEW PER-DEVICE AND GAIN CONTROL ---


EXPORT int get_capture_device_count() {
    if (!isInitialized) {
        // We need a context to list devices. If not started, temporarily init one?
        // Let's assume we can init context if needed.
        ma_result result = ma_context_init(NULL, 0, NULL, &context);
        if (result != MA_SUCCESS) return 0;
    }

    ma_device_info* pCaptureDeviceInfos;
    ma_uint32 captureDeviceCount;
    ma_result result = ma_context_get_devices(&context, NULL, NULL, &pCaptureDeviceInfos, &captureDeviceCount);
    if (result != MA_SUCCESS) return 0;

    return (int)captureDeviceCount;
}

EXPORT const char* get_capture_device_name(int index) {
    ma_device_info* pCaptureDeviceInfos;
    ma_uint32 captureDeviceCount;
    ma_result result = ma_context_get_devices(&context, NULL, NULL, &pCaptureDeviceInfos, &captureDeviceCount);
    if (result != MA_SUCCESS || (ma_uint32)index >= captureDeviceCount) return "Unknown";

    return pCaptureDeviceInfos[index].name;
}

/// [gain] is ignored: it only ever scaled the old built-in vocoder. Kept in
/// the signature so the Dart binding stays unchanged.
EXPORT void set_capture_device_config(int index, float gain, int androidDeviceId, int androidOutputDeviceId) {
    (void)gain;
    g_selectedCaptureDeviceIndex = index;
    g_androidDeviceId = androidDeviceId;
    g_androidOutputDeviceId = androidOutputDeviceId;

    LOGI("GrooveForge: Device config updated (Index: %d, InID: %d, OutID: %d). Restart from Dart if needed.\n",
         index, androidDeviceId, androidOutputDeviceId);
}


// --- Latency Debug FFI Exports ---

EXPORT void set_latency_debug(int enabled) {
    g_latencyDebugEnabled = enabled;
    if (enabled) {
        g_lastCallbackStartNs = 0;
        g_periodAccumNs = 0;
        g_periodCount = 0;
        LOGI("[Latency] debug logging ENABLED");
    } else {
        LOGI("[Latency] debug logging DISABLED");
    }
}

EXPORT float get_last_callback_period_ms(void) {
    if (g_lastCallbackPeriodNs == 0) return 0.0f;
    return (float)((double)g_lastCallbackPeriodNs / 1e6);
}

/// Returns the engine health status.
/// 0 = OK, 1 = UNHEALTHY (too many glitches detected)
EXPORT int get_engine_health(void) {
    return g_engineUnhealthy;
}

// Deprecated, mapped to input for backward compat if needed
EXPORT float getPeakLevel() {
    return getInputPeakLevel();
}

// =============================================================================
// THEREMIN SYNTH — Continuous-pitch monophonic sine oscillator
// =============================================================================
// Produces the eerie, gliding tone of a real theremin:
//   • Smooth portamento (exponential glide, τ ≈ 42 ms at 48 kHz)
//   • 6.5 Hz vibrato LFO with adjustable depth
//   • Sine wave with faint 3rd harmonic (10 %) for warmth
//   • Smooth amplitude envelope (τ ≈ 7 ms) — prevents click artefacts
// The C synth receives direct Hz + volume [0,1] commands from Dart.

// ── Theremin device state ────────────────────────────────────────────────────

/// miniaudio context dedicated to the theremin playback device.
static ma_context g_thereminCtx;

/// miniaudio playback device that runs the theremin synthesis callback.
static ma_device  g_thereminDev;

/// True while the theremin device is initialised and running.
static bool       g_thereminRunning = false;

// ── Theremin DSP parameters (written by Dart thread, read by audio callback) ─

/// Target fundamental frequency in Hz, set by Dart via theremin_set_pitch_hz.
static volatile float g_thereminTargetHz  = 440.0f;

/// Target output volume [0, 0.85], set by Dart via theremin_set_volume.
static volatile float g_thereminTargetVol = 0.0f;

/// Vibrato depth [0, 1]: 0 = no vibrato, 1 = ±0.5 semitone LFO modulation.
static volatile float g_thereminVibDepth  = 0.0f;

// ── Theremin internal DSP state (audio-thread only, never written from Dart) ─

/// Smoothed current frequency (approaches g_thereminTargetHz via THEREMIN_GLIDE).
static float g_thereminCurrentHz  = 440.0f;

/// Smoothed current volume (approaches g_thereminTargetVol via THEREMIN_VOL).
static float g_thereminCurrentVol = 0.0f;

/// Oscillator phase accumulator [0, 1).
static float g_thereminPhase      = 0.0f;

/// Vibrato LFO phase accumulator [0, 1).
static float g_thereminLfoPhase   = 0.0f;

/// Portamento coefficient: each sample closes 0.0005 of the remaining gap → τ ≈ 42 ms.
#define THEREMIN_GLIDE    0.0005f

/// Volume envelope coefficient: τ ≈ 7 ms — responsive but click-free.
#define THEREMIN_VOL      0.003f

/// Vibrato semitone coefficient: 2^(0.5/12) − 1 ≈ 0.02963 (±0.5 st at depth=1).
#define THEREMIN_VIB_COEF 0.02963f

// ── Theremin capture mode ─────────────────────────────────────────────────────
//
// When set to 1, the miniaudio callback outputs silence and does NOT advance
// the DSP state.  Instead, theremin_render_block() advances the DSP state and
// writes stereo f32 samples that dart_vst_host's ALSA loop feeds into a VST3
// effect input.
//
// Only one thread advances the DSP state at a time: miniaudio thread when 0,
// dart_vst_host ALSA thread when 1.  No mutex needed — modes are exclusive.

/// 0 = normal playback via miniaudio; 1 = routed through VST3 effect chain.
static volatile int g_thereminCaptureMode = 0;

// ── Theremin DSP inner loop (shared by callback and render_block) ─────────────

/// Computes one sample of Theremin DSP and advances all internal state.
///
/// Must only be called from the thread that currently owns the DSP state
/// (miniaudio thread when capture=0; ALSA thread when capture=1).
static inline float _theremin_dsp_tick(float sr) {
    // Portamento: exponential glide towards target Hz (τ ≈ 42 ms).
    g_thereminCurrentHz +=
        (g_thereminTargetHz - g_thereminCurrentHz) * THEREMIN_GLIDE;

    // Volume envelope: exponential approach for click-free transitions (τ ≈ 7 ms).
    g_thereminCurrentVol +=
        (g_thereminTargetVol - g_thereminCurrentVol) * THEREMIN_VOL;

    // Vibrato LFO at 6.5 Hz — advance phase and wrap to [0, 1).
    g_thereminLfoPhase += 6.5f / sr;
    if (g_thereminLfoPhase >= 1.0f) g_thereminLfoPhase -= 1.0f;
    const float lfo = sinf(g_thereminLfoPhase * 6.28318530718f);
    // Modulate instantaneous Hz by ±THEREMIN_VIB_COEF semitones at full depth.
    const float hz =
        g_thereminCurrentHz * (1.0f + lfo * g_thereminVibDepth * THEREMIN_VIB_COEF);

    // Oscillator: fundamental + 10 % 3rd harmonic, normalised to ±1.0.
    const float twoPiPhase = g_thereminPhase * 6.28318530718f;
    float s = sinf(twoPiPhase) + sinf(twoPiPhase * 3.0f) * 0.10f;
    s *= (1.0f / 1.10f);

    // Advance phase accumulator, wrap to [0, 1) to prevent float drift.
    g_thereminPhase += hz / sr;
    if (g_thereminPhase >= 1.0f) g_thereminPhase -= 1.0f;

    return s * g_thereminCurrentVol;
}

// ── Theremin audio callback ───────────────────────────────────────────────────

/// miniaudio data callback for the theremin playback device.
///
/// When capture mode is OFF (default): runs full DSP and writes to the ALSA
/// device directly — normal playback.
///
/// When capture mode is ON: outputs silence without advancing DSP state.
/// The ALSA loop in dart_vst_host calls theremin_render_block() instead,
/// which advances the DSP and feeds the result into the VST3 effect chain.
static void theremin_data_callback(
    ma_device* pDevice,
    void* pOutput,
    const void* pInput,
    ma_uint32 frameCount)
{
    (void)pInput;
    float* out = (float*)pOutput;

    if (g_thereminCaptureMode) {
        // Silence — DSP ownership transferred to dart_vst_host ALSA thread.
        for (ma_uint32 i = 0; i < frameCount; i++) out[i] = 0.0f;
        return;
    }

    const float sr = (float)pDevice->sampleRate;
    for (ma_uint32 i = 0; i < frameCount; i++)
        out[i] = _theremin_dsp_tick(sr);
}

// ── Theremin FFI exports ──────────────────────────────────────────────────────

/// Initialises the theremin miniaudio context and playback device, then starts
/// the synthesis callback.
///
/// Returns 0 on success, −1 if context init fails, −2 if device init fails,
/// −3 if device start fails.  Safe to call again after theremin_stop().
EXPORT int theremin_start(void) {
    if (g_thereminRunning) return 0; // Already running — idempotent.

    // Reset DSP state so a fresh start has no pitch or volume memory.
    g_thereminCurrentHz  = g_thereminTargetHz;
    g_thereminCurrentVol = 0.0f;
    g_thereminPhase      = 0.0f;
    g_thereminLfoPhase   = 0.0f;

    // Initialise a dedicated miniaudio context (independent from the vocoder).
    ma_result result = ma_context_init(NULL, 0, NULL, &g_thereminCtx);
    if (result != MA_SUCCESS) {
        LOGE("theremin_start: context init failed (%d)", result);
        return -1;
    }

    // Configure a low-latency mono f32 playback device.
    ma_device_config cfg = ma_device_config_init(ma_device_type_playback);
    cfg.playback.format   = ma_format_f32;
    cfg.playback.channels = 1;
    cfg.sampleRate        = SAMPLE_RATE;
    cfg.dataCallback      = theremin_data_callback;
    cfg.performanceProfile = ma_performance_profile_low_latency;
    cfg.periodSizeInFrames = 256;
    cfg.periods            = 2;

    result = ma_device_init(&g_thereminCtx, &cfg, &g_thereminDev);
    if (result != MA_SUCCESS) {
        LOGE("theremin_start: device init failed (%d)", result);
        ma_context_uninit(&g_thereminCtx);
        return -2;
    }

    result = ma_device_start(&g_thereminDev);
    if (result != MA_SUCCESS) {
        LOGE("theremin_start: device start failed (%d)", result);
        ma_device_uninit(&g_thereminDev);
        ma_context_uninit(&g_thereminCtx);
        return -3;
    }

    g_thereminRunning = true;
    return 0;
}

/// Stops and uninitialises the theremin audio device and context.
///
/// Immediately silences output by zeroing the current volume before stopping
/// the device, preventing a click artefact on shutdown.
EXPORT void theremin_stop(void) {
    if (!g_thereminRunning) return;
    // Zero volume first to fade out any ongoing sound before stopping device.
    g_thereminCurrentVol = 0.0f;
    ma_device_stop(&g_thereminDev);
    ma_device_uninit(&g_thereminDev);
    ma_context_uninit(&g_thereminCtx);
    g_thereminRunning = false;
}

/// Sets the theremin target pitch frequency in Hz.
///
/// The audio callback glides to this frequency exponentially (τ ≈ 42 ms)
/// so pitch changes are smooth and theremin-like.
/// [hz] is clamped to the audible range [20, 20000].
EXPORT void theremin_set_pitch_hz(float hz) {
    if (hz < 20.0f)     hz = 20.0f;
    if (hz > 20000.0f)  hz = 20000.0f;
    g_thereminTargetHz = hz;
}

/// Sets the theremin output volume.
///
/// [volume] is normalised [0, 1]; internally scaled by 0.85 to leave headroom
/// for the vibrato modulation.  The audio callback smooths changes (τ ≈ 7 ms).
EXPORT void theremin_set_volume(float volume) {
    if (volume < 0.0f) volume = 0.0f;
    if (volume > 1.0f) volume = 1.0f;
    g_thereminTargetVol = volume * 0.85f;
}

/// Sets the vibrato depth applied by the 6.5 Hz LFO.
///
/// [depth] ∈ [0, 1]: 0 = no vibrato, 1 = ±0.5 semitone modulation.
/// Changes take effect on the very next audio callback frame.
EXPORT void theremin_set_vibrato(float depth) {
    if (depth < 0.0f) depth = 0.0f;
    if (depth > 1.0f) depth = 1.0f;
    g_thereminVibDepth = depth;
}

/// Enables or disables VST3 capture routing for the Theremin.
///
/// When [enabled] == 1:
///   - The miniaudio callback outputs silence (DSP ownership released).
///   - The dart_vst_host ALSA thread drives the DSP via theremin_render_block().
///   - The Theremin's audio is fed into the VST3 effect chain instead of the
///     ALSA hardware directly.
///
/// When [enabled] == 0 (default):
///   - Normal playback: the miniaudio callback advances the DSP and outputs
///     directly to the hardware ALSA device.
///
/// Call this before calling dvh_set_external_render on the Dart side.
EXPORT void theremin_set_capture_mode(int enabled) {
    g_thereminCaptureMode = enabled ? 1 : 0;
}

/// Renders [frames] samples of Theremin DSP into [outL] and [outR] (stereo f32).
///
/// Must ONLY be called when capture mode is enabled (theremin_set_capture_mode(1)).
/// Called by dart_vst_host's ALSA thread — advances the DSP state and writes
/// mono-duplicated stereo output that is then fed to the connected VST3 effect.
///
/// This function is allocation-free and safe on the audio thread.
EXPORT void theremin_render_block(float* outL, float* outR, int frames) {
    const float sr = (float)SAMPLE_RATE;
    for (int i = 0; i < frames; i++) {
        const float s = _theremin_dsp_tick(sr);
        // Mono source → duplicate to both stereo channels.
        outL[i] = s;
        outR[i] = s;
    }
}

/// AAudio-bus render wrapper for the Theremin.
///
/// Matches the AudioSourceRenderFn signature expected by oboe_stream_add_source()
/// in libnative-lib.so.  The [userdata] parameter is unused — the Theremin
/// uses singleton DSP state.
///
/// Must be called with capture mode enabled (theremin_set_capture_mode(1))
/// so that the miniaudio device outputs silence and this function owns the
/// DSP state exclusively.
EXPORT void theremin_bus_render(float* outL, float* outR, int frames, void* userdata) {
    (void)userdata;
    theremin_render_block(outL, outR, frames);
}

/// Returns the address of theremin_bus_render as an intptr_t.
///
/// Called from Dart so the function pointer can be passed to
/// oboe_stream_add_source() in libnative-lib.so, registering the Theremin
/// on the shared AAudio bus so GFPA effects apply to its audio output.
EXPORT intptr_t theremin_bus_render_fn_addr(void) {
    return (intptr_t)(void*)theremin_bus_render;
}

// =============================================================================
// STYLOPHONE SYNTH — Monophonic waveform oscillator
// =============================================================================
// Emulates the Dubreq Stylophone: buzzy, monophonic, waveform-selectable.
// Waveforms: 0=Square (default), 1=Sawtooth, 2=Sine, 3=Triangle.
// Phase is NOT reset between keys so sliding sounds click-free.
// Short release envelope (τ ≈ 100 ms) prevents click on note-off.

// ── Stylophone device state ───────────────────────────────────────────────────

/// miniaudio context dedicated to the stylophone playback device.
static ma_context g_styloCtx;

/// miniaudio playback device that runs the stylophone synthesis callback.
static ma_device  g_styloDev;

/// True while the stylophone device is initialised and running.
static bool       g_styloRunning = false;

// ── Stylophone DSP parameters (written by Dart thread, read by audio callback) ─

/// Current oscillator frequency in Hz, set by Dart via stylophone_note_on.
static volatile float g_styloCurrentHz   = 440.0f;

/// Active waveform: 0=Square, 1=Sawtooth, 2=Sine, 3=Triangle.
static volatile int   g_styloWaveform    = 0;

/// 1 when a note is being pressed; 0 during release.
static volatile int   g_styloNoteActive  = 0;

// ── Stylophone internal DSP state (audio-thread only) ────────────────────────

/// Oscillator phase accumulator [0, 1).  Preserved between notes for legato.
static float g_styloPhase = 0.0f;

/// Amplitude envelope [0, 1].  Rises on note-on, decays exponentially on note-off.
static float g_styloEnv   = 0.0f;

/// Vibrato LFO depth for the stylophone: 0 = off, 1 = full (±0.5 semitone).
/// Set by Dart via stylophone_set_vibrato().
static volatile float g_styloVibDepth = 0.0f;

/// Output gain set by the player, 0 = silent, 1 = the level the instrument
/// had before it had a volume control. The Volume knob reaches 0.5 at most
/// and starts at 0.125: at full a square wave is far louder than a
/// soundfont keyboard. Set by Dart via stylophone_set_volume().
static volatile float g_styloVolume = 0.125f;

/// Vibrato LFO phase [0, 1). Audio-thread only.
static float g_styloLfoPhase = 0.0f;

// ── Chiptune parameters (written by Dart thread, read by audio callback) ────

/// Duty cycle for the square wave, range [0.1, 0.9].  Default 0.5 = standard
/// 50% square.  Lower values (0.125) give the classic NES/Game Boy pulse
/// timbre; sweeping it produces a thick PWM effect.
static volatile float g_styloDutyCycle = 0.5f;

/// White noise mix level [0.0, 1.0].  0 = clean tone, 1 = full noise.
/// The final sample is: osc * (1 - mix) + noise * mix.
static volatile float g_styloNoiseMix = 0.0f;

/// Bit depth for the bit-crusher effect, range [2, 16].  16 = off (full
/// resolution).  Lower values quantise the output to fewer levels, producing
/// the crunchy lo-fi sound of vintage 4-bit or 8-bit hardware.
static volatile int   g_styloBitDepth = 16;

/// Sample-rate divisor for the bit-crusher sample-and-hold effect.
///
/// Derived from bit depth: lower bit depths use a lower effective sample rate
/// to simulate vintage DAC behaviour.  The held sample and counter are
/// audio-thread state — not settable from Dart.
static float g_styloCrushHeld  = 0.0f;
static int   g_styloCrushCount = 0;

/// Sub-oscillator mix level [0.0, 1.0].  0 = no sub, 1 = sub at equal volume.
static volatile float g_styloSubMix = 0.0f;

/// Sub-oscillator octave: 1 = one octave below, 2 = two octaves below.
static volatile int   g_styloSubOctave = 1;

// ── Chiptune internal DSP state (audio-thread only) ─────────────────────────

/// Sub-oscillator phase accumulator [0, 1).
static float g_styloSubPhase = 0.0f;

/// Simple LCG pseudo-random number generator state for white noise.
/// 32-bit LCG (Numerical Recipes): fast, allocation-free, no stdlib needed.
static unsigned int g_styloNoiseState = 12345;

// ── Chiptune arpeggio (hardware-style, no retriggering) ─────────────────────
//
// Classic chiptune arps (NES, C64 SID, Game Boy) cycle through semitone
// offsets from a base note at a fixed rate (50/60 Hz), updating only the
// pitch register — the oscillator never stops.  This produces a fused
// "shimmering chord" texture rather than the staccato feel of a MIDI
// arpeggiator (which retriggers note-on/off for each step).
//
// The arp runs inside the audio callback at sample-accurate timing.
// Dart writes the pattern and base note; the audio thread advances the step.

/// 1 = chiptune arp enabled, 0 = disabled.  When enabled, g_styloCurrentHz
/// is overridden each tick by the arp pattern.
static volatile int g_styloChipArpEnabled = 0;

/// Base MIDI note for the arp pattern (set by Dart via note-on).
static volatile int g_styloChipArpBaseNote = 60;

/// Semitone offset pattern, max 8 steps.  e.g. {0, 4, 7} for major chord.
static volatile int g_styloChipArpPattern[8] = {0, 4, 7, 0, 0, 0, 0, 0};

/// Number of active steps in the pattern [1, 8].
static volatile int g_styloChipArpLen = 3;

/// Arp tick rate in Hz: 50 = PAL, 60 = NTSC.  Default 60.
static volatile float g_styloChipArpRate = 60.0f;

/// Audio-thread state: sample counter for the arp step clock.
static int   g_styloChipArpCounter = 0;
/// Audio-thread state: current step index in the pattern.
static int   g_styloChipArpStep    = 0;

/// Attack ramp per sample: reaches 1.0 in ~2 ms at 48 kHz.
#define STYLO_ATTACK       0.004f

/// Release coefficient: applied each sample during note-off → τ ≈ 104 ms.
#define STYLO_RELEASE_COEF 0.9998f

/// Release coefficient while the chip arpeggio runs → τ ≈ 10 ms. A console
/// arpeggio stops dead when the key lifts; the normal 104 ms tail left the
/// last step ringing on its own, heard as a louder, held note.
#define STYLO_ARP_RELEASE_COEF 0.998f

/// Master output volume with headroom margin.
#define STYLO_MASTER_VOL   0.75f

// ── Stylophone capture mode ───────────────────────────────────────────────────
/// 0 = normal playback via miniaudio; 1 = routed through VST3 effect chain.
static volatile int g_styloCaptureMode = 0;

// ── Stylophone DSP inner loop (shared by callback and render_block) ───────────

/// Computes one sample of Stylophone DSP and advances all internal state.
///
/// Only call from the thread that currently owns the DSP state:
/// miniaudio thread when capture=0; dart_vst_host ALSA thread when capture=1.
static inline float _stylophone_dsp_tick(float sr) {
    // ── Envelope ─────────────────────────────────────────────────────────
    // Linear attack on note-on, exponential decay on note-off.
    if (g_styloNoteActive) {
        g_styloEnv += STYLO_ATTACK;
        if (g_styloEnv > 1.0f) g_styloEnv = 1.0f;
    } else {
        g_styloEnv *= g_styloChipArpEnabled ? STYLO_ARP_RELEASE_COEF
                                            : STYLO_RELEASE_COEF;
        if (g_styloEnv < 1e-5f) g_styloEnv = 0.0f;
    }

    // ── Chiptune arp — pitch register cycling ──────────────────────────
    // When enabled, overrides g_styloCurrentHz with the next note in the
    // semitone-offset pattern at a fixed tick rate (50/60 Hz).  The
    // oscillator phase is NOT reset — only the frequency changes, exactly
    // like writing to a hardware pitch register.
    // It keeps stepping through the short release too, so the tail is
    // still the arpeggio rather than its last note held.
    if (g_styloChipArpEnabled && (g_styloNoteActive || g_styloEnv > 0.0f)) {
        // Advance the sample counter; step forward when it reaches the
        // threshold (sr / rate = samples per arp tick).
        g_styloChipArpCounter++;
        const int samplesPerTick = (int)(sr / g_styloChipArpRate);
        if (g_styloChipArpCounter >= samplesPerTick) {
            g_styloChipArpCounter = 0;
            g_styloChipArpStep++;
            if (g_styloChipArpStep >= g_styloChipArpLen)
                g_styloChipArpStep = 0;
            // Convert base MIDI note + semitone offset → Hz.
            const int midiNote = g_styloChipArpBaseNote
                               + g_styloChipArpPattern[g_styloChipArpStep];
            g_styloCurrentHz = 440.0f * powf(2.0f, (midiNote - 69.0f) / 12.0f);
        }
    }

    // ── Vibrato LFO ──────────────────────────────────────────────────────
    // 5.5 Hz sine wave — modulates pitch by ±0.5 semitone at full depth.
    g_styloLfoPhase += 5.5f / sr;
    if (g_styloLfoPhase >= 1.0f) g_styloLfoPhase -= 1.0f;
    const float styloLfo = sinf(g_styloLfoPhase * 6.28318530718f);
    const float styloHz  = g_styloCurrentHz * (1.0f + styloLfo * g_styloVibDepth * 0.02963f);

    // ── Main oscillator ──────────────────────────────────────────────────
    const float phase = g_styloPhase;
    float s;
    switch (g_styloWaveform) {
        default:
        case 0: // Square — duty cycle controls the pulse width (0.5 = 50%)
            s = (phase < g_styloDutyCycle) ? 1.0f : -1.0f;
            break;
        case 1: s = phase * 2.0f - 1.0f;                                         break; // Sawtooth
        case 2: s = sinf(phase * 6.28318530718f);                                 break; // Sine
        case 3: s = (phase < 0.5f) ? (phase * 4.0f - 1.0f) : (3.0f - phase * 4.0f); break; // Triangle
    }

    // Advance main oscillator phase.
    g_styloPhase += styloHz / sr;
    if (g_styloPhase >= 1.0f) g_styloPhase -= 1.0f;

    // ── Sub-oscillator ───────────────────────────────────────────────────
    // Square wave running 1 or 2 octaves below the main oscillator.
    // Mixed in at g_styloSubMix level to fatten the sound.
    const float subMix = g_styloSubMix;
    if (subMix > 0.0f) {
        const float subPhase = g_styloSubPhase;
        const float subSample = (subPhase < 0.5f) ? 1.0f : -1.0f;
        // Divisor: 2 for -1 oct, 4 for -2 oct.
        const float subDiv = (g_styloSubOctave >= 2) ? 4.0f : 2.0f;
        g_styloSubPhase += styloHz / (sr * subDiv);
        if (g_styloSubPhase >= 1.0f) g_styloSubPhase -= 1.0f;
        // Mix: main + sub, normalised so the sum doesn't clip.
        s = s * (1.0f - subMix * 0.5f) + subSample * subMix * 0.5f;
    }

    // ── Noise blend ──────────────────────────────────────────────────────
    // White noise via LCG PRNG — fast, allocation-free, no stdlib.
    const float noiseMix = g_styloNoiseMix;
    if (noiseMix > 0.0f) {
        g_styloNoiseState = g_styloNoiseState * 1664525u + 1013904223u;
        // Convert to float in [-1, 1].
        const float noise = ((float)(int)g_styloNoiseState) / 2147483648.0f;
        s = s * (1.0f - noiseMix) + noise * noiseMix;
    }

    // ── Bit crusher ──────────────────────────────────────────────────────
    // Two-stage effect: (1) quantise amplitude to 2^bits levels, and
    // (2) sample-and-hold to reduce the effective sample rate.  Both stages
    // are needed — quantisation alone is inaudible on simple waveforms
    // (square/saw), and sample-and-hold alone lacks the characteristic
    // stepped-amplitude crunch.
    //
    // The hold period scales with bit depth: 2-bit holds every 16th sample,
    // 4-bit every 8th, 8-bit every 4th — roughly matching the sample rate
    // of the vintage hardware these bit depths emulate.
    const int bits = g_styloBitDepth;
    if (bits < 16) {
        // Stage 1: amplitude quantisation.
        const float halfLevels = (float)(1 << (bits - 1));
        s = floorf(s * halfLevels + 0.5f) / halfLevels;

        // Stage 2: sample-and-hold — update the held sample every N ticks.
        // Hold period: 2-bit → 16, 4-bit → 8, 6-bit → 4, 8-bit → 2.
        const int holdPeriod = (bits <= 2) ? 16 : (bits <= 4) ? 8 : (bits <= 6) ? 4 : 2;
        g_styloCrushCount++;
        if (g_styloCrushCount >= holdPeriod) {
            g_styloCrushHeld  = s;
            g_styloCrushCount = 0;
        }
        s = g_styloCrushHeld;
    }

    return s * g_styloEnv * STYLO_MASTER_VOL * g_styloVolume;
}

// ── Stylophone audio callback ─────────────────────────────────────────────────

/// miniaudio data callback for the stylophone playback device.
///
/// When capture mode is OFF (default): runs full DSP and writes to ALSA.
/// When capture mode is ON: outputs silence; dart_vst_host calls
/// stylophone_render_block() to advance the DSP and feed VST3 effect inputs.
static void stylophone_data_callback(
    ma_device* pDevice,
    void* pOutput,
    const void* pInput,
    ma_uint32 frameCount)
{
    (void)pInput;
    float* out = (float*)pOutput;

    if (g_styloCaptureMode) {
        for (ma_uint32 i = 0; i < frameCount; i++) out[i] = 0.0f;
        return;
    }

    const float sr = (float)pDevice->sampleRate;
    for (ma_uint32 i = 0; i < frameCount; i++)
        out[i] = _stylophone_dsp_tick(sr);
}

// ── Stylophone FFI exports ────────────────────────────────────────────────────

/// Initialises the stylophone miniaudio context and playback device, then starts
/// the synthesis callback.
///
/// Returns 0 on success, −1 if context init fails, −2 if device init fails,
/// −3 if device start fails.  Safe to call again after stylophone_stop().
EXPORT int stylophone_start(void) {
    if (g_styloRunning) return 0; // Already running — idempotent.

    // Reset envelope and LFO phase; keep oscillator phase intact so a
    // quick stop/start is seamless.
    g_styloEnv      = 0.0f;
    g_styloLfoPhase = 0.0f;

    ma_result result = ma_context_init(NULL, 0, NULL, &g_styloCtx);
    if (result != MA_SUCCESS) {
        LOGE("stylophone_start: context init failed (%d)", result);
        return -1;
    }

    ma_device_config cfg = ma_device_config_init(ma_device_type_playback);
    cfg.playback.format    = ma_format_f32;
    cfg.playback.channels  = 1;
    cfg.sampleRate         = SAMPLE_RATE;
    cfg.dataCallback       = stylophone_data_callback;
    cfg.performanceProfile = ma_performance_profile_low_latency;
    cfg.periodSizeInFrames = 256;
    cfg.periods            = 2;

    result = ma_device_init(&g_styloCtx, &cfg, &g_styloDev);
    if (result != MA_SUCCESS) {
        LOGE("stylophone_start: device init failed (%d)", result);
        ma_context_uninit(&g_styloCtx);
        return -2;
    }

    result = ma_device_start(&g_styloDev);
    if (result != MA_SUCCESS) {
        LOGE("stylophone_start: device start failed (%d)", result);
        ma_device_uninit(&g_styloDev);
        ma_context_uninit(&g_styloCtx);
        return -3;
    }

    g_styloRunning = true;
    return 0;
}

/// Stops and uninitialises the stylophone audio device and context.
///
/// The note-active flag is cleared so the release envelope winds down
/// naturally through the remaining callback frames before device stop.
EXPORT void stylophone_stop(void) {
    if (!g_styloRunning) return;
    g_styloNoteActive = 0;
    ma_device_stop(&g_styloDev);
    ma_device_uninit(&g_styloDev);
    ma_context_uninit(&g_styloCtx);
    g_styloRunning = false;
}

/// Starts a note at the given frequency.
///
/// [hz] is clamped to [20, 20000].  Phase is NOT reset so sliding from one
/// key to another is seamless (no click at the transition).
/// The amplitude envelope immediately starts rising from its current value.
EXPORT void stylophone_note_on(float hz) {
    if (hz < 20.0f)     hz = 20.0f;
    if (hz > 20000.0f)  hz = 20000.0f;
    g_styloCurrentHz  = hz;
    g_styloNoteActive = 1;
}

/// Releases the current note, triggering the exponential release envelope.
///
/// The oscillator continues running during the release (τ ≈ 104 ms) so the
/// sound fades gracefully rather than cutting abruptly.
EXPORT void stylophone_note_off(void) {
    g_styloNoteActive = 0;
}

/// Selects the oscillator waveform.
///
/// [waveform] is clamped to [0, 3]: 0=Square, 1=Sawtooth, 2=Sine, 3=Triangle.
/// Takes effect on the very next audio callback frame.
EXPORT void stylophone_set_waveform(int waveform) {
    if (waveform < 0) waveform = 0;
    if (waveform > 3) waveform = 3;
    g_styloWaveform = waveform;
}

/// Set the stylophone vibrato depth.
///
/// depth = 0.0 → no vibrato (clean tone).
/// depth = 1.0 → ±0.5 semitone wobble at 5.5 Hz — classic tape-wobble effect.
EXPORT void stylophone_set_vibrato(float depth) {
    if (depth < 0.0f) depth = 0.0f;
    if (depth > 1.0f) depth = 1.0f;
    g_styloVibDepth = depth;
}

/// Set the stylophone output volume.
///
/// [volume] is clamped to [0, 1]: 0 = silent, 1 = full level. A single
/// float written by the UI thread and read by the audio thread each sample:
/// no lock needed.
EXPORT void stylophone_set_volume(float volume) {
    if (volume < 0.0f) volume = 0.0f;
    if (volume > 1.0f) volume = 1.0f;
    g_styloVolume = volume;
}

// ── Chiptune parameter setters ───────────────────────────────────────────────

/// Set the square-wave duty cycle for the Stylophone.
///
/// [dc] is clamped to [0.1, 0.9].  0.5 = standard 50% square wave.
/// Values like 0.125 or 0.25 produce the thin NES pulse timbre; sweeping
/// the duty cycle creates classic PWM effects.  Only affects waveform 0
/// (Square); other waveforms ignore this parameter.
EXPORT void stylophone_set_duty_cycle(float dc) {
    if (dc < 0.1f) dc = 0.1f;
    if (dc > 0.9f) dc = 0.9f;
    g_styloDutyCycle = dc;
}

/// Set the white-noise mix level for the Stylophone.
///
/// [mix] ∈ [0.0, 1.0]: 0 = pure oscillator tone, 1 = full white noise.
/// The final signal is `osc * (1 - mix) + noise * mix`, so intermediate
/// values blend noise into the tone for gritty chiptune textures.
EXPORT void stylophone_set_noise_mix(float mix) {
    if (mix < 0.0f) mix = 0.0f;
    if (mix > 1.0f) mix = 1.0f;
    g_styloNoiseMix = mix;
}

/// Set the bit-crusher depth for the Stylophone.
///
/// [bits] ∈ [2, 16].  16 = full resolution (no crushing).
/// Lower values quantise the output to 2^bits levels, producing the
/// crunchy lo-fi sound of vintage 4-bit or 8-bit hardware.
EXPORT void stylophone_set_bit_depth(int bits) {
    if (bits < 2)  bits = 2;
    if (bits > 16) bits = 16;
    g_styloBitDepth = bits;
}

/// Set the sub-oscillator mix level for the Stylophone.
///
/// [mix] ∈ [0.0, 1.0]: 0 = no sub, 1 = sub at maximum level.
/// The sub-oscillator is a square wave running 1 or 2 octaves below the
/// main oscillator, controlled by stylophone_set_sub_octave().
EXPORT void stylophone_set_sub_mix(float mix) {
    if (mix < 0.0f) mix = 0.0f;
    if (mix > 1.0f) mix = 1.0f;
    g_styloSubMix = mix;
}

/// Set the sub-oscillator octave offset for the Stylophone.
///
/// [oct] ∈ {1, 2}: 1 = one octave below, 2 = two octaves below.
EXPORT void stylophone_set_sub_octave(int oct) {
    if (oct < 1) oct = 1;
    if (oct > 2) oct = 2;
    g_styloSubOctave = oct;
}

// ── Chiptune arp FFI exports ─────────────────────────────────────────────────

/// Enable or disable the chiptune arpeggio engine.
///
/// When enabled, the audio callback overrides the pitch register at the
/// configured rate (50/60 Hz), cycling through semitone offsets from the
/// current base note.  The oscillator never stops — only frequency changes.
EXPORT void stylophone_set_chip_arp_enabled(int enabled) {
    g_styloChipArpEnabled = enabled ? 1 : 0;
    if (enabled) {
        // Reset the step counter so the arp starts from the first offset.
        g_styloChipArpStep    = 0;
        g_styloChipArpCounter = 0;
    }
}

/// Set the chiptune arp pattern as an array of semitone offsets.
///
/// [offsets] is an array of [len] integers (max 8).  Each value is a
/// semitone offset from the base note: e.g. {0, 4, 7} for a major chord.
/// [len] is clamped to [1, 8].
EXPORT void stylophone_set_chip_arp_pattern(const int* offsets, int len) {
    if (len < 1) len = 1;
    if (len > 8) len = 8;
    for (int i = 0; i < len; i++) {
        g_styloChipArpPattern[i] = offsets[i];
    }
    g_styloChipArpLen = len;
    // Reset step so the pattern starts from the beginning.
    g_styloChipArpStep = 0;
    g_styloChipArpCounter = 0;
}

/// Set the chiptune arp tick rate in Hz.
///
/// [rate] is clamped to [20, 120].  Standard values: 50 (PAL), 60 (NTSC).
EXPORT void stylophone_set_chip_arp_rate(float rate) {
    if (rate < 20.0f) rate = 20.0f;
    if (rate > 120.0f) rate = 120.0f;
    g_styloChipArpRate = rate;
}

/// Set the base MIDI note for the chiptune arp.
///
/// Called automatically by stylophone_note_on when chip arp is enabled —
/// the Hz parameter is converted back to the nearest MIDI note so the
/// offset pattern stays in semitone intervals.
EXPORT void stylophone_set_chip_arp_base_note(int note) {
    if (note < 0) note = 0;
    if (note > 127) note = 127;
    g_styloChipArpBaseNote = note;
    // Reset step so the new base note starts from offset[0].
    g_styloChipArpStep = 0;
    g_styloChipArpCounter = 0;
}

/// Enables or disables VST3 capture routing for the Stylophone.
///
/// When [enabled] == 1, the miniaudio callback outputs silence and
/// stylophone_render_block() must be called by dart_vst_host's ALSA thread
/// to advance the DSP and feed audio into the connected VST3 effect.
EXPORT void stylophone_set_capture_mode(int enabled) {
    g_styloCaptureMode = enabled ? 1 : 0;
}

/// Renders [frames] samples of Stylophone DSP into [outL] and [outR] (stereo f32).
///
/// Must ONLY be called when capture mode is enabled (stylophone_set_capture_mode(1)).
/// Allocation-free; safe to call from dart_vst_host's ALSA audio thread.
EXPORT void stylophone_render_block(float* outL, float* outR, int frames) {
    const float sr = (float)SAMPLE_RATE;
    for (int i = 0; i < frames; i++) {
        const float s = _stylophone_dsp_tick(sr);
        outL[i] = s;
        outR[i] = s;
    }
}

/// AAudio-bus render wrapper for the Stylophone.
///
/// Matches the AudioSourceRenderFn signature expected by oboe_stream_add_source()
/// in libnative-lib.so.  The [userdata] parameter is unused — the Stylophone
/// uses singleton DSP state.
///
/// Must be called with capture mode enabled (stylophone_set_capture_mode(1))
/// so that the miniaudio device outputs silence and this function owns the
/// DSP state exclusively.
EXPORT void stylophone_bus_render(float* outL, float* outR, int frames, void* userdata) {
    (void)userdata;
    stylophone_render_block(outL, outR, frames);
}

/// Returns the address of stylophone_bus_render as an intptr_t.
///
/// Called from Dart so the function pointer can be passed to
/// oboe_stream_add_source() in libnative-lib.so, registering the Stylophone
/// on the shared AAudio bus so GFPA effects can be applied to its audio
/// output and so the audio looper can cable directly into it.
EXPORT intptr_t stylophone_bus_render_fn_addr(void) {
    return (intptr_t)(void*)stylophone_bus_render;
}
