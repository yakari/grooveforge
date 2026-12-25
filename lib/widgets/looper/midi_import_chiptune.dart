/// The chiptune side of the MIDI import: the machines to pick from, the
/// voices of the one picked with the track each plays, and the Free mix,
/// where each track gets any chip and sound.
library;

import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../models/chip_model.dart';
import '../../services/chip_machine.dart';
import '../../services/midi_import_plan.dart';
import '../rack/chip_presets.dart';

/// Secondary text.
const Color _kMuted = Color(0xFFA6A6B8);

/// A card's background.
const Color _kCardBg = Color(0xFF1A1A22);

/// A card's border.
const Color _kBorder = Color(0xFF2A2A3F);

/// The Free mix's colour: no chip's own.
const Color kFreeMixColor = Color(0xFFFFD8A6);

/// The name of [machine] on screen: a nod to what was played on it.
String machineName(AppLocalizations l10n, ChipMachine machine) => switch (machine) {
      ChipMachine.plumbers => l10n.chipMachinePlumbers,
      ChipMachine.bricks => l10n.chipMachineBricks,
      ChipMachine.rival => l10n.chipMachineRival,
      ChipMachine.tapes => l10n.chipMachineTapes,
      ChipMachine.singing => l10n.chipMachineSinging,
      ChipMachine.hedgehogs => l10n.chipMachineHedgehogs,
      ChipMachine.floppy => l10n.chipMachineFloppy,
    };

/// What [machine] sounds like, under its name.
String _machineSub(AppLocalizations l10n, ChipMachine machine) => switch (machine) {
      ChipMachine.plumbers => l10n.chipMachinePlumbersSub,
      ChipMachine.bricks => l10n.chipMachineBricksSub,
      ChipMachine.rival => l10n.chipMachineRivalSub,
      ChipMachine.tapes => l10n.chipMachineTapesSub,
      ChipMachine.singing => l10n.chipMachineSingingSub,
      ChipMachine.hedgehogs => l10n.chipMachineHedgehogsSub,
      ChipMachine.floppy => l10n.chipMachineFloppySub,
    };

/// A track's name: the file's, or "Track 3".
String importTrackName(AppLocalizations l10n, List<MidiImportVoice> tracks, int t) =>
    tracks[t].name ?? l10n.midiImportTrackUnnamed(t + 1);

/// "Pulse 1", "Triangle": a voice of a machine, as the screen names it.
String machineVoiceName(AppLocalizations l10n, MachineVoice voice) {
  final channel = chipChannelName(l10n, voice.channel);
  return voice.number == 0 ? channel : l10n.midiImportVoiceName(channel, voice.number);
}

/// The voices [held] of [machine] as one name: "FM 2–4" for a chord on
/// three, the voice's own name for one.
String _voicesName(AppLocalizations l10n, ChipMachine machine, List<int> held) {
  final first = machine.voices[held.first];
  if (held.length == 1) return machineVoiceName(l10n, first);
  final last = machine.voices[held.last];
  return l10n.midiImportVoiceSpan(
    chipChannelName(l10n, first.channel),
    first.number,
    last.number,
  );
}

/// What a voice is usually given, in words.
String _roleName(AppLocalizations l10n, MachineRole role) => switch (role) {
      MachineRole.melody => l10n.midiImportRoleMelody,
      MachineRole.harmony => l10n.midiImportRoleHarmony,
      MachineRole.bass => l10n.midiImportRoleBass,
      MachineRole.drums => l10n.midiImportRoleDrums,
    };

/// Small squares, one per voice: a machine's size at a glance.
class _Pips extends StatelessWidget {
  /// The colour of each, in order; null for an empty voice.
  final List<Color?> colors;

  const _Pips(this.colors);

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final c in colors)
          Container(
            width: 11,
            height: 11,
            margin: const EdgeInsets.only(right: 3),
            decoration: BoxDecoration(
              color: c ?? const Color(0xFF2E2E3A),
              borderRadius: BorderRadius.circular(3),
            ),
          ),
      ],
    );
  }
}

/// The voices of [machine], in its chips' colours.
List<Color> _machinePips(ChipMachine machine) => [
      for (final v in machine.voices) v.model.color,
    ];

