// gfpa_chip.cpp — The pool of Chip instruments and their render functions.
// See gfpa_chip_pool.h for why it is a pool, and native_audio/gf_chip.h for
// the chip itself.

#include "gfpa_chip_pool.h"
#include "gfpa_riff_pool.h"   // gfpa_stream_sample_rate
#include "gf_chip.h"

#include <atomic>
#include <cstdlib>
#include <cstring>
#include <mutex>

namespace {

/// One MIDI event on its way to the audio thread.
struct ChipEvent {
    enum Type : uint8_t { NoteOn, NoteOff, Bend, Cc };
    Type    type;
    int16_t a;      ///< Note, or controller number.
    int16_t b;      ///< Velocity, or controller value.
    float   f;      ///< Bend, -1..1.
};

/// Ring size: far more events than a block can carry.
constexpr uint32_t kQueue = 256;

/// Samples rendered per call into the chip: the mono scratch buffer.
constexpr int kPiece = 256;

/// Number of arpeggio chords the panel offers (chip.gfpd, `arp_chord`).
constexpr int kChords = 9;

/// The arpeggio chords, in semitones above the played note, in the order of
/// the `arp_chord` selector. The last one is empty: the held notes
/// themselves make the chord (gf_chip_params.arp_len = 0).
struct Chord { int len; int steps[GF_CHIP_ARP_MAX]; };
const Chord kChordTable[kChords] = {
    {3, {0, 4, 7}},       // major
    {3, {0, 3, 7}},       // minor
    {3, {0, 3, 6}},       // diminished
    {4, {0, 4, 7, 11}},   // major seventh
    {4, {0, 3, 7, 10}},   // minor seventh
    {4, {0, 4, 7, 10}},   // dominant seventh
    {2, {0, 12}},         // octave
    {2, {0, 7}},          // fifth
    {0, {0}},             // held notes
};

/// One pool slot. The Dart side writes the knobs one by one, then the audio
/// thread copies them all into a gf_chip_params when [paramSeq] moved.
struct ChipSlot {
    /// Taken by a rack slot. The audio thread renders silence while false.
    std::atomic<bool> inUse{false};
    /// Bumped on every acquire; the audio thread resets the chip when it sees
    /// a new value, so a reused slot does not ring with old notes.
    std::atomic<uint32_t> generation{0};
    /// Events pushed before this index belong to a previous owner.
    std::atomic<uint32_t> discardBefore{0};
    uint32_t seenGeneration = 0;   ///< Audio thread only.

    gf_chip* chip = nullptr;       ///< Allocated once, never freed.
    float rate = 0.0f;             ///< Audio thread: the rate the chip runs at.

    ChipEvent queue[kQueue];
    std::atomic<uint32_t> head{0};   ///< Next write (Dart isolate).
    std::atomic<uint32_t> tail{0};   ///< Next read (audio thread).

    // Knobs, in the units gf_chip_params takes.
    std::atomic<int>   model{GF_CHIP_2A03}, channel{GF_CHIP_CH_PULSE};
    std::atomic<int>   duty{1}, noiseMode{0}, envLoop{0};
    std::atomic<float> volume{0.8f}, vibrato{0.0f}, glide{0.0f}, sweep{0.0f};
    std::atomic<int>   arp{0}, chord{0}, tickHz{60};
    std::atomic<int>   ayEnv{0}, ayShape{GF_CHIP_AY_SAW}, ayFollow{1};
    std::atomic<int>   voices{1}, authentic{1}, outFilter{1};
    std::atomic<float> kitPitch{0.0f}, bendRange{2.0f};
    std::atomic<int>   wave[GF_CHIP_WAVE_LEN] = {};
    std::atomic<int>   env[GF_CHIP_ENV_LEN] = {};
    // FM chips: the patch, operator by operator (gf_chip_fm_patch).
    std::atomic<int>   fmAlg{4}, fmGrain{1}, fmLfo{3};
    /// YM2612 kit: sampled drums on the DAC, their kit, rate and mix.
    std::atomic<int>   dac{1}, dacKit{0}, dacRate{1}, dacMix{1};
    std::atomic<float> fmBright{0.5f}, fmBite{0.0f}, fmTrem{0.4f};
    std::atomic<int>   opDetune[GF_CHIP_FM_OPS] = {}, opKeys[GF_CHIP_FM_OPS] = {};
    std::atomic<int>   opTrem[GF_CHIP_FM_OPS] = {};
    std::atomic<float> opFade[GF_CHIP_FM_OPS] = {};
    std::atomic<int>   opRatio[GF_CHIP_FM_OPS] = {}, opWave[GF_CHIP_FM_OPS] = {};
    std::atomic<float> opLevel[GF_CHIP_FM_OPS] = {}, opAttack[GF_CHIP_FM_OPS] = {};
    std::atomic<float> opDecay[GF_CHIP_FM_OPS] = {}, opSustain[GF_CHIP_FM_OPS] = {};
    std::atomic<float> opRelease[GF_CHIP_FM_OPS] = {};
    // 6581: the voice (gf_chip_sid_patch).
    std::atomic<int>   sidWaves{GF_CHIP_SID_PULSE}, sidSync{0}, sidRing{0}, sidSemis{12};
    std::atomic<int>   sidAttack{0}, sidDecay{8}, sidSustain{10}, sidRelease{7};
    std::atomic<int>   sidFilter{0}, sidModel{0};
    std::atomic<float> sidPw{0.5f}, sidPwmDepth{0.0f}, sidPwmRate{0.4f};
    std::atomic<float> sidCutoff{0.6f}, sidRes{0.3f}, sidFenv{0.0f};
    std::atomic<bool>  muted{false};

