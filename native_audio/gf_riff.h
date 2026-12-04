// gf_riff.h — Riff: a physically modelled guitar.
//
// Instead of playing back recordings, Riff simulates the six strings of a
// guitar, electric or acoustic. Each string is a loop: a delay line as long
// as one period of the note, through filters that take away a little energy
// on every trip, the way a real string loses energy to the air and the
// bridge. A short burst
// of noise — the "pick" — is injected into the loop, and the loop rings at
// the note's pitch and dies away like a string. This is the extended
// Karplus-Strong / digital waveguide family (Karplus and Strong 1983; Jaffe
// and Smith, "Extensions of the Karplus-Strong Plucked-String Algorithm",
// CMJ 1983; Karjalainen, Välimäki and Tolonen, "Plucked-String Models: From
// the Karplus-Strong Algorithm to Digital Waveguides and Beyond", CMJ 1998),
// reimplemented from the papers.
//
// What each part does, in plain terms:
//
//   - **Pick.** The burst is darker for a finger or a soft note, brighter for
//     a hard pick. Where the string is picked matters: a pick near the bridge
//     sounds thin and snappy, over the neck round and warm. That is a comb
//     filter on the burst, because picking at a point cancels the harmonics
//     that have a node there.
//   - **Loss filter.** Low harmonics ring for many seconds, high ones die in
//     a fraction of a second. A one-pole low-pass in the loop, solved per
//     note so the fundamental and the 4 kHz region die in the set times.
//   - **Tuning.** The delay is read between samples (third-order Lagrange
//     interpolation), with the filters' own delay subtracted, so every note
//     is in tune and bends and vibrato glide without clicks.
//   - **Stiffness.** Wound strings are slightly stiff, so their upper
//     harmonics run a little sharp; two all-pass filters give them that.
//   - **Two planes of vibration.** A real string swings in two directions at
//     very slightly different pitches and fades differently in each; the two
//     beat slowly against each other. That slow movement is much of what
//     makes a real string sound alive, so each string runs two loops.
//   - **Pitch glide.** A hard pick stretches the string and raises its pitch
//     for a moment (tension modulation, Tolonen, Välimäki and Karjalainen,
//     IEEE TSAP 2000), modelled cheaply from the string's energy.
//   - **Pickups.** A magnetic pickup hears the string at one point, which
//     again cancels the harmonics with a node there: the neck pickup sounds
//     round, the bridge one thin and biting. A humbucker hears two points
//     side by side. The coil and the cable then make a resonant low-pass
//     around 2-5 kHz, which gives each pickup its voice (Paiva, Pakarinen and
//     Välimäki, "Acoustics and Modeling of Pickups", JAES 2012).
//   - **Acoustic guitars.** With the Guitar selector on Folk or Classical
//     there are no pickups: the strings drive the bridge, and the bridge
//     drives the wooden body, whose own resonances (the air in the box
//     around 100 Hz, the top around 200 Hz, then a thicket of plate modes)
//     give an acoustic guitar its voice. The body is a bank of resonators,
//     one per mode, after the modal body models of Karjalainen and Smith
//     ("Body Modeling Techniques for String Instrument Synthesis", ICMC
//     1996). The strings change too: a folk guitar's are heavier and lose
//     more to the body than an electric's; nylon strings are far less stiff,
//     darker, and die sooner.
//
// Playing it like a guitar. A note is given to one of the six strings, in
// standard tuning, that can play it (the low string also takes everything
// below it, the high string everything above its 24th fret, so a keyboard's
// whole range plays at pitch); two notes cannot share a string, so a
// new note on a ringing string replaces it, as on a guitar. Picking a string
// that still rings first damps it for a few milliseconds, as the pick does,
// instead of wiping it, which would click. Releasing a key lifts the finger:
// the string is damped. Palm mute, the pick position, the pickups and the
// tone act on the strings that are ringing, so a pedal or a ribbon can play
// them.
//
// Real-time safety: after gf_riff_create nothing on the hot path allocates,
// locks or logs. Every function here runs on the audio thread except create
// and destroy; the host queues events from other threads.

