import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../constants/distribution.dart';

/// One tip Google Play can sell: a product id and its price, already
/// formatted by Play in the user's currency.
class PlayTip {
  /// Creates a tip as Play described it.
  const PlayTip({
    required this.id,
    required this.price,
    required this.priceMicros,
  });

  /// The product id set in Play Console (one of [PlayTips.productIds]).
  final String id;

  /// The price as Play shows it in the user's country ("1,99 €", "$1.99").
  final String price;

  /// The price in millionths of the currency unit, used to sort the tips
  /// from cheapest to dearest.
  final int priceMicros;

  /// Reads the map the Android side sends for one product.
  factory PlayTip.fromMap(Map<Object?, Object?> map) => PlayTip(
        id: map['id']! as String,
        price: map['price']! as String,
        priceMicros: (map['priceMicros']! as num).toInt(),
      );
}

/// How a tip purchase ended.
enum PlayTipOutcome {
  /// Paid. The tip has been received.
  purchased,

  /// Accepted by Play but not paid yet (cash at a shop, for example). Play
  /// completes it later on its own.
  pending,

  /// The user closed Play's payment sheet.
  cancelled,

  /// Play refused or could not be reached.
  failed,
}

/// Optional tips through Google Play Billing, on the Play Store build only.
///
/// Google Play forbids a link to an outside donation page, so the Play build
/// offers in-app "tips" instead: consumable products that unlock nothing.
/// The billing code is Kotlin under android/app/src/play, compiled only into
/// the Play bundle (F-Droid deletes it, the library is not free software).
/// Every other build has no such channel, and [load] returns no tips.
class PlayTips {
  PlayTips._();

  /// Product ids to create in Play Console, as one-time "consumable"
  /// products. Only the ones that exist there are shown, so creating two of
  /// them is enough to offer two amounts.
  static const List<String> productIds = [
    'tip_small',
    'tip_medium',
    'tip_large',
  ];

  /// Channel shared with PlayTipsPlugin.kt.
  static const MethodChannel _channel =
      MethodChannel('com.grooveforge/play_tips');

  /// Whether this build can offer tips at all: the Play Store bundle, on
  /// Android.
  static bool get supported =>
      kPlayStoreBuild &&
      !kIsWeb &&
      defaultTargetPlatform == TargetPlatform.android;

  /// The tips Play can sell to this user, cheapest first. Empty when the
  /// build has no billing, when Play is unreachable, or when the products
  /// are not set up in Play Console yet.
  static Future<List<PlayTip>> load() async {
    if (!supported) return const [];
    try {
      final raw = await _channel.invokeListMethod<Map<Object?, Object?>>(
        'products',
        {'ids': productIds},
      );
      final tips = (raw ?? const []).map(PlayTip.fromMap).toList()
        ..sort((a, b) => a.priceMicros.compareTo(b.priceMicros));
      return tips;
    } on MissingPluginException {
      // A bundle built with GF_PLAY_STORE but without `-P play=true`.
      return const [];
    } on PlatformException {
      return const [];
    }
  }

  /// Opens Play's payment sheet for [tip] and waits until it closes.
  static Future<PlayTipOutcome> purchase(PlayTip tip) async {
    try {
      final answer =
          await _channel.invokeMethod<String>('purchase', {'id': tip.id});
      return PlayTipOutcome.values.firstWhere(
        (outcome) => outcome.name == answer,
        orElse: () => PlayTipOutcome.failed,
      );
    } on MissingPluginException {
      return PlayTipOutcome.failed;
    } on PlatformException {
      return PlayTipOutcome.failed;
    }
  }
}
