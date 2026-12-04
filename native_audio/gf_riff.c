// gf_riff.c — Riff: a physically modelled guitar. See gf_riff.h.

#include "gf_riff.h"
#include "gf_riff_samples.h"

#include <math.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

#if defined(__SSE__) || defined(_M_X64) || defined(_M_AMD64)
#include <xmmintrin.h>
#define GF_RIFF_HAS_SSE 1
#endif

#ifndef M_PI
#define M_PI 3.14159265358979323846
#endif

/// Ring buffer size: holds the longest loop (low E bent down an octave at
/// 192 kHz, about 4700 samples) and the longest pick burst.
#define BUF 8192
#define MASK (BUF - 1)

/// Samples between two updates of the slowly moving values (pitch, filter
/// coefficients, pickup mix). Within a chunk they ramp linearly.
#define CHUNK 32

/// Two planes of vibration per string.
#define POLS 2

/// Open strings in standard tuning, low E to high E.
static const int k_open[GF_RIFF_STRINGS] = {40, 45, 50, 55, 59, 64};

/// Pickup positions as a fraction of the open string's length, measured from
/// the bridge (typical of a three-pickup guitar), and the gap between a
/// humbucker's two coils.
static const double k_pickup_pos[3] = {0.25, 0.16, 0.07};
static const double k_coil_gap = 0.028;

/// Level trims that bring the three pickups to the same loudness: the
/// bridge pickup hears much less of the fundamental, as on a real guitar,
/// where it is wound hotter to compensate.
static const float k_pickup_gain[3] = {0.80f, 1.0f, 1.65f};

/// Stiffness all-passes per vibration plane. Four first-order sections
/// reach the inharmonicity of real strings to within about a quarter up to
/// the 20th harmonic; two fell short by a factor of a hundred.
#define DISP_SECTIONS 4

/// Inharmonicity coefficient B of each open string (a light electric set,
/// after measurements quoted by Fastl and Völk): harmonic n sounds at
/// n f0 sqrt(1 + B n^2) instead of n f0. B grows as the square of the
/// fretted string's shortening.
static const double k_inharm[GF_RIFF_STRINGS] = {1.1e-4, 6.5e-5, 4.5e-5, 3.0e-5, 2.5e-5, 2.0e-5};

/// Spread of the strings' tuning, cents: no guitar is perfectly in tune
/// with itself, and under distortion the slow beating between strings
/// that are a hair apart is much of what makes a chord sound played.
#define INTONATION_CENTS 0.8f

/// The finger's pressure drifts the pitch by up to this much, slowly.
#define DRIFT_CENTS 0.6f

/// Frequency where the "high" decay time is set.
#define HIGH_HZ 4000.0

/// Fully palm-muted string: how long it rings, seconds.
#define PALM_T60 0.12

/// Released string: how fast the finger's lift damps it.
#define RELEASE_T60 0.09
#define RELEASE_T60_HIGH 0.03

/// Re-picking a ringing string damps it this long first, as the pick does,
/// down to REPICK_FLOOR of its level.
#define REPICK_SEC 0.003
#define REPICK_FLOOR 0.03f

/// Cost of playing a note out of a string's range (see string_cost): above
/// any fret, so a string in range always wins, but below a ringing string, so
/// a free string retuned for the note beats cutting a sustained one short.
#define OUT_OF_RANGE_COST 50.0

/// Fingers a string can hold down under its sounding note: the notes a
/// pull-off can fall back to.
#define MAX_FINGERS 4

/// Notes struck closer together than this are a chord, never a slur: a hand
/// on a keyboard spreads a chord over a few milliseconds.
#define LEGATO_CHORD_SEC 0.03

/// How long after its key is let go a string can still be slurred from.
/// Lifting the finger stops the string on a guitar, so a note played after
/// a clear gap is picked; but a keyboard player's legato often lets go a
/// few milliseconds before the next key lands, and that is still legato.
#define LEGATO_GAP_SEC 0.04

/// Hammer-on and pull-off: the level of the finger's tap or pluck, as a
/// share of a pick at the same velocity, and how bright it is. A hammer is a
/// soft thud; a pull-off plucks the string with the fingertip.
#define HAMMER_LEVEL 0.30f
#define HAMMER_BRIGHT 0.30f
#define PULL_LEVEL 0.45f
#define PULL_BRIGHT 0.55f

/// A hammer-on or pull-off puts energy back into the string: a guitarist's
/// fretting hand keeps a run like Thunderstruck at an even level for as long
/// as it goes on. A slur brings the string back up to this share of the
/// power its pick reached (scaled by how hard the slur is played against the
/// pick), over BOOST_SEC so the rise has no click, and by at most
/// BOOST_MAX in amplitude so a string that has all but died stays quiet.
#define SLUR_SUSTAIN 0.7f

/// Sustain pedal: at full Pedal sustain, strings ring this many times longer
/// than when their keys are only held (about 10 minutes for the low E: as
/// good as endless). The highs gain the square root of it, so a long ring
/// still mellows as a string's does.
#define PEDAL_STRETCH 40.0
#define MAX_T60 600.0

/// Feedback (the amp's sound driving the strings back): the amplitude a
/// string's chosen harmonic settles at with Feedback at full, about a hard
/// pick's, and how fast it can grow there, in nepers a second (5: from a
/// whisper to full in about a second, the bloom of a guitar facing its amp).
#define FB_LEVEL 0.30f
#define FB_GROWTH 5.0f
/// Width of the filter that picks the harmonic out of the string.
#define FB_Q 6.0
/// Highest harmonic frequency that feeds back: past it the chosen harmonic
/// steps down. A guitar's feedback lives well below this; up there a short
/// string loses more per trip than any amp gives back.
#define FB_MAX_HZ 3000.0
/// Integral gain of the feedback's level control, nepers a second per
/// second of error, and its bounds: it makes up the losses the makeup term
/// does not model (the interpolation's own high-frequency loss on a short
/// loop), so even the top of the neck holds its harmonic.
#define FB_KI 10.0f
#define FB_INT_MIN -10.0f
#define FB_INT_MAX 60.0f
/// Safety rails. The level control only sees the string through its
/// band-pass; bent far off the harmonic it was tuned for, energy can build
/// where the band-pass hardly looks. So the drive is capped per trip round
/// the loop, and stops outright while the string's whole power is above
/// what a hard pick reaches (about 0.14, see FB_LEVEL).
#define FB_DRIVE_MAX 0.08
#define FB_ENV_MAX 0.2f
#define BOOST_SEC 0.003
#define BOOST_MAX 4.0f

/// Output scale: six strings struck at once at full velocity, the loudest
/// thing a player can do, stay just below full scale; a single note picked
/// hard peaks around -17 dBFS, about where a guitar's DI signal sits.
#define OUT_GAIN 0.14f

/// Strength of the pitch glide after a hard pick (see tension_ratio).
#define TENSION_K 0.035f

// ── Fret-hand mute ───────────────────────────────────────────────────────────
// A dead note: the fretting hand rests on the string without pressing it
// to the fret, so the string is stopped along its length almost as soon as
// the pick lets go. What is left is the "chk" of funk rhythm playing: the
// pick's attack and noises, a hint of the note, then nothing.

/// Ring of a dead note, seconds to fall 60 dB: two or three periods of a
/// low string. Far shorter than the palm mute (PALM_T60), which leaves the
/// note sounding.
#define DEAD_T60 0.030

/// Its highs, cut faster still by the soft flesh of the fingers.
#define DEAD_T60_HIGH 0.012

/// Velocity range a ghost note (see gf_riff_params.ghost_velocity) is
/// played at: a key barely touched still gives an audible "chk", the
/// softest keys at DEAD_VEL_MIN and the threshold at DEAD_VEL_MAX.
#define DEAD_VEL_MIN 64
#define DEAD_VEL_MAX 110

// ── Fret buzz ────────────────────────────────────────────────────────────────
// A string set too close to the frets (low action, a worn neck, a cheap
// guitar) slaps against the frets past the one it is held at while it
// swings wide. Each slap flattens the top of its swing, which buzzes; as the
// note dies away the swing shrinks, stops reaching the frets, and the buzz
// fades on its own. Hard notes and low positions buzz most. Modelled as a
// barrier on one side of the plane of vibration facing the fretboard.

/// Gap between string and frets, in the loop's amplitude units, at Fret
/// buzz 0+ (only the hardest notes touch: a picked note peaks at 0.1 to 0.9
/// in the loop, from soft to hard) down to full Fret buzz (everything
/// buzzes for a long time).
#define BUZZ_GAP_MAX 0.6f
#define BUZZ_GAP_MIN 0.03f

/// How much the gap opens per fret: the string rises away from the
/// fretboard towards the body, so a note at the 12th fret has twice the
/// room of an open string.
#define BUZZ_GAP_PER_FRET (1.0f / 12.0f)

/// Share of the swing past the fret the string keeps: it bounces off the
/// fret rather than stopping dead, losing a little each time, which is why a
/// buzzing string sustains less. Stopping it dead (0) turned the barrier
/// into a limiter: one slap flattened the string to the gap for good, and
/// it never touched again.
#define BUZZ_KEEP 0.85f

/// The slap itself: each time the string hits the fret, the fret rings a
/// short metallic "ping", struck as hard as the string was moving when it
/// arrived. It comes back once a period, at the same point of the swing, so
/// the buzz is pitched on the note (a "bzzz") rather than a hiss. White noise
/// in its place sounded like a distortion pedal. A string that only grazes
/// the fret arrives slowly and barely pings, so the buzz fades with the note.
#define BUZZ_PING 10.0f

/// The fret's ring: a band-pass around this frequency (a little higher on
/// the thinner strings), narrow enough to sound metallic.
#define BUZZ_PING_HZ 3000.0
#define BUZZ_PING_Q 8.0

/// Impact speed, in loop amplitude, past which a ping stops growing as
/// fast: a feedback bloom or a two-octave bend would otherwise make it roar.
#define BUZZ_SPEED_SAT 1.0f

// ── Finger noise ─────────────────────────────────────────────────────────────
// The fretting hand's own noises, all scaled by the Finger noise control
// (0 = none):
//
//   - The squeak of fingers sliding along the wound strings as the hand
//     moves to a new position: the skin runs over the winding's ridges,
//     which knock under the fingertip at a rate set by how fast it moves. The hand moves
//     between notes, not on them, so the squeak comes once the keyboard is
//     let go entirely (Slide auto), now and then, rising or falling; or it
//     follows a slide control (a ribbon, a slider), its speed, as the player
//     moves it.
//   - The tick of a finger lifting off a fretted note.

/// Chance that letting go of everything after a fretted note on a wound
/// string squeaks, for a note held SLIDE_HOLD_SEC or more. Shorter notes
/// squeak less in proportion: a staccato riff stays in place, a chord held
/// then left is a hand about to move.
#define SLIDE_CHANCE 0.5f
#define SLIDE_HOLD_SEC 0.15

/// Shortest time between two automatic squeaks: a hand does not travel the
/// neck on every gap.
#define SLIDE_REST_SEC 0.5

/// An automatic squeak starts this long after the keys are let go (the
/// fingers leave the frets first), lasts this long, and buzzes up to this
/// rate at its fastest, each drawn at random between the two values.
#define SLIDE_DELAY_MIN_SEC 0.005f
#define SLIDE_DELAY_MAX_SEC 0.040f
#define SLIDE_LEN_MIN_SEC 0.080f
#define SLIDE_LEN_MAX_SEC 0.220f
#define SLIDE_HZ_MIN 920.0f
#define SLIDE_HZ_MAX 2760.0f

/// Squeak at full Finger noise and full speed, in output amplitude units.
/// 0.3 was a little loud by ear.
#define SQUEAK_LEVEL 0.21f
/// Share of the squeak the folk guitar takes in (see slide_chunk): -4.4 dB.
#define SQUEAK_FOLK_TRIM 0.6f

/// The squeak's sound: the fingertip knocks on each turn of the winding
/// wire, a click per ridge, at a rate set by the hand's speed; the string
/// and the winding ring around SLIDE_BODY_HZ; the skin adds a hiss of
/// SLIDE_SKIN of the clicks' level. A train of knocks, not a whistle.
#define SLIDE_BODY_HZ 2500.0
#define SLIDE_BODY_Q 1.1
#define SLIDE_SKIN 0.35f
/// Click level spread, so no two ridges knock alike.
#define SLIDE_CLICK_JITTER 0.4f

/// Slide control: the ridge rate for each control length travelled a
/// second. Measured on an Alesis Vortex ribbon (short, about a hand's
/// width): a normal gesture covers it in 250-370 ms (3-4 lengths a second,
/// ridges at about 1.6 kHz), a flick in 120 ms (8, capped at 3.2 kHz).
/// Tuned by ear: 800 Hz sounded like radio interference, 250 too dull,
/// 450 a little low.
#define SLIDE_HZ_PER_SPEED 520.0f
#define SLIDE_CTL_HZ_MIN 200.0f
#define SLIDE_CTL_HZ_MAX 3200.0f

/// Slide control speeds, control lengths a second: silent below the first,
/// full level from the second.
#define SLIDE_SPEED_MIN 0.3f
#define SLIDE_SPEED_FULL 3.0f

/// The slide control's speed is measured over this window, then smoothed:
/// a wireless ribbon (the Vortex) sends its moves in bursts every ~32 ms,
/// several values at once, and a burst can straddle two audio blocks. Step
/// by step, the speed would spike at every burst.
#define SLIDE_WINDOW_SEC 0.064
#define SLIDE_RING 512
#define SLIDE_SMOOTH_SEC 0.020f

/// Slide control moves that are not a hand sliding, so move the position
/// without a squeak:
///   - the first after SLIDE_IDLE_SEC of stillness: a finger set down on a
///     ribbon (longer than the bursts' spacing);
///   - a step larger than SLIDE_JUMP: a finger set down elsewhere, or a
///     preset loading. The Vortex's fastest flick moves 21% of the ribbon
///     per burst;
///   - a step of more than SLIDE_LIFT landing exactly on 0: the ribbon
///     falling back as the finger lifts (the Vortex drops 4 to 96 values
///     at once).
#define SLIDE_IDLE_SEC 0.100
#define SLIDE_JUMP 0.3f
#define SLIDE_LIFT (2.0f / 127.0f)

/// Lift tick at full Finger noise.
#define LIFT_LEVEL 0.12f

// ── Pick noise ───────────────────────────────────────────────────────────────
// What tells a picked note from a slurred one, even through a distorted amp
// that evens out their levels: the noises of the pick itself. All three
// scale with the Pick noise control (0 = none) and come only from a pick,
// never from a hammer-on or a pull-off.

/// Share of the pick burst given to the slip at full Pick noise: the string
/// is dragged by the pick, then slips off it at once. That sudden release is
/// the click at the start of a picked note.
#define SLIP_MAX 0.6f

/// The slip's corner is rounded off this many times higher than the push's
/// smooth bump, so it reaches the pickups as a click.
#define SLIP_BRIGHT 2.5

/// Scrape at full Pick noise and velocity: the pick's edge rubbing along the
/// string before it lets go. Heard by the pickups, not fed into the loop.
/// Set against a recorded folk guitar (Studio FG460s): at the default Pick
/// noise, the energy above 3 kHz in the 25 ms after each note matches the
/// recording's (-17 dB of the whole). At 1.0 it stood 5.6 dB above, a hiss
/// on every note.
#define SCRAPE_LEVEL 0.15f

/// Strings 0 to wound-1 are wound (E, A, D on an electric set, up to the G
/// on a folk guitar's; see k_strings). The pick edge running across the winding ridges gives their scrape a pitch,
/// higher the faster the pick moves, and makes it last; a plain string's is
/// a short, broad tick. Both sit in the 1.5-6 kHz band the pickups pass: a
/// scrape made of the highest frequencies would be lost in the coil's
/// resonance, which rolls off above a few kHz.
/// Rattle at full Pick noise: picking a string that is still ringing, the
/// pick lands on a moving string, which beats against it for the few
/// milliseconds before it slips off (see rattle_tick).
#define RATTLE_LEVEL 3.0f

// ── Recorded noises ──────────────────────────────────────────────────────────
// With Noise samples on and a noise bank loaded (gf_riff_samples.h), the
// hand's slides, the finger lifting and the pick's attack are recordings of
// a real guitar instead of synthesized. The rattle and the fret buzz stay
// synthesized: they follow the string's own motion.

/// Recordings that can sound at once.
#define SMP_VOICES 12

/// Levels of the recordings at full Finger noise or Pick noise, in output
/// amplitude (after OUT_GAIN), set so each has the RMS of the synthesized
/// noise it replaces at the same setting (measured on the FG460s bank over
/// a fingerpicked part). The raw recordings are about 30 dB louder.
#define SMP_SLIDE_GAIN 0.036f
#define SMP_SCRUB_GAIN 0.17f
#define SMP_LIFT_GAIN 0.015f
#define SMP_PICK_GAIN 0.014f

/// The slide control plays a recorded slide at its recorded speed when it
/// moves this many control lengths a second (a normal sweep along the Vortex
/// ribbon), faster or slower as the finger does: the squeak follows it.
#define SMP_SCRUB_REF_SPEED 3.5f

/// One recording playing.
typedef struct {
    const gf_riff_sample* s;   ///< NULL when free.
    double pos;                ///< Read position, samples of the recording.
    double step;               ///< Advance per output sample.
    float gain;
    int wait;                  ///< Output samples before it starts.
} smp_voice;

// ── Acoustic guitars ─────────────────────────────────────────────────────────
// With no pickups, what a listener hears is the wooden body: the strings push
// on the bridge, the bridge shakes the top, and the top and the air inside
// the box ring at their own frequencies. Each of those modes is a resonator;
// the body is their sum, plus the top's broadband radiation (the direct
// path), all fed by the force the strings put on the bridge.

/// The bridge feels the slope of the string where it is anchored: what the
/// string's motion looks like this close to the bridge, as a fraction of the
/// open string's length. As a pickup there would, it hears almost every
/// harmonic, with the fundamental much weaker than over the neck.
#define BRIDGE_POS 0.04

/// Level of the bridge force against the electric pickups' output, so the
/// selector changes the sound, not the loudness. Measured on strummed
/// chords through the default Body.
#define BRIDGE_GAIN 3.1f

/// The top can only move so far: past ACOUSTIC_KNEE of full scale its
/// motion saturates smoothly, never passing full scale. Only the first
/// millisecond of the hardest notes reaches it (a full chord at velocity
/// 127, picked against the bridge with Attack full and no Body): a picked
/// note right at the bridge is a spike the electric's coil rounds off and a
/// bare bridge does not. In the output's units, before OUT_GAIN.
#define ACOUSTIC_KNEE 0.7f

/// The body's modes add to the top's plain radiation, so turning Body up
/// would also turn the guitar up, by 8 dB on chords. Dividing by
/// 1 + BODY_LOUDNESS x Body keeps the level and changes only the sound.
#define BODY_LOUDNESS 1.6f

/// Most modes a body has.
#define BODY_MODES 16

/// One body mode: its frequency, how sharp it is (Q: a long ring when high)
/// and how far it rises above the top's plain radiation at full Body
/// (linear: 4.5 is +13 dB).
typedef struct { float hz, q, rise; } body_mode;

