// The sequencer's sound library screens (spec section 10):
//
// - the sound picker, which gives a new track its sound, or an existing
//   track another one: a sound of this project, a factory preset, or the
//   settings of a Chip module of the rack;
// - the sheet of a sound track, opened from its row head: edit its sound,
//   change it, rename it, or remove the track;
// - the sound editor, the Chip module's own panel on the track's hidden
//   instance.

import 'package:flutter/material.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/chip_model.dart';
import '../../models/gfpa_plugin_instance.dart';
import '../../models/library_sound.dart';
import '../../services/gfpa_android_bindings.dart' show kMaxChips;
import '../../services/looper_engine.dart';
import '../../services/midi_importer.dart' show chipPresetState;
import '../../services/rack_state.dart';
import '../rack/chip_presets.dart';
import '../rack/chip_slot_ui.dart';
import '../rack/looper_labels.dart';

/// Background of the sheets.
const Color _kSheetBg = Color(0xFF15151C);

/// Secondary text.
const Color _kMuted = Color(0xFF9D9DB0);

/// Thin borders.
const Color _kBorder = Color(0xFF2E2E3A);

/// The colour of a warning: no room, or a sound gone.
const Color _kWarn = Color(0xFFFFB86B);

/// Monogram colours of the library's sounds, in the order they were made.
const List<Color> _kSoundColors = [
  Color(0xFF56E39F),
  Color(0xFF80DEEA),
  Color(0xFFCE93D8),
  Color(0xFFBCAAA4),
  Color(0xFFFFD8A6),
  Color(0xFF9FA8DA),
];

/// The monogram colour of [sound], from its place in [engine]'s library.
Color soundColor(LooperEngine engine, LibrarySound sound) {
  final i = engine.sounds.indexWhere((x) => x.id == sound.id);
  return _kSoundColors[(i < 0 ? 0 : i) % _kSoundColors.length];
}

// ── Reading a Chip sound ──────────────────────────────────────────────────────

/// The value of the Chip parameter [id] in [params], in its own units
/// (they are stored from 0 to 1 over the parameter's range). 0 when the
/// descriptor is not loaded or the sound does not set it.
int _chipValue(Map<String, dynamic> params, String id) {
  final plugin = GFPluginRegistry.instance.findById(kChipPluginId);
  if (plugin is! GFDescriptorPlugin) return 0;
  final param = plugin.descriptor.parameters.where((p) => p.id == id).firstOrNull;
  final norm = params[id];
  if (param == null || norm is! num) return 0;
  return (param.min + norm.toDouble() * (param.max - param.min)).round();
}

/// "Chip · 2A03 · Pulse": the engine, chip and channel [params] set.
String chipSoundSummary(AppLocalizations l10n, Map<String, dynamic> params) {
  final model = ChipModel.at(_chipValue(params, 'chip'));
  final channel = model.closest(ChipChannel.at(_chipValue(params, 'channel')));
  return 'Chip · ${model.label} · ${chipChannelName(l10n, channel)}';
}

// ── Opening ───────────────────────────────────────────────────────────────────

/// Shows [sheet] as a dialog on a wide screen, a bottom sheet on a phone.
Future<T?> _showSheet<T>(BuildContext context, Widget sheet) {
  if (MediaQuery.sizeOf(context).width >= 900) {
    return showDialog<T>(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: _kSheetBg,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 720),
          child: sheet,
        ),
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: _kSheetBg,
    builder: (_) => FractionallySizedBox(heightFactor: 0.85, child: sheet),
  );
}

/// Asks for a sound and adds a track that plays it. Returns the new
/// track's instance id, or null when the player backed out.
Future<String?> addSoundTrackFromPicker(BuildContext context) async {
  final engine = context.read<LooperEngine>();
  final soundId = await _showSheet<String>(
    context,
    const SoundPickerSheet(newTrack: true),
  );
  if (soundId == null) return null;
  return engine.addSoundTrack(soundId);
}

/// Asks for another sound for the sound track [voiceId] and gives it.
Future<void> changeTrackSound(BuildContext context, String voiceId) async {
  final engine = context.read<LooperEngine>();
  final soundId = await _showSheet<String>(
    context,
    SoundPickerSheet(newTrack: false, currentSoundId: engine.soundTrack(voiceId)?.soundId),
  );
  if (soundId != null) engine.setTrackSound(voiceId, soundId);
}

