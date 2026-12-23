/// The MIDI file import: picking the file, then one screen that shows
/// what it becomes (tempo, song form, parts) and lets the player choose
/// where each track goes, a soundfont keyboard or a Chip ("Chip-ify"),
/// before anything is added to the project.
library;

import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/gm_instruments.dart';
import '../../models/plugin_instance.dart';
import '../../services/audio_engine.dart';
import '../../services/file_picker_service.dart';
import '../../services/looper_engine.dart';
import '../../services/midi_file_reader.dart';
import '../../services/midi_import_plan.dart';
import '../../services/midi_importer.dart';
import '../../services/rack_state.dart';
import '../../services/song_structure.dart';
import '../../services/transport_engine.dart';
import '../rack/chip_presets.dart';
import 'looper_grid.dart' show looperTrackColor;

/// Background of the screen, the looper's own.
const Color _kBg = Color(0xFF15151F);

/// Background of a section card.
const Color _kCard = Color(0xFF1D1D29);

/// Secondary text.
const Color _kMuted = Color(0xFF9D9DB0);

/// Warnings: a tempo the file changes, MIDI channels running out.
const Color _kWarn = Color(0xFFFFB74D);

/// Widest the screen's column gets on a large window.
const double _kMaxWidth = 760;

/// Whether this platform can import a MIDI file: files are read from
/// disk, which the web demo cannot do.
bool get canImportMidiFiles => !kIsWeb;

/// Asks for a MIDI file, reads it and opens the import screen on it.
/// Calls [onImported] once tracks were added to the project (the looper
/// then shows the song view, the natural view of an imported song). A
/// file that cannot be read, or has no notes, says so in a snack bar.
Future<void> importMidiFile(
  BuildContext context, {
  VoidCallback? onImported,
}) async {
  final l10n = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  final path = await FilePickerService.pickFile(
    context: context,
    allowedExtensions: const ['mid', 'midi', 'smf', 'kar'],
    dialogTitle: l10n.midiImportPickTitle,
  );
  if (path == null) return;
  final file = await _read(path);
  if (file == null) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.midiImportUnreadable)));
    return;
  }
  if (!context.mounted) return;
  if (planMidiImport(file).voices.isEmpty) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.midiImportNoNotes)));
    return;
  }
  final count = await Navigator.of(context).push<int>(
    MaterialPageRoute(
      builder: (_) => MidiImportPage(file: file, fileName: _baseName(path)),
    ),
  );
  if (count == null || count == 0) return;
  messenger.showSnackBar(SnackBar(content: Text(l10n.midiImportDone(count))));
  onImported?.call();
}

/// The MIDI file at [path], or null when it cannot be read as one.
Future<MidiFile?> _read(String path) async {
  try {
    return readMidiFile(await File(path).readAsBytes());
  } on MidiFileException catch (e) {
    debugPrint('[MidiImport] $path: $e');
    return null;
  } on FileSystemException catch (e) {
    debugPrint('[MidiImport] $path: $e');
    return null;
  }
}

/// The file name at the end of [path], without its folders.
String _baseName(String path) => path.split(RegExp(r'[/\\]')).last;

/// The import screen of one MIDI file: what it holds, how it is cut into
/// parts, where it goes, and each track's instrument. Pops with the number
/// of tracks imported, or nothing when the player backs out.
class MidiImportPage extends StatefulWidget {
  /// The file as read.
  final MidiFile file;

  /// Its name, for the title.
  final String fileName;

  /// Creates the screen.
  const MidiImportPage({super.key, required this.file, required this.fileName});

  @override
  State<MidiImportPage> createState() => _MidiImportPageState();
}

class _MidiImportPageState extends State<MidiImportPage> {
  /// Longest block, 4 or 8 bars: the player's choice.
  int _barsPerBlock = 8;

  /// The file cut at [_barsPerBlock].
  late MidiImportPlan _plan = planMidiImport(widget.file);

  /// Where each voice goes, in the plan's order.
  late List<MidiTarget> _targets;

  /// Whether "Chip-ify" is on: every voice proposed on a Chip.
  bool _chipify = false;

  /// Whether the file's blocks replace the song form (else the Free
  /// column). A project with no form takes the file's without asking.
  bool _replaceForm = true;

  @override
  void initState() {
    super.initState();
    _targets = _propose();
  }

  /// MIDI channels the rack has left for new instruments.
  int get _freeChannels {
    final used = {
      for (final p in context.read<RackState>().plugins)
        if (p.midiChannel > 0) p.midiChannel,
    };
    return 16 - used.length;
  }

