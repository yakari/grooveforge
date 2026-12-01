// Widget tests for the song-form reminder shown in the modules that follow
// the project's song form: it reflects the shared song, and opens the
// editor on tap.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/models/drum_song_form.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/drum_generator_engine.dart';
import 'package:grooveforge/services/looper_engine.dart';
import 'package:grooveforge/services/song_structure.dart';
import 'package:grooveforge/services/transport_engine.dart';
import 'package:grooveforge/widgets/song_form_editor.dart';
import 'package:grooveforge/widgets/song_form_link.dart';

/// Pumps a [SongFormLink] over a project song (no drum generator) at
/// [width] pixels, and returns that song.
Future<SongStructure> pumpLink(WidgetTester tester, {double width = 900}) async {
  final transport = TransportEngine();
  final drums = DrumGeneratorEngine(transport, AudioEngine());
  addTearDown(drums.dispose);
  final looper = LooperEngine(transport, song: drums.song);
  addTearDown(looper.dispose);
  tester.view.physicalSize = Size(width, 1200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<TransportEngine>.value(value: transport),
        ChangeNotifierProvider<SongStructure>.value(value: drums.song),
        ChangeNotifierProvider<DrumGeneratorEngine>.value(value: drums),
        ChangeNotifierProvider<LooperEngine>.value(value: looper),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(body: Center(child: SongFormLink())),
      ),
    ),
  );
  return drums.song;
}

void main() {
  testWidgets('shows Off, then the song once a form is on', (tester) async {
    final song = await pumpLink(tester);
    expect(find.text('Off'), findsOneWidget);

    song.setForm(DrumSongForm.fromTemplate(DrumSongTemplate.pop));
    await tester.pump();
    expect(find.text('Off'), findsNothing);
    // Let the drum engine's debounced replanning after the edit run out.
    await tester.pump(const Duration(seconds: 1));
  });

  for (final width in [400.0, 900.0]) {
    testWidgets('a tap opens the song-form editor ($width px)', (tester) async {
      await pumpLink(tester, width: width);
      await tester.tap(find.byType(SongFormLink));
      await tester.pumpAndSettle();
      expect(find.byType(SongFormEditor), findsOneWidget);
    });
  }
}
