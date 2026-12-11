// Widget tests for the MIDI Looper panel, on the cards every module shares.
//
// What is worth pinning down here, none of it pixel layout:
//
//   1. **The pedal does what it says.** The main button names its next
//      action and drives the engine; Clear all asks once more before
//      erasing every track.
//   2. **Each track's controls reach its track**: mute, reverse, speed;
//      on a phone a track folds to its summary, one unfolded at a time;
//      a chosen section records straight from a stopped looper.
//   3. **The recording settings reach the session**: the instruments taken
//      and the quantize grid.
//   4. **The panel fits every form factor** (Rule 1): Loop, Recording and
//      MIDI pedal on a row with the tracks under them on a desktop, the
//      pedal under fine tuning when narrower, the display and pedal above
//      the tabs on a phone — and the pinned looper bar's key always on the
//      pedal row.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';
import 'package:provider/provider.dart';

import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/models/drum_song_form.dart';
import 'package:grooveforge/models/grooveforge_keyboard_plugin.dart';
import 'package:grooveforge/models/loop_track.dart';
import 'package:grooveforge/models/looper_plugin_instance.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/cc_mapping_service.dart';
import 'package:grooveforge/services/looper_engine.dart';
import 'package:grooveforge/services/rack_state.dart';
import 'package:grooveforge/services/song_structure.dart';
import 'package:grooveforge/services/transport_engine.dart';
import 'package:grooveforge/widgets/rack/looper_slot_ui.dart';
import 'package:grooveforge/widgets/song_form_editor.dart' show blockKindLabel;
import 'package:grooveforge/widgets/song_form_link.dart';
import 'package:grooveforge/widgets/song_form_strip.dart';