// ── Machines ──────────────────────────────────────────────────────────────────

/// The machines to pick from, and the Free mix last. [selected] is the
/// one picked, null with [free] for the Free mix.
class ChipMachineCards extends StatelessWidget {
  /// The machine picked, if any.
  final ChipMachine? selected;

  /// Whether the Free mix is picked.
  final bool free;

  /// Called with the machine tapped, or null for the Free mix.
  final ValueChanged<ChipMachine?> onPick;

  /// Creates the list.
  const ChipMachineCards({
    super.key,
    required this.selected,
    required this.free,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final m in ChipMachine.values)
          _MachineCard(
            name: machineName(l10n, m),
            chips: m.chips,
            sub: _machineSub(l10n, m),
            voices: l10n.midiImportVoiceCount(m.voices.length),
            color: m.model.color,
            pips: _machinePips(m),
            selected: !free && selected == m,
            onTap: () => onPick(m),
          ),
        _MachineCard(
          name: l10n.chipMachineFree,
          chips: null,
          sub: l10n.chipMachineFreeSub,
          voices: l10n.midiImportNoLimit,
          color: kFreeMixColor,
          pips: const [],
          selected: free,
          onTap: () => onPick(null),
        ),
      ],
    );
  }
}

/// One machine: its colour, its name and size, what it sounds like, and
/// once picked its voices.
class _MachineCard extends StatelessWidget {
  final String name;

  /// The part numbers of its chips, or null for the Free mix.
  final String? chips;
  final String sub;
  final String voices;
  final Color color;
  final List<Color> pips;
  final bool selected;
  final VoidCallback onTap;

  const _MachineCard({
    required this.name,
    required this.chips,
    required this.sub,
    required this.voices,
    required this.color,
    required this.pips,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Semantics(
        selected: selected,
        button: true,
        child: Material(
          color: selected ? color.withValues(alpha: 0.14) : _kCardBg,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(color: selected ? color : _kBorder, width: selected ? 1.5 : 1),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
              child: IntrinsicHeight(child: _body()),
            ),
          ),
        ),
      ),
    );
  }

  /// The colour bar and the words.
  Widget _body() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          width: 5,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title(),
              const SizedBox(height: 2),
              _subtitle(),
              if (selected && pips.isNotEmpty) ...[
                const SizedBox(height: 6),
                _Pips(pips),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _title() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Expanded(
          child: Text(name, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
        ),
        const SizedBox(width: 8),
        Text(voices, style: const TextStyle(fontSize: 11.5, color: _kMuted, fontWeight: FontWeight.w600)),
      ],
    );
  }

  Widget _subtitle() {
    const style = TextStyle(fontSize: 11.5, height: 1.35, color: _kMuted);
    return Text.rich(
      TextSpan(
        style: style,
        children: [
          if (chips case final c?) ...[
            TextSpan(
              text: c,
              style: TextStyle(color: color, fontFamily: 'monospace', fontWeight: FontWeight.w700),
            ),
            const TextSpan(text: ' · '),
          ],
          TextSpan(text: sub),
        ],
      ),
    );
  }
}

/// The machine picked, folded to one line with a way back to the list: on
/// a phone, the voices then have the screen.
class ChipMachinePicked extends StatelessWidget {
  /// The machine, or null for the Free mix.
  final ChipMachine? machine;

  /// Opens the list again.
  final VoidCallback onChange;

  const ChipMachinePicked({super.key, required this.machine, required this.onChange});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final m = machine;
    final color = m?.model.color ?? kFreeMixColor;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  m == null ? l10n.chipMachineFree : machineName(l10n, m),
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
                if (m != null)
                  Text(
                    m.chips,
                    style: TextStyle(color: color, fontFamily: 'monospace', fontSize: 12, fontWeight: FontWeight.w700),
                  ),
              ],
            ),
          ),
          TextButton(onPressed: onChange, child: Text(l10n.midiImportChangeMachine)),
        ],
      ),
    );
  }
}

// ── The machine's voices ──────────────────────────────────────────────────────

/// The voices of the machine picked, each with the track it plays, the
/// track's sound and, for chords, how they play; then the tracks with no
/// room, each with a way to swap it in.
class MachineVoicesPanel extends StatelessWidget {
  /// The file's tracks.
  final List<MidiImportVoice> tracks;

