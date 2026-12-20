import 'dart:io';

import '../../services/file_picker_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart' show GFPanelZone;
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/chip_model.dart';
import '../../models/drum_generator_plugin_instance.dart';
import '../../models/gfpa_plugin_instance.dart';
import '../../models/plugin_instance.dart';
import '../../models/drum_pattern_data.dart';
import '../../services/audio_engine.dart';
import '../../services/audio_graph.dart';
import '../../services/generator_routing.dart';
import '../../services/drum_generator_engine.dart';
import '../../services/drum_pattern_registry.dart';
import '../../services/rack_state.dart';
import '../../services/transport_engine.dart';
import '../song_form_link.dart';
import 'looper_labels.dart';
import 'slot_cc_bindings.dart';

// ── Main widget ───────────────────────────────────────────────────────────────

/// The panel of a [DrumGeneratorPluginInstance] rack slot, on the cards every
/// module shares ([GFModulePanel]):
///
/// - **Drums** (front): Play, the style, Swing and Human feel; the song form
///   at the foot of the card.
/// - **Structure** (fine tuning): count-in, breaks, fills, crash after a
///   fill and the dynamic build.
/// - **Sound** (fine tuning): "Plays on" (its own soundfont or a Chip's drum
///   kit), the soundfont and a custom `.gfdrum` pattern.
///
/// A wide screen shows the fine-tuning cards beside the front one when they
/// fit; a phone shows one tab per card.
class DrumGeneratorSlotUI extends StatefulWidget {
  /// The plugin instance this UI controls.
  final DrumGeneratorPluginInstance plugin;

  const DrumGeneratorSlotUI({super.key, required this.plugin});

  @override
  State<DrumGeneratorSlotUI> createState() => _DrumGeneratorSlotUIState();
}

