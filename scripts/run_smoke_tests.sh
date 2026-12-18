#!/bin/bash
# run_smoke_tests.sh
#
# Builds and runs GrooveForge's offline native smoke tests — the checks that
# need real audio rendered by the real libraries, and so cannot live in the
# Dart test suite.
#
# These are deliberately NOT part of CI (yet): they link against whatever
# FluidSynth the host has installed, so a failure here can mean "the code
# broke" or "this machine's FluidSynth differs from the one we ship". Run them
# by hand after touching anything in native_audio/, and read the output rather
# than just the exit code.
#
#   gf_tuning_smoke_test — microtonal key tuning (MIDI Tuning Standard).
#       Renders notes through FluidSynth and measures the pitch that comes
#       back: a −50 cent table must shift a key by exactly a quarter-tone, and
#       a maqam Rast table on one channel must flatten a held chord's third
#       while leaving its root and fifth alone. Guards the whole Xen module —
#       a FluidSynth built without tuning support would silently play every
#       microtonal scale as equal temperament, with no error anywhere.
#
#   gf_pv_smoke_test — phase vocoder time-stretching. Writes WAV files to the
#       output directory so the result can also be auditioned.
#
#   gf_latency_smoke_test — overdub alignment (P0 of the Rehearsals plan).
#       Proves the measure -> compensate -> land-on-the-grid chain on synthetic
#       audio: a chirp is recovered from a band-limited, echoey, noisy capture
#       whose clock starts at a different frame and runs at a different rate,
#       and a note played in time with what the player heard lands on the beat
#       afterwards. Needs no audio device, so it runs anywhere.
#
#   gf_timestretch_smoke_test — offline practice-tempo rendering. Checks that a
#       rendered take is exactly the length the grid expects and that its pitch
#       did not move, which is what separates stretching from resampling.
#
#   gf_rehearsal_smoke_test — multitrack rehearsal engine (P1). Writes takes to
#       disk, streams them back, and checks that transients land on their exact
#       grid frame, that a count-in plays nothing until it crosses the downbeat,
#       and that a recording is shifted earlier by the latency compensation.
#
#   gf_harmonizer_smoke_test — Audio Harmonizer headroom, block continuity and
#       gain flatness across intervals. Every one of these has shipped broken
#       at least once, and none of them is visible from the Dart suite: they
#       only exist once real audio has been rendered. Needs no soundfont.
#
#   gf_fft_smoke_test — the shared radix-2 FFT on its own: round trip, known
#     spectra, sign convention, linearity and the convolution theorem. Pure
#     arithmetic, so a failure here points at the transform and nothing else.
#
#   gf_aec_smoke_test — offline echo cancellation. Builds a take out of a
#     synthetic room, a reference and a "musician" whose truth is known, then
#     measures how much speaker bleed came out and how much of the performance
#     survived. No audio device and no microphone.
#
#   gf_uac_smoke_test — direct USB output, device side. Parses descriptors
#       captured from a real USB-C hub DAC, refuses formats the streamer cannot
#       drive (UAC2, asynchronous endpoints), spreads 44.1 kHz over 1 ms packets
#       and checks the PCM bytes. Needs no device.
#
#   gf_amp_smoke_test — guitar amp: the tone stack formula matches a solve of
#       its circuit, the knobs move the right frequencies, the 2x resampler is
#       flat, antialiasing removes folded energy, and sections switch cleanly.
#
#   gf_convolver_smoke_test — cabinet impulse responses: the convolver equals a
#       direct sum with no latency, IRs are trimmed, capped and level-matched to
#       the built-in 2x12, and swapping IRs or cabinets never clicks.
#
#   gf_riff_smoke_test — Riff, the modelled guitar: every note in tune at
#       three rates, strings ring for the set time, bends reach their range,
#       bending, muting and re-picking never click, notes land on the strings
#       a guitarist would use, and six ringing strings are cheap.
#
#   gf_chip_smoke_test — Chip, the sound chips: every tonal channel in tune
#       at three rates, authentic pitch on the chips' period registers,
#       aliasing far under a naive stepped wave's, envelope and arpeggio
#       stepping once per frame, voices, glide, sweep, noise sequences, the
#       AY envelope, the drum kit, and eight voices cheap; the FM chips
#       (YM2612, YM3812, through ymfm) in tune, at the other chips' level,
#       resampled without images, with their own polyphony, an FM kit, and
#       an idle chip that stops costing; the 6581 in tune, its ADSR at the
#       chip's times, its filter, sync, ring modulation and combined waves;
#       the YM2612's sampled drums on its DAC (kits, rate, mix, chokes).
#
#   gf_graph_smoke_test — user .gfpd effects: the native graph interpreter
#       follows its parameters, sums wires, filters, runs a built-in delay as a
#       node, splits large blocks and refuses broken graphs.
#
#   gf_autotune_smoke_test — Autotune: a sharp note comes out on pitch, key and
#       scale pick the right note, retune speed and transpose do what they say,
#       and a hard retune across an octave never puts a click in the waveform.
#
# Usage:
#   ./scripts/run_smoke_tests.sh            # run everything
#   ./scripts/run_smoke_tests.sh tuning     # just the tuning test
#   ./scripts/run_smoke_tests.sh vocoder    # just the phase vocoder test
#   ./scripts/run_smoke_tests.sh harmonizer # just the harmonizer test
#   ./scripts/run_smoke_tests.sh autotune   # just the autotune test
#   ./scripts/run_smoke_tests.sh amp        # just the guitar amp test
#   ./scripts/run_smoke_tests.sh convolver  # just the cabinet IR test
#   ./scripts/run_smoke_tests.sh riff       # just the modelled guitar test
#   ./scripts/run_smoke_tests.sh chip       # just the sound chips test
#   ./scripts/run_smoke_tests.sh graph      # just the user .gfpd graph test
#   ./scripts/run_smoke_tests.sh latency    # just the overdub alignment test
#   ./scripts/run_smoke_tests.sh rehearsal  # just the rehearsal engine test
#   ./scripts/run_smoke_tests.sh stretch    # just the practice-tempo renderer
#   ./scripts/run_smoke_tests.sh uac        # just the direct USB output checks
#   ./scripts/run_smoke_tests.sh fft        # just the shared FFT
#   ./scripts/run_smoke_tests.sh aec        # just the echo canceller
#
# Build artefacts go to native_audio/build-smoke/ so the normal build tree is
# left untouched.

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
NATIVE_DIR="$REPO_ROOT/native_audio"
BUILD_DIR="$NATIVE_DIR/build-smoke"
SOUNDFONT="$REPO_ROOT/assets/soundfonts/default.sf2"