  /// New instruments the chosen destinations would add.
  int get _newSlots => _targets.where((t) => t.addsSlot).length;

  /// The destinations "Chip-ify" (on or off) proposes.
  List<MidiTarget> _propose() => proposeMidiTargets(
        _plan,
        chipify: _chipify,
        freeChannels: _freeChannels,
      );

  /// Cuts the file again at [bars] bars a block.
  void _setBlockBars(int bars) => setState(() {
        _barsPerBlock = bars;
        _plan = planMidiImport(widget.file, barsPerBlock: bars);
      });

  /// Turns "Chip-ify" on or off, proposing every voice again.
  void _setChipify(bool on) => setState(() {
        _chipify = on;
        _targets = _propose();
      });

  /// Builds the project and closes the screen.
  void _import() {
    final count = applyMidiImport(
      plan: _plan,
      targets: _targets,
      replaceForm: _replaceForm || !_hasForm,
      rack: context.read<RackState>(),
      looper: context.read<LooperEngine>(),
      song: context.read<SongStructure>(),
      transport: context.read<TransportEngine>(),
      l10n: AppLocalizations.of(context)!,
      soundfont: _soundfont,
    );
    Navigator.of(context).pop(count);
  }

  /// The soundfont new keyboards load: the first one the app has.
  String? get _soundfont {
    final loaded = context.read<AudioEngine>().loadedSoundfonts;
    return loaded.isEmpty ? null : loaded.first;
  }

  /// Whether the project already has a song form the import would replace.
  bool get _hasForm => context.read<SongStructure>().form.isActive;

