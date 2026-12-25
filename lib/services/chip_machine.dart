/// The vintage machines a MIDI file can be played on, as a chiptune cover.
///
/// A real machine of the 80s and 90s had a handful of voices, each built
/// for one job: two pulse waves for the tunes, a triangle for the bass, a
/// noise for the drums. A song written for a band of twelve does not fit,
/// and fitting it is what makes a chiptune sound like one. So instead of
/// giving each track of the file a chip sound of its own, the import puts
/// the song *into* a machine: each track takes one of the machine's voices
/// (the drums the noise, the bass the triangle, the tune the first pulse),
/// what has no room is left out, and a track of chords squeezed onto one
/// voice is played as the fast arpeggio of the trackers, or as its top
/// note alone.
///
/// Pure: [assignToMachine] proposes, [MachineCast] holds the player's
/// changes, and the import turns the cast into Chip modules.
library;

import '../l10n/app_localizations.dart';
import '../models/chip_model.dart';
import '../models/sequencer.dart';
import '../widgets/rack/chip_presets.dart';
import 'gfpa_android_bindings.dart' show kMaxChips;
import 'midi_import_plan.dart';

/// A machine of the import screen. Each is named, on screen, by a nod to
/// what everyone played on it (never by a brand), and built from the chips
/// it had.
enum ChipMachine {
  /// 8-bit home console: two pulses, a triangle, a noise (2A03).
  plumbers(ChipModel.nes2a03),

  /// 8-bit handheld: the same, with a drawn wave for the bass (LR35902).
  bricks(ChipModel.lr35902),

  /// The rival 8-bit console: three squares and a noise (SN76489).
  rival(ChipModel.sn76489),

  /// Tape-loading home computers: three squares sharing one noise
  /// (AY-3-8910). The drums take one of the three.
  tapes(ChipModel.ay8910),

  /// The singing home computer: three voices of waves and a filter (6581).
  singing(ChipModel.sid6581),

  /// 16-bit console: six FM voices, plus the squares and noise of a second
  /// chip (YM2612 + SN76489).
  hedgehogs(ChipModel.ym2612),

  /// PC sound card: nine FM voices (YM3812). The drums take one of them.
  floppy(ChipModel.ym3812);

  const ChipMachine(this.model);

  /// The machine's main chip: its colour on screen.
  final ChipModel model;

  /// The part numbers of its chips, as the card shows them.
  String get chips => this == hedgehogs
      ? '${ChipModel.ym2612.label} + ${ChipModel.sn76489.label}'
      : model.label;

  /// Its voices, in the order the screen lists them.
  List<MachineVoice> get voices => switch (this) {
        plumbers => _console(ChipModel.nes2a03, ChipChannel.pulse, ChipChannel.triangle),
        bricks => _console(ChipModel.lr35902, ChipChannel.pulse, ChipChannel.wave),
        rival => _console(ChipModel.sn76489, ChipChannel.square, ChipChannel.square),
        tapes => [
            for (var i = 0; i < 3; i++)
              MachineVoice(ChipModel.ay8910, ChipChannel.square, i + 1, _threeRoles[i], kit: true),
          ],
        singing => [
            for (var i = 0; i < 3; i++)
              MachineVoice(ChipModel.sid6581, ChipChannel.voice, i + 1, _threeRoles[i], kit: true),
          ],
        hedgehogs => [
            for (var i = 0; i < 6; i++)
              MachineVoice(ChipModel.ym2612, ChipChannel.fm, i + 1, _roleAt(i)),
            for (var i = 0; i < 3; i++)
              MachineVoice(ChipModel.sn76489, ChipChannel.square, i + 1, null),
            const MachineVoice(ChipModel.sn76489, ChipChannel.noise, 0, MachineRole.drums),
          ],
        floppy => [
            for (var i = 0; i < 9; i++)
              MachineVoice(ChipModel.ym3812, ChipChannel.fm, i + 1, _roleAt(i), kit: true),
          ],
      };

  /// Whether one of its voices is a noise, kept for the drums. Without
  /// one, the drums take a tone voice and play the Chip's kit on it.
  bool get hasNoise => voices.any((v) => v.channel == ChipChannel.noise);
}