/// Builds the panel inside the providers it reads, runs [body], then tears
/// the tree down.
///
/// The rack holds two keyboards (MIDI channels 1 and 2). With [withTracks],
/// the looper holds two finished free loops on the first keyboard.
///
/// Disposal happens inside the test body rather than in `addTearDown`:
/// [RackState] starts a 10 ms MIDI FX ticker in its constructor, and the
/// test framework checks for pending timers before tear-downs run.
Future<void> withLooperPanel(
  WidgetTester tester, {
  required double width,
  double height = 1600,
  bool withTracks = false,
  CcMappingService? cc,
  required Future<void> Function(LooperEngine looper, LooperSession session)
      body,
}) async {
  final engine = AudioEngine();
  final transport = TransportEngine();
  final rack = RackState(engine, transport, AudioGraph());
  final song = SongStructure(transport);
  final looper = LooperEngine(transport, song: song);
  rack.addPlugin(GrooveForgeKeyboardPlugin(id: 'kb1', midiChannel: 1));
  rack.addPlugin(GrooveForgeKeyboardPlugin(id: 'kb2', midiChannel: 2));
  final slot = LooperPluginInstance(id: 'looper');
  rack.addPlugin(slot);
  looper.ensureSession('looper');
  final session = looper.session('looper')!;
  if (withTracks) {
    TimestampedMidiEvent note(double beat) =>
        TimestampedMidiEvent(beatOffset: beat, status: 0x90, data1: 60, data2: 100);
    session.tracks.addAll([
      LoopTrack(id: 't1', sourceSlotId: 'kb1', lengthInBeats: 16, events: [note(0)]),
      LoopTrack(id: 't2', sourceSlotId: 'kb1', lengthInBeats: 8, events: [note(1)]),
    ]);
  }

  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<RackState>.value(value: rack),
        ChangeNotifierProvider<AudioEngine>.value(value: engine),
        ChangeNotifierProvider<TransportEngine>.value(value: transport),
        ChangeNotifierProvider<SongStructure>.value(value: song),
        ChangeNotifierProvider<LooperEngine>.value(value: looper),
        Provider<CcMappingService>.value(value: cc ?? CcMappingService()),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          // The transport bar's song form strip above the looper, as in
          // the rack screen; it shows nothing while the form is off.
          body: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [const SongFormStrip(), LooperSlotUI(plugin: slot)],
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();

  try {
    await body(looper, session);
  } finally {
    await tester.pumpWidget(const SizedBox.shrink());
    rack.dispose();
    looper.dispose();
    // Record and Play start the transport, whose ticker is a timer.
    transport.stop();
    await tester.pump(const Duration(seconds: 1));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('the pedal', () {
    testWidgets('an empty looper offers Record, and pressing it records', (
      tester,
    ) async {
      await withLooperPanel(tester, width: 1280, body: (looper, s) async {
        expect(s.state, LooperState.idle);
        await tester.tap(find.text('Record'));
        await tester.pump();
        // The transport starts on a downbeat, so the take starts at once.
        expect(s.state, LooperState.recording);
        // The button now names what pressing it again does.
        expect(find.text('Play the loop'), findsOneWidget);
      });
    });

    testWidgets('with tracks it offers Play', (tester) async {
      await withLooperPanel(
        tester,
        width: 1280,
        withTracks: true,
        body: (looper, s) async {
          expect(find.byTooltip('Play'), findsOneWidget);
          expect(find.text('Record'), findsNothing);
        },
      );
    });

    testWidgets('Clear all asks once more before erasing', (tester) async {
      await withLooperPanel(
        tester,
        width: 1280,
        withTracks: true,
        body: (looper, s) async {
          await tester.tap(find.byTooltip('Clear all'));
          await tester.pump();
          expect(s.tracks, hasLength(2), reason: 'one tap only asks');
          await tester.tap(find.text('Clear 2 tracks?'));
          await tester.pump();
          expect(s.tracks, isEmpty);
        },
      );
    });

    testWidgets('an unanswered Clear all gives up', (tester) async {
      await withLooperPanel(
        tester,
        width: 1280,
        withTracks: true,
        body: (looper, s) async {
          await tester.tap(find.byTooltip('Clear all'));
          await tester.pump(const Duration(seconds: 4));
          expect(find.byTooltip('Clear all'), findsOneWidget);
          expect(s.tracks, hasLength(2));
        },
      );
    });
  });

  group('track controls', () {
    testWidgets('mute, reverse and speed reach their track', (tester) async {
      await withLooperPanel(
        tester,
        width: 1280,
        withTracks: true,
        body: (looper, s) async {
          final first = s.tracks.first;
          await tester.tap(find.text('Mute').first);
          await tester.pump();
          expect(first.muted, isTrue);
          expect(s.tracks.last.muted, isFalse);

          await tester.tap(find.text('Reverse').first);
          await tester.pump();
          expect(first.reversed, isTrue);

          await tester.tap(find.text('2×').first);
          await tester.pump();
          expect(first.speed, LoopTrackSpeed.double_);
        },
      );
    });

    testWidgets('phone: a track folds to one line, one unfolded at a time', (
      tester,
    ) async {
      await withLooperPanel(
        tester,
        width: 390,
        withTracks: true,
        body: (looper, s) async {
          // Folded: Mute shows, the rest waits behind the arrow.
          expect(find.text('Mute'), findsNWidgets(2));
          expect(find.text('Reverse'), findsNothing);
          expect(find.text('Volume'), findsNothing);

          await tester.tap(find.byTooltip("Show the track's settings").first);
          await tester.pumpAndSettle();
          expect(find.text('Reverse'), findsOneWidget);
          await tester.tap(find.text('½×'));
          await tester.pump();
          expect(s.tracks.first.speed, LoopTrackSpeed.half);

          // Unfolding the other track folds the first, whose summary now
          // shows its speed.
          await tester.tap(find.byTooltip("Show the track's settings"));
          await tester.pumpAndSettle();
          expect(find.text('Reverse'), findsOneWidget);
          expect(find.text('½×'), findsNWidgets(2));
        },
      );
    });

    testWidgets('a chosen section records from a stopped looper, no Play first', (
      tester,
    ) async {
      await withLooperPanel(
        tester,
        width: 390,
        withTracks: true,
        body: (looper, s) async {
          // Free loops: Play alone, no section button.
          expect(find.textContaining('Rec '), findsNothing);

          looper.song!.setForm(DrumSongForm.fromTemplate(DrumSongTemplate.pop));
          looper.setRecordTarget('looper', free: false, kind: DrumBlockKind.chorus);
          await tester.pump();
          expect(find.byTooltip('Play'), findsOneWidget);
          await tester.tap(find.text('Rec Chorus'));
          await tester.pump();
          expect(s.state, LooperState.waitingForSection);
          expect(s.passBlock?.kind, DrumBlockKind.chorus);
        },
      );
    });

    testWidgets('an unfolded Fold (wide but short) lays the tracks out', (
      tester,
    ) async {
      // 697 x 800: tabs for the short screen, blocks side by side for the
      // width. The Tracks block asks for no minimum width there.
      await withLooperPanel(
        tester,
        width: 697,
        height: 800,
        withTracks: true,
        body: (looper, s) async {
          expect(tester.takeException(), isNull);
          expect(find.text('Mute'), findsNWidgets(2));
        },
      );
    });

    testWidgets('a section Rec names its block and says how long it waits', (
      tester,
    ) async {
      await withLooperPanel(tester, width: 1280, body: (looper, s) async {
        looper.song!.setForm(DrumSongForm.fromTemplate(DrumSongTemplate.pop));
        looper.setRecordTarget('looper', free: false, kind: null);
        await tester.pump();
        // "Next block" names the block it will really record.
        final first = looper.sectionPassPreview(s)!;
        expect(find.text('Rec ${_sectionLabel(first.kind)}'), findsOneWidget);
        expect(find.text('Rec next'), findsNothing);

        // A chorus further in the song: the wait is spelled out.
        looper.setRecordTarget('looper', free: false, kind: DrumBlockKind.chorus);
        await tester.pump();
        final wait = looper.sectionPassWait(s)!;
        expect(wait.bars, greaterThan(0));
        expect(
          find.text('Starts in ${wait.bars} bars · ${wait.seconds.round()} s'),
          findsOneWidget,
        );
      });
    });

    testWidgets('tapping a block of the strip starts the song there', (
      tester,
    ) async {
      await withLooperPanel(tester, width: 1280, body: (looper, s) async {
        final song = looper.song!;
        song.setForm(DrumSongForm.fromTemplate(DrumSongTemplate.pop));
        looper.setRecordTarget('looper', free: false, kind: DrumBlockKind.chorus);
        await tester.pump();
        final chorus =
            song.form.blocks.indexWhere((b) => b.kind == DrumBlockKind.chorus);
        expect(chorus, greaterThan(0));

        // The middle of the first chorus, on the strip.
        final strip = tester.getRect(find.byKey(const ValueKey('songFormStrip')));
        final before = song.barsBefore(chorus);
        final mid = before + song.blockBars(song.form.blocks[chorus]) / 2;
        await tester.tapAt(Offset(
          strip.left + strip.width * mid / song.formBars,
          strip.center.dy,
        ));
        await tester.pump();
        expect(song.startBlock, chorus);
        // The looper's Rec no longer waits for the blocks before it.
        expect(find.text('Starts right away'), findsOneWidget);
      });
    });

    testWidgets('the song form link shows only while the form is off', (
      tester,
    ) async {
      await withLooperPanel(tester, width: 1280, body: (looper, s) async {
        // Form off: the link in Recording is the way to switch it on.
        expect(find.byType(SongFormLink), findsOneWidget);

        looper.song!.setForm(DrumSongForm.fromTemplate(DrumSongTemplate.pop));
        await tester.pump();
        // Form on: the strip under the transport bar shows it.
        expect(find.byType(SongFormLink), findsNothing);
      });
    });

    testWidgets('a track names its instrument and channel', (tester) async {
      await withLooperPanel(
        tester,
        width: 1280,
        withTracks: true,
        body: (looper, s) async {
          expect(find.text('channel 1'), findsNWidgets(2));
          // Free loops are grouped under one heading.
          expect(find.text('plays all the time'), findsOneWidget);
        },
      );
    });

    testWidgets('no track: the panel says how to make one', (tester) async {
      await withLooperPanel(tester, width: 1280, body: (looper, s) async {
        expect(find.textContaining('Press Record and play'), findsOneWidget);
      });
    });
  });

  group('recording settings', () {
    testWidgets('the quantize grid reaches the session', (tester) async {
      await withLooperPanel(tester, width: 1280, body: (looper, s) async {
        await tester.tap(find.text('1/8'));
        await tester.pump();
        expect(s.quantize, LoopQuantize.eighth);
      });
    });

    testWidgets('the instruments menu records one instrument alone', (
      tester,
    ) async {
      await withLooperPanel(tester, width: 1280, body: (looper, s) async {
        final menu = tester.widget<GFDropdownSelector>(find.ancestor(
          of: find.text('Every instrument'),
          matching: find.byType(GFDropdownSelector),
        ));
        menu.onChanged(2);
        await tester.pump();
        expect(s.recordSourceFilter, 'kb2');
      });
    });
  });

  group('MIDI pedal', () {
    testWidgets('an older system binding shows; learning replaces it', (
      tester,
    ) async {
      final cc = CcMappingService()
        ..addMapping(CcMapping(
          incomingCc: 64,
          target: const SystemTarget(actionCode: 1009, targetChannel: -2),
        ));
      await withLooperPanel(tester, width: 1280, cc: cc, body: (looper, s) async {
        expect(find.text('CC 64'), findsOneWidget);
        await tester.tap(find.text('Change'));
        await tester.pump();
        expect(find.text('Cancel'), findsOneWidget);
        cc.updateLastEvent('CC', 0, 30, 127);
        await tester.pump();
        final only = cc.mappingsNotifier.value.single;
        expect(only.incomingCc, 30);
        expect((only.target as SlotParamTarget).paramKey, 'loop_button');
      });
    });
  });

  group('responsive layout (Rule 1)', () {
    for (final form in const [
      (name: 'phone portrait', width: 360.0),
      (name: 'phone', width: 390.0),
      (name: 'tablet portrait', width: 700.0),
      (name: 'tablet landscape', width: 900.0),
      (name: 'desktop', width: 1280.0),
    ]) {
      testWidgets('renders without overflow — ${form.name}', (tester) async {
        await withLooperPanel(
          tester,
          width: form.width,
          withTracks: true,
          body: (looper, s) async {
            expect(tester.takeException(), isNull);
            // The pinned looper bar watches this key to know whether the
            // pedal is on screen.
            expect(find.byKey(looperFrontStripKey), findsOneWidget);
          },
        );
      });
    }

    testWidgets('desktop: Loop, Recording and MIDI pedal on a row, tracks below',
        (tester) async {
      await withLooperPanel(
        tester,
        width: 1280,
        withTracks: true,
        body: (looper, s) async {
          final loop = tester.getTopLeft(find.text('LOOP'));
          for (final title in ['RECORDING', 'MIDI PEDAL']) {
            expect(tester.getTopLeft(find.text(title)).dy, loop.dy,
                reason: title);
          }
          expect(tester.getTopLeft(find.text('TRACKS')).dy,
              greaterThan(loop.dy));
          expect(find.text('Fine tuning'), findsNothing);
        },
      );
    });

    testWidgets('narrower: the MIDI pedal under fine tuning', (tester) async {
      await withLooperPanel(tester, width: 900, body: (looper, s) async {
        expect(find.text('MIDI PEDAL'), findsNothing);
        await tester.tap(find.text('Fine tuning'));
        await tester.pumpAndSettle();
        expect(find.text('MIDI PEDAL'), findsOneWidget);
      });
    });

    testWidgets('phone: the pedal stays above the tabs, Tracks first', (
      tester,
    ) async {
      await withLooperPanel(
        tester,
        width: 390,
        withTracks: true,
        body: (looper, s) async {
          // The first tab shows the tracks.
          expect(find.text('Mute'), findsNWidgets(2));
          await tester.tap(find.text('Recording'));
          await tester.pumpAndSettle();
          expect(find.text('1/8'), findsOneWidget);
          // The pedal is still there on another tab.
          await tester.tap(find.byTooltip('Play'));
          await tester.pump();
          expect(s.state, isNot(LooperState.idle));
        },
      );
    });
  });
}

/// English name of a song section, as the looper's Rec button writes it.
String _sectionLabel(DrumBlockKind kind) =>
    blockKindLabel(lookupAppLocalizations(const Locale('en')), kind);