/// A steel-string dreadnought: the air mode (Helmholtz resonance of the box
/// through its sound hole) just under 100 Hz, the top's first mode near
/// 200 Hz with the back's beside it, then plate modes thinning out into the
/// kilohertz, where the wood stops answering. After the admittance curves in
/// Rossing, "The Science of String Instruments" (2010), ch. 3: the first
/// modes stand 10-15 dB above the rest of the curve, the upper ones 5-8.
static const body_mode k_body_folk[] = {
    {  98.0f, 18.0f, 3.0f}, { 196.0f, 22.0f, 4.5f}, { 232.0f, 24.0f, 2.0f},
    { 385.0f, 20.0f, 2.5f}, { 470.0f, 22.0f, 2.0f}, { 560.0f, 18.0f, 2.0f},
    { 720.0f, 16.0f, 1.8f}, { 880.0f, 15.0f, 1.8f}, {1090.0f, 13.0f, 1.6f},
    {1380.0f, 11.0f, 1.5f}, {1760.0f, 10.0f, 1.4f}, {2250.0f,  9.0f, 1.3f},
    {2850.0f,  8.0f, 1.2f}, {3600.0f,  7.0f, 1.0f}, {4600.0f,  6.0f, 0.8f},
};

/// A classical guitar: a lighter, fan-braced top, so the top's modes sit
/// closer together and lower, and almost nothing answers above 2-3 kHz,
/// which is much of why nylon sounds soft.
static const body_mode k_body_classical[] = {
    {  96.0f, 16.0f, 3.0f}, { 185.0f, 18.0f, 4.5f}, { 240.0f, 20.0f, 2.5f},
    { 290.0f, 18.0f, 2.0f}, { 410.0f, 18.0f, 2.0f}, { 540.0f, 16.0f, 1.8f},
    { 680.0f, 14.0f, 1.6f}, { 850.0f, 12.0f, 1.5f}, {1050.0f, 10.0f, 1.3f},
    {1350.0f,  9.0f, 1.1f}, {1700.0f,  8.0f, 1.0f}, {2200.0f,  7.0f, 0.7f},
};

/// Below the air mode a guitar hardly radiates: the air pushed out of the
/// sound hole and the top moving in cancel. A second-order high-pass here.
#define BODY_LOW_HZ 80.0

/// Most bands of a body's voicing EQ.
#define BODY_EQ_BANDS 10

/// One band of a body's voicing EQ: a peak (RBJ peaking, [q] its width),
/// or an RBJ shelf of slope 0.7, from [hz] up ([shelf] 1) or down (2).
typedef struct { int shelf; float hz, db, q; } body_eq_band;

/// The Studio FG460s's voice, which the modes alone do not give. Measured
/// as a listener hears it: the long-term spectrum of a playing corpus (a
/// fingerpicked verse, strums at two velocities, every note from E2 to
/// G5), Riff's against the soundfont rendered dry, in sixth octaves; the
/// difference was folded into this EQ and the corpus measured again, until
/// it stayed within 3.5 dB everywhere (2 dB over most of the range). A
/// first fit on each note's attack harmonics alone cut the low mids the
/// recording is full of and lifted 2 and 4 kHz: a thin, glassy guitar.
///
/// Low shelf and high shelf lift the warmth below 150 Hz and the steel
/// strings' air above 4 kHz; the peaks between them shape the body: less
/// of the modes' ring at 190 Hz, more at 440 Hz, a nasal band at 860 Hz
/// and a harsh one at 1.6 kHz taken down, and a broad dip at 4.3 kHz that
/// keeps the high shelf from making the attack glassy.
static const body_eq_band k_eq_folk[] = {
    {0,   192.6f,   -5.7f,  6.00f},
    {0,   436.6f,   +4.6f,  5.82f},
    {0,   864.9f,   -7.4f,  5.66f},
    {0,   926.0f,   +2.4f,  1.07f},
    {0,  1645.6f,   -7.3f,  2.62f},
    {0,  4305.2f,   -6.0f,  0.84f},
    {2,   135.1f,  +12.8f,  0.00f},
    {1,  4418.5f,  +14.2f,  0.00f},
};

/// Overall level of the folk voicing EQ, from the same fit.
#define FOLK_EQ_GAIN_DB -0.9

/// The FreePats classical guitar's voice, fitted the same way (the
/// corpus's long-term spectrum against the soundfont rendered dry, played
/// with the fingers: soft attack, little pick noise), within 4 dB from 80 Hz
/// to 16 kHz. The shelves bring back the nylon's air and the warmth under
/// 150 Hz; the peaks lift the body's ring near 450 and 760 Hz and take the
/// box out around 1.1, 2.4 and 5 kHz.
static const body_eq_band k_eq_classical[] = {
    {0,   261.2f,   -4.8f,  2.05f},
    {0,   455.7f,  +12.1f,  2.12f},
    {0,   760.1f,   +6.0f,  6.00f},
    {0,  1079.7f,   -6.1f,  0.53f},
    {0,  2406.7f,  -10.3f,  4.57f},
    {0,  1417.6f,   -4.7f,  1.09f},
    {0,  5141.5f,   -9.5f,  1.73f},
    {2,    60.0f,  +12.0f,  0.00f},
    {1,  3590.5f,   +9.6f,  0.00f},
};

/// Overall level of the classical voicing EQ, from the same fit.
#define CLASSICAL_EQ_GAIN_DB 3.3

/// Where the top stops radiating, Hz, at the tone knob's default: a folk
/// guitar's top is stiff and bright (the FG460s keeps its harmonics up to
/// 12 kHz and more); a classical's is softer, though the FreePats nylon
/// still carries air to 8 kHz.
#define TOP_HZ_FOLK 16000.0
#define TOP_HZ_CLASSICAL 8000.0

/// What each guitar's strings are, against an electric's (see
/// guitar_strings): stiffness (inharmonicity), how long the fundamental and
/// the highs ring, how bright a pick or finger gets them going, how far
/// a hard note glides in pitch, and the level Feedback blooms to.
/// Frequencies, Hz, at which a string_loss gives its decay rates.
#define LOSS_KNOTS 7
static const double k_loss_hz[LOSS_KNOTS] = {150, 300, 600, 1200, 2400, 4800, 9600};

/// How fast one string's vibration dies, frequency by frequency, measured
/// on a recorded guitar: decay rate in dB per second at each of k_loss_hz
/// (60 dB/s = gone in one second). On a real string it depends on the
/// frequency, not on the fret: on a given string, a harmonic at 1 kHz dies
/// about as fast whether the string is played open or at the 5th fret. So
/// one curve per string serves every fret.
///
/// The loop's loss filter has a pole and a zero (a first-order shelf):
/// a plain one-pole can only make losses grow with the square of the
/// frequency, but a real wound string loses little below 600 Hz and then
/// much more, and a plain string's losses grow gently all the way up.
/// [pole_hz] places the shelf's corner, chosen per string to fit best.
///
/// [inharm] scales the string's stiffness (k_inharm times the guitar's
/// inharm), set so the harmonics stretch as measured on the same guitar.
typedef struct string_loss {
    double pole_hz;
    double rate[LOSS_KNOTS];
    double inharm;
} string_loss;

/// Studio FG460s (a Yamaha dreadnought with bronze strings), the normal
/// pick layers, measured partial by partial over the first 2.5 s of every
/// note and pooled per string (median per band). Wound strings: the
/// fundamental rings very long, everything above 1 kHz dies fast. Plain
/// strings: everything dies slowly and evenly, which is what keeps a
/// folk guitar's trebles sparkling.
///
/// Stiffness: B (f_k = k f0 sqrt(1 + B k^2)) fitted on the first 20
/// harmonics of every note, then compared with Riff's own notes measured
/// the same way. Open-string B on the FG460s: 9.1e-5, 7.9e-5, 5.5e-5,
/// 2.9e-5, 5.2e-5, 1.5e-5; it grows with the fret as 2^(fret/6), as it
/// should. The plain B string is stiffer than the wound G beside it.
static const string_loss k_loss_folk[GF_RIFF_STRINGS] = {
    {2000, {6.0, 7.5, 12, 34, 60, 110, 180}, 0.66},     // E, wound
    {2000, {5.0, 8.0, 10, 30, 69, 113, 180}, 0.93},     // A, wound
    {3000, {4.4, 5.0, 9.4, 22, 52, 120, 200}, 0.90},    // D, wound
    {5000, {18, 16, 9.0, 12, 35, 70, 120}, 0.71},       // G, wound
    {3000, {6.0, 6.3, 8.0, 12, 21, 30, 45}, 1.47},      // B, plain
    {2000, {5.7, 5.7, 12, 17, 23, 28, 40}, 0.38},       // e, plain
};

/// The FreePats Spanish Classical Guitar (CC0), measured the same way: one
/// velocity layer, notes pooled on the string Riff plays them on. Nylon
/// trebles lose more than steel ones low down and less above 2 kHz than
/// the wound basses; every string dies faster than on the folk guitar.
/// Stiffness from the same notes (open-string B 1.9e-5, 2.7e-5, 9.5e-5,
/// 6.2e-5, 5.0e-5, 4.1e-5: the thick nylon trebles are stiffer than their
/// pitch suggests). The wound basses' losses climb steeply above 1 kHz: a
/// shelf corner high up (5-8 kHz) follows that best; then each curve was
/// nudged until Riff, measured the same way, landed on the recording.
static const string_loss k_loss_classical[GF_RIFF_STRINGS] = {
    {5000, {7.0, 9.0, 13, 24, 62, 115, 190}, 0.55},     // E, wound
    {5000, {6.0, 8.0, 12, 23, 70, 140, 220}, 1.36},     // A, wound
    {8000, {10, 11, 12, 19, 53, 145, 230}, 8.9},        // D, wound
    {20000, {27, 28, 27, 30, 47, 115, 185}, 8.4},       // G, nylon
    {8000, {17, 18, 21, 28, 46, 95, 155}, 7.85},        // B, nylon
    {5000, {32, 33, 35, 43, 55, 92, 150}, 6.6},         // e, nylon
};

typedef struct {
    double inharm, t60, t60_high, bright;
    float tension;
    int wound;   ///< Wound strings, from the low E up.
    /// An acoustic body rings up to 6 dB louder on a harmonic that lands on
    /// one of its modes than between them, and feedback holds a harmonic:
    /// half the electric's level keeps the loudest case below full scale.
    float feedback;
    /// Level of the noises the strings carry (pick, rattle, fret buzz,
    /// finger ticks). A bare bridge passes the scrape's highs the electric's
    /// coil rounds off: on the folk guitar they came out 6.6 dB louder than
    /// on the electric at the same setting.
    float noises;
    /// How fast each string's harmonics die, measured on a real guitar; NULL
    /// for the older rule (one decay time for the fundamental, a faster one
    /// for the highs, both falling with pitch).
    const struct string_loss* loss;
    /// The second vibration plane (see plane_hz): how long it rings against
    /// the first, and how far it sits from it, in Hz: [beat_hz] plus
    /// [beat_per_hz] per hertz of the note. Every harmonic k of the note
    /// beats at k times that.
    double plane2_t60, beat_hz, beat_per_hz;
    /// How hard the pick strikes the second plane (the first: 0.7). The
    /// deeper the beats: on the FG460s they swing 1 to 7 dB, median 3.
    float plane2_exc;
    /// Whether the pick strikes the two planes differently (see
    /// build_burst's tilt): each harmonic then beats to its own depth.
    int tilt;
    /// Longest the pick's push lasts, as a share of the note's period. A
    /// push as long as a period smothers the 2nd harmonic (a Hann window's
    /// first null): on the FG460s's trebles it is 7 dB stronger than that
    /// gave, so the folk guitar's push is shorter, as a pick's is.
    double burst_share;
    /// Where the pick strikes at the knob's setting, against the electric:
    /// the FG460s was picked close to the bridge (its open strings miss
    /// their 10th-11th harmonics), so the folk guitar's default lands there.
    double pick_scale;
    /// How the pick's brightness follows velocity (see pick_brightness):
    /// 0 for the older linear rule, else the power of the folk curve.
    double vel_bright_pow;
    /// How much of the pick's slip click (SLIP_MAX) this guitar keeps, and
    /// where its attack scrape sits against a pick's (see start_scrape). A
    /// classical guitar is played with the fingers: flesh and nail let go
    /// of the string without a pick's snap, and brush it lower and softer.
    float slip_share, scrape_hz;
} string_set;

static const string_set k_strings[GF_RIFF_GUITAR_COUNT] = {
    // Electric: a light 10-46 set, losing little to a solid body.
    {1.0, 1.0, 1.0, 1.0, 1.0f, 3, 1.0f, 1.0f, NULL, 0.6, 0.25, 0.0015, 0.3f, 0, 1.0, 1.0, 0.0, 1.0f, 1.0f},
    // Folk: a 12-53 bronze set, wound up to the G, heavier and stiffer. The
    // body drinks energy a solid body would keep, but the heavier strings
    // carry more: they ring about as long.
    // Its planes measured on the FG460s like its decay: harmonics beat at
    // 1 to 2 Hz whatever their rank, each to its own depth, and the second
    // plane dies only a little sooner (a note fades almost in one slope).
    {1.6, 1.0, 1.0, 1.0, 1.0f, 4, 0.5f, 0.47f, k_loss_folk, 0.85, 0.35, 0.0002, 0.15f, 1, 0.85, 0.55, 1.05, 1.0f, 1.0f},
    // Classical: nylon trebles and nylon-cored basses, much less stiff, low
    // tension (a hard pluck glides further), and the highs die fast.
    // Its decay and stiffness measured on the FreePats nylon guitar
    // (k_loss_classical), its planes as the folk guitar's to start with.
    // Played with the fingers: a tenth of a pick's slip click and a scrape
    // pitched 0.55 times lower. Its attack's highs (the 25 ms after each
    // note above 3 kHz) were 2.6 dB over the FreePats's at the default Pick
    // noise, with a pick's snap on every note; now 2.5 dB under, a soft tick.
    {0.3, 1.0, 0.5, 0.55, 1.5f, 3, 0.5f, 1.0f, k_loss_classical, 0.85, 0.35, 0.0002, 0.15f, 1, 1.0, 1.0, 0.0,
     0.1f, 0.55f},
};

/// One body: its modes' resonators, fed by one input.
typedef struct {
    int   n;
    float b0[BODY_MODES], a1[BODY_MODES], a2[BODY_MODES], g[BODY_MODES];
    float y1[BODY_MODES], y2[BODY_MODES];
    float x1, x2;
    float hp_b0, hp_b1, hp_b2, hp_a1, hp_a2;   ///< BODY_LOW_HZ high-pass.
    float hp_x1, hp_x2, hp_y1, hp_y2;
    /// The guitar's measured voice (see body_eq_band), a biquad cascade.
    int   n_eq;
    float eq_b0[BODY_EQ_BANDS], eq_b1[BODY_EQ_BANDS], eq_b2[BODY_EQ_BANDS];
    float eq_a1[BODY_EQ_BANDS], eq_a2[BODY_EQ_BANDS];
    float eq_x1[BODY_EQ_BANDS], eq_x2[BODY_EQ_BANDS];
    float eq_y1[BODY_EQ_BANDS], eq_y2[BODY_EQ_BANDS];
} body_bank;

/// One recorded note playing on a string (HD mode, see hd_start).
typedef struct {
    const gf_riff_note* smp;   ///< The recording; NULL when silent.
    double pos;                ///< Read position, in recorded samples.
    float  ratio;              ///< Read step per output sample, this chunk's end.
    float  gain;               ///< Current amplitude.
    float  lp;                 ///< Palm mute low-pass state.
} hd_voice;

typedef struct {
    float buf[POLS][BUF];  ///< The loops, one per vibration plane.
    float hist[BUF];       ///< The string's motion, for the pickups.
    float exc[BUF];        ///< Pick burst still to inject.
    /// Delay, samples, of the second plane's tilt (0 = none): that plane
    /// gets the burst minus itself this much later.
    int   tilt_lag;
    /// HD mode: the recorded note this string sounds, and the one a new
    /// pick is fading out (HD_SWAP_SEC).
    hd_voice hd, hd_old;
    int   w;               ///< Write index, shared by every ring.
    int   exc_len, exc_pos;

    int   note;            ///< MIDI note whose key owns the string, -1 when free.
    /// Note the loop is tuned to. Differs from [note] only while a re-pick
    /// damps the string: the loop keeps the old note's length, stiffness
    /// and losses until the new pick starts. Retuning the loop for the new
    /// note with the old note's stiffness left a few-sample loop with
    /// all-passes designed for a long one, which can run away.
    int   tuned;
    int   fret;
    int   held;            ///< The key is down.
    int   sustained;       ///< Released while the sustain pedal was down.
    int   released;        ///< Finger lifted: the string is being damped.
    int   dead;            ///< Muted by the fretting hand: a dead note.
    int   active;          ///< Worth computing.
    unsigned age;          ///< Order of the last pick, for stealing.
    double started;        ///< When the last note started, in samples.
    double lifted;         ///< When its key was last let go, in samples.
    /// Keys still down under the sounding note (legato), oldest first: a
    /// pull-off falls back to the last of them.
    int   fingers[MAX_FINGERS];
    int   n_fingers;
    float peak_env;        ///< Highest [env] since the last pick.
    int   boost_left;      ///< Samples of a slur's energy boost still to go.
    float loss_stretch;    ///< Pedal stretch the loss filters were solved for.
    // Feedback: a band-pass on the string's own motion, centred on the
    // harmonic that blooms, and the power found there.
    float fb_b0, fb_a1, fb_a2;
    float fb_x1, fb_x2, fb_y1, fb_y2;
    float fb_pow;
    float fb_prev;         ///< The string's last output sample.
    int   fb_note, fb_harm; ///< What the band-pass is tuned for.
    float fb_w;            ///< Its centre, radians per sample.
    float fb_int;          ///< Integral of the level error, nepers a second.
    float boost_mul;       ///< Per-sample step of [gain] during it.
    float vel;             ///< Velocity of the last pick, 0-1.

    // A pick waiting for the string to be damped first.
    int   repick_left;
    float repick_mul;      ///< Per-sample step of [gain] while damping.
    /// Gain applied to the whole loop as it is read. The rings hold the
    /// string's motion divided by it, so lowering it fades every point of
    /// the string at once — damping by the loop filter alone would take a
    /// full trip round the loop, longer than a pick's touch on a low string.
    float gain;
    int   pending_note, pending_fret, pending_vel, pending_dead;

    double open_period;    ///< Samples per period of the open string.
    float d[POLS];         ///< Current delay read, in samples.
    float lp[POLS];        ///< Loss filter state: its last output.
    float lx[POLS];        ///< Its last input.
    int   loss_guitar;     ///< Guitar the loss filters were solved for.
    float ap_x[POLS][DISP_SECTIONS], ap_y[POLS][DISP_SECTIONS];  ///< Stiffness.
    /// Loss filter: y = lb*(x + lz*x1) - la*y1. The zero (lz) is 0 for the
    /// electric's plain one-pole; the acoustic guitars use it to shape how
    /// fast each harmonic dies (see string_loss).
    float la[POLS], lb[POLS], lz[POLS];
    float c_disp;          ///< Stiffness all-pass coefficient, set per note.
    float intonation;      ///< This string's fixed tuning offset, cents.
    float drift, drift_to; ///< Slow pitch drift, cents, and where it heads.
    int   drift_left;      ///< Samples until the drift picks a new target.
    // The scrape of the pick, which the pickup hears before the string
    // settles into its note: a burst of noise, band-passed around the
    // winding ridges' pitch on a wound string, high-passed on a plain one.
    int   scrape_left;     ///< Samples of scrape still to come.
    int   scrape_rise;     ///< Length of its fade-in, in samples.
    int   scrape_t;        ///< Samples of scrape played so far.
    float scrape_amp, scrape_decay;
    float sc_b0, sc_a1, sc_a2;              ///< Scrape band-pass.
    float sc_x1, sc_x2, sc_y1, sc_y2;
    float rattle;          ///< Rattle level while a re-pick damps the string.
    // The tick of a finger lifting off (see LIFT_LEVEL): band-passed noise.
    int   lf_left;
    float lf_amp, lf_decay;
    float lf_b0, lf_a1, lf_a2, lf_x1, lf_x2, lf_y1, lf_y2;
    float buzz_gap;        ///< Fret buzz barrier, loop amplitude; huge when off.
    float slap;            ///< How far the swing went past the frets this sample.
    float v0_prev;         ///< The facing plane's last sample: impact speed.
    float pk_in;           ///< Strike for the fret's ping this sample.
    float pk_b0, pk_a1, pk_a2;              ///< The ping's band-pass.
    float pk_x1, pk_x2, pk_y1, pk_y2;
    float loss_pm;         ///< Palm mute the loss filters were solved for.
    float loss_sus;        ///< Sustain they were solved for.
    int   loss_rel;        ///< Release state they were solved for.
    int   loss_dead;       ///< Dead-note state they were solved for.
    int   loss_note;       ///< Note they were solved for (-1 = never).
    float env;             ///< Smoothed power: pitch glide and silence.
    double period_eff;     ///< Last full loop length, for inspection.
} rstring;