/// Opens the sheet of the sound track [voiceId].
Future<void> showSoundTrackSheet(BuildContext context, String voiceId) =>
    _showSheet<void>(context, SoundTrackSheet(voiceId: voiceId));

/// Opens the sound of the track [voiceId] on the Chip module's panel.
Future<void> openSoundEditor(BuildContext context, String voiceId) =>
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => SoundEditorPage(voiceId: voiceId),
    ));

/// Asks for a new name for [sound], starting from its current one.
Future<void> renameSoundDialog(BuildContext context, LibrarySound sound) async {
  final engine = context.read<LooperEngine>();
  final l10n = AppLocalizations.of(context)!;
  final controller = TextEditingController(text: sound.name);
  final name = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.soundLibraryRename),
      content: TextField(
        controller: controller,
        autofocus: true,
        decoration: InputDecoration(hintText: l10n.soundLibraryNameHint),
        onSubmitted: (v) => Navigator.pop(context, v),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.actionCancel),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, controller.text),
          child: Text(l10n.actionDone),
        ),
      ],
    ),
  );
  controller.dispose();
  if (name != null) engine.renameSound(sound.id, name);
}

// ── The sound picker ──────────────────────────────────────────────────────────

/// Where the picker takes its sounds from.
enum _PickerTab { project, factory, rack }

/// Picks a sound: one of this project's library, a factory preset (which
/// becomes a library sound), or the settings of a Chip module of the rack
/// (copied into the library). Pops the chosen sound's id.
class SoundPickerSheet extends StatefulWidget {
  /// Whether the sound is for a new track, which needs a free place in the
  /// pool of Chips; false to give an existing track another sound.
  final bool newTrack;

  /// The sound the track plays now, marked in the list.
  final String? currentSoundId;

  /// Creates the picker.
  const SoundPickerSheet({super.key, required this.newTrack, this.currentSoundId});

  @override
  State<SoundPickerSheet> createState() => _SoundPickerSheetState();
}

class _SoundPickerSheetState extends State<SoundPickerSheet> {
  /// The tab shown; the project's sounds when there are some.
  _PickerTab? _tab;