class _DrumGeneratorSlotUIState extends State<DrumGeneratorSlotUI> {
  @override
  void initState() {
    super.initState();
    // Ensure a session is registered for this slot when the UI first renders.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<DrumGeneratorEngine>().ensureSession(
            widget.plugin.id,
            widget.plugin,
          );
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // Rebuilt whenever the engine notifies: Play, the style and the other
    // settings stay in step when the engine changes the plugin instance.
    return ListenableBuilder(
      listenable: context.read<DrumGeneratorEngine>(),
      builder: (context, _) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 10),
        child: GFModulePanel(
          memoryKey: widget.plugin,
          fineTuningLabel: l10n.gfpaPanelFineTuning,
          cards: [
            _drumsCard(l10n),
            _structureCard(l10n),
            _soundCard(l10n),
            if (_ccCard(l10n) case final cc?) cc,
          ],
        ),
      ),
    );
  }

  DrumGeneratorPluginInstance get _plugin => widget.plugin;

  /// Width of a block holding a sentence or a menu.
  static const _textBlockWidth = 260.0;

  /// Width of the structure block: its count-in segments show "2 bars" and
  /// "Chopsticks" whole.
  static const _structureBlockWidth = 330.0;

  // ── Cards ─────────────────────────────────────────────────────────────────

  /// Drums: what is played during a song.
  GFPanelCard _drumsCard(AppLocalizations l10n) {
    return GFPanelCard(
      id: 'drums',
      title: l10n.drumGeneratorCardDrums,
      footer: (_) => const SongFormLink(),
      blocks: (m, _) => [
        GFPanelBlock(
          index: 0,
          minWidth: _textBlockWidth,
          builder: (context, _) => _parts(m, [
            _PlayPad(plugin: _plugin, metrics: m),
            _StyleMenu(plugin: _plugin),
          ]),
        ),
        GFPanelBlock(
          index: 1,
          minWidth: 2 * m.knobCellWidth,
          builder: (context, _) => _knobRow(m, [
            _swingKnob(l10n, m),
            _humanizeKnob(l10n, m),
          ]),
        ),
      ],
    );
  }

  /// Structure: how a phrase starts, breaks and ends, set once per song.
  GFPanelCard _structureCard(AppLocalizations l10n) {
    return GFPanelCard(
      id: 'structure',
      title: l10n.drumGeneratorCardStructure,
      zone: GFPanelZone.fine,
      blocks: (m, _) => [
        GFPanelBlock(
          minWidth: _structureBlockWidth,
          builder: (context, _) => _structureBlock(context, l10n, m),
        ),
      ],
    );
  }

  /// MIDI controller: start/stop, swing, feel and pattern bound to CCs.
  GFPanelCard? _ccCard(AppLocalizations l10n) => slotCcCard(
        slotId: _plugin.id,
        registryId: '_drum_generator',
        slotName: _plugin.shownName,
        title: l10n.ccCardTitle,
        caption: l10n.ccCardCaption,
      );

  /// Sound: what plays the hits (the slot's soundfont, or a Chip's drum
  /// kit), the soundfont, and a pattern file of one's own.
  /// Whether the slot's MIDI OUT is cabled nowhere: its hits then play its
  /// own soundfont, which the Sound card lets the user pick.
  bool _routedNowhere(BuildContext context) {
    context.watch<AudioGraph>();
    return generatorTargets(context.read<RackState>(), _plugin.id).isEmpty;
  }

  GFPanelCard _soundCard(AppLocalizations l10n) {
    return GFPanelCard(
      id: 'sound',
      title: l10n.drumGeneratorCardSound,
      zone: GFPanelZone.fine,
      blocks: (m, _) => [
        GFPanelBlock(
          minWidth: _textBlockWidth,
          builder: (context, _) => _parts(m, [
            _PlaysOnMenu(plugin: _plugin),
            if (_routedNowhere(context)) _SoundfontMenu(plugin: _plugin),
            _caption(l10n.drumGeneratorCustomPatternCaption),
            Row(
              children: [
                Flexible(child: _LoadPatternButton(plugin: _plugin)),
                const SizedBox(width: 4),
                const _FormatGuideButton(),
              ],
            ),
          ]),
        ),
      ],
    );
  }

  /// Count-in and breaks as segments, fills as a menu, then two pads. With
  /// a song form the form places the breaks: their choice locks and says so.
  Widget _structureBlock(
    BuildContext context,
    AppLocalizations l10n,
    GFPanelMetrics m,
  ) {
    final config = _plugin.structureConfig;
    final songActive = context.watch<DrumGeneratorEngine>().song.isActive;
    return _parts(m, [
      GFSegmentedChoice(
        label: l10n.drumGeneratorIntroLabel,
        options: [
          l10n.drumGeneratorIntroNone,
          l10n.drumGeneratorIntroCountIn1,
          l10n.drumGeneratorIntroCountIn2,
          l10n.drumGeneratorIntroChopsticksShort,
        ],
        selectedIndex: config.introType.index,
        segmentHeight: m.segmentHeight,
        maxWidth: m.wide ? 420 : double.infinity,
        onChanged: (i) => _setStructure(
          config.copyWith(introType: DrumIntroType.values[i]),
        ),
      ),
      GFSegmentedChoice(
        label: l10n.drumGeneratorBreakLabel,
        options: [
          l10n.drumGeneratorBreakNone,
          l10n.drumGeneratorBreakRare,
          l10n.drumGeneratorBreakOccasional,
          l10n.drumGeneratorBreakFrequent,
        ],
        selectedIndex: config.breakFrequency.index,
        segmentHeight: m.segmentHeight,
        maxWidth: m.wide ? 420 : double.infinity,
        locked: songActive,
        onChanged: (i) => _setStructure(
          config.copyWith(breakFrequency: DrumBreakFrequency.values[i]),
        ),
      ),
      if (songActive) _caption(l10n.drumGeneratorBreaksLocked),
      Align(
        alignment: Alignment.centerLeft,
        child: GFDropdownSelector(
          label: l10n.drumGeneratorFillLabel,
          options: [
            l10n.drumGeneratorFillOff,
            l10n.drumGeneratorFillEvery4,
            l10n.drumGeneratorFillEvery8,
            l10n.drumGeneratorFillEvery16,
            l10n.drumGeneratorFillRandom,
          ],
          selectedIndex: config.fillFrequency.index,
          onChanged: (i) => _setStructure(
            config.copyWith(fillFrequency: DrumFillFrequency.values[i]),
          ),
        ),
      ),
      _padRow(m, [
        GFPadToggle(
          label: l10n.drumGeneratorCrashAfterFill,
          value: config.crashAfterFill,
          minHeight: m.padHeight,
          onChanged: (v) => _setStructure(config.copyWith(crashAfterFill: v)),
        ),
        GFPadToggle(
          label: l10n.drumGeneratorDynamicBuild,
          value: config.dynamicBuild,
          minHeight: m.padHeight,
          onChanged: (v) => _setStructure(config.copyWith(dynamicBuild: v)),
        ),
      ]),
    ]);
  }

  /// Stores a new structure and tells the engine.
  void _setStructure(DrumStructureConfig config) {
    _plugin.structureConfig = config;
    context.read<DrumGeneratorEngine>().markDirty();
  }

  // ── Knobs ─────────────────────────────────────────────────────────────────

  /// Swing, from the pattern's own feel ("Pattern", the far left) to heavy
  /// swing at 75 %: the share of a beat its first half takes, as on an MPC.
  /// The far left is no override, so a swung pattern keeps its swing.
  Widget _swingKnob(AppLocalizations l10n, GFPanelMetrics m) {
    final swing = _plugin.swingOverride;
    return _knob(
      m,
      label: l10n.drumGeneratorSwingLabel,
      value: swing ?? 0.5,
      min: 0.5,
      max: 0.75,
      readout: swing == null
          ? l10n.drumGeneratorSwingPattern
          : '${(swing * 100).round()} %',
      onChanged: (v) {
        // A small deadband at the far left: back to the pattern's swing.
        _plugin.swingOverride = (v - 0.5).abs() < 0.005 ? null : v;
        context.read<DrumGeneratorEngine>().markDirty();
      },
    );
  }

  /// Human feel: 0 plays every hit on the grid, 100 % like a live drummer.
  Widget _humanizeKnob(AppLocalizations l10n, GFPanelMetrics m) {
    final amount = _plugin.humanizationAmount;
    return _knob(
      m,
      label: l10n.drumGeneratorHumanizeLabel,
      value: amount,
      min: 0,
      max: 1,
      readout: '${(amount * 100).round()} %',
      onChanged: (v) {
        _plugin.humanizationAmount = v;
        context.read<DrumGeneratorEngine>().markDirty();
      },
    );
  }

  /// A knob at the panel's size, its value printed under it.
  Widget _knob(
    GFPanelMetrics m, {
    required String label,
    required double value,
    required double min,
    required double max,
    required String readout,
    required ValueChanged<double> onChanged,
  }) {
    return RotaryKnob(
      value: value,
      min: min,
      max: max,
      label: label,
      valueLabel: readout,
      size: m.knob,
      labelFontSize: m.labelFont,
      valueFontSize: m.valueFont,
      zoomOnDrag: m.compact,
      onChanged: onChanged,
    );
  }

  // ── Layout helpers ────────────────────────────────────────────────────────

  /// A block's parts one under the other, the panel's gap between them.
  static Widget _parts(GFPanelMetrics m, List<Widget> parts) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < parts.length; i++) ...[
          if (i > 0) SizedBox(height: m.partGap),
          parts[i],
        ],
      ],
    );
  }

  /// Knobs on one row: in their own columns on a wide screen, sharing the
  /// row on a phone.
  static Widget _knobRow(GFPanelMetrics m, List<Widget> knobs) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final knob in knobs)
          m.wide
              ? SizedBox(width: m.knobCellWidth, child: Center(child: knob))
              : Expanded(child: Center(child: knob)),
      ],
    );
  }

  /// Pads side by side: wrapping on a wide screen, sharing the row on a
  /// phone.
  static Widget _padRow(GFPanelMetrics m, List<Widget> pads) {
    if (m.wide) return Wrap(spacing: 8, runSpacing: 8, children: pads);
    return Row(
      children: [
        for (var i = 0; i < pads.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(child: pads[i]),
        ],
      ],
    );
  }

  /// A sentence explaining a setting, in the panel's caption style.
  static Widget _caption(String text) => GFHelpText(text);
}

