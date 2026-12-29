# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [X.x.x]

### Added
- MIDI Looper: every project now has one, under the transport bar instead of in the rack, and its bar is always there. A Rack | Looper switch at the end of the bar shows the looper full screen, with a keyboard at the bottom to play and record an instrument of the rack (its number of keys, key height and swipe gestures set as on a GF Keyboard). Older projects open with their loops and pedal bindings in place.
- MIDI Looper grid: one row per instrument, one column per part of the song form plus Free. Tap an empty cell to record that instrument in that part; long-press it to write the notes instead. Its clip settings set speed, reverse, mute and volume, move it to another instrument, or mute and erase its layers one by one.
- MIDI Looper piano roll: tap a clip to draw, move, stretch and erase its notes and set their velocity, with every layer in its own colour, the song's chords above and the other instruments' notes in grey. The header says which blocks of the song the edit changes.
- MIDI Looper song view: every instrument's clips along the song form. Picking a block shows which other blocks play the same clip; "Detach this block" gives it a copy of its own, and "Back to the clip" ties it to its part again.
- Song form: a block can join a part of its own ("Verse B"), with its own looper clips and chords; the drums and bass still play it as a verse. Renaming a part renames every block of it, and its clips and chords follow.
- MIDI Looper: import a MIDI file (formats 0 and 1). Its 4- or 8-bar blocks become the song form, blocks playing the same notes sharing a part (A, B…); each track goes to a new soundfont keyboard, an instrument of the rack, or into the Free column. As a chiptune, the song goes into one of seven vintage machines, each with its own voices (the drums on the noise, keeping the kick and snare over the hats struck with them, the bass on the triangle, chords as an arpeggio or on several FM voices, what has no room left out or merged into a placed track of its kind as one fast arpeggio (one per voice, the busiest first), and never more tracks than the Chips the rack has left), or into a Free mix of chips.
- MIDI Looper: freeze a Drum or Bass Generator into notes. Its line becomes one editable clip per part (a block with another fill becomes a detached block); "Back to the generator" lets it play again and keeps the clips aside. A four-card help explains it.
- Piano roll: a drum grid view, one row per drum with General MIDI names; tap a step for a strong, medium or soft hit and set velocities in the lane below. Drum clips open on it.
- MIDI Looper tracker: tap a part's head on the grid, or the tracker button of the piano roll, to see the part line by line, one column per instrument. Notes, volumes and effects are typed on a pad or the computer keyboard; ten ProTracker effects (arpeggio, slides, glide, vibrato, volume, retrigger, cut, delay) are picked by name and play as pitch bend and expression.
- MIDI Looper editors follow the playhead: the piano roll turns the page, the drum grid shows the bar being played, the tracker keeps the line played in the middle. A scroll by hand holds the view until the playhead comes back into it.
- MIDI Looper sound library: "New track" under the grid adds a track that plays a library sound (a factory preset, or a copy of a rack Chip) instead of a rack module; tap its head to edit, change or remove its sound. Rack Chips can load a library sound or save theirs. Sound tracks and Chip modules share the eight Chips.

### Changed
- Bass Generator: the walking bass is rewritten from real bassists' lines (FiloBass corpus); a new Colour setting picks Simple (scale notes, the default) or Jazz (chromatic approaches).
- Desktop: the window opens maximized.
- The cables view is chosen from the switch at the end of the looper's bar (rack, cables, looper) rather than from the app bar; the app bar's title names the view shown (Cables, Looper / Seq.) instead of a back arrow.

### Fixed
- MIDI Looper: pitch bends and controllers recorded in a loop (mod wheel, sustain pedal) are now played back with its notes.
- Bass Generator: the walking bass walks the right scale over half-diminished chords and bare minor triads. Arpeggios no longer climb into a tenor's range or slide in from the wrong octave.

### Removed
- Compact display: the transport's fold button. It hid the song form, which the whole band follows; the looper's bar and the song form now always stay on screen.

### Architecture
- Project format 2.8.0: the `looper` rack slot is gone; its session is saved under the project id `looper`, and CC bindings to the old slot follow it.
- Project format 2.9.0: the looper's loops are saved under `sequencer` as tracks (one per instrument), clips (one per song part) and layers (one per recording pass) of notes; older loops are converted on opening and replay the same events.
- Song form blocks keep an id of their own through edits; a detached block's clip is saved with it (`block`).
- A song part is a block kind plus an optional name (`SongPart`), saved as `part` on blocks, `partName` on clips and `verse/Name` keys for chords.
- A Standard MIDI File reader of our own (`midi_file_reader.dart`, no new dependency) and a pure import plan (`midi_import_plan.dart`) that the import screen shows before `applyMidiImport` builds the project.
- Frozen generator lines are saved as `frozenGenerators` in the looper session; their clips replay on the generator's MIDI OUT targets. The drum engine plans a bar with the pure `hitsOfBar`, shared by playback and `freezeForm`.
- Tracker effects are saved per layer (`effects`: beat, length, MOD code and parameter) and rendered at playback on six ticks a line (`renderTracker`), with the instrument's bend range (a Chip's own).
- The looper session saves the library as `sounds` (name, engine, `.gfpd` parameters) and `soundTracks` (instance id, sound); the rack runs a hidden Chip per sound track outside its slots (`syncSoundVoices`), which takes its notes by id.

## [4.2.0] - 2026-12-20

