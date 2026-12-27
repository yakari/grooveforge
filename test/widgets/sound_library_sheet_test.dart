// Widget tests for the sound library screens (spec section 10): a track
// that plays a library sound rather than a module of the rack.
//
// What is worth pinning down here, none of it pixel layout:
//
//   1. **"New track" gives a track its sound**: a factory preset or a
//      sound of the project, and the grid shows it as a row of its own,
//      played by a hidden Chip that is not in the rack.
//   2. **The pool of eight Chips is visible**: a full pool says so and
//      adds nothing; a track with no room is marked silent.
//   3. **A sound track's head opens its sheet**, which removes it.
//   4. **A Chip module shares its sounds** with the sequencer: it saves
//      its settings into the library and loads a sound from it.
//   5. **It fits a phone and a desktop** (Rule 1).

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';
import 'package:provider/provider.dart';

import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/models/chip_model.dart';
import 'package:grooveforge/models/gfpa_plugin_instance.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/bass_generator_engine.dart';
import 'package:grooveforge/services/drum_generator_engine.dart';
import 'package:grooveforge/services/gfpa_android_bindings.dart'
    show kMaxChips;
import 'package:grooveforge/services/looper_engine.dart';
import 'package:grooveforge/services/looper_rack_bridge.dart';
import 'package:grooveforge/services/rack_state.dart';
import 'package:grooveforge/services/song_structure.dart';
import 'package:grooveforge/services/transport_engine.dart';
import 'package:grooveforge/widgets/looper/looper_grid.dart';
import 'package:grooveforge/widgets/rack/chip_presets.dart';
import 'package:grooveforge/widgets/rack/chip_slot_ui.dart';

/// Builds [child] inside the providers the looper's screens read, with the
/// looper wired to the rack, runs [body], then tears the tree down.
/// [rackChips] Chip modules are in the rack first.
Future<void> withScreen(
  WidgetTester tester, {
  double width = 400,
  double height = 900,
  int rackChips = 0,
  Widget Function(RackState rack)? child,
  required Future<void> Function(LooperEngine looper, RackState rack) body,
}) async {
  final engine = AudioEngine();
  final transport = TransportEngine();
  final rack = RackState(engine, transport, AudioGraph());
  final song = SongStructure(transport);
  final looper = LooperEngine(transport, song: song);
  final drums = DrumGeneratorEngine(transport, engine, song);
  final bass = BassGeneratorEngine(transport, song, drums: drums);
  connectLooperToRack(rack, looper);
  for (var i = 0; i < rackChips; i++) {
    rack.addPlugin(GFpaPluginInstance(
      id: 'chip$i',
      pluginId: kChipPluginId,
      midiChannel: i + 1,
    ));
  }
  await rack.initializeAudioEffects();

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
        ChangeNotifierProvider<DrumGeneratorEngine>.value(value: drums),
        ChangeNotifierProvider<BassGeneratorEngine>.value(value: bass),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: child?.call(rack) ?? const LooperGrid(),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();

  try {
    await body(looper, rack);
  } finally {
    await tester.pumpWidget(const SizedBox.shrink());
    rack.dispose();
    looper.dispose();
    bass.dispose();
    drums.dispose();
    transport.stop();
    await tester.pump(const Duration(seconds: 1));
  }
}

/// The English strings.
AppLocalizations _l10n(WidgetTester tester) =>
    AppLocalizations.of(tester.element(find.byType(Scaffold).first))!;

/// Taps "New track" under the grid.
Future<void> _openPicker(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('looper-add-track')));
  await tester.pumpAndSettle();
}