// ── Play ──────────────────────────────────────────────────────────────────────

/// The pad that starts and stops the drums. Starting them while the
/// transport is stopped starts the transport too.
class _PlayPad extends StatelessWidget {
  final DrumGeneratorPluginInstance plugin;
  final GFPanelMetrics metrics;

  const _PlayPad({required this.plugin, required this.metrics});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final pad = GFPadToggle(
      label: l10n.drumGeneratorPlay,
      value: plugin.isActive,
      minHeight: metrics.padHeight,
      onChanged: (on) => _onChanged(context, on),
    );
    // A pad as wide as its name on a wide screen, the row on a phone.
    return metrics.wide ? Align(alignment: Alignment.centerLeft, child: pad) : pad;
  }

  void _onChanged(BuildContext context, bool on) {
    context.read<DrumGeneratorEngine>().setActive(plugin.id, on);
    if (on && !context.read<TransportEngine>().isPlaying) {
      context.read<TransportEngine>().play();
    }
  }
}

// ── Style ─────────────────────────────────────────────────────────────────────

/// The style menu: every registered pattern as "Family — Name", grouped by
/// family, with the loaded custom pattern first when there is one.
class _StyleMenu extends StatelessWidget {
  final DrumGeneratorPluginInstance plugin;

  const _StyleMenu({required this.plugin});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final registry = DrumPatternRegistry.instance;
    if (registry.all.isEmpty) {
      return Text(
        l10n.drumGeneratorNoPatternsFound,
        style: const TextStyle(color: Colors.white38, fontSize: 12),
      );
    }
    final custom = plugin.customPatternPath != null
        ? context.read<DrumGeneratorEngine>().patternFor(plugin.id)
        : null;
    final patterns = _patternsByFamily(registry);
    final options = [
      // The loaded file's own name, as the bundled patterns show theirs.
      if (plugin.customPatternPath != null)
        custom?.name ?? l10n.drumGeneratorCustomPattern,
      for (final p in patterns) '${_familyLabel(l10n, p.family)} — ${p.name}',
    ];
    final offset = plugin.customPatternPath != null ? 1 : 0;
    final current = patterns.indexWhere((p) => p.id == plugin.builtinPatternId);
    final selected = offset == 1 ? 0 : (current < 0 ? 0 : current);
    return Align(
      alignment: Alignment.centerLeft,
      child: GFDropdownSelector(
        label: l10n.drumGeneratorStyleLabel,
        options: options,
        selectedIndex: selected,
        onChanged: (i) {
          if (i < offset) return; // the custom pattern is already loaded
          context
              .read<DrumGeneratorEngine>()
              .loadBuiltinPattern(plugin.id, patterns[i - offset].id);
        },
      ),
    );
  }

  /// Every registered pattern, family after family.
  static List<DrumPatternData> _patternsByFamily(DrumPatternRegistry registry) {
    return [
      for (final family in registry.families)
        ...registry.all.where((p) => p.family == family),
    ];
  }

  /// Returns a localised family label.
  static String _familyLabel(AppLocalizations l10n, String family) {
    switch (family) {
      case 'rock':
        return l10n.drumGeneratorFamilyRock;
      case 'jazz':
        return l10n.drumGeneratorFamilyJazz;
      case 'funk':
        return l10n.drumGeneratorFamilyFunk;
      case 'latin':
        return l10n.drumGeneratorFamilyLatin;
      case 'celtic':
        return l10n.drumGeneratorFamilyCeltic;
      case 'pop':
        return l10n.drumGeneratorFamilyPop;
      case 'electronic':
        return l10n.drumGeneratorFamilyElectronic;
      case 'world':
        return l10n.drumGeneratorFamilyWorld;
      case 'metal':
        return l10n.drumGeneratorFamilyMetal;
      case 'country':
        return l10n.drumGeneratorFamilyCountry;
      case 'folk':
        return l10n.drumGeneratorFamilyFolk;
      case 'march':
        return l10n.drumGeneratorFamilyMarch;
      case 'reggae':
        return l10n.drumGeneratorFamilyReggae;
      case 'rnb':
        return l10n.drumGeneratorFamilyRnb;
      case 'arabic':
        return l10n.drumGeneratorFamilyArabic;
      case 'turkish':
        return l10n.drumGeneratorFamilyTurkish;
      case 'persian':
        return l10n.drumGeneratorFamilyPersian;
      case 'indian':
        return l10n.drumGeneratorFamilyIndian;
      case 'fareast':
        return l10n.drumGeneratorFamilyFarEast;
      default:
        return family;
    }
  }
}

