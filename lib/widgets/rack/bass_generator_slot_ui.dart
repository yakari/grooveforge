import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/bass_generator_plugin_instance.dart';
import '../../models/gfpa_plugin_instance.dart';
import '../../models/plugin_instance.dart';
import '../../services/audio_graph.dart';
import '../../services/bass_generator_engine.dart';
import '../../services/generator_routing.dart';
import '../../services/rack_state.dart';
import '../../services/song_structure.dart';
import '../../services/transport_engine.dart';
import '../song_form_link.dart';
import 'looper_labels.dart';

// ── Design tokens (shared look with the drum generator) ──────────────────────

const _kBg = Color(0xFF15151F);
const _kBorder = Color(0xFF2A2A3F);
const _kPanel = Color(0xFF1C1C2A);
const _kAccent = Color(0xFF4FC3F7);
const _kWarn = Colors.amberAccent;
const _kMuted = Colors.white54;

/// The localized name of a bass style.
String bassStyleLabel(AppLocalizations l10n, BassStyle style) =>
    switch (style) {
      BassStyle.root => l10n.bassStyleRoot,
      BassStyle.rootFifth => l10n.bassStyleRootFifth,
      BassStyle.octaves => l10n.bassStyleOctaves,
      BassStyle.walking => l10n.bassStyleWalking,
      BassStyle.arpeggio => l10n.bassStyleArpeggio,
    };

/// The localized name of an arpeggio shape.
String bassArpPatternLabel(AppLocalizations l10n, BassArpPattern pattern) =>
    switch (pattern) {
      BassArpPattern.upDown => l10n.bassArpUpDown,
      BassArpPattern.alberti => l10n.bassArpAlberti,
      BassArpPattern.rolling => l10n.bassArpRolling,
      BassArpPattern.rising => l10n.bassArpRising,
    };

/// The localized label of a Walking colour.
String bassWalkColorLabel(AppLocalizations l10n, BassWalkColor color) =>
    switch (color) {
      BassWalkColor.simple => l10n.bassWalkSimple,
      BassWalkColor.jazz => l10n.bassWalkJazz,
    };

/// Front panel of a Bass Generator slot: on/off, the instrument it plays
/// on, its style, register, feel and velocity, a reminder of the song form
/// (whose chords it follows), and a line saying what it plays now or why
/// it is silent.
class BassGeneratorSlotUI extends StatefulWidget {
  /// The slot's settings.
  final BassGeneratorPluginInstance plugin;

  const BassGeneratorSlotUI({super.key, required this.plugin});

  @override
  State<BassGeneratorSlotUI> createState() => _BassGeneratorSlotUIState();
}

class _BassGeneratorSlotUIState extends State<BassGeneratorSlotUI> {
  @override
  void initState() {
    super.initState();
    // The splash screen registers restored slots; this covers a slot added
    // later, and a project opened over this one.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context
          .read<BassGeneratorEngine>()
          .ensureSession(widget.plugin.id, widget.plugin);
    });
  }

  @override
  Widget build(BuildContext context) {
    context.watch<BassGeneratorEngine>();
    final plugin = widget.plugin;
    return Container(
      margin: const EdgeInsets.fromLTRB(8, 0, 8, 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _kBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _kBorder),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 500;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              _TopRow(plugin: plugin, wide: wide),
              const SizedBox(height: 10),
              _StyleChips(plugin: plugin),
              if (plugin.style == BassStyle.arpeggio) ...[
                const SizedBox(height: 8),
                _ArpPatternDropdown(plugin: plugin),
              ],
              if (plugin.style == BassStyle.walking) ...[
                const SizedBox(height: 8),
                _WalkColorDropdown(plugin: plugin),
              ],
              const SizedBox(height: 10),
              if (wide)
                Row(
                  children: [
                    _OctaveStepper(plugin: plugin),
                    const SizedBox(width: 16),
                    _FollowKickSwitch(plugin: plugin),
                    const SizedBox(width: 16),
                    Expanded(child: _VelocitySlider(plugin: plugin)),
                  ],
                )
              else ...[
                // Wraps onto two lines on a narrow phone.
                Wrap(
                  spacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _OctaveStepper(plugin: plugin),
                    _FollowKickSwitch(plugin: plugin),
                  ],
                ),
                _VelocitySlider(plugin: plugin),
              ],
              const SizedBox(height: 10),
              const SongFormLink(),
              const SizedBox(height: 8),
              _StatusLine(plugin: plugin),
            ],
          );
        },
      ),
    );
  }
}

/// On/off switch and the "Plays on" instrument menu, side by side on a
/// wide screen, stacked on a phone.
class _TopRow extends StatelessWidget {
  final BassGeneratorPluginInstance plugin;
  final bool wide;