struct gf_riff {
    float rate;
    gf_riff_params p;
    rstring s[GF_RIFF_STRINGS];
    unsigned clock;        ///< Pick counter.
    unsigned noise;        ///< Noise generator state.
    /// The finger noises' own generator, so turning Finger noise up or down
    /// leaves every other random detail (the pick's grain, its scrape)
    /// exactly as it was.
    unsigned fnoise;
    /// The hand's squeak has a third, so drawing whether it squeaks leaves
    /// the lift ticks as they were.
    unsigned snoise;

    // The hand's slide along the wound strings (see SLIDE_CHANCE).
    int    sl_wound;       ///< A fretted note on a wound string was let go.
    double sl_hold;        ///< How long the longest of them was held, samples.
    double sl_last;        ///< When the last automatic squeak was drawn.
    int    sl_wait;        ///< Samples until the drawn squeak starts; -1 none.
    int    sl_left, sl_len; ///< Samples of automatic squeak to go, and in all.
    float  sl_amp;         ///< Its peak level.
    float  sl_hz;          ///< Its ridge rate at the fastest point, Hz.
    float  sl_peak;        ///< Where in it the hand is fastest, 0-1: early
                           ///< falls in pitch, late rises.
    double sl_phase;       ///< Progress to the next ridge, 0-1.
    float  sl_b0, sl_a1, sl_a2;             ///< The winding's band-pass.
    float  sl_x1, sl_x2, sl_y1, sl_y2;
    // The slide control (a ribbon): its position and how fast it moves.
    int    sl_init;        ///< Position seen at least once.
    float  sl_pos;         ///< Last position seen, 0-1.
    double sl_moved;       ///< When it last changed, samples.
    float  sl_ring[SLIDE_RING]; ///< Its position each chunk, latest at sl_ring_w - 1.
    int    sl_ring_w;
    float  sl_target;      ///< Speed over SLIDE_WINDOW_SEC, lengths a second.
    float  sl_speed;       ///< The same, smoothed.

    // Recorded noises (see SMP_VOICES).
    const gf_riff_noise_bank* bank;
    const gf_riff_noise_bank* nylon;   ///< The classical guitar's HD notes.
    smp_voice smp[SMP_VOICES];
    float  smp_buf[CHUNK]; ///< This chunk's recordings, output amplitude.
    // The slide control's recording, scrubbed at the finger's speed.
    const gf_riff_sample* scrub;
    double scrub_pos;
    float  scrub_gain;
    int    scrub_new;      ///< The finger landed: take another recording.

    /// Deviation from equal temperament of each MIDI note, in cents: the
    /// Xen module's scale (see gf_riff_set_tuning). All zero by default.
    float tune_cents[128];
    float bend;            ///< Pitch bend, -1..1, as received.
    float bend_s;          ///< Smoothed: wheels and ribbons send steps.
    float vib_depth;       ///< 0..1.
    double vib_phase;
    int   pedal;
    int   legato_pedal;    ///< MIDI CC 68 down.
    int   fret_mute;       ///< Fret mute switch as last applied, to see it turn on.
    double time;           ///< Samples rendered so far.
    int   humanize;        ///< Intonation spread and drift on (test switch).

    // Smoothed controls.
    float pm;              ///< Palm mute.
    float pick_w[3];       ///< Pickup mix: neck, middle, bridge.
    float hb;              ///< Humbucker blend.
    float tone;
    float level;
    float fb;              ///< Feedback amount, 0-1.
    float buzz;            ///< Fret buzz, 0-1.
    /// How much of each guitar is heard: electric, folk, classical. Exactly
    /// one is 1 except while the selector moves, when they cross-fade.
    float guitar_w[GF_RIFF_GUITAR_COUNT];
    float body_k;          ///< Body control, 0-1.
    float strings_w;       ///< 1 = the strings heard, 0 = only their noises.
    float hd_w;            ///< 1 = HD mode's recorded notes heard.

    // Acoustic bodies: folk and classical, and the top's radiation (a
    // one-pole low-pass on the bridge force, per body).
    body_bank body[2];
    float top_lp[2][2];    ///< Two one-pole stages per body.
    float ac_buf[CHUNK];   ///< Bridge force of every string, this chunk.

    // Pickup resonance: RBJ low-pass, coefficients for [res_tone, res_hb].
    float res_b0, res_b1, res_b2, res_a1, res_a2;
    float res_x1, res_x2, res_y1, res_y2;
    float res_tone, res_hb;
    float dc_x1, dc_y1, dc_g;  ///< DC blocker.
};

// ── Small helpers ────────────────────────────────────────────────────────────

static float clampf(float x, float lo, float hi) {
    return x < lo ? lo : (x > hi ? hi : x);
}

/// White noise in [-1, 1] from a 32-bit LCG: allocation-free and fast.
static float noise(gf_riff* r) {
    r->noise = r->noise * 1664525u + 1013904223u;
    return (float)((int32_t)r->noise) * (1.0f / 2147483648.0f);
}

/// The same, from the finger noises' own generator (see gf_riff.fnoise).
static float finger_rand(gf_riff* r) {
    r->fnoise = r->fnoise * 1664525u + 1013904223u;
    return (float)((int32_t)r->fnoise) * (1.0f / 2147483648.0f);
}

static double note_hz(double note) { return 440.0 * pow(2.0, (note - 69.0) / 12.0); }

/// The pitch MIDI [note] actually sounds at, in fractional semitones: the key
/// moved by the guitar's microtonal tuning (all zero in equal temperament).
/// Every place that turns a played note into a string length goes through
/// here, so the loop, its stiffness, its losses and the HD recordings agree.
static double played_pitch(const gf_riff* r, int note) {
    if (note < 0 || note > 127) return (double)note;
    return (double)note + r->tune_cents[note] / 100.0;
}

// ── Recorded noises: playback ───────────────────────────────────────────────

/// Whether the recorded noises replace the synthesized ones now.
static int samples_on(const gf_riff* r) { return r->p.noise_samples && r->bank != NULL; }

// ── HD mode: the soundfont's recorded notes as the strings ──────────────────
//
// With HD on, an acoustic guitar's strings are a soundfont's recordings
// (gf_riff_note): each string plays the note it was assigned, picked from
// the velocity layer the soundfont would use, at the gain FluidSynth would
// give it, so it sounds as the soundfont does from a keyboard. Riff keeps
// what a keyboard cannot do: the note follows the string's pitch the whole
// time it rings (bends, vibrato, hammer-ons and pull-offs glide the
// recording instead of starting a new one), one note per string (a new pick
// fades the old one out), and the string's damping (a lifted finger, palm
// mute, dead notes). The modelled strings carry on underneath, silent, for
// the noises they make.

/// The recorded notes the selected guitar plays in HD mode, or NULL: the
/// folk guitar's from the noise bank (the FG460s), the classical's from its
/// own (a nylon soundfont); the electric has none.
static const gf_riff_noise_bank* hd_bank(const gf_riff* r) {
    const gf_riff_noise_bank* b = r->p.guitar == GF_RIFF_GUITAR_FOLK ? r->bank
                                : r->p.guitar == GF_RIFF_GUITAR_CLASSICAL ? r->nylon : NULL;
    return b != NULL && b->n_notes > 0 ? b : NULL;
}

/// Whether HD mode plays: switched on, and the guitar has recordings.
static int hd_on(const gf_riff* r) { return r->p.hd && hd_bank(r) != NULL; }

/// Gain of the recordings, folk (FG460s) and classical (FreePats), set so a
/// strum in HD mode plays at about the modelled guitar's level.
#define HD_GAIN_FOLK 0.35f
#define HD_GAIN_CLASSICAL 0.245f

/// How fast a re-picked string's old note fades under the new one.
#define HD_SWAP_SEC 0.005

/// Decay the soundfont adds to its recordings while a key is held, dB/s, at
/// the Sustain control's default; Sustain stretches or shortens it. The
/// FG460s's volume envelope falls 100 dB in 25 s (a decay of 5573
/// timecents); the FreePats sets none, its recordings ring out on their
/// own, and a little is kept so that Sustain still shortens them.
#define HD_DECAY_DB_FOLK 4.0
#define HD_DECAY_DB_CLASSICAL 0.5

/// Below this amplitude a recorded note stops.
#define HD_SILENT 1e-4f

/// Where palm mute leaves the recordings' highs: from open (no filter) to
/// HD_PALM_HZ fully pressed, on a log scale.
#define HD_OPEN_HZ 16000.0
#define HD_PALM_HZ 900.0

/// The recording for [note] in the layer [velocity] (1-127) falls in, or
/// the nearest key recorded in that layer when [note] itself is not.
static const gf_riff_note* hd_note(const gf_riff_noise_bank* b, int note, int velocity) {
    int want = GF_RIFF_LAYERS - 1;
    for (int l = 0; l < GF_RIFF_LAYERS; ++l) {
        if (velocity <= b->layer_top[l]) { want = l; break; }
    }
    // The layer asked for first, then the nearest ones (a soundfont may
    // lack some); in a layer, search outwards from the key: the closest
    // recording shifts the least.
    for (int dl = 0; dl < GF_RIFF_LAYERS; ++dl) {
        for (int sl = -1; sl <= 1; sl += 2) {
            const int layer = want + sl * dl;
            if (layer < 0 || layer >= GF_RIFF_LAYERS || (dl == 0 && sl > 0)) continue;
            for (int d = 0; d < 128; ++d) {
                for (int sgn = -1; sgn <= 1; sgn += 2) {
                    const int k = note + sgn * d;
                    if (k >= 0 && k < 128 && b->notes[layer][k].data) return &b->notes[layer][k];
                }
            }
        }
    }
    return NULL;
}

/// Starts string [s]'s recorded note for a pick at [vel] (0-1): the one
/// already sounding moves to the fading slot.
static void hd_start(gf_riff* r, rstring* s, float vel) {
    if (!hd_on(r)) return;
    const int velocity = (int)lrintf(clampf(vel, 0.0f, 1.0f) * 127.0f);
    const gf_riff_note* smp = hd_note(hd_bank(r), s->note, velocity < 1 ? 1 : velocity);
    if (!smp) return;
    if (s->hd.smp) s->hd_old = s->hd;
    s->hd.smp = smp;
    s->hd.pos = 0.0;
    s->hd.ratio = 0.0f;   // set on the first chunk
    s->hd.lp = 0.0f;
    // FluidSynth's default velocity curve: 40 dB over the key's travel.
    const float gain = r->p.guitar == GF_RIFF_GUITAR_CLASSICAL ? HD_GAIN_CLASSICAL : HD_GAIN_FOLK;
    s->hd.gain = gain * vel * vel;
}


/// One of the [n] recordings in [set], chosen by [u] in [-1, 1).
static const gf_riff_sample* sample_of(const gf_riff_sample* set, int n, float u) {
    int i = (int)((u + 1.0f) * 0.5f * (float)n);
    if (i < 0) i = 0;
    if (i >= n) i = n - 1;
    return &set[i];
}

/// Recording [s] at [pos], linearly interpolated; 0 past its end.
static float smp_read(const gf_riff_sample* s, double pos) {
    const int k = (int)pos;
    if (k < 0 || k >= s->len) return 0.0f;
    if (k + 1 >= s->len) return s->data[k];
    const float f = (float)(pos - (double)k);
    return s->data[k] + (s->data[k + 1] - s->data[k]) * f;
}

/// Starts recording [s] at [gain], played [speed] times its recorded speed
/// (a pitch shift), after [wait] output samples. Takes a free voice, or the
/// quietest one.
static void smp_start(gf_riff* r, const gf_riff_sample* s, float gain, float speed, int wait) {
    int best = 0;
    float quietest = 1e30f;
    for (int i = 0; i < SMP_VOICES; ++i) {
        if (!r->smp[i].s) { best = i; break; }
        if (r->smp[i].gain < quietest) { quietest = r->smp[i].gain; best = i; }
    }
    smp_voice* v = &r->smp[best];
    v->s = s;
    v->pos = 0.0;
    v->step = (double)speed * s->rate / r->rate;
    v->gain = gain;
    v->wait = wait > 0 ? wait : 0;
}

/// Adds the playing recordings to this chunk's [smp_buf].
static void smp_chunk(gf_riff* r, int n) {
    for (int v = 0; v < SMP_VOICES; ++v) {
        smp_voice* sv = &r->smp[v];
        for (int i = 0; i < n && sv->s; ++i) {
            if (sv->wait > 0) { sv->wait--; continue; }
            r->smp_buf[i] += sv->gain * smp_read(sv->s, sv->pos);
            sv->pos += sv->step;
            if (sv->pos >= (double)(sv->s->len - 1)) sv->s = NULL;
        }
    }
}

/// The bank's pick attack recorded nearest to [note].
static int nearest_pick(const gf_riff_noise_bank* b, int note) {
    int best = 0;
    for (int k = 1; k < b->n_picks; ++k) {
        if (abs(b->pick_key[k] - note) < abs(b->pick_key[best] - note)) best = k;
    }
    return best;
}

/// The strings of the guitar the selector names (see k_strings).
static const string_set* guitar_strings(const gf_riff* r) {
    return &k_strings[r->p.guitar];
}

/// Reads ring [b] [delay] samples back from write index [w], between samples,
/// by third-order Lagrange interpolation. [delay] must be at least 2.
static float read_lagrange(const float* b, int w, float delay) {
    const int base = (int)floorf(delay) - 1;
    const float d = delay - (float)base;      // in [1, 2)
    const float dm1 = d - 1.0f, dm2 = d - 2.0f, dm3 = d - 3.0f;
    const float h0 = -dm1 * dm2 * dm3 * (1.0f / 6.0f);
    const float h1 = d * dm2 * dm3 * 0.5f;
    const float h2 = -d * dm1 * dm3 * 0.5f;
    const float h3 = d * dm1 * dm2 * (1.0f / 6.0f);
    const int i = w - base;
    return h0 * b[i & MASK] + h1 * b[(i - 1) & MASK]
         + h2 * b[(i - 2) & MASK] + h3 * b[(i - 3) & MASK];
}

/// Reads ring [b] [delay] samples back, linearly interpolated: enough for
/// the pickup and pick combs, whose delays move slowly if at all.
static float read_linear(const float* b, int w, float delay) {
    const int k = (int)delay;
    const float f = delay - (float)k;
    const float a = b[(w - k) & MASK], c = b[(w - k - 1) & MASK];
    return a + (c - a) * f;
}

// ── Loss filter and tuning ──────────────────────────────────────────────────

/// |1 + a e^{-jw}|: the loss filter's denominator magnitude.
static double den_mag(double a, double w) {
    const double re = 1.0 + a * cos(w), im = -a * sin(w);
    return sqrt(re * re + im * im);
}

/// Phase delay, in samples, of the loss filter b / (1 + a z^-1) at [w].
static double loss_delay(double a, double w) {
    return atan2(-a * sin(w), 1.0 + a * cos(w)) / w;
}

/// Phase delay of one all-pass (c + z^-1) / (1 + c z^-1) at [w].
static double allpass_delay(double c, double w) {
    const double num = atan2(-sin(w), c + cos(w));
    const double den = atan2(-c * sin(w), 1.0 + c * cos(w));
    return -(num - den) / w;
}

/// Decay time of the fundamental, seconds, for note frequency [f0]: the
/// sustain control sets the open low E's, and higher notes die sooner, as
/// on a real guitar.
static double t60_fundamental(double sustain, double f0) {
    const double ref = 2.0 * pow(10.0, sustain);
    return ref * pow(note_hz(k_open[0]) / f0, 0.9);
}

/// Solves the loss filter of plane [pol] of string [s] so its fundamental
/// dies in [t0] seconds and the 4 kHz region in [th]: two conditions, two
/// coefficients. Bisection on the pole (the decay ratio is monotonic in it),
/// then the gain from the first condition.
static void solve_loss(gf_riff* r, rstring* s, int pol, double f0, double t0, double th) {
    const double w0 = 2.0 * M_PI * f0 / r->rate;
    const double hh = fmin(HIGH_HZ, 0.45 * r->rate);
    const double wh = 2.0 * M_PI * fmax(hh, 1.5 * f0) / r->rate;
    // Gain per trip round the loop; the loop runs f0 times a second.
    const double m0 = pow(10.0, -3.0 / (f0 * t0));
    const double mh = pow(10.0, -3.0 / (f0 * th));
    const double want = mh / m0;   // how much more the highs lose per trip
    double lo = -0.999, hi = 0.0;
    for (int i = 0; i < 40; ++i) {
        const double a = 0.5 * (lo + hi);
        const double ratio = den_mag(a, w0) / den_mag(a, wh);
        if (ratio > want) hi = a; else lo = a;   // more negative = darker
    }
    const double a = 0.5 * (lo + hi);
    double b = m0 * den_mag(a, w0);
    // The loop must never gain at DC, or a pick could build up an offset.
    if (b / (1.0 + a) > 0.99995) b = 0.99995 * (1.0 + a);
    s->la[pol] = (float)a;
    s->lb[pol] = (float)b;
    s->lz[pol] = 0.0f;
}

/// Decay rate, dB per second, of string [string] at [hz] on [loss]:
/// interpolated between the measured bands on a log-frequency scale, held
/// flat past the first and last.
static double loss_rate(const string_loss* loss, int string, double hz) {
    const double* rate = loss[string].rate;
    if (hz <= k_loss_hz[0]) return rate[0];
    for (int k = 1; k < LOSS_KNOTS; ++k) {
        if (hz > k_loss_hz[k]) continue;
        const double u = log(hz / k_loss_hz[k - 1]) / log(k_loss_hz[k] / k_loss_hz[k - 1]);
        return rate[k - 1] + u * (rate[k] - rate[k - 1]);
    }
    return rate[LOSS_KNOTS - 1];
}

/// |(1 + b e^{-jw}) / (1 + a e^{-jw})|: the shelf loss filter's magnitude.
static double shelf_mag(double a, double b, double w) {
    return den_mag(b, w) / den_mag(a, w);
}