  /// The chip the factory tab lists the presets of.
  ChipModel _model = ChipModel.nes2a03;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final engine = context.watch<LooperEngine>();
    final rack = context.watch<RackState>();
    final tab = _tab ?? (engine.sounds.isEmpty ? _PickerTab.factory : _PickerTab.project);
    final full = widget.newTrack && rack.chipSlotsLeft == 0;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _title(l10n),
          const SizedBox(height: 12),
          _tabs(l10n, engine, tab),
          const SizedBox(height: 10),
          _SoundGauge(rack: rack, engine: engine),
          if (full) ...[
            const SizedBox(height: 8),
            _WarnLine(l10n.soundLibraryFull(kMaxChips)),
          ],
          const SizedBox(height: 8),
          Expanded(
            child: IgnorePointer(
              ignoring: full,
              child: Opacity(
                opacity: full ? 0.45 : 1,
                child: _list(l10n, engine, rack, tab),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            l10n.soundLibraryShareNote,
            style: const TextStyle(color: _kMuted, fontSize: 11),
          ),
        ],
      ),
    );
  }

  /// "New track · Choose the sound it plays", or "Change the sound".
  Widget _title(AppLocalizations l10n) {
    final title = widget.newTrack ? l10n.soundLibraryNewTrack : l10n.soundLibraryChangeSound;
    final hint = widget.newTrack
        ? l10n.soundLibraryNewTrackHint
        : l10n.soundLibraryChangeSoundHint;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: Color(0xFFECECF3),
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 2),
        Text(hint, style: const TextStyle(color: _kMuted, fontSize: 12)),
      ],
    );
  }

  /// The three sources, as chips.
  Widget _tabs(AppLocalizations l10n, LooperEngine engine, _PickerTab tab) {
    final labels = {
      _PickerTab.project: l10n.soundLibraryTabProject(engine.sounds.length),
      _PickerTab.factory: l10n.soundLibraryTabFactory,
      _PickerTab.rack: l10n.soundLibraryTabRack,
    };
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final e in labels.entries)
          ChoiceChip(
            key: ValueKey('sound-tab-${e.key.name}'),
            label: Text(e.value),
            selected: tab == e.key,
            onSelected: (_) => setState(() => _tab = e.key),
          ),
      ],
    );
  }

  /// The list of the shown tab.
  Widget _list(
    AppLocalizations l10n,
    LooperEngine engine,
    RackState rack,
    _PickerTab tab,
  ) =>
      switch (tab) {
        _PickerTab.project => _projectList(l10n, engine),
        _PickerTab.factory => _factoryList(l10n, engine),
        _PickerTab.rack => _rackList(l10n, engine, rack),
      };

  /// The project's sounds, each with how many tracks play it.
  Widget _projectList(AppLocalizations l10n, LooperEngine engine) {
    if (engine.sounds.isEmpty) return _Empty(l10n.soundLibraryEmpty);
    return ListView(
      children: [
        for (final sound in engine.sounds)
          _SoundTile(
            sound: sound,
            current: sound.id == widget.currentSoundId,
            onTap: () => Navigator.pop(context, sound.id),
          ),
      ],
    );
  }

  /// The factory presets of [_model], under the chips to pick from.
  Widget _factoryList(AppLocalizations l10n, LooperEngine engine) {
    final presets = chipPresets(l10n, _model);
    return ListView(
      children: [
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final model in ChipModel.values)
              ChoiceChip(
                label: Text(model.label),
                selected: model == _model,
                selectedColor: model.color.withValues(alpha: 0.35),
                onSelected: (_) => setState(() => _model = model),
              ),
          ],
        ),
        const SizedBox(height: 6),
        for (final preset in presets)
          ListTile(
            key: ValueKey('sound-preset-${preset.id}'),
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.add_circle_outline, color: _model.color),
            title: Text(preset.name),
            subtitle: Text(
              '${_model.label} · ${chipCategoryName(l10n, preset.category)}',
              style: const TextStyle(color: _kMuted, fontSize: 11),
            ),
            onTap: () => _pickPreset(l10n, engine, preset),
          ),
      ],
    );
  }

  /// Makes a library sound of [preset] on [_model] and picks it.
  void _pickPreset(AppLocalizations l10n, LooperEngine engine, ChipPreset preset) {
    final params = chipPresetState(l10n, (model: _model, presetId: preset.id));
    final sound = engine.addSound(preset.name, params);
    Navigator.pop(context, sound.id);
  }

  /// The rack's Chip modules: picking one copies its settings into the
  /// library.
  Widget _rackList(AppLocalizations l10n, LooperEngine engine, RackState rack) {
    final chips = [
      for (final p in rack.plugins)
        if (p is GFpaPluginInstance && p.pluginId == kChipPluginId) p,
    ];
    if (chips.isEmpty) return _Empty(l10n.soundLibraryRackEmpty);
    return ListView(
      children: [
        for (final chip in chips)
          ListTile(
            key: ValueKey('sound-rack-${chip.id}'),
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.videogame_asset, color: _kMuted),
            title: Text(looperInstrumentLabel(l10n, chip)),
            subtitle: Text(
              '${chipSoundSummary(l10n, chip.state)} · ${l10n.soundLibraryRackCopy}',
              style: const TextStyle(color: _kMuted, fontSize: 11),
            ),
            onTap: () {
              final name = looperInstrumentName(l10n, chip);
              final sound = engine.addSound(name, chip.state);
              Navigator.pop(context, sound.id);
            },
          ),
      ],
    );
  }
}

/// The pool of Chips as eight places: those of the rack's modules, those
/// of the sound tracks, and the free ones.
class _SoundGauge extends StatelessWidget {
  final RackState rack;
  final LooperEngine engine;
  const _SoundGauge({required this.rack, required this.engine});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tracks = rack.soundVoices.where((v) => !rack.isSoundVoiceSilent(v.id)).length;
    final used = kMaxChips - rack.chipSlotsLeft;
    final modules = (used - tracks).clamp(0, kMaxChips);
    return Container(
      key: const ValueKey('sound-gauge'),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _kBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.soundLibraryGaugeTitle,
                  style: const TextStyle(
                    color: Color(0xFFECECF3),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                l10n.soundLibraryGaugeCount(used, kMaxChips),
                style: const TextStyle(color: _kMuted, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              for (var i = 0; i < kMaxChips; i++) ...[
                if (i > 0) const SizedBox(width: 3),
                Expanded(child: _place(i, tracks, modules)),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Text(
            l10n.soundLibraryGaugeDetail(modules, tracks),
            style: const TextStyle(color: _kMuted, fontSize: 11),
          ),
        ],
      ),
    );
  }