// ── Plays on ──────────────────────────────────────────────────────────────────

/// "Plays on": the slot's own soundfont, or an instrument of the rack (the
/// Chips first, which play the hits on their drum kit).
///
/// A shortcut for the cable of the slot's MIDI OUT: picking an instrument
/// lays one cable into it, in place of any others; "Its soundfont" lifts
/// them. With several cables (laid in the patch view), the menu shows the
/// first and says how many. A Chip set to another channel than its drum
/// kit gets a warning under the menu.
class _PlaysOnMenu extends StatelessWidget {
  final DrumGeneratorPluginInstance plugin;

  const _PlaysOnMenu({required this.plugin});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final rack = context.watch<RackState>();
    // The cables are the route: rebuild when they change.
    context.watch<AudioGraph>();
    final instruments = _ordered(rack.loopableInstruments);
    final targets = generatorTargets(rack, plugin.id);
    final index = targets.isEmpty
        ? -1
        : instruments.indexWhere((p) => p.id == targets.first);
    final warning = _warning(l10n, rack, targets);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        GFDropdownSelector(
          label: l10n.drumPlaysOnLabel,
          options: [
            l10n.drumPlaysOnOwnSound,
            for (final p in instruments) looperInstrumentLabel(l10n, p),
          ],
          selectedIndex: index + 1,
          onChanged: (i) => setGeneratorTarget(
            context.read<AudioGraph>(),
            plugin.id,
            i == 0 ? null : instruments[i - 1].id,
          ),
        ),
        if (targets.length > 1) ...[
          const SizedBox(height: 4),
          Text(
            l10n.generatorPlaysOnSeveral(targets.length),
            style: const TextStyle(color: Colors.white54, fontSize: 12),
          ),
        ],
        if (warning != null) ...[
          const SizedBox(height: 4),
          Text(
            warning,
            style: const TextStyle(color: Colors.orangeAccent, fontSize: 12),
          ),
        ],
      ],
    );
  }

  /// [instruments] with the Chips first (their drum kit is what a drum
  /// slot usually plays on), rack order otherwise.
  static List<PluginInstance> _ordered(List<PluginInstance> instruments) {
    bool isChip(PluginInstance p) =>
        p is GFpaPluginInstance && p.pluginId == kChipPluginId;
    return [
      ...instruments.where(isChip),
      ...instruments.where((p) => !isChip(p)),
    ];
  }

  /// Why the hits will not sound as drums, or null when they will: a Chip
  /// they play on is set to another channel than its drum kit.
  String? _warning(
    AppLocalizations l10n,
    RackState rack,
    List<String> targets,
  ) {
    for (final id in targets) {
      final p = rack.plugins.where((p) => p.id == id).firstOrNull;
      if (p is! GFpaPluginInstance || p.pluginId != kChipPluginId) continue;
      final norm = (p.state['channel'] as num?)?.toDouble() ?? 0.0;
      final channel =
          ChipChannel.at((norm * (ChipChannel.values.length - 1)).round());
      if (channel != ChipChannel.kit) return l10n.drumPlaysOnNotKit;
    }
    return null;
  }
}