/// The 8-bit consoles' four voices: a tune, a harmony, a bass, a noise.
List<MachineVoice> _console(ChipModel model, ChipChannel tone, ChipChannel bass) => [
      MachineVoice(model, tone, 1, MachineRole.melody),
      MachineVoice(model, tone, 2, MachineRole.harmony),
      MachineVoice(model, bass, tone == bass ? 3 : 0, MachineRole.bass),
      MachineVoice(model, ChipChannel.noise, 0, MachineRole.drums),
    ];

/// The jobs of a three-voice machine's voices: the tune, the bass, and the
/// third for the harmony or, as there is no noise, the drums.
const List<MachineRole?> _threeRoles = [MachineRole.melody, MachineRole.bass, null];

/// The job of the [index]th voice of a machine whose voices are all alike:
/// the first plays the tune, the second the harmony, the third the bass.
MachineRole? _roleAt(int index) => switch (index) {
      0 => MachineRole.melody,
      1 => MachineRole.harmony,
      2 => MachineRole.bass,
      _ => null,
    };

/// What a voice of a machine is usually given.
enum MachineRole { melody, harmony, bass, drums }

/// One voice of a machine: a channel of one of its chips.
class MachineVoice {
  /// The chip it belongs to.
  final ChipModel model;

  /// The kind of channel: pulse, square, triangle, wave, noise, FM, voice.
  final ChipChannel channel;

  /// Its number among the machine's voices of the same kind (pulse 1,
  /// pulse 2), 0 when it is the only one.
  final int number;

  /// What it is usually given, or null for a voice like any other.
  final MachineRole? role;

  /// Whether the drums can play on it, as the Chip's kit: on a machine
  /// with no noise, a tone voice gives itself to them.
  final bool kit;

  /// Creates a voice.
  const MachineVoice(this.model, this.channel, this.number, this.role, {this.kit = false});

  /// Whether only drums can play on it: the noise.
  bool get drumsOnly => channel == ChipChannel.noise;
}

/// How a track of chords plays when its voices are fewer than its notes.
enum ChordMode {
  /// The fast arpeggio: one note of the chord per frame, the chiptune way.
  arpeggio,

  /// Only the highest note of each chord: a clean line.
  topNote,

  /// The chord itself, on as many voices as the track holds (FM machines).
  voices,
}

/// Facts about a track of the file that the import goes by.
class TrackShape {
  /// Its average pitch, as a MIDI note.
  final double meanPitch;

  /// Whether it plays chords: notes struck together, often enough.
  final bool chords;

  /// The most notes it strikes at once.
  final int maxChord;

  const TrackShape._(this.meanPitch, this.chords, this.maxChord);

  /// Works out the shape of [voice].
  factory TrackShape.of(MidiImportVoice voice) {
    final notes = voice.notes;
    if (notes.isEmpty) return const TrackShape._(60, false, 0);
    final mean = notes.map((n) => n.pitch).reduce((a, b) => a + b) / notes.length;
    final groups = _strikes(notes);
    final together = groups.where((g) => g.length > 1).fold(0, (s, g) => s + g.length);
    final widest = groups.map((g) => g.length).reduce((a, b) => a > b ? a : b);
    // A chord now and then (a final one, a grace note) is not a chord
    // track: a fifth of the notes struck with others is.
    final chords = !voice.isDrums && together >= notes.length / 5;
    return TrackShape._(mean, chords, widest);
  }
}

/// Notes struck within this many beats of each other count as one chord.
const double _kTogether = 1 / 32;

/// [notes] gathered into strikes: the notes that start together.
List<List<ClipNote>> _strikes(List<ClipNote> notes) {
  final sorted = [...notes]..sort((a, b) => a.start.compareTo(b.start));
  final groups = <List<ClipNote>>[];
  for (final n in sorted) {
    if (groups.isNotEmpty && n.start - groups.last.first.start < _kTogether) {
      groups.last.add(n);
    } else {
      groups.add([n]);
    }
  }
  return groups;
}

/// Who plays on each voice of a machine, and how: what the screen shows
/// and changes. [holders] has one entry per voice of [machine]; a track
/// of chords on an FM machine may hold several.
class MachineCast {
  /// The machine.
  final ChipMachine machine;

  /// For each voice of the machine, the index of the file's track on it,
  /// or null for a voice left empty.
  final List<int?> holders;

  /// How each track of chords plays, by its index.
  final Map<int, ChordMode> chordModes;

  /// The Chip sound each track plays, by its index.
  final Map<int, String> presets;

  /// How many tracks can be placed: each becomes a Chip module, and the
  /// rack plays only so many (see `RackState.chipSlotsLeft`). A machine
  /// with more voices than that keeps the rest empty.
  final int slots;

