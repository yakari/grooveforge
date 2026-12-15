import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';

/// Liberapay's "Donate" button, drawn in Flutter.
///
/// Liberapay's own button is an SVG with "Donate" written in English; this
/// copies its look (yellow, near-black logo and bold text, small radius) with
/// a translated label. The logo is Liberapay's icon, rendered to
/// `assets/donation/liberapay_icon.png` from liberapay.com/assets.
class LiberapayButton extends StatelessWidget {
  /// Creates the button. [onPressed] opens the donation page.
  const LiberapayButton({super.key, required this.onPressed});

  /// Called when the button is tapped.
  final VoidCallback onPressed;

  /// Liberapay's yellow, from their button stylesheet.
  static const Color _yellow = Color(0xFFF6C915);

  /// Liberapay's near-black, used for the logo and the text.
  static const Color _ink = Color(0xFF1A171B);

  @override
  Widget build(BuildContext context) {
    return Material(
      color: _yellow,
      borderRadius: BorderRadius.circular(4),
      child: InkWell(
        borderRadius: BorderRadius.circular(4),
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset(
                'assets/donation/liberapay_icon.png',
                width: 16,
                height: 16,
              ),
              const SizedBox(width: 6),
              Text(
                AppLocalizations.of(context)!.donateButton,
                style: const TextStyle(
                  color: _ink,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