// ── Soundfont ─────────────────────────────────────────────────────────────────

/// The soundfont menu: every soundfont already loaded in the app (the list
/// the keyboards show), the default one first. Rebuilt when that list
/// changes; a hint instead when there is none.
class _SoundfontMenu extends StatelessWidget {
  final DrumGeneratorPluginInstance plugin;

  const _SoundfontMenu({required this.plugin});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final engine = context.read<AudioEngine>();
    return ValueListenableBuilder<int>(
      valueListenable: engine.stateNotifier,
      builder: (context, _, _) {
        final soundfonts = engine.loadedSoundfonts;
        if (soundfonts.isEmpty) {
          return Text(
            l10n.drumGeneratorNoSoundfonts,
            style: const TextStyle(
              color: Colors.white38,
              fontSize: 12,
              fontStyle: FontStyle.italic,
            ),
          );
        }
        final sorted = _defaultFirst(soundfonts);
        // A stored path that is no longer loaded shows the first one.
        final current = sorted.indexOf(plugin.soundfontPath ?? '');
        return Align(
          alignment: Alignment.centerLeft,
          child: GFDropdownSelector(
            label: l10n.drumGeneratorSoundfontLabel,
            options: [for (final path in sorted) _name(l10n, path)],
            selectedIndex: current < 0 ? 0 : current,
            onChanged: (i) => context
                .read<DrumGeneratorEngine>()
                .setSoundfont(plugin.id, sorted[i]),
          ),
        );
      },
    );
  }

  /// Whether [path] is the soundfont the app ships with.
  static bool _isDefault(String path) =>
      path.endsWith('default_soundfont.sf2');

  /// [soundfonts] sorted by path, the default one first.
  static List<String> _defaultFirst(List<String> soundfonts) {
    return List<String>.from(soundfonts)
      ..sort((a, b) {
        if (_isDefault(a) != _isDefault(b)) return _isDefault(a) ? -1 : 1;
        return a.compareTo(b);
      });
  }

  /// A soundfont's name: its file name, or "Default soundfont".
  static String _name(AppLocalizations l10n, String path) {
    if (_isDefault(path)) return l10n.patchDefaultSoundfont;
    return path.split(kIsWeb ? '/' : Platform.pathSeparator).last;
  }
}