  /// Whether the tracks with no room merge into placed ones, rather than
  /// being left out.
  final bool merge;

  /// With [merge], the track each left-out track plays with, by index:
  /// its notes join that track's Chip, which plays them all as one fast
  /// arpeggio. [kKeptOut] for a track the player keeps out after all.
  final Map<int, int> merges;

  /// Creates a cast.
  const MachineCast({
    required this.machine,
    required this.holders,
    required this.chordModes,
    required this.presets,
    this.slots = kMaxChips,
    this.merge = false,
    this.merges = const {},
  });

  /// The tracks merged into [host], in the file's order.
  List<int> mergedInto(int host) => [
        for (final e in merges.entries)
          if (e.value == host) e.key,
      ]..sort();

  /// The placed tracks [track] can merge into: drums only with drums; a
  /// tune or a chord part with any melodic track but the bass, which keeps
  /// its line clean, unless [track] is a bass too.
  List<int> hostsFor(int track, List<MidiImportVoice> tracks) {
    final mine = tracks[track];
    final family = trackFamily(mine);
    return [
      for (final h in placed)
        if (tracks[h].isDrums == mine.isDrums &&
            (mine.isDrums || family == TrackFamily.bass || trackFamily(tracks[h]) != TrackFamily.bass))
          h,
    ];
  }

  /// The cast with merging turned [on] or off: on, each track with no room
  /// is proposed the placed track nearest its kind ([proposeHost]).
  MachineCast withMerge(AppLocalizations l10n, bool on, List<MidiImportVoice> tracks) => MachineCast(
        machine: machine,
        holders: holders,
        chordModes: chordModes,
        presets: presets,
        slots: slots,
        merge: on,
        merges: const {},
      )._refitted(l10n, tracks);

  /// The cast with [track] merged into [host], or kept out for null. A
  /// host already full gives its guest the place [track] leaves (or keeps
  /// it out when [track] had none, or it cannot play there).
  MachineCast withHost(int track, int? host, List<MidiImportVoice> tracks) {
    final next = {...merges, track: host ?? kKeptOut};
    final before = merges[track];
    final guests = host == null ? const <int>[] : mergedInto(host);
    for (final g in guests) {
      if (g == track || guests.length < kGuestsPerVoice) continue;
      final back = before != null && before != kKeptOut && hostsFor(g, tracks).contains(before);
      next[g] = back ? before : kKeptOut;
    }
    return MachineCast(
      machine: machine,
      holders: holders,
      chordModes: chordModes,
      presets: presets,
      slots: slots,
      merge: merge,
      merges: next,
    );
  }

  /// The merges as they stand after a change of [holders]: a choice that
  /// still holds is kept, each new track with no room is given a host.
  /// A voice takes at most [kGuestsPerVoice] of them, the busiest first:
  /// the rest stay out.
  Map<int, int> _merges(List<MidiImportVoice> tracks) {
    if (!merge) return const {};
    final out = <int, int>{};
    final left = leftOut(tracks.length)
      ..sort((a, b) => tracks[b].notes.length.compareTo(tracks[a].notes.length));
    bool hasRoom(int h) => out.values.where((v) => v == h).length < kGuestsPerVoice;
    // The player's choices first, while their host has room.
    for (final t in left) {
      final kept = merges[t];
      if (kept == kKeptOut) out[t] = kKeptOut;
      if (kept == null || kept == kKeptOut) continue;
      if (hostsFor(t, tracks).contains(kept) && hasRoom(kept)) out[t] = kept;
    }
    // Then a host for each other track, among those with room. One with
    // none stays out without a choice recorded, to be given a host when
    // one frees up.
    for (final t in left) {
      if (out.containsKey(t)) continue;
      final host = proposeHost(tracks, t, [for (final h in hostsFor(t, tracks)) if (hasRoom(h)) h]);
      if (host != null) out[t] = host;
    }
    return out;
  }

  /// The voices [track] holds, by index in the machine's voices.
  List<int> voicesOf(int track) => [
        for (final (i, holder) in holders.indexed)
          if (holder == track) i,
      ];

  /// The tracks placed on a voice, in the order of their first voice.
  List<int> get placed {
    final out = <int>[];
    for (final h in holders) {
      if (h != null && !out.contains(h)) out.add(h);
    }
    return out;
  }

