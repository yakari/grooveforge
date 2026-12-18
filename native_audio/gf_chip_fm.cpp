// gf_chip_fm.cpp — The FM chips of the Chip module. See gf_chip_fm.h.

#include "gf_chip_fm.h"

// ymfm is built here, in this one translation unit, so every build that
// lists gf_chip_fm.cpp gets it without listing its files.
#include "third_party/ymfm_unity.h"

#include <cmath>
#include <cstring>
#include <new>

namespace {

// ─── The chips ──────────────────────────────────────────────────────────────

/// Master clocks of the machines that carried them: the YM2612's in a 16-bit
/// console (NTSC), the YM3812's on a PC sound card.
constexpr uint32_t kOpnClock = 7670453;
constexpr uint32_t kOplClock = 3579545;

/// Output scale, from the chips' 16-bit output to the module's level: one
/// carrier at full level and velocity peaks near 0.3, the level of one
/// voice of the other chips (VOICE_GAIN in gf_chip.c). Measured by
/// gf_chip_smoke_test.
constexpr float kOpnGain = 1.0f / 32768.0f * 1.8f;
constexpr float kOplGain = 1.0f / 32768.0f * 2.4f;

/// An operator this far down (in ymfm's attenuation units, 0.094 dB each:
/// 0x340 is 78 dB) counts as silent.
constexpr uint32_t kSilentAttenuation = 0x340;

/// ymfm asks its host for timers and interrupts; the Chip module needs none.
struct Host : ymfm::ymfm_interface {};

/// The chips, opened up: ymfm keeps its engine protected, and the idle
/// detection needs to read the operators' envelopes.
struct Opn : ymfm::ym2612 {
    explicit Opn(ymfm::ymfm_interface& h) : ymfm::ym2612(h) {}
    ymfm::ym2612::fm_engine& engine() { return m_fm; }
};
struct OpnClean : ymfm::ym3438 {
    explicit OpnClean(ymfm::ymfm_interface& h) : ymfm::ym3438(h) {}
    ymfm::ym2612::fm_engine& engine() { return m_fm; }
};
struct Opl : ymfm::ym3812 {
    explicit Opl(ymfm::ymfm_interface& h) : ymfm::ym3812(h) {}
    ymfm::ym3812::fm_engine& engine() { return m_fm; }
};

/// Who modulates whom, for the eight YM2612 algorithms: a bit per carrier
/// (bit 0 = operator 1). From the YM2612 manual's algorithm chart.
constexpr uint8_t kOpnCarriers[8] = {0x8, 0x8, 0x8, 0x8, 0xA, 0xE, 0xE, 0xF};

/// Register offset of operators 1 to 4 within a YM2612 channel's block: the
/// chip stores them in the order 1, 3, 2, 4.
constexpr int kOpnOpOffset[4] = {0, 8, 4, 12};

/// YM3812: the modulator slot of each channel (its carrier is 3 further).
constexpr int kOplSlot[9] = {0, 1, 2, 8, 9, 10, 16, 17, 18};

// ─── The resampler ──────────────────────────────────────────────────────────

/// Taps of the interpolation filter, and the fractional positions it is
/// tabulated at (linearly interpolated between).
constexpr int kTaps = 32;
constexpr int kPhases = 64;

constexpr double kPi = 3.14159265358979323846;

/// Zeroth-order modified Bessel function, for the Kaiser window.
double besselI0(double x) {
    double sum = 1.0, term = 1.0;
    for (int k = 1; k < 30; ++k) {
        term *= (x / (2.0 * k)) * (x / (2.0 * k));
        sum += term;
        if (term < 1e-12 * sum) break;
    }
    return sum;
}

} // namespace

struct gf_chip_fm {
    Host hostOpn, hostClean, hostOpl;
    Opn* opn = nullptr;
    OpnClean* clean = nullptr;
    Opl* opl = nullptr;
    int kind = GF_CHIP_FM_YM2612;

    int keyed[GF_CHIP_FM_MAX_CHANNELS] = {};   ///< 1 while a key is down.
    uint8_t oplB0[GF_CHIP_FM_MAX_CHANNELS] = {}; ///< YM3812: block and F-number
                                               ///< high bits, without key-on.
    /// A key on that waits for the next chip sample. The chip restarts an
    /// envelope only when it sees the key go from off to on between two of
    /// its samples, so a retrigger on a sounding channel writes the key off
    /// at once and the key on one chip sample later.
    int pendingOn[GF_CHIP_FM_MAX_CHANNELS] = {};
    int anyPending = 0;
    int running = 0;     ///< 0 = idle: not clocked.