// ── Load .gfdrum button ───────────────────────────────────────────────────────

/// Button that opens a file picker for a custom `.gfdrum` pattern file.
class _LoadPatternButton extends StatelessWidget {
  final DrumGeneratorPluginInstance plugin;

  const _LoadPatternButton({required this.plugin});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: Colors.orangeAccent,
        side: const BorderSide(color: Color(0xFF2A2A3F)),
      ),
      icon: const Icon(Icons.file_open, size: 16),
      label: Text(l10n.drumGeneratorLoadPattern, overflow: TextOverflow.ellipsis),
      onPressed: () => _pickPattern(context),
    );
  }

  Future<void> _pickPattern(BuildContext context) async {
    if (kIsWeb) return; // File picker not available on web for this extension.

    final path = await FilePickerService.pickFile(
      context: context,
      allowedExtensions: ['gfdrum'],
    );
    if (path == null) return;

    String? content;
    try {
      content = await File(path).readAsString();
    } catch (e) {
      debugPrint('drum generator: cannot read $path: $e');
    }
    if (!context.mounted) return;
    final loaded = content != null &&
        context
            .read<DrumGeneratorEngine>()
            .loadCustomPattern(plugin.id, content, path);
    if (!loaded) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            AppLocalizations.of(context)!.drumGeneratorLoadFailed,
          ),
        ),
      );
    }
  }
}

// ── Format guide button ───────────────────────────────────────────────────────

/// Button that shows the `.gfdrum` format guide in an AlertDialog.
class _FormatGuideButton extends StatelessWidget {
  const _FormatGuideButton();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return IconButton(
      icon: const Icon(Icons.help_outline, color: Colors.white38),
      tooltip: l10n.drumGeneratorFormatGuide,
      onPressed: () => _showGuide(context),
    );
  }

  void _showGuide(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1C1C2A),
        title: Text(
          l10n.drumGeneratorFormatGuideTitle,
          style: const TextStyle(color: Colors.white),
        ),
        content: SingleChildScrollView(
          child: Text(
            l10n.drumGeneratorFormatGuideContent,
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.actionDone),
          ),
        ],
      ),
    );
  }
}
