# GrooveForge Roadmap

> **Current released version:** 4.1.3
> **Next release:** 🔜 Chip module (merged into `main` with PR #33, changelog block `[X.x.x]`)
> **Next big project:** 🔜 MIDI Looper / Sequencer (the looper's loops become editable clips: piano roll, drum grid, tracker view, MIDI and MOD import)
> **Last updated:** 2026-12-18
>
> Historical design notes and shipped-milestone details live in [ROADMAP_ARCHIVE.md](ROADMAP_ARCHIVE.md), the per-version [CHANGELOG.md](../../CHANGELOG.md) and `git log`, to keep this document focused on pending work. Related plans: [AUDIO_ROUTING_REDESIGN.md](AUDIO_ROUTING_REDESIGN.md) (routing phases), [REHEARSALS.md](REHEARSALS.md) (the Rehearsals tab).

---

## 📋 At a Glance

| Version | Phase | Status | Description |
|---|---|---|---|
| 2.0.0 – 2.12.7 | Rack, VST3, GFPA, looper, audio looper, phase vocoder | ✅ Complete | See the Completed Phases table below |
| 2.13.0 – 2.13.1 | Live Input + Windows | ✅ Complete | Live Input source slot; Windows support (WASAPI, VST3); unified routing plan (routing phases A–C, H) |
| 2.14.0 – 2.15.1 | Stylophone chiptune + Microtone | ✅ Complete | MIDI FX for Stylophone and Theremin; chiptune mode; Microtone MIDI FX |
| 2.16.0 – 2.18.0 | Xen + harmonizers | ✅ Complete | Xen microtonal scale lock and retuning; FluidSynth built from source on Android; 4-voice MIDI Harmonizer; Audio Harmonizer Scale Lock; vocoder Harmony mode |
| 3.0.0 – 3.3.0 | Rehearsals, Autotune, Direct USB | ✅ Complete | Rehearsals tab (Sessions merged in); Autotune; Android Direct USB output; speaker-bleed removal (`gf_aec`) |
| 3.5.0 – 3.6.1 | Amp, Riff, native user effects | ✅ Complete | Amp module and Riff guitar; user `.gfpd` effects run natively; Drum Generator song form |
| 3.9.0 – 3.9.3 | Song form + Bass Generator | ✅ Complete | Riff acoustic and HD samples; BLE MIDI; cable-less per-section MIDI Looper; project song form with chord grid; Bass Generator |
| 4.0.2 – 4.1.3 | Module UI rework | ✅ Complete | Every panel redesigned; Stiletto rename; compact mode; Undo / History |
| Next | Chip module | **🔜 Next** | Vintage sound chips as tracker instruments (see the Chip section) |
| TBD | MIDI Looper / Sequencer | 🔜 | The looper grows into a sequencer: clips per track and song part, piano roll / drum grid / tracker, MIDI and MOD import, Amiga and SNES sample colours |
| TBD | Sample-Accurate Note Scheduling | 🔜 | Generators plan notes ~100 ms ahead with a frame stamp; the native callback plays them at the exact sample |
| TBD | Phase 8 Full | ⏸ TBD | pub.dev publishing of `grooveforge_plugin_api`, in-app plugin store browser |
| TBD | Phase 8b | ⏸ TBD | AudioUnit v3 bridge (macOS + iOS) |
| TBD | Phase 8c | ⏸ Deferred | AAP bridge (Android), pending AAP v1.0 |

---

## 🏗️ Architecture Overview

The diagram below shows how GrooveForge's major components relate to each other. Everything runs in Flutter/Dart except the native audio DSP layer and the VST3 host bridge.

```mermaid
graph TD
    subgraph Rack["Rack Engine (Dart — all platforms)"]
        RS[RackState\nChangeNotifier]
        PI_KB[GFKeyboardPlugin\nbuilt-in instrument]
        PI_GF[GFpaPluginInstance\nGFPA wrapper]
        PI_V3[Vst3PluginInstance\ndesktop only]
        PI_LP[LooperPluginInstance\nMIDI looper slot]
        RS --> PI_KB
        RS --> PI_GF
        RS --> PI_V3
        RS --> PI_LP
    end

    subgraph GFPA["GFPA — grooveforge_plugin_api package"]
        GFI[GFInstrumentPlugin\nMIDI IN → AUDIO OUT]
        GFE[GFEffectPlugin\nAUDIO IN → AUDIO OUT]
        GFM[GFMidiFxPlugin\nMIDI IN → MIDI OUT]
    end

    subgraph Looper["MIDI Looper"]
        LE[LooperEngine\nPPQ-ticked playback]
        LT[LoopTrack\nper-section loops]
        LE --> LT
    end

    subgraph Transport["TransportEngine + SongStructure"]
        TE[BPM · Play/Stop\nTap Tempo · Beat Ticks]
        SS[SongStructure\nsong form + chord grid]
        TE --> SS
    end

    subgraph AudioGraph["Audio Graph"]
        AG[AudioGraph\nbuses + cable patching]
        BUS_IN[Input Buses]
        BUS_OUT[Output Buses]
        AG --> BUS_IN
        AG --> BUS_OUT
    end

    subgraph Project["ProjectService"]
        PS[.gf JSON\nversioned · auto-saved]
    end

    PI_GF -->|implements| GFI
    PI_GF -->|implements| GFE
    PI_GF -->|implements| GFM
    PI_LP --> LE
    TE -->|ProcessContext| PI_V3
    TE -->|beat ticks| LE
    SS -->|sections| LE
    RS --> AG
    RS -->|serialize| PS
    PS -->|restore| RS
```

---

## 📄 .gf Project Format

`.gf` files are plain JSON, versioned with a `"version"` field, and auto-saved on every meaningful state change. The `"plugins"` array is ordered — the index matches the visual rack slot order. Platform-exclusive slots (VST3, AUv3) carry a `"platform"` annotation so they degrade gracefully to a placeholder on unsupported systems.

### Example 1 — `grooveforge_keyboard` slot

```json
{
  "id": "slot-0",
  "type": "grooveforge_keyboard",
  "midiChannel": 1,
  "state": {
    "soundfontPath": "/path/to/guitar.sf2",
    "bank": 0,
    "patch": 25
  }
}
```

### Example 2 — `gfpa` slot (Jam Mode or Vocoder)

```json
{
  "id": "slot-jam-0",
  "type": "gfpa",
  "pluginId": "com.grooveforge.jammode",
  "midiChannel": 0,
  "masterSlotId": "slot-1",
  "targetSlotIds": ["slot-0"],
  "state": {
    "enabled": false,
    "scaleType": "standard",
    "detectionMode": "chord",
    "bpmLockBeats": 0
  }
}
```

A vocoder slot uses the same `"type": "gfpa"` envelope with `"pluginId": "com.grooveforge.vocoder"` and vocoder-specific `state` keys (`waveform`, `noiseMix`, `envRelease`, etc.).

### Example 3 — `vst3` slot (desktop-only)

```json
{
  "id": "slot-2",
  "type": "vst3",
  "platform": ["linux", "macos", "windows"],
  "path": "/home/user/.vst3/TAL-Reverb.vst3",
  "name": "TAL Reverb IV",
  "midiChannel": 3
}
```

When this file is opened on Android or iOS, `ProjectService` detects the `"platform"` mismatch and inserts a read-only placeholder slot instead of crashing.

---

## 🖥️ Platform Support

| Feature | Linux | macOS | Windows | Android | iOS | Web |
|---|---|---|---|---|---|---|
| GF Keyboard plugin | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| Vocoder plugin | ✅ | ✅ | ✅ | ✅ | ✅ | ❌ |
| Jam Mode plugin | ✅ | ✅ | ✅ | ✅ | ✅ | ✅ |
| External VST3 hosting | ✅ | ✅ | ✅ | ❌ | ❌ | ❌ |
| MIDI Looper | ✅ | ✅ | ✅ | ✅ | ✅ | ⚠️ |
| Drum Generator | ✅ | ✅ | ✅ | ✅ | ✅ | ⚠️ |
| Audio Looper (PCM) | ✅ | ✅ | ✅ | ✅ | ✅ | ❌ |
| Audio Looper tempo-sync (phase vocoder) | ✅ | ✅ | ❔ | ✅ | ❌ | ❌ |
| Audio Harmonizer effect | ✅ | ✅ | ❔ | ✅ | ❌ | ❌ |
| Live Input source | ✅ | ✅ | ❔ | ✅ | ❔ | ❌ |
| AUv3 hosting | ❌ | 🔜 | ❌ | ❌ | 🔜 | ❌ |
| AAP hosting | ❌ | ❌ | ❌ | 🔜 | ❌ | ❌ |
| Web MIDI | ❌ | ❌ | ❌ | ❌ | ❌ | 🔜 |

> ⚠️ = partially works (web has MIDI plugin limitations); ❔ = compiled in but not checked at runtime (the phase vocoder, harmonizer and audio looper sources are in the Windows `dart_vst_host` build); 🔜 = planned. On the web, native audio modules show an "Apps only" badge. The modules added since 2.13 (Riff, Amp, Autotune, Xen, Bass Generator, Stiletto, Chip, Rehearsals) are not in this table yet.

---

## 🔗 Resources

| Resource | URL | Purpose |
|---|---|---|
| VST3 SDK (MIT since v3.8) | https://github.com/steinbergmedia/vst3sdk | Core VST3 standard library |
| VST3 Developer Portal | https://steinbergmedia.github.io/vst3_dev_portal/ | API docs |
| flutter_vst3 toolkit | https://github.com/MelbourneDeveloper/flutter_vst3 | VST3 plugins & host from Dart |
| ymfm (BSD-3) | https://github.com/aaronsgiles/ymfm | YM2612 / YM3812 cores used by Chip |
| AAP repository | https://github.com/atsushieno/aap-core | Android Audio Plugins (monitor) |

---

## 🎮 Next release — Chip module (branch `chip_module`)

The chiptune console presets once planned for the Stylophone became a module of their own: **Chip**, one channel of one sound chip per rack slot, the way one instrument of a tracker is. Not part of GrooveForge Sessions, so only GrooveForge's MIT licence constrains its sources (reSID, GPL, stays out). Declared finished by Yann on 2026-12-18; the release itself is pending.

Shipped on the branch: the PSG chips (2A03, LR35902, SN76489, AY-3-8910) in `gf_chip.c`, the FM chips (YM2612, YM3812) through ymfm in `gf_chip_fm.cpp`, an in-house 6581 in `gf_chip_sid.c`, the YM2612's sampled drums in `gf_chip_dac.c`, a pool of eight Chips in `gfpa_chip.cpp`, 20+ presets per chip, the drum kit, Xen tuning, Bass Generator and Drum Generator "Plays on". Details in the `[X.x.x]` changelog block.

- [ ] **YM2612 grain tail cut** (`gf_chip_fm_end_tail`, 2026-12-18): the DAC ladder turned fading notes and FM cymbal tails into a nasal buzz for up to 1.5 s; tails are now cut once the buzz takes over. Smoke-tested; Yann to listen, then commit.
- [x] **Salsa and jazz kit sounds**: retuned over four listening rounds on every chip against the GM soundfont (2026-12-17 to 2026-12-20): guiro rasp, YM2612 per-drum decay compensation (off in DAC mode), quieter AY/SN cymbals, softer 2A03/LR35902 ride. Approved by Yann.
- [ ] **Aliasing of the thinnest pulse up high**: −34 dB today; switch to a longer BLEP only if it is heard.

### 🧪 Before release

- [x] Android build and play test on the Fold 6 of the final branch state (pool slots 108–115, FM and DAC drums). Done by Yann on the Fold 6 and Linux after the merge (PR #33, 2026-12-18).
- [x] `flutter analyze` clean, `flutter test`, `./scripts/run_smoke_tests.sh chip`. All passed before PR #33.

---

## 🎹 MIDI Looper / Sequencer (next big project)

Chip plays one channel of a sound chip, like one instrument of a tracker, but nothing in GrooveForge writes a song for it: it is played live or by the Bass and Drum Generators. The MIDI Looper records what is played but cannot edit it. Its data is already a sequencer's, though: each loop is notes in beats, for one instrument, in one kind of song part. So the sequencer is not a second module next to it: **the MIDI Looper grows into the "MIDI Looper / Sequencer"**. Its loops become clips in a grid of tracks × song parts, each recorded or written, and edited in a vertical piano roll, a drum grid or a tracker view in the style of ProTracker / OctaMED. It opens MIDI files (with a screen that swaps the General MIDI instruments for Chips: "turn a MIDI file into a chiptune") and Amiga MOD files, whose samples play through a new Amiga colour (Paula), and later a Super Nintendo one (S-DSP). Live use does not change: REC on a part, and it loops.

> Design note (decided 2026-12-20): one module, the looper's rules kept (one per project, pinned at the top, no cables, loops replayed as heard). The song form stays the only clock: one column per kind of part, plus a Free column for imported files. The Drum and Bass Generators show as generated rows; "Freeze into notes" turns them into editable clips, and a row plays either its generator or its clips, never both. The full spec draft is kept locally (`docs/local/SEQUENCER_SPEC.md`, git-ignored).

```mermaid
graph TD
    MID[MIDI file\nSMF 0 / 1] --> IMP[Importers]
    MOD[MOD file\nProTracker] --> IMP
    REC[Recording\nas the looper today] --> SEQ
    IMP -->|Free column| SEQ[MIDI Looper / Sequencer\ntracks × song parts → clips]
    GEN[Drum / Bass Generator] -->|Freeze into notes| SEQ
    TE[TransportEngine] -->|ticks| SEQ
    SS[SongStructure] -->|parts · chords| SEQ
    SEQ -->|replayLoopNote| RACK[Rack instruments\nChip · Riff · Keyboard · VST3]
    SEQ --> SMP[Sampler voice\nclean · Amiga · SNES]
    ED[Piano roll · Drum grid · Tracker view] --> SEQ
```

### Step 1 — The grid over today's loops

- [ ] `LoopTrack`s shown as clips in a grid of tracks × kinds of song part (plus Free), on the looper's own engine (`LooperEngine`); every looper test still passes.
- [ ] Project migration: loops → clips (note-on/off paired into notes, other events into controller lanes, overdub passes merged, orphan loops kept greyed).
- [ ] Piano roll editor on a clip, and writing a clip into an empty cell; responsive from the start (mockup on the shared canvas first).

### Step 2 — MIDI import

- [ ] MIDI import (types 0 and 1, single tempo + warning) into the Free column, with the "Chip-ify" mapping screen.

### Step 3 — Drum grid and generators

- [ ] Drum grid on the same clips.
- [ ] Generated rows for the Drum and Bass Generators, "Freeze into notes", "Back to the generator".

### Step 4 — Tracker view and sound library

- [ ] Rows × tracks view with note / instrument / volume / effect columns; a subset of ProTracker effects (0xy, 1xx–4xy, Axy, Cxx, E9x/ECx/EDx) mapped onto Chip's arpeggio and glide or onto pitch bend and CC.
- [ ] Sound library: tracks that play a Chip sound with no rack module (engine instances from the pool).

### Step 5 — Samples and colours

- [ ] Native sampler voice (allocation-free), sample import through `platform_media_decoder`, sidecar storage.
- [ ] Amiga colour (Paula): 8-bit, period pitch, no interpolation, A500 and LED filters; MOD import.
- [ ] Super Nintendo colour (S-DSP): BRR, Gaussian interpolation, 8-tap echo. No SPC import (SPC files are programs, not songs).

### 🧪 Smoke test

- [ ] Import a General MIDI file, map its parts to Chips, play it in time with the metronome for its whole length.
- [ ] Import a freely licensed 4-channel MOD: its patterns, order list, samples and main effects play as in a reference player (spot-check by ear and by onset timing).
- [ ] Edit a note in the piano roll; the tracker view shows the same note; save / reload restores both.
- [ ] A project saved before the change opens with its loops as clips that play exactly as before; REC on a part from the compact bar still records and loops as today.
- [ ] Freeze a Drum Generator, edit one hit, save / reload: the row plays the clips; "Back to the generator" plays the generator again.

---

## 🎛️ TBD — Sample-Accurate Note Scheduling

Every generated note in GrooveForge leaves from Dart, at the moment it is due: the Drum Generator, the Bass Generator, the MIDI Looper and the metronome fire their notes from 10 ms `Timer.periodic` ticks (the transport's shared tick, `TransportEngine.addTickListener`, for the drums, the bass and the metronome; a timer of its own for the looper), on the same isolate that builds the UI. The native synth then plays each note at the start of the next audio block. Whenever the Dart thread is busy (a widget rebuild, the planning of the next bar, a garbage collection), every note due in the meantime leaves late, by as much as the stall lasts.

Measured on 2026-12-01 (Linux, 120 BPM, drums + bass, `[TRANSPORT]` log with `maxTick`): the tick waited up to **100 ms** in debug, and **20–33 ms right after each downbeat** in profile (12–17 ms elsewhere). The beat itself stayed on time, but the off-beat hits just after it dragged, which sounds like a swing that is not in the pattern. The 2026-12-01 quick fix (one shared tick, notes before planning, planning at mid-bar, no full transport bar rebuild per beat) shrinks the stalls; it cannot remove them, since the timing still depends on the UI thread. The Sequencer will rely on this too.

The fix is the one every DAW and drum machine uses: **plan ahead, play at the sample**. Dart writes the notes of the coming ~100 ms into a lock-free queue, each stamped with the audio frame it must sound on; the audio callback splits its block at those frames and starts each note at its exact sample. A UI stall shorter than the lookahead then has no audible effect at all, in debug as in release.

### Data flow

```mermaid
sequenceDiagram
    participant UI as Dart UI isolate
    participant GEN as Drum / Bass / Looper / Metronome
    participant Q as Lock-free event queue (SPSC)
    participant CB as Audio callback (native)
    participant SY as Instrument (FluidSynth / GFPA / VST3)

    UI->>GEN: transport tick (every 10 ms, may be late)
    GEN->>GEN: notes due in [now, now + 100 ms]
    GEN->>Q: push {frame, slot, status, key, velocity}
    CB->>CB: block [F, F + 256)
    CB->>Q: pop events with frame < F + 256
    CB->>SY: render F → event frame, send event, render on
    CB-->>UI: atomic frame counter (clock for the next plan)
```

### Platform support

| Platform | Audio callback | Instruments to cover | Status |
|---|---|---|---|
| Linux / macOS / Windows (miniaudio) | `dart_vst_host_audio_desktop.cpp` | FluidSynth (`native_audio/keyboard_synth.c`), GFPA (`gfpa_riff.cpp`, `gfpa_chip.cpp`…), VST3 | 🔜 |
| Linux (JACK) | `dart_vst_host_jack.cpp` | same as above | 🔜 |
| Android (Oboe) | `oboe_stream_android.cpp` | FluidSynth via `native-lib.cpp` `gf_native_*`, GFPA (`gfpa_audio_android.cpp`) | 🔜 |
| Web | — | — | ⏸ keeps the Dart tick |

### Step 1 — Native clock and queue

- [ ] Expose an atomic **frame counter** advanced by each audio callback (`dvh_audio_frame_position()` on desktop, `gf_native_frame_position()` on Android), plus the stream's sample rate and block size, so Dart can map transport beats to frames.
- [ ] Add a pre-allocated SPSC ring of `{int64 frame, int32 slot, uint8 status, data1, data2}` events (Dart writes, the callback reads), with no allocation or lock on the callback side (Rule 2).
- [ ] In each callback, pop the events due before the end of the block and **split the render** at each event's offset: `fluid_synth_write_float` in sub-blocks for FluidSynth slots; sample offset in the event list for VST3 `process()`; a per-block event list with offsets for GFPA instruments such as Riff and Chip.
- [ ] Late events (frame already past) play at offset 0 and bump a `late events` counter for diagnostics.

### Step 2 — Dart scheduling

- [ ] `TransportEngine` anchors beat 1 to a frame at Play and converts beats ↔ frames (tempo changes re-anchor), replacing the stopwatch clock for scheduling.
- [ ] `DrumGeneratorEngine`, `BassGeneratorEngine` and `LooperEngine` push the notes of the next ~100 ms (lookahead constant, tuned on Android) instead of firing what is due now; Stop and edits flush the queue for that slot and send note-offs at the current frame.
- [ ] Metronome clicks scheduled the same way, with their note-off counted in samples (replaces the `Future.delayed` note-off in `AudioEngine.playMetronomeClick`).
- [ ] Route through one entry point beside `RackState.replayLoopNote` (`scheduleNote(slotId, frame, …)`), so the MIDI Looper still records nothing it replays.

### Step 3 — Testing

- [ ] C unit test: events pushed at frames F+10, F+100 of one block start at exactly those samples in the rendered buffer.
- [ ] Dart test: with a fake frame clock, a 50 ms stall of the tick still delivers every note with its original frame.

### 🧪 Smoke test

- [ ] Linux debug build, drums + bass at 120 BPM, song form panel open and scrolled during play: a recording of the output shows kick/bass onsets within ±1 ms of the grid (fold the onsets modulo one sixteenth, as in the take-alignment technique).
- [ ] Same on the Fold 6 over USB audio.
- [ ] Metronome clicks equally long, and on the grid, for 5 minutes.
- [ ] `flutter analyze` → "No issues found" (Rule 6).

---

## 📋 Backlog — Unscheduled

Tasks that are confirmed desirable but not yet assigned to a version.

### 🖥️ Platform — Web

The web build is a demo of the app: it plays again since 3.2.0, and native-only modules show an "Apps only" badge. Live MIDI input is the missing piece for playing it with a real keyboard.

- [ ] **Web MIDI**: `flutter_midi_command` throws `MissingPluginException` on web. Integrate a web-compatible MIDI library (Web MIDI API, `requestMIDIAccess`).

### 🎛️ Audio Engine

Robustness and cost items in the native layer, found in reviews. None is audible today; each is a latent risk.

- [ ] **`volatile` on ARM (Android)**: `audio_input.c` still uses `volatile int64_t` for `g_lastCallbackStartNs` / `g_lastCallbackPeriodNs` and `volatile` for `g_micWriteCursor` and `g_liveInputPeak` instead of C11 `_Atomic` — potential torn reads of 64-bit values on 32-bit ARM.
- [ ] **Audio looper source array data race**: in `audio_looper.cpp`, `renderSourceCount` is a plain `int32_t` written under `g_looperMtx` by the Dart thread and read without it by the audio callback. Use an atomic count or a triple buffer.
- [ ] **Vocoder Harmony mode pitch detection O(n×m)**: `gf_vocoder.c` still runs a 1024-window autocorrelation on the audio thread; switch it to the YIN detector `gf_pitch` that the Audio Harmonizer's Scale Lock already uses.
- [ ] **VST3 → GFPA effect cable silently dropped (Linux, macOS, Windows, Android)**: cabling a VST3 instrument into a GFPA effect produces no audio; `_applyChainDesktop` skips any source that is not a render function. Needs a native `addVst3InsertChain` reusing the shared capture helper (`gf_insert_chain.h`). Tracked as Phase F in [AUDIO_ROUTING_REDESIGN.md](AUDIO_ROUTING_REDESIGN.md).

### 🎛️ Phase Vocoder — Polish

The phase vocoder library shipped in v2.12.7; the offline time-stretch built on it (`gf_ts_render`) already has Dart bindings for Rehearsals.

- [ ] **First-block ring-in latency compensation**: the first audio block after entering PLAYING on a stretched looper clip has a ~46 ms ring-in fade (Hann + 4× overlap warm-up), still noted as a known limitation in `audio_looper.cpp`. Options: pre-feed input samples before the state transition, offset the head start by the ring-in length, or accept as-is.
- [ ] **Raw phase vocoder Dart bindings**, for tests and offline tools that need more than `gf_ts_render`.

### 🎸 Instruments

- [ ] **Per-slot Stiletto engines**: `com.grooveforge.stylophone` is still single-instance (`RackState`, "single native synth until it gets one per slot"); give each slot its own native engine, as Riff and Chip have with their pools.

### 🎙️ Live Input — Polish

Live Input shipped in 2.13.0 (`live_input_source_plugin_instance.dart`, `live_input_source_engine.dart`, `live_input_source_slot_ui.dart`), with a simpler surface than planned. Leftovers:

- [ ] **Channel pair picker**: `channelPair` is saved in the `.gf` but no UI chooses it (multi-input cards always use their first pair).
- [ ] **Clipping LED and RMS meter** next to the peak meter.
- [ ] **Windows**: check Live Input on a real Windows machine.

### 🎹 MIDI Looper — Enhancements

The looper is now single, pinned at the top of the rack, cable-less and per song section; per-track volume, confirm-to-clear and global CC actions have shipped. Remaining ideas:

- [ ] **Humanize jitter**: an optional random offset (0–50 ms, per track) applied after quantize; stored as `humanizeMs` on `LoopTrack`.
- [ ] **`looperJumpToBar` CC action**: map CC value 0–127 to a bar index. Song-form block jumps (4.0.2) already cover part of the need; check whether it is still wanted.

### 📊 Project Overview Panel

A read-only dashboard showing the current project's structure at a glance: every loaded module with its MIDI channel, audio/MIDI connections to other modules (and link type — audio cable, Jam follower, CC mapping), and a compact routing diagram. Useful for complex racks where scrolling through individual slot cards is tedious. The patch view's "tap a name to highlight its cables" (3.9.0) covers part of it.

- [ ] **Project overview panel**: modal or side panel listing all loaded modules, their MIDI channels, inter-module links and CC mappings per slot.

### 🔊 Audio Looper — Remaining Polish

The audio looper runs on every native platform (Linux, macOS, Windows, Android) with WAV sidecars and cabled sources. Remaining work:

- [ ] **Source bus selector — Master mix**: a "Master mix" entry in `_SourceSelector` that captures the full post-master-mix buffer. Requires a new `dvh_alooper_set_capture_master` C API, a new clip state field, and matching fill-loop branches in `dart_vst_host_jack.cpp` / `dart_vst_host_audio_desktop.cpp` / `oboe_stream_android.cpp`.
- [ ] **`.wav` sidecars on Android SAF saves**: a `content://` document URI gives no directory for the `loop_{slotId}.wav` sidecars (`project_service.dart`). Needs an in-app project picker rooted under `getApplicationDocumentsDirectory()`.
- [ ] **Latency compensation**: shift `writeHead` back by the measured round-trip latency so what is heard while recording matches what lands in the clip (JACK `jack_port_get_latency_range()`, equivalents elsewhere; real-device measurement on each platform).
- [ ] **Bar-synced playback start**: with bar-sync on, Play on a stopped clip starts at once (`AudioLooperEngine.play()` sets PLAYING immediately). (a) transport stopped → start the transport in the same call; (b) transport running → arm and start the head at the next bar boundary in `dvh_alooper_process` (new `ARMED_PLAYING` state in `audio_looper.h`, or `ARMED` with a play-intent flag).
- [ ] **Pre-allocate per-plugin output buffers** in `dart_vst_host_audio_desktop.cpp` (macOS and Windows): the `bufs` map is still allocated every callback (TODO in the file); mirror the Linux snapshot refactor.

### 📦 VST3 Bundles (Phase 3b — incomplete items)

These tasks complete the distributable `.vst3` bundle story started in Phase 3b (`packages/flutter_vst3/Makefile` has only `keyboard-vst` and `vocoder-vst`). They are prerequisites for listing GrooveForge plugins in DAW plugin managers on macOS and Windows.

- [ ] Bundle default soundfont in `Resources/` of the keyboard `.vst3` bundle.
- [ ] `make vst-macos` → universal binary build.
- [ ] `make vst-windows` → Win32 build.
- [ ] GitHub Actions CI: build VST3 bundles on Ubuntu/macOS/Windows, upload as release artifacts.
- [ ] Load keyboard in Reaper (Linux) — MIDI note on/off, bank/program, state save/restore.
- [ ] Load vocoder in Reaper (Linux) — sidechain audio input, carrier oscillator modes.
- [ ] Save/restore plugin state in DAW project.

### 🧪 VST3 hosting checks (never recorded)

Manual checks from the early VST3 phases that were never ticked; still worth one pass, since VST3 hosting is desktop-only and easy to break unnoticed.

- [ ] Save a project with a VST3 slot as `.gf`, reload — VST3 parameters restored.
- [ ] Open the same `.gf` on Android — placeholder shown, no crash.
- [ ] Load a compressor VST3 effect (e.g. LSP Compressor) — detected as an effect; insert after Surge XT — audio passes and the effect is audible.
- [ ] Reorder effects in an insert chain — processing order follows; save/load restores slots and connections.

---

## 📦 TBD — Phase 8 Full (pub.dev + Plugin Store)

Publishing `grooveforge_plugin_api` to pub.dev makes the GFPA an open ecosystem: any Dart developer can write and distribute GFPA instruments and effects as regular pub packages. The Plugin Store browser then closes the loop by letting users discover community plugins from inside the app. User `.gfpd` effects already run natively (3.6.0), which covers part of the "third-party effects" need without pub.dev.

### 📦 8.1 — Publish `grooveforge_plugin_api` to pub.dev

- [ ] Prepare `packages/grooveforge_plugin_api/` for publication: `CHANGELOG.md`, `example/`, license headers.
- [ ] Add `GFAnalyzerPlugin` interface (audio → visual data stream, no audio output).
- [ ] Run `dart pub publish --dry-run` — fix any issues.
- [ ] Tag v1.0.0 and publish.

### 📦 8.2 — First-Party Plugins (remaining)

| Asset | Type | Description | Status |
|---|---|---|---|
| `com.grooveforge.vocoder_mk2` | Effect | Improved vocoder (see design notes below) | [ ] pending |

**Vocoder Mk2 design** — improvements in priority order:
1. Unvoiced/voiced detection + noise path — detect unvoiced phonemes (/s/, /t/, /f/) via ZCR + autocorrelation; crossfade carrier/noise. Biggest single intelligibility win.
2. LPC analysis mode (~12 poles, Levinson-Durbin) — extracts vocal formants directly; more natural than fixed bands.
3. Formant shift (±N semitones on LPC poles) — changes vocal character without pitch shift.
4. Asymmetric envelope followers — per-band fast attack (~1 ms) / configurable release (30–80 ms).

### 📦 8.3 — Plugin Store Browser (in-app)

- [ ] Add "Plugin Store" modal accessible from `AddPluginSheet`.
- [ ] Query pub.dev search API for packages with keyword `grooveforge_plugin`.
- [ ] Show plugin name, author, version, description, type chip (Instrument / Effect / MIDI FX).
- [ ] "Install" button: display the `pubspec.yaml` entry the user must add and rebuild (informational — dynamic Dart compilation not possible yet).

### 📦 8.4 — Localization

- [ ] Add EN/FR keys: `gfpaPluginStore`, `gfpaPluginInstall`, `gfpaAnalyzer`.

### 🧪 8.5 — Testing

- [ ] `grooveforge_plugin_api` published to pub.dev — third-party dev can implement `GFEffectPlugin` against it.
- [ ] Plugin Store browser lists pub.dev packages with keyword `grooveforge_plugin`.
- [ ] `GFAnalyzerPlugin` slot renders spectrum data without producing audio output.

---

## 🖥️ TBD — Phase 8b: AudioUnit v3 (macOS + iOS)

AUv3 is the mandatory plugin format for iOS (App Store rules prohibit bundling arbitrary DSP code outside of AUv3 containers) and the standard for GarageBand and Logic Pro integration on macOS. Shipping an AUv3 host unlocks the entire macOS/iOS third-party instrument and effect ecosystem for GrooveForge users without requiring desktop-side VST3 bridges.

### 🖥️ 8b.1 — AuHostService (Dart)

- [ ] `lib/services/au_host_service_stub.dart` — no-op stub for non-Apple platforms.
- [ ] `lib/services/au_host_service_apple.dart` — method channel: `initialize`, `scanPlugins`, `loadPlugin`, `unloadPlugin`, `noteOn/Off`, `getParameters`, `setParameter`, `startAudio`, `stopAudio`.
- [ ] `lib/services/au_host_service.dart` — conditional export (`Platform.isMacOS || Platform.isIOS`).
- [ ] `AuPluginInfo` model — `name`, `manufacturer`, `componentType`, `componentSubType`, `manufacturerCode`, `version`.

### 🖥️ 8b.2 — Native AuHostPlugin (Objective-C++ / Swift)

- [ ] `ios/Classes/AuHostPlugin.swift` + `macos/Classes/AuHostPlugin.swift` (shared logic, platform-specific audio session).
- [ ] `scanPlugins` — `AVAudioUnitComponentManager`, filter to `kAudioUnitType_MusicDevice` + `kAudioUnitType_Effect`.
- [ ] `loadPlugin` — `AVAudioUnit.instantiate`, connect to `AVAudioEngine` main mixer.
- [ ] `setParameter` — `AUParameterTree` lookup + `AUParameter.setValue`.
- [ ] `getParameters` — serialize `AUParameterTree` to `{id, name, min, max, value, unitName}`.
- [ ] `noteOn/Off` — `AUMIDIEventList` via `AUAudioUnit.scheduleMIDIEventBlock`.
- [ ] Transport — `AUAudioUnit.transportStateBlock` wired to `TransportEngine`.
- [ ] iOS audio session: `AVAudioSession.setCategory(.playback, .mixWithOthers)` + interruption handling.

### 🖥️ 8b.3 — AUv3 Slot UI

- [ ] `AuSlotUI` — category chips from `AUParameterGroup`s, `RotaryKnob` grid, "Show Plugin UI" button.
- [ ] "Show Plugin UI" — `AUViewControllerBase`; iOS: modal sheet; macOS: floating window.
- [ ] `AddPluginSheet` gains "AudioUnit" browse option on Apple platforms.

### 🖥️ 8b.4 — `.gf` Format

- [ ] AUv3 slot type `"type": "auv3"` with `componentType`, `componentSubType`, `manufacturer`, `auPreset`.
- [ ] On non-Apple load: show platform-incompatible placeholder, no crash.
- [ ] `AUAudioUnit.fullState` (NSDictionary) serialized to JSON for full state round-trip.

### 🧪 8b.5 — Testing

- [ ] macOS: scan finds installed AUv3 plugins (GarageBand instruments etc.).
- [ ] Load AUSampler or Moog Model D — play notes — audio via CoreAudio.
- [ ] Load built-in AU effect (AUReverb2, AUDelay) — insert after instrument — wet signal audible.
- [ ] "Show Plugin UI" opens native AUv3 view in floating window.
- [ ] iOS: scan finds AUv3 instruments — load one — audio via speaker/headphones.
- [ ] Save/load project: `fullState` round-trips, plugin restored after reload.
- [ ] Open AUv3 `.gf` on Linux → placeholder, no crash.

---

## 🖥️ Phase 8c — AAP Bridge (Android) ⏸ Deferred

Android Audio Plugins (AAP) are the emerging open standard for third-party audio plugins on Android, analogous to VST3 on desktop. GrooveForge defers this work until the ecosystem matures enough to justify the Binder IPC complexity — the four conditions below define "mature enough."

Revisit when **all** conditions are met:

- [ ] AAP reaches v1.0.0 with a stability commitment.
- [ ] At least 10 high-quality instrument/effect plugins available as AAP APKs.
- [ ] A `flutter_aap_host` package exists on pub.dev.
- [ ] Binder IPC round-trip latency < 5 ms on a mid-range Android device.

See [AAP repository](https://github.com/atsushieno/aap-core) for current status.

---

## ✅ Completed Phases (for reference)

| Phase | Version | Summary |
|---|---|---|
| Phase 1 | 2.0.0 | Rack UI, GrooveForgeKeyboard plugin, .gf project files |
| Phase 2 | 2.1.0 | VST3 hosting (Linux/macOS/Windows), ALSA audio, X11 editor window |
| Phase 3 | 2.2.0 | GFPA interfaces, Keyboard/Vocoder/JamMode as GFPA plugins |
| Phase 3b | 2.2.1 | Distributable Keyboard + Vocoder `.vst3` bundles |
| Phase 4 | 2.3.0 | TransportEngine: BPM, tap tempo, ProcessContext to VST3, Jam Mode BPM lock |
| Phase 5 | 2.4.0 | AudioGraph, "Back of Rack" patch view, bezier cables, Virtual Piano slot |
| Phase 6 | 2.5.0 | MIDI Looper: multi-track, overdub, quantization, CC assignments, pinned slots |
| Phase 7 | 2.6.0 | VST3 effect slots, Vst3EffectSlotUI, insert FX chain shortcut |
| Phase 8 Tier 1 | 2.7.0 | Six `.gfpd` effects (reverb, delay, EQ, compressor, chorus, wah) + native C++ DSP |
| Phase 8 + 10 | 2.8.0 | Six MIDI FX plugins; `.gfpd` `groups:`; responsive plugin panels |
| Drum Generator | 2.9.0 | New Drum Generator features and improvements |
| MIDI Looper rework | 2.10.0 | Remove chord detection; simplify engine + UI; bar-sync recording start |
| PipeWire migration | 2.10.0 | Replace ALSA with JACK client API; inter-app routing; sub-10 ms latency on PipeWire |
| Multi-USB audio + CC mappings | 2.11.0 | USB device routing (Android), per-project CC storage, channel-swap macro, Linux packaging (.rpm/.pkg.tar.zst/.flatpak) |
| Audio Looper (PCM) | 2.12.0 | C++ RT core, Dart engine, cabled input routing, sidecar WAV persistence, waveform UI, CC bindings, vocoder JACK integration |
| Audio Looper polish | 2.12.1 – 2.12.6 | CC assign, Android cabled inputs, bar-sync stop padding, memory cap warning, looper/vocoder fixes, Android MIDI note-on latency fix |
| Phase Vocoder + Audio Harmonizer | 2.12.7 | Shared FFT time-stretch/pitch-shift DSP library, audio looper tempo sync (Linux/macOS/Android), 4-voice Audio Harmonizer GFPA effect, NATURAL vocoder mode loop-resample rewrite |
| Live Input + Windows | 2.13.0 – 2.13.1 | Live Input source slot (Sources category, device, gain, monitor mute, peak meter); audio looper records post-effect; Windows support; routing plan phases A–C and H (no more crackle on shared effects) |
| Stylophone chiptune + Microtone | 2.14.0 – 2.15.1 | MIDI FX and MIDI OUT for Stylophone and Theremin; chiptune mode (PWM, noise, bitcrusher, sub-oscillator); Microtone MIDI FX |
| Xen | 2.16.0 – 2.17.4 | Microtonal scale lock and polyphonic retuning, 92 scales, Scala import/export; Xen keyboard as default rack; Android FluidSynth built from source |
| Harmonizers | 2.18.0 | 4-voice MIDI Harmonizer, CHORD IN jack; Audio Harmonizer Scale Lock (YIN `gf_pitch`); vocoder Harmony mode (replaces NATURAL); 12 world drum styles |
| Rehearsals | 3.0.0 – 3.0.1 | Rehearsals tab (Sessions merged in): parts over a shared click, latency-compensated overdubs, encrypted P2P sync, chord grid, scores |
| Autotune, Direct USB, AEC | 3.1.0 – 3.3.0 | Autotune effect; Android Direct USB output; Live Input feedback guard; Wah pedal mode; speaker-bleed removal (`gf_aec`) |
| Amp + Riff | 3.5.0 | Amp module (drive, tone stacks, cabinets, IR loader); Riff modelled electric guitar |
| Native user effects | 3.6.0 – 3.6.1 | User `.gfpd` effects run natively; VST3 pitch bend and CCs; Drum Generator song form, breaks, swing |
| Song form + Bass Generator | 3.9.0 – 3.9.3 | Riff folk/classical/HD (sound library); BLE MIDI; cable-less per-section MIDI Looper; project song form with chord grid and Jam "Song chord grid" master (supersedes the planned Chord Progression Module); Bass Generator |
| Module UI rework | 4.0.2 – 4.1.3 | Every module panel redesigned; Stylophone shown as Stiletto; song-form strip; Duplicate; compact mode; Undo / History; Play tips |

Full implementation notes for completed phases are preserved in `git log`, the per-version `CHANGELOG.md`, and [ROADMAP_ARCHIVE.md](ROADMAP_ARCHIVE.md) for the most recent milestones.