### Added
- Chip: a new instrument, one channel of a vintage sound chip (2A03, LR35902, SN76489, AY-3-8910, the FM chips YM2612 and YM3812, and the 6581 with its combinable waves, sync, ring modulation, ADSR and resonant filter) like a tracker instrument, with some twenty presets per chip under headings (leads, basses, keys, brass, pads, effects, drums), a drawn wave and envelope, FM algorithms and operators (detune, fade, key tracking, the chip's LFO), the fast arpeggio and a drum kit with every General MIDI drum; on the YM2612 the kit can play 8-bit samples on the chip's DAC (three kits, four rates). The rack plays up to eight Chips; the add menu says when it is full.
- Drum Generator: a MIDI OUT; cabled into an instrument (a Chip's drum kit, say) the hits play there instead of on the soundfont. The "Plays on" menu lays that cable.

### Changed
- Bass Generator: it plays on the instruments its new MIDI OUT is cabled into, several at once if you like; the "Plays on" menu lays that cable, and saved projects keep their instrument.

### Fixed
- Xen: Riff played by cable from a keyboard on another channel now plays in that keyboard's scale, not in equal temperament.
- Google Play: devices without a rear camera or a microphone (Chromebooks, some tablets) can install the app. Only the camera Theremin and the microphone features need them.
- Android: launchers that sort apps by category file GrooveForge under music instead of media.

### Architecture
- `gf_chip.c`/`.h`: the Chip engine, the 2A03, LR35902, SN76489 and AY-3-8910 sound chips played channel by channel (band-limited stepped waves, noise registers, period registers, frame envelopes and arpeggios, General MIDI drum kit). `gf_chip_smoke_test`.
- `gfpa_chip.cpp`: a pool of eight Chips behind the GFPA handle, driven through the same note, tuning and render calls as Riff; Android bus slots 108-115. `gf_chip_pool_smoke_test`.
- `gf_chip_fm.cpp`/`.h`: the YM2612 and YM3812 through the vendored ymfm cores (BSD-3, `native_audio/third_party/ymfm`, notice on the licence page), resampled to the stream rate with a windowed-sinc filter and not clocked while silent; the YM2612's release field runs one step faster so a Release setting lasts as long on both chips.
- `gf_chip_sid.c`/`.h`: an in-house 6581 voice (reSID is GPL): band-limited combinable waves with sync and ring modulation, 23-bit noise register, the chip's ADSR rate table, and a per-note state-variable filter with the 6581's saturation or the cleaner 8580.
- Drum and Bass Generators: their route is the cable of their MIDI OUT (`generator_routing.dart`) instead of a `targetSlotId` field; project format 2.7.0 turns that field into a cable.
- `gf_chip_dac.c`/`.h`: the YM2612's sampled drums, synthesised at start-up into a static 8-bit pool (no sample files), mixed in software and fed to ymfm's DAC register at the chosen rate.

## [4.1.3] - 2026-12-16

### Added
- Preferences (Google Play version): optional tips in three amounts. They unlock nothing; everything stays free.
- Patch view: a MIDI FX's free MIDI OUT shows a dashed line back to the keyboard it returns the notes to; tap it to see what it does.
- Patch view: a MIDI FX's MIDI OUT can be cabled back into its own keyboard. With a second cable into another instrument, both play the result.

### Changed
- Compact mode is now the default on phones, foldables included even unfolded; tablets and computers keep the standard look. A choice made in Preferences is kept.
- Patch view: one stereo AUDIO IN and AUDIO OUT per module instead of L and R jacks. The right cable never carried sound; saved projects are converted.

### Fixed
- Patch view: with the cables in lanes, some patches made the whole screen flicker (#32).
- Patch view: whether an audio cable into an effect was refused no longer depends on the order the cables were plugged in (#32).
- MIDI FX (Transposer, Velocity Curve, Arpeggiator…) no longer show audio outputs: they make no sound, and a cable from them stayed silent.
- Audio Looper: while waiting for the bar to start recording, it showed IDLE, and Cancel did not stop the recording from starting.
- Help: the Jam Mode section still described the old panel (MASTER, TARGETS).

## [4.1.2] - 2026-12-15

### Added
- Preferences: a new entry at the end of the About section.

## [4.1.1] - 2026-12-15

### Changed
- The Rack and Rehearse tabs are gone, giving their height back to the rack: Rehearse opens from the Projects menu (an icon in the top bar on wider screens), and a tune left open stays open while you go back to the rack.
- MIDI Harmonizer: each voice now goes up to two octaves below the note as well as above, like the Audio Harmonizer. Saved projects keep their intervals.
- MIDI Harmonizer and Chord Expand: the Scale Lock button is gone. Their notes are played by your keyboard, which already keeps them in its scale (from Jam Mode, Xen or its own lock); the button changed nothing, except that with nothing patched it locked to keyboard 1's scale (a MIDI Harmonizer voice an octave below C#4 came out as C3).

### Fixed
- Rehearsal: "Remove the speaker bleed" now removes the cymbals and hi-hats too; it left most of the treble before.

## [4.1.0] - 2026-12-12

### Added
- Compact display mode (Preferences > Display): smaller knobs that show their enlarged bubble while turned, smaller selectors with their label on the same line, smaller tabs and headers, controls sharing their lines instead of stretching across the card, the explanations gathered behind one "?" (headed by card and block) and the MIDI controller settings (MIDI pedal included) behind a CC button in each module's header, and MIDI Looper tracks on one thin line with Mute and Reverse as icons. The top bars fold down to the transport line.
- Project history: Undo in the top bar (Ctrl+Z, Ctrl+Shift+Z to redo), and a History list in the project menu showing each change with its time ("MIDI Looper: 2 tracks erased", "Added Reverb"). Tapping an entry brings the project back to that state, and going back is itself undoable. The last 100 states are kept across restarts.

### Changed
- Jam Mode names the modules it follows as the rack does (their module name, or the one you gave them) instead of a soundfont file name cut to 12 characters, and shows a keyboard's patch beside it in the Modules list.
- The MIDI Harmonizer is back in Built-in MIDI FX: it adds harmony notes that the instrument plays in its own sound, and takes its intervals from a keyboard's chords. The audio effect is now called Audio Harmonizer, and each one's description and the guide say which to pick.

### Fixed
- The bin of the MIDI Looper bar pinned under the transport erased every loop in a single tap, right under the transport's Play button. It now asks first, as the looper's panel does: a second tap within 3 seconds erases.
- Knobs, faders and vertical sliders can be turned again in a scrolling rack: the slightest vertical movement used to scroll the rack instead. A drag that starts on one of them now stays on it; horizontal sliders still let the rack scroll.

## [4.0.2] - 2026-12-11

### Added
- Rack: Duplicate, in a module's header (the ⋮ menu on a phone), adds a copy with all its settings right under it, on a free MIDI channel; cables and CC mappings stay with the original. Not offered for the MIDI Looper, Jam Mode, Stiletto, Theremin, Live Input and VST3 plugins.

### Changed
- Song form: a strip under the transport bar shows the blocks and where the song is. Tap a block to go there: stopped, Play counts in and starts at it; playing, the song moves there at the next bar. The drums, bass, chords and loopers follow.
- MIDI Looper: its display no longer shows the song form, which moved under the transport bar; the link in Recording stays only while the song form is off. Stop silences the loops, and a second press stops the transport, which the drums and bass follow; a line under the buttons says so. Play and Clear all show their icon only. When the transport stops, the song form cursor and Next block go back to the start of the song. A section's Rec button shows its colour and, with Next block, the block it will really record; a line under it says how long it waits (bars and seconds), and the song form strip highlights every block of that section. A jump while a section waits finds it again from the new place; one that is recording is dropped.
- Stiletto and Theremin: one of each per rack, and the add menu says so for a second one. The Theremin stays single, as it can play from the camera; the Stiletto has one synth for now.
- Rack back (cables): each module has the same header as its front, with its family colour, and a button in every front header turns the rack around, with the same icon as the app bar toggle; the [FRONT] text becomes an icon button, next to a × that removes the module, as on the front.
- Jam Mode: the card holding what the scale follows is now called Source (it was Scale), so the "No source" display points to it.
- Module panels: on a short screen under 900 px wide (an unfolded Fold 6, portrait or landscape) they use tabs, as on a phone, instead of stacking every card; there, a tab's blocks sit side by side when they fit (Riff's Ringing and Howl). On a phone, a knob alone in its block sits left of the selector or sentence after it (Riff's Feedback and Sliding hand).
- Harmonizer: two cards, Voices (Number of voices with the dry/wet beside it, then the voices, every knob in one column) and Following (scale lock, One Key Mutes, chord and scale sources), side by side on a desktop.
- Theremin: new panel. The pad is up front, its octaves drawn and named, the note and pitch shown while it sounds; Sound sets the starting octave, the range and the vibrato; touch or camera, mute and pad height under Fine tuning, with a MIDI controller card.
- Stylophone renamed Stiletto, with a new panel: a metal keyboard in a chrome-grilled case whose reflections follow the phone's tilt, the stylus under the finger, one to three octaves; Sound holds a new volume (an eighth of the old level by default, half at most), the waveform, duty cycle, vibrato and mute; noise, sub-oscillator, resolution and the arpeggio under 8-bit effects, with a MIDI controller card.
- Rack: each module's header is a band in the colour of its family (instruments, audio effects, MIDI FX, rhythm and loops, scale tools), with a stripe down its left edge and a gap before the next module.
- Riff: new panel. What you play up front, the rest under Fine tuning; one tab per section on a phone. Switches are pads, every knob shows its value, each section says what it does. HD is now Strings: Simulated | Recorded.
- Amp and Wah: the same new panel. Amp: Drive and Amp up front, the cabinet and its IR file under Fine tuning. Wah: only what the mode uses shows (pedal in Manual, LFO in Auto, Division when synced to the BPM).
- Delay, Chorus, Reverb and Compressor: the same new panel, one card each. Synced to the BPM, the Delay and Chorus swap Time or Rate for Division.
- EQ: the same new panel. The four gains up front as vertical faders drawn from 0 dB (a double tap brings one back to 0 dB), with Flat under them; the frequencies and the mid bands' width (Q) under Fine tuning.
- Autotune: the same new panel. Notes and the correction up front, with a sentence on Retune, Humanize and Flex; under Fine tuning, Transpose keeps its semitone ruler naming the interval, with Mix on its right. The Notes card picks the Xen or Jam module that sets Key and Scale, which then grey out instead of the whole row; Xen's and Jam's target lists now offer the Autotune and the Harmonizer.
- MIDI FX (Arpeggiator, Chord Expand, Gate, Transposer, Velocity Curve, Microtone): the same new panel, one card each, with a sentence on what the settings do. The Gate names its notes (C4), the Transposer uses the interval ruler, and the Arpeggiator's Gate shows the real note length (10 to 100 %).
- Harmonizer and MIDI Harmonizer: the same new panel. The voice count and Scale Lock, then one ruler per voice in play (the others are hidden), all on one scale so the handles show the chord; each voice's Level on its row. The card ends with the keyboard to take chords from and, for the Harmonizer, the Xen or Jam module to take the scale from.
- Drum Generator: the same cards as the other modules. Drums up front (a Play pad, the style, Swing and Human feel as knobs, the song form), Structure and Sound under Fine tuning, beside it on a wide screen, one tab each on a phone. Count-in and breaks are segments; with a song form, breaks lock and say why.
- Xen: the same cards. Scale up front (the amber display, the family menu with its scale count, the scales as pads), Tonic beside it (one octave of keys, the held note lit, a pad to latch it), Modules under Fine tuning (Lock to the scale and Retune as pads that say what they do, then the driven modules by name). On a phone the display stays above the tabs. The ON button moves to the slot header, as on every module.
- Xen: a cable from Xen always both locks and retunes the module it goes into, Riff included; its panel shows one list of targets. Older projects join their two lists.
- MIDI Looper and Audio Looper: the same cards. Up front, a display saying what the looper does and a big button naming its next action (Record, Play the loop, Add a layer…), with Stop and Clear all, which now asks twice. MIDI Looper: tracks grouped by section, each with its instrument, Mute, Reverse, speed and volume, folded to one line on a phone; quantize as a choice of grids; the MIDI pedal's CCs learnt from their own card. Audio Looper: source menu, Lock to the bar and Reverse as pads, Volume as a knob, and the same MIDI pedal card. Each looper's pedal now drives that looper; older pedal bindings still show and work.
- MIDI Looper: with a section chosen, a Rec button ("Rec Chorus") records it straight away, no need to press Play first; the display shows the song form with a cursor and the block being recorded.
- Jam: the same cards. Scale up front (an amber display naming the scale in full and what it follows, then Follow and Scale menus, the song form when the song's chord grid is followed) and Modules beside it (the modules that play in the scale, by channel and name, and Add a module). Under Fine tuning: Listening (chord or bass note, and when the scale changes, each with a sentence), Display (Frame the scale, Dim wrong notes and Pin below transport as pads), and a MIDI controller card binding a CC to switching it, its scale type or its detection. The ON button moves to the slot header, as on every module.
- Vocoder: the same cards. Sound up front (the mode as a choice with a sentence on each, then Sharpness, Response and Breath as knobs showing their value, hidden in Harmony, which does not use them) and Input beside it (the input and output levels with a sentence on what is happening, Sensitivity and Gate in dB); a MIDI controller card under Fine tuning. On a phone the levels stay above the tabs.
- Vocoder: now an effect played by cables, with no MIDI channel of its own: the voice comes in on its AUDIO IN (a Live Input, or any sound), the notes from a keyboard on its MIDI IN, microtones from Xen included. Added from the menu, it comes cabled to the Live Input and the first keyboard; its panel says which cable is missing. Each Vocoder has its own settings. Older projects get a keyboard on the Vocoder's old channel and the Live Input cabled in.
- Audio bar and Preferences: the mic Sensitivity knob is gone (it only ever drove the Vocoder, which has its own); Preferences keep the input level meter.
- Harmonizer: the Audio Harmonizer is now called Harmonizer. New One Key Mutes (off by default): with a keyboard on its MIDI IN, a single key leaves only the input, and the next chord brings the voices back. The user guide explains it.
- User guide: the Playing tips tab is gone; its tips on improvising now follow Jam Mode in the Modules tab.
- Riff: Jam Mode can lock it to its scale too, by a cable into its MIDI IN.
- Every redesigned module (Riff, effects, MIDI FX, Drum Generator, Xen, Vocoder) gets a MIDI controller card under Fine tuning, listing what a CC can drive, learnt in place; it replaces the slot header's CC button.
- Cable view: while a cable is in hand, every socket it cannot go into is dimmed, inputs of the same side included.

### Removed
- MIDI Harmonizer: no longer offered; the Harmonizer does the same on any sound. Projects that use it still open and sound the same.

### Fixed
- MIDI Looper: on an unfolded foldable (or a short window around 700 px wide), the Tracks tab showed a red error instead of the tracks.
- Stiletto: a project saved with the arpeggio on "Held notes" played an arpeggio (a fifth) on a single key once reopened; a lone key now plays alone until more keys are held.
- Stiletto (was Stylophone): with the arpeggio on "Held notes", a chord held with several fingers on the touch keyboard now plays, as from a MIDI keyboard; otherwise it stays one note at a time, and lifting the last key pressed brings back the one still held, as in Riff's legato.
- Patch view: cables whose jack had scrolled out of view were drawn over the transport and pinned bars; they now stop at the rack's edge.
- Stylophone (now Stiletto): with the arpeggio on, the last step no longer rings on alone after the key lifts; the arpeggio now stops short, as on a console.
- Bluetooth MIDI: a controller switched on after the app now reconnects by itself, without a new scan.
- Metronome: without a Drum Generator in the rack, the click played piano notes instead of percussion.
- Vocoder: its settings were no longer saved with the project, and reopening it put back the ones it was created with.
- Xen: in French, twelve scale names stayed in English (the Turkish makams, Highland Pipe, the Byzantine and equal-step scales, the harmonic series, among others).

### Architecture
- Vocoder: one native engine per slot (`gf_vocoder.c`), run as a GFPA insert effect (`gfpa_vocoder_*`), with notes, bend and CCs queued lock-free to the audio thread and a 128-entry cents table for the tuning of the keyboard that plays it. Cabled from a Live Input, it reads the mic ring directly (`gf_mic_read`) instead of the Live Input's ~64 ms buffer. The old global vocoder, its Oboe bus slot and its source kind are removed. Project format 2.4.0.
- `.gfpd`: the descriptor and its loader read the `panel` layout (`zone`, `blocks`, `visibleWhen`, `lockedWhen`, `caption`/`captions`, a control's own `options`, `center`, `zeroLabel`, `below`, `knobsPerRow`), and a control without `type:` takes the widget its parameter calls for. The panel generator draws it: a front panel and a collapsible Fine tuning panel of cards on a wide screen, one tab per card on a phone, LED pads for switches, balanced rows, hidden and locked controls, captions, a value under every knob, notes by name (`display: note`), sliders drawn as vertical faders and an interval bar across its row with its knobs on the right (stacked bars put their label beside them, on one shared ruler), dropdowns with their label on the left (`GFDropdownSelector.labelBeside`, now the default), several in a row lined up as a table (new `GFPadToggle`, `GFSegmentedChoice`, `GFFader`; `RotaryKnob` gains `arcOrigin` and `enabled`). Every knob is the same size, a card is barely wider than its content, fine-tuning cards that fit beside the front ones show there with no bar, a phone puts an output block on the row of knobs before it, a single-card module shows no card title, VU meters sit in a row of knobs and take only their own width in it, 0–1 amounts read as percentages, and the host can end a card with its own widget (`groupFooters`). The layout itself is a public `GFModulePanel` (cards of `GFPanelBlock`s, shared `GFPanelMetrics`), which the Drum Generator, Xen, both loopers, Jam and the Vocoder use too (`narrowHeader` keeps a widget above a phone's tabs; `GFPadToggle` takes an `accent`; a card with `givesWay` alone folds under Fine tuning when it keeps the others from fitting beside the front ones; the host adds cards to a `.gfpd` panel through `extraCards`). Riff, the Amp, the Wah, the Delay, the Chorus, the Reverb, the Compressor, the EQ, the Autotune, the Harmonizer and every MIDI FX use it; the host's `laneEnabled` veto locks a card's controls there, and a locked dropdown is greyed.

## [3.9.3] - 2026-12-06

### Added
- Stylophone: swipe up or down on the strip for vibrato, like on the keyboard.
- Keyboard settings: a gap between the keys and the scroll bar (none, small, normal, large).
- MIDI FX: a MIDI OUT jack, to chain FX by cable or send their output to another instrument; left free, the notes go back to the keyboard. Older projects are rewired as chains, same sound.
- Cable view: a cabled socket shows a + under its name; hold it to draw one more cable from that socket. Quicker, folded modules included: double tap the socket and hold the second tap, or Shift + click on a computer.
- Riff: the Xen module can retune it (a cable from Xen into its MIDI IN, or pick it in the Xen panel), to play maqam Rast and other microtonal scales.

### Changed
- Cable view: CHORD, SCALE and TUNE jacks merged into MIDI. A keyboard's MIDI OUT into Jam Mode or Xen gives its chords; their MIDI OUT into a keyboard locks and retunes it. Sockets a cable cannot use stay dim.
- MIDI Harmonizer: its chord keyboard is picked in its panel (Chords from).
- Cable view: SEND and RETURN jacks removed; they did nothing.
- Android: a soundfont only takes memory once an instrument plays it, not just for being in the library.

### Fixed
- Stylophone: swiping vertically on the strip scrolled the rack.
- Keyboard: the scroll bar jumped when touched by accident and kept sliding after release; only its thumb moves it now.
- Keyboard: it went back to middle C after being scrolled out of view.
- Android: a second source cabled into an effect played dry while looking connected; the patch view now refuses it and says to add another effect.
- Android: with several keyboards and soundfonts, one keyboard could stay silent while still lighting up.
- CC mappings to a module, the transport or a global action stopped responding after rotating the phone or folding/unfolding it, while MIDI learn still worked.
- Android: with the 3-button navigation bar, the bottom of the Song form and Direct USB help panels was hidden under it.

## [3.9.2] - 2026-12-02

### Added
- MIDI Looper: loops per song section. Pick a section next to Rec: the looper waits for its next block, records it whole, and replays it in every block of that section. Free loops are still there.
- Song form: a chord grid per section (every chorus shares the chorus chords), written by hand or read from the section's looper loop with **Detect from the loop**.
- Jam Mode: **Song chord grid** as master, so the scale follows the written chords without anyone playing them.
- Bass Generator: a new module that plays a bass line on the song's chords, on an instrument of your choice (a Riff, say), in five styles (including a walking bass that leads into each chord and arpeggios in four patterns), optionally locked to the drums' kick.

### Changed
- MIDI Looper: no more cables. It hears every instrument, after its MIDI FX, and gives each instrument you play its own track, replayed on that instrument. A **Rec** menu records one instrument only.
- MIDI Looper: tap a track's instrument name to replay it on another instrument.
- MIDI Looper: it always sits at the top of the rack. Its back panel shows what it listens to, each track's instrument and MIDI FX, and why nothing records.
- MIDI Looper: its compact controls show up below the transport on their own once you scroll past it; the "Pin below transport" switch is gone.
- Old projects open with their looper tracks on the instrument they played on, and the looper cables removed.
- Song form: one per project, shared by every drum generator and the looper, and edited from a new button in the transport bar (no drum generator needed); old projects keep their first drum generator's form.

### Fixed
- MIDI Looper: loops played through the Harmonizer or Arpeggiator now replay with them.
- MIDI Looper: VST3, Riff, vocoder, stylophone, theremin and arpeggiator notes are now recorded.
- MIDI Looper: the looper CC button could act on a deleted looper.
- Drum Generator: hits just after each downbeat could drag behind, which made the groove sound uneven, almost swung.
- Jam Mode: with the Standard scale, a chord whose root is not C locked to the wrong mode (F gave F Mixolydian, with an Eb, instead of F major).
- Linux: switching on or plugging in a USB MIDI keyboard while the app runs could freeze it, and a keyboard switched off and on again did not reconnect; it now connects on its own once ready.

## [3.9.1] - 2026-11-30

### Added
- Patch view: in a selected cable's bar, tap either end's name to plug that end into another module, picked from a list.

### Changed
- Patch view: holding an output pulls its last cable out, as an input does. Holding a free socket, input or output, pulls a new cable from it.

## [3.9.0] - 2026-11-29

### Added
- Riff: **Pick noise**, the pick's click and scrape on every picked note, and its rattle on a string still ringing. Hammer-ons and pull-offs have none, so Legato and Overlap now stand out, even through a distorted Amp.
- Riff: **Fret mute**, the fretting hand muting the strings: every note becomes the short "chk" of funk rhythm guitar. Put it on a pad, or set **Ghosts** to a velocity and play the soft keys as dead notes.
- CC mappings: a **hold** mode, on only while the pad is held. Riff gets Palm mute, Fret mute and Legato (hold), which work with pads that send 0 on press and release alike (Alesis Vortex).
- Riff: **Fret buzz**, the strings slapping the frets like on a guitar set up too low. A little buzzes only hard notes at their attack; more reaches every note. Each note's buzz fades as it dies away.
- Riff: **Finger noise**, the squeak of fingers sliding along the wound strings and the tick of a finger lifting off a fretted note. **Slide auto** squeaks now and then once every key is let go; **Slide** makes it follow a ribbon or a slider.
- Riff: **Fret mute (slider)**, a CC target that mutes as soon as a slider or wheel leaves 0.
- Patch view: tap a module's name to highlight its cables, and hold an input socket to pull its cable out and replug it elsewhere.
- Patch view: back panels show the module's icon and a handle; hold it to move the module, its cables following.
- Rename a module by tapping its name; the new name shows in the patch view, CC mappings and module pickers, and is saved with the project.
- Tap a module's handle to fold it down to its header (the handle turns to show it); it keeps playing, and the fold is saved with the project. In the patch view a folded module keeps all its sockets, smaller, on one or two lines.
- Project menu: Save writes the open project back to its file, after a warning.
- Bluetooth MIDI: the MIDI device picker finds BLE MIDI controllers and dongles (Android, iOS, macOS), and the last one reconnects by itself.
- Riff: **HD** on the folk guitar plays the Yamaha FG460s pack's recorded notes (four velocity layers) with Riff's playing: bends, slides, hammer-ons, palm mute and damping follow. Switched on without the pack, it offers the download. On the classical guitar, HD plays the FreePats Spanish classical guitar (CC0), now in the sound library.
- Riff: a **Guitar** selector, Electric, Folk or Classical. The acoustic guitars sound right without an Amp: no pickups, a wooden body, steel or nylon strings. **Body** sets how much of the body you hear.
- Riff: **Noises only** keeps the pick, the fret buzz and the fingers and silences the strings: cable a keyboard playing a guitar soundfont into Riff to give the samples those noises.
- A keyboard playing a soundfont also plays the instruments cabled to its MIDI OUT on other channels, from its keys and from a controller: a guitar soundfont can drive Riff in Noises only.
- Preferences: a **sound library** downloads sound packs too large to ship with the app, starting with a Yamaha FG460s folk guitar (30 MB, CC BY 4.0, by Mitrofanis George Gemitros).
- About: a **Credits** page lists the sounds and libraries GrooveForge uses, their authors and licences.
- Riff: **Recorded** plays the slides, finger noises and pick attacks recorded in the FG460s pack instead of synthesizing them; on a ribbon, the recorded slide follows the finger's speed.

### Changed
- Patch view: a tap anywhere on a cable selects it to unplug it. A preference routes the cables in lanes beside the modules instead of letting them hang.
- Patch view: inputs sit on the left of each module and outputs on the right, so cables hang as diagonals that no longer drop onto the sockets below.
- Every module that can be switched off has its power button in its header; effects and MIDI FX no longer spend a row on it.
- On phones a module's header shows its whole name: the channel badge shows just the number, and keyboard settings, CC and delete move into a ⋮ menu.
- A module's icon lights up while notes play, in place of the green dot beside it.
- Moving a module: hold its handle; it follows your finger see-through and outlined in purple, and a purple zone shows where it will land. A preference folds the whole rack while you drag, in the patch view too, where folded modules keep their sockets.

### Fixed
- Riff, Legato: a note played after letting go of the previous key was still slurred, without the pick's attack. It is now picked; letting go just before the next key (under 40 ms) still slurs.
- Dragging a module scrolled the rack at once and dropped it away from your finger; the list now scrolls only near the edges, faster the closer you get.
- A CC mapped to bypass on Jam Mode showed the toast but left Jam running.
- A CC mapped to bypass on Xen left the keyboard snapping to the scale.
- Android: saving a project under an existing name made "project.gf (1)", which Open did not offer. Now "project (1).gf", and Open accepts the old ones.

### Architecture
- `gf_riff.c`: the pick's noises (the scrape's level set against a recorded folk guitar: the energy above 3 kHz just after each note matches it at the default Pick noise). The burst gains a slip (the string dragged, then released at once) filtered higher than the push; the scrape is band-passed noise in the band the pickups pass, pitched by the winding on wound strings; the rattle is noise following the ringing string's swing while a re-pick damps it. New section 4d of `gf_riff_smoke_test`.
- `gf_riff.c`: dead notes ring 30 ms (12 ms for the highs) through the same loss filters as the palm mute; ghost notes are rescaled to velocity 64-110. Section 4e of `gf_riff_smoke_test`.
- `gf_riff.c`: fret buzz is a one-sided barrier on the plane of vibration facing the fretboard, the string bouncing off it with 85% of its swing past the fret, and each slap striking a short metallic ping (a band-pass around 3 kHz) as hard as the string arrived, so the buzz is pitched on the note. The gap narrows with the control and opens by 1/12 per fret. Section 4f of `gf_riff_smoke_test`.
- `gf_riff.c`: a squeak is a train of clicks, one per winding ridge, at a rate set by the hand's speed, with skin hiss, rung through a band-pass around 2.5 kHz and mixed before the pickup resonance. Slide auto draws one at random when every key is up after a fretted wound-string note (more likely after a longer note, at most one per 0.5 s); the Slide control's speed is measured over 64 ms, since a wireless ribbon sends its moves in bursts every ~32 ms; a move after stillness, a jump, or a drop to 0 (the ribbon released) is silent. Calibrated and tested on a gesture captured from an Alesis Vortex ribbon. The lift tick is band-passed noise around 900 Hz. Finger noises and squeaks have their own random generators, so they never change the pick's sound. Section 4g of `gf_riff_smoke_test`.
- `gf_riff.c`: acoustic guitars hear the strings' slope at the bridge instead of the pickups, through the top's radiation (a two-pole low-pass set by Tone) and a bank of 12-15 body-mode resonators (air mode near 100 Hz, top near 200 Hz, plate modes up to 4.6 kHz), after Karjalainen and Smith's modal body models; Body keeps the level constant. Each guitar has its own strings (stiffness, decay, brightness, pitch glide, wound strings) and half the feedback level; a soft ceiling at -3 dBFS catches the spike of a hard pick at the bridge. Spectra matched against the Studio FG460s and a GM nylon guitar. On the folk guitar each string's loop uses a pole-zero loss filter fitted to the FG460s's per-harmonic decay rates, measured note by note and pooled per string; its two vibration planes beat and fade as measured there (slower beats, a lighter second plane, struck at a per-pick tilt so each harmonic beats to its own depth). Its tone too: the top cuts off at 16 kHz instead of 6.5 kHz, a voicing EQ (nine biquads) fitted on the long-term spectrum of a playing corpus against the FG460s, a shorter pick push and a pick position closer to the bridge, noises recalibrated. Per-string stiffness and the pick's brightness against velocity are measured there too. The classical guitar gets the same calibration against the FreePats nylon guitar: per-string decay and stiffness, a top opened from 1.3 to 8 kHz and its own voicing EQ; played with the fingers, it keeps a tenth of the pick's slip click and a scrape pitched lower, its attack now just under the FreePats's. Group `activeWhen` takes an `atMost` bound, so the Pickups lane dims on acoustic guitars and the Body lane on the electric. Section 6b of `gf_riff_smoke_test`.
- `gf_riff.c`: Noises only keeps the strings running for the noises that follow them (the buzz's pings are timed by the string's swing) and feeds the pickups or the bridge only the noises, fading the strings over 20 ms. Each guitar scales its strings' noises; the folk guitar's are at 0.47, since its bare bridge passed the pick's scrape 6.6 dB louder than the electric's pickups. Section 6c of `gf_riff_smoke_test`.
- `gf_riff_samples.c`: reads a SoundFont's noise samples (chord slides, finger noises, the per-key pick attacks of its `Kof_Ws` instrument) off the audio thread, trimming and levelling the slides; Riff plays them through 12 voices, the slide control scrubbing a slide at the finger's speed, each set to the RMS of the synthesized noise it replaces. The rack loads the bank whenever the FG460s pack is among the loaded soundfonts. The sound library downloads by streaming over HTTPS, checking size and SHA-256 before the file replaces anything. Section 4h of `gf_riff_smoke_test` writes its own SoundFont. HD mode: the bank also reads the looped single-key zones of the four note instruments as 16-bit samples (about 27 MB for the FG460s); each string plays one through a Hermite reader that follows the string's pitch, with FluidSynth's velocity curve and the soundfont's 4 dB/s decay stretched by Sustain, damped like the modelled string, and faded out in 5 ms when re-picked. A soundfont without the FG460s's layers gives its first instrument as one layer, zones spanning several keys and unlooped notes included; the pool keeps a second bank for the classical guitar (`gfpa_riff_load_classical_bank`).

## [3.6.1] - 2026-11-26

### Fixed
- F-Droid: the build had failed since 3.5.0, so the app stayed on 3.3.0 there.

## [3.6.0] - 2026-11-26

### Added
- Your own .gfpd audio effects now process the sound: their graph runs natively, and the panel says when it cannot be built.
- VST3 instruments now receive pitch bend, the mod wheel, aftertouch and other CCs, from a controller or the on-screen keys.
- A .gfpd file can give its labels in several languages (label: {en: …, fr: …}).
- Your own .gfpd plugins stay in the + menu after a restart, and a project saves a copy of the ones it uses.
- Drum Generator: a Breaks setting, and switches for the crash after a fill and the dynamic build (which now does something).
- On-screen keys now play louder near the front edge of the key. Preferences > Key velocity can fix one strength instead.
- Drum Generator: a song form lays out intro, verses, choruses, breaks and an ending as blocks; every bundled style has its own ending.
- .gfdrum format: swing on eighth notes (`swing_unit: 8`), grids spanning two bars, triplet grids, and a `kit` per style (brushes, TR-808, orchestra...).

### Changed
- New projects start with the Xen module switched off, so the keyboard plays every note until you pick a scale, which switches it on. Projects you saved keep Xen exactly as they were.
- Help rewritten: it now starts with how to connect modules and short recipes, each linking to a video of the gesture on the website.
- Overdub latency moved from About to the Audio Output section of Preferences.
- Drum Generator: the 35 bundled styles reworked after real transcriptions and their reference drummers; Celtic Plinn moves to 4/4.

### Fixed
- Linux: VST3 plugins played out of tune when JACK or PipeWire ran at 44.1 kHz; they now follow the server's sample rate.
- Windows: the VST3 "Show Plugin UI" button always failed with a Linux-only message; it is hidden until the window is supported.
- Linux: loading a VST3 plugin with several outputs, such as Surge XT, crashed the app as soon as audio started.
- Many panels, menus and messages showed English text in French: Jam Mode, the module panels, Vocoder, Theremin, Stylophone, VST3, CC mappings, scale names and sources, and the app's notifications.
- CC mapping lists showed internal ids (palm_mute, slot-3) instead of the module and parameter names.
- Loading an edited .gfpd file kept the old version until restart; the modules in the rack now switch to the new one.
- A project using your own .gfpd plugin opened with "Plugin not installed" after a restart.
- Drum Generator played like it changed its mind every bar: it now keeps one groove per phrase, ends it with a fill and lands the next with a crash.
- Drum Generator: two-bar patterns (bossa nova, an dro) started on their second bar after a count-in.
- Drum Generator: a loaded .gfdrum was lost on restart, and one named like a bundled pattern replaced it everywhere.
- Drum Generator: moving a knob during playback fired a burst of hits.
- Drum Generator: the Chopsticks count-in always said 4 hits, whatever the pattern plays.
- Drum Generator: the bar after a fill played the groove twice over, doubling its kick and hi-hat.
- Drum Generator: the Swing slider did nothing on most styles, and Human feel was too subtle to hear (it now doubles the spread at the right and lets the energy drift).
- Drum Generator: after opening a project, its controls changed nothing until the slot was re-added.
- MIDI FX applied in a different order on the screen and on a controller; both now follow the rack, top to bottom.
- A keyboard set to None (MIDI only) skipped MIDI FX on its on-screen keys.
- Notes sent to a MIDI FX also played a second time on MIDI channel 1.
- The harmonizer's Scale Lock ignored a CHORD IN cable, and read channel 1 whatever keyboard was patched in.
- Compressor: the Threshold and Ratio knobs sat under a group named "Gate"; it is now "Compression".
- Latency measurement with wired headphones told you to use the speaker; it now explains how to measure the headphones.
- A wired headset showed as "Wired" in English in the rehearsal banner.
- Importing an unreadable file now lists the formats your device accepts.
- The rehearsal alignment screen said the tempo locks once a part is recorded; it now says what is actually locked.
- Linux packages: homepage pointed to a dead address, and mpv was listed as a dependency without being used.
- Opening a project from the menu left Riff, Amp and every other audio module stuck loading and silent. They now load as they do at startup.
- Drum Generator: Celtic Plinn and Celtic Reel were listed under Folk instead of Celtic.

## [3.5.0] - 2026-11-23

### Added
- **Amp**: a guitar amp module with a drive pedal (overdrive or distortion), three amp tone stacks and three speaker cabinets. Each section switches on and off from the panel or a CC footswitch.
- Amp: load a cabinet **impulse response** (IR) from a `.wav` file, or remove it. It is saved in the project. The help screen lists where to find free ones.
- **Riff**: an electric guitar modelled string by string. Palm mute, pick position, pickups, tone and sustain act on ringing strings and can all be mapped to CC; a Legato switch (on a pad, or CC 68 held) or Overlap legato (keys played overlapping) plays hammer-ons and pull-offs, and palm mute has an on/off pad mapping too. The sustain pedal makes strings ring longer than held notes, and Feedback (larsen) makes held strings bloom into a chosen harmonic.
- CC mappings: **Neutral value on release**, for ribbons and touch strips that drop to 0 when you lift your finger (e.g. 64 to bring pitch bend back to centre). Tap a mapping in the CC preferences to set it.
- Help, Rack & Cables tab: the slot types list now covers every module, grouped as in the Add Plugin sheet.

### Fixed
- Loud playing no longer saturates. Soundfonts are recalibrated to sit level with the other instruments (the **Gain** knob now runs 0 to 2, default 1; your setting is converted), and every platform gets a clean output limiter: Android had none, and the Linux and macOS one distorted low notes.
- A bypassed effect (Wah, Reverb, Amp...) played again after restarting the app, while its slot still showed it bypassed.
- A module parameter moved by a CC mapping now moves its knob on the panel too; turning another knob afterwards no longer reverts it.

### Architecture
- `gf_amp.c`/`.h`: the Amp's DSP. Drive and preamp clippers run at 2x through a polyphase half-band IIR resampler, with first-order antiderivative antialiasing; the tone stack is the Yeh & Smith closed form of the circuit, discretised by the bilinear transform. `gf_amp_smoke_test` checks the tone stack formula against a nodal solve of the circuit, image rejection (over 130 dB), folded energy under full distortion (26 dB less than without antialiasing), click-free switching and cost.
- `gf_convolver.c`/`.h`: zero-latency convolution for cabinet IRs (direct sum for the first 128 taps, uniformly partitioned FFT for the rest, on the shared `gf_fft`). The Amp prepares each IR off the audio thread for 44.1/48/88.2/96 kHz, trimmed to 100 ms and levelled to the built-in 2x12, and swaps it in with a crossfade. New C entry points `gfpa_dsp_load_ir` and `gfpa_dsp_clear_ir` (the IR fades out before it is dropped). Checked by `gf_convolver_smoke_test`.
- `gf_riff.c`/`.h`: Riff's DSP, an extended Karplus-Strong / digital waveguide string per string (Lagrange-interpolated delay, per-note loss filter, stiffness all-passes, two planes of vibration, tension glide, pickup combs and coil resonance). `gf_riff_smoke_test` measures tuning from the audio at three rates, decay times, inharmonicity, click-free bends and damping, string assignment and cost.
- `gfpa_riff.cpp`: Riff sits behind a GFPA DSP handle for its knobs, in a fixed pool of four guitars that is never freed, so a render racing a slot's removal plays silence. MIDI reaches it through a lock-free queue; new C entry points `gfpa_riff_*`. Android gets bus slots 104-107 and 12 bus sources. Checked by `gf_riff_pool_smoke_test`.
- `gf_limiter.c`/`.h`: zero-latency master limiter at -1 dBFS (instant attack, 40 ms hold, 200 ms release), shared by the JACK, miniaudio and AAudio outputs. The hold stops the gain moving between crests of a low note: on a sustained 41 Hz overload, distortion drops from -19 dB with the old limiter to below -60 dB. Checked by `gf_limiter_smoke_test`.
- New dependency `url_launcher`, to open links from the help screen.

## [3.3.0] - 2026-10-04

### Changed
- **Auto-Wah** is now **Wah**. Existing projects load unchanged and stay in Auto mode.

### Fixed
- Rehearsals: a track could briefly fall silent when playback started or the playhead moved. The worker thread read the playhead before waiting for the lock that guards the track buffers, so by the time it got in it could be filling for a position the transport had already left — which it mistook for a seek and answered by discarding buffered audio that was ready to play. Present since the rehearsal engine shipped in 3.0.0.
- Android: the app no longer shows as incompatible on devices without Bluetooth LE or a camera. Both are optional.

### Added
- Wah: a **Manual** mode, where a new **Pedal** control sweeps the filter instead of the LFO. Assign it to an expression pedal or a CC knob in the CC preferences; **Mode** can be assigned to a button too.
- Rehearsals: a take recorded with the click coming out of the phone's own speaker can have that bleed subtracted afterwards — **Remove the speaker bleed**, in the lane's menu. Offered only where a take has a reference saved beside it, which is only when it was monitored through the loudspeaker. The original is kept alongside the result as `.raw.wav`, because this removes most of the bleed rather than all of it and whether that is an improvement is the player's call.

### Architecture
- The radix-2 FFT moved out of `gf_phase_vocoder.c` into `gf_fft.c`/`.h`, so an effect that needs a spectrum but not a phase vocoder can share it. A pure move: the vocoder's smoke-test output is byte-identical.
- `gf_fft_smoke_test` covers the transform on its own — round trip, known spectra, sign convention, linearity and the convolution theorem.
- `gf_aec.c`/`.h`: offline removal of the phone's own speaker from a rehearsal take, against the bit-exact copy of what was played. Measures the delay by GCC-PHAT, then runs the take twice — once to learn the room, once to apply what it learned from the first sample. Linear subtraction only, with no residual suppressor, gate or gain control to pump the performance. Exported to Dart as `gf_aec_render`; not yet wired to a preference.
- `gf_aec_smoke_test` measures it against a synthetic room: 33 dB of bleed removed, bleed down to 13 dB below the performance still cancelled, and takes with no bleed passed through untouched. On a real take off a Fold 6 it takes 13.7 dB off the click bleed.
- The delay is measured by voting across six windows spread over the whole take rather than from one window at the start. A phone's speaker couples into its own microphone electrically as well as through the air, and that path arrives instantly — loud enough during a count-in to outvote the real acoustic delay and send the canceller looking in the wrong place.
- The adaptive step is normalised by the reference energy actually inside the filter's reach, not by a smoothed average of the current block. A metronome is bursts separated by digital silence: by the time a click has worked its way through the filter the average has decayed to nothing, the step divides by nothing, and the filter diverges. This is what made the first real take come back as NaN where continuous synthetic noise had been fine.
- The filter refuses to learn from blocks where the microphone is far louder than what the speaker was playing. Those are the blocks where someone is performing, and adapting through them is an adaptive filter trying to explain a guitar with a metronome. Measured on a real take with a player 3 dB over the bleed: 0 dB removed before, 9.8 dB after.
- `gf_aec_render` takes the round trip the device has already measured for this output route, and uses correlation only to confirm it. Finding the delay in the audio alone needs the bleed to stand clear of everything else, and a player just 3 dB above it is enough to hide it — so every take anyone actually played on was being refused.
- The rehearsal engine can save a copy of what the speaker played alongside a take (`gf_reh_set_reference_path`), written by the worker thread from a ring the output callback fills. Both files drop the same latency compensation off the front, which is what leaves the lag between them equal to the plain acoustic round trip instead of a negative number no echo canceller can model.
- Android: a second output-bus tap (`oboe_stream_set_output_tap`) reports the finished mix *after* the monitor source, so the reference contains the metronome and the other players' takes — the loudest parts of what the microphone hears back. The existing rack tap still reports the mix before them, and is unchanged.
- The mono 16-bit WAV reader and writer moved out of `gf_timestretch.c` into `gf_wav.c`/`.h` rather than being duplicated. Another pure move, byte-identical output.

## [3.2.2] - 2026-09-29

### Added
- GF Keyboard CC assign: a new **Select Patch** entry binds a pad or button to one exact patch. Pick it by name from a dropdown — the list follows the slot's loaded soundfont (or General MIDI) — then press the pad to learn it. Each pad can hold a different patch, and an assigned pad can be switched to another patch from its dropdown without re-learning.
- The CC assign dialog's scale pads (Xen) gain the same dropdown to change the recalled scale in place.

## [3.2.1] - 2026-09-27

### Added
- Android: a warning appears in the Rack and Rehearsals toolbars when the audio output has dropped to a slow path, with a "Restore low latency" button that recovers it without restarting the app.

### Fixed
- macOS: compilation of `libdart_vst_host.dylib` failed during build due to missing Autotune, Pitch tracker, and Harmonizer source files in the native CMake build configuration.

### Architecture
- The AAudio path and its sticky degradation latches are readable from Dart (`oboe_stream_get_latency_status`) and clearable on request (`oboe_stream_clear_latency_latches`); `g_exclusiveDenied` is now atomic.

## [3.2.0] - 2026-09-17

### Added
- Android: optional **Direct USB output** (Preferences › Audio output) plays through a USB DAC that Android drops when a USB microphone is plugged in too. Off by default, with a built-in explanation.
- Android: Live Input mutes itself when the phone's own mic would feed back through the phone speaker, with an "Unmute anyway" button.
- Android: unplugging the chosen mic stops the input instead of switching to the phone mic; plugging it back reselects it.

### Fixed
- Live Input's device picker did nothing; the slot now shows the input chosen in Preferences and follows plugged devices.
- Web demo: the keyboard, drum patterns and metronome were silent; they play again.

### Changed
- Web demo: modules that need the apps (audio effects, vocoder, audio looper, Live Input) are shown greyed out with an "Apps only" badge.

### Architecture
- Android: the output bus can be clocked by a native USB streamer (`usb_direct_output_android.cpp`) instead of AAudio; UAC1 descriptor parsing and PCM packing in `native_audio/gf_uac.c`, covered by `gf_uac_smoke_test`.

## [3.1.0] - 2026-09-14

### Added
- A CC mapping can now target pitch bend — a ribbon or knob bends the note instead of only sending a controller.
- **Autotune**: an audio effect that snaps a voice onto the notes of a key and scale, from a gentle nudge to full robot. Patch Live Input into it and sing.
- Autotune controls: Strength, Retune speed, Humanize, Flex-Tune, Transpose and Mix; a scale cable from Xen or Jam Mode overrides its own key and scale.
- Autotune shows the note you are singing, how many cents off it is, and the note it is pulling you to.

### Fixed
- On a 44.1 kHz device, the Audio Harmonizer's Scale Lock picked wrong notes and delay, wah, chorus, compressor and EQ were 9 % off.

### Architecture
- Audio backends publish their real sample rate (`gfpa_set_sample_rate`); GFPA effects follow it, allocation-free.
- `gf_autotune`: pitch correction on a pitch-synchronous delay line, a few ms of latency. Smoke test: `scripts/run_smoke_tests.sh autotune`.
- GFPA effects can publish panel readouts (`gfpa_dsp_get_readout`); `.gfpd` parameters gain `display: value`.

## [3.0.1] - 2026-09-10

### Added
- A part can record straight from the rack — soundfont, VST3 plugin, drum generator — with nothing going through the room and no latency to compensate.
- Rehearsals and the rack now sit in two tabs: leave a tune to reach for a sound and come back to it still playing.
- The rack's back panel closes with a back arrow or a back gesture.
- Rehearsals picks its own microphone and speaker, without changing what the rack uses.

### Fixed
- Calibrating from Settings now reaches a tune that is already open. Takes recorded afterwards were up to a quarter of a second off the beat against a calibration that was right.
- The click no longer stays at the previous tune's tempo, which cut takes at a tempo that was not the tune's and left them playing back too fast.
- Tempo panel: the lock notices sit under the tempo they describe rather than under the still-editable count-in, and a tempo set by a recording shows no slider.
- The bar counter no longer wraps to a second line past bar ten, which pushed the record button out from under a finger already reaching for stop.

### Architecture
- The rehearsal engine and the latency probe play on the rack's audio device, on every platform, instead of a second device of their own — one clock everywhere.

## [3.0.0] - 2026-09-08

### Added
- **Rehearsals**: a new tab where a band learns a tune together. Everyone records their own part over a shared click, on their own phone.
- Overdubs land on the beat: the app measures your device's round trip and shifts each take back by it — separately for the speaker, a wired headset and every Bluetooth headset.
- Play along to a recording: import MP3, FLAC or WAV (plus M4A, AAC and video sound on Android), tap the tempo, and line the grid up on the waveform with beat lines to guide you.
- Practice speed: slow a tune to 50% to work a passage, without the pitch dropping.
- A chord grid: write the form bar by bar, up to four chords a bar, and the bar being played lights up.
- A shared score folder: add a PDF or a photo of a page, and everyone in the band gets a copy.
- Parts sync device to device over Wi-Fi, encrypted, with no server and no account. Scan a code once; after that the app finds the others by itself.
- You record your own parts and nobody else's, and can re-record or delete them as often as you like.
- A count-in before recording and before playback, set per tune.
- A dot shows who is connected, and a warning stops anyone leaving before their part has reached the others.
- A Rehearsals page in the user guide, including how to get everyone onto one network when the room has no Wi-Fi.

## [2.18.0] - 2026-09-04

### Added
- Harmonizer (MIDI FX): two extra harmony voices bring it to four, and a Voices selector sets how many play — the same shape as the Audio Harmonizer.
- Both harmonizers name the interval each voice is set to: the signed semitone count with the interval spelled out under it (`+7 st` / `Perfect 5th`), and the whole thing plus its direction on tapping the readout.
- 12 drum-generator styles, more than half the previous library again: techno and electro; dub; R&B; Arabic maqsum and baladi; Turkish karşılama in 9/8 and çiftetelli; Persian shesh-o-hasht in 6/8; Indian teental and bhangra; Japanese taiko and Chinese luogu.
- The oriental patterns are built to pair with the Xen module's scales — maqsum under Rast, karşılama under Hicaz, teental under Yaman — and each file documents which General MIDI kit piece stands in for the darbuka, tabla, dhol or taiko it was written for.

### Changed
- Both harmonizers: a **CHORD IN** jack. Patch a keyboard's CHORD OUT into it and the chord you play writes the voice intervals — the notes above the lowest become the voices, so C-E-G sets two voices at +4 and +7 and the shape under your hand is the shape of the harmony. It sets the controls rather than taking them over: the lanes show what the chord asked for, stay editable, and keep their values when you let the keys go.
- Audio Harmonizer: **Scale Lock**. With it on, each voice's interval bends to the nearest note of the scale the Xen module (or Jam Mode) has locked, instead of holding a fixed semitone count. A third above is four semitones over C major and three over D minor — without this the harmony is simply wrong as soon as the chord moves. Off by default; a fixed interval is what the module did before.
- Vocoder: the fourth mode is now **Harmony**, and runs the Audio Harmonizer's engine on a continuous, unfiltered feed of the microphone. Sing, hold a chord, and it comes back in your own voice — the held keys pitch-shift the live microphone, and the filter bank is bypassed because a carrier that already *is* the voice has nothing to gain from it. It replaces the loop resampler that captured one instant of the voice and replayed it at each key's pitch, which sustained a note but lost every word and inflection. Mode index 3 is unchanged, so saved projects land on the new algorithm.
- Both harmonizers: a voice's interval is set on a semitone bar rather than a knob. The handle's position on the ruler is the interval, the four bars share one scale so the stack of handles is the shape of the chord, and step buttons either side land on an exact semitone instead of asking for a 150 px drag across four octaves. On a phone the readout drops below the track so the ruler keeps the full width of the row.
- Audio Harmonizer: one lane per voice, carrying that voice's interval and its level together. They used to sit in separate groups, so V1's pitch was four controls away from V1's level, and Dry/Wet fell off the right edge of the panel.
- Both harmonizers: voices past the Voices setting render dimmed. Four lit voice controls with only two of them sounding was the panel contradicting itself.

### Fixed
- The rack screen could throw a layout error when opening a screen with its own action button.
- Android: the app could end up permanently silent while every other app on the phone still played — no headphone output until a reboot, which is not a fix during a live session. The output stream handle was reached from three directions with nothing coordinating them: Dart, the AAudio error-recovery thread, and the output-device change. Two of them could close the same handle, or one could close a handle the other had just replaced, and a double close corrupts the process's AAudio client so every later open returns NO_SERVICE. Stream open, close and restart are now serialised.
- Android: the UI froze for seconds when headphones were plugged in or unplugged, or when the volume changed. Those all reach the output-device change, which restarted the audio stream **on the calling thread** — and opening an AAudio stream can block for seconds while the platform rebuilds the route. The restart now runs off the caller's thread.
- Android: a "Complete action using..." chooser could appear over the app while playing, after which another media app started playing over the performance. GrooveForge never claimed the transport keys, so a media button — one USB-C dongle sends a key-down and gets re-enumerated before the key-up, leaving Android auto-repeating it twenty times a second — fell through to the system, which offers it to every installed media app. GrooveForge now holds the media session while it is on screen and discards those keys.
- Android: GrooveForge now takes audio focus, so other players stop instead of mixing themselves into the monitors — the long-standing complaint of a music app starting the moment a jack is plugged in. It is also what makes the transport keys above reach GrooveForge at all: the platform routes them largely by who holds focus.
- Android: plugging in a USB-C DAC could silence every app on the phone until a reboot — the stuck media key above was the cause, since each repeat churns audio routing, and creating an audio patch for a low-latency (MMAP) stream on a USB output crashes this device's audio server outright (a lock-order bug in its sound-dose meter, shipped as a fatal assertion). Capturing the keys stops both, and the fast 4 ms path is kept; as a safety net a stream that keeps dying within two seconds of opening falls back to the slower mixer path instead of looping forever.
- Android: an output stream that failed to reopen stayed down for the rest of the session, with the app silent until it was restarted. A watchdog now retries every few seconds until the stream comes back.
- Android: recovering from a disconnected stream tries once, after waiting for the route to settle, instead of retrying six times with a backoff. Each attempt opens twice, exclusive then shared, so retrying turned a route change into a dozen opens in three seconds — which kept the audio service answering NO_SERVICE and left the stream down far longer than doing nothing would have.
- Audio Harmonizer: heavy crackling, worst on Android. Two causes — upward voices were resynthesised with too little frame overlap, stamping a tremolo on the harmony (4 dB at an octave up, 16 dB at two), and on Android the DSP was being compiled unoptimised, so it missed the audio callback's deadline outright.
- Audio Harmonizer: every interval came out at a different level, an octave below landing roughly 8 dB above a third above. Voices now hold unity gain at any interval.
- Audio Harmonizer: upward voices aliased, folding their high end back as an inharmonic whistle only 6 dB below the signal. A band-limiting filter ahead of the shift puts it 20 dB down.
- Audio Looper: a tempo-synced clip changed level with the tempo, playing about 6 dB louder at half speed and 6 dB quieter at double. It now holds its level at any stretch. Same cause as the harmonizer's per-interval levels.
- Audio Harmonizer: three or four voices pushed the output past full scale and the audio device hard-clipped it, which is heard as crackle and gets worse the more voices play. Harmony voices are pitch-shifted copies of one signal, so their peaks line up and the sum approaches the arithmetic sum of the mixes — 2.4x the input at the default settings, with nothing downstream attenuating. The wet path is now capped at unity, and adding voices redistributes the level instead of increasing it.
- Android: the audio stream ran at the tightest possible buffer, two bursts (4 ms on a modern phone), and never adapted. Anything that briefly stole the CPU cost a whole callback and clicked. The buffer now grows one burst at a time, only in response to underruns that actually happened and up to a ceiling of eight bursts, so a device that never glitches keeps the lowest latency it can.
- Android: effects could overrun their scratch buffers on any device whose audio callback delivers more than 512 frames. They are now sized for the 4096-frame ceiling the callback actually clamps to.
- Drum generator: the four patterns marked `feel: swing_soft` (Afrobeat, Country, Second Line, Festive Fanfare) played dead straight. The parser only knew `swing_light`, so the spelling every bundled file and the format guide use fell back to no swing at all.
- Drum generator: the Cha-cha's timbale fill was missing its low timbale, which the file used but never declared. A new test checks every bundled pattern for undeclared instruments and for step grids whose length does not match the pattern's resolution — both of which the parser drops silently.

### Architecture
- Host code now follows held notes through a notifier owned by the audio engine rather than through each channel's own. Loading a project *replaces* the per-channel state objects, which silently orphaned every listener attached to them at startup — the engine went on reporting notes and nothing heard them, so CHORD IN and Scale Lock both did nothing on any saved project while working on a fresh rack.
- The `chordOut → chordIn` cable already existed for Jam Mode and Xen; the harmonizer registers as another follower of it, so nothing new was needed in the patch system.
- Android: the mic capture device now logs the sample rate it was actually granted. Everything downstream reads the mic ring assuming 48 kHz, so a device running at another rate drains or floods it at a fixed rate — audible as sound cutting out on a regular beat, with nothing in the logs to say why.
- `gf_pitch` is a new shared monophonic pitch tracker, needed because Scale Lock has to know which note is being sung before it can snap a harmony to a scale — a MIDI harmonizer is told the note, an audio one is not. It uses YIN's cumulative mean normalised difference rather than plain autocorrelation: correlation scores a doubled period as highly as the true one, and half the test pitches came back an octave or two low. Measured against synthetic voices whose fundamental is deliberately weaker than their harmonics, it lands every pitch from a guitar's low E to a soprano's E5 within 3.3 cents.
- Scale Lock reads the same per-channel `validPitchClasses` the virtual piano and the MIDI Harmonizer already use, so it follows Xen or Jam Mode with no separate plumbing. Which scale it follows is a cable: the Audio Harmonizer gains the same **SCALE IN** jack the keyboard and vocoder have, so patching a Xen module's SCALE OUT to it names exactly which module applies — unambiguous with several Xen modules in the rack. Jam Mode's SCALE OUT patches the same way. An audio effect has no MIDI channel to infer a scale from, and with nothing patched the harmonizer stays chromatic and Scale Lock does nothing. The scale reaches the DSP as `scale_mask`, deliberately not a descriptor parameter: it is host state, and saving it would reopen a song locked to whatever scale was active when it was saved.
- The vocoder's Harmony mode reads the mic through its own advancing cursor, the way the Live Input module does, rather than the "most recent N samples" snapshot the filter-bank modes use. The snapshot is fine for a modulator but not for a phase vocoder: the render callback pulls 96 frames while the mic capture device writes 256, so the writer does not move on most calls and the same samples were re-read two or three times before a 256-frame jump. Measured on a synthetic voice at the real Android timing, that put more non-harmonic junk in the output than signal (166%, and 369% on a quiet mic) against 0.9% now, with the wanted signal 87x stronger.
- Harmony mode also skips two things the filter-bank modes do to the mic and a third they do to the output: the shared ~380 Hz high-pass (which suits a modulator but takes the fundamental out of singing), the per-sample noise gate (which zeroes individual samples and so punches a flat spot through every zero crossing), and `soft_clip` (a waveshaper, ~7% third harmonic at a peak of 0.9, needed by the loud carrier modes and not by an engine that already caps itself at unity). It uses an 8 Hz DC blocker, an envelope-following gate, and a plain clamp instead.
- The harmonizer's signal engine moved into `gf_harmony` — the phase vocoders, the latency banking that lets a frame-quantised vocoder fill whole audio blocks, the headroom stage, and the per-voice restart. Both the Audio Harmonizer effect and the vocoder's Harmony mode now run that one implementation; the smoke test confirms the effect's output is unchanged by the move.
- Vocoder mode names go through `AppLocalizations` instead of being English literals in the widget.
- `gf_harmonizer_smoke_test` renders real audio through the harmonizer insert and checks headroom, block continuity at every burst size a device might hand over, gain flatness across the whole interval range, and that a voice re-pitched every block — how the vocoder's Harmony mode drives it — does not stutter. Run by `scripts/run_smoke_tests.sh`. Against 2.17.4 it fails three of its four checks — the Dart suite could not see any of them.
- `gfpa_dsp.h` declares `bool` without including `<stdbool.h>`, so no C translation unit could include it. Fixed; the new smoke test is the first C consumer.
- The phase vocoder shortens whichever hop the stretch ratio calls for — the analysis hop when stretching, the synthesis hop when compressing — so both overlaps stay at 4x or better at every ratio. Overlap-add gain is what depends on the synthesis overlap, and it was the tremolo's cause.
- Phase locking rotates each spectral peak's region with a single complex multiply per bin, so per-frame trigonometry scales with the number of peaks rather than the FFT size.
- Harmonizer voices bank two of the vocoder's production quanta before they start, and trim the surplus at that moment, so every audio callback receives a whole block for a latency cost that does not depend on the audio device's block size.
- Voices past the Voices setting, or with their mix at zero, are skipped outright instead of running their vocoders into silence.
- The `.gfpd` UI spec gains a `lanes` layout (one horizontal row per group, stacked), an `interval` control type, and `activeWhen: { param, atLeast }` for greying a group out. All three are generic, so any future plugin with parallel voices or bands gets the same treatment without bespoke widget code.
- Native DSP is compiled at -O2 on every platform even in debug builds. Flutter's debug configuration compiles native code unoptimised; measured on a Galaxy Z Fold 6, that left four harmony voices at 101-219% of the audio callback's deadline against 8-16% optimised.

## [2.17.4] - 2026-09-04

### Added
- 43 more scales, doubling the catalogue to 92. Persian dastgāh, Thai seven-equal, Ethiopian qenet, Ugandan amadinda, Byzantine chant and hardanger fiddle join as new families; maqam, raga, Far East and gamelan each gain several.
- Microtonal EDOs used by contemporary bands: 13, 15, 16, 17 and 22, plus Blackwood's decatonic, Bohlen-Pierce Lambda, Wendy Carlos's non-octave alpha, beta and gamma, and the subharmonic series.

### Changed
- Xen panel: on a phone the family picker is a dropdown; eleven families wrapped to five or six rows of tabs and pushed the scales off screen.
- Xen panel: the family picker and the scale grid are labelled, and the gesture instruction sits beside the scales instead of under them.

### Architecture
- Android CI: the release workflow now checks out git submodules. Without them the FluidSynth source tree is empty and the NDK build fails at CMake configure.
- Android CI: Flutter pinned to 3.41.6 so it matches the committed pubspec.lock; the previous 3.41.2 pin resolved different SDK-bundled packages and broke locked builds.
- Android: per-ABI APKs now use F-Droid's version-code scheme (versionCode * 10 + ABI index) instead of Flutter's own. The universal APK keeps its plain version code.

## [2.17.3] - 2026-09-03

### Changed
- User guide: added sections for the Theremin and Stylophone, the Drum Generator, the loopers and the MIDI FX.
- User guide: the tab bar is icon-only. Five labels never fitted the dialog and were clipped to three letters; each icon now carries its label as a tooltip.

### Fixed
- Audio went silent when another app held the device's exclusive low-latency stream. The stream failed to start and was never retried, so nothing was rendered until the app was restarted; it now falls back to a shared stream.
- A microtonal scale restored at startup snapped notes to the scale but played them in equal temperament, because the tuning was never sent to the synth created after the rack was restored.
- User guide: the title overflowed the dialog in French and any other language whose translation is longer than the English one.
- Rack headers showed the plugin id's last segment for every .gfpd module — "harmonizer", "reverb", "eq", "wah" — instead of the name the descriptor declares.

### Architecture
- Android: FluidSynth is built from source as a pinned git submodule (osal=cpp11, no GLib) instead of ~90 MB of prebuilt libraries. The release APK is about 26 MiB smaller.
- Android: per-ABI builds (--split-per-abi) wrote all three outputs to the same filename, so they overwrote each other and every "split" APK ended up containing the same single ABI. The filename now carries the ABI; each APK is roughly 30 MiB against 70 MiB for the universal one.

## [2.17.2] - 2026-09-03

### Changed
- Default rack: one keyboard driven by a Xen module, replacing the two-keyboard Jam Mode setup. Jam Mode stays available; existing projects are untouched.
- User guide: added a Xen section and the teal tuning jacks, dropped the dual-keyboard recommendation.
- Xen panel: family tabs are underlined labels instead of buttons, the family and tonic rows wrap instead of scrolling off screen on a phone, and Experimental and My Scales moved to the end.

### Fixed
- Xen's on/off button and its bypass CC had no effect.
- The guide's "what's new" panel showed nothing for a release with no Added section, and fell back to two untranslated hard-coded bullets.

### Architecture
- Clearing a channel tuning no longer calls the synth when there is nothing to clear.

## [2.17.1] - 2026-09-01

### Added
- Bind one scale per hardware pad, from the module's own CC button — several pads, several scales, each jumping straight to its own. The mapping mode existed but was hidden from the quick-assign dialog.
- "Next scale" steps within the current family instead of the whole catalogue.

### Architecture
- The slot CC-assign dialog handles one mapping per value, scrolls, and sizes itself to the screen.

## [2.17.0] - 2026-09-01

### Added
- **Xen — a new MIDI FX module for scale locking and microtonal retuning.** It is the synthesis of two things GrooveForge already did separately: Jam Mode locks a keyboard to a scale, Microtone reaches pitches between the keys. Xen does both from one module, and needs no second keyboard to tell it what the harmony is. Hold a note, tap a scale: the note you are holding becomes the tonic, the keyboard locks to the scale built on it, and — for scales that are not equal-tempered — the keys it uses are retuned to sound as the tradition intends rather than as a piano approximates them. Unlike Jam Mode's bass-note detection, which keeps re-deriving the root from a master keyboard, a latched root stays put until you repeat the gesture: the difference between accompanying someone else's harmony and choosing your own.
- **43 scales across seven families**, each with a note on where its tuning numbers come from. Western modes, pentatonics and blues; Arabic maqamat and Turkish makam Rast in the 53-comma Arel-Ezgi-Uzdilek system; North Indian ragas in just intonation; Chinese, Japanese and Korean scales; the Great Highland Bagpipe's near-just chanter scale; Javanese slendro and pelog; and the historical temperaments (just, Pythagorean, quarter-comma meantone, Werckmeister III). Where a tradition has no single authoritative tuning — gamelan above all — the module says so rather than presenting an average as a standard.
- **The retuning is polyphonic.** The existing Microtone plugin bends pitch, and MIDI pitch bend is per channel, so only one microtonal note can sound at a time. Xen retunes each key independently through FluidSynth's MIDI Tuning Standard support, so a whole chord can hold a non-equal temperament: a maqam Rast triad comes out with a quarter-flat third over an untouched root and fifth. Available on desktop and Android; VST3 instrument targets have no equivalent and are skipped.
- **Snap and tune are separate stages**, each switchable on its own and each with its own back-panel jack. Wanting a maqam's key layout without its quarter-tones — to stay in tune with a fixed-pitch band — or its intonation across the full chromatic keyboard are both real musical choices, not degenerate cases. Two cables mean the patch itself shows which is in play: purple `scaleOut` locks, teal `tuningOut` retunes.
- **A pad bank can drive it.** The new `direct` CC mapping mode binds one hardware pad to one specific scale, so a grid of pads becomes a grid of recall buttons — pad 1 for maqam Rast, pad 2 for raga Yaman, pad 3 for slendro — instead of one button stepping through 43 scales. `snap` and `tune` are separately mappable too: dropping the scale lock mid-solo while keeping the maqam's intonation is a performance move, not a settings change. Scales are stored by name, so a mapping keeps pointing at the same scale as the catalogue grows.
- **The virtual piano shows the detuning.** Retuned keys get a teal band and their cent value; out-of-scale keys grey out as they do under Jam Mode. Rooted on C, maqam Rast uses exactly the white keys of C major — without the markers its quarter-tones are audible but invisible, which is the hardest kind of state to reason about while playing.
- **Experimental scales and a scale editor.** The catalogue gains a family of constructed tunings — 24-EDO (the quarter-tone system King Gizzard's refretted guitars play in), 19-EDO, 31-EDO, Bohlen-Pierce, harmonics 8-16, and a quarter-tone cluster — and a "My Scales" tab where the player builds their own. The editor's degree list has no fixed length, which is what makes both shapes reachable: a subset that fits inside one octave on the familiar keyboard layout, or a division that spreads one octave across nineteen or twenty-four real keys.
- **Muting a degree, as distinct from removing it.** A muted degree still sounds and still carries its own tuning; the snap stage simply stops treating it as a destination. That is how a quarter-tone gets added to a blues scale as a colour to lean on during a solo, without every nearby note being dragged onto it. Removing the degree instead leaves the key chromatic and out of the scale.
- **Scale import and export.** Scala `.scl` in both directions, which is the interchange format of the microtonal world and opens the public archive of several thousand tunings; plus GrooveForge's own JSON for a faithful round trip. Every pitch survives an `.scl` round trip exactly, but the keyboard layout does not — the format has no way to say which key a degree belongs to — so a scale that crowds several degrees into one semitone comes back on the linear layout, sounding identical and fingered differently.
- Custom scales are stored twice on purpose: in the app's library so they are available in every project, and in full inside the `.gf` file that uses one, so a project opened on a machine that has never seen that scale still plays it correctly.

### Architecture
- **Scale and tuning model** (`GFScale`, `GFScaleDegree`, `GFScaleLibrary` in `grooveforge_plugin_api`). A scale is a list of degrees each carrying two independent facts: which keyboard key the degree sits on, and how many cents that key should sound away from equal temperament. Separating the two is what lets one structure describe a plain major scale, an Arabic maqam with quarter-flats, an Indian raga in just intonation, and a full historical temperament. Slendro uses a separate linear key layout, since a 240-cent step corresponds to no piano key at all.
- **Microtonal retuning in the native synth** — `keyboard_set_key_tuning()` / `keyboard_clear_tuning()` in `keyboard_synth.c`, with `gf_native_set_key_tuning()` / `gf_native_clear_tuning()` as the Android counterparts and FFI bindings on both paths. A 128-entry table of cent deviations, applied per MIDI channel, that also retunes voices already sounding — so changing scale under a held chord is audible at once. `AudioEngine.applyChannelTuning()` / `reapplyChannelTunings()` install it, skipping channels that cannot be retuned this way (VST3, and the stylophone/theremin native oscillators, which derive pitch in Hz before reaching a synth). Tunings are reinstalled after every SoundFont load, since loading one with FluidSynth's reset flag drops channel tuning assignments — without that a maqam would silently revert to equal temperament with nothing to indicate why.
- `RackState` keeps one live `GFXenPlugin` per Xen slot and publishes only the *result* to the engine: allowed pitch classes, cent deviations and the tonic, per channel. All the musical knowledge stays in `GFScale`. Jam Mode went the other way — its scale interval tables were copied into `audio_engine.dart` under a comment asking future readers to keep the two copies in sync by hand — and that duplication is what this avoids. Xen's lock takes priority over both the per-channel scale lock and Jam Mode, since its root comes from an explicit player gesture rather than a chord detector.
- Xen records which pitch each sounding key was snapped to, per MIDI channel, and releases notes at that pitch rather than at the incoming one. Snapping is not a fixed transposition — the same key maps elsewhere after a root change — so a note held across a scale change would otherwise be released at a pitch nothing is playing and hang indefinitely.
- `SlotParamTarget` gained a `directValue` payload for `CcParamMode.direct`, stored as a stable id rather than an index and carried across slot swaps. Direct mappings are debounced per `(slot, param, value)` rather than per `(slot, param)`: two pads bound to different scales are two intentions, and the second tap must not be swallowed as a bounce of the first.
- `gf_tuning_smoke_test` (`native_audio/`, host-side only) renders real FluidSynth output and measures the pitch that comes back, asserting both that a −50 cent table shifts a key by exactly a quarter-tone and that a maqam Rast table on one channel flattens a held chord's third while leaving its root and fifth untouched. Without it, a FluidSynth build lacking tuning support would play every microtonal scale back as equal temperament with no error anywhere. `scripts/run_smoke_tests.sh` builds and runs it alongside the phase-vocoder smoke test, into `native_audio/build-smoke/` so the normal build tree is left alone. Deliberately not in CI: these link against whatever FluidSynth the host has installed, so a failure can mean a real regression or a host difference, and the output is worth reading rather than reducing to an exit code.
- Nothing had to change to write `.scl` files. `GFScaleDegree` already stores a degree's key and its deviation separately, so their sum is the distance from the tonic that the format asks for. The one trap the writer must respect is that a dotted value means cents while an undotted one means a frequency ratio — writing `1200` instead of `1200.000000` would be read back as the ratio 1200/1, ten octaves up.
- The catalogue's "a degree stays near its key" check now applies only to scales that belong to a tradition. It is the right rule where there is a notation to be faithful to, and the wrong one for the experimental and custom families, where pulling a key a full semitone off its nominal pitch is the entire point.
- `GFScaleLibrary` gained a runtime registry, so shipped, saved and imported scales all resolve through one lookup — a saved project names a scale by id and must not have to know where it came from.
- The offline smoke tests are no longer compiled into desktop release builds. They are developer tools built by name from `scripts/run_smoke_tests.sh`, but the CMake targets were part of the default build, so every Windows, Linux and macOS release paid to compile them — and a mistake in a test-only target could break a platform build, which is exactly what happened: `gf_tuning_smoke_test` asked the linker for `m`, which is a real library on Unix and a nonexistent `m.lib` on MSVC. `EXCLUDE_FROM_ALL` now makes the "host-side only" comment above those targets true, and libm is requested only on Unix.

### Fixed
- **Notes played after a pause arrived with no attack, through a USB-C DAC dongle only.** Those dongles power their headphone amp down after roughly a second of digitally silent input and bring it back with a soft-start anti-pop ramp, and the shared AAudio bus was feeding them exactly that: the stream stays open for the whole session and simply writes zeros between notes. The phone's own speaker has no such logic and neither does the Linux backend, which is why the symptom only ever appeared through a dongle. The bus now mixes an inaudible keep-alive signal into its output so the stream is never digitally silent. Both the level and the waveform were established by measurement on a Galaxy Z Fold 6 with a USB-C-to-jack dongle rather than guessed: broadband noise woke the dongle at -40 dBFS and failed at -90 dBFS, so its trigger is a level threshold and not a zero-detector; and a square wave at Nyquist works at -50 dBFS, so it reads the incoming samples rather than the analogue output. Putting all of the energy at Nyquist (24 kHz at 48 kHz) is what buys both properties at once — 40 dB of margin over that threshold, enough to stand a chance on dongles that sleep more eagerly, while sitting outside the audible band. Added only to the AAudio output buffer, upstream of nothing: Audio Looper recordings are bit-identical.
- **The patch view repainted in a loop for as long as it stayed open.** Its virtual data cables are re-derived into a fresh list on every build, and the cable record had no value equality, so the painter's `shouldRepaint` always returned true; since painting schedules a `setState` to reposition the disconnect badges, each repaint caused the next. Present since Jam Mode's chord/scale cables were first drawn.
- **Possible crashes on Android devices with 16 KB memory pages.** `androidx.datastore`, pulled in by `shared_preferences`, ships a prebuilt `libdatastore_shared_counter.so` compiled with NDK r20 — still true of datastore 1.3.0-alpha10, so no version bump fixes it. Every other native library in the app is built with NDK r27 or r28 and 16 KB aligned; this was the only one Play Console flagged. It is loaded exclusively by `MultiProcessDataStore`, and `shared_preferences` uses the single-process factory, so the library is now excluded from the bundle instead of being shipped and never used.
- **Content ran underneath the gesture navigation bar on Android 15 and later.** Apps targeting SDK 35+ are laid out edge-to-edge by default and the app handled no window insets, so the bottom of each scrolling screen sat beneath the navigation pill — the last item of the preferences list among them. Every screen body is now wrapped in a `SafeArea`, top excluded since the AppBar already covers the status bar. No visible change on Android 14 and earlier, where those insets are zero.

## [2.16.0] - 2026-08-31

### Fixed
- **Android output latency (~0.5 s) on the on-screen keyboard and hardware MIDI controllers**. The shared AAudio bus asked for a 4096-frame buffer *capacity*, never set a buffer *size*, and left the stream tagged as MEDIA audio. All three cost latency: the capacity request seeds a 2048-frame (~43 ms) buffer on the MMAP path and a 4096-frame (~85 ms) AudioTrack on the legacy path — where it also suppresses AAudio's own burst-based buffer sizing; the missing buffer size means the stream never settles at the minimum the device can sustain; and MEDIA usage routes output through the vendor's media post-processing chain (Dolby Atmos and equivalents), a fixed effect stage worth a further 100–200 ms on many phones and invisible to AAudio's latency reporting. The bus now leaves capacity to the platform, pins the buffer to two bursts (~4–10 ms), and declares itself GAME/MUSIC audio so the post-processing chain is bypassed. Note dispatch was already direct-FFI since 2.12.6 — the remaining delay was entirely in the output stream, not in the effects bus. Measured on a Galaxy Z Fold 6 (Android 16): the output buffer drops from 2048 frames (43 ms) to 192 frames (4.0 ms), with LOW_LATENCY and EXCLUSIVE (MMAP) both granted.

### Architecture
- The Android AAudio bus now logs the configuration the device actually granted — sample rate, burst size, buffer size in frames and milliseconds, capacity, performance mode and sharing mode — and warns explicitly when LOW_LATENCY or EXCLUSIVE (MMAP) is denied, or when the device resamples because its native rate differs from the render rate. AAudio downgrades silently and still returns success, so `adb logcat -s OboeStreamAndroid` is now the fastest way to tell a too-large buffer from a denied fast path. `oboe_stream_get_sample_rate()` and `oboe_stream_get_xrun_count()` expose the same information to callers.
- FluidSynth instances on Android are created at the sample rate the AAudio stream actually granted instead of a hardcoded 48000, and the audio looper's bar-sync maths reads that same value. On a device whose native rate is not 48 kHz this removes a per-block resampling stage and the loop drift that came with it.
- The Windows build no longer fails on MSVC 14.51 (Visual Studio 18), which GitHub's `windows-latest` runner moved to and which promotes the long-standing `<experimental/coroutine>` deprecation to hard error STL1011. `windows/CMakeLists.txt` now defines `_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS` ahead of the generated plugin rules, so it reaches every plugin target. Two plugins still include that header and neither is ours to change: `permission_handler_windows`, and `universal_ble`, which arrives transitively through `flutter_midi_command` for BLE MIDI and so cannot be upgraded on its own. This is a stopgap — Microsoft intends to remove the headers outright, after which the plugins must move to C++20 `<coroutine>`.

## [2.15.1] - 2026-05-21 — « Acouphène de Coccyx »

### Fixed
- **Microtone stuck and doubled notes**. Releasing a microtonal cluster could leave a note ringing forever as if a key were still held, and pressing two keys quickly could sound two separate chromatic notes instead of a single microtonal pitch. Both came from a timing race in how the plugin scheduled its deferred attacks and re-attacks; they are now fired after each block of incoming MIDI is fully processed, eliminating the race.

## [2.15.0] - 2026-05-20

### Added
- **Microtone MIDI FX**. New MIDI FX plugin that combines simultaneously-held notes into a single microtonal pitch using a re-attack model: every change to the held set silences the previous voice and attacks a fresh one at the new cluster median, with the pitch-bend already in place — so the synth always plays a clean note pre-tuned to the microtone, never a sliding bend on a sustained voice. Pressing C + E plays a D with a slight detune; pressing C + C# plays a quarter-tone-up note. Pressing a new key re-attacks immediately at the new median; peeling one finger off a cluster re-attacks at the smaller cluster (great for fast finger-peel patterns), but releasing the whole cluster nearly together is detected as a stop and produces a single Note-Off with no unwanted extra note. An **Attack Delay** control (0–80 ms) chooses how the first note of a cluster fires: at 0 ms it fires instantly (zero latency, brief chromatic onset before the second finger lands), and at higher values it defers the attack to gather simultaneously-pressed keys and fire one clean single microtonal note. A tap released before the delay still fires (and releases) so notes are never dropped. Makes any standard MIDI keyboard expressive for microtonal and xenharmonic music without special hardware. Parameters: attack delay, cluster mode (Outer Average / Mean of All), bend range (±2 / ±12 / ±24 st — must match the downstream synth), and velocity mode (Average / Last Note). Inspired by mTonal and the MTS-ESP pitch-bend approach used by ODDSound and the KOMA Monoplex.

### Architecture
- Pitch-bend events emitted by MIDI FX plugins (tick output and processMidi output) are now routed end-to-end through the on-screen keyboard, stylophone, theremin, and MIDI FX ticker paths so the receiving synth actually applies the retuning. The on-screen keyboard's note-press and note-release dispatch loops also forward Note-Off / Note-On events emitted *by* the FX chain (in addition to the original key's polarity), so a MIDI FX that emits a re-attack sequence reaches the synth intact. Previously the routing layer silently dropped events that did not match the original key polarity.

## [2.14.0] - 2026-04-17

### Added
- **MIDI FX support for Stylophone and Theremin**. Both instruments now respond to all MIDI FX modules — arpeggiator, harmonizer, transposer, chord expand, velocity curve, and gate. Connect a MIDI FX via patch cable and it drives the native oscillator directly.
- **Stylophone chiptune mode**. Four new synthesis controls: duty cycle (pulse width modulation) for the square wave, white noise blend, bit crusher (2–16 bit), and sub-oscillator at -1 or -2 octaves.
- **Faster arpeggiator divisions**. Three new speed settings: 1/128, 1/64T, and 1/128T — up to 4x faster than the previous maximum.
- **Stylophone chiptune arp**. A built-in hardware-style arpeggio engine that cycles through chord tones (major, minor, dim, 7ths, octave, fifth) at 50 Hz (PAL) or 60 Hz (NTSC), updating only the pitch register without retriggering the note envelope — producing the classic NES/SID "shimmering chord" texture that a standard MIDI arpeggiator cannot replicate. Includes a "LIVE" mode where holding a chord on a MIDI controller or multitouch screen defines the arp pattern dynamically.
- **Stylophone CC mappings**. The CC assignment button now appears on Stylophone slots, with mappable parameters: chiptune arp on/off, chord type cycling, PAL/NTSC rate toggle, waveform cycling, and vibrato toggle.

### Architecture
- Stylophone and Theremin use a new channel-mode routing pattern (same approach as the vocoder) so all MIDI paths — FX tick, hardware MIDI, on-screen keyboard — automatically reach the native oscillator.
- Native C stylophone oscillator extended with duty cycle, noise generator, bit-depth quantiser, and sub-oscillator DSP.

## [2.13.1] - 2026-04-15

### Added
- **Windows support**. GrooveForge now runs on Windows with full VST3 plugin hosting, audio processing via WASAPI, and project save/restore. Plugin editor GUI windows are not yet available — plugins are controlled through GrooveForge's built-in parameter UI.
- **Cable validator blocks shared-effect wiring**. Dragging a cable that would feed the same stateful effect from two divergent signal paths is now blocked at drop time with a clear message naming the effect and suggesting the workaround (duplicate the effect slot). The help modal documents the rule under "Rack & Cables".

### Fixed
- **Crackling audio when two signal paths shared a downstream effect**. Cabling e.g. kb1 → reverb AND kb2 → harmonizer → reverb no longer corrupts the reverb's internal filter state and no longer causes callback overruns on any platform.
- **Startup crash on Linux with large JACK block sizes**. Effect scratch buffers were undersized for JACK's actual block size, causing a bounds-check assertion on PipeWire systems that deliver 2048-frame blocks.
- **Transport bar overflow on narrow Android phones**. The compact transport row now scales down instead of overflowing on screens narrower than ~350 dp.

### Architecture
- Unified audio routing: a single plan builder now drives both the desktop and Android routing adapters, replacing ~500 lines of duplicated per-platform graph-walking code.
- Shared effect-chain runner across all three native backends (JACK, CoreAudio, WASAPI/Oboe).
- Grow-only real-time buffer resizing eliminates a race between PipeWire's buffer-size bouncing and the audio callback.

## [2.13.0] - 2026-04-13

### Added
- **Live Input source slot** (Linux, macOS, Android). A new Audio Sources category in the rack adds a "Live Input" slot that exposes your microphone or line-in as a cable-able audio source, with a device picker, ±24 dB gain, monitor-mute, and a real-time peak meter. Cable it into the Audio Harmonizer to sing live four-voice harmonies, into any other effect, or into the Audio Looper to record your mic straight to a clip.
- **Audio Looper now records the post-effect signal**. Cabling Source → Effect → Looper (e.g. Live Input → Harmonizer → Looper) now records the harmonized / reverberated audio rather than the dry source.

### Fixed
- **Audio Harmonizer CPU halved on mono inputs**. Singing or playing a mono source through the harmonizer no longer overruns the audio thread on Android: the effect now skips redundant phase-vocoder work when both stereo channels carry the same signal.

## [2.12.7] - 2026-04-13

### Added
- **Audio Harmonizer effect** (Linux, macOS, Android). A new built-in audio effect that adds up to four pitch-shifted harmony voices to any audio source, with per-voice interval, mix, and master dry/wet controls. Cable it after a keyboard, stylophone, theremin, or VST3 plugin and dial in a harmony.
- **Audio looper — tempo-synced playback** (Linux, macOS, Android). Loops recorded at one tempo now follow the transport without changing pitch: a drum loop recorded at 120 BPM played back at 140 BPM stays in tune. Clips played at their recorded tempo are unaffected.
- **Vocoder NATURAL mode rewritten**. The "Natural" carrier no longer sounds choppy on notes below the singer's pitch. It now loops an integer number of voice periods captured from the mic, so the seam is continuous by construction and there is no subharmonic warble.

### Fixed
- **Vocoder started playing piano after changing its MIDI channel**. Moving a Vocoder slot to a new MIDI channel left the audio engine pointing at the previous channel, so notes on the new channel fell through to the default piano synth. The channel mapping is now updated immediately on any channel change.
- **Audio looper recorded silence when a vocoder was cabled into it** (Linux, macOS). Recording a vocoder into a looper slot captured silence or garbled audio because the vocoder DSP was advanced twice per audio block. The vocoder now caches its per-block output so both the main output and the looper see the same audio.

## [2.12.6] - 2026-04-12

### Fixed
- **Android — keyboard notes felt laggy and chord notes played out of sync**. Single notes on the on-screen or hardware-MIDI keyboard had a perceptible delay, and chords staggered by several milliseconds per note. Note dispatch now takes a direct path to the synth, dropping per-note latency from ~9 ms to ~0.3 ms and reaching parity with Linux/macOS.

## [2.12.5] - 2026-04-12

### Added
- **Audio looper — stylophone and vocoder can now be recorded on Android**. Both instruments now reach the shared audio bus, so cabling them into a looper slot or a GFPA effect records their audio like every other source.
- **Audio looper — VST3 plugin audio can now be recorded on macOS**, matching Linux behaviour. Previously a VST3 cabled into a looper slot captured silence.
- **Audio looper — memory warning**. The looper now tints its per-clip memory label amber and red as total pool usage approaches 256 MB, and shows a toast when the soft cap is crossed. Recording continues past the cap so a live performance is never silently truncated.

### Fixed
- **Audio looper — stopping a loop could erase the recording before it was saved**. Pressing Stop (as opposed to Pause during playback) silently wiped the recorded length, and the next autosave then deleted the on-disk audio file as an orphan. Stopped loops now survive autosave and reload correctly.
- **Audio looper — "Save As" did not persist recorded audio**. Saving a project under a new name wrote the project file but forgot to export the looper audio files, so reopening that project played silence. Save As now exports the audio alongside the project.
- **Audio looper — memory usage always showed 0 KB on Android**.

## [2.12.4] - 2026-04-12

### Added
- **Audio looper — source selector**. The audio looper slot now has a compact "Source" dropdown above the waveform so you can pick any audio source in the rack without flipping to the back panel to draw cables manually.

### Fixed
- **Web build broken by a recent looper change**.

## [2.12.3] - 2026-04-12

### Added
- **Audio looper — WAV persistence on Android**. Recorded loops now survive an app restart on Android, matching desktop behaviour. Clips are saved alongside the project file and restored on reopen.

### Fixed
- **Audio looper — recording a keyboard on Android produced silent clips**. Several code paths were skipping the keyboard routing map when rebuilding the audio graph, so clips recorded length but captured only zeros. All rebuild paths now pass the routing map correctly.
- **Audio looper — Android waveform preview stayed empty after recording, and autosave crashed while exporting WAV files**.
- **Audio looper — full French/English localization**. Waveform placeholders, every transport-strip tooltip, and every status label now go through the localization system.

## [2.12.2] - 2026-04-12

### Added
- **Audio looper — Android now records only the cabled instruments**, matching Linux. Previously every active clip recorded the full master mix, so overdubs re-captured their own playback and there was no way to isolate a single instrument. Keyboards, drum generators, and the theremin are supported as cabled sources on Android; stylophone and vocoder are still routed through the master mix.

## [2.12.1] - 2026-04-12

### Added
- **Audio looper — CC assign button**. The audio looper slot now exposes its own CC mapping button in the header, with "Loop Button" (arm/record/play/overdub cycle) and "Stop" as assignable targets.

### Fixed
- **Rack modules stayed silent until scrolled into view**. Audio-critical setup — session registration, native DSP allocation, Android audio bus wiring — used to run only when a slot widget became visible, so a CC-mapped "start" action aimed at an off-screen module would launch the transport but produce silence. All module types now initialise as soon as the project loads, regardless of scroll position: drum generators, MIDI looper, audio looper, GFPA audio effects, stylophone and theremin.

## [2.12.0] - 2026-04-11

### Added
- **Audio Looper (PCM)**. New rack module that records and loops stereo audio in real time with bar-sync, overdub, and reverse. Cable any instrument (or VST3 plugin) into its audio inputs, press the loop button, and the loop follows the transport. Only cabled sources are recorded — no metronome or unwanted bleed. Single-button workflow mirrors the MIDI looper: idle → arm → record → play → overdub → play.
- **Bar-synced recording**. In bar-sync mode, recording starts exactly on the next downbeat and the loop is padded to the next bar boundary on stop, so every loop is whole-bar aligned. A free-form mode is available per clip for non-quantised recording.
- **Waveform preview** on the looper card with playback head and recording progress.
- **Loops persist with the project**. Audio is saved as sidecar WAV files next to the project and restored on reopen.
- **CC mapping** for the loop button and stop actions.
- **Vocoder can now be recorded into the looper or processed by a GFPA effect** on Linux/macOS.
- **Drum bleed into keyboard captures eliminated**. Percussion (channel 10) now runs on its own dedicated synth slot so metronome clicks no longer contaminate the looper when a keyboard is cabled in.

## [2.11.0] - 2026-04-08

### Added
- **USB audio device routing on Android**. Synth output (keyboards, theremin, stylophone, vocoder) can now be directed to a specific USB audio device from the output selector. When a selected device is unplugged mid-session, playback falls back to the system default and a notification is shown. Requires Android 9 or later.
- **USB audio debug screen**. New screen under Preferences listing every audio device the Android system reports — useful for diagnosing multi-USB routing issues on unusual hardware.
- **Channel-swap macro**. A hardware CC can now be mapped to swap two instrument slots' MIDI channels, optionally taking their entire signal chain along (audio cables, Jam Mode references, CC mappings). Handy for live switching between a keyboard and a pad sound on the same controller.
- **Per-project CC mappings**. CC assignments are now saved inside the project file instead of globally. Switching projects switches the entire control surface configuration.
- **Multiple mappings per CC number**. A single knob can now control several targets at once, with six target kinds available (GM CC, system action, slot parameter, channel swap, transport, global).
- **Linux packaging**. The release workflow now produces `.rpm` (Fedora), Arch/Manjaro and Flatpak bundles alongside the existing `.deb` and `.zip`.

### Fixed
- **Debian package was missing runtime dependencies**. The `.deb` now correctly declares its dependencies against the Debian/Ubuntu package names.
- **CC mappings were lost on app restart**. Mappings were never actually read back from the project file at startup.
- **CC preferences crashed when selecting the Looper category**.
- **Android — first GF Keyboard slot was silent after startup** due to a race creating duplicate synth instances during project load.

## [2.10.0] - 2026-04-06

### Added
- **PipeWire / JACK audio backend on Linux**. GrooveForge now registers as a proper JACK client with named stereo output ports, connects automatically to the system output, and works on both PipeWire and native JACK2. Target audio latency drops from around 50 ms to under 10 ms.
- **Inter-application audio routing on Linux**. GrooveForge's audio can now be wired to and from other Linux audio applications (Ardour, Bitwig, Carla) through the standard JACK graph, visible in Helvum, qjackctl, or Carla's patchbay.
- **Looper — per-track volume slider**. Each track in the looper now has its own volume control alongside mute and solo.
- **Looper — CC assignment**. The looper slot now has its own CC assign button with learn mode, supporting record/play, play/pause, stop, clear, and overdub as assignable targets. Hardware CC messages cabled to the looper are routed without any extra wiring in the rack.

### Fixed
- **GF Keyboard — second keyboard's instrument was not restored on restart**. The second keyboard always came back as piano even when the saved project said otherwise.
- **Web / WASM build was broken** by the second-keyboard fix.

## [2.9.0] - 2026-03-25

### Added
- **Drum Track Generator**. New rack module that generates transport-synced drum grooves with humanization (velocity jitter, microtiming, ghost notes), swing, and structured fills and breaks. Shares the transport clock with the looper and metronome.
- **`.gfdrum` pattern format**. A readable YAML format for authoring drum patterns with step grids, per-instrument velocity and timing configuration, and support for both looping patterns and bar-by-bar sequences. Users can write their own patterns and load them into the generator.
- **Ten bundled patterns**: Classic Rock, Jazz Swing, Bossa Nova, Tight Funk, Irish Jig, Breton An Dro, Scottish Reel, Batucada, Military March, and Jazz Half-Time Shuffle. All ten were reworked from musical research for authenticity: Bonham kick hemiola on Classic Rock, authentic spang-a-lang ride on Jazz Swing, four-bar clave variation on Bossa Nova, five variations on Tight Funk (Funky Drummer, Cissy Strut, Sly Stone, synco kick, lighter), bodhrán stroke model on Irish Jig, double-kick signature on Breton An Dro, eighth-note hi-hat and backbeat on Scottish Reel, a five-voice ensemble with agogô, tamborim chamada and repique call on Batucada.
- **Drum Generator — time signature auto-sync**. Loading a drum pattern while the transport is stopped now sets the time signature to match the pattern (6/8 for Bossa Nova, 4/4 for Rock, and so on) so the metronome and bar counter stay in sync with the feel.
- **Drum Generator — parameter autosave**. Swing, humanization, soundfont, pattern selection, count-in type and fill frequency are now saved with the project.
- **GitHub Pages documentation site**. Static marketing and handbook published at the project's site root, including a getting-started guide, module walkthroughs, MIDI FX and VST3 documentation, and guides for the `.gfdrum` and `.gfpd` formats. French mirror at `/fr/` with full EN/FR language switch.
- **Flutter WASM demo** moved under `/demo/`.

### Fixed
- **Web / WASM — drum notes sounded like piano**. The browser audio bridge ignored the drum bank and always used melodic samples, so the drum generator and GM percussion both played piano notes. Drums now use a proper TR-808 kit in the browser.

## [2.8.1] - 2026-03-24

### Added
- **MIDI FX bypass toggle**: power button in every MIDI FX slot header. When off, the plugin is fully skipped — no events pass through it, arpeggiators stop.
- **MIDI CC assignment for bypass**: MIDI remote icon next to the bypass button; move any hardware knob/button to bind its CC. Assigned CC shown as a chip; removable from the same dialog.

### Fixed
- **MIDI FX bypass inconsistency**: toggling a MIDI FX plugin off correctly stopped the effect for hardware MIDI controllers, but on-screen GF keyboard and Vocoder notes still passed through the bypassed effect. Both paths now share the same bypass check.
- **MIDI FX not applied to hardware MIDI controller**: cable-connected MIDI FX (Harmonizer, Transposer, …) were silently bypassed for hardware controllers; only the explicit `targetSlotIds` path was checked.
- **Chord latency with hardware MIDI controller**: three root causes eliminated — Note events no longer trigger `CcMappingService` widget rebuilds; chord detection deferred past pending MIDI bytes; audio call now fires before any `ValueNotifier` update (previously a synchronous piano-key rebuild was inserted between each note of a chord). Auto-scroll debounced (60 ms) to prevent CC burst animations.
- **Android chord latency**: `playNote`/`stopNote`/`controlChange`/`pitchBend` previously ran on the Android main thread, sharing it with the Choreographer vsync — a frame render could delay a chord note by 10–20 ms. All real-time audio JNI calls now run on a dedicated `MAX_PRIORITY` thread (`GrooveForge-Audio`).
- **Android gain**: default FluidSynth master gain lowered from `5.0` to `3.0` (matching Linux) to prevent saturation; gain is now correctly applied to every new FluidSynth instance (previously the gain listener fired before any synth existed, so new instances silently inherited FluidSynth's internal default).
- **Patch view — cables invisible when endpoint scrolled off-screen**: switched to a non-virtualizing scroll view so all jack `GlobalKey`s remain mounted.
- **Patch view — edge auto-scroll during cable drag**: dragging near the top or bottom edge now scrolls the rack; cables and the live drag line repaint correctly during scroll.
- **Patch view — jack layout on phones**: jack sections now stack vertically (< 480 dp) instead of overflowing horizontally.
- **Transport bar on narrow phones** (< 500 dp): compact single-row layout — left cluster (LED / play / BPM) and right cluster (TAP / time sig / metronome).
- **Audio settings bar**: device dropdowns no longer overflow — wrapped in `Expanded` to share remaining width after the knobs.

### Architecture
- **MIDI hot-path — zero allocation per note**: per-channel routing cache (`_routingCache`) pre-classifies VST3, MIDI-only, and synth slots; `_looperTargets` / `_looperPlaybackTargets` replace `connectionsFrom()` scans; `AudioGraph.hasMidiOutTo()` probes connections without allocating a `List`; `_cachedTransport` computed once per transport change; all service references cached as fields in `_RackScreenState`, eliminating `context.read<T>()` traversals from the MIDI callback. When no MIDI FX slots exist the entire FX pipeline is bypassed without any allocation.

## [2.8.0] - 2026-03-24

### Added
- **MIDI FX plugin system** (`type: midi_fx` in `.gfpd`): pure-Dart MIDI processing chain — `GFMidiNode` / `GFMidiGraph` / `GFMidiNodeRegistry` — parallel to the audio DSP node system. Plugins connect to instrument slots via MIDI OUT → MIDI FX MIDI IN patch cables in the back-panel view. Six built-in node types ship with this release: `transpose`, `harmonize`, `chord_expand`, `arpeggiate`, `velocity_curve`, `gate`.
- **Harmonizer** (`com.grooveforge.harmonizer`): adds up to two harmony voices above every note. Intervals configurable 0–24 semitones; Scale Lock snaps voices to the active Jam Mode scale.
- **Chord Expand** (`com.grooveforge.chord`): expands each note into a full chord voicing. 11 chord qualities (Major through Dim7); three spread modes — Close (within one octave), Open (drop-2 style), Wide (all tones +1 octave); Scale Lock.
- **Arpeggiator** (`com.grooveforge.arpeggiator`): replaces held notes with a rhythmic sequence. 6 patterns (Up / Down / UpDown / DownUp / AsPlayed / Random), 9 divisions (1/4 → 1/32T), gate 10–100 %, 1–3 octaves. Wall-clock timing — plays independently of transport state.
- **Transposer** (`com.grooveforge.transposer`): shifts all notes ±24 semitones. Virtual piano viewport does not scroll to the transposed pitch — only physically pressed keys trigger scroll (`_pointerNote` logic).
- **Velocity Curve** (`com.grooveforge.velocity_curve`): remaps note-on velocities. Three modes — Power (exponent 0.25–4.0 via one Amount knob; centre = linear), Sigmoid (S-curve centred at velocity 64, steepness 4–20), Fixed (constant output velocity 1–127). Note-offs and non-note events pass through unchanged.
- **Gate** (`com.grooveforge.gate`): filters notes outside a velocity window (Min/Max Vel 0–127) and/or a pitch range (Min/Max Note 0–127). Suppressed note-ons are tracked so matching note-offs are also suppressed — no stuck notes even when parameters change while notes are held.
- **Vocoder MIDI OUT jack**: the Vocoder back panel now exposes a MIDI OUT jack so any MIDI FX plugin can be wired to it in patch view. The vocoder's on-screen piano was already routing through `_applyMidiChain()` — the jack was the only missing piece.
- **Responsive plugin UI groups** (Phase 10): `.gfpd` `ui:` block gains an optional `groups:` key — controls are organised into labelled sections. On screens ≥ 600 px all groups display side-by-side; on narrow phones each group collapses to a tappable `ExpansionTile`. All 12 bundled `.gfpd` files (6 audio effects + 6 MIDI FX) updated with logical groupings.

### Fixed
- **Arpeggiator: three extra step divisions** — Division selector now offers 9 options including 1/64, 1/16T, and 1/32T (at 120 BPM: 31 ms, 83 ms, and 42 ms per step respectively).
- **Arpeggiator: virtual piano no longer scrolls to arp step notes** — `didUpdateWidget` auto-scroll now follows only keys the user is physically pressing (`_pointerNote`). Arp steps cycling through octaves no longer steal the viewport mid-performance.
- **Arpeggiator: keys visually stuck after glissando** — two root causes fixed: (1) `_arpNoteOns` sentinel left unconsumed after inline `_fireStep` in `_handleUserNoteOn`, causing a return-stroke press to be misidentified as an arp event and the eventual note-off to be dropped; (2) `_onNotePressed` forwarded all events from `_applyMidiChain` to `engine.playNote`, including tick-injected gate note-offs that added stale pitches to `activeNotes`.
- **MIDI FX active even when slot is scrolled off-screen** — all MIDI FX slots are now initialised eagerly by `RackState` at project load, independently of widget rendering. Previously a slot scrolled out of the lazy list was never mounted and notes bypassed its MIDI FX chain entirely.
- **All bundled audio effects now have responsive layouts** — the six `.gfpd` effect descriptors (Reverb, Delay, Wah, EQ, Compressor, Chorus) now declare `groups:` sections, enabling the collapsible/column responsive layout on all screen sizes.

### Architecture
- `GFMidiDescriptorPlugin` implements `GFMidiFxPlugin` via an internal `GFMidiGraph`, exactly mirroring how `GFDescriptorPlugin` wraps a `GFDspGraph`.
- `RackState._midiFxTicker`: 10 ms `Timer.periodic` drives time-based nodes (arpeggiator) on all instrument channels even with no incoming events — enables sustained arpeggios when holding a chord.
- `RackState._initMidiFxPlugin`: eagerly initialises every MIDI FX slot at `loadFromJson` / `addPlugin` time; `midiFxInstanceForSlot` exposes the live instance to `_applyMidiChain`.
- `GateNode` extended with `maxVelocity`, `minPitch`, `maxPitch` parameters; backward-compatible (defaults keep the gate fully open).

## [2.7.0] - 2026-03-22

### Added
- **Native GFPA DSP effects** (Android, Linux, macOS): six built-in effects — Auto-Wah, Plate Reverb, Ping-Pong Delay, 4-Band EQ, Compressor, Chorus/Flanger — run as allocation-free native C++ DSP on the real-time audio thread. Multi-effect chains and routing to Theremin/Stylophone are supported on all platforms.
- **`.gfpd` Plugin Descriptor Format**: declarative YAML format to author GFPA plugins without writing Dart code — metadata, DSP signal graph, automatable parameters, and UI layout. Six first-party effects bundled as `.gfpd` assets.
- **GFPA plugin UI controls**: GFSlider (fader), GFVuMeter (20-segment stereo VU meter with peak hold), GFToggleButton (LED stomp-box toggle), GFOptionSelector (segmented selector for discrete parameters).
- **GF Keyboard on macOS via FluidSynth**: replaces the previous `flutter_midi_pro` fallback; GFPA effects and MIDI playback now work identically on Linux and macOS.
- **`HOW_TO_CREATE_A_PLUGIN.md`**: comprehensive authoring guide for `.gfpd` plugins.
- **Auto-rebuild of native C/C++ libraries on macOS**: added `scripts/build_native_macos.sh` and a pre-build Xcode Run Script phase so that `libaudio_input.dylib` and `libdart_vst_host.dylib` are rebuilt automatically (incrementally via CMake) every time `flutter run` or Xcode builds the Runner target. No manual `cmake && make` step required after editing native sources.

### Fixed
- **Autosave crash on Linux** (ENOENT on rename): rapid knob changes triggered concurrent writes to the same `.tmp` file. Debounced with a 500 ms timer.
- **GF Keyboard silent when no VST3 plugin is in the rack (Linux)**: the ALSA render thread now starts unconditionally when the VST3 host is supported.
- **"Sustain pedal always held" sound on macOS**: FluidSynth 2.5.3 (Homebrew) ignored `synth.reverb.active=0`; added runtime `fluid_synth_reverb_on` / `fluid_synth_chorus_on` disable calls after synth creation.
- **Second GF Keyboard significantly quieter than first**: lazily-created keyboard slots now inherit the app gain instead of FluidSynth's factory default (0.2 → 3.0).
- **Keyboard config dialog**: aftertouch/pressure CC description and dropdown now stack vertically instead of being squeezed side-by-side.
- **macOS CI build**: `libaudio_input.dylib` is rebuilt from source and bundled with all transitive FluidSynth Homebrew dependencies via `dylibbundler`.

### Changed
- **Virtual Piano slot removed**: superseded by **GF Keyboard** with soundfont set to *None (MIDI only)*. Existing projects migrate automatically on load.

## [2.6.0] - 2026-03-19

### Added
- **VST3 Effect Plugin Support**: `Vst3PluginType` enum (instrument / effect / analyzer) stored in the model and persisted in `.gf` files. "Add Plugin" sheet now shows separate tiles for VST3 Instrument and VST3 Effect.
- `Vst3EffectSlotUI`: dedicated rack slot body for effect plugins — purple accent, auto-detected effect-type chip (Reverb / Compressor / EQ / Delay / Modulation / Distortion / Dynamics), full knob grid with search, sub-group detection, and pagination identical to the instrument UI.
- **FX Inserts**: collapsible "FX ▸ (N)" chip at the bottom of every VST3 instrument slot. Lists VST3 effect slots whose audio inputs are wired to this instrument's outputs. The + button browses for an effect, adds it as a first-class rack slot, and auto-wires `audioOutL/R → audioInL/R` in the audio graph.
- Effect and analyzer VST3 back panels now expose `AUDIO IN L/R + AUDIO OUT L/R + SEND + RETURN` jacks instead of `MIDI IN + audio` jacks.
- Effect VST3 slots no longer show a MIDI channel badge, a virtual piano, or the note-activity glow.

### Fixed
- **GF Keyboard audio routing not restored on project load**: On startup, `syncAudioRouting` was called while `VstHost` was still uninitialised (`_host == null`), so it returned early and never wired keyboard audio through saved VST3 effect connections. A second `syncAudioRouting` call is now made in `SplashScreen` after all VST3 plugins have been loaded and the ALSA thread has started, restoring the full routing table correctly.
- **VST3 editor crash on XWayland (GLX BadAccess)**: JUCE-based VST3 plugins (e.g. Dragonfly Hall Reverb) crashed the entire app when opening their native editor under a Wayland session. The default Xlib fatal error handler called `exit()` when `glXMakeCurrent` returned `BadAccess` because Flutter's render thread already owned the GLX context. A non-fatal `XSetErrorHandler` is now installed around `createView()` + `attached()` in `dart_vst_host_editor_linux.cpp`; if a GLX error is caught, the editor open is aborted cleanly and a snackbar guides the user to relaunch with `LIBGL_ALWAYS_SOFTWARE=1` or in a pure X11 session.
- **VST3 effect parameters section collapsed by default**: The parameters accordion in both instrument and effect VST3 rack slots now starts collapsed, reducing visual clutter on first load.

### Architecture
- **Theremin / Stylophone → VST3 effect audio routing**: Built-in instruments (Theremin, Stylophone) can now feed audio into VST3 effect plugins via the audio graph. Routing is implemented through three coordinated layers: (1) `native_audio/audio_input.c` exposes `theremin_render_block()` / `stylophone_render_block()` C functions and a capture-mode flag that silences the miniaudio direct-to-ALSA output when a route is active; (2) `dart_vst_host_alsa.cpp` adds an external-render registry (`dvh_set_external_render` / `dvh_clear_external_render`) so the ALSA audio loop calls the render function as the plugin's stereo input each block; (3) `VstHostService.syncAudioRouting` detects non-VST3 → VST3 connections in the `AudioGraph`, registers the correct render function, and toggles capture mode accordingly.
- **GF Keyboard → VST3 effect audio routing**: Replaced the FluidSynth subprocess (`/usr/bin/fluidsynth -a alsa`) on Linux with libfluidsynth linked directly into `libaudio_input.so`. FluidSynth now runs in "no audio driver" mode and is rendered manually via `keyboard_render_block()`. A new master-mix render slot in the dart_vst_host ALSA loop (`dvh_add_master_render` / `dvh_remove_master_render`) lets keyboard audio play normally through the ALSA thread when not routed into a VST3 effect, and routes it through the effect's input when connected. All MIDI commands (note on/off, program select, pitch bend, CC, gain) are now dispatched via FFI instead of stdin pipes.

## [2.5.8] - 2026-03-17

### Fixed
- **Save As (Android & web)**: "Save As…" in the project menu did nothing on Android and web. On web, `FilePicker.platform.saveFile` requires `bytes` and returns `null` after triggering a download; on Android/iOS the plugin also requires `bytes`. The project is now serialized to JSON bytes and passed to `saveFile` on all platforms. On web, the empty-string result is treated as success (download started); on mobile and desktop the plugin writes the file and returns the path. The UI shows "Project saved" in all cases.

### Added
- Static HTML pages for `/features` and `/privacy` routes under `web/features/index.html` and `web/privacy/index.html`, restoring these pages on GitHub Pages after the Flutter web deployment replaced the previous static site.

## [2.5.7] - 2026-03-17

### Fixed
- **Rack keyboard rebuild storm**: Notes on any MIDI channel were triggering a full rebuild of every keyboard slot in the rack (O(N×16) repaints per keypress). The outer `ListenableBuilder` in `_RackSlotPiano` and `GrooveForgeKeyboardSlotUI` was unconditionally merging all 16 channels' `activeNotes` and `lastChord` notifiers, regardless of whether the slot is a GFPA Jam follower. Replaced with a three-layer architecture: layer 1 listens to configuration only, layer 2 (new `_PianoBody` / `_GfkFollowerBody` widgets) subscribes to exactly one master-channel notifier for followers only, and layer 3 (`ValueListenableBuilder<Set<int>>`) handles own-channel note highlighting. Non-follower slots now subscribe to zero cross-channel notifiers, reducing note-on rebuild work from O(N) to O(1) per keypress.

### Added
- **Web target**: GrooveForge now builds and runs as a Flutter web app deployable to GitHub Pages.
- **Web audio (GF Keyboard)**: SF2 soundfont playback on web via a SpessaSynth JavaScript bridge (`web/js/grooveforge_audio.js`). The bridge is loaded as a `<script type="module">` in `web/index.html` and exposed as `window.grooveForgeAudio`. A new `FlutterMidiProWeb` Dart class (using `dart:js_interop` extension types) delegates all MIDI calls to this bridge.
- **Web audio (Stylophone & Theremin)**: Oscillator synthesis on web via the Web Audio API, exposed as `window.grooveForgeOscillator`. Waveform, vibrato, portamento, and amplitude behaviour match the native C implementation.
- **GitHub Actions workflow** (`.github/workflows/web_deploy.yml`): Automatically builds the Flutter web release and deploys to GitHub Pages (`gh-pages` branch) on every push to `main`.

### Architecture
- `lib/services/audio_input_ffi.dart` converted to a conditional re-export: native platforms use `audio_input_ffi_native.dart` (unchanged FFI code); web uses `audio_input_ffi_stub.dart` (JS interop bridge, all Vocoder methods are no-ops).
- `lib/services/vst_host_service.dart` conditional export condition changed from `dart.library.io` to `dart.library.js_interop` — `dart:io` is partially available on Flutter web 3.x, so the old condition was incorrectly selecting the desktop (FFI-heavy) implementation on web.
- `lib/services/rack_state.dart` import changed from the concrete `vst_host_service_desktop.dart` to the conditional re-export `vst_host_service.dart`, ensuring the FFI-free stub is used on web.
- `lib/services/vst_host_service_stub.dart` extended with a `syncAudioRouting` no-op to match the desktop interface.
- `kIsWeb` guards added in `audio_engine.dart`, `midi_service.dart`, and `project_service.dart` to skip all `dart:io` file/directory operations on web.
- `packages/flutter_midi_pro`: SDK constraint raised to `>=3.3.0` (extension types), `flutter_web_plugins` dependency added, web plugin registration (`FlutterMidiProWeb`) added to `pubspec.yaml`. `loadSoundfontAsset` skips temp-file I/O on web and passes the asset path directly to the JS bridge.
- `packages/flutter_midi_pro/analysis_options.yaml` updated to exclude `flutter_midi_pro_web.dart` from non-web analysis (the file uses `dart:js_interop` extension types that are only valid in a web compilation context).

## [2.5.6] - 2026-03-16

### Fixed
- **MacOS crash on startup**: Rebuilt the precompiled macOS `libaudio_input.dylib` to include the `VocoderPitchBend` and `VocoderControlChange` C FFI symbols, preventing a `symbol not found` crash on launch.
- **MacOS crash when adding modules**: Fixed missing `dvh_set_processing_order` symbol in `libdart_vst_host.dylib` by including missing native source files in the macOS build configuration and rebuilding the library. This restores VST3 routing functionality on macOS.
- **MacOS camera permission error**: Fixed a `MissingPluginException` for `permission_handler` on macOS by implementing a native camera permission request directly in `ThereminCameraPlugin.swift` and bypassing the failing plugin on this platform.

## [2.5.5] - 2026-03-16
- **Vocoder keyboard config**: the Vocoder slot now exposes the same ⊞ tune button as the GF Keyboard and Virtual Piano slots — tap it to override the number of visible keys and key height for that slot independently of the global preference.
- **Vocoder Natural mode redesigned as autotune**: the former Natural waveform used the vocoder filterbank and sounded robotic. It is now a PSOLA (Pitch-Synchronous Overlap-Add) pitch shifter that reads raw mic audio, detects the source pitch via ACF, and retimes grains to the target MIDI note frequency — bypassing the filterbank entirely so the voice timbre is preserved.

## [2.5.4] - 2026-03-15

### Added
- **Theremin & Stylophone**: two new GFPA instrument plugins. The Theremin is a large touch pad (vertical = pitch, horizontal = volume) with a native C sine oscillator — portamento (τ ≈ 42 ms), 6.5 Hz vibrato LFO (0–100 %), adjustable base note and range. The Stylophone is a monophonic 25-key chromatic strip keyboard with four waveforms (SQR/SAW/SIN/TRI), click-free legato, and octave shift ±2.
- **Theremin CAM mode** (Android / iOS / macOS): hand proximity via camera autofocus controls pitch. Falls back to brightness/contrast analysis on fixed-focus cameras (no error on webcams). Live semi-transparent camera preview displayed behind the orb at ≈ 10 fps.
- **Stylophone VIB button**: toggles a 5.5 Hz ±0.5-semitone LFO for a vintage tape-wobble effect. State persists.
- **MIDI OUT jack** on both instruments (rack rear view): connect to a GF Keyboard, VST3, or Looper slot. The Theremin sends note-on/off on semitone crossings; the Stylophone on each key press/release.
- **MUTE toggle** on both instruments: silences the built-in synthesiser while MIDI OUT keeps flowing — use them as expressive MIDI controllers without double-triggering sound.
- **Theremin pad height**: four sizes (S/M/L/XL) via a new HEIGHT control in the sidebar. Persists in the project file.
- **Camera preview mirror**: CAM overlay now shows a selfie-mirrored image; rotation correctly accounts for device orientation (Android). EMA smoothing lag reduced from ~400 ms to ~67 ms.
- **Theremin pad scroll lock**: touching the pad no longer accidentally scrolls the rack.

## [2.5.3] - 2026-03-14

### Added
- Per-slot keyboard configuration modal: tap the tune icon (⊞) just before the MIDI channel badge on any Keyboard or Virtual Piano slot to open the config dialog.
- Settings available per slot: number of visible keys (overrides the global default), key height (Compact / Normal / Large / Extra Large), vertical and horizontal swipe gesture actions, and aftertouch destination CC.
- Key height options map to explicit pixel values (110 / 150 / 175 / 200 px), making the piano usable on phones without changing the global layout.
- Per-slot config is saved in the project `.gf` file and fully backward-compatible (old projects load without changes).
- Preferences screen labels for key count, gesture actions, and aftertouch CC now indicate they are global defaults overridable per slot.

## [2.5.2] - 2026-03-14

### Fixed
- **UI text contrast and readability** — increased font sizes and opacity across the Jam Mode rack, MIDI Looper rack, and rack rear view (patch panel) to improve legibility on dark backgrounds:
  - **Rear view**: section labels (MIDI / AUDIO / DATA) raised from 9 px to 10 px and from near-invisible grey to visible blue-grey; port labels (MIDI IN, AUDIO OUT L, etc.) raised from 8 px to 10 px; display name and [FRONT] button brightened.
  - **Looper**: "IDLE" state badge no longer nearly invisible (white24 → white54); transport button inactive icons brightened; track labels 10 → 11 px; chord bar cells, M/R toggles, speed chips, and Q chip all raised from 9 px to 10 px with higher contrast inactive colours; delete and pin toggle icons/text brightened.
  - **Jam Mode**: ON/OFF LED label 8 → 10 px; MASTER and TARGETS section labels 8 → 10 px; SCALE TYPE hint 7 → 9 px; DETECT/SYNC section labels 7 → 9 px; sync chip and BPM chip unselected text raised from white30/white38 to white54/white60; BPM chip text 9 → 11 px; dropdown placeholder colours brightened; pin toggle brightened.

## [2.5.1] - 2026-03-14

### Added
- **Audio Settings Bar** — a collapsible strip below the transport bar exposes the most-used audio controls inline: FluidSynth output-gain knob (Linux), mic-sensitivity knob, mic-device dropdown, and output-device dropdown (Android). A chevron icon on the left of the transport bar shows/hides the strip (and any future supplementary bars added below it) with an animated slide transition. Settings remain in sync with the Preferences screen.
- **Configurable FluidSynth gain** — the output gain for the built-in FluidSynth engine is now user-adjustable (range 0–10) and persisted across sessions. The Linux default is lowered from 5.0 to 3.0 to match typical VST output levels; the saved value is applied both at startup (via the `-g` flag) and live via FluidSynth's `gain` stdin command.
- **Global MIDI CC bindings for Looper** — five new system action codes (1009-1013) can be mapped to any hardware CC knob/button in the CC Preferences screen: Record/Stop Rec, Play/Pause, Overdub, Stop, and Clear All. When triggered, the action is dispatched to the single active MIDI Looper slot.
- **Global CC for channel mute/unmute (1014)** — a new system action code lets a single hardware CC toggle the mute state of any set of MIDI channels simultaneously. In the CC Preferences dialog, selecting the "Mute / Unmute Channels" action reveals a channel-selection checklist (Ch 1–16); the chosen channels are persisted with the mapping. This is useful for, e.g., silencing the vocoder channel while keeping a backing instrument playing without unplugging cables.
- **Single-instance enforcement for Jam Mode and MIDI Looper** — the "Add Plugin" sheet now checks for an existing Jam Mode or Looper before inserting a new one. If one is already present, the sheet closes and a SnackBar explains that only one instance is allowed. This prevents incoherent multi-looper setups and simplifies CC mapping.
- **Record-stop quantization (6.7)** — each looper track now has an individual quantize setting (off / 1/4 / 1/8 / 1/16 / 1/32). When set, all recorded event beat-offsets are snapped to the nearest grid line the moment the user presses stop. A minimum one-grid-step gap between paired note-on and note-off is enforced to prevent zero-duration notes. The setting is stored in `LoopTrack.quantize`, persisted in `.gf` project files, and defaults to `off`.
- **Quantize chip in transport strip** — a compact "Q:…" chip (amber, cycles on tap) has been added to the transport strip next to CLEAR, at the slot level. Set it before recording; the grid applies to every subsequent recording pass (first-pass and overdubs).

### Fixed
- **Jam Mode and Looper rack headers incorrectly highlighted / never highlighted** — Jam Mode and Looper slots have no MIDI channel (`midiChannel == 0`), mapping to channel index 0 — the same as any instrument on MIDI channel 1. Pressing a key on an unconnected Virtual Piano updated `channels[0].activeNotes`, causing both racks to flash blue even without a cable connection, while they never lit up for their own activity. Fixed by routing each plugin type to its own reactive listener: Looper glows when `LooperSession.isPlayingActive` is true (actively sending MIDI to connected slots), Jam Mode glows only when enabled AND the master channel is actively sending input matching the Detect setting (bass-note mode: at least one key held; chord mode: a chord recognised), and instrument slots continue to glow on `channelState.activeNotes`.
- **Pitch bend / CC not forwarded through VP → instrument cable (external MIDI)** — external MIDI pitch-bend (0xE0), control-change (0xB0), and channel-pressure (0xD0) messages received on a Virtual Piano slot's channel are now forwarded through its MIDI OUT cable to every connected downstream slot. Previously only Note On/Off were relayed; expression messages were silently dropped.
- **Pitch bend / CC not forwarded through VP → instrument cable (on-screen piano)** — sliding a finger on the Virtual Piano widget (pitch bend, vibrato, any CC gesture) now also forwards through the VP's MIDI OUT cable to connected slots. Previously these gestures called `AudioEngine` directly on the VP's own channel, bypassing cable routing entirely.
- **Pitch bend inoperative on the Vocoder** — the Vocoder carrier oscillator now responds to MIDI pitch bend. A new `VocoderPitchBend` C FFI function updates a `g_pitchBendFactor` multiplier applied in `renderOscillator()` across all four waveform modes (Saw, Square, Choral, Natural/PSOLA). Bend range is ±2 semitones (VST convention).
- **Vibrato (CC#1 / mod wheel) inoperative on the Vocoder** — added a 5.5 Hz LFO to the vocoder carrier oscillator driven by CC#1 (modulation wheel). Depth 0 = no vibrato; depth 127 = ±1 semitone modulation. A new `VocoderControlChange` C FFI function and `g_vibratoDepth` global control the depth; `g_effectivePitchFactor` now combines both pitch bend and vibrato for a single multiply in `renderOscillator`.
- **Pitch bend / CC not sent to VST3 plugins via cable** — `VstHostService` now exposes `pitchBend()` and `controlChange()` methods so that expression messages arriving via VP cable routing reach VST3 instrument plugins (effective once the native `dart_vst_host` binding is added).
- **Soundfont volume too low** — FluidSynth's built-in default gain (0.2) produced ~0.1 amplitude, far quieter than typical VST output. Raised to 5.0 on both Linux (CLI `-g 5` flag) and Android (`synth.gain` in native-lib.cpp), bringing soundfonts in line with the rest of the audio graph.
- **"Pin below transport" Jam Mode shortcut** — the pin toggle in the Jam Mode rack slot now works as intended. Pinning a Jam Mode slot inserts a compact one-liner strip (slot name · ON/OFF LED · live scale LCD) directly below the transport bar for quick control without scrolling. Pin state is persisted in `.gf` project files.
- **"Pin below transport" looper shortcut** — the pin toggle in the looper rack slot now works as intended. Pinning a looper inserts a compact one-liner control strip (slot name · LOOP · STOP · CLEAR · Q chip · state LCD) directly below the transport bar so the user can control the looper from anywhere without scrolling to its rack slot.

## [2.5.0] - 2026-03-13

### Added
- **MIDI Looper (Phase 7.1–7.4)** — new multi-track MIDI looper rack slot (`LooperPluginInstance`) with MIDI IN / MIDI OUT jacks in the patch view. Record MIDI from any connected source, loop it back to instrument slots, and overdub additional layers in parallel.
- **LooperEngine service** — beat-accurate 10 ms playback engine with bar-quantised loop lengths, smart downbeat sync, per-track mute/reverse/half-speed/double-speed modifiers, and per-bar chord detection via `ChordDetector`. State machine: idle → armed → recording → playing → overdubbing.
- **LoopTrack model** — serialisable MIDI event timeline with beat-offset timestamps, speed modifiers, reverse flag, mute state, and a per-bar chord grid (`Map<int, String?>`).
- **Looper front-panel UI** — hardware-style slot panel with REC / PLAY / OVERDUB (amber layers icon) / STOP / CLEAR transport buttons; state LCD badge; per-track chord grid (horizontally scrollable bar cells); mute (M), reverse (R), and speed (½× / 1× / 2×) per-track controls; pin-below-transport toggle.
- **Overdub** — dedicated OD button (amber, layers icon) enabled only while a loop is playing. Pressing it starts a new overdub layer; pressing again stops the overdub pass and resumes clean playback. REC button is disabled during play to prevent accidental first-pass overwrite.
- **Looper persistence** — recorded tracks and chord grids are saved in `.gf` project files under `"looperSessions"` and restored on project open/autosave reload.
- **Hardware CC assignment** — bind any CC to looper actions (toggle-record, toggle-play, stop, clear) per slot.
- **Add Plugin sheet** — "MIDI Looper" tile added (green loop icon).
- 20 new localised strings for the looper UI (EN + FR).

### Fixed
- **Linux audio silence after looper repeat** — FluidSynth stdout/stderr were never drained, causing the OS pipe buffer (~64 KB) to fill up after prolonged looper playback. Once full, FluidSynth blocked on its own output writes, stopped reading from stdin, and all note-on/note-off commands silently dropped — producing stuck held notes followed by total silence from all sources (looper, MIDI keyboard, on-screen piano). Fixed by draining both streams immediately after `Process.start` and adding the `-q` (quiet) flag to reduce FluidSynth's output volume.
- **Save As… crash** — `ProjectService` was registered as `Provider` instead of `ChangeNotifierProvider`, causing an unhandled exception when `context.read<ProjectService>()` was called from `rack_screen.dart`. Fixed by changing to `ChangeNotifierProvider`.
- **Splash screen ProjectService isolation** — splash screen now uses the shared `Provider`-registered `ProjectService` instance (via `context.read`) instead of creating a local instance, so autosave path and project state are consistent between screens.
- **Looper not recording from GFK on-screen keys** — on-screen piano key presses for `GrooveForgeKeyboardPlugin` (and other non-VP, non-VST3 slots) now also feed any looper connected via a MIDI OUT cable in the patch view. Previously only `VirtualPianoPlugin` slots dispatched through cables; GFK called FluidSynth directly and bypassed the looper entirely.
- **Looper not recording from external (hardware) MIDI on GFK channel** — `_routeMidiToVst3Plugins` in `rack_screen.dart` now also looks up GFK slots for the incoming MIDI channel and calls `_feedMidiToLoopers` as a side-effect, so a hardware controller playing on a GFK channel is captured by a connected looper. FluidSynth still plays in parallel (return value unchanged for pure GFK channels).
- **Looper chord grid not refreshing during recording** — `LooperEngine._detectBeatCrossings` now calls `notifyListeners()` when a bar-boundary chord flush occurs, so the chord grid in `LooperSlotUI` updates in real time without waiting for a state-machine transition.
- **Loops lost on app restart** — the autosave callbacks (`rack.onChanged` and `audioGraph.addListener`) are now registered **after** `loadOrInitDefault` completes in `splash_screen.dart`. Previously, `audioGraph.notifyListeners()` fired synchronously during `audioGraph.loadFromJson` — before `looperEngine.loadFromJson` was called — triggering an autosave that captured an empty looper and overwrote the persisted session data.
- **Missed playback events / skipped notes** — looper playback now uses `LooperSession.prevPlaybackBeat` (the actual transport beat at the end of the previous tick) to define the event window. Previously a hardcoded `0.01 × bpm / 60` estimate was used, which silently skipped events whenever the Dart timer fired late (GC pause, heavy UI frame).
- **Stuck notes and progressive chord decay** — notes held past the loop boundary (no note-off recorded) no longer ring indefinitely. `LoopTrack.activePlaybackNotes` tracks which notes are "on" during playback; at wrap-around the looper sends note-offs before the next iteration begins; at stop/pause/transport-stop all held notes are silenced. Eliminates the FluidSynth voice-stealing that caused a 3-note chord to lose one note per loop iteration.

## [2.4.0] - 2026-03-12

### Added
- **Audio Signal Graph** — directed graph model (`AudioGraph` service) connecting rack slots with typed ports: MIDI IN/OUT (yellow), Audio IN/OUT L/R (red/white), Send/Return (orange), and Data chord/scale ports (purple for Jam Mode). Validates port compatibility, prevents duplicate edges, and enforces cycle detection via DFS.
- **"Back of Rack" patch view** — toggle via the cable icon in the app bar. The rack flips to show each slot's back panel with coloured virtual jacks. MIDI/Audio cables are drawn as bezier curves with natural downward sag; data cables (chord/scale routing) are rendered in purple and stay in sync with the Jam Mode dropdowns.
- **Cable interactions** — long-press an output jack to start drawing a cable; compatible input jacks pulse; drop on a valid target to create the connection. Tap a cable to disconnect it via a context menu. Incompatible drops are silently ignored.
- **VirtualPianoPlugin** — a new addable slot type (addable from "Add Plugin") with a real MIDI channel, an on-screen piano keyboard, and MIDI IN / MIDI OUT / Scale IN jacks in the patch view. MIDI OUT is aligned with the same position as other slots. Touch-keyboard notes are forwarded through drawn MIDI cables to connected target slots (VST3 or FluidSynth). Jam Mode's Scale OUT can be wired to its Scale IN jack to enable scale locking for VST instruments.
- **Audio graph persistence** — all MIDI/Audio cable connections are saved and restored in `.gf` project files under the `"audioGraph"` key. Data connections continue to be stored per-plugin in `masterSlotId`/`targetSlotIds`.
- **Slot cleanup** — removing a rack slot automatically disconnects all its MIDI/Audio cables from the graph.
- 20 new localised strings for the patch view UI (EN + FR).
- **User guide "Rack & Cables" tab** — new fifth tab in the in-app user guide covering patch view toggle, jack types, cable drawing, disconnecting, data cable/Jam Mode sync, and the Virtual Piano slot.
- **Cable disconnect badge** — visible ✕ badge drawn at each cable's midpoint with a 48 dp tap zone; `HitTestBehavior.opaque` ensures the badge reliably receives taps.
- **Add Plugin sheet scrollable** — sheet now uses `isScrollControlled: true` and `SingleChildScrollView`, preventing overflow on small or crowded screens.

### Fixed
- **Scale lock on individual key taps** — `VirtualPiano._onDown` now applies `_validTarget` snapping before calling `onNotePressed`, so tapping a single invalid key redirects to the nearest valid pitch class (same behaviour as glissando). The same fix applies to glissando note transitions in `_onMove`: the snapped pitch is stored in `_pointerNote` and forwarded to the callback instead of the raw key under the finger. This matters especially for VP→VST3 cable routing which bypasses the engine's internal snapping.
- **External MIDI through Virtual Piano** — incoming MIDI on a VP's channel is now forwarded through its MIDI OUT cable connections (respecting scale lock/Jam Mode snapping), so a hardware MIDI controller can drive a VST3 instrument via the VP routing chain. Previously, external MIDI on a VP channel fell through to FluidSynth (silent/wrong sound) and never reached the downstream VST.

### Fixed
- **Scale lock on individual key taps** — `VirtualPiano._onDown` now applies `_validTarget` snapping before calling `onNotePressed`, so tapping a single invalid key redirects to the nearest valid pitch class (same behaviour as glissando). The same fix applies to glissando note transitions in `_onMove`: the snapped pitch is stored in `_pointerNote` and forwarded to the callback instead of the raw key under the finger.
- **External MIDI through Virtual Piano** — incoming MIDI on a VP's channel is now forwarded through its MIDI OUT cable connections (respecting scale lock/Jam Mode snapping), so a hardware MIDI controller can drive a VST3 instrument via the VP routing chain. Previously, external MIDI on a VP channel fell through to FluidSynth (silent/wrong sound) and never reached the downstream VST.
- **VST3 pitch off by ~1.5 semitones on Linux** — the ALSA audio state had a hardcoded default sample rate of 44100 Hz while VST3 plug-ins were resumed at 48000 Hz, causing the audio output to play back at the wrong speed. `dvh_start_alsa_thread` now reads `sr` and `maxBlock` from the host configuration so ALSA opens at the same rate the plug-ins use.

### Architecture
- `AudioPortId` enum with colour, direction, family, and compatibility helpers.
- `AudioGraphConnection` model with canonical composite ID (no UUID dependency).
- `PatchDragController` ChangeNotifier for live cable drag state.
- `RackState` now receives `AudioGraph` as a constructor parameter (`ChangeNotifierProxyProvider3`).
- `ProjectService` methods gain an `AudioGraph` parameter; autosave is also triggered on graph mutations.
- `PatchCableOverlay` uses per-midpoint `Positioned` tap zones computed via `addPostFrameCallback` after each paint; no full-screen gesture interceptor.
- `DragCableOverlay` is a `StatefulWidget` with an internal `ListenableBuilder` so it repaints on pointer-move without a parent `Consumer`.
- **Native audio graph execution** — `dart_vst_host` ALSA/CoreAudio loop gains `dvh_set_processing_order` (topological order) and `dvh_route_audio` / `dvh_clear_routes` (signal routing). When a VST3 audio cable is drawn in the patch view, the source plugin's output is fed directly into the destination plugin's audio input; the source is no longer mixed into the master bus. Plugins with no outgoing audio cable continue mixing directly to the master output. Dart-side sync via `VstHostService.syncAudioRouting` is triggered whenever the `AudioGraph` changes or a slot is added/removed.
- `GraphImpl::process()` in `dart_vst_graph` now uses Kahn's topological sort so nodes are always processed in dependency order (sources before effects), replacing the previous naïve index-order traversal.
- `dvh_graph_add_plugin` added to the `dart_vst_graph` C API — wraps an already-loaded `DVH_Plugin` as a non-owning node so external plugin managers can participate in the graph without transferring lifecycle responsibility.

## [2.3.0] - 2026-03-11

### Added
- **Global transport engine**: a new `TransportEngine` service tracks BPM (20–300), time signature, play/stop state, and swing. Changes are propagated live to all loaded VST3 plugins via `dvh_set_transport` → `ProcessContext`, so tempo-synced effects (LFOs, delays, arpeggiators) instantly lock to the app BPM.
- **Transport bar** in the `RackScreen` app bar: inline BPM field (tap to type), **`−` / `+` nudge buttons** (tap ±1 BPM; hold for rapid repeat — 400 ms initial delay then 80 ms intervals), **scroll-wheel on BPM display** (scroll up/down ±1 BPM), **Tap Tempo** button (averages the last 4 taps, rejects outliers), **▶ / ■ Play/Stop** toggle, **time signature selector**, **beat-pulse LED** (flashes amber on every beat, red on downbeat with fade animation), and **audible metronome toggle** (🎵 icon; GM percussion click via FluidSynth / flutter_midi_pro channel 9 — side-stick on downbeat, high-wood-block on other beats).
- **Transport state saved/restored** in `.gf` project files: BPM, time signature, swing, and `metronomeEnabled` are preserved per project. Missing `transport` key in older files defaults to `120 BPM / 4/4 / metronome off`.
- **Jam Mode BPM lock** — fully functional end-to-end: the `Off / 1 beat / ½ bar / 1 bar` sync setting in each Jam Mode slot now gates scale-root changes at beat-window boundaries (wall-clock based, derived from live BPM). Both the piano shading and the note snapping use the same locked pitch-class set — what you see highlighted is exactly what you hear.
- **Walking bass scale persistence**: when the master channel has no active notes (bass note released between steps), the last known bass scale is cached in `_lastBassScalePcs` so follower channels continue snapping correctly across note transitions.
- **`bpmLockBeats` wired end-to-end**: the beat-lock setting flows from the Jam Mode UI → `plugin.state` → `RackState._syncJamFollowerMapToEngine` → `GFpaJamEntry.bpmLockBeats` → `AudioEngine._shouldUpdateLockedScale()`.
- **Forward-compatibility reserved keys**: `"audioGraph": { "connections": [] }` and `"loopTracks": []` added to newly created `.gf` files (empty — prevents format churn when Phases 5 and 7 land).

### Fixed
- **Jam Mode chord scale locking**: snapping and piano shading now always use the same `_getScaleInfo(chord, scaleType)` function. Previously, Gemini-introduced code routed snapping through `GFJamModePlugin.processMidi` (which used `chord.scalePitchClasses` — the raw chord-detector output) while the shading used the chord-quality × scale-type matrix. For Jazz, Pentatonic, Blues, Classical and all non-Standard scale types, the two diverged — played notes no longer matched highlighted keys. Snapping is now always done directly via `_snapKeyToGfpaJam`, which calls `_getScaleInfo` identically to the shading logic.
- **Jam Mode MIDI input locking**: external MIDI keyboard notes on a follower channel are now correctly snapped. The broken plugin-registry routing introduced by a previous refactor is removed; all paths go through `_snapKeyToGfpaJam`.
- **Snap algorithm direction restored**: all three snapping paths (scale lock, GFPA jam, virtual piano) now use the original DOWN-first tie-breaking preference (nearest lower neighbor wins on equidistant candidates), matching the pre-regression behaviour.

### Architecture
- `TransportEngine` now runs a `Timer.periodic(10 ms)` ticker while playing; it advances `positionInBeats` / `positionInSamples` by wall-clock elapsed microseconds, fires `onBeat(isDownbeat)` on each beat boundary, increments `ValueNotifier<int> beatCount` (for UI pulse), and calls `_syncToHost()` every tick so VST3 plugins always read an accurate playhead position.
- `TransportEngine.onBeat` callback is wired by `RackState` to call `AudioEngine.playMetronomeClick(isDownbeat)` when `metronomeEnabled` is true.
- `AudioEngine.bpmProvider` / `isPlayingProvider` — lightweight function-reference callbacks injected by `RackState`; the audio engine reads live transport state without a hard import dependency on `TransportEngine`.
- `AudioEngine._bpmLockedScalePcs` — per-follower-channel cache of the currently committed locked scale pitch-class set, shared by both the piano shading propagation (`_performChordUpdate`) and the note snapper (`_snapKeyToGfpaJam`).
- `AudioEngine._lastScaleLockTime` — wall-clock timestamp per follower channel; `_shouldUpdateLockedScale()` compares elapsed time against `bpmLockBeats × 60 / bpm` ms to gate updates.

---

## [2.2.1] - 2026-03-11

### Added
- **GrooveForge Keyboard VST3 plugin**: Distributable `.vst3` bundle (Linux) that runs inside any VST3-compatible DAW (Ardour, Reaper, etc.) without requiring the GrooveForge app. MIDI in → FluidSynth → stereo audio out. Parameters: Gain, Bank, Program.
- **GrooveForge Vocoder VST3 plugin**: Distributable `.vst3` bundle (Linux) implementing the sidechain vocoder pattern standard in professional DAWs. Route any audio track as the carrier signal via the DAW's sidechain bus; play MIDI notes to control pitch. Parameters: Waveform, Noise Mix, Bandwidth, Gate Threshold, Env Release, Input Gain.
- **`vocoder_dsp.h/c`**: Context-based vocoder DSP library extracted from `audio_input.c` — no audio-backend dependencies, usable from both the GFPA plugin and the VST3 bundle.
- **Flatpak DAW compatibility**: Both bundles load correctly inside sandboxed Flatpak builds of Ardour/Reaper. Achieved by statically linking FluidSynth (built from source with all audio backends disabled), inlining math functions with `-ffast-math`, and patching all `$ORIGIN` RPATHs via `scripts/bundle_deps.sh`.
- **`scripts/bundle_deps.sh`**: Shell script that recursively bundles shared library dependencies into a `.vst3` bundle and patches all RPATHs to `$ORIGIN` for self-contained deployment.
- **VST3 build documentation**: Comprehensive `packages/flutter_vst3/vsts/README.md` covering plugin properties, build instructions, Flatpak compatibility notes, a GFPA vs VST3 comparison table, and a troubleshooting guide.

### Architecture
- Pure C++ VST3 plugins using the Steinberg VST3 SDK (MIT since v3.8) — no Dart or Flutter runtime required in the DAW.
- `grooveforge_keyboard.vst3`: single compilation unit (`factory.cpp` includes `processor.cpp` + `controller.cpp`), FluidSynth statically linked via CMake `FetchContent` (v2.4.0 built from source), Linux `ModuleEntry`/`ModuleExit` entry points via `linuxmain.cpp`.
- `grooveforge_vocoder.vst3`: same single-TU pattern, `vocoder_dsp` static library compiled with `-fPIC -ffast-math`, zero external runtime dependencies.
- `make keyboard` / `make vocoder` / `make grooveforge` targets perform a real `cp -rL` install to `~/.vst3/` (no symlinks — required for Flatpak sandbox compatibility).

---

## [2.2.0] - 2026-03-09

### Added
- **GrooveForge Plugin API (GFPA)**: A pure-Dart extensible plugin system, platform-independent (Linux, macOS, Windows, Android, iOS). Defines typed interfaces: `GFInstrumentPlugin` (MIDI in → audio out), `GFEffectPlugin` (audio in → audio out), `GFMidiFxPlugin` (MIDI in → MIDI out). Ships as a standalone `packages/grooveforge_plugin_api/` package with no Flutter dependency, enabling third-party plugins.
- **`packages/grooveforge_plugin_ui/`**: Flutter companion package exposing reusable UI helpers — `RotaryKnob`, `GFParameterKnob`, `GFParameterGrid` — for rapid plugin UI development.
- **Vocoder as a standalone GFPA slot**: The vocoder is now its own rack slot with a dedicated MIDI channel, piano, and controls. Multiple vocoders can coexist independently in the same project.
- **Jam Mode GFPA plugin**: A full `GFMidiFxPlugin` implementation with a complete UI overhaul inspired by the Roland RC-20.
  - Signal-flow row: MASTER dropdown → amber LCD (live scale name + type tag) → TARGETS chips.
  - LCD doubles as a scale-type selector; displays `[SCALE TYPE]` bracket only for families where the name is not self-describing (Standard, Jazz, Classical, Asiatic, Oriental).
  - Glowing LED enable/disable button with ON/OFF indicator.
  - **Multiple targets**: one Jam Mode slot can control any number of keyboard and vocoder slots simultaneously.
  - **Bass note detection mode**: uses the lowest active note on the master channel as the scale root — ideal for walking-bass lines.
  - **BPM sync lock** (Off / 1 beat / ½ bar / 1 bar): scale root changes only on beat boundaries (activates fully when Phase 4 transport lands).
  - Responsive layout: wide two-row panel (≥480 px); narrow stacked column (<480 px); controls strip reflows with `Wrap` on very small screens.
  - Key borders and wrong-note dimming settings moved from Preferences into the Jam Mode rack slot.
- **Default project template**: new projects start with two keyboard slots and a pre-configured Jam Mode slot (master = CH 2, target = CH 1, inactive by default).
- **`GFpaPluginInstance` model**: serializes/deserializes as `"type": "gfpa"` in `.gf` files; supports multiple `targetSlotIds` (backward-compatible with old single `targetSlotId` string).
- **GFPA plugin registry** (`GFPluginRegistry`): singleton registry for all built-in and future third-party plugins.

### Changed
- Scale name display in the Jam rack now shows the full `"C Minor Blues"` form (root note + scale name); the `[TYPE]` bracket is shown only when the scale family does not already encode the type.
- Virtual keyboard no longer exposes a vocoder option in its soundfont dropdown (vocoder is its own slot type).
- Default new project no longer sets master/slave roles on keyboard slots (role concept superseded by the Jam Mode GFPA slot).

### Removed
- **Legacy `JamSessionWidget`** and global `ScaleLockMode` preference — all jam routing is now managed by the Jam Mode GFPA plugin slot.
- **`GrooveForgeKeyboardPlugin.jamEnabled/jamMasterSlotId`** fields — dead code purge after GFPA migration.
- **`_buildMasterDropdown` / `_buildSlavesSection`** — replaced by `GFpaJamModeSlotUI`.
- **Vocoder option from the keyboard soundfont dropdown** — vocoder is a dedicated slot type.

### Fixed
- **Vocoder MIDI routing**: removed erroneous omni-mode routing that caused all MIDI input to trigger the vocoder channel regardless of which slot was targeted.
- **Startup hang**: added `_isConnecting` guard to `MidiService` to prevent concurrent `connectToDevice` calls when the 2-second polling timer raced with `_tryAutoConnect` on Linux.
- **Note labels on white keys**: note name labels (e.g. `C4`, `F#6`) now render correctly on white keys as well as black keys.
- **Scale immediately applied on change**: changing the scale type in a Jam Mode slot now propagates to all target channels without requiring a stop/restart cycle.
- **Vocoder targetable by Jam Mode**: vocoder slots can now be added as Jam Mode targets, receiving scale locking the same way keyboard slots do.
- **Rack bottom padding**: added bottom margin so the FAB no longer overlaps the last rack slot.

---

## [2.1.0] - 2026-03-08

### Added
- **External VST3 plugin hosting** (Linux, macOS, Windows): load any `.vst3` bundle into a rack slot via the "Browse VST3" tile in the Add Plugin sheet.
- **Parameter knobs**: each VST3 slot displays category chips (one per parameter group). Tapping a chip opens a modal grid of `RotaryKnob` widgets with search, sub-group filter, and pagination (24 per page).
- **Native plugin editor window** (Linux): opens the VST3 plugin's own GUI in a floating X11 window. The editor can be opened, closed, and reopened without freezing or crashing.
- **ALSA audio output thread**: `dart_vst_host_alsa.cpp` — low-latency ALSA playback thread consuming VST3 audio output in real time.
- **Single-component VST3 support**: controller is queried from the component when `getControllerPtr()` returns null (Aeolus, Guitarix).
- **Multi-output-bus support**: all audio output buses are configured dynamically on resume (Surge XT Scene B, etc.).
- **Autosave reload**: VST3 plugin instances in a `.gf` project are re-loaded into `VstHostService` on startup via the splash screen.
- **Parameter persistence**: VST3 parameter values are stored in `Vst3PluginInstance.parameters` and saved to the `.gf` project.

### Architecture
- `packages/flutter_vst3/` vendored at project root (BSD-3-Clause, compatible with MIT); nested `.git` removed so it is committed to the repo.
- `dart_vst_host` converted to a Flutter FFI plugin (`ffiPlugin: true`) with platform-specific CMakeLists for Linux (ALSA + X11), Windows (Win32), and macOS (Cocoa/CoreAudio).
- Platform-conditional import: `vst_host_service.dart` exports the desktop implementation on Linux/macOS/Windows and a no-op stub on mobile.

### Fixed
- JUCE-based plugins (Surge XT, DISTRHO): `setComponentState()` called after init to build the internal processor reference.
- Editor X-button close: `removed()` called on the event thread to avoid deadlock with JUCE's GUI thread.
- Re-open after close: `g_cleanupFutures` wait ensures `removed()` finishes before `createView()` is called again.

---

## [2.0.0] - 2026-03-08

### Added
- **Plugin Rack**: Replaced the fixed channel list with a fully dynamic, reorderable plugin rack. Each slot is an independent synthesizer lane with its own MIDI channel, soundfont/patch, and Jam Mode role.
- **GrooveForge Keyboard Plugin**: The built-in synth/vocoder is now a proper plugin instance with per-slot configuration (soundfont, bank, patch, vocoder settings) and full save/restore support.
- **Drag-and-Drop Reordering**: Rack slots can be reordered freely by dragging the handle on the left of each slot header.
- **Add / Remove Plugins**: A floating action button opens a sheet to add new GrooveForge Keyboard slots (or VST3 plugins on desktop — Phase 2). Slots can be removed with confirmation.
- **Master / Slave Roles in Slot Headers**: Each slot now has a Master/Slave chip directly in its header. Tapping toggles the role; the Jam Mode engine is updated automatically.
- **MIDI Channel Badge**: Each slot shows its MIDI channel and allows changing it via a picker, preventing conflicts with other slots.
- **Project Files (.gf format)**: Projects are now saved and loaded as JSON `.gf` files. The app bar file menu provides Open, Save As, and New Project actions.
- **Autosave**: Every rack change is automatically persisted to `autosave.gf` in the app documents directory, restoring the session on next launch.
- **First-Launch Defaults**: On first launch, the rack is pre-configured with one Slave slot on MIDI channel 1 and one Master slot on MIDI channel 2.
- **Simplified Jam Mode Widget**: The Jam Mode bar no longer shows master/slave channel dropdowns (managed per-slot in the rack); it now focuses on the JAM start/stop and scale type controls.

### Removed
- **Visible Channels Modal**: The "Filter Visible Channels" dialog has been removed. The rack is the channel list — every slot is visible.
- **SynthesizerScreen** and **ChannelCard**: Replaced by `RackScreen` and `RackSlotWidget`.

### Architecture
- New `PluginInstance` abstract model with `GrooveForgeKeyboardPlugin` and `Vst3PluginInstance` (desktop Phase 2 stub).
- New `RackState` ChangeNotifier manages the plugin list and syncs Jam master/slave to `AudioEngine`.
- New `ProjectService` handles `.gf` file I/O (JSON save/load/autosave).

## [1.7.1] - 2026-03-07
### Added
- **Vocoder Feedback Warning**: Implemented a safety modal that warns users about potential audio feedback (Larsen effect) when using the vocoder with internal microphones and speakers. The warning is shown once and can be dismissed permanently.

### Fixed
- **Android Audio Input Regression**: Fixed a critical issue where internal and external microphones were not working on Android due to missing runtime permissions and incorrect device ID handling in the native layer.

## [1.7.0] - 2026-03-07
### Added
- **Absolute Pitch Vocoder (Natural Mode)**: A complete redesign of the vocoder's high-fidelity mode using **PSOLA (Pitch Synchronous Overlap and Add)** grain synthesis. It now captures your voice cycle and triggers fixed-duration grains at the **exact MIDI frequency**. This preserves your natural vocal formants and vowel character, eliminating the "accelerated" feeling and ensuring perfect pitch locking even if you sing out of tune.
- **Audio Device Persistence Fix (Linux)**: Resolved an issue where the preferred audio input device was not correctly initialized on startup. All vocoder settings (Waveform, Noise Mix, Gain, etc.) are now correctly persistent and applied before the audio stream starts.
- **Improved Vocoder Volume**: Integrated RMS-based normalization into the PSOLA engine to ensure the Natural mode matches the perceived loudness of the other vocoder modes.
- **Vocoder Noise Gate**: Added a dedicated "GATE" control to the vocoder panel to eliminate background noise and feedback hum during quiet passages.
- **Zoomed Knob Preview**: Added a zoomed knob preview that appears on interaction (200ms hold or instant drag), providing clear visual feedback on the current value.
- **Autoscroll Toggle**: Added a user preference to enable or disable automatic channel list scrolling when MIDI notes are played (disabled by default).
- **Audio Output Device Selection**: Added an output device selector in Preferences, alongside the existing mic selector, for routing vocoder output to a specific speaker or headset.
- **AAudio Jitter Mitigation**: Integrated a background health watcher that monitors audio stream stability and triggers a silent engine restart if persistent glitches are detected.
- **DSP Inner-Loop Optimization**: Significantly reduced per-sample processing overhead by refactoring core audio synthesis logic, enhancing real-time performance on mobile devices.
- **Engine Stability & Audio Decoupling**: Massive improvement in overall app stability and sound quality by decoupling the low-level audio lifecycle from the Flutter UI thread. This eliminates the "chopped sound" and UI lag that previously occurred after extended use.

### Changed
- **Vocoder Mode Rename**: "Neutral" mode is now **"Natural"** to better reflect its high-fidelity vocal character.
- **Knob Responsiveness**: Enhanced `RotaryKnob` sizing and layout for narrow/mobile screens to improve touch accuracy and visibility.
- **Adaptive Vocoder Layout**: Optimized the vocoder row with smart icon/label switching to maintain accessibility on small screens.
- **Mic automatically restarts on device change**: Changing the input or output device in Preferences now automatically restarts the audio capture engine without requiring a manual "Refresh Mic" tap.

### Fixed
- **Absolute MIDI Locking**: Fixed the issue where the vocoder would follow the singer's pitch inaccuracies instead of the keyboard notes.
- **Optimized Vocoder Latency**: Achieved near-real-time performance by decoupling microphone capture from the main playback thread using a lock-free ring buffer. This eliminates the significant (400ms+) onset delay caused by Android's duplex clock synchronization.
- **Squelch Gate Precision**: Bypassed the noise gate when notes are active to prevent sound occlusion at the start of vocal phrases.
- **USB Audio Device Enumeration**: Switched Android audio device queries to `GET_DEVICES_ALL` with capability-based filtering, ensuring USB microphones and wired headsets are always listed even when sharing a USB-C hub.
- **Duplicate device in input list**: Bidirectional USB headsets (e.g. a USB headset with both mic and speaker) no longer appear twice in the mic selector — only the source/mic side is listed.
- **Stale device ID after reconnect**: Selecting a USB mic or headset and then unplugging/replugging the hub (which reassigns device IDs) no longer shows "Disconnected" — the selection automatically resets to the system default.
- **Auto-fallback on device disconnect**: The app now listens to Android `AudioDeviceCallback` events. When a previously selected input or output device is removed, the selection resets to the system default automatically.
- **Audio engine restart loop**: Added a re-entrancy guard (`_isRestartingCapture`) with a 500 ms cooldown on `restartCapture()` to prevent Fluidsynth's Oboe disconnect-recovery events from cascading into an infinite restart loop.

## [1.6.1] - 2026-03-06
### Added
- **Revamped User Guide**: Reorganized tabs (Features, MIDI Connectivity, Soundfonts, Musical Tips).
- **Vocoder Documentation**: Added detailed instructions on how to use the new vocoder features.
- **Musical Improvisation Tips**: Added a new section with theory bits to help beginners improvise using scales.
- **Auto-Welcome**: The user guide now appears automatically on first launch or after a major update to highlight new features.

## [1.6.0] - 2026-03-05
### Added
- **Vocoder Overhaul**: 32-band polyphonic vocoder with carrier waveform selection (including new 'Neutral' mode).
- **Native Audio Input**: High-performance audio capture via miniaudio + FFI.
- **Rotary UI Control**: New `RotaryKnob` custom widget for a more tactile experience.
- **Advanced Vocoder Controls**: Added Bandwidth and Sibilance injection parameters.
- **Audio Session Management**: Integration with `audio_session` for improved Bluetooth and routing support.
- **Enhanced Level Meters**: Real-time visual feedback for vocoder input and output levels.

### Changed
- **Performance Optimizations**: Low-latency audio profile and optimized note release tails.

## [1.5.2] - 2026-03-04
### Fixed
- **Chord Release Stabilization**: Optimized the chord release logic in Jam Mode by implementing a robust 50ms debounced stabilization window, preventing chord identity "flickering" during natural finger lift-offs.

## [1.5.1] - 2026-03-04
### Added
- **Instant Device Connection**: When a new MIDI device is plugged in while on the main synthesizer screen, an automatic prompt appears allowing instant connection.
- **Improved Auto-Reconnect**: MIDI devices now reliably auto-reconnect even if unplugged and replugged while the app is running.

## [1.5.0] - 2026-03-04
### Added
- **Internationalization (i18n)**: Added full support for application localization.
- **French Language**: Translated the entire application UI and provided a French changelog (`CHANGELOG.fr.md`).
- **Language Preferences**: Users can now dynamically switch the application language from the Preferences screen (System Default, English, French).

## [1.4.5] - 2026-03-04
### Added
- **Jam Mode Borders Toggle**: Added a user-configurable preference to toggle the visibility of the visual borders around scale-mapped key groups in Jam Mode.
- **Jam Mode Wrong Note Highlighting**: Pressing an out-of-scale physical key in Jam Mode now colors the originally pressed wrong key in red and highlights the correctly mapped target note in blue, with a user preference to optionally toggle the red coloring.

## [1.4.4] - 2026-03-03
### Added
- **Jam Mode Click Zones**: Virtual Piano keys in Jam Mode are now grouped with the valid keys they snap to, forming unified clickable zones enclosed in subtle colored borders.

## [1.4.3] - 2026-03-02
### Fixed
- **Virtual Piano Artifacts**: Fixed a bug where Virtual Piano shading did not update immediately when Jam Mode was started or stopped.
- **Scroll Interference**: Prevented the main screen from scrolling vertically when performing gestures on the Virtual Piano keys.

## [1.4.2] - 2026-03-02
### Added
- **Reactive Jam Mode Sync**: Scale tags and virtual piano visuals (grayed-out keys) now update in real-time when the jam master scale changes or when slave channel configurations are modified.

### Changed
- **Virtual Piano Scalability**: Slave channels now visually gray out keys that do not belong to the master channel's current scale.
- **Improved UI Performance**: Fixed complex widget nesting issues in `ChannelCard` to guarantee clean and reactive UI builds.

### Fixed
- **Glissando Behavior**: Notes outside the current scale continue to sound if they are part of an ongoing glissando gesture instead of being stopped abruptly.
- **Virtual Piano Artifacts**: Resolved keyboard transparency artifacts by using solid colors for disabled keys.

## [1.4.1] - 2026-02-28
### Added
- **Configurable Expressive Gestures**: Users can now independently assign actions (None, Pitch Bend, Vibrato, Glissando) to Vertical and Horizontal key gestures.
- **Unified Gesture Preferences**: High-level configuration in the Preferences screen with new axis-specific dropdown menus.
- **Android Permission Optimization**: Decoupled Bluetooth from Location for Android 12+. Location access is no longer required on modern devices.
- **Improved UI Responsiveness**: Refactored the Preferences screen with an adaptive layout to prevent text crushing on narrow mobile devices.

### Changed
- **Performance Optimization**: Chord detection in Jam mode is now asynchronous, significantly reducing UI latency during heavy performance tracking.

### Fixed
- Resolved a runtime `Provider` crash on application startup.
- Fixed a minor linting warning in the `VirtualPiano` logic.

## [1.4.0] - 2026-02-28
### Added
- **Expressive Gestures**: Introduced vertical Pitch Bend and horizontal Vibrato on the Virtual Piano.
- **Gesture-Locked Scrolling**: Automatic suppression of piano list scrolling while expressive gestures are in progress to prevent accidental movement.
- **Independent Jam Chords**: Every channel now detects and displays its own chord independently in Jam mode.
- **Dynamic Slave Visibility**: Slave channel chord names now hide automatically when they are not actively playing.

### Changed
- Refined Jam mode chord badges by removing the "JAM:" prefix for a cleaner aesthetic.
- Scale names across all channels correctly reference the Master's chord context for synchronized performance feedback.

## [1.3.6] - 2026-02-28
### Added
- New "About" section in Preferences screen.
- Integrated Changelog viewer to see the history of changes directly in the app.

## [1.3.5] - 2026-02-28
### Added
- Maximized vertical real estate for the Virtual Piano keys. Reduced padding and margins across the main screen and channel cards to improve playability on mobile/tablet devices.

## [1.3.4] - 2026-02-28
### Changed
- Virtual Piano "Glissando" (Drag to Play) is now enabled by default for new installations and preference resets.

## [1.3.3] - 2026-02-28
### Added
- Unified "boxed" styling for Jam Master, Slaves, and Scale controls in both horizontal and vertical layouts.
- Centered vertical layout for the Jam sidebar with a more compact footprint (95px width).
- New interactive icons for dropdowns to clearly signal clickability.

### Fixed
- Flutter assertion error when `itemHeight` was set too low in Jam dropdowns.
- Vertical sidebar now correctly centers vertically on the left edge.

## [1.3.2] - 2026-02-27

### Added
- **Dual-Mode Jam UI:** Overhauled the Jam Session widget with strict layout isolation. Mobile landscape now features a premium, labeled vertical sidebar, while portrait/narrow displays use an ultra-compact, correctly ordered horizontal bar.
- **Subtle Labels:** Added high-contrast, tiny labels to both horizontal and vertical Jam UI modes for improved clarity during performance.

### Fixed
- **Splash Screen Cropping:** Changed splash screen image scaling to prevent cropping on portrait displays.
- **Jam Bar Restoration:** Restored the legacy widget order (Jam, Master, Slaves, Scale) and compact container sizing in the horizontal header.
- **Label Redundancy:** Removed duplicate labels in the vertical sidebar for a cleaner aesthetic.

## [1.3.1] - 2026-02-27

### Added
- **Interactive User Guide:** A comprehensive, multi-tabbed in-app guide replacing the legacy CC help modal. It covers connectivity, soundfonts, CC mapping, and Jam Mode.
- **Exhaustive System Actions:** All 8 system-level MIDI CC actions (1001-1008) are now fully implemented and documented, including Absolute Patch/Bank sweeps.

### Changed
- **System Action Renaming:** "Toggle Scale Lock" (1007) has been renamed to "Start/Stop Jam Mode" to better reflect its primary performance role.
- **Improved Action Descriptions:** Descriptions in the CC mapping service and Guide are now more descriptive and accurate.

## [1.3.0] - 2026-02-27

### Added
- **Musical Scale Names:** Real descriptive names (e.g., Dorian, Mixolydian, Altered Scale) are now displayed in the UI instead of generic labels.
- **Smart Jam Mode:** Significant overhaul of the Jam Mode engine to support multi-channel scale locking and dynamic mode calculation based on the Master's chord.
- **Improved UI Propagation:** Descriptive scale names are now propagated to all UI components, offering better musical feedback during performance.

### Changed
- **Default Lock Mode:** "Jam Mode" is now the default scale-locking preference.

### Fixed
- **Chord Release Stabilization:** Implemented a peak-preservation logic with a 30ms grace period to prevent chord identity "flickering" during release transitions.
## [1.2.1] - 2026-02-27

### Added
- **Reset Preferences:** Added a "Reset All Preferences" feature in the Preferences screen with a confirmation dialog to restore factory settings.
- **Improved Soundfont UI:** The Default soundfont now displays as "Default soundfont", appears first in lists, and is protected from deletion.

### Fixed
- **Linux Stability:** Resolved a crash and duplicated soundfont entries caused by logic errors in the soundfont loading state.
- **macOS Audio Pipeline:** Complete refactor of the macOS audio engine to use a single shared `AVAudioEngine` with 16 mixer buses, providing better performance and fixing "no sound" issues.
- **macOS Custom Soundfonts:** Removed a redundant file-copying loop that caused `PathNotFoundException` and added an automatic bank fallback (MSB 0) to fix load error `-10851`.
- **Audio Improvements:** Boosted default audio volume on macOS by 15dB for better parity with other platforms.
- **Path Migration:** Implemented a robust migration layer to automatically move legacy soundfont paths to the new secure internal storage.


## [1.2.0] - 2026-02-26

### Added
- Implemented a custom application icon for all platforms.
- Added a native splash screen (Android, iOS) for a seamless startup experience.
- Created a dynamic, fullscreen Flutter splash screen that shows initialization progress (loading preferences, starting backends, etc.).

## [1.1.0] - 2026-02-26

### Added
- Bundled a default, lightweight General MIDI Soundfont (`TimGM6mb.sf2`) so the app produces sound out-of-the-box on all platforms without requiring a manual download.
- Added a horizontal scrollbar to the virtual piano.
- Added a preference to customize the default number of piano keys visible on screen.

### Changed
- The virtual piano now initializes centered on Middle C (C4) instead of the far left.
- Re-architected virtual piano auto-scrolling to track active notes robustly.
- Synthesizer view gracefully adapts to ultra-wide/short aspect ratios (e.g., landscape mobile phones) by displaying a single channel vertically.

## [1.0.1] - 2026-02-26

### Changed
- Replaced the channel configuration modal with interactive dropdowns for Soundfont, Patch, and Bank right on the `ChannelCard`.
- Made the dropdown layout responsive to different screen widths.

## [1.0.0] - 2026-02-26

### Added
- Initial project release.
- Core capability to parse MIDI.
- Bluetooth LE compatibility.
- Virtual piano interactable via mouse/touch.
- Real-time chord parsing and identification.
- User Preferences screen to select output MIDI devices or internal Soundfonts.
- Automatic channel parsing and UI component architecture `ChannelCard`.
- Scale-locking chord functionality to constraint the played keys.