WHICH="${1:-all}"

# ── Configure ─────────────────────────────────────────────────────────────────

echo "── Configuring $BUILD_DIR"
cmake -S "$NATIVE_DIR" -B "$BUILD_DIR" -DCMAKE_BUILD_TYPE=Release > /dev/null

# ── Tuning ────────────────────────────────────────────────────────────────────

run_tuning() {
    if [ ! -f "$SOUNDFONT" ]; then
        echo "SKIP gf_tuning_smoke_test — no soundfont at $SOUNDFONT" >&2
        return 0
    fi
    echo
    echo "── Building gf_tuning_smoke_test"
    # The CMake target only exists when FluidSynth was found. Its absence is a
    # real finding (the app could not be built either), not something to hide.
    if ! cmake --build "$BUILD_DIR" --target gf_tuning_smoke_test -j"$(nproc 2>/dev/null || echo 4)" > /dev/null 2>&1; then
        echo "FAIL: gf_tuning_smoke_test did not build — is FluidSynth installed?" >&2
        return 1
    fi
    echo "── Running gf_tuning_smoke_test"
    # FluidSynth writes ALSA probing noise to stderr on headless machines;
    # it is unrelated to the test, which renders offline.
    "$BUILD_DIR/gf_tuning_smoke_test" "$SOUNDFONT" 2>/dev/null
}

# ── Shared FFT ────────────────────────────────────────────────────────────────

run_fft() {
    echo
    echo "── Building gf_fft_smoke_test"
    cmake --build "$BUILD_DIR" --target gf_fft_smoke_test -j"$(nproc 2>/dev/null || echo 4)" > /dev/null
    echo "── Running gf_fft_smoke_test"
    "$BUILD_DIR/gf_fft_smoke_test"
}