  /// Place [i]: a sound track's (warm), a module's (grey) or free.
  Widget _place(int i, int tracks, int modules) {
    final color = i < tracks
        ? const Color(0xFFFFD8A6)
        : i < tracks + modules
            ? const Color(0xFF7D8597)
            : const Color(0xFF2E2E3A);
    return Container(
      height: 8,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(3),
      ),
    );
  }
}

/// One library sound: its monogram, name, chip and how many tracks play it,
/// with a menu to rename or delete it.
class _SoundTile extends StatelessWidget {
  final LibrarySound sound;
  final bool current;
  final VoidCallback onTap;
  const _SoundTile({required this.sound, required this.current, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final engine = context.read<LooperEngine>();
    final uses = engine.tracksUsing(sound.id);
    return ListTile(
      key: ValueKey('sound-${sound.id}'),
      contentPadding: EdgeInsets.zero,
      selected: current,
      leading: _Monogram(name: sound.name, color: soundColor(engine, sound)),
      title: Text(sound.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        chipSoundSummary(l10n, sound.params),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: _kMuted, fontSize: 11),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _UseTag(l10n.soundLibraryUses(uses), used: uses > 0),
          _menu(context, l10n, engine, uses),
        ],
      ),
      onTap: onTap,
    );
  }

  /// Rename, or delete when no track plays it.
  Widget _menu(
    BuildContext context,
    AppLocalizations l10n,
    LooperEngine engine,
    int uses,
  ) {
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert, size: 18, color: _kMuted),
      onSelected: (action) {
        if (action == 'rename') renameSoundDialog(context, sound);
        if (action == 'delete') engine.deleteSound(sound.id);
      },
      itemBuilder: (_) => [
        PopupMenuItem(value: 'rename', child: Text(l10n.soundLibraryRename)),
        PopupMenuItem(
          value: 'delete',
          enabled: uses == 0,
          child: Text(uses == 0 ? l10n.soundLibraryDelete : l10n.soundLibraryDeleteInUse),
        ),
      ],
    );
  }
}

/// "1 track" on green, or "free" outlined.
class _UseTag extends StatelessWidget {
  final String text;
  final bool used;
  const _UseTag(this.text, {required this.used});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: used ? const Color(0xFF56E39F) : null,
          border: used ? null : Border.all(color: const Color(0xFF363644)),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          text,
          style: TextStyle(
            color: used ? const Color(0xFF0B0B10) : _kMuted,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
}

/// A sound's initial on its colour.
class _Monogram extends StatelessWidget {
  final String name;
  final Color color;
  const _Monogram({required this.name, required this.color});

  @override
  Widget build(BuildContext context) => Container(
        width: 36,
        height: 36,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Text(
          name.characters.firstOrNull?.toUpperCase() ?? '?',
          style: const TextStyle(
            color: Color(0xFF0B0B10),
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
}

/// A line of text in place of an empty list.
class _Empty extends StatelessWidget {
  final String text;
  const _Empty(this.text);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 20),
        child: Text(text, style: const TextStyle(color: _kMuted, fontSize: 13)),
      );
}

/// A warning line, with its icon.
class _WarnLine extends StatelessWidget {
  final String text;
  const _WarnLine(this.text);

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline, size: 16, color: _kWarn),
          const SizedBox(width: 6),
          Expanded(
            child: Text(text, style: const TextStyle(color: _kWarn, fontSize: 12)),
          ),
        ],
      );
}

// ── The sheet of a sound track ────────────────────────────────────────────────

/// What a sound track's row head opens: its sound, and what can be done
/// with it.
class SoundTrackSheet extends StatelessWidget {
  /// The track's hidden instance id.
  final String voiceId;

