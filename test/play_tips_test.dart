import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge/constants/distribution.dart';
import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/services/play_tips.dart';
import 'package:grooveforge/widgets/play_tip_dialog.dart';

/// Google Play tips: no tips outside the Play build, the Android answers
/// read and sorted on the Play build, and a dialog that fits a phone.
///
/// The channel tests only run with `--dart-define=GF_PLAY_STORE=true`, the
/// flag the Play bundle is built with:
///   flutter test test/play_tips_test.dart --dart-define=GF_PLAY_STORE=true
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('com.grooveforge/play_tips');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(channel, null);
  });

  test('no tips outside the Play build, without asking Android', () async {
    var calls = 0;
    messenger.setMockMethodCallHandler(channel, (_) async {
      calls++;
      return null;
    });
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(await PlayTips.load(), isEmpty);
    expect(calls, 0);
  }, skip: kPlayStoreBuild);

  test('reads the products Play knows, cheapest first', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'products');
      expect((call.arguments as Map)['ids'], PlayTips.productIds);
      return [
        {'id': 'tip_large', 'price': '9,99 €', 'priceMicros': 9990000},
        {'id': 'tip_small', 'price': '1,99 €', 'priceMicros': 1990000},
      ];
    });
    final tips = await PlayTips.load();
    expect(tips.map((t) => t.id), ['tip_small', 'tip_large']);
    expect(tips.first.price, '1,99 €');
  }, skip: !kPlayStoreBuild);

  test('no tips when the bundle has no billing plugin', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(await PlayTips.load(), isEmpty);
  }, skip: !kPlayStoreBuild);

  test('maps the purchase answer, unknown answers to failed', () async {
    const tip = PlayTip(id: 'tip_small', price: '1,99 €', priceMicros: 1990000);
    for (final entry in {
      'purchased': PlayTipOutcome.purchased,
      'pending': PlayTipOutcome.pending,
      'cancelled': PlayTipOutcome.cancelled,
      'nonsense': PlayTipOutcome.failed,
    }.entries) {
      messenger.setMockMethodCallHandler(channel, (_) async => entry.key);
      expect(await PlayTips.purchase(tip), entry.value);
    }
  });

  testWidgets('dialog fits 320 px in French and returns the tip picked',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    const tips = [
      PlayTip(id: 'tip_small', price: '1,99 €', priceMicros: 1990000),
      PlayTip(id: 'tip_medium', price: '4,99 €', priceMicros: 4990000),
      PlayTip(id: 'tip_large', price: '9,99 €', priceMicros: 9990000),
      PlayTip(id: 'tip_unnamed', price: '19,99 €', priceMicros: 19990000),
    ];
    PlayTip? picked;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('fr'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => picked = await showPlayTipDialog(context, tips),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Laisser un pourboire'), findsOneWidget);
    expect(find.text('Un câble jack'), findsOneWidget);
    // A product with no name here shows its price alone.
    expect(find.text('19,99 €'), findsOneWidget);
    expect(tester.takeException(), isNull);

    // On a short screen the rows scroll under the explanation.
    await tester.ensureVisible(find.text('Un jeu de cordes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Un jeu de cordes'));
    await tester.pumpAndSettle();
    expect(picked?.id, 'tip_medium');
  });
}