#ifndef GF_RIFF_H
#define GF_RIFF_H

#ifdef __cplusplus
extern "C" {
#endif

/// Number of strings.
#define GF_RIFF_STRINGS 6

/// Highest fret a note can be played at, except on the high E string.
#define GF_RIFF_FRETS 24

/// Playable range, MIDI: a piano's, A0 to C8. Below the low E the low string
/// plays as if tuned down; past the 24th fret the high string keeps climbing.
#define GF_RIFF_NOTE_MIN 21
#define GF_RIFF_NOTE_MAX 108

/// Widest slur, in semitones, that legato plays on one string: an octave. A
/// hand spans fewer frets, but a keyboard player moving a riff off its open
/// string (Thunderstruck from C4: a pedal on the 1st fret under notes up to
/// the 13th) still expects one string. A wider jump is picked on the string
/// that reaches it.
#define GF_RIFF_LEGATO_REACH 12

/// Which pickup the guitar listens through, in the order the panel lists them.
typedef enum {
    GF_RIFF_PICKUP_NECK = 0,     ///< Round, warm: the "blues" pickup.
    GF_RIFF_PICKUP_MIDDLE,
    GF_RIFF_PICKUP_BRIDGE,       ///< Thin and biting: the "rock lead" pickup.
    GF_RIFF_PICKUP_NECK_BRIDGE,  ///< Both together.
    GF_RIFF_PICKUP_COUNT
} gf_riff_pickup;

/// Which guitar Riff is, in the order the panel lists them.
typedef enum {
    GF_RIFF_GUITAR_ELECTRIC = 0, ///< Steel strings over magnetic pickups.
    GF_RIFF_GUITAR_FOLK,         ///< Steel strings on a wooden body (a dreadnought).
    GF_RIFF_GUITAR_CLASSICAL,    ///< Nylon strings on a wooden body.
    GF_RIFF_GUITAR_COUNT
} gf_riff_guitar;

/// What the player sets. Everything acts on strings that are already ringing.
typedef struct {
    float palm_mute;   ///< 0 = strings ring freely, 1 = fully muted by the palm.
    float pick_pos;    ///< 0 = picked at the bridge, 1 = over the neck.
    int   pickup;      ///< gf_riff_pickup.
    int   humbucker;   ///< 0 = single-coil pickups, 1 = humbuckers.
    float tone;        ///< The guitar's tone knob: 0 = dark, 1 = bright.
    float sustain;     ///< 0 = short (about 2 s on the low E), 1 = long (20 s).
    float attack;      ///< 0 = soft finger, 1 = hard pick.
    float bend_range;  ///< Semitones a full pitch-bend reaches (1-12).
    float level_db;    ///< Output level, dB.
    int   legato;      ///< 1 = hammer-ons and pull-offs (see gf_riff_note_on).
    int   legato_overlap; ///< 1 = slur only notes played overlapping, one at a time.
    float pedal_sustain; ///< 0 = the pedal only holds released strings, 1 = with the
                         ///< pedal down they ring about forever (×40).
    float feedback;    ///< 0-1: the amp driving the strings back (larsen). A held
                       ///< string's harmonic blooms to this level and holds.
    int   fb_harmonic; ///< Which harmonic feeds back: 0 fundamental, 1 octave,
                       ///< 2 octave and fifth, 3 two octaves.
    float pick_noise;  ///< 0-1: the pick's own noises on every picked note (its
                       ///< click as the string slips off, its scrape along the
                       ///< string, its rattle on a string still ringing). 0 =
                       ///< none. Hammer-ons and pull-offs never have them.
    int   fret_mute;   ///< 1 = the fretting hand mutes: every note is a dead note
                       ///< (a short "chk"), and turning it on stops what rings.
    int   ghost_velocity; ///< Notes softer than this (1-127) are dead notes, played
                          ///< firmly; 0 = off. Funk on a keyboard: hard keys ring,
                          ///< soft keys "chk".
    float fret_buzz;   ///< 0-1: strings slapping the frets, a guitar set up with a
                       ///< low action (or played clumsily). 0 = never; a little
                       ///< buzzes only hard notes at their attack; full buzzes
                       ///< everything. Fades as each note dies away.
    float finger_noise; ///< 0-1: the fretting hand's noises, the squeak of fingers
                        ///< sliding along the wound strings and the tick of a
                        ///< finger lifting off. 0 = none.
    float finger_slide; ///< 0-1: the hand's position along the neck, from a slide
                        ///< control (a ribbon). Moving it squeaks, louder and
                        ///< higher the faster it moves; a jump does not.
    int   slide_auto;   ///< 1 = the hand squeaks now and then on its own, once
                        ///< every key is let go after a fretted note on a
                        ///< wound string.
    int   guitar;       ///< gf_riff_guitar. On an acoustic guitar the pickups
                        ///< and their type do nothing; the tone knob sets how
                        ///< bright the body sounds.
    float body;         ///< 0-1, acoustic guitars only: how much of the wooden
                        ///< body is heard. 0 = the bridge alone, thin and
                        ///< bright like an under-saddle pickup; 1 = a full,
                        ///< booming body, as from a microphone close to it.
    int   noises_only;  ///< 1 = the strings are still played, but only their
                        ///< noises are heard (pick, rattle, fret buzz, finger
                        ///< squeaks and ticks): a layer over a sampled guitar
                        ///< played from the same notes.
    int   noise_samples; ///< 1 = play the slides, finger noises and pick attacks
                         ///< recorded in the noise bank (gf_riff_set_noise_bank)
                         ///< instead of synthesizing them. Without a bank the
                         ///< synthesized ones play.
    int   hd;           ///< 1 = acoustic guitars: the strings are the
                        ///< recorded notes of the loaded soundfont (folk:
                        ///< gf_riff_set_noise_bank; classical:
                        ///< gf_riff_set_classical_bank), played by Riff's own
                        ///< hands: one per string, following bends, slides,
                        ///< hammer-ons, palm mute and damping. The modelled
                        ///< strings then carry only their noises. Without
                        ///< recorded notes, or on another guitar, ignored.
} gf_riff_params;

/// Recorded noises read from a soundfont (gf_riff_samples.h).
typedef struct gf_riff_noise_bank gf_riff_noise_bank;

typedef struct gf_riff gf_riff;

/// Creates a guitar for [sample_rate] Hz (8-192 kHz). Returns NULL on a bad
/// rate or when memory runs out. Allocates about 800 KB.
gf_riff* gf_riff_create(float sample_rate);

void gf_riff_destroy(gf_riff* r);

/// Fills [out] with the panel's defaults.
void gf_riff_default_params(gf_riff_params* out);

/// Applies [p]. Changes are smoothed, so moving a control never clicks.
void gf_riff_set_params(gf_riff* r, const gf_riff_params* p);

/// Follows a stream that reopened at another rate. Silences every string.
void gf_riff_set_sample_rate(gf_riff* r, float sample_rate);

/// Silences every string at once.
void gf_riff_reset(gf_riff* r);

/// Plays MIDI [note] at [velocity] (1-127; 0 is a note-off). Every note of a
/// piano's range plays at its pitch (see GF_RIFF_NOTE_MIN); only notes past
/// it move by octaves into it.
///
/// Each note takes a string of its own, the one a guitarist would reach for.
/// When every string that can normally reach the note is busy, a free string
/// plays it out of its range rather than cutting a held note short.
///
/// With legato on (the panel switch, or the legato pedal), a note played on
/// its own within GF_RIFF_LEGATO_REACH semitones of the last string played is
/// slurred on that string instead of picked: a hammer-on going up, a pull-off
/// going down. Pulling off to an open string, or hammering from one, has no
/// reach limit. Notes struck together still form a chord. With
/// legato_overlap, the same happens only to a note whose key goes down while
/// the previous one, alone, is still held: keyboard legato playing. A slur
/// puts energy back into the string, so a long run keeps its level.
void gf_riff_note_on(gf_riff* r, int note, int velocity);

/// Releases MIDI [note]: its string is damped, or keeps ringing while the
/// sustain pedal is down. Releasing the top note of a hammer-on while the
/// lower key is still down pulls off to the lower note.
void gf_riff_note_off(gf_riff* r, int note);

/// Damps every string, as a hand laid across them.
void gf_riff_all_notes_off(gf_riff* r);

/// Pitch bend in [-1, 1], scaled by the bend range. Bends every string.
void gf_riff_pitch_bend(gf_riff* r, float bend);

/// Retunes the guitar note by note, for microtonal scales (the Xen module).
///
/// [cents] holds 128 deviations from equal temperament, one per MIDI note:
/// a key whose entry is -50 sounds a quarter tone flat, on whichever string
/// plays it. NULL returns to equal temperament. The table is copied, so the
/// caller may free it. Notes already ringing follow the new pitch at once.
void gf_riff_set_tuning(gf_riff* r, const float* cents);

/// Sustain pedal: while down, released strings keep ringing, and every string
/// not being damped rings longer than held alone, by Pedal sustain.
void gf_riff_sustain_pedal(gf_riff* r, int down);

/// Legato pedal (MIDI CC 68): while down, legato is on whatever the panel's
/// switch says.
void gf_riff_legato_pedal(gf_riff* r, int down);

/// Vibrato depth in [0, 1] (mod wheel or aftertouch): up to ±0.4 semitone.
void gf_riff_vibrato(gf_riff* r, float depth);

/// Hands the guitar the recorded noises to play when Noise samples is on, or
/// NULL for none. The bank is only read, never freed, by the guitar: it must
/// outlive it. Cheap: call it before every block from the audio thread.
void gf_riff_set_noise_bank(gf_riff* r, const gf_riff_noise_bank* bank);

/// Hands the guitar the recorded notes its classical guitar plays in HD
/// mode (a nylon soundfont read by gf_riff_noise_bank_load), or NULL. The
/// folk guitar's come from the noise bank. Same lifetime rule and cost.
void gf_riff_set_classical_bank(gf_riff* r, const gf_riff_noise_bank* bank);

/// Renders [n] mono samples into [out], replacing its content.
void gf_riff_process(gf_riff* r, float* out, int n);

// ── Inspection (smoke test and future panel graphics) ───────────────────────

/// MIDI note string [s] (0 = low E) was last given, or -1 when it is silent.
int gf_riff_string_note(const gf_riff* r, int s);

/// Fret of that note on string [s], or -1 when it is silent.
int gf_riff_string_fret(const gf_riff* r, int s);

/// Effective loop length of string [s]'s main vibration plane, in samples,
/// as the loop actually runs it: the delay read plus the filters' delay.
/// The note's frequency is sample_rate / this.
double gf_riff_string_period(const gf_riff* r, int s);

/// Recorded noises playing now (the slide control's included).
int gf_riff_debug_sample_voices(const gf_riff* r);

/// Test hook: how many strings are sounding a recorded note (HD mode).
int gf_riff_debug_hd_voices(const gf_riff* r);

/// Test only: 0 tunes every string exactly, without the small offsets, the
/// slow drift and the beating between the two planes of vibration that
/// make the guitar sound played. On by default.
void gf_riff_debug_set_humanize(gf_riff* r, int enabled);

/// The ridge rate the slide control's squeak has now, Hz: how fast the
/// fingertip knocks on the winding. 0 while the control is too slow to
/// squeak.
float gf_riff_debug_slide_hz(const gf_riff* r);

#ifdef __cplusplus
}
#endif

#endif // GF_RIFF_H