/// Solves the shelf loss filter (see string_loss) of plane [pol] so its
/// fundamental dies in [t0] seconds and the 4 kHz region in [th], with
/// its pole at [pole_hz]. Bisection on the zero: moving it up from the
/// pole (a flat filter) towards Nyquist cuts the highs more and more.
/// When even the strongest cut is too little (a palm-muted or released
/// string), falls back to the free one-pole, which can cut further.
static void solve_shelf(gf_riff* r, rstring* s, int pol, double f0, double t0, double th,
                        double pole_hz) {
    const double w0 = 2.0 * M_PI * f0 / r->rate;
    const double hh = fmin(HIGH_HZ, 0.45 * r->rate);
    const double wh = 2.0 * M_PI * fmax(hh, 1.5 * f0) / r->rate;
    const double m0 = pow(10.0, -3.0 / (f0 * t0));
    const double mh = pow(10.0, -3.0 / (f0 * th));
    const double want = mh / m0;
    const double a = -exp(-2.0 * M_PI * fmin(pole_hz, 0.45 * r->rate) / r->rate);
    const double b_max = 0.999;
    if (shelf_mag(a, b_max, wh) / shelf_mag(a, b_max, w0) > want) {
        solve_loss(r, s, pol, f0, t0, th);
        return;
    }
    double lo = a, hi = b_max;
    for (int i = 0; i < 40; ++i) {
        const double b = 0.5 * (lo + hi);
        const double ratio = shelf_mag(a, b, wh) / shelf_mag(a, b, w0);
        if (ratio > want) lo = b; else hi = b;   // higher zero = darker
    }
    const double b = 0.5 * (lo + hi);
    double g = m0 / shelf_mag(a, b, w0);
    // Never a gain at DC (see solve_loss).
    const double dc = g * (1.0 + b) / (1.0 + a);
    if (dc > 0.99995) g *= 0.99995 / dc;
    s->la[pol] = (float)a;
    s->lb[pol] = (float)g;
    s->lz[pol] = (float)b;
}

/// Delay the loop's filters add at [f0]: the loss filter and the stiffness
/// all-passes. Subtracted from the delay line so the note is in tune.
static double filter_delay(const gf_riff* r, const rstring* s, int pol, double f0) {
    const double w0 = 2.0 * M_PI * f0 / r->rate;
    // The pole delays, the zero advances: the zero's phase is the
    // pole's formula with the opposite sign.
    double d = loss_delay(s->la[pol], w0) - loss_delay(s->lz[pol], w0);
    if (s->c_disp != 0.0f) d += DISP_SECTIONS * allpass_delay(s->c_disp, w0);
    return d;
}

/// The two planes beat slowly against each other: a fraction of a hertz on
/// the low strings, a little more higher up (see string_set). The main
/// plane, picked harder and ringing longer, is the note; the second sits
/// slightly sharp of it.
static double plane_hz(const gf_riff* r, int pol, double f0) {
    if (!r->humanize || pol == 0) return f0;
    const string_set* set = guitar_strings(r);
    return f0 + set->beat_hz + set->beat_per_hz * f0;
}

/// How hard the pick strikes plane [pol]: the second, less (see
/// string_set.plane2_exc).
static float plane_exc(const gf_riff* r, int pol) {
    return pol == 0 ? 0.7f : guitar_strings(r)->plane2_exc;
}

/// How long plane [pol] rings against the note's decay time: the second
/// dies a little sooner.
static double plane_t60(const gf_riff* r, int pol) {
    return pol == 0 ? 1.0 : guitar_strings(r)->plane2_t60;
}

/// Share of a period the tilt's delay spans (see build_burst), drawn per
/// pick between these.
#define TILT_MIN 0.15
#define TILT_MAX 0.45
/// Level of the tilted burst against the plain one: the difference of two
/// copies is about 1.4 times louder on average.
#define TILT_GAIN 0.7f

// ── String assignment ───────────────────────────────────────────────────────

/// Moves [note] by octaves into the range the guitar can play: a piano's,
/// far wider than a real guitar's, so a keyboard player never hears a note
/// jump an octave in the middle of a line. Only notes past a piano's ends
/// fold back.
static int fold_note(int note) {
    while (note < GF_RIFF_NOTE_MIN) note += 12;
    while (note > GF_RIFF_NOTE_MAX) note -= 12;
    return note;
}

/// How many semitones [note] lies outside string [i]'s range, 0 inside it.
/// Below the low E, the low string plays the note as if tuned down (a
/// baritone guitar); past the 24th fret, the high string keeps climbing.
/// Every other string's range is its open note to its 24th fret.
static int out_of_range(int i, int note) {
    const int fret = note - k_open[i];
    const int lowest = i == 0 ? GF_RIFF_NOTE_MIN - k_open[0] : 0;
    const int highest = i == GF_RIFF_STRINGS - 1 ? GF_RIFF_NOTE_MAX - k_open[i] : GF_RIFF_FRETS;
    if (fret < lowest) return lowest - fret;
    if (fret > highest) return fret - highest;
    return 0;
}

/// How unwelcome string [i] is for [note]: low frets first (open-position
/// voicings, as a guitarist reaches for), strings still held or ringing
/// last; a string out of its range only when the ones in range are busy.
static double string_cost(const gf_riff* r, int i, int note) {
    const rstring* s = &r->s[i];
    const int fret = note - k_open[i];
    double cost = fret < 0 ? -fret : fret;
    // Out of its range, a string still plays the note, retuned: a keyboard
    // player's E2 and F2 together, which only the low E string reaches on a
    // real guitar, then both sound instead of one cutting the other off.
    const int out = out_of_range(i, note);
    if (out > 0) cost += OUT_OF_RANGE_COST + out;
    if (s->held) cost += 1000.0 + (double)(r->clock - s->age) * -0.001;
    else if (s->active && !s->released) cost += 100.0;
    else if (s->active) cost += 10.0;
    return cost;
}

/// Picks the string for [note]: the one already playing it, or the
/// cheapest. Among held strings, the cost favours the oldest pick, so a
/// seventh note steals the string that was picked first.
static int choose_string(const gf_riff* r, int note) {
    for (int i = 0; i < GF_RIFF_STRINGS; ++i) {
        if (r->s[i].active && r->s[i].note == note) return i;
    }
    int best = -1;
    double best_cost = 0.0;
    for (int i = 0; i < GF_RIFF_STRINGS; ++i) {
        const double c = string_cost(r, i, note);
        if (c < 0.0) continue;
        if (best < 0 || c < best_cost) { best = i; best_cost = c; }
    }
    return best;
}

// ── Picking ─────────────────────────────────────────────────────────────────

/// Builds the pick burst for string [s]: a smooth push, as the pick drags
/// the string aside and lets go, with a little noise for the scrape of the
/// pick and so no two picks are identical; low-passed by how
/// soft the attack and the note are, then combed by the pick position.
/// Scaled so the string starts at a level set by the velocity.
///
/// Share of a pick's burst that ends in the slip click: the Pick noise
/// control, more of it for a hard pick (Attack).
static float pick_slip(const gf_riff* r) {
    const float amount = clampf(r->p.pick_noise, 0.0f, 1.0f);
    return SLIP_MAX * guitar_strings(r)->slip_share * amount
         * (0.4f + 0.6f * clampf(r->p.attack, 0.0f, 1.0f));
}

/// Starts the tick of a finger lifting off string [s], fretted: a short,
/// dull burst of band-passed noise, lower and softer than a pick's scrape,
/// louder after a harder note.
static void start_lift(gf_riff* r, rstring* s) {
    const float amount = clampf(r->p.finger_noise, 0.0f, 1.0f);
    if (amount <= 0.0f || s->fret <= 0 || s->dead || s->env < 1e-6f) return;
    if (samples_on(r) && r->bank->n_lifts > 0) {
        // A recorded finger leaving the strings, a little faster or slower
        // each time so no two sound alike.
        const gf_riff_sample* rec = sample_of(r->bank->lifts, r->bank->n_lifts, finger_rand(r));
        const float speed = 0.95f + 0.05f * finger_rand(r);
        smp_start(r, rec, SMP_LIFT_GAIN * amount * (0.5f + 0.5f * s->vel), speed, 0);
        return;
    }
    const float tau = 0.003f;
    const double f = fmin(900.0, 0.4 * r->rate), q = 1.0;
    const double w0 = 2.0 * M_PI * f / r->rate;
    const double alpha = sin(w0) / (2.0 * q), a0 = 1.0 + alpha;
    // Scaled so the band-passed noise keeps LIFT_LEVEL (see start_scrape).
    s->lf_amp = LIFT_LEVEL * amount * (0.5f + 0.5f * s->vel)
              * (float)sqrt(3.0 * q * 0.5 * r->rate / f);
    s->lf_decay = expf(-1.0f / (tau * r->rate));
    s->lf_left = (int)(8.0f * tau * r->rate);
    s->lf_b0 = (float)(alpha / a0);
    s->lf_a1 = (float)(-2.0 * cos(w0) / a0);
    s->lf_a2 = (float)((1.0 - alpha) / a0);
    s->lf_x1 = s->lf_x2 = s->lf_y1 = s->lf_y2 = 0.0f;
}

/// One sample of the lift tick.
static float lift_tick(gf_riff* r, rstring* s) {
    if (s->lf_left <= 0) return 0.0f;
    s->lf_left--;
    const float x = finger_rand(r);
    const float y = s->lf_b0 * (x - s->lf_x2) - s->lf_a1 * s->lf_y1 - s->lf_a2 * s->lf_y2;
    s->lf_x2 = s->lf_x1; s->lf_x1 = x;
    s->lf_y2 = s->lf_y1; s->lf_y1 = y;
    const float v = y * s->lf_amp;
    s->lf_amp *= s->lf_decay;
    return v;
}

/// The same, from the squeak's own generator (see gf_riff.snoise).
static float slide_rand(gf_riff* r) {
    r->snoise = r->snoise * 1664525u + 1013904223u;
    return (float)((int32_t)r->snoise) * (1.0f / 2147483648.0f);
}

/// A random number between [lo] and [hi], from the squeak's generator.
static float finger_between(gf_riff* r, float lo, float hi) {
    return lo + (hi - lo) * 0.5f * (slide_rand(r) + 1.0f);
}

/// Notes that string [s] is let go: a fretted note on a wound string puts
/// the hand where moving away will squeak (see SLIDE_CHANCE).
static void note_slide_source(gf_riff* r, const rstring* s) {
    if ((int)(s - r->s) >= guitar_strings(r)->wound || s->fret <= 0 || s->dead) return;
    r->sl_wound = 1;
    const double held = r->time - s->started;
    if (held > r->sl_hold) r->sl_hold = held;
}

/// Every key is up: the hand may now move along the neck, and squeak. Draws
/// whether it does (SLIDE_CHANCE), and if so when, how long, how loud, how
/// high and which way its pitch goes. Draws nothing from the generator when
/// no squeak is possible, so the other noises stay as they were.
static void maybe_slide(gf_riff* r) {
    const int wound = r->sl_wound;
    const double held = r->sl_hold / r->rate;
    r->sl_wound = 0;
    r->sl_hold = 0.0;
    const float amount = clampf(r->p.finger_noise, 0.0f, 1.0f);
    if (!wound || amount <= 0.0f || !r->p.slide_auto) return;
    if (r->time - r->sl_last < SLIDE_REST_SEC * r->rate) return;
    const float chance = SLIDE_CHANCE * (float)fmin(held / SLIDE_HOLD_SEC, 1.0);
    if (finger_between(r, 0.0f, 1.0f) >= chance) return;
    r->sl_last = r->time;
    r->sl_wait = (int)(finger_between(r, SLIDE_DELAY_MIN_SEC, SLIDE_DELAY_MAX_SEC) * r->rate);
    r->sl_len = (int)(finger_between(r, SLIDE_LEN_MIN_SEC, SLIDE_LEN_MAX_SEC) * r->rate);
    r->sl_hz = finger_between(r, SLIDE_HZ_MIN, SLIDE_HZ_MAX);
    r->sl_peak = finger_between(r, 0.15f, 0.85f);
    r->sl_amp = SQUEAK_LEVEL * amount * finger_between(r, 0.35f, 1.0f);
    r->sl_left = 0;
    if (samples_on(r) && r->bank->n_slides > 0) {
        // A recorded slide instead, as loud as the drawn squeak and played
        // faster for a higher one.
        const gf_riff_sample* rec = sample_of(r->bank->slides, r->bank->n_slides, slide_rand(r));
        const float speed = r->sl_hz / (0.5f * (SLIDE_HZ_MIN + SLIDE_HZ_MAX));
        smp_start(r, rec, SMP_SLIDE_GAIN * r->sl_amp / SQUEAK_LEVEL, speed, r->sl_wait);
        r->sl_wait = -1;
    }
}

/// Sets every remembered position of the slide control to [pos]: it is
/// there now and has not moved.
static void fill_slide_ring(gf_riff* r, float pos) {
    for (int i = 0; i < SLIDE_RING; ++i) r->sl_ring[i] = pos;
}

/// Reads the slide control once a chunk: how far it moved over the last
/// SLIDE_WINDOW_SEC, in control lengths a second. A move after stillness,
/// or a big step, lands silently (see SLIDE_IDLE_SEC).
static void track_slide_control(gf_riff* r) {
    const float pos = clampf(r->p.finger_slide, 0.0f, 1.0f);
    if (!r->sl_init) {
        r->sl_init = 1;
        r->sl_pos = pos;
        r->sl_moved = -1e12;
        fill_slide_ring(r, pos);
    }
    if (pos != r->sl_pos) {
        const float step = fabsf(pos - r->sl_pos);
        const int landing = r->time - r->sl_moved > SLIDE_IDLE_SEC * r->rate
                         || step > SLIDE_JUMP
                         || (pos == 0.0f && step > SLIDE_LIFT);
        if (landing) {
            fill_slide_ring(r, pos);
            r->scrub_new = 1;   // a new gesture plays another recording
        }
        r->sl_pos = pos;
        r->sl_moved = r->time;
    }
    // The window, in chunks: SLIDE_WINDOW_SEC at any rate the ring can hold.
    int win = (int)(SLIDE_WINDOW_SEC * r->rate / CHUNK + 0.5);
    if (win < 1) win = 1;
    if (win > SLIDE_RING - 1) win = SLIDE_RING - 1;
    r->sl_ring[r->sl_ring_w] = pos;
    const float then = r->sl_ring[(r->sl_ring_w - win + SLIDE_RING) % SLIDE_RING];
    r->sl_ring_w = (r->sl_ring_w + 1) % SLIDE_RING;
    r->sl_target = fabsf(pos - then) * r->rate / (float)(win * CHUNK);
}

/// Tunes the winding's band-pass (see SLIDE_BODY_HZ).
static void tune_slide_body(gf_riff* r) {
    const double f = fmin(SLIDE_BODY_HZ, 0.4 * r->rate);
    const double w0 = 2.0 * M_PI * f / r->rate;
    const double al = sin(w0) / (2.0 * SLIDE_BODY_Q), a0 = 1.0 + al;
    r->sl_b0 = (float)(al / a0);
    r->sl_a1 = (float)(-2.0 * cos(w0) / a0);
    r->sl_a2 = (float)((1.0 - al) / a0);
}

/// The automatic squeak's level and pitch for this sample, advancing it:
/// the hand's speed rises to its fastest at sl_peak and falls back, and
/// the ridge rate follows it.
static void auto_slide_sample(gf_riff* r, float* amp, float* hz) {
    *amp = 0.0f;
    *hz = 0.0f;
    if (r->sl_wait >= 0 && r->sl_wait-- == 0) r->sl_left = r->sl_len;
    if (r->sl_left <= 0) return;
    const float t = 1.0f - (float)r->sl_left / (float)r->sl_len;   // 0 to 1
    r->sl_left--;
    const float speed = t < r->sl_peak
        ? sinf(0.5f * (float)M_PI * t / r->sl_peak)
        : cosf(0.5f * (float)M_PI * (t - r->sl_peak) / (1.0f - r->sl_peak));
    *amp = r->sl_amp * speed;
    *hz = r->sl_hz * (0.35f + 0.65f * speed);
}

/// The slide control's squeak level and pitch for this sample: louder and
/// higher the faster it moves.
static void control_slide_sample(gf_riff* r, float k, float amount, float* amp, float* hz) {
    r->sl_speed += (r->sl_target - r->sl_speed) * k;
    const float x = (r->sl_speed - SLIDE_SPEED_MIN) / (SLIDE_SPEED_FULL - SLIDE_SPEED_MIN);
    *amp = SQUEAK_LEVEL * amount * clampf(x, 0.0f, 1.0f);
    *hz = clampf(r->sl_speed * SLIDE_HZ_PER_SPEED, SLIDE_CTL_HZ_MIN, SLIDE_CTL_HZ_MAX);
}

/// One sample of the slide control's recording at slot [i] of this chunk:
/// a recorded slide read at the finger's speed (SMP_SCRUB_REF_SPEED), so it
/// squeaks faster and higher as the finger speeds up, at level [a] (the
/// synthesized squeak's, which it replaces), smoothed by [k].
static void scrub_tick(gf_riff* r, float k, float a, int i) {
    const float target = a / SQUEAK_LEVEL * SMP_SCRUB_GAIN;
    r->scrub_gain += (target - r->scrub_gain) * k;
    if (r->scrub_gain < 1e-6f && target <= 0.0f) return;
    if (!r->scrub || r->scrub_new) {
        r->scrub = sample_of(r->bank->slides, r->bank->n_slides, slide_rand(r));
        // Somewhere in its first half: no two gestures start alike.
        r->scrub_pos = 0.25 * (slide_rand(r) + 1.0f) * r->scrub->len;
        r->scrub_new = 0;
    }
    r->smp_buf[i] += r->scrub_gain * smp_read(r->scrub, r->scrub_pos);
    r->scrub_pos += (double)(r->sl_speed / SMP_SCRUB_REF_SPEED) * r->scrub->rate / r->rate;
    if (r->scrub_pos >= (double)(r->scrub->len - 1)) r->scrub_new = 1;
}

/// One sample of the squeak's raw sound at ridge rate [hz]: a click on
/// each ridge the finger crosses, of varying strength, over skin hiss.
static float slide_source(gf_riff* r, float hz) {
    float x = SLIDE_SKIN * slide_rand(r);
    r->sl_phase += hz / r->rate;
    if (r->sl_phase >= 1.0) {
        r->sl_phase -= 1.0;
        x += 1.0f + SLIDE_CLICK_JITTER * slide_rand(r);
    }
    return x;
}

/// Adds the hand's squeak to a chunk: the automatic one and the slide
/// control's, the louder of the two setting the ridge rate, rung through
/// the winding's band-pass. Scaled so a click train keeps about the level
/// the gain sets, whatever the band-pass's narrowness.
static void slide_chunk(gf_riff* r, float* out, float* ac, int n) {
    track_slide_control(r);
    const int quiet = r->sl_wait < 0 && r->sl_left <= 0
                   && r->sl_target == 0.0f && r->sl_speed < 1e-4f;
    if (quiet) {
        r->sl_speed = 0.0f;
        r->sl_x1 = r->sl_x2 = r->sl_y1 = r->sl_y2 = 0.0f;
        r->scrub_gain = 0.0f;
        return;
    }
    const int scrubbing = samples_on(r) && r->bank->n_slides > 0;
    const float amount = clampf(r->p.finger_noise, 0.0f, 1.0f);
    const float k = 1.0f - expf(-1.0f / (SLIDE_SMOOTH_SEC * r->rate));
    const float nyq = 0.4f * r->rate;
    const float norm = 0.5f / r->sl_b0;
    // An acoustic guitar's top hears the squeak at the bridge too, but its
    // bridge force is scaled up to the pickups' level by BRIDGE_GAIN and
    // down by Body's level compensation: the squeak goes in scaled the other
    // way, so it comes out as loud as on the electric. The folk guitar's
    // voicing EQ lifts the squeak's band: it goes in that much quieter
    // (SQUEAK_FOLK_TRIM), level with the FG460s's recorded slides again.
    const float we = r->guitar_w[GF_RIFF_GUITAR_ELECTRIC];
    const float wf = r->guitar_w[GF_RIFF_GUITAR_FOLK];
    const float wa = (1.0f - we - wf * (1.0f - SQUEAK_FOLK_TRIM))
                   * (1.0f + BODY_LOUDNESS * r->body_k) / BRIDGE_GAIN;
    for (int i = 0; i < n; ++i) {
        float a_auto, hz_auto, a_ctl, hz_ctl;
        auto_slide_sample(r, &a_auto, &hz_auto);
        control_slide_sample(r, k, amount, &a_ctl, &hz_ctl);
        if (scrubbing) {
            scrub_tick(r, k, a_ctl, i);
            a_ctl = 0.0f;   // the recording replaces the synthesized squeak
        }
        const float amp = fmaxf(a_auto, a_ctl);
        const float hz = fminf(a_auto >= a_ctl ? hz_auto : hz_ctl, nyq);
        const float x = amp > 0.0f ? amp * slide_source(r, hz) : 0.0f;
        const float y = r->sl_b0 * (x - r->sl_x2) - r->sl_a1 * r->sl_y1 - r->sl_a2 * r->sl_y2;
        r->sl_x2 = r->sl_x1; r->sl_x1 = x;
        r->sl_y2 = r->sl_y1; r->sl_y1 = y;
        out[i] += y * norm * we;
        ac[i] += y * norm * wa;
    }
}

