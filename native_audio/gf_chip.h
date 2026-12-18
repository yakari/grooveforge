// gf_chip.h — Chip: the sound chips of 8-bit consoles and home computers.
//
// One Chip plays one channel of one chip, as one instrument of a tracker
// does: a pulse of the 2A03, the drawable wave of the LR35902, the noise of
// the SN76489, and so on. A band of several Chips makes a whole chip.
//
// The chips, named by chip rather than by the machines that carried them:
//
//   - **2A03**: two pulses with four duty cycles, a triangle in 32 steps, a
//     noise with a long and a short (metallic) sequence.
//   - **LR35902** (its sound unit): two pulses, a wave channel playing 32
//     four-bit points drawn by the player, a noise with a 15-bit and a 7-bit
//     sequence.
//   - **SN76489**: three square waves at 50 %, a noise, white or periodic,
//     whose rate follows the note (its "tone 3" mode), so the periodic noise
//     plays in tune.
//   - **AY-3-8910**: three square waves, a noise, tone and noise mixed on the
//     same channel, and a hardware envelope that can run at the note's pitch
//     (the "buzzer" bass).
//   - **YM2612** and **YM3812**: the FM chips, run by ymfm (gf_chip_fm.h).
//     Their FM channel plays a patch of four (YM2612) or two (YM3812)
//     operators; with several voices, each note takes one of the chip's own
//     channels (six or nine). The tracker's frame effects (arpeggio,
//     vibrato, glide, sweep) move their pitch registers once a frame, as a
//     tracker driving the chip did; the envelopes are the chip's own.
//   - **6581**: the home computer chip with a real filter, an in-house model
//     (gf_chip_sid.h): four waves that combine, sync, ring modulation, the
//     chip's ADSR and a resonant filter, low, band and high pass. Its Voice
//     channel runs at audio rate; the tracker's frame effects move its pitch
//     and its pulse width once a frame. Its kit is the square-wave chips'.
//
// What is the chip's, and what is the tracker's:
//
//   - The chip: waveforms (stepped tables), 16 volume levels through each
//     chip's own DAC curve (linear, logarithmic, or the 2A03's compressing
//     mixer), the noise shift registers, the period registers whose integer
//     steps put high notes slightly out of tune ("authentic pitch"), and the
//     output filters of the machine (the 2A03's are documented; the others
//     are approximations).
//   - The tracker: everything moves once per frame (50 or 60 times a
//     second): the 16-step volume envelope, the fast arpeggio, the
//     vibrato, the glide and the pitch sweep. That frame stepping is part of
//     the sound.
//   - The kit: General MIDI drum notes play drums built from the chip's own
//     channels (a falling triangle for the kick, noise for the hats).
//
// Aliasing. A stepped wave computed naively at 48 kHz folds its harmonics
// back into the audible band, which sounds harsh and out of tune on high
// notes. Every step of a tonal table is band-limited with a two-sample
// polynomial BLEP (Välimäki and Huovilainen, "Antialiasing Oscillators in
// Subtractive Synthesis", IEEE Signal Processing Magazine 2007), which costs
// one sample of latency. The noise is box-filtered over each sample.
//
// Real-time safety: after gf_chip_create nothing on the hot path allocates,
// locks or logs. Every function here runs on the audio thread except create
// and destroy; the host queues events from other threads.

#ifndef GF_CHIP_H
#define GF_CHIP_H

#include "gf_chip_fm.h"
#include "gf_chip_sid.h"

