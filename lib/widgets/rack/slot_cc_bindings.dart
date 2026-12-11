// A module's MIDI controller card: every parameter the module lets a
// hardware CC drive, with the CC bound to it, learnt in place.
//
// The same rows as the slot CC dialog (CcParamRegistry → SlotParamTarget
// mappings), drawn as a card of the module's own panel so the bindings sit
// beside the controls they drive.

import 'package:flutter/material.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart' show GFPanelZone;
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../services/cc_labels.dart';
import '../../services/cc_mapping_service.dart';
import '../../services/cc_param_registry.dart';
import '../../services/rack_state.dart';
import 'slot_cc_assign_dialog.dart';

/// The registry ids (see [CcParamRegistry]) of the modules whose panel is
/// not redesigned yet, and so has no [SlotCcBindings] card: their slot
/// header keeps its CC button. Every other module's panel shows the card.
const Set<String> kPanelsWithoutCcCard = {
  '_gf_keyboard',
};

/// Whether the panel of the module [registryId] shows its MIDI controller
/// card. The slot header then drops its CC button, which would only open
/// the same list in a dialog.
bool panelHasCcCard(String registryId) =>
    !kPanelsWithoutCcCard.contains(registryId);

/// The MIDI controller card of a module's panel, among its fine-tuning
/// cards: a [SlotCcBindings] for [slotId]. Null when the module declares no
/// parameter a CC can drive, so the panel has no empty card. [labels] names
/// parameters as the panel does (see [SlotCcBindings.labels]).
GFPanelCard? slotCcCard({
  required String slotId,
  required String registryId,
  required String slotName,
  required String title,
  required String caption,
  Map<String, String> labels = const {},
}) {
  final params = CcParamRegistry.forPluginId(registryId);
  if (params == null || params.isEmpty) return null;
  return GFPanelCard(
    id: 'cc',
    title: title,
    zone: GFPanelZone.fine,
    givesWay: true,
    // Compact mode leaves the list to the slot header's CC button, which
    // opens it in a dialog: the card would cost a tab or a card's height.
    blocks: (m, panelWidth) => m.compact ? const [] : [
      GFPanelBlock(
        // A long list (the Riff's thirty-odd) takes a row of its own and
        // spreads into columns rather than running down the screen.
        minWidth: m.wide && params.length > _kLongList
            ? panelWidth - 34
            : _kRowMinWidth,
        builder: (context, width) => SlotCcBindings(
          slotId: slotId,
          registryId: registryId,
          slotName: slotName,
          caption: caption,
          labels: labels,
          metrics: m,
          width: width,
        ),
      ),
    ],
  );
}

/// Narrowest a parameter's row gets, and the width of a one-column card.
const double _kRowMinWidth = 280;

/// Gap between the rows, across and down.
const double _kRowGap = 8;

/// Beyond this many parameters, the card takes a whole row of the panel.
const int _kLongList = 4;

/// Colour of a bound CC's number.
const _kBoundColor = Color(0xFF56E39F);

/// Colour of the Learn / Change buttons and of a row that is learning.
const _kLearnColor = Color(0xFFFFAD42);

/// The CC bindings of one rack slot, one row per parameter of its plugin:
/// name, how the control acts (switch, steps…), the CC bound to it, and
/// buttons to learn it, change it or remove it. Learning happens in the row
/// itself: it waits for the next CC that moves.
///
/// A parameter that recalls values ([CcParamMode.direct]: one pad per
/// scale) keeps its full editor in the slot CC dialog, which its row opens.
class SlotCcBindings extends StatefulWidget {
  /// The rack slot whose bindings are shown.
  final String slotId;

  /// The plugin's id in [CcParamRegistry] ("_looper" for the MIDI Looper).
  final String registryId;

  /// The slot's name, for the dialog a recall parameter opens.
  final String slotName;

  /// Shorter names for some parameters, by param key, where the registry's
  /// label is written for the long list of the CC preferences screen.
  final Map<String, String> labels;