void main() {
  // Loaded once: rootBundle reads hang the second test in a file.
  setUpAll(() async {
    final yaml = await rootBundle.loadString('assets/plugins/chip.gfpd');
    GFPluginRegistry.instance
        .register(GFDescriptorPlugin(GFDescriptorLoader.parse(yaml)!));
  });

  testWidgets('a factory preset makes a new track, outside the rack',
      (tester) async {
    await withScreen(tester, body: (looper, rack) async {
      await _openPicker(tester);
      final preset = chipPresets(_l10n(tester), ChipModel.nes2a03).first;
      // An empty library opens on the factory bank.
      await tester.tap(find.byKey(ValueKey('sound-preset-${preset.id}')));
      await tester.pumpAndSettle();

      final track = looper.soundTracks.single;
      expect(looper.soundOfTrack(track.voiceId)!.name, preset.name);
      expect(rack.plugins, isEmpty);
      expect(rack.soundVoice(track.voiceId), isNotNull);
      expect(find.text(preset.name), findsWidgets);
      expect(find.text('Sound'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('a sound of the project can play on a second track',
      (tester) async {
    await withScreen(tester, body: (looper, rack) async {
      final lead = looper.addSound('Lead', const {});
      looper.addSoundTrack(lead.id);
      await tester.pumpAndSettle();

      await _openPicker(tester);
      expect(find.text('1 track'), findsOneWidget);
      await tester.tap(find.byKey(ValueKey('sound-${lead.id}')));
      await tester.pumpAndSettle();

      expect(looper.tracksUsing(lead.id), 2);
      expect(rack.soundVoices, hasLength(2));
    });
  });

  testWidgets('a full pool of Chips says so and adds no track',
      (tester) async {
    await withScreen(tester, rackChips: kMaxChips, body: (looper, rack) async {
      await _openPicker(tester);

      expect(find.textContaining('remove one to add a track'), findsOneWidget);
      expect(find.text('$kMaxChips of $kMaxChips places'), findsOneWidget);
      final preset = chipPresets(_l10n(tester), ChipModel.nes2a03).first;
      await tester.tap(
        find.byKey(ValueKey('sound-preset-${preset.id}')),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();

      expect(looper.soundTracks, isEmpty);
    });
  });

  testWidgets('a track with no room in the pool is marked silent',
      (tester) async {
    await withScreen(tester, rackChips: kMaxChips, body: (looper, rack) async {
      looper.addSoundTrack(looper.addSound('Lead', const {}).id);
      await tester.pumpAndSettle();

      expect(find.text('Silent'), findsOneWidget);
    });
  });

  testWidgets("a sound track's head opens its sheet, which removes it",
      (tester) async {
    await withScreen(tester, body: (looper, rack) async {
      final lead = looper.addSound('Lead', const {});
      final voiceId = looper.addSoundTrack(lead.id);
      looper.createClip(kProjectLooperId, voiceId, null);
      await tester.pumpAndSettle();

      await tester.tap(find.bySemanticsLabel('Lead'));
      await tester.pumpAndSettle();
      expect(find.text('Edit the sound'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('sound-track-remove')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('sound-track-remove-yes')));
      await tester.pumpAndSettle();

      expect(looper.soundTracks, isEmpty);
      expect(looper.projectSession.tracks, isEmpty);
      expect(looper.soundById(lead.id), isNotNull, reason: 'the sound stays');
      expect(rack.soundVoice(voiceId), isNull);
    });
  });

  testWidgets('a Chip module saves its sound to the library and loads one',
      (tester) async {
    await withScreen(
      tester,
      width: 1280,
      height: 900,
      rackChips: 1,
      child: (rack) => ChipSlotUI(
        instance: rack.plugins.single as GFpaPluginInstance,
      ),
      body: (looper, rack) async {
        final chip = rack.plugins.single as GFpaPluginInstance;
        await tester.tap(find.byKey(const ValueKey('chip-library')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save to the library'));
        await tester.pumpAndSettle();

        final saved = looper.sounds.single;
        expect(saved.params['chip'], chip.state['chip']);

        // A sound with another duty, loaded on the module.
        final bright = looper.addSound('Bright', {...saved.params, 'duty': 1.0});
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('chip-library')));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Bright'));
        await tester.pumpAndSettle();

        expect(chip.state['duty'], bright.params['duty']);
      },
    );
  });

  for (final (name, width, height) in [
    ('phone', 360.0, 740.0),
    ('desktop', 1280.0, 800.0),
  ]) {
    testWidgets('the picker fits a $name', (tester) async {
      await withScreen(tester, width: width, height: height,
          body: (looper, rack) async {
        looper.addSound('A rather long sound name for a phone', const {});
        await tester.pumpAndSettle();
        await _openPicker(tester);
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(const ValueKey('sound-tab-factory')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tap(find.byKey(const ValueKey('sound-tab-rack')));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    });
  }
}