/// Starts the scrape of a pick on string [s] (see SCRAPE_LEVEL): louder for
/// a hard, fast pick and quieter under the palm. A wound string's scrape is
/// pitched by its winding ridges, a plain string's is a short tick.
static void start_scrape(gf_riff* r, rstring* s) {
    const float amount = clampf(r->p.pick_noise, 0.0f, 1.0f);
    s->scrape_left = 0;
    if (amount <= 0.0f) return;
    if (samples_on(r) && r->bank->n_picks > 0) {
        // The pick attack recorded nearest the note, shifted to its pitch.
        const int k = nearest_pick(r->bank, s->note);
        const float speed = clampf(powf(2.0f, (float)(s->note - r->bank->pick_key[k]) / 12.0f), 0.5f, 2.0f);
        const float gain = SMP_PICK_GAIN * amount * powf(s->vel, 1.2f)
                         * (0.3f + 0.7f * clampf(r->p.attack, 0.0f, 1.0f)) * (1.0f - 0.6f * r->pm);
        smp_start(r, &r->bank->picks[k], gain, speed, 0);
        return;
    }
    const int wound = (int)(s - r->s) < guitar_strings(r)->wound;
    const float tau = wound ? 0.004f : 0.0015f;   // seconds
    s->scrape_amp = SCRAPE_LEVEL * amount * powf(s->vel, 1.2f)
                  * (0.3f + 0.7f * clampf(r->p.attack, 0.0f, 1.0f))
                  * (1.0f - 0.6f * r->pm);
    s->scrape_decay = expf(-1.0f / (tau * r->rate));
    s->scrape_left = (int)(8.0f * tau * r->rate);
    s->scrape_rise = (int)(0.0004f * r->rate) + 1;
    s->scrape_t = 0;
    // Centre: on a wound string, pick speed over the winding's pitch (a
    // harder pick moves faster; each pick lands a little differently); on a
    // plain string, the middle of the band the pickups pass.
    const float u = 0.5f * (noise(r) + 1.0f);
    double f = (wound ? (1500.0 + 2500.0 * s->vel) * (0.85 + 0.3 * u)
                      : 3500.0 * (0.85 + 0.3 * u)) * guitar_strings(r)->scrape_hz;
    if (f > 0.4 * r->rate) f = 0.4 * r->rate;
    const double q = wound ? 3.0 : 0.8;   // a whine, or a broad tick
    const double w0 = 2.0 * M_PI * f / r->rate;
    const double alpha = sin(w0) / (2.0 * q);
    const double a0 = 1.0 + alpha;
    // The band-pass keeps 0 dB at its centre, so a narrow one passes less
    // noise power: scaled by the band's share of the spectrum, every scrape
    // keeps the level SCRAPE_LEVEL sets. sqrt(3) brings uniform noise to
    // unit RMS.
    s->scrape_amp *= (float)sqrt(3.0 * q * 0.5 * r->rate / f);
    s->sc_b0 = (float)(alpha / a0);
    s->sc_a1 = (float)(-2.0 * cos(w0) / a0);
    s->sc_a2 = (float)((1.0 - alpha) / a0);
    s->sc_x1 = s->sc_x2 = s->sc_y1 = s->sc_y2 = 0.0f;
}

/// [bright] scales the cutoff: 1 for a pick, lower for a finger tapping or
/// plucking the string in a hammer-on or a pull-off. [slip] (0-1) is the
/// share of the push that ends in a sudden release, the pick's click
/// (SLIP_MAX); a finger has none.
/// Velocity the folk brightness curve is anchored at (85 of 127), and the
/// older rule's value there: the voicing (k_eq_folk) was measured at it.
#define BRIGHT_REF_VEL 0.67
#define BRIGHT_REF 0.785

/// How bright velocity [vel] (0-1) makes the pick, 0-1 of its range. The
/// older rule moves little: the softest note keeps a third of the
/// brightness. The FG460s's softest layer is far darker than that (-8 dB
/// at 2.5-5 kHz, -18 dB above 5 kHz against its normal layer) while its
/// hard layer is only a little brighter: a power curve through the older
/// rule's value at velocity 85, so the voicing measured there holds.
static double pick_brightness(const gf_riff* r, double vel) {
    const double p = guitar_strings(r)->vel_bright_pow;
    if (p <= 0.0) return 0.35 + 0.65 * vel;
    return fmin(BRIGHT_REF * pow(vel / BRIGHT_REF_VEL, p), 1.0);
}

static void build_burst(gf_riff* r, rstring* s, double period, float vel, float bright,
                        float slip) {
    // A burst of at most 4 ms, and never longer than one trip round the
    // loop (a share of it on the folk guitar, see string_set.burst_share).
    int len = (int)fmin(period * guitar_strings(r)->burst_share, 0.004 * r->rate);
    if (len < 8) len = 8;
    // Brightness: a hard pick and a hard note reach high; a finger is dark.
    const double atk = r->p.attack;
    double fc = 900.0 + 7000.0 * pow(atk, 1.5) * pick_brightness(r, vel);
    fc *= 1.0 - 0.35 * r->pm;   // the palm also dulls the attack
    fc *= bright * guitar_strings(r)->bright;   // nylon is darker than steel
    const float k = (float)(1.0 - exp(-2.0 * M_PI * fc / r->rate));
    // The slip's corner is filtered higher (SLIP_BRIGHT), below Nyquist.
    const double fc_slip = fmin(fc * SLIP_BRIGHT, 0.4 * r->rate);
    const float ks = (float)(1.0 - exp(-2.0 * M_PI * fc_slip / r->rate));
    float l1 = 0.0f, l2 = 0.0f, m1 = 0.0f, m2 = 0.0f;
    // Pick position: from near the bridge (thin) to over the neck (round),
    // a fraction of the open string, as the pick does not move with frets.
    const double beta = (0.05 + 0.30 * clampf(r->p.pick_pos, 0.0f, 1.0f))
                      * guitar_strings(r)->pick_scale;
    float comb = (float)(beta * s->open_period);
    if (comb > 0.5f * (float)period) comb = 0.5f * (float)period;
    const int total = len + (int)comb + 2;
    float* e = s->exc;
    for (int i = 0; i < total; ++i) {
        float x = 0.0f, y = 0.0f;
        if (i < len) {
            const float win = 0.5f - 0.5f * cosf(2.0f * (float)M_PI * (i + 0.5f) / len);
            // The push is mostly a smooth bump; the noise share is small so
            // picks vary by about a decibel, as a player's do, not more.
            const float grain = 1.0f + 0.35f * noise(r);
            x = (1.0f - slip) * win * grain;
            // The slip: the string follows the pick further and further,
            // then drops back as it slides off the edge.
            y = slip * ((float)(i + 1) / (float)len) * grain;
        }
        l1 += (x - l1) * k;
        l2 += (l1 - l2) * k;
        m1 += (y - m1) * ks;
        m2 += (m1 - m2) * ks;
        e[i] = l2 + m2;
    }
    // Comb, in place from the end so earlier samples are still unfiltered.
    for (int i = total - 1; i >= 0; --i) {
        const float back = (float)i - comb;
        float v = 0.0f;
        if (back >= 0.0f) {
            const int k0 = (int)back;
            const float f = back - (float)k0;
            v = e[k0] + (e[k0 + 1 < total ? k0 + 1 : k0] - e[k0]) * f;
        }
        e[i] -= v;
    }
    // Level: the loop holds one period, so set its RMS over a period.
    double energy = 0.0;
    for (int i = 0; i < total; ++i) energy += (double)e[i] * e[i];
    const double target = 0.5 * pow(vel, 1.4);
    const float g = energy > 0.0 ? (float)(target * sqrt(period / energy)) : 0.0f;
    for (int i = 0; i < total; ++i) e[i] *= g;
    s->exc_len = total;
    s->exc_pos = 0;
    // Tilt: a pick never moves exactly along one plane, and the string
    // leaves its edge twisting. The second plane gets the burst minus a
    // copy of itself a fraction of a period later, a comb whose notches
    // land on different harmonics each pick, so each harmonic beats to its
    // own depth, as on a real string, not all of them alike.
    s->tilt_lag = 0;
    if (guitar_strings(r)->tilt) {
        const double u = TILT_MIN + (TILT_MAX - TILT_MIN) * (0.5 + 0.5 * noise(r));
        s->tilt_lag = (int)(u * period);
    }
}

/// Stretch, in cents, of harmonic [n] of a loop of [period] samples through
/// DISP_SECTIONS all-passes of coefficient [c], the loop being tuned so the
/// fundamental stays exact. Solved by fixed point: harmonic n sits where n
/// trips of 2 pi fit in the loop's delay at that frequency. Returns a huge
/// value when the coefficient cannot fit in the loop.
static double dispersion_stretch(double c, double period, int n) {
    const double w0 = 2.0 * M_PI / period;
    const double d = period - DISP_SECTIONS * allpass_delay(c, w0);
    if (d < 4.0) return 1e9;
    double w = n * w0;
    for (int i = 0; i < 12; ++i) {
        w = 2.0 * M_PI * n / (d + DISP_SECTIONS * allpass_delay(c, w));
        if (w >= M_PI) return 1e9;
    }
    return 1200.0 * log2(w / (n * w0));
}

/// Sets the stiffness all-passes of string [s] for [note] at [fret]: the
/// coefficient whose stretch of the 10th harmonic (or the highest one below
/// 40% of Nyquist) matches the string's inharmonicity. A note-on cost of a
/// few hundred trigonometric calls, nothing per sample.
static void design_dispersion(const gf_riff* r, rstring* s, int string, int note, int fret) {
    const double period = r->rate / note_hz(played_pitch(r, note));
    int n = (int)(0.2 * period);
    if (n > 10) n = 10;
    if (n < 2) { s->c_disp = 0.0f; return; }
    // Past the 24th fret the high string is an invented extension: its
    // stiffness stays where a real fretboard ends rather than growing
    // without bound as the string shortens.
    const int f = fret > GF_RIFF_FRETS ? GF_RIFF_FRETS : fret;
    // Never stiffer than the high E at its 24th fret, the stiffest a real
    // fretboard gets: a string playing out of its range (see string_cost),
    // such as the wound low E retuned for a note five octaves up, would
    // otherwise get all-passes so strong that a bend pumps energy into the
    // loop.
    const string_set* set = guitar_strings(r);
    const double measured = set->loss != NULL ? set->loss[string].inharm : 1.0;
    const double b = fmin(k_inharm[string] * set->inharm * measured * pow(2.0, 2.0 * f / 12.0),
                          k_inharm[GF_RIFF_STRINGS - 1] * pow(2.0, 2.0 * GF_RIFF_FRETS / 12.0));
    const double want = 1200.0 * log2(sqrt(1.0 + b * n * n));
    double lo = -0.95, hi = 0.0;   // more negative = more stretch
    for (int i = 0; i < 24; ++i) {
        const double c = 0.5 * (lo + hi);
        if (dispersion_stretch(c, period, n) > want) lo = c; else hi = c;
    }
    s->c_disp = (float)(0.5 * (lo + hi));
}

/// Starts [note] on string [s] now: the loop takes the new length and the
/// pick burst starts.
static void start_note(gf_riff* r, rstring* s, int note, int fret, int velocity, int dead) {
    s->dead = dead;
    s->n_fingers = 0;      // a pick starts afresh: no finger to pull off to
    s->peak_env = 0.0f;
    s->note = note;
    s->tuned = note;
    s->fret = fret;
    s->vel = clampf((float)velocity / 127.0f, 0.0f, 1.0f);
    s->released = 0;
    s->sustained = 0;
    s->active = 1;
    s->loss_note = -1;     // solve the loss filters again
    const double period = r->rate / note_hz(played_pitch(r, note));
    design_dispersion(r, s, (int)(s - r->s), note, fret);
    start_scrape(r, s);
    if (s->env < 1e-9f) {
        // A silent string starts at the right length rather than gliding.
        for (int p = 0; p < POLS; ++p) {
            s->d[p] = (float)(r->rate / plane_hz(r, p, note_hz(played_pitch(r, note))));
        }
    }
    build_burst(r, s, period, s->vel, 1.0f, pick_slip(r));
    hd_start(r, s, s->vel);
}

/// Ends a damping: folds the loop gain back into the rings, so the string
/// carries on from where the damping left it with the gain back at 1.
///
/// The whole ring is folded, not just the current loop: samples written
/// while the gain was low are stored large, and a new note lower than the
/// old one reads further back than the old loop reached. Leaving those
/// unfolded made a quick run of re-picks dropping in pitch explode. Two
/// rings of BUF samples, once per pick: a few microseconds.
static void end_damping(rstring* s) {
    for (int p = 0; p < POLS; ++p) {
        for (int k = 0; k < BUF; ++k) s->buf[p][k] *= s->gain;
    }
    s->gain = 1.0f;
    s->repick_left = 0;
}

// ── Public API: events ──────────────────────────────────────────────────────

// ── Legato: hammer-ons and pull-offs ──────────────────────────────────────────

/// Whether a new note slurs on string [last], the last one played: with the
/// Legato switch or pedal, while [last]'s key is down or was let go only
/// just now (LEGATO_GAP_SEC); with Overlap, only when the new key went
/// down while [last]'s key was still held and no other key is, as a legato
/// line on a keyboard is played. A melody over a held chord is picked, so it
/// does not swallow a chord note.
static int legato_wanted(const gf_riff* r, int last) {
    const rstring* s = &r->s[last];
    if (r->p.legato || r->legato_pedal) {
        // The finger must still be on the string: its key down, or let go
        // within LEGATO_GAP_SEC. After that the string was lifted off and
        // the new note is picked.
        return s->held || r->time - s->lifted < LEGATO_GAP_SEC * r->rate;
    }
    if (!r->p.legato_overlap) return 0;
    if (!s->held) return 0;
    for (int i = 0; i < GF_RIFF_STRINGS; ++i) {
        if (i != last && r->s[i].held) return 0;
    }
    return 1;
}

/// The string a legato [note] slurs on, or -1 to pick it instead: the last
/// string played, if legato applies to it (legato_wanted), it still rings,
/// was not struck as part of a chord just now, and reaches [note] within a
/// hand's span (or [note] or its own note is the open string) and its range.
static int legato_string(const gf_riff* r, int note) {
    int last = -1;
    for (int i = 0; i < GF_RIFF_STRINGS; ++i) {
        const rstring* s = &r->s[i];
        if (!s->active || s->note < 0) continue;
        if (last < 0 || s->age > r->s[last].age) last = i;
    }
    if (last < 0 || !legato_wanted(r, last)) return -1;
    const rstring* s = &r->s[last];
    const int jump = note > s->note ? note - s->note : s->note - note;
    // An octave at most (GF_RIFF_LEGATO_REACH), but an open string needs no
    // finger: pulling off to it, or hammering from it, works from anywhere
    // on the neck.
    const int open = note == k_open[last] || s->fret == 0;
    if (jump == 0 || (jump > GF_RIFF_LEGATO_REACH && !open)) return -1;
    if (s->repick_left > 0 || s->env < 1e-7f || s->dead) return -1;
    if (r->time - s->started < LEGATO_CHORD_SEC * r->rate) return -1;
    if (out_of_range(last, note) > 0) return -1;
    return last;
}

/// Moves string [s] to [note] without picking it: the fretting hand alone.
/// The loop takes the new length within a chunk and is topped back up
/// towards its pick's level (top_up); the finger adds a soft tap (hammer-on,
/// going up) or a small pluck (pull-off, going down).
/// Brings string [s] back up towards the power its pick reached, for a slur
/// played at velocity [vel] (0-1): see SLUR_SUSTAIN. Rides the loop gain, as
/// the re-pick damping does, so the whole string rises at once.
static void top_up(gf_riff* r, rstring* s, float vel) {
    if (s->repick_left > 0 || s->vel <= 0.0f || s->env < 1e-12f) return;
    const float rel = fminf(vel / s->vel, 1.0f);
    const float floor_env = s->peak_env * SLUR_SUSTAIN * powf(rel, 2.8f);
    if (s->env >= floor_env) return;
    const float k = fminf(sqrtf(floor_env / s->env), BOOST_MAX);
    if (s->boost_left > 0) end_damping(s);   // fold an unfinished boost in
    s->boost_left = (int)(BOOST_SEC * r->rate);
    if (s->boost_left < 1) s->boost_left = 1;
    s->boost_mul = powf(k, 1.0f / (float)s->boost_left);
}

static void slur(gf_riff* r, rstring* s, int note, float vel) {
    top_up(r, s, vel);
    const int up = note > s->note;
    s->note = note;
    s->tuned = note;
    s->fret = note - k_open[s - r->s];
    s->loss_note = -1;     // solve the loss filters for the new length
    design_dispersion(r, s, (int)(s - r->s), note, s->fret);
    const double period = r->rate / note_hz(played_pitch(r, note));
    // A finger, not a pick: no slip, no scrape.
    if (up) build_burst(r, s, period, vel * HAMMER_LEVEL, HAMMER_BRIGHT, 0.0f);
    else build_burst(r, s, period, vel * PULL_LEVEL, PULL_BRIGHT, 0.0f);
}

/// Hammers [note] onto string [i]. The key that was sounding stays under
/// the finger if it is still down, so letting go of [note] pulls off to it.
static void hammer(gf_riff* r, int i, int note, int velocity) {
    rstring* s = &r->s[i];
    if (s->held && note > s->note && s->n_fingers < MAX_FINGERS) {
        s->fingers[s->n_fingers++] = s->note;
    }
    s->held = 1;
    s->released = 0;
    s->sustained = 0;
    s->age = ++r->clock;
    s->started = r->time;
    slur(r, s, note, clampf((float)velocity / 127.0f, 0.0f, 1.0f));
}

/// Forgets [note] as a finger held under some string's sounding note.
/// Returns 1 when it was one.
static int lift_finger(gf_riff* r, int note) {
    for (int i = 0; i < GF_RIFF_STRINGS; ++i) {
        rstring* s = &r->s[i];
        for (int k = 0; k < s->n_fingers; ++k) {
            if (s->fingers[k] != note) continue;
            for (int j = k + 1; j < s->n_fingers; ++j) s->fingers[j - 1] = s->fingers[j];
            s->n_fingers--;
            return 1;
        }
    }
    return 0;
}

/// Whether a note at [velocity] is a dead note: the Fret mute switch is on,
/// or the velocity is under the ghost-note threshold.
static int is_dead(const gf_riff* r, int velocity) {
    return r->p.fret_mute || velocity < r->p.ghost_velocity;
}

