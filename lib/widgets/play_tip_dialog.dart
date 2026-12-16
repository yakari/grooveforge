import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../services/play_tips.dart';

/// Shows the tip choices on the Play Store build and returns the one picked,
/// or null when the dialog is closed without a choice.
///
/// The text says plainly that a tip is optional and unlocks nothing: Play's
/// rules ask for an honest description of what an in-app purchase gives, and
/// nobody should feel they have to pay for a free app.
Future<PlayTip?> showPlayTipDialog(BuildContext context, List<PlayTip> tips) {
  return showDialog<PlayTip>(
    context: context,
    builder: (context) => _PlayTipDialog(tips: tips),
  );
}

/// The dialog itself: a short explanation, then one row per tip.
class _PlayTipDialog extends StatelessWidget {
  const _PlayTipDialog({required this.tips});

  /// The tips Play can sell, cheapest first.
  final List<PlayTip> tips;

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(loc.tipDialogTitle),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(loc.tipDialogBody),
            const SizedBox(height: 16),
            for (final tip in tips) _TipRow(tip: tip),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
      ],
    );
  }
}

/// One tip: a playful name (what the money could buy) and Play's price.
class _TipRow extends StatelessWidget {
  const _TipRow({required this.tip});

  /// The tip this row buys.
  final PlayTip tip;

  @override
  Widget build(BuildContext context) {
    final label = _tipLabel(AppLocalizations.of(context)!, tip.id);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: FilledButton.tonal(
        onPressed: () => Navigator.of(context).pop(tip),
        child: Row(
          children: [
            Expanded(child: Text(label ?? tip.price)),
            if (label != null) Text(tip.price),
          ],
        ),
      ),
    );
  }
}

/// The name shown for product [id], or null for a product added in Play
/// Console without a name here (the row then shows only the price).
String? _tipLabel(AppLocalizations loc, String id) {
  switch (id) {
    case 'tip_small':
      return loc.tipSmall;
    case 'tip_medium':
      return loc.tipMedium;
    case 'tip_large':
      return loc.tipLarge;
  }
  return null;
}