  /// Voices with a track on them.
  int get used => holders.where((h) => h != null).length;

  /// Whether as many tracks are placed as the rack has Chips left.
  bool get full => placed.length >= slots;

  /// Whether [track] can go on voice [voice]: it [fits] there, and it adds
  /// no Chip past the rack's [slots]. A track already placed only moves,
  /// and one taking a held voice pushes the holder out: neither adds one.
  bool canPut(int voice, int track, MidiImportVoice shape) {
    if (!fits(voice, shape)) return false;
    return placed.contains(track) || holders[voice] != null || !full;
  }

  /// The tracks, of [tracks] in the file, that found no voice.
  List<int> leftOut(int tracks) => [
        for (var t = 0; t < tracks; t++)
          if (!holders.contains(t)) t,
      ];

  /// Whether [track] can play on voice [voice]: only drums on the noise,
  /// and drums only where the machine lets them.
  bool fits(int voice, MidiImportVoice track) {
    final v = machine.voices[voice];
    if (v.drumsOnly) return track.isDrums;
    return !track.isDrums || v.kit;
  }

  /// The cast with [track] on voice [voice] (or the voice emptied, for
  /// null). The track that was there takes the voice [track] leaves, when
  /// it can play there, or is left out. A chord spread on several voices
  /// gathers back on one: the chord modes are worked out again.
  MachineCast put(AppLocalizations l10n, int voice, int? track, List<MidiImportVoice> tracks) {
    final before = holders[voice];
    if (track == before) return this;
    if (track != null && !canPut(voice, track, tracks[track])) return this;
    final next = [...holders];
    final from = track == null ? const <int>[] : voicesOf(track);
    if (before != null) {
      for (final v in voicesOf(before)) {
        next[v] = null;
      }
    }
    for (final v in from) {
      next[v] = null;
    }
    next[voice] = track;
    // A swap: the pushed-out track moves to the voice the other one left.
    if (before != null) {
      for (final v in from) {
        if (v != voice && fits(v, tracks[before])) {
          next[v] = before;
          break;
        }
      }
    }
    return MachineCast(
      machine: machine,
      holders: next,
      chordModes: chordModes,
      presets: presets,
      slots: slots,
      merge: merge,
      merges: merges,
    )._refitted(l10n, tracks);
  }

  /// The cast with [mode] for the chords of [track]. More voices for the
  /// chord (FM machines) are taken from the empty ones; fewer give them
  /// back.
  MachineCast withChordMode(
    AppLocalizations l10n,
    int track,
    ChordMode mode,
    List<MidiImportVoice> tracks,
  ) {
    final next = [...holders];
    final mine = voicesOf(track);
    if (mode != ChordMode.voices) {
      for (final v in mine.skip(1)) {
        next[v] = null;
      }
    } else {
      _widen(next, track, TrackShape.of(tracks[track]).maxChord);
    }
    return MachineCast(
      machine: machine,
      holders: next,
      chordModes: {...chordModes, track: mode},
      presets: presets,
      slots: slots,
      merge: merge,
      merges: merges,
    )._refitted(l10n, tracks);
  }

  /// The cast with [track] playing the preset [presetId].
  MachineCast withPreset(int track, String presetId) => MachineCast(
        machine: machine,
        holders: holders,
        chordModes: chordModes,
        presets: {...presets, track: presetId},
        slots: slots,
        merge: merge,
        merges: merges,
      );

  /// Gives every placed track a sound that its voice can play, and a
  /// chord mode when it plays chords.
  MachineCast _refitted(AppLocalizations l10n, List<MidiImportVoice> tracks) {
    final presets = <int, String>{};
    final modes = <int, ChordMode>{};
    for (final t in placed) {
      final voice = machine.voices[voicesOf(t).first];
      final kept = this.presets[t];
      presets[t] = kept != null && voicePresets(l10n, voice).contains(kept)
          ? kept
          : defaultPreset(l10n, voice, tracks[t]);
      if (!TrackShape.of(tracks[t]).chords) continue;
      final mode = chordModes[t] ?? ChordMode.arpeggio;
      modes[t] = mode == ChordMode.voices && voicesOf(t).length < 2
          ? ChordMode.arpeggio
          : mode;
    }
    return MachineCast(
      machine: machine,
      holders: holders,
      chordModes: modes,
      presets: presets,
      slots: slots,
      merge: merge,
      merges: _merges(tracks),
    );
  }