/// Velocity a ghost note is played at: the soft keys that trigger it are
/// spread over DEAD_VEL_MIN..DEAD_VEL_MAX, since a "chk" is struck firmly.
/// Notes made dead by the switch keep their velocity.
static int dead_velocity(const gf_riff* r, int velocity) {
    if (r->p.fret_mute || r->p.ghost_velocity <= 0) return velocity;
    return DEAD_VEL_MIN + (DEAD_VEL_MAX - DEAD_VEL_MIN) * velocity / r->p.ghost_velocity;
}

void gf_riff_note_on(gf_riff* r, int note, int velocity) {
    if (!r) return;
    if (velocity <= 0) { gf_riff_note_off(r, note); return; }
    note = fold_note(note);
    const int dead = is_dead(r, velocity);
    if (dead) velocity = dead_velocity(r, velocity);
    // A dead note is picked: the fingers resting on the string cannot
    // hammer it.
    const int li = dead ? -1 : legato_string(r, note);
    if (li >= 0) { hammer(r, li, note, velocity); return; }
    const int i = choose_string(r, note);
    if (i < 0) return;
    rstring* s = &r->s[i];
    s->held = 1;
    s->age = ++r->clock;
    s->started = r->time;
    const int fret = note - k_open[i];
    if (s->active && s->env > 1e-8f) {
        // Damp the ringing string for a few ms, then pick: no click, and no
        // pile-up of energy from repeated picks. A slur's boost still rising
        // is folded in first: both ride the same loop gain.
        if (s->boost_left > 0) { end_damping(s); s->boost_left = 0; }
        // Down to REPICK_FLOOR of full level, from wherever the gain is: a
        // pick landing on a damping still under way carries on to the same
        // floor instead of sinking it again.
        s->repick_left = (int)(REPICK_SEC * r->rate);
        if (s->repick_left < 1) s->repick_left = 1;
        s->repick_mul = s->gain > REPICK_FLOOR
                      ? powf(REPICK_FLOOR / s->gain, 1.0f / (float)s->repick_left) : 1.0f;
        s->pending_note = note;
        s->pending_fret = fret;
        s->pending_vel = velocity;
        s->pending_dead = dead;
        s->rattle = RATTLE_LEVEL * clampf(r->p.pick_noise, 0.0f, 1.0f)
                  * (0.3f + 0.7f * clampf(r->p.attack, 0.0f, 1.0f))
                  * (1.0f - r->pm);
        s->note = note;   // the key now belongs to this string
        s->n_fingers = 0;
        s->released = 0;
        return;
    }
    start_note(r, s, note, fret, velocity, dead);
}

/// Lifts the finger off string [s].
static void release_string(rstring* s) {
    s->held = 0;
    s->released = 1;
    s->sustained = 0;
}

/// Whether any key still holds a string.
static int any_held(const gf_riff* r) {
    for (int i = 0; i < GF_RIFF_STRINGS; ++i) {
        if (r->s[i].held) return 1;
    }
    return 0;
}

void gf_riff_note_off(gf_riff* r, int note) {
    if (!r) return;
    note = fold_note(note);
    // A finger under a hammered note: lifting it changes nothing heard.
    if (lift_finger(r, note)) return;
    int let_go = 0;
    for (int i = 0; i < GF_RIFF_STRINGS; ++i) {
        rstring* s = &r->s[i];
        if (!s->held || s->note != note) continue;
        if (s->n_fingers > 0) {
            // Pull-off: the string falls back to the finger still down.
            slur(r, s, s->fingers[--s->n_fingers], s->vel);
            continue;
        }
        s->lifted = r->time;
        start_lift(r, s);
        note_slide_source(r, s);
        let_go = 1;
        if (r->pedal) { s->held = 0; s->sustained = 1; }
        else release_string(s);
    }
    if (let_go && !any_held(r)) maybe_slide(r);
}

void gf_riff_all_notes_off(gf_riff* r) {
    if (!r) return;
    for (int i = 0; i < GF_RIFF_STRINGS; ++i) {
        r->s[i].n_fingers = 0;
        if (r->s[i].boost_left > 0) { end_damping(&r->s[i]); r->s[i].boost_left = 0; }
        if (r->s[i].active) release_string(&r->s[i]);
        if (r->s[i].repick_left > 0) end_damping(&r->s[i]);
    }
}

void gf_riff_set_tuning(gf_riff* r, const float* cents) {
    if (!r) return;
    if (!cents) {
        memset(r->tune_cents, 0, sizeof(r->tune_cents));
        return;
    }
    // A scale step is never more than a few hundred cents off its key; the
    // clamp keeps a corrupt table from asking a string for an absurd length.
    for (int k = 0; k < 128; ++k) r->tune_cents[k] = clampf(cents[k], -1200.0f, 1200.0f);
}

void gf_riff_pitch_bend(gf_riff* r, float bend) {
    if (r) r->bend = clampf(bend, -1.0f, 1.0f);
}

void gf_riff_sustain_pedal(gf_riff* r, int down) {
    if (!r) return;
    r->pedal = down ? 1 : 0;
    if (r->pedal) return;
    for (int i = 0; i < GF_RIFF_STRINGS; ++i) {
        if (r->s[i].sustained) release_string(&r->s[i]);
    }
}

void gf_riff_legato_pedal(gf_riff* r, int down) {
    if (r) r->legato_pedal = down ? 1 : 0;
}

void gf_riff_vibrato(gf_riff* r, float depth) {
    if (r) r->vib_depth = clampf(depth, 0.0f, 1.0f);
}

// ── Per-chunk updates ───────────────────────────────────────────────────────

/// Solves the loss filters again when what they depend on moved: the note,
/// palm mute, sustain, or the finger lifting.
/// How much longer string [s] rings because of the sustain pedal: 1 unless
/// the pedal is down and the string is not being damped by a lifted finger.
static float pedal_stretch(const gf_riff* r, const rstring* s) {
    if (!r->pedal || s->released) return 1.0f;
    const double x = clampf(r->p.pedal_sustain, 0.0f, 1.0f);
    return (float)pow(PEDAL_STRETCH, x);
}

/// Sustain the measured decay curves (string_loss) were taken at: the
/// control's default. Each step of 0.1 away rings 10^0.1 times longer or
/// shorter, as the older rule's sustain does.
#define LOSS_SUSTAIN_REF 0.7

/// Moves [x] towards [to] on a log scale by [press] (0 = x, 1 = to).
static double log_blend(double x, double to, double press) {
    return exp(log(x) * (1.0 - press) + log(to) * press);
}

/// Solves the loss filters of string [s] from its guitar's measured decay
/// curve (string_loss): the fundamental's and the 4 kHz region's decay
/// times come from the curve, the sustain control and the pedal stretch
/// them, palm mute, a lifted finger or a dead note shorten them as in the
/// older rule.
static void update_rule_loss(gf_riff* r, rstring* s, double f0, float sus, float stretch);

static void update_measured_loss(gf_riff* r, rstring* s, double f0, float sus, float stretch) {
    const string_set* set = guitar_strings(r);
    const int string = (int)(s - r->s);
    const double fh = fmax(fmin(HIGH_HZ, 0.45 * r->rate), 1.5 * f0);
    const double scale = set->t60 * pow(10.0, (double)sus - LOSS_SUSTAIN_REF);
    double t0 = fmin(60.0 / loss_rate(set->loss, string, f0) * scale * stretch, MAX_T60);
    double th = 60.0 / loss_rate(set->loss, string, fh) * scale * sqrt(stretch);
    // Palm mute: both move to the older rule's fully muted times.
    const double press = pow(r->pm, 0.7);
    t0 = log_blend(t0, PALM_T60, press);
    th = log_blend(th, PALM_T60 * 0.45, press);
    if (s->released) {
        t0 = fmin(t0, RELEASE_T60);
        th = fmin(th, RELEASE_T60_HIGH);
    }
    if (s->dead) {
        t0 = fmin(t0, DEAD_T60);
        th = fmin(th, DEAD_T60_HIGH);
    }
    th = fmin(th, t0);
    const double pole_hz = set->loss[string].pole_hz;
    for (int p = 0; p < POLS; ++p) {
        solve_shelf(r, s, p, f0, t0 * plane_t60(r, p), th * plane_t60(r, p), pole_hz);
    }
}

static void update_loss(gf_riff* r, rstring* s) {
    const float sus = r->p.sustain;
    const float stretch = pedal_stretch(r, s);
    if (s->loss_note == s->tuned && fabsf(s->loss_pm - r->pm) < 1e-3f
        && s->loss_sus == sus && s->loss_rel == s->released
        && s->loss_dead == s->dead && s->loss_stretch == stretch
        && s->loss_guitar == r->p.guitar) return;
    const double f0 = note_hz(played_pitch(r, s->tuned));
    const string_set* set = guitar_strings(r);
    if (set->loss != NULL) {
        update_measured_loss(r, s, f0, sus, stretch);
    } else {
        update_rule_loss(r, s, f0, sus, stretch);
    }
    s->loss_note = s->tuned;
    s->loss_pm = r->pm;
    s->loss_sus = sus;
    s->loss_rel = s->released;
    s->loss_dead = s->dead;
    s->loss_stretch = stretch;
    s->loss_guitar = r->p.guitar;
}

/// Solves the loss filters of string [s] by the older rule (the electric's,
/// and the classical's until it gets a measured curve): one decay time for
/// the fundamental, falling with pitch, and a shorter one for the highs.
static void update_rule_loss(gf_riff* r, rstring* s, double f0, float sus, float stretch) {
    const string_set* set = guitar_strings(r);
    // With the pedal down the string rings longer than held (see
    // PEDAL_STRETCH): the pedal is the player's sustainer. An acoustic
    // body takes energy from the strings to sound, so they ring shorter.
    double t0 = fmin(t60_fundamental(sus, f0) * set->t60 * stretch, MAX_T60);
    // Palm mute: the hand on the strings cuts the ring to a fixed, short
    // time whatever the sustain, moving there on a log scale as the palm
    // presses harder. Shortening by a ratio was not enough: a heavy
    // distortion compresses a 1 s tail back up to full level, and the mute
    // vanished.
    const double press = pow(r->pm, 0.7);
    t0 = exp(log(t0) * (1.0 - press) + log(PALM_T60) * press);
    // Muted, the highs still die faster than the fundamental, but not so
    // fast that only a sine is left: a near-sine into a distortion pedal
    // comes out as a square wave, the sound of a 16-bit console.
    double th = t0 / sqrt(stretch) * (0.12 + 0.33 * r->pm) * set->t60_high / set->t60;
    if (s->released) {
        t0 = fmin(t0, RELEASE_T60);
        th = fmin(th, RELEASE_T60_HIGH);
    }
    if (s->dead) {
        t0 = fmin(t0, DEAD_T60);
        th = fmin(th, DEAD_T60_HIGH);
    }
    th = fmin(th, t0);
    for (int p = 0; p < POLS; ++p) {
        solve_loss(r, s, p, f0, t0 * plane_t60(r, p), th * plane_t60(r, p));
    }
}

/// Pitch ratio from the string's energy: a hard pick stretches the string
/// and raises its pitch; it settles as the string calms down.
static double tension_ratio(const gf_riff* r, const rstring* s) {
    return 1.0 + TENSION_K * guitar_strings(r)->tension * s->env;
}

/// Target delay of plane [pol] for the current pitch, bend and vibrato.
static float target_delay(const gf_riff* r, rstring* s, int pol, double semis) {
    const double cents = r->humanize ? s->intonation + s->drift : 0.0;
    const double f0 = note_hz(played_pitch(r, s->tuned) + semis + cents / 100.0)
                    * tension_ratio(r, s);
    const double hz = plane_hz(r, pol, f0);
    double d = r->rate / hz - filter_delay(r, s, pol, hz);
    if (pol == 0) s->period_eff = r->rate / hz;
    return (float)fmax(2.0, fmin(d, BUF - 8.0));
}

/// Ends a damping-before-pick, starting the waiting note.
static void finish_repick(gf_riff* r, rstring* s) {
    end_damping(s);
    start_note(r, s, s->pending_note, s->pending_fret, s->pending_vel, s->pending_dead);
}

/// The guitar's tone knob and pickup type set the coil's resonance. Single
/// coils peak higher and sharper than humbuckers.
static void update_resonance(gf_riff* r) {
    if (fabsf(r->res_tone - r->tone) < 1e-4f && fabsf(r->res_hb - r->hb) < 1e-4f) return;
    r->res_tone = r->tone;
    r->res_hb = r->hb;
    const double base = 4300.0 + (2500.0 - 4300.0) * r->hb;
    double fc = base * pow(2.0, (r->tone - 0.7) * 1.6);
    fc = fmin(fc, 0.45 * r->rate);
    const double q = (0.75 + 1.6 * r->tone) * (1.0 - 0.25 * r->hb);
    const double w = 2.0 * M_PI * fc / r->rate, al = sin(w) / (2.0 * q), cw = cos(w);
    const double a0 = 1.0 + al;
    r->res_b0 = (float)((1.0 - cw) * 0.5 / a0);
    r->res_b1 = (float)((1.0 - cw) / a0);
    r->res_b2 = r->res_b0;
    r->res_a1 = (float)(-2.0 * cw / a0);
    r->res_a2 = (float)((1.0 - al) / a0);
}

/// Moves the smoothed controls one chunk towards their targets (~20 ms).
static void chase_controls(gf_riff* r) {
    const float k = 1.0f - expf(-(float)CHUNK / (0.02f * r->rate));
    float target_w[3] = {0.0f, 0.0f, 0.0f};
    switch (r->p.pickup) {
        case GF_RIFF_PICKUP_NECK: target_w[0] = 1.0f; break;
        case GF_RIFF_PICKUP_MIDDLE: target_w[1] = 1.0f; break;
        case GF_RIFF_PICKUP_BRIDGE: target_w[2] = 1.0f; break;
        default: target_w[0] = 0.6f; target_w[2] = 0.6f; break;
    }
    for (int i = 0; i < 3; ++i) r->pick_w[i] += (target_w[i] - r->pick_w[i]) * k;
    r->pm += (clampf(r->p.palm_mute, 0.0f, 1.0f) - r->pm) * k;
    r->hb += ((r->p.humbucker ? 1.0f : 0.0f) - r->hb) * k;
    r->tone += (clampf(r->p.tone, 0.0f, 1.0f) - r->tone) * k;
    const float lv = powf(10.0f, clampf(r->p.level_db, -60.0f, 12.0f) / 20.0f);
    r->level += (lv - r->level) * k;
    r->fb += (clampf(r->p.feedback, 0.0f, 1.0f) - r->fb) * k;
    r->buzz += (clampf(r->p.fret_buzz, 0.0f, 1.0f) - r->buzz) * k;
    for (int g = 0; g < GF_RIFF_GUITAR_COUNT; ++g) {
        const float want = g == r->p.guitar ? 1.0f : 0.0f;
        float w = r->guitar_w[g] + (want - r->guitar_w[g]) * k;
        if (fabsf(want - w) < 1e-4f) w = want;
        r->guitar_w[g] = w;
    }
    r->body_k += (clampf(r->p.body, 0.0f, 1.0f) - r->body_k) * k;
    const float strings = (r->p.noises_only || hd_on(r)) ? 0.0f : 1.0f;
    r->strings_w += (strings - r->strings_w) * k;
    // Snaps from -60 dB: Noises only must leave no trace of the strings.
    if (fabsf(strings - r->strings_w) < 1e-3f) r->strings_w = strings;
    const float hd = hd_on(r) ? 1.0f : 0.0f;
    r->hd_w += (hd - r->hd_w) * k;
    if (fabsf(hd - r->hd_w) < 1e-3f) r->hd_w = hd;
}

// ── Per-sample processing ───────────────────────────────────────────────────

/// One plane of one string, one sample: read the loop, lose energy, add
/// stiffness, add the pick, write back.
static float plane_tick(rstring* s, int p, float d, float exc) {
    const float x = s->gain * read_lagrange(s->buf[p], s->w, d);
    s->lp[p] = s->lb[p] * (x + s->lz[p] * s->lx[p]) - s->la[p] * s->lp[p];
    s->lx[p] = x;
    float y = s->lp[p];
    if (s->c_disp != 0.0f) {
        const float c = s->c_disp;
        for (int k = 0; k < DISP_SECTIONS; ++k) {
            const float o = c * y + s->ap_x[p][k] - c * s->ap_y[p][k];
            s->ap_x[p][k] = y;
            s->ap_y[p][k] = o;
            y = o;
        }
    }
    float v = y + exc;
    // Fret buzz: where the plane facing the fretboard (0) swings past the
    // frets, the string slaps them and loses a little of that swing.
    if (p == 0) {
        const float was = s->slap;
        s->slap = v > s->buzz_gap ? v - s->buzz_gap : 0.0f;
        s->pk_in = 0.0f;
        if (s->slap > 0.0f && was <= 0.0f) {
            // Impact: the swing's speed as it reaches the fret, scaled by the
            // loop length to amplitude units (the same for every note).
            const float speed = (v - s->v0_prev) * d * (1.0f / 6.2831853f);
            s->pk_in = speed / (1.0f + fabsf(speed) / BUZZ_SPEED_SAT);
        }
        s->v0_prev = v;
        if (s->slap > 0.0f) v = s->buzz_gap + BUZZ_KEEP * s->slap;
    }
    s->buf[p][s->w] = v / s->gain;
    return v;
}

/// Fret buzz barrier for string [s] now (see BUZZ_GAP_MAX): narrower as
/// Fret buzz rises, wider at higher frets. Off below a trace of the control.
static float buzz_gap(const gf_riff* r, const rstring* s) {
    if (r->buzz < 1e-3f) return 1e30f;
    const float b = r->buzz;
    const float gap = BUZZ_GAP_MIN + (BUZZ_GAP_MAX - BUZZ_GAP_MIN) * powf(1.0f - b, 1.5f);
    const int fret = s->fret > 0 ? s->fret : 0;
    return gap * (1.0f + BUZZ_GAP_PER_FRET * (float)fret);
}

/// What the pickups hear of string [s] after the sample at [w-1] was
/// written: each pickup cancels the harmonics with a node under it.
static float pickup_tick(const gf_riff* r, const rstring* s) {
    const float h = s->hist[(s->w - 1) & MASK];
    const float cap = 0.95f * s->d[0];
    float out = 0.0f;
    for (int k = 0; k < 3; ++k) {
        const float wk = r->pick_w[k];
        if (wk < 1e-4f) continue;
        float d1 = (float)(k_pickup_pos[k] * s->open_period);
        float d2 = (float)((k_pickup_pos[k] + k_coil_gap) * s->open_period);
        if (d1 > cap) d1 = cap;
        if (d2 > cap) d2 = cap;
        const float t1 = read_linear(s->hist, s->w - 1, d1);
        float back = t1;
        if (r->hb > 1e-4f) {
            const float t2 = read_linear(s->hist, s->w - 1, d2);
            back = t1 + (t2 - t1) * 0.5f * r->hb;
        }
        out += wk * k_pickup_gain[k] * (h - back);
    }
    return out;
}

/// What the bridge of an acoustic guitar feels of string [s] after the
/// sample at [w-1] was written: the string's slope where it is anchored
/// (BRIDGE_POS), the force that drives the body.
static float bridge_tick(const rstring* s) {
    const float h = s->hist[(s->w - 1) & MASK];
    float d = (float)(BRIDGE_POS * s->open_period);
    const float cap = 0.95f * s->d[0];
    if (d > cap) d = cap;
    return h - read_linear(s->hist, s->w - 1, d);
}

