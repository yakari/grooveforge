// The pinned looper bar sits right under the transport bar's Play: its bin
// must ask before erasing, or a stray tap wipes every loop (a user lost an
// unsaved beat that way, the autosave overwritten half a second later).

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/models/loop_track.dart';
import 'package:grooveforge/models/looper_plugin_instance.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/looper_engine.dart';
import 'package:grooveforge/services/rack_state.dart';
import 'package:grooveforge/services/transport_engine.dart';
import 'package:grooveforge/widgets/rack/looper_slot_ui.dart';

void main() {
  testWidgets('the pinned bin asks once, then erases', (tester) async {
    final engine = AudioEngine();
    final transport = TransportEngine();
    final rack = RackState(engine, transport, AudioGraph());
    final looper = LooperEngine(transport);
    rack.addPlugin(LooperPluginInstance(id: 'looper'));
    looper.ensureSession('looper');
    looper.session('looper')!.tracks.add(LoopTrack(
          id: 't1',
          sourceSlotId: 'kb1',
          lengthInBeats: 4,
          events: [
            TimestampedMidiEvent(
                beatOffset: 0, status: 0x90, data1: 60, data2: 100),
          ],
        ));

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<RackState>.value(value: rack),
        ChangeNotifierProvider<LooperEngine>.value(value: looper),
        ChangeNotifierProvider<TransportEngine>.value(value: transport),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: PinnedLooperBar(
            scrollController: ScrollController(),
            viewChanges: ValueNotifier(0),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    final bin = find.byIcon(Icons.delete_outline);
    expect(bin, findsOneWidget);
    await tester.tap(bin);
    await tester.pump();
    expect(looper.session('looper')!.tracks, hasLength(1),
        reason: 'one tap only asks');
    expect(find.text('Clear 1 track?'), findsOneWidget,
        reason: 'the question shows on the bar, not only in a tooltip');

    await tester.tap(bin);
    await tester.pump();
    expect(looper.session('looper')!.tracks, isEmpty);

    await tester.pumpWidget(const SizedBox.shrink());
    rack.dispose();
    await tester.pump(const Duration(seconds: 4));
  });
}
