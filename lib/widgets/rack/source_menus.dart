import 'package:flutter/material.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/gfpa_plugin_instance.dart';
import '../../models/grooveforge_keyboard_plugin.dart';
import '../../services/rack_state.dart';
import 'gfpa_label.dart';

/// The menus that end a card with where a module's input comes from, read
/// as phrases: "Chords from [keyboard]", "Scale from [Xen]".
///
/// - **Chords** ([chords]): the keyboard whose held chord sets a
///   harmonizer's voices, or none to set them by hand. Stored in the
///   slot's [GFpaPluginInstance.masterSlotId], the field the Audio
///   Harmonizer's chord cable writes too. The MIDI Harmonizer has no such
///   cable (its MIDI IN takes the notes it harmonizes), so this menu is its
///   only way in.
/// - **Scale** ([scale]): this panel, or a Xen or Jam Mode module of the
///   rack, for an audio effect that follows a scale (the Autotune, the
///   Audio Harmonizer). Picking a module patches the effect into it, as the
///   scale cable on the back panel does (the module's target list is that
///   cable). With no Xen or Jam Mode in the rack, a line says one could
///   set the scale, which is how the player learns it.
///
/// Either way the menu and the cables write the same field, so they never
/// disagree. The menus form a small table: labels right-aligned in one
/// column, menus left-aligned in the next, so two menus line up.
class SourceMenus extends StatelessWidget {
  /// Creates the menus for the module in rack slot [slotId].
  const SourceMenus({
    super.key,
    required this.slotId,
    this.chords = false,
    this.scale = false,
  });

  /// The module's rack slot.
  final String slotId;

  /// Whether to offer the keyboard to take chords from.
  final bool chords;

  /// Whether to offer the module to take the scale from.
  final bool scale;

  /// Gap between the two rows, and between a label and its menu.
  static const _rowGap = 12.0;
  static const _labelGap = 10.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final rack = context.watch<RackState>();
    final scaleSources = _scaleSources(rack);
    final rows = <TableRow>[
      if (chords) _chordRow(l10n, rack),
      if (scale && scaleSources.isNotEmpty)
        _scaleRow(l10n, rack, scaleSources),
    ];
    final hint = scale && scaleSources.isEmpty ? _hint(l10n) : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (rows.isNotEmpty)
          Table(
            columnWidths: const {
              0: IntrinsicColumnWidth(),
              1: FlexColumnWidth(),
            },
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            children: rows,
          ),
        if (rows.isNotEmpty && hint != null) const SizedBox(height: _rowGap),
        if (hint != null) hint,
      ],
    );
  }

  /// "Chords from": none, then each keyboard of the rack.
  TableRow _chordRow(AppLocalizations l10n, RackState rack) {
    final keyboards =
        rack.plugins.whereType<GrooveForgeKeyboardPlugin>().toList();
    final current = _masterOf(rack);
    // A keyboard removed since keeps no entry: show "none" rather than throw.
    final selected = keyboards.indexWhere((k) => k.id == current) + 1;
    return _row(
      l10n.harmonizerChordSourceLabel,
      [
        l10n.harmonizerChordSourceNone,
        for (final k in keyboards) gfpaSlotHeaderName(l10n, k),
      ],
      selected,
      (i) => rack.setChordSource(slotId, i == 0 ? null : keyboards[i - 1].id),
    );
  }

  /// "Scale from": this panel, then each Xen or Jam Mode module.
  TableRow _scaleRow(
    AppLocalizations l10n,
    RackState rack,
    List<GFpaPluginInstance> sources,
  ) {
    final current = rack.scaleSourceFor(slotId);
    final selected = sources.indexWhere((p) => p.id == current) + 1;
    return _row(
      l10n.scaleSourceFrom,
      [
        l10n.scaleSourceThisPanel,
        for (final p in sources) gfpaSlotHeaderName(l10n, p),
      ],
      selected,
      (i) => rack.setScaleSource(slotId, i == 0 ? null : sources[i - 1].id),
    );
  }

  /// One row of the table: [label], then its menu of [options].
  TableRow _row(
    String label,
    List<String> options,
    int selected,
    ValueChanged<int> onChanged,
  ) {
    return TableRow(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(0, _rowGap / 2, _labelGap, _rowGap / 2),
          child: Text(
            label,
            textAlign: TextAlign.right,
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          // An empty label: the table's first column carries it.
          child: GFDropdownSelector(
            label: '',
            options: options,
            selectedIndex: selected,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }

  /// The keyboard the module follows, if any.
  String? _masterOf(RackState rack) {
    for (final p in rack.plugins.whereType<GFpaPluginInstance>()) {
      if (p.id == slotId) return p.masterSlotId;
    }
    return null;
  }

  /// The rack's Xen and Jam Mode modules, in rack order.
  static List<GFpaPluginInstance> _scaleSources(RackState rack) {
    return [
      for (final p in rack.plugins.whereType<GFpaPluginInstance>())
        if (p.pluginId == 'com.grooveforge.xen' ||
            p.pluginId == 'com.grooveforge.jammode')
          p,
    ];
  }

  /// The line shown when the rack has no module to take the scale from.
  Widget _hint(AppLocalizations l10n) {
    return Text(
      l10n.scaleSourceHint,
      style: const TextStyle(
        color: Color(0xFF9D9DB0),
        fontSize: 12,
        height: 1.45,
      ),
    );
  }
}