    /// The sampled drums that play on the YM2612's DAC, in place of channel
    /// 6; NULL when the channel plays FM. Owned by the caller.
    gf_chip_dac_player* dac = nullptr;
    int dacLast = 0;     ///< The last value written to the DAC, -128..127.

    // Resampler: chip samples to device samples.
    double chipRate = 0.0;
    double outRate = 48000.0;
    double step = 1.0;   ///< Chip samples per device sample.
    double frac = 0.0;   ///< Position between the two newest chip samples.
    float hist[kTaps * 2] = {}; ///< The last kTaps chip samples, twice over,
                                ///< so a window is always contiguous.
    int histPos = 0;
    float kern[kPhases + 1][kTaps] = {};
};

namespace {

// ─── Register writes ────────────────────────────────────────────────────────

/// Writes [value] into register [reg] of the YM2612 (either flavour): port 0
/// holds channels 1-3 and the global registers, port 1 channels 4-6.
void opnWrite(gf_chip_fm* f, int port, int reg, int value) {
    ymfm::ym2612& c = f->kind == GF_CHIP_FM_YM3438 ? static_cast<ymfm::ym2612&>(*f->clean)
                                                   : static_cast<ymfm::ym2612&>(*f->opn);
    c.write(port * 2, (uint8_t)reg);
    c.write(port * 2 + 1, (uint8_t)value);
}

/// Writes a YM2612 channel register: [reg] is the channel 1 address.
void opnChannelWrite(gf_chip_fm* f, int ch, int reg, int value) {
    opnWrite(f, ch >= 3 ? 1 : 0, reg + ch % 3, value);
}

void oplWrite(gf_chip_fm* f, int reg, int value) {
    f->opl->write(0, (uint8_t)reg);
    f->opl->write(1, (uint8_t)value);
}

int clampi(int x, int lo, int hi) { return x < lo ? lo : (x > hi ? hi : x); }

float clampf(float x, float lo, float hi) { return x < lo ? lo : (x > hi ? hi : x); }

/// Attenuation steps (0.75 dB each) for an operator: its level, Brillance on
/// a modulator, velocity on a carrier. [span] is how many steps the level
/// knob covers; [top] the chip's largest value (silence).
int attenuation(const gf_chip_fm_op& o, int carrier, float bright, float velf, int span, int top) {
    if (o.level < 0.005f) return top;
    float steps = (1.0f - clampf(o.level, 0.0f, 1.0f)) * span;
    if (carrier) steps += (1.0f - clampf(velf, 0.0f, 1.0f)) * span * 0.4f;
    else steps += (0.5f - clampf(bright, 0.0f, 1.0f)) * span * 0.6f;
    return clampi((int)lroundf(steps), 0, top);
}

/// A 0-1 time knob as one of the chip's rates, [top] being instant. The
/// rates are roughly logarithmic in time, so the square root spreads the
/// knob evenly across what the ear hears.
int rate(float t, int top, int slowest) {
    const float s = std::sqrt(clampf(t, 0.0f, 1.0f));
    return clampi(top - (int)lroundf(s * (top - slowest)), slowest, top);
}

/// The YM2612's release field for a Release knob: one step faster than the
/// YM3812's for the same knob. At equal fields the YM2612's release lasts
/// twice as long (measured through ymfm: field 10 is 880 ms on the YM2612,
/// 440 ms on the YM3812), and each step halves it, so this gives both chips
/// the same time for the same knob.
int opnRelease(float t) {
    return clampi(rate(t, 15, 1) + 1, 1, 15);
}

/// The YM2612's detune field for [dt] (-3..3): 1-3 sharpen, 5-7 flatten.
int opnDetune(int dt) {
    dt = clampi(dt, -3, 3);
    return dt >= 0 ? dt : 4 - dt;
}

/// The YM2612's second decay rate for an Extinction knob: 0 holds the
/// sustain, the knob's top fades it fastest.
int extinctionRate(float e) {
    if (e < 0.005f) return 0;
    return rate(1.0f - e, 31, 1);
}

/// The YM3812's key scale level bits for a 0-3 tracking amount: 0, 1.5, 3
/// and 6 dB an octave (the register orders them 0, 3, 1.5, 6).
int oplKeyScaleLevel(int ks) {
    static const int kBits[4] = {0, 2, 1, 3};
    return kBits[clampi(ks, 0, 3)];
}

/// Operator [i] of YM2612 channel [ch].
void opnOperator(gf_chip_fm* f, int ch, int i, const gf_chip_fm_patch* p, float velf) {
    const gf_chip_fm_op& o = p->op[i];
    const int carrier = (kOpnCarriers[clampi(p->alg, 0, 7)] >> i) & 1;
    const int off = kOpnOpOffset[i];
    const int tl = attenuation(o, carrier, p->bright, velf, 72, 127);
    const int sl = clampi((int)lroundf((1.0f - clampf(o.sustain, 0.0f, 1.0f)) * 15.0f), 0, 15);
    const int ks = clampi(o.key_scale, 0, 3) << 6;
    const int am = o.tremolo ? 0x80 : 0;
    opnChannelWrite(f, ch, 0x30 + off, (opnDetune(o.detune) << 4) | clampi(o.ratio, 0, 15));
    opnChannelWrite(f, ch, 0x40 + off, tl);                               // total level
    opnChannelWrite(f, ch, 0x50 + off, ks | rate(o.attack, 31, 4));       // key scale, attack
    opnChannelWrite(f, ch, 0x60 + off, am | rate(o.decay, 31, 3));        // tremolo, decay to sustain
    opnChannelWrite(f, ch, 0x70 + off, extinctionRate(o.extinction));     // fade while held
    opnChannelWrite(f, ch, 0x80 + off, (sl << 4) | opnRelease(o.release));
    opnChannelWrite(f, ch, 0x90 + off, 0);                                // no SSG envelope
}

/// Operator [i] (0 = modulator, 1 = carrier) of YM3812 channel [ch].
void oplOperator(gf_chip_fm* f, int ch, int i, const gf_chip_fm_patch* p, float velf) {
    const gf_chip_fm_op& o = p->op[i];
    const int carrier = i == 1 || p->alg == 1;
    const int slot = kOplSlot[ch] + (i ? 3 : 0);
    const int tl = attenuation(o, carrier, p->bright, velf, 48, 63);
    const int sl = clampi((int)lroundf((1.0f - clampf(o.sustain, 0.0f, 1.0f)) * 15.0f), 0, 15);
    // Tremolo, vibrato, sustaining (or fading) envelope, faster envelopes up
    // high, multiple.
    const int am = o.tremolo ? 0x80 : 0;
    const int vib = p->vibrato > 0.005f ? 0x40 : 0;
    const int egt = o.extinction > 0.005f ? 0 : 0x20;
    const int ksr = o.key_scale >= 2 ? 0x10 : 0;
    oplWrite(f, 0x20 + slot, am | vib | egt | ksr | clampi(o.ratio, 0, 15));
    oplWrite(f, 0x40 + slot, (oplKeyScaleLevel(o.key_scale) << 6) | tl);
    oplWrite(f, 0x60 + slot, (rate(o.attack, 15, 2) << 4) | rate(o.decay, 15, 1));
    oplWrite(f, 0x80 + slot, (sl << 4) | rate(o.release, 15, 1));
    oplWrite(f, 0xE0 + slot, clampi(o.wave, 0, 3));
}

/// Resets the chip [kind] to a quiet, known state: no LFO, normal channel 3,
/// the DAC off, every channel to both speakers (YM2612); waveforms enabled,
/// no rhythm mode (YM3812).
void initChip(gf_chip_fm* f, int kind) {
    f->kind = kind;
    if (kind == GF_CHIP_FM_YM3812) {
        f->opl->reset();
        oplWrite(f, 0x01, 0x20);
        oplWrite(f, 0xBD, 0x00);
        return;
    }
    if (kind == GF_CHIP_FM_YM3438) f->clean->reset();
    else f->opn->reset();
    opnWrite(f, 0, 0x22, 0x00);
    opnWrite(f, 0, 0x27, 0x00);
    // Register 0x2B bit 7 hands channel 6 to the DAC; 0x2A is its value,
    // offset binary (0x80 = silence).
    opnWrite(f, 0, 0x2B, f->dac ? 0x80 : 0x00);
    opnWrite(f, 0, 0x2A, 0x80);
    f->dacLast = 0;
    for (int ch = 0; ch < 6; ++ch) opnChannelWrite(f, ch, 0xB4, 0xC0);
}

/// 1 when the sampled drums play: a player is set and the chip is a YM2612.
int dacOn(const gf_chip_fm* f) { return f->dac && f->kind != GF_CHIP_FM_YM3812; }

/// Moves the DAC to the player's value for this chip sample. The register
/// is written only when the value changes: the player holds it between
/// its own ticks, as a sound driver's timer did.
void clockDac(gf_chip_fm* f) {
    const int v = gf_chip_dac_next(f->dac, f->chipRate);
    if (v == f->dacLast) return;
    opnWrite(f, 0, 0x2A, (v + 128) & 0xFF);
    f->dacLast = v;
}

/// Builds the resampler's table for the current rates. Its cut-off sits
/// below both Nyquist frequencies, so nothing above the device's folds back
/// and nothing above the chip's (its own images) is let through.
void buildKernel(gf_chip_fm* f) {
    f->step = f->chipRate / f->outRate;
    const double fc = 0.5 * 0.92 * (f->outRate < f->chipRate ? f->outRate / f->chipRate : 1.0);
    const double beta = 8.0, half = kTaps / 2.0, norm = besselI0(beta);
    for (int p = 0; p <= kPhases; ++p) {
        double sum = 0.0;
        double row[kTaps];
        for (int j = 0; j < kTaps; ++j) {
            // Distance, in chip samples, from tap j to the output instant.
            const double t = j - half + (double)p / kPhases;
            const double x = 2.0 * fc * t;
            const double sinc = std::fabs(x) < 1e-9 ? 1.0 : std::sin(kPi * x) / (kPi * x);
            const double r = t / half;
            const double win = std::fabs(r) >= 1.0 ? 0.0 : besselI0(beta * std::sqrt(1.0 - r * r)) / norm;
            row[j] = 2.0 * fc * sinc * win;
            sum += row[j];
        }
        // Unity gain at every phase: no ripple at the chip's rate.
        for (int j = 0; j < kTaps; ++j) f->kern[p][j] = (float)(row[j] / sum);
    }
}

/// Writes channel [ch]'s key bit.
void writeKey(gf_chip_fm* f, int ch, int on) {
    if (f->kind == GF_CHIP_FM_YM3812) {
        oplWrite(f, 0xB0 + ch, f->oplB0[ch] | (on ? 0x20 : 0));
        return;
    }
    // Register 0x28: the four operator bits, then the channel code, which
    // skips 3 between the two halves of the chip.
    const int code = ch < 3 ? ch : ch + 1;
    opnWrite(f, 0, 0x28, (on ? 0xF0 : 0x00) | code);
}

/// Writes the key ons that waited for a chip sample (see pendingOn).
void flushPending(gf_chip_fm* f) {
    f->anyPending = 0;
    for (int ch = 0; ch < GF_CHIP_FM_MAX_CHANNELS; ++ch) {
        if (!f->pendingOn[ch]) continue;
        f->pendingOn[ch] = 0;
        writeKey(f, ch, 1);
    }
}

/// One mono chip sample, scaled.
float chipSample(gf_chip_fm* f) {
    if (f->kind == GF_CHIP_FM_YM3812) {
        ymfm::ym3812::output_data o;
        f->opl->generate(&o);
        return (float)o.data[0] * kOplGain;
    }
    ymfm::ym2612::output_data o;
    if (f->kind == GF_CHIP_FM_YM3438) f->clean->generate(&o);
    else f->opn->generate(&o);
    return (float)(o.data[0] + o.data[1]) * 0.5f * kOpnGain;
}

/// Pushes one chip sample into the resampler's history.
void pushSample(gf_chip_fm* f, float s) {
    f->hist[f->histPos] = s;
    f->hist[f->histPos + kTaps] = s;
    f->histPos = (f->histPos + 1) % kTaps;
}

/// One device sample out of the history, at the current fraction.
float resampled(const gf_chip_fm* f) {
    // The window holds the kTaps newest chip samples, oldest first.
    const float* x = f->hist + f->histPos;
    const double pf = (1.0 - f->frac) * kPhases;
    const int p0 = (int)pf;
    const float w = (float)(pf - p0);
    const float* k0 = f->kern[p0];
    const float* k1 = f->kern[p0 < kPhases ? p0 + 1 : p0];
    float acc = 0.0f;
    for (int j = 0; j < kTaps; ++j) acc += x[j] * (k0[j] + (k1[j] - k0[j]) * w);
    return acc;
}

/// The engine behind the chip that plays.
template <typename Fn> auto withEngine(gf_chip_fm* f, Fn fn) -> decltype(fn(f->opn->engine())) {
    if (f->kind == GF_CHIP_FM_YM3812) return fn(f->opl->engine());
    if (f->kind == GF_CHIP_FM_YM3438) return fn(f->clean->engine());
    return fn(f->opn->engine());
}

/// 1 when channel [ch]'s operators have all decayed.
template <typename Engine> int engineChannelSilent(Engine& e, int ch) {
    auto* chan = e.debug_channel((uint32_t)ch);
    if (!chan) return 1;
    for (uint32_t i = 0; i < 4; ++i) {
        auto* op = chan->debug_operator(i);
        if (op && op->debug_eg_attenuation() < kSilentAttenuation) return 0;
    }
    return 1;
}

/// 1 when the operators of channel [ch] heard in algorithm [alg] have all
/// decayed. ymfm keeps a channel's operators in algorithm order (1-4, or
/// modulator then carrier on the YM3812), the order gf_chip_fm_is_carrier
/// counts in.
template <typename Engine> int engineCarriersSilent(Engine& e, int kind, int ch, int alg) {
    auto* chan = e.debug_channel((uint32_t)ch);
    if (!chan) return 1;
    for (uint32_t i = 0; i < 4; ++i) {
        if (!gf_chip_fm_is_carrier(kind, alg, (int)i)) continue;
        auto* op = chan->debug_operator(i);
        if (op && op->debug_eg_attenuation() < kSilentAttenuation) return 0;
    }
    return 1;
}

/// The quietest a carrier of channel [ch] (algorithm [alg]) can be before
/// the YM2612's DAC ladder takes over: in ymfm's attenuation units
/// (0.09375 dB; 1023 = silence), envelope plus total level. The ladder adds
/// a fixed step of 4 to each channel's 9-bit output (peak 255), whatever its
/// sign: a fading note at -36 dB and below turns into a square buzz at that
/// step's level, held until the envelope is fully closed.
constexpr uint32_t kLadderTakesOver = 416;  // about -39 dB

/// The least attenuated carrier of channel [ch] in algorithm [alg], ymfm
/// units (envelope plus total level).
template <typename Engine> uint32_t engineCarrierAttenuation(Engine& e, int kind, int ch, int alg) {
    auto* chan = e.debug_channel((uint32_t)ch);
    if (!chan) return 0x3FF;
    uint32_t least = 0x3FF;
    for (uint32_t i = 0; i < 4; ++i) {
        if (!gf_chip_fm_is_carrier(kind, alg, (int)i)) continue;
        auto* op = chan->debug_operator(i);
        if (!op) continue;
        const uint32_t att = op->debug_eg_attenuation() + op->debug_cache().total_level;
        if (att < least) least = att;
    }
    return least;
}

/// 1 when no key is down and every channel has decayed: the chip can stop.
int allSilent(gf_chip_fm* f) {
    if (dacOn(f) && gf_chip_dac_busy(f->dac)) return 0;
    const int n = gf_chip_fm_channels(f->kind);
    for (int ch = 0; ch < n; ++ch) {
        if (f->keyed[ch] || !gf_chip_fm_channel_silent(f, ch)) return 0;
    }
    return 1;
}

} // namespace

