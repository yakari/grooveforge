/// Builds the project from a [MidiImportPlan] and the player's choices on
/// the import screen: the instruments it adds to the rack, the song form
/// (or nothing, when the import goes to the Free column), the tempo and
/// the looper's clips.
library;

import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart'
    show GFDescriptorPlugin, GFPluginRegistry;

import '../l10n/app_localizations.dart';
import '../models/drum_song_form.dart';
import '../models/gfpa_plugin_instance.dart';
import '../models/grooveforge_keyboard_plugin.dart';
import '../models/loop_track.dart';
import '../models/song_part.dart';
import '../widgets/rack/chip_presets.dart';
import 'looper_engine.dart';
import 'midi_import_plan.dart';
import 'rack_state.dart';
import 'song_structure.dart';
import 'transport_engine.dart';

/// Where a voice of the file goes.
enum MidiTargetKind {
  /// Left out of the import.
  skip,

  /// A new GF Keyboard on the soundfont, playing the voice's General MIDI
  /// program (the drum kit for channel 10).
  soundfont,

  /// A new Chip, on the sound "Chip-ify" proposes ([chipSoundFor]).
  chip,

  /// An instrument already in the rack ([MidiTarget.slotId]).
  existing,
}

/// The destination of one voice, as chosen on the import screen.
class MidiTarget {
  /// What kind of destination.
  final MidiTargetKind kind;

  /// The rack slot, for [MidiTargetKind.existing].
  final String? slotId;

  /// Creates a destination.
  const MidiTarget(this.kind, [this.slotId]);

  /// Leaves the voice out.
  static const skip = MidiTarget(MidiTargetKind.skip);

  /// Whether the import makes a new rack slot for this voice.
  bool get addsSlot =>
      kind == MidiTargetKind.soundfont || kind == MidiTargetKind.chip;

  @override
  bool operator ==(Object other) =>
      other is MidiTarget && other.kind == kind && other.slotId == slotId;

  @override
  int get hashCode => Object.hash(kind, slotId);
}

/// The destinations proposed for [plan]'s voices: every voice on a new
/// Chip when [chipify] is set, on a new soundfont keyboard otherwise. A
/// new slot needs a MIDI channel of its own: past the [freeChannels] the
/// rack has left, the voices are left out.
List<MidiTarget> proposeMidiTargets(
  MidiImportPlan plan, {
  required bool chipify,
  required int freeChannels,
}) {
  final kind = chipify ? MidiTargetKind.chip : MidiTargetKind.soundfont;
  return [
    for (var i = 0; i < plan.voices.length; i++)
      i < freeChannels ? MidiTarget(kind) : MidiTarget.skip,
  ];
}

/// Imports [plan] into the project, each voice to its entry in [targets].
///
/// With [replaceForm], the file's blocks become the song form (each part
/// named A, B…, any name the project's loops already use being skipped)
/// and its tempo and meter the transport's; otherwise the form and tempo
/// stay, and each voice gets one clip of the whole song in the Free
/// column. [soundfont] is the soundfont new keyboards load. Returns how
/// many voices were imported.
int applyMidiImport({
  required MidiImportPlan plan,
  required List<MidiTarget> targets,
  required bool replaceForm,
  required RackState rack,
  required LooperEngine looper,
  required SongStructure song,
  required TransportEngine transport,
  required AppLocalizations l10n,
  String? soundfont,
}) {
  final slots = _slotsFor(plan, targets, rack, l10n, soundfont);
  if (slots.isEmpty) return 0;
  final layers = <LoopTrack>[];
  final stamp = DateTime.now().microsecondsSinceEpoch;
  if (replaceForm) {
    final parts = _partsOf(plan, looper);
    _setForm(plan, parts, song, transport);
    for (final (voice, slotId) in slots) {
      layers.addAll(_partLayers(plan, voice, slotId, parts, '${stamp}_$voice'));
    }
  } else {
    for (final (voice, slotId) in slots) {
      layers.add(_layer(
        id: 'track_${stamp}_${voice}_free',
        slotId: slotId,
        part: null,
        length: plan.totalBeats,
        events: plan.songEvents(voice),
      ));
    }
  }
  looper.addLayers(kProjectLooperId, layers);
  return slots.length;
}

// ── Instruments ───────────────────────────────────────────────────────────────

/// The rack slot of each imported voice, as (voice index, slot id): the
/// instruments chosen, the new ones added to the rack. A new slot that
/// finds no free MIDI channel is left out with its voice.
List<(int, String)> _slotsFor(
  MidiImportPlan plan,
  List<MidiTarget> targets,
  RackState rack,
  AppLocalizations l10n,
  String? soundfont,
) {
  final slots = <(int, String)>[];
  for (final (i, target) in targets.indexed) {
    if (i >= plan.voices.length) break;
    final slotId = switch (target.kind) {
      MidiTargetKind.skip => null,
      MidiTargetKind.existing => target.slotId,
      MidiTargetKind.soundfont => _addKeyboard(plan.voices[i], rack, soundfont),
      MidiTargetKind.chip => _addChip(plan.voices[i], rack, l10n),
    };
    if (slotId != null) slots.add((i, slotId));
  }
  return slots;
}