# ── Echo cancellation ─────────────────────────────────────────────────────────

run_aec() {
    echo
    echo "── Building gf_aec_smoke_test"
    cmake --build "$BUILD_DIR" --target gf_aec_smoke_test -j"$(nproc 2>/dev/null || echo 4)" > /dev/null
    echo "── Running gf_aec_smoke_test"
    "$BUILD_DIR/gf_aec_smoke_test"
}

# ── Phase vocoder ─────────────────────────────────────────────────────────────

run_vocoder() {
    echo
    echo "── Building gf_pv_smoke_test"
    cmake --build "$BUILD_DIR" --target gf_pv_smoke_test -j"$(nproc 2>/dev/null || echo 4)" > /dev/null
    echo "── Running gf_pv_smoke_test (WAVs → $BUILD_DIR)"
    "$BUILD_DIR/gf_pv_smoke_test" "$BUILD_DIR"
}

# ── Harmonizer ────────────────────────────────────────────────────────────────

run_harmonizer() {
    echo
    echo "── Building gf_harmonizer_smoke_test"
    cmake --build "$BUILD_DIR" --target gf_harmonizer_smoke_test -j"$(nproc 2>/dev/null || echo 4)" > /dev/null
    echo "── Running gf_harmonizer_smoke_test"
    "$BUILD_DIR/gf_harmonizer_smoke_test"
}

# ── Autotune ──────────────────────────────────────────────────────────────────

run_autotune() {
    echo
    echo "── Building gf_autotune_smoke_test"
    cmake --build "$BUILD_DIR" --target gf_autotune_smoke_test -j"$(nproc 2>/dev/null || echo 4)" > /dev/null
    echo "── Running gf_autotune_smoke_test"
    "$BUILD_DIR/gf_autotune_smoke_test"
}

# ── Guitar amp ────────────────────────────────────────────────────────────────

run_amp() {
    echo
    echo "── Building gf_amp_smoke_test"
    cmake --build "$BUILD_DIR" --target gf_amp_smoke_test -j"$(nproc 2>/dev/null || echo 4)" > /dev/null
    echo "── Running gf_amp_smoke_test"
    "$BUILD_DIR/gf_amp_smoke_test"
}

# ── Riff, the modelled guitar ─────────────────────────────────────────────────

run_riff() {
    echo
    echo "── Building gf_riff_smoke_test"
    cmake --build "$BUILD_DIR" --target gf_riff_smoke_test -j"$(nproc 2>/dev/null || echo 4)" > /dev/null
    echo "── Running gf_riff_smoke_test"
    "$BUILD_DIR/gf_riff_smoke_test" || return 1
    echo
    echo "── Building gf_riff_pool_smoke_test"
    cmake --build "$BUILD_DIR" --target gf_riff_pool_smoke_test -j"$(nproc 2>/dev/null || echo 4)" > /dev/null
    echo "── Running gf_riff_pool_smoke_test"
    "$BUILD_DIR/gf_riff_pool_smoke_test"
}

# ── Chip, the sound chips ─────────────────────────────────────────────────────

run_chip() {
    echo
    echo "── Building gf_chip_smoke_test"
    cmake --build "$BUILD_DIR" --target gf_chip_smoke_test -j"$(nproc 2>/dev/null || echo 4)" > /dev/null
    echo "── Running gf_chip_smoke_test"
    "$BUILD_DIR/gf_chip_smoke_test" || return 1
    echo
    echo "── Building gf_chip_pool_smoke_test"
    cmake --build "$BUILD_DIR" --target gf_chip_pool_smoke_test -j"$(nproc 2>/dev/null || echo 4)" > /dev/null
    echo "── Running gf_chip_pool_smoke_test"
    "$BUILD_DIR/gf_chip_pool_smoke_test"
}

# ── User .gfpd graphs ─────────────────────────────────────────────────────────

run_graph() {
    echo
    echo "── Building gf_graph_smoke_test"
    cmake --build "$BUILD_DIR" --target gf_graph_smoke_test -j"$(nproc 2>/dev/null || echo 4)" > /dev/null
    echo "── Running gf_graph_smoke_test"
    "$BUILD_DIR/gf_graph_smoke_test"
}