extern "C" {

gf_chip_fm* gf_chip_fm_create(float out_rate) {
    gf_chip_fm* f = new (std::nothrow) gf_chip_fm();
    if (!f) return nullptr;
    f->opn = new (std::nothrow) Opn(f->hostOpn);
    f->clean = new (std::nothrow) OpnClean(f->hostClean);
    f->opl = new (std::nothrow) Opl(f->hostOpl);
    if (!f->opn || !f->clean || !f->opl) {
        gf_chip_fm_destroy(f);
        return nullptr;
    }
    f->outRate = out_rate > 0.0f ? out_rate : 48000.0;
    f->chipRate = f->opn->sample_rate(kOpnClock);
    initChip(f, GF_CHIP_FM_YM2612);
    buildKernel(f);
    return f;
}

void gf_chip_fm_destroy(gf_chip_fm* f) {
    if (!f) return;
    delete f->opn;
    delete f->clean;
    delete f->opl;
    delete f;
}

void gf_chip_fm_set_rate(gf_chip_fm* f, float out_rate) {
    if (out_rate <= 0.0f || out_rate == f->outRate) return;
    f->outRate = out_rate;
    buildKernel(f);
}

void gf_chip_fm_select(gf_chip_fm* f, int kind) {
    kind = clampi(kind, 0, GF_CHIP_FM_KIND_COUNT - 1);
    if (kind == f->kind) return;
    initChip(f, kind);
    f->chipRate = kind == GF_CHIP_FM_YM3812 ? f->opl->sample_rate(kOplClock)
                                             : f->opn->sample_rate(kOpnClock);
    gf_chip_fm_reset(f);
    buildKernel(f);
}

int gf_chip_fm_kind_of(const gf_chip_fm* f) { return f->kind; }

int gf_chip_fm_channels(int kind) { return kind == GF_CHIP_FM_YM3812 ? 9 : 6; }

int gf_chip_fm_is_carrier(int kind, int alg, int op) {
    if (op < 0 || op >= GF_CHIP_FM_OPS) return 0;
    if (kind == GF_CHIP_FM_YM3812) return op == 1 || (alg == 1 && op == 0);
    return (kOpnCarriers[clampi(alg, 0, 7)] >> op) & 1;
}

void gf_chip_fm_reset(gf_chip_fm* f) {
    initChip(f, f->kind);
    std::memset(f->keyed, 0, sizeof(f->keyed));
    std::memset(f->pendingOn, 0, sizeof(f->pendingOn));
    f->anyPending = 0;
    std::memset(f->oplB0, 0, sizeof(f->oplB0));
    std::memset(f->hist, 0, sizeof(f->hist));
    f->histPos = 0;
    f->frac = 0.0;
    f->running = 0;
}

void gf_chip_fm_set_patch(gf_chip_fm* f, int ch, const gf_chip_fm_patch* p, float velf) {
    if (ch < 0 || ch >= gf_chip_fm_channels(f->kind) || !p) return;
    const int fb = clampi((int)lroundf(clampf(p->bite, 0.0f, 1.0f) * 7.0f), 0, 7);
    if (f->kind == GF_CHIP_FM_YM3812) {
        for (int i = 0; i < 2; ++i) oplOperator(f, ch, i, p, velf);
        oplWrite(f, 0xC0 + ch, (fb << 1) | (p->alg == 1 ? 1 : 0));
        // The LFO's depths are the chip's, not the channel's.
        oplWrite(f, 0xBD, (p->tremolo >= 0.5f ? 0x80 : 0) | (p->vibrato > 0.5f ? 0x40 : 0));
        return;
    }
    for (int i = 0; i < 4; ++i) opnOperator(f, ch, i, p, velf);
    opnChannelWrite(f, ch, 0xB0, (fb << 3) | clampi(p->alg, 0, 7));
    // The LFO: one speed for the chip, its depths per channel (both
    // speakers on).
    const int ams = clampi((int)lroundf(clampf(p->tremolo, 0.0f, 1.0f) * 3.0f), 0, 3);
    const int pms = clampi((int)lroundf(clampf(p->vibrato, 0.0f, 1.0f) * 7.0f), 0, 7);
    // The LFO runs only when something listens to it.
    int heard = pms > 0;
    for (int i = 0; i < 4; ++i) heard |= ams > 0 && p->op[i].tremolo;
    opnWrite(f, 0, 0x22, heard ? 0x08 | clampi(p->lfo_rate, 0, 7) : 0x00);
    opnChannelWrite(f, ch, 0xB4, 0xC0 | (ams << 4) | pms);
}

double gf_chip_fm_set_hz(gf_chip_fm* f, int ch, double hz) {
    if (ch < 0 || ch >= gf_chip_fm_channels(f->kind) || !(hz > 0.0)) return 0.0;
    // Pitch is an F-number (11 bits on the YM2612, 10 on the YM3812) times a
    // power of two, the block. The lowest block that fits keeps the most
    // F-number bits, so the finest pitch.
    const int opl = f->kind == GF_CHIP_FM_YM3812;
    const double fs = f->chipRate;
    const int maxF = opl ? 1023 : 2047;
    const int shift = opl ? 20 : 21;
    int block = 0;
    double fn = hz * std::ldexp(1.0, shift) / fs;
    while (fn > maxF && block < 7) {
        ++block;
        fn *= 0.5;
    }
    if (fn > maxF) return 0.0;   // above the chip's range
    const int fnum = clampi((int)lround(fn), 1, maxF);
    if (opl) {
        f->oplB0[ch] = (uint8_t)((block << 2) | (fnum >> 8));
        oplWrite(f, 0xA0 + ch, fnum & 0xFF);
        oplWrite(f, 0xB0 + ch, f->oplB0[ch] | (f->keyed[ch] ? 0x20 : 0));
    } else {
        // The high byte first: the chip latches it until the low byte lands.
        opnChannelWrite(f, ch, 0xA4, (block << 3) | (fnum >> 8));
        opnChannelWrite(f, ch, 0xA0, fnum & 0xFF);
    }
    return fnum * fs / std::ldexp(1.0, shift - block);
}

void gf_chip_fm_key(gf_chip_fm* f, int ch, int on) {
    if (ch < 0 || ch >= gf_chip_fm_channels(f->kind)) return;
    const int retrigger = on && f->keyed[ch];
    f->keyed[ch] = on ? 1 : 0;
    f->pendingOn[ch] = 0;
    if (on) f->running = 1;
    if (retrigger) {
        writeKey(f, ch, 0);
        f->pendingOn[ch] = 1;
        f->anyPending = 1;
        return;
    }
    writeKey(f, ch, on);
}

int gf_chip_fm_channel_silent(gf_chip_fm* f, int ch) {

    if (ch < 0 || ch >= gf_chip_fm_channels(f->kind)) return 1;
    return withEngine(f, [ch](auto& e) { return engineChannelSilent(e, ch); });
}

int gf_chip_fm_carriers_silent(gf_chip_fm* f, int ch, int alg) {
    if (ch < 0 || ch >= gf_chip_fm_channels(f->kind)) return 1;
    const int kind = f->kind;
    return withEngine(f, [kind, ch, alg](auto& e) { return engineCarriersSilent(e, kind, ch, alg); });
}

void gf_chip_fm_end_tail(gf_chip_fm* f, int ch, int alg) {
    if (f->kind != GF_CHIP_FM_YM2612 || ch < 0 || ch >= 6 || f->keyed[ch]) return;
    const int kind = f->kind;
    const uint32_t least = withEngine(f, [kind, ch, alg](auto& e) { return engineCarrierAttenuation(e, kind, ch, alg); });
    if (least < kLadderTakesOver) return;
    // The fastest release on every operator: the buzz stops within a few
    // milliseconds. The next note's patch writes the release back.
    for (int i = 0; i < 4; ++i) opnChannelWrite(f, ch, 0x80 + kOpnOpOffset[i], 0xFF);
}

void gf_chip_fm_render(gf_chip_fm* f, float* out, int n) {
    if (!f->running) return;
    for (int i = 0; i < n; ++i) {
        // Clock the chip until the output instant falls between its two
        // newest samples, then interpolate.
        f->frac += f->step;
        while (f->frac >= 1.0) {
            if (dacOn(f)) clockDac(f);
            pushSample(f, chipSample(f));
            if (f->anyPending) flushPending(f);
            f->frac -= 1.0;
        }
        out[i] += resampled(f);
    }
    // Checked once a block: a chip that has gone quiet stops costing.
    if (allSilent(f)) {
        f->running = 0;
        std::memset(f->hist, 0, sizeof(f->hist));
    }
}

int gf_chip_fm_debug_running(const gf_chip_fm* f) { return f->running; }

void gf_chip_fm_set_dac(gf_chip_fm* f, gf_chip_dac_player* p) {
    if (f->dac == p) return;
    f->dac = p;
    if (f->kind == GF_CHIP_FM_YM3812) return;
    opnWrite(f, 0, 0x2B, p ? 0x80 : 0x00);
    opnWrite(f, 0, 0x2A, 0x80);
    f->dacLast = 0;
}

void gf_chip_fm_wake(gf_chip_fm* f) { f->running = 1; }

} // extern "C"