  /// Puts [track] on up to three empty FM voices next to its own, at most
  /// [notes] in all: a chord of three plays as three voices.
  void _widen(List<int?> next, int track, int notes) {
    final want = notes.clamp(1, 3) - next.where((h) => h == track).length;
    var added = 0;
    for (var v = 0; v < next.length && added < want; v++) {
      if (next[v] != null) continue;
      if (machine.voices[v].channel != ChipChannel.fm) continue;
      next[v] = track;
      added++;
    }
  }

  /// Whether [track] could play its chords on several voices: an FM voice
  /// with another empty one, or several already.
  bool canWiden(int track) {
    final mine = voicesOf(track);
    if (mine.isEmpty) return false;
    if (machine.voices[mine.first].channel != ChipChannel.fm) return false;
    if (mine.length > 1) return true;
    for (final (i, h) in holders.indexed) {
      if (h == null && machine.voices[i].channel == ChipChannel.fm) return true;
    }
    return false;
  }
}

/// A [MachineCast.merges] value: the player keeps this track out. A track
/// out for want of a voice with room has no entry.
const int kKeptOut = -1;

/// How many left-out tracks one voice takes when merging: past two tracks
/// on one voice, the arpeggio turns to mush.
const int kGuestsPerVoice = 1;

/// What a track plays, for merging like with like.
enum TrackFamily {
  /// A bass line: a bass program, or low on average.
  bass,

  /// A tune: brass, reeds, pipes and synth leads.
  lead,

  /// The rest: pianos, organs, guitars, strings, choirs, pads.
  harmony,
}

/// The family of [track], from its General MIDI program and its range.
TrackFamily trackFamily(MidiImportVoice track) {
  final program = track.program;
  if ((program >= 32 && program <= 39) || TrackShape.of(track).meanPitch < 48) {
    return TrackFamily.bass;
  }
  if (program >= 56 && program <= 87) return TrackFamily.lead;
  return TrackFamily.harmony;
}

/// The host proposed for [track] among [hosts]: one of its family, else
/// any, the nearest in range.
int? proposeHost(List<MidiImportVoice> tracks, int track, List<int> hosts) {
  if (hosts.isEmpty) return null;
  final family = trackFamily(tracks[track]);
  final same = [for (final h in hosts) if (trackFamily(tracks[h]) == family) h];
  final pool = same.isEmpty ? hosts : same;
  final mean = TrackShape.of(tracks[track]).meanPitch;
  double gap(int h) => (TrackShape.of(tracks[h]).meanPitch - mean).abs();
  return pool.reduce((a, b) => gap(b) < gap(a) ? b : a);
}

/// The cast proposed for [tracks] on [machine]: the drums on the noise
/// (or the last voice of a machine without one), the lowest track on the
/// bass voice, the highest on the first, then the busiest tracks on what
/// is left. On FM machines, voices still empty go to the chords. At most
/// [slots] tracks are placed, the Chips the rack has left: the most
/// important first, so the drums and the bass are never the ones dropped.
MachineCast assignToMachine(
  AppLocalizations l10n,
  ChipMachine machine,
  List<MidiImportVoice> tracks, {
  int slots = kMaxChips,
}) {
  final holders = List<int?>.filled(machine.voices.length, null);
  final shapes = [for (final t in tracks) TrackShape.of(t)];
  final melodic = [
    for (var t = 0; t < tracks.length; t++)
      if (!tracks[t].isDrums) t,
  ];
  final bass = _lowest(melodic, shapes);
  var placed = 0;
  for (final t in _byImportance(tracks, shapes, melodic, bass)) {
    // Each placed track is a Chip module: stop at what the rack can play.
    if (placed >= slots) break;
    final v = _voiceFor(machine, holders, tracks[t], isBass: t == bass);
    if (v == null) continue;
    holders[v] = t;
    placed++;
  }
  var cast = MachineCast(
    machine: machine,
    holders: holders,
    chordModes: const {},
    presets: const {},
    slots: slots,
  )._refitted(l10n, tracks);
  // Spare FM voices: the chords take them, in the order they were placed.
  for (final t in cast.placed) {
    if (!shapes[t].chords || !cast.canWiden(t)) continue;
    cast = cast.withChordMode(l10n, t, ChordMode.voices, tracks);
  }
  return cast;
}