  const _TopRow({required this.plugin, required this.wide});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final engine = context.read<BassGeneratorEngine>();
    final toggle = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(l10n.bassActiveLabel,
            style: const TextStyle(fontSize: 12, color: Colors.white70)),
        const SizedBox(width: 4),
        Switch(
          value: plugin.isActive,
          activeThumbColor: _kAccent,
          onChanged: (on) => engine.setActive(plugin.id, on),
        ),
      ],
    );
    final target = _TargetDropdown(plugin: plugin);
    if (wide) {
      return Row(children: [toggle, const SizedBox(width: 12), Expanded(child: target)]);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [toggle, target],
    );
  }
}

/// "Plays on: `instrument`" — the instrument the bass plays on, from the
/// instruments of the rack (Riff guitars first: a Riff on its low octave
/// is a natural bass; then the Chips).
///
/// A shortcut for the cable of the slot's MIDI OUT: picking an instrument
/// lays one cable into it, in place of any others. With several cables
/// (laid in the patch view), the menu shows the first and says how many.
class _TargetDropdown extends StatelessWidget {
  final BassGeneratorPluginInstance plugin;

  const _TargetDropdown({required this.plugin});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final rack = context.watch<RackState>();
    // The cables are the route: rebuild when they change.
    context.watch<AudioGraph>();
    final instruments = _ordered(rack.loopableInstruments);
    final targets = generatorTargets(rack, plugin.id);
    final current = targets.where((t) => instruments.any((p) => p.id == t)).firstOrNull;
    final row = Row(
      children: [
        Text(l10n.bassPlaysOnLabel,
            style: const TextStyle(fontSize: 12, color: Colors.white70)),
        const SizedBox(width: 8),
        Expanded(
          child: DropdownButton<String>(
            value: current,
            isExpanded: true,
            hint: Text(l10n.bassPickInstrument,
                style: const TextStyle(fontSize: 13, color: _kMuted)),
            dropdownColor: _kPanel,
            style: const TextStyle(fontSize: 13, color: Colors.white),
            underline: Container(height: 1, color: _kBorder),
            items: [
              for (final p in instruments)
                DropdownMenuItem(
                  value: p.id,
                  child: Text(
                    looperInstrumentLabel(l10n, p),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (id) =>
                setGeneratorTarget(context.read<AudioGraph>(), plugin.id, id),
          ),
        ),
      ],
    );
    if (targets.length < 2) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        row,
        Text(l10n.generatorPlaysOnSeveral(targets.length),
            style: const TextStyle(fontSize: 12, color: _kMuted)),
      ],
    );
  }

  /// [instruments] with the Riff guitars first, then the Chips (a
  /// triangle or a drawn wave makes a console bass), rack order otherwise.
  static List<PluginInstance> _ordered(List<PluginInstance> instruments) {
    bool isA(PluginInstance p, String id) =>
        p is GFpaPluginInstance && p.pluginId == id;
    return [
      ...instruments.where((p) => isA(p, kRiffPluginId)),
      ...instruments.where((p) => isA(p, kChipPluginId)),
      ...instruments.where(
          (p) => !isA(p, kRiffPluginId) && !isA(p, kChipPluginId)),
    ];
  }
}

/// One chip per bass style.
class _StyleChips extends StatelessWidget {
  final BassGeneratorPluginInstance plugin;

  const _StyleChips({required this.plugin});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final engine = context.read<BassGeneratorEngine>();
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final style in BassStyle.values)
          ChoiceChip(
            label: Text(bassStyleLabel(l10n, style)),
            selected: plugin.style == style,
            selectedColor: _kAccent.withValues(alpha: 0.3),
            backgroundColor: _kPanel,
            labelStyle: const TextStyle(fontSize: 12.5, color: Colors.white),
            side: const BorderSide(color: _kBorder),
            showCheckmark: false,
            onSelected: (_) => engine.setStyle(plugin.id, style),
          ),
      ],
    );
  }
}

/// "Pattern: Up and down (1-3-5-7)": the shape of the Arpeggio style,
/// shown only while that style is chosen.
class _ArpPatternDropdown extends StatelessWidget {
  final BassGeneratorPluginInstance plugin;