  /// Who plays where.
  final MachineCast cast;

  /// Called with the cast changed.
  final ValueChanged<MachineCast> onCast;

  /// Creates the panel.
  const MachineVoicesPanel({
    super.key,
    required this.tracks,
    required this.cast,
    required this.onCast,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final left = cast.leftOut(tracks.length);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(l10n),
        if (cast.slots < cast.machine.voices.length) ..._budgetNote(l10n),
        const SizedBox(height: 8),
        for (final held in _rows()) _VoiceRow(panel: this, held: held),
        const SizedBox(height: 10),
        if (left.isEmpty)
          Text(l10n.midiImportAllPlaced, style: const TextStyle(color: _kMuted, fontSize: 12))
        else
          ..._leftOut(l10n, left),
      ],
    );
  }

  /// The title, the voices taken and their count.
  Widget _header(AppLocalizations l10n) {
    final voices = cast.machine.voices;
    return Row(
      children: [
        Expanded(
          child: Text(
            l10n.midiImportVoicesTitle,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
        ),
        _Pips([
          for (final (i, v) in voices.indexed)
            cast.holders[i] == null ? null : v.model.color,
        ]),
        const SizedBox(width: 6),
        Text(
          l10n.midiImportVoicesUsed(cast.used, voices.length),
          style: const TextStyle(fontWeight: FontWeight.w600, color: _kMuted),
        ),
      ],
    );
  }

  /// The line saying the rack plays only so many more Chips, when that is
  /// fewer than the machine's voices: why some stay empty.
  List<Widget> _budgetNote(AppLocalizations l10n) => [
        const SizedBox(height: 4),
        Text(
          l10n.midiImportChipBudget(cast.slots),
          key: const ValueKey('machine-chip-budget'),
          style: const TextStyle(color: _kMuted, fontSize: 12),
        ),
      ];

  /// The rows: one per voice, a track on several voices on one row.
  List<List<int>> _rows() {
    final rows = <List<int>>[];
    for (var v = 0; v < cast.holders.length; v++) {
      final holder = cast.holders[v];
      if (holder != null && v > 0 && cast.holders[v - 1] == holder) {
        rows.last.add(v);
      } else {
        rows.add([v]);
      }
    }
    return rows;
  }

  /// The tracks with no room, each with a menu of the voices to swap it
  /// onto.
  List<Widget> _leftOut(AppLocalizations l10n, List<int> left) {
    return [
      Text(
        l10n.midiImportLeftOut(left.length),
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 4),
      Text(
        cast.merge ? l10n.midiImportMergeHint : l10n.midiImportLeftOutHint,
        style: const TextStyle(color: _kMuted, fontSize: 12),
      ),
      _mergeSwitch(l10n),
      const SizedBox(height: 6),
      for (final t in left) _LeftOutRow(panel: this, track: t),
    ];
  }

  /// The switch that merges the tracks with no room into placed ones.
  Widget _mergeSwitch(AppLocalizations l10n) {
    return SwitchListTile(
      key: const ValueKey('machine-merge'),
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(l10n.midiImportMerge, style: const TextStyle(fontWeight: FontWeight.w600)),
      value: cast.merge,
      onChanged: (on) => onCast(cast.withMerge(l10n, on, tracks)),
    );
  }

  /// Puts [track] on voice [voice] (null empties it).
  void put(AppLocalizations l10n, int voice, int? track) =>
      onCast(cast.put(l10n, voice, track, tracks));
}

/// One voice (or a chord's voices) and its track.
class _VoiceRow extends StatelessWidget {
  final MachineVoicesPanel panel;

  /// The voices of the row, by index in the machine's.
  final List<int> held;

  const _VoiceRow({required this.panel, required this.held});