/// The tracks in the order they claim a voice: the drums, the [bass], the
/// tune, then the others busiest first.
List<int> _byImportance(
  List<MidiImportVoice> tracks,
  List<TrackShape> shapes,
  List<int> melodic,
  int? bass,
) {
  final rest = [for (final t in melodic) if (t != bass) t];
  final tune = _highest(rest, tracks, shapes);
  final others = [for (final t in rest) if (t != tune) t]
    ..sort((a, b) => tracks[b].notes.length.compareTo(tracks[a].notes.length));
  return [
    for (var t = 0; t < tracks.length; t++)
      if (tracks[t].isDrums) t,
    if (bass != null) bass,
    if (tune != null) tune,
    ...others,
  ];
}

/// The bass among [tracks]: the lowest on average, if low enough to be one
/// (below the G under middle C).
int? _lowest(List<int> tracks, List<TrackShape> shapes) {
  int? best;
  for (final t in tracks) {
    if (best == null || shapes[t].meanPitch < shapes[best].meanPitch) best = t;
  }
  return best != null && shapes[best].meanPitch < 55 ? best : null;
}

/// The tune among [candidates]: the highest on average, among tracks with
/// a fair share of notes, a third of the busiest's (a few high bells are
/// not the tune).
int? _highest(List<int> candidates, List<MidiImportVoice> tracks, List<TrackShape> shapes) {
  if (candidates.isEmpty) return null;
  final most = candidates.map((t) => tracks[t].notes.length).reduce((a, b) => a > b ? a : b);
  int? best;
  for (final t in candidates) {
    if (tracks[t].notes.length < most / 3) continue;
    if (best == null || shapes[t].meanPitch > shapes[best].meanPitch) best = t;
  }
  return best;
}

/// The voice of [machine] that [track] takes, among those still empty in
/// [holders], or null when none suits it. The bass takes the bass voice;
/// the others fill from the first, keeping the bass voice for last.
int? _voiceFor(
  ChipMachine machine,
  List<int?> holders,
  MidiImportVoice track, {
  required bool isBass,
}) {
  final voices = machine.voices;
  final open = [
    for (var v = 0; v < voices.length; v++)
      if (holders[v] == null && !voices[v].drumsOnly) v,
  ];
  if (track.isDrums) {
    for (var v = 0; v < voices.length; v++) {
      if (holders[v] == null && voices[v].drumsOnly) return v;
    }
    // No noise: the last free voice that takes the kit, so that on three
    // voices the drums leave the tune and the bass theirs.
    final kits = [for (final v in open) if (voices[v].kit) v];
    return kits.isEmpty ? null : kits.last;
  }
  if (isBass) {
    for (final v in open) {
      if (voices[v].role == MachineRole.bass) return v;
    }
  }
  for (final v in open) {
    if (voices[v].role != MachineRole.bass) return v;
  }
  return open.isEmpty ? null : open.first;
}

// ── Sounds ────────────────────────────────────────────────────────────────────

/// The Chip presets [voice] can play: those of its channel, and the drum
/// kit where the voice gives itself to the drums.
List<String> voicePresets(AppLocalizations l10n, MachineVoice voice) => [
      for (final p in chipPresets(l10n, voice.model))
        if (_fits(p.channelFor(voice.model), voice)) p.id,
    ];

/// Whether a preset playing [channel] plays on [voice].
bool _fits(ChipChannel channel, MachineVoice voice) {
  if (voice.drumsOnly) return channel == ChipChannel.kit;
  if (channel == ChipChannel.kit) return voice.kit;
  return channel == voice.channel;
}

/// The sound [track] plays on [voice] unless the player picks another.
String defaultPreset(AppLocalizations l10n, MachineVoice voice, MidiImportVoice track) {
  final fits = voicePresets(l10n, voice);
  final wanted = track.isDrums ? const ['drums'] : _wanted(voice, track);
  for (final id in wanted) {
    if (fits.contains(id)) return id;
  }
  return fits.isEmpty ? 'lead' : fits.first;
}

/// The presets [track] would sound best on, by [voice]'s kind and the
/// instrument the file asks for, best first.
List<String> _wanted(MachineVoice voice, MidiImportVoice track) {
  final family = track.program ~/ 8; // General MIDI: 16 families of 8
  final low = TrackShape.of(track).meanPitch < 55;
  switch (voice.channel) {
    case ChipChannel.triangle || ChipChannel.wave:
      return const ['bass', 'bass_pluck'];
    case ChipChannel.fm:
      return low ? const ['fm_bass', 'fm_slap'] : _fmByFamily(family);
    case ChipChannel.voice:
      return low ? const ['sid_bass', 'sid_bass_pluck'] : _sidByFamily(family);
    default:
      if (low) return const ['bass_pulse', 'bass_buzz', 'bass'];
      return voice.role == MachineRole.harmony || TrackShape.of(track).chords
          ? const ['lead_soft', 'lead']
          : const ['lead', 'lead_thin'];
  }
}

