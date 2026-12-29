// Widget tests for the Bass Generator card: it says why the bass is silent
// until it can play, and its controls reach the engine. Checked at phone
// and desktop widths.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/models/audio_port_id.dart';
import 'package:grooveforge/models/bass_generator_plugin_instance.dart';
import 'package:grooveforge/models/chord_bar.dart';
import 'package:grooveforge/models/drum_song_form.dart';
import 'package:grooveforge/models/song_part.dart';
import 'package:grooveforge/models/grooveforge_keyboard_plugin.dart';
import 'package:grooveforge/models/plugin_instance.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/bass_generator_engine.dart';
import 'package:grooveforge/services/generator_routing.dart';
import 'package:grooveforge/services/rack_state.dart';
import 'package:grooveforge/services/song_structure.dart';
import 'package:grooveforge/services/transport_engine.dart';
import 'package:grooveforge/widgets/rack/bass_generator_slot_ui.dart';

void main() {
  for (final width in [380.0, 900.0]) {
    testWidgets('the card guides to a playing bass ($width px)', (tester) async {
      final transport = TransportEngine();
      final graph = AudioGraph();
      final rack = RackState(AudioEngine(), transport, graph);
      rack.addPlugin(GrooveForgeKeyboardPlugin(
        id: 'keys',
        midiChannel: 2,
        soundfontPath: 'bass.sf2',
      ));
      final song = SongStructure(transport);
      final engine = BassGeneratorEngine(transport, song);
      final bass = BassGeneratorPluginInstance(id: 'bass');
      rack.addPlugin(bass);
      engine.ensureSession('bass', bass);

      tester.view.physicalSize = Size(width, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<RackState>.value(value: rack),
          ChangeNotifierProvider<AudioGraph>.value(value: graph),
          ChangeNotifierProvider<TransportEngine>.value(value: transport),
          ChangeNotifierProvider<SongStructure>.value(value: song),
          ChangeNotifierProvider<BassGeneratorEngine>.value(value: engine),
        ],
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              child: BassGeneratorSlotUI(plugin: bass),
            ),
          ),
        ),
      ));
      await tester.pumpAndSettle();

      // No instrument yet.
      expect(
          find.text('Pick the instrument the bass plays on, or cable its '
              'MIDI OUT into one.'),
          findsOneWidget);
      await tester.tap(find.byType(DropdownButton<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownMenuItem<String>).last);
      await tester.pumpAndSettle();
      // The menu lays the cable of its MIDI OUT.
      expect(generatorTargets(rack, 'bass'), ['keys']);

      // Then the song: a form, then chords.
      expect(find.textContaining('Turn the song form on'), findsOneWidget);
      song.setForm(DrumSongForm.fromTemplate(DrumSongTemplate.jam));
      await tester.pumpAndSettle();
      expect(find.textContaining('No chords yet'), findsOneWidget);
      song.setChords(SongPart.ofKind(DrumBlockKind.verse), [ChordBar(slots: ['Am'])]);
      await tester.pumpAndSettle();
      expect(find.textContaining('Ready'), findsOneWidget);

      // The controls reach the engine.
      expect(find.text('Pattern'), findsNothing);
      await tester.tap(find.text('Arpeggio'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButton<BassArpPattern>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Alberti (1-5-3-5)').last);
      await tester.pumpAndSettle();
      expect(bass.arpPattern, BassArpPattern.alberti);
      await tester.tap(find.text('Walking'));
      await tester.pumpAndSettle();
      expect(bass.style, BassStyle.walking);
      expect(find.text('Pattern'), findsNothing);
      // Walking has its colour: Simple by default, Jazz on demand.
      expect(find.text('Simple (chord and scale notes)'), findsOneWidget);
      await tester.tap(find.byType(DropdownButton<BassWalkColor>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Jazz (chromatic approaches)').last);
      await tester.pumpAndSettle();
      expect(bass.walkColor, BassWalkColor.jazz);
      await tester.tap(find.byTooltip('Lower'));
      await tester.pumpAndSettle();
      expect(bass.octave, 1);

      // A second cable, laid in the patch view, is said under the menu.
      rack.addPlugin(GrooveForgeKeyboardPlugin(
        id: 'keys2',
        midiChannel: 3,
        soundfontPath: 'bass.sf2',
      ));
      graph.connect('bass', AudioPortId.midiOut, 'keys2', AudioPortId.midiIn);
      await tester.pumpAndSettle();
      expect(find.text('Plays on 2 instruments, by cable'), findsOneWidget);

      // Removing its instruments takes their cables: it asks for one again.
      rack.removePlugin('keys');
      rack.removePlugin('keys2');
      await tester.pumpAndSettle();
      expect(find.textContaining('Pick the instrument the bass plays on'),
          findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      engine.dispose();
      rack.dispose();
      // Let the rack's deferred autosave notifications run out.
      await tester.pump(const Duration(seconds: 1));
    });
  }

  test('the settings are saved with the project', () {
    final bass = BassGeneratorPluginInstance(
      id: 'b',
      style: BassStyle.octaves,
      arpPattern: BassArpPattern.rising,
      walkColor: BassWalkColor.jazz,
      octave: 3,
      followKick: true,
      velocity: 80,
    );
    final copy = PluginInstance.fromJson(bass.toJson())
        as BassGeneratorPluginInstance;
    expect(
      (copy.style, copy.arpPattern, copy.walkColor, copy.octave,
          copy.followKick, copy.velocity, copy.midiChannel),
      (BassStyle.octaves, BassArpPattern.rising, BassWalkColor.jazz, 3, true,
          80, 0),
    );
    // A project saved before the setting existed walks in Simple.
    final old = bass.toJson()..remove('walkColor');
    expect((PluginInstance.fromJson(old) as BassGeneratorPluginInstance)
        .walkColor, BassWalkColor.simple);
  });
}