  const _ArpPatternDropdown({required this.plugin});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Row(
      children: [
        Text(l10n.bassArpPatternLabel,
            style: const TextStyle(fontSize: 12, color: Colors.white70)),
        const SizedBox(width: 8),
        Expanded(
          child: DropdownButton<BassArpPattern>(
            value: plugin.arpPattern,
            isExpanded: true,
            dropdownColor: _kPanel,
            style: const TextStyle(fontSize: 13, color: Colors.white),
            underline: Container(height: 1, color: _kBorder),
            items: [
              for (final p in BassArpPattern.values)
                DropdownMenuItem(
                  value: p,
                  child: Text(bassArpPatternLabel(l10n, p),
                      overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (p) {
              if (p == null) return;
              context.read<BassGeneratorEngine>().setArpPattern(plugin.id, p);
            },
          ),
        ),
      ],
    );
  }
}

/// "Colour: Simple (chord and scale notes)": how far the Walking style
/// strays from the chord's scale, shown only while that style is chosen.
class _WalkColorDropdown extends StatelessWidget {
  final BassGeneratorPluginInstance plugin;

  const _WalkColorDropdown({required this.plugin});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Row(
      children: [
        Text(l10n.bassWalkColorLabel,
            style: const TextStyle(fontSize: 12, color: Colors.white70)),
        const SizedBox(width: 8),
        Expanded(
          child: DropdownButton<BassWalkColor>(
            value: plugin.walkColor,
            isExpanded: true,
            dropdownColor: _kPanel,
            style: const TextStyle(fontSize: 13, color: Colors.white),
            underline: Container(height: 1, color: _kBorder),
            items: [
              for (final c in BassWalkColor.values)
                DropdownMenuItem(
                  value: c,
                  child: Text(bassWalkColorLabel(l10n, c),
                      overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (c) {
              if (c == null) return;
              context.read<BassGeneratorEngine>().setWalkColor(plugin.id, c);
            },
          ),
        ),
      ],
    );
  }
}

/// "Octave − 2 +": the register the bass plays in.
class _OctaveStepper extends StatelessWidget {
  final BassGeneratorPluginInstance plugin;

  const _OctaveStepper({required this.plugin});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final engine = context.read<BassGeneratorEngine>();
    final octave = plugin.octave;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(l10n.bassOctaveLabel,
            style: const TextStyle(fontSize: 12, color: Colors.white70)),
        IconButton(
          tooltip: l10n.bassOctaveDown,
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.remove, size: 18),
          onPressed: octave > BassGeneratorPluginInstance.minOctave
              ? () => engine.setOctave(plugin.id, octave - 1)
              : null,
        ),
        Text('$octave',
            style: const TextStyle(fontSize: 14, color: Colors.white)),
        IconButton(
          tooltip: l10n.bassOctaveUp,
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.add, size: 18),
          onPressed: octave < BassGeneratorPluginInstance.maxOctave
              ? () => engine.setOctave(plugin.id, octave + 1)
              : null,
        ),
      ],
    );
  }
}

/// "Follow the kick": the rhythm comes from the drum generator's kick.
class _FollowKickSwitch extends StatelessWidget {
  final BassGeneratorPluginInstance plugin;

  const _FollowKickSwitch({required this.plugin});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Tooltip(
      message: l10n.bassFollowKickTooltip,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(l10n.bassFollowKickLabel,
              style: const TextStyle(fontSize: 12, color: Colors.white70)),
          Switch(
            value: plugin.followKick,
            activeThumbColor: _kAccent,
            onChanged: (on) => context
                .read<BassGeneratorEngine>()
                .setFollowKick(plugin.id, on),
          ),
        ],
      ),
    );
  }
}

/// How hard the bass plays.
class _VelocitySlider extends StatelessWidget {
  final BassGeneratorPluginInstance plugin;

  const _VelocitySlider({required this.plugin});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Row(
      children: [
        Text(l10n.bassVelocityLabel,
            style: const TextStyle(fontSize: 12, color: Colors.white70)),
        Expanded(
          child: Slider(
            value: plugin.velocity.toDouble(),
            min: 1,
            max: 127,
            activeColor: _kAccent,
            onChanged: (v) => context
                .read<BassGeneratorEngine>()
                .setVelocity(plugin.id, v.round()),
          ),
        ),
      ],
    );
  }
}

/// What the bass plays now, or why it is silent: no instrument, the
/// instrument was removed, no song form, no chords written.
class _StatusLine extends StatelessWidget {
  final BassGeneratorPluginInstance plugin;

  const _StatusLine({required this.plugin});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final rack = context.watch<RackState>();
    context.watch<AudioGraph>();
    final song = context.watch<SongStructure>();
    final transport = context.read<TransportEngine>();
    final warning = _warning(l10n, rack, song);
    if (warning != null) {
      return Row(
        children: [
          const Icon(Icons.warning_amber_rounded, size: 16, color: _kWarn),
          const SizedBox(width: 6),
          Expanded(
            child: Text(warning,
                style: const TextStyle(fontSize: 12, color: _kWarn)),
          ),
        ],
      );
    }
    // Updated on every beat while playing; fixed height so the card never
    // moves in time with the music.
    return SizedBox(
      height: 18,
      child: ValueListenableBuilder<int>(
        valueListenable: transport.beatCount,
        builder: (context, _, _) {
          final chord = transport.isPlaying
              ? song.chordAt(transport.positionInBeats + 0.01)
              : null;
          return Text(
            chord == null
                ? l10n.bassStatusReady
                : l10n.bassStatusPlaying(chord.display),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, color: Colors.white70),
          );
        },
      ),
    );
  }

  /// Why the bass cannot play, or null when it can.
  String? _warning(AppLocalizations l10n, RackState rack, SongStructure song) {
    if (generatorTargets(rack, plugin.id).isEmpty) {
      return l10n.bassWarnNoInstrument;
    }
    if (!song.isActive) return l10n.bassWarnNoSongForm;
    if (!song.hasChords) return l10n.bassWarnNoChords;
    return null;
  }
}