/// FM presets for a General MIDI family, best first.
List<String> _fmByFamily(int family) => switch (family) {
      0 => const ['fm_epiano', 'fm_piano'],
      1 => const ['fm_vibes', 'fm_marimba'],
      2 => const ['fm_organ'],
      3 => const ['fm_guitar'],
      4 => const ['fm_bass'],
      5 || 6 => const ['fm_strings', 'fm_pad'],
      7 => const ['fm_brass', 'fm_synth_brass'],
      8 || 9 => const ['fm_flute', 'fm_lead_bright'],
      10 => const ['fm_lead_square', 'fm_lead_bright'],
      11 => const ['fm_pad', 'fm_strings'],
      14 => const ['fm_bell', 'fm_vibes'],
      _ => const ['fm_lead_bright', 'fm_metal'],
    };

/// 6581 presets for a General MIDI family, best first.
List<String> _sidByFamily(int family) => switch (family) {
      2 => const ['sid_organ'],
      5 || 6 || 11 => const ['sid_pad', 'sid_pad_pwm'],
      7 => const ['sid_brass'],
      1 || 14 => const ['sid_bell'],
      _ => const ['sid_lead', 'sid_lead_soft'],
    };

// ── Notes ─────────────────────────────────────────────────────────────────────

/// [notes] fitted to [voices] voices the way [mode] says: the top note of
/// each chord, or at most [voices] notes struck at once (the highest).
/// The arpeggio keeps every note: the Chip plays the held ones in turn.
/// A line on one voice is made monophonic, each note ending where the next
/// one starts, as a chip channel plays them.
List<ClipNote> fitNotes(List<ClipNote> notes, ChordMode? mode, int voices) {
  if (mode == ChordMode.arpeggio) return notes;
  final keep = mode == ChordMode.voices ? voices : 1;
  final kept = <ClipNote>[
    for (final strike in _strikes(notes))
      ...([...strike]..sort((a, b) => b.pitch.compareTo(a.pitch))).take(keep),
  ];
  if (keep > 1) return kept;
  return _monophonic(kept);
}

/// A drum track fitted to one chip voice: the kit plays one drum at a time,
/// so of the drums struck together only the one that carries the groove is
/// kept, the way a chiptune drummer writes it: the kick, then the snare,
/// the toms, the rest, and the cymbals and hats last. Keeping the highest
/// note, as for a tune, kept the hats and dropped every kick under them.
List<ClipNote> fitDrums(List<ClipNote> notes) => [
      for (final strike in _strikes(notes))
        strike.reduce((a, b) => drumRank(b.pitch) < drumRank(a.pitch) ? b : a),
    ];

/// How much General MIDI drum [key] matters to the groove, 0 most: kicks,
/// snares and claps, toms, other percussion, then cymbals and hats.
int drumRank(int key) {
  if (key == 35 || key == 36) return 0; // kicks
  if (key == 38 || key == 40 || key == 37 || key == 39) return 1; // snares, side stick, clap
  if (const {41, 43, 45, 47, 48, 50}.contains(key)) return 2; // toms
  if (const {42, 44, 46, 49, 51, 52, 53, 55, 57, 59}.contains(key)) return 4; // hats, cymbals
  return 3; // the other percussion, and keys outside the kit
}

/// [line] with each note cut where the next one starts.
List<ClipNote> _monophonic(List<ClipNote> line) {
  final out = <ClipNote>[];
  for (final (i, n) in line.indexed) {
    final next = i + 1 < line.length ? line[i + 1].start : double.infinity;
    final end = n.start + n.length;
    out.add(end <= next ? n : _cutAt(n, next));
  }
  return out;
}

/// [n] ending at [end].
ClipNote _cutAt(ClipNote n, double end) => ClipNote(
      start: n.start,
      length: (end - n.start).clamp(1 / 64, n.length),
      pitch: n.pitch,
      velocity: n.velocity,
      channel: n.channel,
      offVelocity: n.offVelocity,
    );
