// The Drum Generator's panel, on the cards every module shares, in French,
// through the real drum engine: Drums up front (Play, the style, Swing and
// Human feel, the song form), Structure and Sound under fine tuning, which
// show beside it on a wide screen and as tabs on a phone.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';
import 'package:provider/provider.dart';

import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/models/chip_model.dart';
import 'package:grooveforge/models/drum_generator_plugin_instance.dart';
import 'package:grooveforge/models/drum_song_form.dart';
import 'package:grooveforge/models/gfpa_plugin_instance.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/cc_mapping_service.dart';
import 'package:grooveforge/services/drum_generator_engine.dart';
import 'package:grooveforge/services/drum_pattern_parser.dart';
import 'package:grooveforge/services/drum_pattern_registry.dart';
import 'package:grooveforge/services/rack_state.dart';
import 'package:grooveforge/services/song_structure.dart';
import 'package:grooveforge/services/transport_engine.dart';
import 'package:grooveforge/widgets/rack/drum_generator_slot_ui.dart';

/// Two bundled styles, enough for the style menu.
const _styles = ['jazz_swing', 'country'];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Loaded once: rootBundle reads hang the second test in a file.
  setUpAll(() async {
    for (final id in _styles) {
      final yaml = await rootBundle.loadString('assets/drums/$id.gfdrum');
      DrumPatternRegistry.instance.register(
        DrumPatternParser.parse(yaml, id: id)!,
      );
    }
  });

  late TransportEngine transport;
  late DrumGeneratorEngine drums;
  late DrumGeneratorPluginInstance plugin;
  late RackState rack;
  late AudioGraph graph;

  /// The panel at [width], with the engine, transport and song the rack
  /// provides.
  Future<void> pump(WidgetTester tester, double width) async {
    transport = TransportEngine();
    final audio = AudioEngine();
    drums = DrumGeneratorEngine(transport, audio);
    addTearDown(drums.dispose);
    // The rack, for "Plays on": the Chips it can play on.
    // Built outside the fake clock: its own timers are not this test's.
    await tester.runAsync(() async {
      graph = AudioGraph();
      rack = RackState(audio, transport, graph);
    });
    addTearDown(rack.dispose);
    plugin = DrumGeneratorPluginInstance(
      id: 'drums',
      builtinPatternId: 'country',
    );
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = Size(width, 2000);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<CcMappingService>.value(value: CcMappingService()),
          ChangeNotifierProvider<RackState>.value(value: rack),
          ChangeNotifierProvider<AudioGraph>.value(value: graph),
          ChangeNotifierProvider<TransportEngine>.value(value: transport),
          ChangeNotifierProvider<SongStructure>.value(value: drums.song),
          ChangeNotifierProvider<DrumGeneratorEngine>.value(value: drums),
          ChangeNotifierProvider<AudioEngine>.value(value: audio),
        ],
        child: MaterialApp(
          locale: const Locale('fr'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              child: DrumGeneratorSlotUI(plugin: plugin),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  /// Lets the engine's debounced work after an edit run out.
  Future<void> settle(WidgetTester tester) =>
      tester.pump(const Duration(seconds: 1));

  for (final width in [1280.0, 900.0, 600.0, 390.0, 360.0]) {
    testWidgets('lays out at $width px', (tester) async {
      await pump(tester, width);
      expect(tester.takeException(), isNull);
      if (width < 600) {
        for (final tab in ['Structure', 'Son']) {
          await tester.tap(find.text(tab));
          await tester.pump();
          expect(tester.takeException(), isNull, reason: tab);
        }
      }
      await settle(tester);
    });
  }

  testWidgets('desktop: the three cards on one row, the MIDI card folded', (
    tester,
  ) async {
    await pump(tester, 1280);
    final drumsCard = tester.getTopLeft(find.text('BATTERIE'));
    for (final title in ['STRUCTURE', 'SON']) {
      final card = tester.getTopLeft(find.text(title));
      expect(card.dy, drumsCard.dy, reason: title);
      expect(card.dx, greaterThan(drumsCard.dx), reason: title);
    }
    // Only the MIDI controller card gives way under the bar.
    expect(find.text('CONTRÔLEUR MIDI'), findsNothing);
    await tester.tap(find.text('Réglages fins'));
    await tester.pump();
    expect(find.text('CONTRÔLEUR MIDI'), findsOneWidget);
    expect(find.text('Apprendre'), findsNWidgets(5), reason: 'one per setting');
    await settle(tester);
  });

  testWidgets('narrow desktop: Structure and Sound under fine tuning', (
    tester,
  ) async {
    await pump(tester, 800);
    expect(find.text('STRUCTURE'), findsNothing);
    await tester.tap(find.text('Réglages fins'));
    await tester.pump();
    expect(find.text('STRUCTURE'), findsOneWidget);
    expect(find.text('SON'), findsOneWidget);
    await settle(tester);
  });

  testWidgets('phone: one tab per card, the drums first', (tester) async {
    await pump(tester, 390);
    expect(find.text('Batterie'), findsOneWidget);
    expect(find.text('Jouer'), findsOneWidget);
    expect(find.byType(GFSegmentedChoice), findsNothing);
    await tester.tap(find.text('Structure'));
    await tester.pump();
    expect(find.byType(GFSegmentedChoice), findsNWidgets(2));
    expect(find.text('Jouer'), findsNothing);
    await settle(tester);
  });

  testWidgets('Play starts the drums and the transport', (tester) async {
    await pump(tester, 1280);
    expect(transport.isPlaying, isFalse);
    await tester.tap(find.text('Jouer'));
    await tester.pump();
    expect(plugin.isActive, isTrue);
    expect(transport.isPlaying, isTrue);
    transport.stop();
    await settle(tester);
  });

  testWidgets('Swing reads Pattern at its minimum, a share past it', (
    tester,
  ) async {
    await pump(tester, 1280);
    expect(find.text('Pattern'), findsOneWidget);
    plugin.swingOverride = 0.62;
    drums.markDirty();
    await tester.pump();
    expect(find.text('62 %'), findsOneWidget);
    await settle(tester);
  });

  testWidgets('a song form locks the breaks and says why', (tester) async {
    await pump(tester, 1280);
    const why =
        'La grille du morceau place les breaks : ce réglage revient quand '
        'elle est désactivée.';
    expect(find.text(why), findsNothing);
    final breaks = find.byType(GFSegmentedChoice).at(1);
    expect(tester.widget<GFSegmentedChoice>(breaks).locked, isFalse);

    drums.song.setForm(DrumSongForm.fromTemplate(DrumSongTemplate.pop));
    await tester.pump();
    expect(find.text(why), findsOneWidget);
    expect(tester.widget<GFSegmentedChoice>(breaks).locked, isTrue);
    await settle(tester);
  });

  testWidgets('the structure settings write the plugin', (tester) async {
    await pump(tester, 1280);
    await tester.tap(find.text('Baguettes'));
    await tester.pump();
    expect(plugin.structureConfig.introType, DrumIntroType.chopsticks);

    final fills = find.ancestor(
      of: find.text('Fills'),
      matching: find.byType(GFDropdownSelector),
    );
    tester.widget<GFDropdownSelector>(fills).onChanged(4);
    await tester.pump();
    expect(plugin.structureConfig.fillFrequency, DrumFillFrequency.random);

    final crash = plugin.structureConfig.crashAfterFill;
    await tester.tap(find.text('Crash après le fill'));
    await tester.pump();
    expect(plugin.structureConfig.crashAfterFill, !crash);
    await settle(tester);
  });

  testWidgets('the style menu lists the styles by family', (tester) async {
    await pump(tester, 1280);
    final style = find.ancestor(
      of: find.text('Style'),
      matching: find.byType(GFDropdownSelector),
    );
    final menu = tester.widget<GFDropdownSelector>(style);
    expect(menu.options, contains('Country — Country'));
    expect(menu.options[menu.selectedIndex], 'Country — Country');
    await settle(tester);
  });

  testWidgets('"Plays on" lays the cable and warns when a Chip cannot drum',
      (tester) async {
    await pump(tester, 1280);
    final chip = GFpaPluginInstance(
        id: 'chip-1', pluginId: kChipPluginId, midiChannel: 4);
    await tester.runAsync(() async => rack.addPlugin(chip));
    await tester.pump();
    final playsOn = find.ancestor(
      of: find.text('Joue sur'),
      matching: find.byType(GFDropdownSelector),
    );
    final menu = tester.widget<GFDropdownSelector>(playsOn);
    expect(menu.options.first, 'Sa soundfont');
    expect(menu.options, hasLength(2));
    expect(menu.selectedIndex, 0);

    // On a Chip that is not on its drum kit (a new one plays a pulse).
    await tester.runAsync(() async => rack.addPlugin(plugin));
    drums.ensureSession('drums', plugin);
    tester.widget<GFDropdownSelector>(playsOn).onChanged(1);
    await tester.pump();
    expect(graph.connectionsFrom('drums').single.toSlotId, 'chip-1');
    expect(find.textContaining("n'est pas réglé sur Batterie"), findsOneWidget);

    // On its kit: no warning. The channel parameter is saved normalised.
    chip.state['channel'] =
        ChipChannel.kit.index / (ChipChannel.values.length - 1);
    rack.markDirty();
    await tester.pump();
    expect(find.textContaining("n'est pas réglé"), findsNothing);

    // Back to its own soundfont: the menu lifts the cable.
    tester.widget<GFDropdownSelector>(playsOn).onChanged(0);
    await tester.pump();
    expect(graph.connectionsFrom('drums'), isEmpty);
    await settle(tester);
  });
}
