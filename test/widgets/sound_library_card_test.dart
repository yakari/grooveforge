// The sound library card: a pack the player already has, downloaded or
// imported by hand under its original name, shows as installed; any other
// offers its Download button, with its author and licence. Every pack of
// the library is listed.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/sound_library.dart';
import 'package:grooveforge/widgets/sound_library_card.dart';
import 'package:provider/provider.dart';

Future<void> _pump(WidgetTester tester, AudioEngine engine) async {
  await tester.pumpWidget(ChangeNotifierProvider<AudioEngine>.value(
    value: engine,
    child: const MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: SoundLibraryCard()),
    ),
  ));
}

void main() {
  testWidgets('a pack not yet downloaded offers its Download button',
      (tester) async {
    final engine = AudioEngine();
    await _pump(tester, engine);
    expect(find.text(kFg460sFolkGuitar.title), findsOneWidget);
    expect(find.text(kFreePatsClassicalGuitar.title), findsOneWidget);
    expect(find.text('Download'), findsNWidgets(kSoundLibrary.length));
    expect(find.textContaining(kFg460sFolkGuitar.author), findsOneWidget);
    expect(find.textContaining('CC BY 4.0'), findsOneWidget);
  });

  testWidgets('a copy imported by hand shows as installed', (tester) async {
    final engine = AudioEngine();
    engine.loadedSoundfonts.add('/data/soundfonts/Studio FG460s II Pro Guitar Pack.sf2');
    await _pump(tester, engine);
    expect(find.text('Installed'), findsOneWidget);
    expect(find.text('Download'), findsNWidgets(kSoundLibrary.length - 1));
  });
}