/// Adds a GF Keyboard playing [voice]'s program on [soundfont] (the drum
/// bank, 128, for channel 10), named after the file's track. Null when
/// the rack has no MIDI channel left.
String? _addKeyboard(MidiImportVoice voice, RackState rack, String? soundfont) {
  final channel = rack.nextAvailableMidiChannel();
  if (channel == -1) return null;
  final plugin = GrooveForgeKeyboardPlugin(
    id: rack.generateSlotId(),
    midiChannel: channel,
    soundfontPath: soundfont,
    bank: voice.isDrums ? 128 : 0,
    program: voice.program,
  )..customName = voice.name;
  rack.addPlugin(plugin);
  return plugin.id;
}

/// Adds a Chip on the sound "Chip-ify" proposes for [voice], named after
/// the file's track. Null when the rack has no MIDI channel left.
String? _addChip(MidiImportVoice voice, RackState rack, AppLocalizations l10n) {
  final channel = rack.nextAvailableMidiChannel();
  if (channel == -1) return null;
  final sound = chipSoundFor(voice);
  final plugin = GFpaPluginInstance(
    id: rack.generateSlotId(),
    pluginId: kChipPluginId,
    midiChannel: channel,
    state: chipPresetState(l10n, sound),
  )..customName = voice.name;
  rack.addPlugin(plugin);
  return plugin.id;
}

/// The slot state of a Chip set to [sound]: the chip, the preset's
/// channel and every value the preset sets, as the panel's preset menu
/// writes them, plus the preset's name for the menu to show. Values are
/// stored from 0 to 1 over each parameter's range, which the descriptor
/// gives; without it (no descriptor loaded) only the preset's name is.
Map<String, dynamic> chipPresetState(AppLocalizations l10n, ChipSound sound) {
  final state = <String, dynamic>{kChipPresetKey: sound.presetId};
  final preset = chipPresetById(l10n, sound.model, sound.presetId);
  final plugin = GFPluginRegistry.instance.findById(kChipPluginId);
  if (preset == null || plugin is! GFDescriptorPlugin) return state;
  final channel = preset.channelFor(sound.model);
  final values = <String, double>{
    'chip': sound.model.index.toDouble(),
    'channel': channel.index.toDouble(),
    ...preset.values(channel, sound.model),
  };
  for (final param in plugin.descriptor.parameters) {
    final value = values[param.id];
    final span = param.max - param.min;
    if (value == null || span <= 0) continue;
    state[param.id] = ((value - param.min) / span).clamp(0.0, 1.0);
  }
  return state;
}

// ── Song form ─────────────────────────────────────────────────────────────────

/// The song part of each of [plan]'s parts: verses named A, B…, skipping
/// a name the looper's loops already use, so an import never mixes with
/// clips of an earlier song.
List<SongPart> _partsOf(MidiImportPlan plan, LooperEngine looper) {
  final taken = {
    for (final t in looper.session(kProjectLooperId)?.tracks ?? const <LoopTrack>[])
      if (t.partName case final name?) name.toLowerCase(),
  };
  final parts = <SongPart>[];
  var letter = 0;
  while (parts.length < plan.partCount) {
    final name = partLetter(letter++);
    if (taken.contains(name.toLowerCase())) continue;
    parts.add(SongPart(DrumBlockKind.verse, name));
  }
  return parts;
}

/// Makes the file's blocks the song form, and its tempo and meter the
/// transport's. The form has no ending block, whose length the drum style
/// sets: it plays through, then starts over.
void _setForm(
  MidiImportPlan plan,
  List<SongPart> parts,
  SongStructure song,
  TransportEngine transport,
) {
  transport
    ..bpm = plan.bpm
    ..timeSigNumerator = plan.beatsPerBar
    ..timeSigDenominator = plan.beatUnit;
  song.setForm(DrumSongForm(
    enabled: true,
    blocks: [
      for (final (block, part) in plan.blockParts.indexed)
        DrumSongBlock(
          kind: parts[part].kind,
          partName: parts[part].name,
          bars: plan.blockBars[block],
          fillAtEnd: false,
        ),
    ],
  ));
}

/// The clips of voice [voice] on [slotId], one per part where it plays.
List<LoopTrack> _partLayers(
  MidiImportPlan plan,
  int voice,
  String slotId,
  List<SongPart> parts,
  String stamp,
) {
  final layers = <LoopTrack>[];
  for (var part = 0; part < plan.partCount; part++) {
    final events = plan.partEvents(voice, part);
    if (events.isEmpty) continue;
    layers.add(_layer(
      id: 'track_${stamp}_$part',
      slotId: slotId,
      part: parts[part],
      length: plan.blockLength(plan.firstBlockOf(part)),
      events: events,
    ));
  }
  return layers;
}

/// One loop of the looper: [events] on [slotId], [length] beats long, in
/// [part] (null: the Free column).
LoopTrack _layer({
  required String id,
  required String slotId,
  required SongPart? part,
  required double length,
  required List<TimestampedMidiEvent> events,
}) =>
    LoopTrack(
      id: id,
      sourceSlotId: slotId,
      section: part?.kind,
      partName: part?.name,
      lengthInBeats: length,
      events: events,
    );