/// Moves the string's slow pitch drift one chunk: a new random target every
/// quarter to half second, approached over ~0.3 s.
static void chase_drift(gf_riff* r, rstring* s, int n) {
    s->drift_left -= n;
    if (s->drift_left <= 0) {
        s->drift_to = DRIFT_CENTS * noise(r);
        s->drift_left = (int)((0.25f + 0.25f * (noise(r) + 1.0f)) * r->rate);
    }
    s->drift += (s->drift_to - s->drift) * (1.0f - expf(-(float)n / (0.3f * r->rate)));
}

/// One sample of the pick's scrape: band-passed noise (see start_scrape),
/// fading in over a fraction of a millisecond and decaying fast.
static float scrape_tick(gf_riff* r, rstring* s) {
    if (s->scrape_left <= 0) return 0.0f;
    s->scrape_left--;
    // RBJ band-pass, 0 dB at its centre.
    const float x = noise(r);
    float v = s->sc_b0 * (x - s->sc_x2) - s->sc_a1 * s->sc_y1 - s->sc_a2 * s->sc_y2;
    s->sc_x2 = s->sc_x1; s->sc_x1 = x;
    s->sc_y2 = s->sc_y1; s->sc_y1 = v;
    const float rise = s->scrape_t < s->scrape_rise
                     ? (float)(s->scrape_t + 1) / (float)s->scrape_rise : 1.0f;
    s->scrape_t++;
    v *= s->scrape_amp * rise;
    s->scrape_amp *= s->scrape_decay;
    return v;
}

/// One sample of the rattle against the pick while a re-pick damps a
/// ringing string (RATTLE_LEVEL): the string, still swinging, beats against
/// the pick that is stopping it, a burst of noise as strong as its swing.
/// The swing is the string's level ([env]) under the damping's falling
/// gain, not its position this sample: the damping lasts a few
/// milliseconds, often less than one crest of a low note, and a position
/// caught near a zero crossing would leave the rattle silent.
static float rattle_tick(gf_riff* r, const rstring* s) {
    if (s->repick_left <= 0 || s->rattle <= 0.0f) return 0.0f;
    return s->rattle * sqrtf(2.0f * s->env) * s->gain * noise(r);
}

// ── Feedback ────────────────────────────────────────────────────────────────

/// Harmonic numbers the Harmonic selector offers, in its order: the
/// fundamental, the octave, the octave and a fifth, two octaves.
static const int k_fb_harm[4] = {1, 2, 3, 4};

/// Tunes string [s]'s feedback band-pass on the chosen harmonic of its note,
/// or the highest one below FB_MAX_HZ (the fundamental at worst).
static void tune_feedback(gf_riff* r, rstring* s) {
    const int sel = r->p.fb_harmonic < 0 ? 0 : (r->p.fb_harmonic > 3 ? 3 : r->p.fb_harmonic);
    if (s->fb_note == s->tuned && s->fb_harm == sel) return;
    s->fb_int = 0.0f;   // a new note or harmonic starts its control afresh
    s->fb_note = s->tuned;
    s->fb_harm = sel;
    const double f0 = note_hz(played_pitch(r, s->tuned));
    int n = k_fb_harm[sel];
    while (n > 1 && n * f0 > fmin(FB_MAX_HZ, 0.4 * r->rate)) n--;
    const double fc = fmin(n * f0, 0.45 * r->rate);
    // RBJ band-pass, 0 dB at the centre.
    const double w = 2.0 * M_PI * fc / r->rate, al = sin(w) / (2.0 * FB_Q);
    s->fb_w = (float)w;
    const double a0 = 1.0 + al;
    s->fb_b0 = (float)(al / a0);
    s->fb_a1 = (float)(-2.0 * cos(w) / a0);
    s->fb_a2 = (float)((1.0 - al) / a0);
}

/// How much of string [s]'s band-passed motion goes back into it on every
/// sample during this chunk: the amp driving the string. Only a string free
/// to ring feeds back (held, or kept by the pedal; not one being damped, and
/// less and less under the palm), and only up to a level set by Feedback,
/// so the harmonic blooms, then holds instead of running away.
static float feedback_drive(gf_riff* r, rstring* s, int n) {
    const float target = FB_LEVEL * guitar_strings(r)->feedback * r->fb * (1.0f - r->pm);
    if (s->released || s->dead || !(s->held || s->sustained) || target <= 1e-6f) {
        s->fb_int = 0.0f;
        return 0.0f;
    }
    if (s->env > FB_ENV_MAX) {
        s->fb_int = fminf(s->fb_int, 0.0f);
        return 0.0f;
    }
    const float amp = sqrtf(2.0f * s->fb_pow);   // RMS to peak, for a sine
    // Each trip round the loop scales the harmonic by (1 + drive). First
    // make up what the loop loses there on a trip (the loss filter's gain
    // at the harmonic; upper harmonics die fast, so this is most of it on a
    // high note), then grow or shrink by up to FB_GROWTH nepers a second
    // towards the target, spread over the trips the loop makes.
    const double loss = (double)s->lb[0] * shelf_mag(s->la[0], s->lz[0], s->fb_w);
    const double makeup = loss > 1e-3 ? 1.0 / loss - 1.0 : 0.0;
    const float err = clampf((target - amp) / target, -1.0f, 1.0f);
    s->fb_int = clampf(s->fb_int + FB_KI * err * (float)n / r->rate, FB_INT_MIN, FB_INT_MAX);
    const double drive = makeup
                       + (FB_GROWTH * err + s->fb_int) / note_hz(played_pitch(r, s->tuned));
    return (float)fmax(0.0, fmin(drive, FB_DRIVE_MAX));
}

/// One sample of the fret's ping (see BUZZ_PING), struck by [pk_in]. The
/// strike is one sample long, and a band-pass's response to it shrinks as
/// the rate rises: scaled by the rate, the ping sounds the same at 44.1 or
/// 192 kHz.
static float ping_tick(const gf_riff* r, rstring* s) {
    const float x = s->pk_in * BUZZ_PING * (r->rate * (1.0f / 48000.0f));
    const float y = s->pk_b0 * (x - s->pk_x2) - s->pk_a1 * s->pk_y1 - s->pk_a2 * s->pk_y2;
    s->pk_x2 = s->pk_x1; s->pk_x1 = x;
    s->pk_y2 = s->pk_y1; s->pk_y1 = y;
    return y;
}

/// Tunes string [s]'s fret ping: BUZZ_PING_HZ, 8% higher per string.
static void tune_ping(const gf_riff* r, rstring* s) {
    const double f = fmin(BUZZ_PING_HZ * (1.0 + 0.08 * (double)(s - r->s)), 0.4 * r->rate);
    const double w0 = 2.0 * M_PI * f / r->rate;
    const double al = sin(w0) / (2.0 * BUZZ_PING_Q), a0 = 1.0 + al;
    s->pk_b0 = (float)(al / a0);
    s->pk_a1 = (float)(-2.0 * cos(w0) / a0);
    s->pk_a2 = (float)((1.0 - al) / a0);
}

/// Renders one string over a chunk: what the pickups hear into [out], what
/// the bridge feels into [ac]. Each is skipped while its guitar is silent.
static void string_chunk(gf_riff* r, rstring* s, float* out, float* ac, int n, double semis) {
    update_loss(r, s);
    s->buzz_gap = buzz_gap(r, s);
    chase_drift(r, s, n);
    float d0[POLS], step[POLS];
    float pick_share[POLS];   // how hard the pick strikes each plane
    for (int p = 0; p < POLS; ++p) pick_share[p] = plane_exc(r, p);
    for (int p = 0; p < POLS; ++p) {
        d0[p] = s->d[p];
        step[p] = (target_delay(r, s, p, semis) - d0[p]) / (float)n;
    }
    const float k_env = 1.0f - expf(-1.0f / (0.02f * r->rate));
    const int fb_on = r->fb > 1e-4f && s->tuned >= 0;
    const int electric = r->guitar_w[GF_RIFF_GUITAR_ELECTRIC] > 1e-4f;
    const int acoustic = r->guitar_w[GF_RIFF_GUITAR_ELECTRIC] < 1.0f - 1e-4f;
    float drive = 0.0f;
    if (fb_on) {
        tune_feedback(r, s);
        drive = feedback_drive(r, s, n);
    }
    for (int i = 0; i < n; ++i) {
        if (s->boost_left > 0) {
            s->gain *= s->boost_mul;
            if (--s->boost_left == 0) end_damping(s);
        }
        if (s->repick_left > 0) {
            s->gain *= s->repick_mul;
            if (--s->repick_left == 0) finish_repick(r, s);
        }
        float exc = 0.0f, tilt = 0.0f;   // pick burst, and its tilted copy
        if (s->exc_pos < s->exc_len) {
            const int at = s->exc_pos++;
            exc = s->exc[at];
            if (s->tilt_lag > 0 && at >= s->tilt_lag) tilt = s->exc[at - s->tilt_lag];
        }
        if (fb_on) {
            // The harmonic, picked out of the string's last sample, fed back.
            const float x = s->fb_prev;
            const float y = s->fb_b0 * (x - s->fb_x2) - s->fb_a1 * s->fb_y1 - s->fb_a2 * s->fb_y2;
            s->fb_x2 = s->fb_x1; s->fb_x1 = x;
            s->fb_y2 = s->fb_y1; s->fb_y1 = y;
            s->fb_pow += (y * y - s->fb_pow) * k_env;
            exc += drive * y;
        }
        float h = 0.0f;
        for (int p = 0; p < POLS; ++p) {
            s->d[p] = d0[p] + step[p] * (float)(i + 1);
            // The second plane hears the tilted burst (see build_burst).
            const float e = (p == 0 || s->tilt_lag == 0) ? exc : TILT_GAIN * (exc - tilt);
            h += plane_tick(s, p, s->d[p], e * pick_share[p]);
        }
        s->fb_prev = h;
        // With Noises only the string still rings, for the noises that
        // follow it (the buzz's pings, the rattle), but the pickups and the
        // bridge hear only the noises.
        const float noises = scrape_tick(r, s) + rattle_tick(r, s) + ping_tick(r, s)
                           + lift_tick(r, s);
        s->hist[s->w] = h * r->strings_w + noises * guitar_strings(r)->noises;
        s->w = (s->w + 1) & MASK;
        s->env += (h * h - s->env) * k_env;
        if (electric) out[i] += pickup_tick(r, s);
        if (acoustic) ac[i] += bridge_tick(s);
    }
    if (s->env > s->peak_env) s->peak_env = s->env;
    // A string that has died away, with no pick pending, stops computing.
    if (s->env < 1e-10f && s->exc_pos >= s->exc_len && s->repick_left == 0) {
        s->active = 0;
        if (!s->held) s->note = -1;
    }
}

/// Tunes body [b]'s resonators on [modes]: RBJ band-passes, 0 dB at their
/// centres, each scaled by its mode's gain. Modes past 40% of the rate are
/// left out.
static void tune_body(const gf_riff* r, body_bank* b, const body_mode* modes, int count) {
    b->n = 0;
    for (int k = 0; k < count && b->n < BODY_MODES; ++k) {
        if (modes[k].hz > 0.4f * r->rate) break;
        const double w0 = 2.0 * M_PI * modes[k].hz / r->rate;
        const double al = sin(w0) / (2.0 * modes[k].q), a0 = 1.0 + al;
        const int m = b->n++;
        b->b0[m] = (float)(al / a0);
        b->a1[m] = (float)(-2.0 * cos(w0) / a0);
        b->a2[m] = (float)((1.0 - al) / a0);
        b->g[m] = modes[k].rise;
    }
    // RBJ high-pass, Q 0.707.
    const double w0 = 2.0 * M_PI * BODY_LOW_HZ / r->rate;
    const double al = sin(w0) / (2.0 * 0.7071), cw = cos(w0), a0 = 1.0 + al;
    b->hp_b0 = (float)((1.0 + cw) * 0.5 / a0);
    b->hp_b1 = (float)(-(1.0 + cw) / a0);
    b->hp_b2 = b->hp_b0;
    b->hp_a1 = (float)(-2.0 * cw / a0);
    b->hp_a2 = (float)((1.0 - al) / a0);
}

/// Tunes body [b]'s voicing EQ on [bands]. Bands past 40% of the rate are
/// left out.
static void tune_eq(const gf_riff* r, body_bank* b, const body_eq_band* bands, int count) {
    b->n_eq = 0;
    for (int k = 0; k < count && b->n_eq < BODY_EQ_BANDS; ++k) {
        if (bands[k].hz > 0.4f * r->rate) continue;
        const double A = pow(10.0, bands[k].db / 40.0);
        const double w0 = 2.0 * M_PI * bands[k].hz / r->rate, c = cos(w0);
        double b0, b1, b2, a0, a1, a2;
        if (bands[k].shelf == 2) {
            const double al = sin(w0) / 2.0 * sqrt((A + 1.0 / A) * (1.0 / 0.7 - 1.0) + 2.0);
            const double sa = 2.0 * sqrt(A) * al;
            b0 = A * ((A + 1.0) - (A - 1.0) * c + sa);
            b1 = 2.0 * A * ((A - 1.0) - (A + 1.0) * c);
            b2 = A * ((A + 1.0) - (A - 1.0) * c - sa);
            a0 = (A + 1.0) + (A - 1.0) * c + sa;
            a1 = -2.0 * ((A - 1.0) + (A + 1.0) * c);
            a2 = (A + 1.0) + (A - 1.0) * c - sa;
        } else if (bands[k].shelf) {
            const double al = sin(w0) / 2.0 * sqrt((A + 1.0 / A) * (1.0 / 0.7 - 1.0) + 2.0);
            const double sa = 2.0 * sqrt(A) * al;
            b0 = A * ((A + 1.0) + (A - 1.0) * c + sa);
            b1 = -2.0 * A * ((A - 1.0) + (A + 1.0) * c);
            b2 = A * ((A + 1.0) + (A - 1.0) * c - sa);
            a0 = (A + 1.0) - (A - 1.0) * c + sa;
            a1 = 2.0 * ((A - 1.0) - (A + 1.0) * c);
            a2 = (A + 1.0) - (A - 1.0) * c - sa;
        } else {
            const double al = sin(w0) / (2.0 * bands[k].q);
            b0 = 1.0 + al * A; b1 = -2.0 * c; b2 = 1.0 - al * A;
            a0 = 1.0 + al / A; a1 = -2.0 * c; a2 = 1.0 - al / A;
        }
        const int m = b->n_eq++;
        b->eq_b0[m] = (float)(b0 / a0);
        b->eq_b1[m] = (float)(b1 / a0);
        b->eq_b2[m] = (float)(b2 / a0);
        b->eq_a1[m] = (float)(a1 / a0);
        b->eq_a2[m] = (float)(a2 / a0);
    }
}

/// One sample of body [b]'s voicing EQ.
static float body_eq(body_bank* b, float x) {
    for (int m = 0; m < b->n_eq; ++m) {
        const float y = b->eq_b0[m] * x + b->eq_b1[m] * b->eq_x1[m] + b->eq_b2[m] * b->eq_x2[m]
                      - b->eq_a1[m] * b->eq_y1[m] - b->eq_a2[m] * b->eq_y2[m];
        b->eq_x2[m] = b->eq_x1[m]; b->eq_x1[m] = x;
        b->eq_y2[m] = b->eq_y1[m]; b->eq_y1[m] = y;
        x = y;
    }
    return x;
}

/// Clears body [b]'s ringing.
static void clear_body(body_bank* b) {
    memset(b->eq_x1, 0, sizeof(b->eq_x1));
    memset(b->eq_x2, 0, sizeof(b->eq_x2));
    memset(b->eq_y1, 0, sizeof(b->eq_y1));
    memset(b->eq_y2, 0, sizeof(b->eq_y2));
    memset(b->y1, 0, sizeof(b->y1));
    memset(b->y2, 0, sizeof(b->y2));
    b->x1 = b->x2 = 0.0f;
    b->hp_x1 = b->hp_x2 = b->hp_y1 = b->hp_y2 = 0.0f;
}

/// One sample of body [b]'s high-pass (BODY_LOW_HZ).
static float body_highpass(body_bank* b, float x) {
    const float y = b->hp_b0 * x + b->hp_b1 * b->hp_x1 + b->hp_b2 * b->hp_x2
                  - b->hp_a1 * b->hp_y1 - b->hp_a2 * b->hp_y2;
    b->hp_x2 = b->hp_x1; b->hp_x1 = x;
    b->hp_y2 = b->hp_y1; b->hp_y1 = y;
    return y;
}

/// One sample of body [b] answering bridge force [x]: the sum of its modes.
static float body_tick(body_bank* b, float x) {
    float sum = 0.0f;
    for (int m = 0; m < b->n; ++m) {
        const float y = b->b0[m] * (x - b->x2) - b->a1[m] * b->y1[m] - b->a2[m] * b->y2[m];
        b->y2[m] = b->y1[m];
        b->y1[m] = y;
        sum += b->g[m] * y;
    }
    b->x2 = b->x1;
    b->x1 = x;
    return sum;
}

/// Bends [x] smoothly past [knee] so it never passes [ceil]: linear below
/// the knee, a hyperbolic tangent above it.
static float top_limit(float x, float knee, float ceil) {
    const float a = fabsf(x);
    if (a <= knee) return x;
    const float room = ceil - knee;
    const float y = knee + room * tanhf((a - knee) / room);
    return x < 0.0f ? -y : y;
}

/// Adds acoustic body [which] (0 folk, 1 classical) to [out] at weight [w]:
/// the bridge force [ac], dulled where the top stops radiating (set by the
/// tone knob), radiated plainly by the top and, by Body, through the
/// body's modes.
static void acoustic_chunk(gf_riff* r, int which, const float* ac, float* out, int n, float w) {
    const double top = which == 0 ? TOP_HZ_FOLK : TOP_HZ_CLASSICAL;
    const double fc = fmin(top * pow(2.0, (r->tone - 0.7) * 1.6), 0.45 * r->rate);
    const float k = (float)(1.0 - exp(-2.0 * M_PI * fc / r->rate));
    const float dir = BRIDGE_GAIN * w / (1.0f + BODY_LOUDNESS * r->body_k);
    const float bod = r->body_k * dir;
    body_bank* b = &r->body[which];
    // Two stages: the top rolls off at 12 dB an octave, which also rounds
    // off the pick's slip into a knock the way the electric's coil does.
    // One stage let it through as a click sharp enough to clip.
    float l1 = r->top_lp[which][0], l2 = r->top_lp[which][1];
    const float ceil = w / OUT_GAIN, knee = ACOUSTIC_KNEE * ceil;
    for (int i = 0; i < n; ++i) {
        l1 += (ac[i] - l1) * k;
        l2 += (l1 - l2) * k;
        const float v = body_eq(b, body_highpass(b, dir * l2 + bod * body_tick(b, l2)));
        out[i] += top_limit(v, knee, ceil);
    }
    r->top_lp[which][0] = l1;
    r->top_lp[which][1] = l2;
}

/// Pickup resonance over a chunk, mixed with the acoustic bodies, then the
/// DC blocker and the output level. [ac] is the strings' bridge force.
static void output_chunk(gf_riff* r, float* out, const float* ac, int n) {
    const float we = r->guitar_w[GF_RIFF_GUITAR_ELECTRIC];
    for (int i = 0; i < n; ++i) {
        const float x = out[i];
        const float y = r->res_b0 * x + r->res_b1 * r->res_x1 + r->res_b2 * r->res_x2
                      - r->res_a1 * r->res_y1 - r->res_a2 * r->res_y2;
        r->res_x2 = r->res_x1; r->res_x1 = x;
        r->res_y2 = r->res_y1; r->res_y1 = y;
        out[i] = y * we;
    }
    for (int g = 0; g < 2; ++g) {
        const float w = r->guitar_w[GF_RIFF_GUITAR_FOLK + g];
        if (w > 0.0f) acoustic_chunk(r, g, ac, out, n, w);
    }
    for (int i = 0; i < n; ++i) {
        const float y = out[i];
        const float dc = y - r->dc_x1 + r->dc_g * r->dc_y1;
        r->dc_x1 = y;
        r->dc_y1 = dc;
        // The recordings are already at output amplitude, and already a
        // guitar's sound: neither the pickups nor the body color them.
        out[i] = dc * OUT_GAIN * r->level + r->smp_buf[i] * r->level;
    }
}