  MachineCast get _cast => panel.cast;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final track = _cast.holders[held.first];
    final voice = _cast.machine.voices[held.first];
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(10, 6, 8, 6),
      decoration: BoxDecoration(
        color: track == null ? Colors.transparent : _kCardBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: track == null ? const Color(0xFF3A3A4A) : _kBorder),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final label = _label(l10n, voice);
          final picker = _trackPicker(context, l10n, track);
          final extras = track == null ? const <Widget>[] : _extras(l10n, voice, track);
          if (box.maxWidth >= 640) {
            return Row(
              children: [
                SizedBox(width: 150, child: label),
                Expanded(flex: 5, child: picker),
                for (final e in extras) ...[const SizedBox(width: 10), Flexible(flex: 4, child: e)],
                if (extras.length < 2) const Spacer(flex: 4),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(children: [SizedBox(width: 104, child: label), Expanded(child: picker)]),
              // Under the voice, each on its own line: the chord choice
              // needs the width of a phone.
              for (final e in extras)
                Padding(padding: const EdgeInsets.only(top: 4), child: e),
            ],
          );
        },
      ),
    );
  }

  /// The voice's name and what it is usually given.
  Widget _label(AppLocalizations l10n, MachineVoice voice) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 30,
          decoration: BoxDecoration(color: voice.model.color, borderRadius: BorderRadius.circular(2)),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _voicesName(l10n, _cast.machine, held),
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
              if (voice.role case final r?)
                Text(_roleName(l10n, r), style: const TextStyle(fontSize: 11, color: _kMuted)),
              if (_guests(l10n) case final names?)
                Text(
                  l10n.midiImportMergedInto(names),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 11, color: kFreeMixColor),
                ),
            ],
          ),
        ),
      ],
    );
  }

  /// The names of the tracks merged into this voice's track, or null.
  String? _guests(AppLocalizations l10n) {
    final track = _cast.holders[held.first];
    if (track == null) return null;
    final guests = _cast.mergedInto(track);
    if (guests.isEmpty) return null;
    return guests.map((g) => importTrackName(l10n, panel.tracks, g)).join(', ');
  }

  /// The track on the voice, and the menu of every track that can play
  /// there (picking one already placed swaps them).
  Widget _trackPicker(BuildContext context, AppLocalizations l10n, int? track) {
    final tracks = panel.tracks;
    final fits = [
      for (var t = 0; t < tracks.length; t++)
        if (t == track || _cast.canPut(held.first, t, tracks[t])) t,
    ];
    return DropdownButton<int>(
      key: ValueKey('machine-voice-${held.first}'),
      value: track ?? -1,
      isExpanded: true,
      underline: const SizedBox.shrink(),
      onChanged: (t) => panel.put(l10n, held.first, t == null || t < 0 ? null : t),
      items: [
        for (final t in fits)
          DropdownMenuItem(
            value: t,
            child: Text(importTrackName(l10n, tracks, t), maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
        DropdownMenuItem(
          value: -1,
          child: Text(l10n.midiImportNoTrack, style: const TextStyle(color: _kMuted)),
        ),
      ],
    );
  }

  /// The track's sound and, for chords, how they play.
  List<Widget> _extras(AppLocalizations l10n, MachineVoice voice, int track) {
    return [
      _soundPicker(l10n, voice, track),
      if (_cast.chordModes[track] case final mode?) _chordPicker(l10n, track, mode),
    ];
  }

  /// The sounds the voice can play.
  Widget _soundPicker(AppLocalizations l10n, MachineVoice voice, int track) {
    final ids = voicePresets(l10n, voice);
    final current = _cast.presets[track];
    return DropdownButton<String>(
      value: ids.contains(current) ? current : null,
      isExpanded: true,
      isDense: true,
      hint: Text(l10n.midiImportSound),
      onChanged: (id) {
        if (id != null) panel.onCast(_cast.withPreset(track, id));
      },
      items: [
        for (final id in ids)
          DropdownMenuItem(
            value: id,
            child: Text(
              chipPresetById(l10n, voice.model, id)?.name ?? id,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
    );
  }

  /// Arpeggio, top note, or (on an FM machine) the chord on several
  /// voices.
  Widget _chordPicker(AppLocalizations l10n, int track, ChordMode mode) {
    final held = _cast.voicesOf(track).length;
    final widest = TrackShape.of(panel.tracks[track]).maxChord.clamp(2, 3);
    return SegmentedButton<ChordMode>(
      showSelectedIcon: false,
      style: const ButtonStyle(visualDensity: VisualDensity.compact),
      segments: [
        if (_cast.canWiden(track))
          ButtonSegment(
            value: ChordMode.voices,
            label: Text(l10n.midiImportChordVoices(mode == ChordMode.voices ? held : widest)),
          ),
        ButtonSegment(value: ChordMode.arpeggio, label: Text(l10n.midiImportChordArpeggio)),
        ButtonSegment(value: ChordMode.topNote, label: Text(l10n.midiImportChordTop)),
      ],
      selected: {mode},
      onSelectionChanged: (s) =>
          panel.onCast(_cast.withChordMode(l10n, track, s.first, panel.tracks)),
    );
  }
}

/// A track with no room, and the menu of the voices it can take.
class _LeftOutRow extends StatelessWidget {
  final MachineVoicesPanel panel;
  final int track;

  const _LeftOutRow({required this.panel, required this.track});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tracks = panel.tracks;
    final cast = panel.cast;
    final voice = tracks[track];
    final targets = [
      for (var v = 0; v < cast.holders.length; v++)
        if (cast.canPut(v, track, voice)) v,
    ];
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(12, 2, 4, 2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: const Color(0xFF3A3A4A)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(importTrackName(l10n, tracks, track), style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(
                  l10n.midiImportTrackInfo(voice.notes.length, voice.channel + 1),
                  style: const TextStyle(color: _kMuted, fontSize: 11),
                ),
                if (cast.merge) _hostPicker(l10n),
              ],
            ),
          ),
          PopupMenuButton<int>(
            key: ValueKey('machine-swap-$track'),
            tooltip: l10n.midiImportSwap,
            onSelected: (v) => panel.put(l10n, v, track),
            itemBuilder: (_) => [
              for (final v in targets)
                PopupMenuItem(value: v, child: Text(_swapLabel(l10n, v))),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Text(
                l10n.midiImportSwap,
                style: const TextStyle(color: kFreeMixColor, fontWeight: FontWeight.w600),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// With merging on: the placed track this one plays with, or "Left out".
  Widget _hostPicker(AppLocalizations l10n) {
    final cast = panel.cast;
    final tracks = panel.tracks;
    return DropdownButton<int>(
      key: ValueKey('machine-host-$track'),
      value: cast.merges[track] ?? kKeptOut,
      isExpanded: true,
      isDense: true,
      underline: const SizedBox.shrink(),
      onChanged: (h) => panel.onCast(cast.withHost(track, h == null || h == kKeptOut ? null : h, tracks)),
      items: [
        for (final h in cast.hostsFor(track, tracks))
          DropdownMenuItem(
            value: h,
            child: Text(
              l10n.midiImportMergeWith(importTrackName(l10n, tracks, h)),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        DropdownMenuItem(
          value: kKeptOut,
          child: Text(l10n.midiImportMergeNone, style: const TextStyle(color: _kMuted)),
        ),
      ],
    );
  }

  /// "Instead of Piano on Pulse 2", or the voice's name when it is empty.
  String _swapLabel(AppLocalizations l10n, int v) {
    final cast = panel.cast;
    final name = machineVoiceName(l10n, cast.machine.voices[v]);
    final holder = cast.holders[v];
    if (holder == null) return name;
    return l10n.midiImportSwapWith(importTrackName(l10n, panel.tracks, holder), name);
  }
}

// ── The Free mix ──────────────────────────────────────────────────────────────

/// Each track with any chip and sound, or left out: no voice limit.
class FreeMixPanel extends StatelessWidget {
  /// The file's tracks.
  final List<MidiImportVoice> tracks;

  /// Each track's sound, null for left out.
  final List<ChipSound?> sounds;

  /// The machine the mix started from, for the way back to it.
  final ChipMachine? from;

  /// Called with the sounds changed.
  final ValueChanged<List<ChipSound?>> onSounds;

  /// Goes back to [from].
  final VoidCallback onBack;

  /// Creates the panel.
  const FreeMixPanel({
    super.key,
    required this.tracks,
    required this.sounds,
    required this.from,
    required this.onSounds,
    required this.onBack,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (from case final m?) _banner(l10n, m),
        for (var t = 0; t < tracks.length; t++) _row(l10n, t),
      ],
    );
  }

  /// "Your own mix, started from…", and the way back.
  Widget _banner(AppLocalizations l10n, ChipMachine machine) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
      decoration: BoxDecoration(
        color: kFreeMixColor.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: kFreeMixColor.withValues(alpha: 0.4)),
      ),
      // A Wrap: on a narrow phone the button goes under the sentence.
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            l10n.midiImportFreeFrom(machineName(l10n, machine)),
            style: const TextStyle(color: Color(0xFFFFE7C7), fontSize: 12.5),
          ),
          TextButton(onPressed: onBack, child: Text(l10n.midiImportBackToMachine)),
        ],
      ),
    );
  }

  /// One track: its name and size, its chip, its sound.
  Widget _row(AppLocalizations l10n, int t) {
    final sound = sounds[t];
    final voice = tracks[t];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Wrap(
        spacing: 12,
        runSpacing: 2,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 150,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(importTrackName(l10n, tracks, t), maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(
                  l10n.midiImportTrackInfo(voice.notes.length, voice.channel + 1),
                  style: const TextStyle(color: _kMuted, fontSize: 11),
                ),
              ],
            ),
          ),
          SizedBox(width: 130, child: _chipPicker(l10n, t, sound)),
          if (sound != null) SizedBox(width: 190, child: _presetPicker(l10n, t, sound)),
        ],
      ),
    );
  }

  /// The chip of track [t], or left out.
  Widget _chipPicker(AppLocalizations l10n, int t, ChipSound? sound) {
    return DropdownButton<int>(
      key: ValueKey('free-chip-$t'),
      value: sound?.model.index ?? -1,
      isExpanded: true,
      onChanged: (i) => _setChip(l10n, t, i),
      items: [
        for (final m in ChipModel.values)
          DropdownMenuItem(
            value: m.index,
            child: Text(
              m.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: m.color, fontWeight: FontWeight.w700),
            ),
          ),
        DropdownMenuItem(
          value: -1,
          child: Text(l10n.midiImportSkip, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ],
    );
  }

  /// Gives track [t] the chip at [index] (left out below 0), on the sound
  /// that chip proposes for it.
  void _setChip(AppLocalizations l10n, int t, int? index) {
    if (index == null) return;
    final next = [...sounds];
    if (index < 0) {
      next[t] = null;
    } else {
      final model = ChipModel.values[index];
      next[t] = freeMixSound(l10n, model, tracks[t]);
    }
    onSounds(next);
  }

  /// The sound of track [t] among its chip's.
  Widget _presetPicker(AppLocalizations l10n, int t, ChipSound sound) {
    final presets = chipPresets(l10n, sound.model);
    return DropdownButton<String>(
      value: presets.any((p) => p.id == sound.presetId) ? sound.presetId : null,
      isExpanded: true,
      onChanged: (id) {
        if (id == null) return;
        final next = [...sounds];
        next[t] = (model: sound.model, presetId: id);
        onSounds(next);
      },
      items: [
        for (final p in presets)
          DropdownMenuItem(value: p.id, child: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
      ],
    );
  }
}

/// The sound [model] proposes for [track] in the Free mix: the one it
/// would get on that chip's first voice of the matching kind.
ChipSound freeMixSound(AppLocalizations l10n, ChipModel model, MidiImportVoice track) {
  final channel = model.closest(switch (model) {
    _ when track.isDrums => ChipChannel.kit,
    _ when TrackShape.of(track).meanPitch < 55 => ChipChannel.triangle,
    _ => ChipChannel.pulse,
  });
  final voice = MachineVoice(model, channel, 0, null, kit: true);
  return (model: model, presetId: defaultPreset(l10n, voice, track));
}

/// The Free mix proposed when it starts from [cast]: each placed track on
/// its machine sound, the others on the sound their machine's main chip
/// proposes.
List<ChipSound?> freeMixFrom(AppLocalizations l10n, MachineCast cast, List<MidiImportVoice> tracks) => [
      for (var t = 0; t < tracks.length; t++)
        switch ((cast.voicesOf(t), cast.presets[t])) {
          (final held, final String preset) when held.isNotEmpty =>
            (model: cast.machine.voices[held.first].model, presetId: preset),
          _ => freeMixSound(l10n, cast.machine.model, tracks[t]),
        },
    ];
