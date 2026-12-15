import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/widgets/liberapay_button.dart';

/// The Liberapay button sits at the end of a Preferences row: it must fit a
/// narrow phone with the longest label (French) and the longest pitch, and
/// tapping it must call back.
void main() {
  testWidgets('fits a 320 px row in French and calls back on tap',
      (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    var taps = 0;
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('fr'),
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: ListTile(
          leading: const Icon(Icons.volunteer_activism_outlined),
          title: const Text('Soutenir GrooveForge'),
          subtitle: const Text('Grâce à vous, le développeur pourra enfin '
              "s'offrir un téléphone de test avec moins de latence qu'un "
              'pigeon voyageur.'),
          trailing: LiberapayButton(onPressed: () => taps++),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Faire un don'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byType(LiberapayButton));
    expect(taps, 1);
  });
}