  /// Whether the import can go: something to import, and channels enough.
  bool get _canImport =>
      _targets.any((t) => t.kind != MidiTargetKind.skip) &&
      _newSlots <= _freeChannels;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      backgroundColor: _kBg,
      appBar: AppBar(
        backgroundColor: _kBg,
        title: Text(
          l10n.midiImportTitle(widget.fileName),
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          TextButton(
            onPressed: _canImport ? _import : null,
            child: Text(l10n.midiImportGo),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _kMaxWidth),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
              children: [
                _summary(l10n),
                _formCard(l10n),
                if (_hasForm) _whereCard(l10n),
                _tracksCard(l10n),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Tempo, meter and length, and what the import changes about them.
  Widget _summary(AppLocalizations l10n) {
    final meter = '${_plan.beatsPerBar}/${_plan.beatUnit}';
    final bpm = _plan.bpm.toStringAsFixed(_plan.bpm % 1 == 0 ? 0 : 1);
    return _Card(
      children: [
        Text(
          l10n.midiImportSummary(bpm, meter, _plan.totalBars),
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        if (_plan.tempoChanges) _Warning(l10n.midiImportTempoChanges),
        if (_plan.meterChanges) _Warning(l10n.midiImportMeterChanges),
      ],
    );
  }

  /// Block length, and the form it gives: one chip per block, by part.
  Widget _formCard(AppLocalizations l10n) {
    return _Card(
      title: l10n.midiImportForm,
      children: [
        // A Wrap: on a narrow phone the buttons go under their label.
        Wrap(
          spacing: 12,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(l10n.midiImportBlocks, style: const TextStyle(color: _kMuted)),
            SegmentedButton<int>(
              showSelectedIcon: false,
              segments: [
                for (final bars in const [4, 8])
                  ButtonSegment(
                    value: bars,
                    label: Text(l10n.midiImportBlockBars(bars)),
                  ),
              ],
              selected: {_barsPerBlock},
              onSelectionChanged: (s) => _setBlockBars(s.first),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [for (final part in _plan.blockParts) _PartChip(part)],
        ),
        const SizedBox(height: 8),
        Text(l10n.midiImportFormHint, style: const TextStyle(color: _kMuted)),
      ],
    );
  }

  /// Replace the form, or go to the Free column.
  Widget _whereCard(AppLocalizations l10n) {
    return _Card(
      title: l10n.midiImportWhere,
      children: [
        RadioGroup<bool>(
          groupValue: _replaceForm,
          onChanged: (v) => setState(() => _replaceForm = v ?? true),
          child: Column(
            children: [
              RadioListTile<bool>(
                value: true,
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.midiImportReplaceForm),
                subtitle: Text(l10n.midiImportReplaceFormHint),
              ),
              RadioListTile<bool>(
                value: false,
                contentPadding: EdgeInsets.zero,
                title: Text(l10n.midiImportFree),
                subtitle: Text(l10n.midiImportFreeHint),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// "Chip-ify", then each track and its destination.
  Widget _tracksCard(AppLocalizations l10n) {
    final over = _newSlots - _freeChannels;
    return _Card(
      title: l10n.midiImportTracks,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _chipify,
          onChanged: _setChipify,
          title: Text(l10n.midiImportChipify),
          subtitle: Text(l10n.midiImportChipifyHint),
        ),
        const Divider(),
        for (final (i, voice) in _plan.voices.indexed)
          _VoiceRow(
            index: i,
            voice: voice,
            target: _targets[i],
            onChanged: (t) => setState(() => _targets[i] = t),
          ),
        if (over > 0) _Warning(l10n.midiImportNoChannels(_freeChannels)),
      ],
    );
  }
}

/// A section of the screen: a rounded card with an optional heading.
class _Card extends StatelessWidget {
  /// The heading, or null.
  final String? title;

  /// What the card holds, top to bottom.
  final List<Widget> children;

  const _Card({this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    // A Material, not a coloured box: the switches and radio tiles inside
    // draw their touch ripples on it.
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: _kCard,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (title case final t?) _heading(t),
              ...children,
            ],
          ),
        ),
      ),
    );
  }

  /// The card's heading.
  Widget _heading(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(
        text,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// A line in amber: something the import cannot keep, or a choice that
/// does not fit.
class _Warning extends StatelessWidget {
  /// What to say.
  final String text;

  const _Warning(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.warning_amber, size: 18, color: _kWarn),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: const TextStyle(color: _kWarn))),
        ],
      ),
    );
  }
}

/// One block of the form to come, as its part's letter in the part's
/// colour: "A A B A" reads as the song's shape.
class _PartChip extends StatelessWidget {
  /// The block's part index.
  final int part;

  const _PartChip(this.part);

  @override
  Widget build(BuildContext context) {
    final color = looperTrackColor(part);
    return Container(
      constraints: const BoxConstraints(minWidth: 30),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        border: Border.all(color: color),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        partLetter(part),
        textAlign: TextAlign.center,
        style: TextStyle(color: color, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// One track of the file: its name and size, and the menu of where it
/// goes (a new keyboard, a new Chip, an instrument of the rack, nowhere).
class _VoiceRow extends StatelessWidget {
  /// Its place in the file, for an unnamed track's number.
  final int index;

  /// The track.
  final MidiImportVoice voice;

  /// Where it goes now.
  final MidiTarget target;

  /// Called with the new destination.
  final ValueChanged<MidiTarget> onChanged;

  const _VoiceRow({
    required this.index,
    required this.voice,
    required this.target,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final name = voice.name ?? l10n.midiImportTrackUnnamed(index + 1);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Wrap(
        spacing: 12,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 200,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
                Text(
                  l10n.midiImportTrackInfo(voice.notes.length, voice.channel + 1),
                  style: const TextStyle(color: _kMuted, fontSize: 12),
                ),
              ],
            ),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: _menu(context, l10n),
          ),
        ],
      ),
    );
  }

  /// The destination menu.
  Widget _menu(BuildContext context, AppLocalizations l10n) {
    final instruments = [
      for (final p in context.read<RackState>().plugins)
        if (p.midiChannel > 0) p,
    ];
    final entries = <(MidiTarget, String)>[
      (const MidiTarget(MidiTargetKind.soundfont), _soundfontLabel(l10n)),
      (const MidiTarget(MidiTargetKind.chip), _chipLabel(l10n)),
      for (final p in instruments)
        (MidiTarget(MidiTargetKind.existing, p.id),
            l10n.midiImportToExisting(p.shownName)),
      (MidiTarget.skip, l10n.midiImportSkip),
    ];
    return DropdownButton<MidiTarget>(
      value: target,
      isExpanded: true,
      onChanged: (t) => t == null ? null : onChanged(t),
      items: [
        for (final (value, label) in entries)
          DropdownMenuItem(
            value: value,
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
      ],
    );
  }

  /// "New keyboard · Acoustic Bass", or the drum kit.
  String _soundfontLabel(AppLocalizations l10n) => l10n.midiImportToSoundfont(
        voice.isDrums
            ? l10n.midiImportDrums
            : GmInstruments.list[voice.program] ?? '${voice.program + 1}',
      );

  /// "New Chip · 2A03 Bass": the chip and preset "Chip-ify" picks.
  String _chipLabel(AppLocalizations l10n) {
    final sound = chipSoundFor(voice);
    final preset = chipPresetById(l10n, sound.model, sound.presetId);
    return l10n.midiImportToChip(sound.model.label, preset?.name ?? '');
  }
}