    /// Bumped after every knob write; the audio thread rebuilds the chip's
    /// settings when it sees a new value. A knob written during that copy
    /// bumps it again, so the next block picks up the finished state.
    std::atomic<uint32_t> paramSeq{0};
    uint32_t seenParamSeq = 0;   ///< Audio thread only.

    /// Microtonal tuning, as in gfpa_riff.cpp: written entry by entry, then
    /// published by bumping [tuningSeq].
    std::atomic<float> tuningCents[128] = {};
    std::atomic<bool>  tuningSet{false};   ///< false = equal temperament.
    std::atomic<uint32_t> tuningSeq{0};
    uint32_t seenTuningSeq = 0;   ///< Audio thread only.
};

ChipSlot g_slots[kChipSlots];
std::mutex g_poolMutex;   ///< Serialises acquire/release (Dart isolate only).

bool validSlot(int slot) { return slot >= 0 && slot < kChipSlots; }

/// Queues [ev] for slot [s]; dropped when the ring is full (the audio thread
/// has stalled — losing a note beats blocking the UI).
void push(ChipSlot& s, const ChipEvent& ev) {
    const uint32_t h = s.head.load(std::memory_order_relaxed);
    if (h - s.tail.load(std::memory_order_acquire) >= kQueue) return;
    s.queue[h % kQueue] = ev;
    s.head.store(h + 1, std::memory_order_release);
}

/// Applies one controller: the two "all notes off" messages. The mod wheel
/// and the other knobs reach the chip through CC mappings on the Dart side.
void applyCc(gf_chip* c, int cc, int /*value*/) {
    if (cc == 120 || cc == 123) gf_chip_all_notes_off(c);
}

/// Audio thread: plays every queued event.
void drain(ChipSlot& s) {
    uint32_t t = s.tail.load(std::memory_order_relaxed);
    const uint32_t h = s.head.load(std::memory_order_acquire);
    for (; t != h; ++t) {
        const ChipEvent& ev = s.queue[t % kQueue];
        switch (ev.type) {
            case ChipEvent::NoteOn:  gf_chip_note_on(s.chip, ev.a, ev.b); break;
            case ChipEvent::NoteOff: gf_chip_note_off(s.chip, ev.a); break;
            case ChipEvent::Bend:    gf_chip_pitch_bend(s.chip, ev.f); break;
            case ChipEvent::Cc:      applyCc(s.chip, ev.a, ev.b); break;
        }
    }
    s.tail.store(t, std::memory_order_release);
}

/// Copies the scalar knobs of [s] into [p].
void readScalars(const ChipSlot& s, gf_chip_params& p) {
    p.model = s.model.load(std::memory_order_relaxed);
    p.channel = s.channel.load(std::memory_order_relaxed);
    p.duty = s.duty.load(std::memory_order_relaxed);
    p.noise_mode = s.noiseMode.load(std::memory_order_relaxed);
    p.env_loop = s.envLoop.load(std::memory_order_relaxed);
    p.volume = s.volume.load(std::memory_order_relaxed);
    p.vibrato = s.vibrato.load(std::memory_order_relaxed);
    p.glide = s.glide.load(std::memory_order_relaxed);
    p.sweep = s.sweep.load(std::memory_order_relaxed);
    p.arp = s.arp.load(std::memory_order_relaxed);
    p.tick_hz = s.tickHz.load(std::memory_order_relaxed);
    p.ay_env = s.ayEnv.load(std::memory_order_relaxed);
    p.ay_shape = s.ayShape.load(std::memory_order_relaxed);
    p.ay_follow = s.ayFollow.load(std::memory_order_relaxed);
    p.voices = s.voices.load(std::memory_order_relaxed);
    p.authentic_pitch = s.authentic.load(std::memory_order_relaxed);
    p.output_filter = s.outFilter.load(std::memory_order_relaxed);
    p.kit_pitch = s.kitPitch.load(std::memory_order_relaxed);
    p.bend_range = s.bendRange.load(std::memory_order_relaxed);
}

/// Copies the FM patch of [s] into [p].
void readFm(const ChipSlot& s, gf_chip_params& p) {
    p.fm.alg = s.fmAlg.load(std::memory_order_relaxed);
    p.fm.bright = s.fmBright.load(std::memory_order_relaxed);
    p.fm.bite = s.fmBite.load(std::memory_order_relaxed);
    p.fm_grain = s.fmGrain.load(std::memory_order_relaxed);
    p.dac = s.dac.load(std::memory_order_relaxed);
    p.dac_kit = s.dacKit.load(std::memory_order_relaxed);
    p.dac_rate = s.dacRate.load(std::memory_order_relaxed);
    p.dac_mix = s.dacMix.load(std::memory_order_relaxed);
    p.fm.lfo_rate = s.fmLfo.load(std::memory_order_relaxed);
    p.fm.tremolo = s.fmTrem.load(std::memory_order_relaxed);
    for (int k = 0; k < GF_CHIP_FM_OPS; ++k) {
        gf_chip_fm_op& o = p.fm.op[k];
        o.detune = s.opDetune[k].load(std::memory_order_relaxed);
        o.extinction = s.opFade[k].load(std::memory_order_relaxed);
        o.key_scale = s.opKeys[k].load(std::memory_order_relaxed);
        o.tremolo = s.opTrem[k].load(std::memory_order_relaxed);
        o.ratio = s.opRatio[k].load(std::memory_order_relaxed);
        o.level = s.opLevel[k].load(std::memory_order_relaxed);
        o.attack = s.opAttack[k].load(std::memory_order_relaxed);
        o.decay = s.opDecay[k].load(std::memory_order_relaxed);
        o.sustain = s.opSustain[k].load(std::memory_order_relaxed);
        o.release = s.opRelease[k].load(std::memory_order_relaxed);
        o.wave = s.opWave[k].load(std::memory_order_relaxed);
    }
}

/// Copies the 6581 voice of [s] into [p].
void readSid(const ChipSlot& s, gf_chip_params& p) {
    gf_chip_sid_patch& v = p.sid;
    v.waves = s.sidWaves.load(std::memory_order_relaxed);
    v.sync = s.sidSync.load(std::memory_order_relaxed);
    v.ring = s.sidRing.load(std::memory_order_relaxed);
    v.semis = s.sidSemis.load(std::memory_order_relaxed);
    v.attack = s.sidAttack.load(std::memory_order_relaxed);
    v.decay = s.sidDecay.load(std::memory_order_relaxed);
    v.sustain = s.sidSustain.load(std::memory_order_relaxed);
    v.release = s.sidRelease.load(std::memory_order_relaxed);
    v.filter = s.sidFilter.load(std::memory_order_relaxed);
    v.model8580 = s.sidModel.load(std::memory_order_relaxed);
    v.pw = s.sidPw.load(std::memory_order_relaxed);
    v.pwm_depth = s.sidPwmDepth.load(std::memory_order_relaxed);
    v.pwm_rate = s.sidPwmRate.load(std::memory_order_relaxed);
    v.cutoff = s.sidCutoff.load(std::memory_order_relaxed);
    v.resonance = s.sidRes.load(std::memory_order_relaxed);
    v.filter_env = s.sidFenv.load(std::memory_order_relaxed);
}

/// Copies the drawn wave, the drawn envelope and the arpeggio chord into [p].
void readTables(const ChipSlot& s, gf_chip_params& p) {
    for (int i = 0; i < GF_CHIP_WAVE_LEN; ++i)
        p.wave[i] = (unsigned char)s.wave[i].load(std::memory_order_relaxed);
    for (int i = 0; i < GF_CHIP_ENV_LEN; ++i)
        p.env[i] = (unsigned char)s.env[i].load(std::memory_order_relaxed);
    const Chord& c = kChordTable[s.chord.load(std::memory_order_relaxed)];
    p.arp_len = c.len;
    for (int i = 0; i < GF_CHIP_ARP_MAX; ++i) p.arp_steps[i] = i < c.len ? c.steps[i] : 0;
}

/// Audio thread: hands the knobs to the chip when one moved. Rebuilding the
/// chip's tables costs a few hundred operations, so it is not done per block.
void pushParams(ChipSlot& s) {
    const uint32_t seq = s.paramSeq.load(std::memory_order_acquire);
    if (seq == s.seenParamSeq) return;
    s.seenParamSeq = seq;
    gf_chip_params p;
    gf_chip_default_params(&p);
    readScalars(s, p);
    readTables(s, p);
    readFm(s, p);
    readSid(s, p);
    gf_chip_set_params(s.chip, &p);
}

/// Audio thread: hands a newly written tuning table to the chip.
void pushTuning(ChipSlot& s) {
    const uint32_t seq = s.tuningSeq.load(std::memory_order_acquire);
    if (seq == s.seenTuningSeq) return;
    s.seenTuningSeq = seq;
    if (!s.tuningSet.load(std::memory_order_relaxed)) {
        gf_chip_set_tuning(s.chip, nullptr);
        return;
    }
    float cents[128];
    for (int k = 0; k < 128; ++k) cents[k] = s.tuningCents[k].load(std::memory_order_relaxed);
    gf_chip_set_tuning(s.chip, cents);
}

/// Audio thread: a freshly acquired slot starts silent, without the events
/// its previous owner left behind.
void adoptGeneration(ChipSlot& s) {
    const uint32_t g = s.generation.load(std::memory_order_acquire);
    if (g == s.seenGeneration) return;
    s.seenGeneration = g;
    s.tail.store(s.discardBefore.load(std::memory_order_acquire),
                 std::memory_order_release);
    gf_chip_reset(s.chip);
}

/// Audio thread: follows the stream when it reopens at another rate.
void followRate(ChipSlot& s) {
    const float live = gfpa_stream_sample_rate();
    if (live <= 0.0f || live == s.rate) return;
    s.rate = live;
    gf_chip_set_sample_rate(s.chip, live);
}

/// Renders [n] frames of pool slot [slot] into [outL]/[outR]. A free slot,
/// or a muted one, writes silence (a muted chip keeps running underneath, so
/// unmuting mid-note does not restart anything).
void renderSlot(int slot, float* outL, float* outR, int32_t n) {
    ChipSlot& s = g_slots[slot];
    if (!s.inUse.load(std::memory_order_acquire) || !s.chip) {
        std::memset(outL, 0, sizeof(float) * (size_t)n);
        std::memset(outR, 0, sizeof(float) * (size_t)n);
        return;
    }
    adoptGeneration(s);
    followRate(s);
    pushParams(s);    // before the notes: a note played with a new channel
    pushTuning(s);    // must start on that channel
    drain(s);
    const bool muted = s.muted.load(std::memory_order_relaxed);
    float mono[kPiece];
    for (int32_t done = 0; done < n; done += kPiece) {
        const int len = (n - done < kPiece) ? (int)(n - done) : kPiece;
        gf_chip_process(s.chip, mono, len);
        for (int i = 0; i < len; ++i) {
            const float v = muted ? 0.0f : mono[i];
            outL[done + i] = v;
            outR[done + i] = v;
        }
    }
}

// One trampoline per slot: the desktop render signature carries no user data.
template <int N> void renderDesktop(float* l, float* r, int32_t n) { renderSlot(N, l, r, n); }
template <int N> void renderBus(float* l, float* r, int n, void*) { renderSlot(N, l, r, n); }

using DesktopFn = void (*)(float*, float*, int32_t);
using BusFn = void (*)(float*, float*, int, void*);

const DesktopFn kDesktopFns[kChipSlots] = {
    renderDesktop<0>, renderDesktop<1>, renderDesktop<2>, renderDesktop<3>,
    renderDesktop<4>, renderDesktop<5>, renderDesktop<6>, renderDesktop<7>};
const BusFn kBusFns[kChipSlots] = {
    renderBus<0>, renderBus<1>, renderBus<2>, renderBus<3>,
    renderBus<4>, renderBus<5>, renderBus<6>, renderBus<7>};

/// Default knob values, matching assets/plugins/chip.gfpd.
void resetKnobs(ChipSlot& s) {
    gf_chip_params p;
    gf_chip_default_params(&p);
    s.model.store(p.model);
    s.channel.store(p.channel);
    s.duty.store(p.duty);
    s.noiseMode.store(p.noise_mode);
    s.envLoop.store(p.env_loop);
    s.volume.store(p.volume);
    s.vibrato.store(p.vibrato);
    s.glide.store(p.glide);
    s.sweep.store(p.sweep);
    s.arp.store(p.arp);
    s.chord.store(0);
    s.tickHz.store(p.tick_hz);
    s.ayEnv.store(p.ay_env);
    s.ayShape.store(p.ay_shape);
    s.ayFollow.store(p.ay_follow);
    s.voices.store(p.voices);
    s.authentic.store(p.authentic_pitch);
    s.outFilter.store(p.output_filter);
    s.kitPitch.store(p.kit_pitch);
    s.bendRange.store(p.bend_range);
    for (int i = 0; i < GF_CHIP_WAVE_LEN; ++i) s.wave[i].store(p.wave[i]);
    for (int i = 0; i < GF_CHIP_ENV_LEN; ++i) s.env[i].store(p.env[i]);
    s.fmAlg.store(p.fm.alg);
    s.fmBright.store(p.fm.bright);
    s.fmBite.store(p.fm.bite);
    s.fmGrain.store(p.fm_grain);
    s.dac.store(p.dac);
    s.dacKit.store(p.dac_kit);
    s.dacRate.store(p.dac_rate);
    s.dacMix.store(p.dac_mix);
    s.fmLfo.store(p.fm.lfo_rate);
    s.fmTrem.store(p.fm.tremolo);
    for (int k = 0; k < GF_CHIP_FM_OPS; ++k) {
        const gf_chip_fm_op& o = p.fm.op[k];
        s.opDetune[k].store(o.detune);
        s.opFade[k].store(o.extinction);
        s.opKeys[k].store(o.key_scale);
        s.opTrem[k].store(o.tremolo);
        s.opRatio[k].store(o.ratio);
        s.opLevel[k].store(o.level);
        s.opAttack[k].store(o.attack);
        s.opDecay[k].store(o.decay);
        s.opSustain[k].store(o.sustain);
        s.opRelease[k].store(o.release);
        s.opWave[k].store(o.wave);
    }
    const gf_chip_sid_patch& v = p.sid;
    s.sidWaves.store(v.waves);
    s.sidSync.store(v.sync);
    s.sidRing.store(v.ring);
    s.sidSemis.store(v.semis);
    s.sidAttack.store(v.attack);
    s.sidDecay.store(v.decay);
    s.sidSustain.store(v.sustain);
    s.sidRelease.store(v.release);
    s.sidFilter.store(v.filter);
    s.sidModel.store(v.model8580);
    s.sidPw.store(v.pw);
    s.sidPwmDepth.store(v.pwm_depth);
    s.sidPwmRate.store(v.pwm_rate);
    s.sidCutoff.store(v.cutoff);
    s.sidRes.store(v.resonance);
    s.sidFenv.store(v.filter_env);
    s.muted.store(false);
    s.paramSeq.fetch_add(1, std::memory_order_release);
    // A new owner starts in equal temperament until its Xen says otherwise.
    s.tuningSet.store(false, std::memory_order_relaxed);
    s.tuningSeq.fetch_add(1, std::memory_order_release);
}

/// Rounds [v] and keeps it in [lo, hi].
int toInt(float v, int lo, int hi) {
    const int i = (int)(v + (v < 0.0f ? -0.5f : 0.5f));
    return i < lo ? lo : (i > hi ? hi : i);
}

/// Sets `wave_N` or `env_N` (one point of a drawn table). Returns false when
/// [id] is neither.
bool setTablePoint(ChipSlot& s, const char* id, float v) {
    const bool isWave = std::strncmp(id, "wave_", 5) == 0;
    const bool isEnv = std::strncmp(id, "env_", 4) == 0 && std::strcmp(id, "env_loop") != 0;
    if (!isWave && !isEnv) return false;
    const int i = std::atoi(id + (isWave ? 5 : 4));
    const int len = isWave ? GF_CHIP_WAVE_LEN : GF_CHIP_ENV_LEN;
    if (i < 0 || i >= len) return true;
    (isWave ? s.wave : s.env)[i].store(toInt(v, 0, 15));
    return true;
}

/// Sets `opN_field`, one setting of FM operator N (1-4). Returns false when
/// [id] is not one. Percent settings arrive as 0-100; the chip takes 0-1.
bool setOperator(ChipSlot& s, const char* id, float v) {
    if (std::strncmp(id, "op", 2) != 0 || id[2] < '1' || id[2] > '4' || id[3] != '_') return false;
    const int k = id[2] - '1';
    const char* f = id + 4;
    if      (std::strcmp(f, "ratio") == 0)   s.opRatio[k].store(toInt(v, 0, 15));
    else if (std::strcmp(f, "wave") == 0)    s.opWave[k].store(toInt(v, 0, 3));
    else if (std::strcmp(f, "level") == 0)   s.opLevel[k].store(v / 100.0f);
    else if (std::strcmp(f, "attack") == 0)  s.opAttack[k].store(v / 100.0f);
    else if (std::strcmp(f, "decay") == 0)   s.opDecay[k].store(v / 100.0f);
    else if (std::strcmp(f, "sustain") == 0) s.opSustain[k].store(v / 100.0f);
    else if (std::strcmp(f, "release") == 0) s.opRelease[k].store(v / 100.0f);
    else if (std::strcmp(f, "detune") == 0)  s.opDetune[k].store(toInt(v, -3, 3));
    else if (std::strcmp(f, "fade") == 0)    s.opFade[k].store(v / 100.0f);
    else if (std::strcmp(f, "keys") == 0)    s.opKeys[k].store(toInt(v, 0, 3));
    else if (std::strcmp(f, "trem") == 0)    s.opTrem[k].store(toInt(v, 0, 1));
    return true;
}

/// Sets or clears [bit] of [mask] from a switch's value.
void setBit(std::atomic<int>& mask, int bit, float v) {
    int cur = mask.load(std::memory_order_relaxed);
    cur = toInt(v, 0, 1) ? (cur | bit) : (cur & ~bit);
    mask.store(cur, std::memory_order_relaxed);
}

/// Sets `sid_*`, one setting of the 6581 voice. Returns false when [id] is
/// not one. Percent settings arrive in percent; the chip takes 0-1.
bool setSid(ChipSlot& s, const char* id, float v) {
    if (std::strncmp(id, "sid_", 4) != 0) return false;
    const char* f = id + 4;
    if      (std::strcmp(f, "tri") == 0)       setBit(s.sidWaves, GF_CHIP_SID_TRI, v);
    else if (std::strcmp(f, "saw") == 0)       setBit(s.sidWaves, GF_CHIP_SID_SAW, v);
    else if (std::strcmp(f, "pulse") == 0)     setBit(s.sidWaves, GF_CHIP_SID_PULSE, v);
    else if (std::strcmp(f, "noise") == 0)     setBit(s.sidWaves, GF_CHIP_SID_NOISE, v);
    else if (std::strcmp(f, "lp") == 0)        setBit(s.sidFilter, GF_CHIP_SID_LP, v);
    else if (std::strcmp(f, "bp") == 0)        setBit(s.sidFilter, GF_CHIP_SID_BP, v);
    else if (std::strcmp(f, "hp") == 0)        setBit(s.sidFilter, GF_CHIP_SID_HP, v);
    else if (std::strcmp(f, "sync") == 0)      s.sidSync.store(toInt(v, 0, 1));
    else if (std::strcmp(f, "ring") == 0)      s.sidRing.store(toInt(v, 0, 1));
    else if (std::strcmp(f, "semis") == 0)     s.sidSemis.store(toInt(v, 0, 24));
    else if (std::strcmp(f, "attack") == 0)    s.sidAttack.store(toInt(v, 0, 15));
    else if (std::strcmp(f, "decay") == 0)     s.sidDecay.store(toInt(v, 0, 15));
    else if (std::strcmp(f, "sustain") == 0)   s.sidSustain.store(toInt(v, 0, 15));
    else if (std::strcmp(f, "release") == 0)   s.sidRelease.store(toInt(v, 0, 15));
    else if (std::strcmp(f, "model") == 0)     s.sidModel.store(toInt(v, 0, 1));
    else if (std::strcmp(f, "pw") == 0)        s.sidPw.store(v / 100.0f);
    else if (std::strcmp(f, "pwm_depth") == 0) s.sidPwmDepth.store(v / 100.0f);
    else if (std::strcmp(f, "pwm_rate") == 0)  s.sidPwmRate.store(v / 100.0f);
    else if (std::strcmp(f, "cutoff") == 0)    s.sidCutoff.store(v / 100.0f);
    else if (std::strcmp(f, "res") == 0)       s.sidRes.store(v / 100.0f);
    else if (std::strcmp(f, "fenv") == 0)      s.sidFenv.store(v / 100.0f);
    return true;
}

/// Sets a selector or switch knob. Returns false when [id] is not one.
bool setChoice(ChipSlot& s, const char* id, float v) {
    if      (std::strcmp(id, "chip") == 0)       s.model.store(toInt(v, 0, GF_CHIP_MODEL_COUNT - 1));
    else if (std::strcmp(id, "channel") == 0)    s.channel.store(toInt(v, 0, GF_CHIP_CHANNEL_COUNT - 1));
    else if (std::strcmp(id, "duty") == 0)       s.duty.store(toInt(v, 0, 3));
    else if (std::strcmp(id, "noise_mode") == 0) s.noiseMode.store(toInt(v, 0, 1));
    else if (std::strcmp(id, "env_loop") == 0)   s.envLoop.store(toInt(v, 0, 1));
    else if (std::strcmp(id, "arp") == 0)        s.arp.store(toInt(v, 0, 1));
    else if (std::strcmp(id, "arp_chord") == 0)  s.chord.store(toInt(v, 0, kChords - 1));
    else if (std::strcmp(id, "tick_rate") == 0)  s.tickHz.store(toInt(v, 0, 1) ? 60 : 50);
    else if (std::strcmp(id, "ay_env") == 0)     s.ayEnv.store(toInt(v, 0, 1));
    else if (std::strcmp(id, "ay_shape") == 0)   s.ayShape.store(toInt(v, 0, GF_CHIP_AY_SHAPE_COUNT - 1));
    else if (std::strcmp(id, "ay_follow") == 0)  s.ayFollow.store(toInt(v, 0, 1));
    else if (std::strcmp(id, "voices") == 0)     s.voices.store(toInt(v, 0, 1) ? GF_CHIP_VOICES : 1);
    else if (std::strcmp(id, "authentic") == 0)  s.authentic.store(toInt(v, 0, 1));
    else if (std::strcmp(id, "out_filter") == 0) s.outFilter.store(toInt(v, 0, 1));
    else if (std::strcmp(id, "fm_alg") == 0)     s.fmAlg.store(toInt(v, 0, 7));
    else if (std::strcmp(id, "fm_grain") == 0)   s.fmGrain.store(toInt(v, 0, 1));
    else if (std::strcmp(id, "dac") == 0)        s.dac.store(toInt(v, 0, 1));
    else if (std::strcmp(id, "dac_kit") == 0)    s.dacKit.store(toInt(v, 0, 2));
    else if (std::strcmp(id, "dac_rate") == 0)   s.dacRate.store(toInt(v, 0, 3));
    else if (std::strcmp(id, "dac_mix") == 0)    s.dacMix.store(toInt(v, 0, 1));
    else if (std::strcmp(id, "fm_lfo") == 0)     s.fmLfo.store(toInt(v, 0, 7));
    else return false;
    return true;
}

/// Sets a continuous knob. Percent knobs arrive as 0-100; the chip takes 0-1.
void setLevel(ChipSlot& s, const char* id, float v) {
    if      (std::strcmp(id, "volume") == 0)     s.volume.store(v / 100.0f);
    else if (std::strcmp(id, "vibrato") == 0)    s.vibrato.store(v / 100.0f);
    else if (std::strcmp(id, "glide") == 0)      s.glide.store(v / 100.0f);
    else if (std::strcmp(id, "sweep") == 0)      s.sweep.store(v / 100.0f);
    else if (std::strcmp(id, "kit_pitch") == 0)  s.kitPitch.store(v);
    else if (std::strcmp(id, "bend_range") == 0) s.bendRange.store(v);
    else if (std::strcmp(id, "fm_bright") == 0)  s.fmBright.store(v / 100.0f);
    else if (std::strcmp(id, "fm_bite") == 0)    s.fmBite.store(v / 100.0f);
    else if (std::strcmp(id, "fm_trem") == 0)    s.fmTrem.store(v / 100.0f);
}

} // namespace