  /// Creates the sheet of the sound track [voiceId].
  const SoundTrackSheet({super.key, required this.voiceId});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final engine = context.watch<LooperEngine>();
    final rack = context.watch<RackState>();
    final sound = engine.soundOfTrack(voiceId);
    final silent = rack.isSoundVoiceSilent(voiceId);
    final uses = sound == null ? 0 : engine.tracksUsing(sound.id);
    final canEdit = sound != null && !silent;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 22),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _head(l10n, engine, sound),
          if (sound == null) ...[
            const SizedBox(height: 10),
            _WarnLine(l10n.soundTrackMissing),
          ] else if (silent) ...[
            const SizedBox(height: 10),
            _WarnLine(l10n.soundTrackSilent(kMaxChips)),
          ] else if (uses > 1) ...[
            const SizedBox(height: 10),
            Text(l10n.soundTrackShared(uses), style: const TextStyle(color: _kMuted, fontSize: 12)),
          ],
          const SizedBox(height: 14),
          _action(
            key: 'sound-track-edit',
            icon: Icons.tune,
            label: l10n.soundTrackEdit,
            onTap: canEdit ? () => _then(context, () => openSoundEditor(context, voiceId)) : null,
          ),
          _action(
            key: 'sound-track-change',
            icon: Icons.swap_horiz,
            label: l10n.soundLibraryChangeSound,
            onTap: () => _then(context, () => changeTrackSound(context, voiceId)),
          ),
          _action(
            key: 'sound-track-rename',
            icon: Icons.edit,
            label: l10n.soundLibraryRename,
            onTap: sound == null ? null : () => renameSoundDialog(context, sound),
          ),
          _action(
            key: 'sound-track-remove',
            icon: Icons.delete_outline,
            label: l10n.soundTrackRemove,
            onTap: () => _confirmRemove(context, l10n, engine, sound),
          ),
        ],
      ),
    );
  }

  /// The sound's monogram, name and chip.
  Widget _head(AppLocalizations l10n, LooperEngine engine, LibrarySound? sound) {
    final name = sound?.name ?? l10n.looperGridSoundMissing;
    final detail = sound == null ? '' : chipSoundSummary(l10n, sound.params);
    return Row(
      children: [
        _Monogram(
          name: name,
          color: sound == null ? _kMuted : soundColor(engine, sound),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Color(0xFFECECF3),
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                l10n.soundTrackSheetSubtitle(detail),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: _kMuted, fontSize: 12),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// One action of the sheet.
  Widget _action({
    required String key,
    required IconData icon,
    required String label,
    required VoidCallback? onTap,
  }) =>
      ListTile(
        key: ValueKey(key),
        contentPadding: EdgeInsets.zero,
        leading: Icon(icon),
        title: Text(label),
        enabled: onTap != null,
        onTap: onTap,
      );

  /// Closes the sheet, then runs [next] from the screen under it.
  void _then(BuildContext context, void Function() next) {
    Navigator.pop(context);
    next();
  }

  /// Asks before removing the track and its clips.
  Future<void> _confirmRemove(
    BuildContext context,
    AppLocalizations l10n,
    LooperEngine engine,
    LibrarySound? sound,
  ) async {
    final name = sound?.name ?? l10n.looperGridSoundMissing;
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text(l10n.soundTrackRemoveConfirm(name)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.actionCancel),
          ),
          TextButton(
            key: const ValueKey('sound-track-remove-yes'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.soundTrackRemove),
          ),
        ],
      ),
    );
    if (yes != true) return;
    engine.removeSoundTrack(voiceId);
    if (context.mounted) Navigator.pop(context);
  }
}

// ── The sound editor ──────────────────────────────────────────────────────────

/// The sound of a track on the Chip module's panel: every knob turned
/// changes the library sound, and so every track that plays it.
class SoundEditorPage extends StatelessWidget {
  /// The track's hidden instance id.
  final String voiceId;

  /// Creates the editor of the sound track [voiceId]'s sound.
  const SoundEditorPage({super.key, required this.voiceId});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final engine = context.watch<LooperEngine>();
    final voice = context.watch<RackState>().soundVoice(voiceId);
    final sound = engine.soundOfTrack(voiceId);
    final uses = sound == null ? 0 : engine.tracksUsing(sound.id);
    return Scaffold(
      backgroundColor: const Color(0xFF0B0B10),
      appBar: AppBar(
        title: Text(sound?.name ?? l10n.looperGridSoundMissing),
        actions: [
          if (sound != null)
            IconButton(
              tooltip: l10n.soundLibraryRename,
              icon: const Icon(Icons.edit),
              onPressed: () => renameSoundDialog(context, sound),
            ),
        ],
      ),
      body: voice == null
          ? Center(child: Text(l10n.soundTrackMissing))
          : SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (uses > 1)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: Text(
                        l10n.soundTrackShared(uses),
                        style: const TextStyle(color: _kMuted, fontSize: 12),
                      ),
                    ),
                  ChipSlotUI(instance: voice),
                ],
              ),
            ),
    );
  }
}