  /// Older bindings that drive the same action through a system action code
  /// rather than this slot, by param key (the loopers' 1009/1012). Shown
  /// when the slot itself has none; learning or removing replaces them.
  final Map<String, int> legacyActions;

  /// The sentence under the rows.
  final String? caption;

  final GFPanelMetrics metrics;

  /// The width the card's block gets, to lay the rows out in as many
  /// columns as fit. Null keeps one column.
  final double? width;

  const SlotCcBindings({
    super.key,
    required this.slotId,
    required this.registryId,
    required this.slotName,
    required this.metrics,
    this.labels = const {},
    this.legacyActions = const {},
    this.caption,
    this.width,
  });

  @override
  State<SlotCcBindings> createState() => _SlotCcBindingsState();
}

class _SlotCcBindingsState extends State<SlotCcBindings> {
  /// The parameter waiting for a CC to move, or null.
  String? _learning;

  /// Listener on the incoming CC events while [_learning].
  VoidCallback? _learnListener;
  CcMappingService? _service;

  @override
  void dispose() {
    _stopLearn();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final ccService = context.read<CcMappingService>();
    final params = CcParamRegistry.forPluginId(widget.registryId) ?? const [];
    final m = widget.metrics;
    return ValueListenableBuilder<List<CcMapping>>(
      valueListenable: ccService.mappingsNotifier,
      builder: (context, mappings, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          _rows([
            for (final param in params)
              _row(context, l10n, ccService, mappings, param),
          ]),
          const SizedBox(height: _kRowGap),
          if (widget.caption != null) ...[
            SizedBox(height: (m.partGap - 8).clamp(0.0, double.infinity)),
            Text(
              widget.caption!,
              style: TextStyle(
                color: const Color(0xFF9D9DB0),
                fontSize: m.labelFont,
                height: 1.45,
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// The parameters' [rows], in as many columns as [SlotCcBindings.width]
  /// holds, filled row by row.
  Widget _rows(List<Widget> rows) {
    final width = widget.width;
    final columns = width == null
        ? 1
        : ((width + _kRowGap) / (_kRowMinWidth + _kRowGap)).floor().clamp(1, 4);
    if (columns == 1) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const SizedBox(height: _kRowGap),
            rows[i],
          ],
        ],
      );
    }
    // Floored so rounding never pushes the last column to the next line.
    final rowWidth =
        ((width! - _kRowGap * (columns - 1)) / columns).floorToDouble();
    return Wrap(
      spacing: _kRowGap,
      runSpacing: _kRowGap,
      children: [for (final row in rows) SizedBox(width: rowWidth, child: row)],
    );
  }

  /// One parameter: its name and mode, its CC, and its buttons.
  Widget _row(
    BuildContext context,
    AppLocalizations l10n,
    CcMappingService ccService,
    List<CcMapping> mappings,
    CcParamEntry param,
  ) {
    final direct = param.defaultMode == CcParamMode.direct;
    final bound = direct ? null : _bindingFor(mappings, param.paramKey);
    final pads = direct ? _directCount(mappings, param.paramKey) : 0;
    final learning = _learning == param.paramKey;
    final value = learning
        ? l10n.ccAssignMoveKnobOrButton
        : direct
            ? l10n.ccCardPads(pads)
            : bound == null
                ? l10n.looperCcNone
                : 'CC ${bound.incomingCc}';
    final valueColor = learning
        ? _kLearnColor
        : (bound == null && pads == 0)
            ? const Color(0xFF6E6E82)
            : _kBoundColor;

    return Container(
      constraints: BoxConstraints(minHeight: widget.metrics.wide ? 44 : 52),
      padding: const EdgeInsets.only(left: 12, right: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF1A1A22),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: learning ? _kLearnColor : const Color(0xFF2A2A36),
        ),
      ),
      child: Row(
        children: [
          // Name and mode take the room left; the CC and buttons keep theirs.
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.labels[param.paramKey] ?? ccParamLabel(l10n, param),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFFECECF3),
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: valueColor,
                    fontSize: 12,
                    fontFamily: learning ? null : 'monospace',
                  ),
                ),
              ],
            ),
          ),
          if (bound != null && !learning)
            IconButton(
              tooltip: l10n.looperCcRemove,
              onPressed: () => _remove(ccService, bound),
              icon: const Icon(Icons.close, size: 18, color: Color(0xFF9D9DB0)),
            ),
          TextButton(
            onPressed: () => direct
                ? _openDialog(context)
                : learning
                    ? _stopLearn()
                    : _startLearn(ccService, param.paramKey),
            child: Text(
              direct
                  ? l10n.ccCardSetUp
                  : learning
                      ? l10n.actionCancel
                      : bound == null
                          ? l10n.looperCcLearnButton
                          : l10n.looperCcChange,
              style: const TextStyle(
                color: _kLearnColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The mapping that drives [paramKey] of this slot: its own, or else an
  /// older system-action one for the same action.
  CcMapping? _bindingFor(List<CcMapping> mappings, String paramKey) {
    for (final m in mappings) {
      final t = m.target;
      if (t is SlotParamTarget &&
          t.slotId == widget.slotId &&
          t.paramKey == paramKey &&
          t.directValue == null) {
        return m;
      }
    }
    final legacy = widget.legacyActions[paramKey];
    if (legacy == null) return null;
    for (final m in mappings) {
      final t = m.target;
      if (t is SystemTarget && t.actionCode == legacy) return m;
    }
    return null;
  }

  /// How many pads recall a value of the direct parameter [paramKey].
  int _directCount(List<CcMapping> mappings, String paramKey) => mappings
      .where((m) {
        final t = m.target;
        return t is SlotParamTarget &&
            t.slotId == widget.slotId &&
            t.paramKey == paramKey &&
            t.directValue != null;
      })
      .length;

  /// Waits for the next CC that moves, then binds it to [paramKey].
  void _startLearn(CcMappingService ccService, String paramKey) {
    _stopLearn();
    _service = ccService;
    setState(() => _learning = paramKey);
    _learnListener = () {
      final event = ccService.lastEventNotifier.value;
      if (event == null || event.type != 'CC') return;
      _bind(ccService, paramKey, event.data1);
      _stopLearn();
    };
    ccService.lastEventNotifier.addListener(_learnListener!);
  }

  /// Stops waiting for a CC.
  void _stopLearn() {
    final listener = _learnListener;
    if (listener != null) _service?.lastEventNotifier.removeListener(listener);
    _learnListener = null;
    if (mounted && _learning != null) setState(() => _learning = null);
  }

  /// Binds [cc] to [paramKey] of this slot, in place of the binding it had
  /// (its own, or an older system-action one).
  void _bind(CcMappingService ccService, String paramKey, int cc) {
    final previous =
        _bindingFor(ccService.mappingsNotifier.value, paramKey);
    if (previous != null) ccService.removeMapping(previous);
    final entry = CcParamRegistry.findParam(widget.registryId, paramKey);
    ccService.addMapping(CcMapping(
      incomingCc: cc,
      target: SlotParamTarget(
        slotId: widget.slotId,
        paramKey: paramKey,
        mode: entry?.defaultMode ?? CcParamMode.absolute,
      ),
    ));
    context.read<RackState>().markDirty();
  }

  /// Removes [mapping].
  void _remove(CcMappingService ccService, CcMapping mapping) {
    ccService.removeMapping(mapping);
    context.read<RackState>().markDirty();
  }

  /// The full editor, for a parameter that recalls values pad by pad.
  void _openDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (_) => SlotCcAssignDialog(
        slotId: widget.slotId,
        pluginId: widget.registryId,
        slotDisplayName: widget.slotName,
      ),
    );
  }
}