int gfpa_chip_acquire(float sampleRate) {
    std::lock_guard<std::mutex> lock(g_poolMutex);
    for (int i = 0; i < kChipSlots; ++i) {
        ChipSlot& s = g_slots[i];
        if (s.inUse.load(std::memory_order_acquire)) continue;
        if (!s.chip) {
            // The audio thread never touches a slot before inUse publishes
            // it, so creating the chip here is safe.
            const float live = gfpa_stream_sample_rate();
            const float rate = live > 0.0f ? live : sampleRate;
            s.chip = gf_chip_create(rate);
            if (!s.chip) return -1;
            s.rate = rate;
        }
        resetKnobs(s);
        s.discardBefore.store(s.head.load(std::memory_order_relaxed),
                              std::memory_order_release);
        s.generation.fetch_add(1, std::memory_order_acq_rel);
        s.inUse.store(true, std::memory_order_release);
        return i;
    }
    return -1;
}

void gfpa_chip_release(int slot) {
    if (!validSlot(slot)) return;
    std::lock_guard<std::mutex> lock(g_poolMutex);
    g_slots[slot].inUse.store(false, std::memory_order_release);
}

void gfpa_chip_slot_set_param(int slot, const char* id, float v) {
    if (!validSlot(slot) || !id) return;
    ChipSlot& s = g_slots[slot];
    if (!setTablePoint(s, id, v) && !setOperator(s, id, v) && !setSid(s, id, v) && !setChoice(s, id, v)) {
        setLevel(s, id, v);
    }
    s.paramSeq.fetch_add(1, std::memory_order_release);
}