#ifdef __cplusplus
extern "C" {
#endif

/// Points of the LR35902 wave channel.
#define GF_CHIP_WAVE_LEN 32

/// Steps of the volume envelope.
#define GF_CHIP_ENV_LEN 16

/// Most steps a fixed arpeggio chord holds.
#define GF_CHIP_ARP_MAX 8

/// Most notes playing at once: eight on the PSG chips, the chip's own six or
/// nine channels on the FM chips.
#define GF_CHIP_VOICES 9

/// The chips, in the order the panel lists them.
typedef enum {
    GF_CHIP_2A03 = 0,
    GF_CHIP_LR35902,
    GF_CHIP_SN76489,
    GF_CHIP_AY8910,
    GF_CHIP_YM2612,
    GF_CHIP_YM3812,
    GF_CHIP_SID6581,
    GF_CHIP_MODEL_COUNT
} gf_chip_model;

/// The kinds of channel. Each chip has some of them (gf_chip_has_channel).
typedef enum {
    GF_CHIP_CH_PULSE = 0,   ///< 2A03, LR35902: four duty cycles.
    GF_CHIP_CH_SQUARE,      ///< SN76489, AY-3-8910: 50 % only.
    GF_CHIP_CH_TRIANGLE,    ///< 2A03: 32 steps, no volume of its own.
    GF_CHIP_CH_WAVE,        ///< LR35902: 32 points drawn by the player.
    GF_CHIP_CH_NOISE,       ///< The PSG chips; the key picks the noise's pitch.
    GF_CHIP_CH_TONE_NOISE,  ///< AY-3-8910: square and noise on one channel.
    GF_CHIP_CH_KIT,         ///< Every chip: General MIDI drums.
    GF_CHIP_CH_FM,          ///< YM2612, YM3812: an FM patch.
    GF_CHIP_CH_VOICE,         ///< 6581: a voice of the chip (gf_chip_sid_patch).
    GF_CHIP_CHANNEL_COUNT
} gf_chip_channel;

/// Shapes of the AY-3-8910 hardware envelope, in the panel's order.
typedef enum {
    GF_CHIP_AY_FALL = 0,    ///< Once from loud to silent.
    GF_CHIP_AY_RISE,        ///< Once from silent to loud, then holds.
    GF_CHIP_AY_SAW,         ///< Falling saw, repeated.
    GF_CHIP_AY_TRIANGLE,    ///< Down and up, repeated.
    GF_CHIP_AY_SHAPE_COUNT
} gf_chip_ay_shape;

/// What the player sets.
typedef struct {
    int   model;        ///< gf_chip_model.
    int   channel;      ///< gf_chip_channel; one the model lacks plays its first.
    int   duty;         ///< Pulse only, 0-3: 12.5, 25, 50, 75 %.
    int   noise_mode;   ///< 0 = long (2A03, LR35902) or white (SN76489);
                        ///< 1 = short / metallic or periodic. AY: ignored.
    unsigned char wave[GF_CHIP_WAVE_LEN]; ///< Wave channel, 0-15 per point.
    unsigned char env[GF_CHIP_ENV_LEN];   ///< Volume per frame, 0-15.
    int   env_loop;     ///< 1 = the envelope repeats while the key is held;
                        ///< 0 = it holds its last step.
    float volume;       ///< 0-1, the module's output level.
    float vibrato;      ///< 0-1: up to ±0.75 semitone at 6 Hz.
    float glide;        ///< 0-1: 0 to 300 ms from one note to the next.
    float sweep;        ///< -1..1: the pitch runs down (<0) or up (>0), up to
                        ///< 120 semitones a second; a note swept out of the
                        ///< chip's range falls silent, as on the 2A03.
    int   arp;          ///< 1 = the fast arpeggio: one note per frame. Plays
                        ///< one note at a time, whatever voices says.
    int   arp_steps[GF_CHIP_ARP_MAX]; ///< Semitones above the played note.
    int   arp_len;      ///< Steps used; 0 = the held notes themselves.
    int   tick_hz;      ///< Frames per second: 50 or 60.
    int   ay_env;       ///< AY-3-8910: 1 = the hardware envelope sets the
                        ///< volume instead of env[].
    int   ay_shape;     ///< gf_chip_ay_shape.
    int   ay_follow;    ///< 1 = a repeated shape runs at the note's pitch.
    int   voices;       ///< 1 = one note at a time, as on the chip; more =
                        ///< up to 8 on the PSG chips, every channel of an
                        ///< FM chip.
    int   authentic_pitch; ///< 1 = pitches go through the chip's period
                        ///< register, slightly out of tune up high. Off as
                        ///< soon as a tuning table is set.
    int   output_filter; ///< 1 = the machine's output filters.
    float kit_pitch;    ///< Kit: semitones, -12..12.
    float bend_range;   ///< Semitones a full pitch bend reaches.
    gf_chip_fm_patch fm; ///< FM channel: the patch.
    int   fm_grain;     ///< YM2612: 1 = its DAC's ladder effect (the YM2612),
                        ///< 0 = clean (the YM3438).
    int   dac;          ///< YM2612 kit: 1 = drums, hats and cymbals play
                        ///< 8-bit samples on the chip's DAC (channel 6),
                        ///< the other percussion stays FM; 0 = all FM.
    int   dac_kit;      ///< YM2612 DAC: 0 = Rock, 1 = Electro, 2 = Heavy.
    int   dac_rate;     ///< YM2612 DAC: 0-3 = 8, 13, 17, 26 kHz playback.
    int   dac_mix;      ///< YM2612 DAC: 0 = one sample at a time (a new one
                        ///< cuts the last), 1 = three mixed.
    gf_chip_sid_patch sid; ///< 6581 Voice channel: waves, envelope, filter.
} gf_chip_params;

typedef struct gf_chip gf_chip;

/// Creates a Chip for [sample_rate] Hz (8-192 kHz). Returns NULL on a bad
/// rate or when memory runs out.
gf_chip* gf_chip_create(float sample_rate);

/// Frees [c]. NULL is ignored.
void gf_chip_destroy(gf_chip* c);

/// The settings of a new Chip: a 2A03 pulse at 25 %, a plucked envelope, an
/// electric piano as the FM patch, and a plain pulse on the 6581.
void gf_chip_default_params(gf_chip_params* out);

/// Applies [p]. A change of chip or channel stops what plays.
void gf_chip_set_params(gf_chip* c, const gf_chip_params* p);

/// Follows a new device rate without dropping what plays.
void gf_chip_set_sample_rate(gf_chip* c, float sample_rate);

/// Silences everything at once and clears the filters.
void gf_chip_reset(gf_chip* c);

/// 1 when [model] has [channel].
int gf_chip_has_channel(int model, int channel);

/// Plays [note] (MIDI 0-127) at [velocity] (1-127; 0 is a note off).
void gf_chip_note_on(gf_chip* c, int note, int velocity);

/// Releases [note]. Kit notes ring out on their own and ignore it.
void gf_chip_note_off(gf_chip* c, int note);

/// Releases every note.
void gf_chip_all_notes_off(gf_chip* c);

/// Pitch bend, -1..1 of bend_range.
void gf_chip_pitch_bend(gf_chip* c, float bend);

/// Microtonal tuning: 128 offsets in cents, one per MIDI note, or NULL for
/// equal temperament. Copied.
void gf_chip_set_tuning(gf_chip* c, const float* cents);

/// Renders [n] mono samples into [out], replacing what is there.
void gf_chip_process(gf_chip* c, float* out, int n);

/// Voices sounding, release included. For tests.
int gf_chip_debug_active_voices(const gf_chip* c);

/// Samples the YM2612's DAC is playing. For tests.
int gf_chip_debug_dac_playing(const gf_chip* c);

/// Frequency voice [i] plays at, after the period register, or 0. For tests.
double gf_chip_debug_voice_hz(const gf_chip* c, int i);

#ifdef __cplusplus
}
#endif

#endif // GF_CHIP_H