/// One sample of [smp] at [pos], 4-point Hermite interpolation; 0 past its
/// end.
static float hd_read(const gf_riff_note* smp, double pos) {
    const int i = (int)pos;
    if (i < 1 || i + 2 >= smp->len) {
        return (i >= 0 && i < smp->len) ? smp->data[i] * (1.0f / 32768.0f) : 0.0f;
    }
    const float t = (float)(pos - i);
    const float y0 = smp->data[i - 1], y1 = smp->data[i], y2 = smp->data[i + 1], y3 = smp->data[i + 2];
    const float c1 = 0.5f * (y2 - y0);
    const float c2 = y0 - 2.5f * y1 + 2.0f * y2 - 0.5f * y3;
    const float c3 = 0.5f * (y3 - y0) + 1.5f * (y1 - y2);
    return (((c3 * t + c2) * t + c1) * t + y1) * (1.0f / 32768.0f);
}

/// Per-sample gain step of string [s]'s note now: the soundfont's own
/// decay stretched by Sustain, or the damping of a lifted finger, a dead
/// note or palm mute (the modelled string's times, see update_loss).
static float hd_decay_step(const gf_riff* r, const rstring* s) {
    const double db = r->p.guitar == GF_RIFF_GUITAR_CLASSICAL ? HD_DECAY_DB_CLASSICAL
                                                              : HD_DECAY_DB_FOLK;
    double t60 = 60.0 / db * pow(10.0, (double)r->p.sustain - LOSS_SUSTAIN_REF);
    t60 *= pedal_stretch(r, s);
    t60 = log_blend(t60, PALM_T60, pow(r->pm, 0.7));
    if (s->released) t60 = fmin(t60, RELEASE_T60);
    if (s->dead) t60 = fmin(t60, DEAD_T60);
    return (float)pow(10.0, -3.0 / (t60 * r->rate));
}

/// Renders voice [v] for [n] samples into [out] at weight [w], its read
/// step moving from where it was to [ratio], its gain multiplied by [step]
/// each sample, through the one-pole low-pass of coefficient [k_lp] (1 =
/// open).
static void hd_voice_chunk(hd_voice* v, float* out, int n, float w, float ratio, float step,
                           float k_lp) {
    const gf_riff_note* smp = v->smp;
    const float r0 = v->ratio > 0.0f ? v->ratio : ratio;
    const float dr = (ratio - r0) / (float)n;
    const int looped = smp->loop_end > smp->loop_start;
    for (int i = 0; i < n; ++i) {
        const float x = hd_read(smp, v->pos);
        v->lp += (x - v->lp) * k_lp;
        out[i] += v->lp * v->gain * w;
        v->gain *= step;
        v->pos += r0 + dr * (float)(i + 1);
        // The soundfont loops the tail of each recording to sustain it.
        if (looped && v->pos >= smp->loop_end) v->pos -= smp->loop_end - smp->loop_start;
        else if (!looped && v->pos >= smp->len) { v->gain = 0.0f; break; }
    }
    v->ratio = ratio;
    if (v->gain < HD_SILENT) v->smp = NULL;
}

/// Plays every string's recorded note for one chunk into r->smp_buf (after
/// the body: a recording already is a whole guitar).
static void hd_chunk(gf_riff* r, int n, double semis) {
    if (r->hd_w <= 0.0f && !r->p.hd) return;
    const double fc = exp(log(HD_OPEN_HZ) + (log(HD_PALM_HZ) - log(HD_OPEN_HZ)) * pow(r->pm, 0.7));
    const float k_lp = r->pm < 1e-3f ? 1.0f
                     : (float)(1.0 - exp(-2.0 * M_PI * fmin(fc, 0.45 * r->rate) / r->rate));
    const float swap = (float)pow(10.0, -3.0 / (HD_SWAP_SEC * r->rate));
    for (int i = 0; i < GF_RIFF_STRINGS; ++i) {
        rstring* s = &r->s[i];
        if (s->hd_old.smp) {
            hd_voice_chunk(&s->hd_old, r->smp_buf, n, r->hd_w, s->hd_old.ratio, swap, k_lp);
        }
        if (!s->hd.smp) continue;
        // The string's pitch, as the modelled loop tunes it (target_delay),
        // without the pitch glide of a hard pick: the recording has its own.
        const double cents = r->humanize ? s->intonation + s->drift : 0.0;
        const double pitch = played_pitch(r, s->tuned) + semis + cents / 100.0;
        const float ratio = (float)(pow(2.0, (pitch - s->hd.smp->pitch) / 12.0)
                                    * s->hd.smp->rate / r->rate);
        hd_voice_chunk(&s->hd, r->smp_buf, n, r->hd_w, ratio, hd_decay_step(r, s), k_lp);
    }
}

static void process_chunk(gf_riff* r, float* out, int n) {
    chase_controls(r);
    update_resonance(r);
    // Bend and vibrato, in semitones, for the whole chunk.
    r->vib_phase += 2.0 * M_PI * 5.5 * n / r->rate;
    if (r->vib_phase > 2.0 * M_PI) r->vib_phase -= 2.0 * M_PI;
    // ~8 ms: fast enough to follow a hand, slow enough to round off the
    // steps a pitch wheel sends.
    r->bend_s += (r->bend - r->bend_s) * (1.0f - expf(-(float)n / (0.008f * r->rate)));
    const double semis = r->bend_s * clampf(r->p.bend_range, 0.0f, 12.0f)
                       + 0.4 * r->vib_depth * sin(r->vib_phase);
    memset(out, 0, sizeof(float) * (size_t)n);
    memset(r->ac_buf, 0, sizeof(float) * (size_t)n);
    memset(r->smp_buf, 0, sizeof(float) * (size_t)n);
    for (int i = 0; i < GF_RIFF_STRINGS; ++i) {
        if (r->s[i].active) string_chunk(r, &r->s[i], out, r->ac_buf, n, semis);
    }
    slide_chunk(r, out, r->ac_buf, n);
    smp_chunk(r, n);
    hd_chunk(r, n, semis);
    output_chunk(r, out, r->ac_buf, n);
}

void gf_riff_process(gf_riff* r, float* out, int n) {
    if (!r || !out || n <= 0) return;
#ifdef GF_RIFF_HAS_SSE
    // Flush denormals: decaying loops otherwise slow x86 floating point
    // down by orders of magnitude. Restored on the way out.
    const unsigned int csr = _mm_getcsr();
    _mm_setcsr(csr | 0x8040);
#endif
    for (int done = 0; done < n; done += CHUNK) {
        const int len = (n - done < CHUNK) ? (n - done) : CHUNK;
        process_chunk(r, out + done, len);
        r->time += len;
    }
#ifdef GF_RIFF_HAS_SSE
    _mm_setcsr(csr);
#endif
}

// ── Lifecycle and parameters ────────────────────────────────────────────────

void gf_riff_default_params(gf_riff_params* out) {
    out->palm_mute = 0.0f;
    out->pick_pos = 0.35f;
    out->pickup = GF_RIFF_PICKUP_BRIDGE;
    out->humbucker = 1;
    out->tone = 0.7f;
    out->sustain = 0.7f;
    out->attack = 0.7f;
    out->bend_range = 2.0f;
    out->level_db = 0.0f;
    out->legato = 0;
    out->legato_overlap = 0;
    out->pedal_sustain = 0.5f;
    out->feedback = 0.0f;
    out->fb_harmonic = 1;
    out->pick_noise = 0.5f;
    out->fret_mute = 0;
    out->ghost_velocity = 0;
    out->fret_buzz = 0.0f;
    out->finger_noise = 0.3f;
    out->finger_slide = 0.0f;
    out->slide_auto = 1;
    out->guitar = GF_RIFF_GUITAR_ELECTRIC;
    out->body = 0.6f;
    out->noises_only = 0;
    out->noise_samples = 0;
    out->hd = 0;
}

void gf_riff_set_params(gf_riff* r, const gf_riff_params* p) {
    if (!r || !p) return;
    r->p = *p;
    if (r->p.pickup < 0 || r->p.pickup >= GF_RIFF_PICKUP_COUNT) r->p.pickup = GF_RIFF_PICKUP_BRIDGE;
    if (r->p.guitar < 0 || r->p.guitar >= GF_RIFF_GUITAR_COUNT) r->p.guitar = GF_RIFF_GUITAR_ELECTRIC;
    r->p.sustain = clampf(r->p.sustain, 0.0f, 1.0f);
    r->p.attack = clampf(r->p.attack, 0.0f, 1.0f);
    r->p.ghost_velocity = r->p.ghost_velocity < 0 ? 0
                        : (r->p.ghost_velocity > 127 ? 127 : r->p.ghost_velocity);
    // The fretting hand relaxing onto the strings: whatever rings dies as
    // a dead note would.
    r->p.fret_mute = r->p.fret_mute ? 1 : 0;
    if (r->p.fret_mute && !r->fret_mute) {
        for (int i = 0; i < GF_RIFF_STRINGS; ++i) {
            if (r->s[i].active) r->s[i].dead = 1;
        }
    }
    r->fret_mute = r->p.fret_mute;
}

/// Values that follow the sample rate.
static void update_rate(gf_riff* r) {
    for (int i = 0; i < GF_RIFF_STRINGS; ++i) {
        rstring* s = &r->s[i];
        s->open_period = r->rate / note_hz(k_open[i]);
        tune_ping(r, s);
    }
    r->dc_g = 1.0f - (float)(2.0 * M_PI * 20.0 / r->rate);
    tune_slide_body(r);
    tune_body(r, &r->body[0], k_body_folk, (int)(sizeof(k_body_folk) / sizeof(k_body_folk[0])));
    tune_body(r, &r->body[1], k_body_classical,
              (int)(sizeof(k_body_classical) / sizeof(k_body_classical[0])));
    tune_eq(r, &r->body[0], k_eq_folk, (int)(sizeof(k_eq_folk) / sizeof(k_eq_folk[0])));
    tune_eq(r, &r->body[1], k_eq_classical,
            (int)(sizeof(k_eq_classical) / sizeof(k_eq_classical[0])));
    // The make-up gains ride on the first band's feed-forward taps.
    const double eq_gain_db[2] = {FOLK_EQ_GAIN_DB, CLASSICAL_EQ_GAIN_DB};
    for (int g = 0; g < 2; ++g) {
        if (r->body[g].n_eq == 0) continue;
        const float k = (float)pow(10.0, eq_gain_db[g] / 20.0);
        r->body[g].eq_b0[0] *= k;
        r->body[g].eq_b1[0] *= k;
        r->body[g].eq_b2[0] *= k;
    }
    r->res_tone = -1.0f;   // recompute the resonance
}

void gf_riff_reset(gf_riff* r) {
    if (!r) return;
    for (int i = 0; i < GF_RIFF_STRINGS; ++i) {
        rstring* s = &r->s[i];
        memset(s->buf, 0, sizeof(s->buf));
        memset(s->hist, 0, sizeof(s->hist));
        memset(s->lp, 0, sizeof(s->lp));
        memset(s->ap_x, 0, sizeof(s->ap_x));
        memset(s->ap_y, 0, sizeof(s->ap_y));
        s->exc_len = s->exc_pos = 0;
        memset(&s->hd, 0, sizeof(hd_voice));
        memset(&s->hd_old, 0, sizeof(hd_voice));
        s->note = -1;
        s->tuned = -1;
        s->held = s->sustained = s->released = s->active = 0;
        s->dead = s->pending_dead = 0;
        s->lifted = -1e12;
        s->loss_dead = 0;
        s->repick_left = 0;
        s->scrape_left = 0;
        s->sc_x1 = s->sc_x2 = s->sc_y1 = s->sc_y2 = 0.0f;
        s->rattle = 0.0f;
        s->buzz_gap = 1e30f;
        s->lf_left = 0;
        s->lf_x1 = s->lf_x2 = s->lf_y1 = s->lf_y2 = 0.0f;
        s->slap = 0.0f;
        s->v0_prev = s->pk_in = 0.0f;
        s->pk_x1 = s->pk_x2 = s->pk_y1 = s->pk_y2 = 0.0f;
        s->drift = s->drift_to = 0.0f;
        s->drift_left = 0;
        s->gain = 1.0f;
        s->env = 0.0f;
        s->loss_note = -1;
        s->n_fingers = 0;
        s->peak_env = 0.0f;
        s->boost_left = 0;
        s->loss_stretch = 1.0f;
        s->fb_x1 = s->fb_x2 = s->fb_y1 = s->fb_y2 = 0.0f;
        s->fb_pow = s->fb_prev = 0.0f;
        s->fb_note = -1;
        s->fb_int = 0.0f;
        for (int p = 0; p < POLS; ++p) s->d[p] = 100.0f;
    }
    r->legato_pedal = 0;
    r->sl_wound = 0;
    r->sl_hold = 0.0;
    r->sl_last = -1e12;
    r->sl_wait = -1;
    r->sl_left = r->sl_len = 0;
    r->sl_phase = 0.0;
    r->sl_x1 = r->sl_x2 = r->sl_y1 = r->sl_y2 = 0.0f;
    r->sl_init = 0;
    r->sl_ring_w = 0;
    r->sl_target = r->sl_speed = 0.0f;
    r->res_x1 = r->res_x2 = r->res_y1 = r->res_y2 = 0.0f;
    for (int g = 0; g < 2; ++g) {
        clear_body(&r->body[g]);
        r->top_lp[g][0] = r->top_lp[g][1] = 0.0f;
    }
    r->dc_x1 = r->dc_y1 = 0.0f;
    memset(r->smp, 0, sizeof(r->smp));
    r->scrub = NULL;
    r->scrub_pos = 0.0;
    r->scrub_gain = 0.0f;
    r->scrub_new = 1;
}

/// Starts every smoothed control on its target: a fresh guitar must not
/// fade in or sweep its pickups.
static void snap_controls(gf_riff* r) {
    r->pm = r->p.palm_mute;
    r->hb = r->p.humbucker ? 1.0f : 0.0f;
    r->tone = r->p.tone;
    r->level = powf(10.0f, clampf(r->p.level_db, -60.0f, 12.0f) / 20.0f);
    r->fb = clampf(r->p.feedback, 0.0f, 1.0f);
    r->buzz = clampf(r->p.fret_buzz, 0.0f, 1.0f);
    for (int g = 0; g < GF_RIFF_GUITAR_COUNT; ++g) r->guitar_w[g] = g == r->p.guitar ? 1.0f : 0.0f;
    r->body_k = clampf(r->p.body, 0.0f, 1.0f);
    r->strings_w = (r->p.noises_only || hd_on(r)) ? 0.0f : 1.0f;
    r->hd_w = hd_on(r) ? 1.0f : 0.0f;
    const gf_riff_pickup pk = (gf_riff_pickup)r->p.pickup;
    for (int i = 0; i < 3; ++i) r->pick_w[i] = 0.0f;
    if (pk == GF_RIFF_PICKUP_NECK) r->pick_w[0] = 1.0f;
    else if (pk == GF_RIFF_PICKUP_MIDDLE) r->pick_w[1] = 1.0f;
    else if (pk == GF_RIFF_PICKUP_BRIDGE) r->pick_w[2] = 1.0f;
    else r->pick_w[0] = r->pick_w[2] = 0.6f;
}

gf_riff* gf_riff_create(float sample_rate) {
    if (!(sample_rate >= 8000.0f && sample_rate <= 192000.0f)) return NULL;
    gf_riff* r = (gf_riff*)calloc(1, sizeof(gf_riff));
    if (!r) return NULL;
    r->rate = sample_rate;
    r->noise = 0x9E3779B9u;
    r->fnoise = 0x85EBCA6Bu;
    r->snoise = 0xC2B2AE35u;
    r->humanize = 1;
    for (int i = 0; i < GF_RIFF_STRINGS; ++i) {
        r->s[i].intonation = INTONATION_CENTS * noise(r);
    }
    gf_riff_default_params(&r->p);
    update_rate(r);
    gf_riff_reset(r);
    snap_controls(r);
    return r;
}

void gf_riff_destroy(gf_riff* r) { free(r); }

void gf_riff_set_sample_rate(gf_riff* r, float sample_rate) {
    if (!r || !(sample_rate >= 8000.0f && sample_rate <= 192000.0f)) return;
    if (sample_rate == r->rate) return;
    r->rate = sample_rate;
    update_rate(r);
    gf_riff_reset(r);
}

// ── Inspection ──────────────────────────────────────────────────────────────

int gf_riff_string_note(const gf_riff* r, int s) {
    if (!r || s < 0 || s >= GF_RIFF_STRINGS || !r->s[s].active) return -1;
    return r->s[s].note;
}

int gf_riff_string_fret(const gf_riff* r, int s) {
    if (!r || s < 0 || s >= GF_RIFF_STRINGS || !r->s[s].active) return -1;
    return r->s[s].fret;
}

double gf_riff_string_period(const gf_riff* r, int s) {
    if (!r || s < 0 || s >= GF_RIFF_STRINGS) return 0.0;
    const rstring* st = &r->s[s];
    const double f = r->rate / st->d[0];
    return st->d[0] + filter_delay(r, st, 0, f);
}

void gf_riff_set_noise_bank(gf_riff* r, const gf_riff_noise_bank* bank) {
    if (!r || r->bank == bank) return;
    // Recordings of the previous bank stop: it may be about to go away.
    memset(r->smp, 0, sizeof(r->smp));
    r->scrub = NULL;
    r->scrub_gain = 0.0f;
    for (int i = 0; i < GF_RIFF_STRINGS; ++i) {
        memset(&r->s[i].hd, 0, sizeof(hd_voice));
        memset(&r->s[i].hd_old, 0, sizeof(hd_voice));
    }
    r->bank = bank;
}

void gf_riff_set_classical_bank(gf_riff* r, const gf_riff_noise_bank* bank) {
    if (!r || r->nylon == bank) return;
    // Notes of the previous bank stop: it may be about to go away.
    for (int i = 0; i < GF_RIFF_STRINGS; ++i) {
        memset(&r->s[i].hd, 0, sizeof(hd_voice));
        memset(&r->s[i].hd_old, 0, sizeof(hd_voice));
    }
    r->nylon = bank;
}

int gf_riff_debug_hd_voices(const gf_riff* r) {
    if (!r) return 0;
    int n = 0;
    for (int i = 0; i < GF_RIFF_STRINGS; ++i) n += r->s[i].hd.smp != NULL;
    return n;
}

int gf_riff_debug_sample_voices(const gf_riff* r) {
    if (!r) return 0;
    int n = r->scrub_gain > 1e-4f ? 1 : 0;
    for (int i = 0; i < SMP_VOICES; ++i) n += r->smp[i].s != NULL;
    return n;
}

float gf_riff_debug_slide_hz(const gf_riff* r) {
    if (!r || r->sl_speed < SLIDE_SPEED_MIN) return 0.0f;
    return clampf(r->sl_speed * SLIDE_HZ_PER_SPEED, SLIDE_CTL_HZ_MIN, SLIDE_CTL_HZ_MAX);
}

void gf_riff_debug_set_humanize(gf_riff* r, int enabled) {
    if (r) r->humanize = enabled ? 1 : 0;
}