void gfpa_chip_slot_set_muted(int slot, bool muted) {
    if (validSlot(slot)) g_slots[slot].muted.store(muted);
}

void gfpa_chip_slot_note_on(int slot, int note, int velocity) {
    if (!validSlot(slot)) return;
    push(g_slots[slot], {ChipEvent::NoteOn, (int16_t)note, (int16_t)velocity, 0.0f});
}

void gfpa_chip_slot_note_off(int slot, int note) {
    if (!validSlot(slot)) return;
    push(g_slots[slot], {ChipEvent::NoteOff, (int16_t)note, 0, 0.0f});
}

void gfpa_chip_slot_pitch_bend(int slot, float bend) {
    if (!validSlot(slot)) return;
    push(g_slots[slot], {ChipEvent::Bend, 0, 0, bend});
}

void gfpa_chip_slot_control_change(int slot, int cc, int value) {
    if (!validSlot(slot)) return;
    push(g_slots[slot], {ChipEvent::Cc, (int16_t)cc, (int16_t)value, 0.0f});
}

void gfpa_chip_slot_set_tuning(int slot, const double* cents) {
    if (!validSlot(slot)) return;
    ChipSlot& s = g_slots[slot];
    for (int k = 0; k < 128; ++k) {
        const float c = cents ? static_cast<float>(cents[k]) : 0.0f;
        s.tuningCents[k].store(c, std::memory_order_relaxed);
    }
    s.tuningSet.store(cents != nullptr, std::memory_order_relaxed);
    s.tuningSeq.fetch_add(1, std::memory_order_release);
}

void* gfpa_chip_slot_render_fn(int slot) {
    return validSlot(slot) ? reinterpret_cast<void*>(kDesktopFns[slot]) : nullptr;
}

void* gfpa_chip_slot_bus_render_fn(int slot) {
    return validSlot(slot) ? reinterpret_cast<void*>(kBusFns[slot]) : nullptr;
}