# ── Cabinet impulse responses ─────────────────────────────────────────────────

run_convolver() {
    echo
    echo "── Building gf_convolver_smoke_test"
    cmake --build "$BUILD_DIR" --target gf_convolver_smoke_test -j"$(nproc 2>/dev/null || echo 4)" > /dev/null
    echo "── Running gf_convolver_smoke_test"
    "$BUILD_DIR/gf_convolver_smoke_test"
}

# ── Overdub latency alignment ─────────────────────────────────────────────────

run_latency() {
    echo
    echo "── Building gf_latency_smoke_test"
    cmake --build "$BUILD_DIR" --target gf_latency_smoke_test -j"$(nproc 2>/dev/null || echo 4)" > /dev/null
    echo "── Running gf_latency_smoke_test"
    "$BUILD_DIR/gf_latency_smoke_test"
}

# ── Rehearsal engine ──────────────────────────────────────────────────────────

run_timestretch() {
    echo
    echo "── Building gf_timestretch_smoke_test"
    cmake --build "$BUILD_DIR" --target gf_timestretch_smoke_test -j"$(nproc 2>/dev/null || echo 4)" > /dev/null
    echo "── Running gf_timestretch_smoke_test"
    "$BUILD_DIR/gf_timestretch_smoke_test"
}

run_rehearsal() {
    echo
    echo "── Building gf_rehearsal_smoke_test"
    cmake --build "$BUILD_DIR" --target gf_rehearsal_smoke_test -j"$(nproc 2>/dev/null || echo 4)" > /dev/null
    echo "── Running gf_rehearsal_smoke_test"
    "$BUILD_DIR/gf_rehearsal_smoke_test" "$(mktemp -d)"
}

# ── Direct USB output (device side) ───────────────────────────────────────────

run_uac() {
    echo
    echo "── Building gf_uac_smoke_test"
    cmake --build "$BUILD_DIR" --target gf_uac_smoke_test -j"$(nproc 2>/dev/null || echo 4)" > /dev/null
    echo "── Running gf_uac_smoke_test"
    "$BUILD_DIR/gf_uac_smoke_test"
}

# ── Dispatch ──────────────────────────────────────────────────────────────────

FAILED=0
case "$WHICH" in
    tuning)     run_tuning     || FAILED=1 ;;
    fft)        run_fft        || FAILED=1 ;;
    aec)        run_aec        || FAILED=1 ;;
    vocoder)    run_vocoder    || FAILED=1 ;;
    harmonizer) run_harmonizer || FAILED=1 ;;
    autotune)   run_autotune   || FAILED=1 ;;
    amp)        run_amp        || FAILED=1 ;;
    convolver)  run_convolver  || FAILED=1 ;;
    riff)       run_riff       || FAILED=1 ;;
    chip)       run_chip       || FAILED=1 ;;
    graph)      run_graph      || FAILED=1 ;;
    latency)    run_latency    || FAILED=1 ;;
    rehearsal)  run_rehearsal  || FAILED=1 ;;
    stretch)    run_timestretch || FAILED=1 ;;
    uac)        run_uac        || FAILED=1 ;;
    all)
        run_tuning     || FAILED=1
        run_fft        || FAILED=1
        run_aec        || FAILED=1
        run_vocoder    || FAILED=1
        run_harmonizer || FAILED=1
        run_autotune   || FAILED=1
        run_amp        || FAILED=1
        run_convolver  || FAILED=1
        run_riff       || FAILED=1
        run_chip       || FAILED=1
        run_graph      || FAILED=1
        run_latency    || FAILED=1
        run_rehearsal  || FAILED=1
        run_timestretch || FAILED=1
        run_uac        || FAILED=1
        ;;
    *)
        echo "usage: $0 [all|tuning|vocoder|harmonizer|autotune|amp|convolver|riff|chip|graph|latency|rehearsal|stretch|uac]" >&2
        exit 2
        ;;
esac

echo
if [ "$FAILED" -eq 0 ]; then
    echo "✓ smoke tests passed"
else
    echo "✗ smoke tests FAILED"
fi
exit "$FAILED"
