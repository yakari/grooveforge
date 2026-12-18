// Chip's real panel, in French, from a desktop's width to a phone's,
// through every chip and channel: it must lay out without overflowing, show
// only what the channel offers, and write what it is told into the slot.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';
import 'package:provider/provider.dart';

import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/models/chip_model.dart';
import 'package:grooveforge/models/gfpa_plugin_instance.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/cc_mapping_service.dart';
import 'package:grooveforge/services/rack_state.dart';
import 'package:grooveforge/services/transport_engine.dart';
import 'package:grooveforge/widgets/rack/chip_presets.dart';
import 'package:grooveforge/widgets/rack/chip_sid_widgets.dart';
import 'package:grooveforge/widgets/rack/chip_slot_ui.dart';
import 'package:grooveforge/widgets/rack/chip_widgets.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Loaded once: rootBundle reads hang the second test in a file.
  late GFPluginDescriptor descriptor;
  setUpAll(() async {
    descriptor = GFDescriptorLoader.parse(
      await rootBundle.loadString('assets/plugins/chip.gfpd'),
    )!;
    GFPluginRegistry.instance.register(GFDescriptorPlugin(descriptor));
  });

  late RackState rack;
  late GFpaPluginInstance slot;

  /// A rack holding one Chip, and its panel at [width], in French.
  Future<void> pump(WidgetTester tester, double width) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = Size(width, 2400);
    addTearDown(tester.view.reset);
    rack = RackState(AudioEngine(), TransportEngine(), AudioGraph());
    slot = GFpaPluginInstance(id: 'chip', pluginId: kChipPluginId, midiChannel: 3);
    rack.addPlugin(slot);
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<RackState>.value(value: rack),
          Provider<CcMappingService>.value(value: CcMappingService()),
        ],
        child: MaterialApp(
          locale: const Locale('fr'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: ChipSlotUI(instance: slot),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  /// Ends a test: the rack goes, and its pending save timers run out.
  Future<void> finish(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    rack.dispose();
    await tester.pump(const Duration(seconds: 5));
  }

  /// Sets [id] to the physical [value] as the rack would.
  Future<void> set(WidgetTester tester, String id, num value) async {
    final p = descriptor.paramById(id)!;
    rack.audioEffectInstanceForSlot('chip')!
        .setParameter(p.paramId, (value - p.min) / (p.max - p.min));
    rack.audioEffectParamNotifierForSlot('chip')!.value++;
    await tester.pump();
  }

  /// The physical value of [id] saved in the slot.
  int saved(String id) {
    final p = descriptor.paramById(id)!;
    final norm = (slot.state[id] as num).toDouble();
    return (p.min + norm * (p.max - p.min)).round();
  }

  /// Opens every phone tab in turn.
  Future<void> visitTabs(WidgetTester tester) async {
    for (final tab in ['Puce', 'Son', 'Jeu', 'Enveloppe', 'Opérateurs', 'Filtre', 'Fidélité']) {
      final found = find.text(tab);
      // The kit has no Jeu nor Enveloppe; only an FM voice has Opérateurs,
      // only the 6581 a Filtre.
      if (found.evaluate().isEmpty) continue;
      await tester.tap(found.first);
      await tester.pump();
      expect(tester.takeException(), isNull, reason: tab);
    }
  }

  for (final width in [1280.0, 900.0, 600.0, 390.0, 360.0]) {
    testWidgets('lays out at $width px on every chip and channel',
        (tester) async {
      await pump(tester, width);
      for (final model in ChipModel.values) {
        for (final channel in model.channels) {
          await set(tester, 'chip', model.index);
          await set(tester, 'channel', channel.index);
          await set(tester, 'arp', 1);
          await set(tester, 'ay_env', 1);
          expect(tester.takeException(), isNull,
              reason: '${model.label} ${channel.name}');
          if (width < 600) await visitTabs(tester);
        }
      }
      await finish(tester);
    });
  }

  testWidgets('a cartridge picks the chip, and the channel follows',
      (tester) async {
    await pump(tester, 1280);
    expect(find.text('2A03 · PULSE'), findsOneWidget);
    await set(tester, 'channel', ChipChannel.triangle.index);
    await tester.tap(find.text('LR35902'));
    await tester.pump();
    expect(saved('chip'), ChipModel.lr35902.index);
    // The LR35902 has no triangle: its bass is the drawn wave.
    expect(saved('channel'), ChipChannel.wave.index);
    expect(find.text('Onde : dessine-la'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('the preset menu sets the channel for its part',
      (tester) async {
    await pump(tester, 1280);
    // Open the menu on Lead and pick Basse: on the 2A03, the bass is the
    // triangle.
    await tester.tap(find.text('Lead'));
    await tester.pumpAndSettle();
    // The menu lists its presets under headings.
    for (final heading in ['LEADS', 'BASSES', 'CLAVIERS', 'NAPPES', 'EFFETS']) {
      expect(find.text(heading), findsOneWidget, reason: heading);
    }
    // Only the FM chips have brass; only the AY-3-8910 its buzz bass.
    expect(find.text('CUIVRES'), findsNothing);
    expect(find.text('Basse qui vrombit'), findsNothing);
    await tester.tap(find.text('Basse').last);
    await tester.pumpAndSettle();
    expect(find.text('Basse'), findsOneWidget);
    expect(saved('channel'), ChipChannel.triangle.index);
    expect(saved('glide'), 20);
    expect(slot.state[kChipPresetKey], 'bass');
    await finish(tester);
  });

  testWidgets('a preset of one chip only is unticked on another',
      (tester) async {
    await pump(tester, 1280);
    await tester.tap(find.text('AY-3-8910'));
    await tester.pump();
    await tester.tap(find.text('Lead'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Basse qui vrombit'));
    await tester.pumpAndSettle();
    expect(saved('ay_env'), 1);
    expect(slot.state[kChipPresetKey], 'bass_buzz');
    // The 2A03 has no hardware envelope: no preset is shown as current.
    await tester.tap(find.text('2A03'));
    await tester.pump();
    expect(find.text('Basse qui vrombit'), findsNothing);
    expect(find.text('—'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('the kit shows its pads and hides Play and Envelope',
      (tester) async {
    await pump(tester, 1280);
    await set(tester, 'channel', ChipChannel.kit.index);
    expect(find.text('Grosse caisse'), findsOneWidget);
    expect(find.text('JEU'), findsNothing);
    await finish(tester);
  });

  testWidgets('the YM2612 kit switches its drums between FM and samples',
      (tester) async {
    await pump(tester, 1280);
    await set(tester, 'chip', ChipModel.ym2612.index);
    await set(tester, 'channel', ChipChannel.kit.index);
    // Samples by default: kit, DAC rate, and the mix instead of polyphony.
    expect(find.text('YM2612 · BATTERIE · DAC'), findsOneWidget);
    await tester.tap(find.text('Électro'));
    await tester.pump();
    expect(saved('dac_kit'), 1);
    await tester.tap(find.text('8 kHz'));
    await tester.pump();
    expect(saved('dac_rate'), 0);
    await tester.tap(find.text('Réglages fins'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1, comme les premiers jeux'));
    await tester.pump();
    expect(saved('dac_mix'), 0);
    expect(find.text('Polyphonie'), findsNothing);
    // FM: the sample settings go, the polyphony comes back.
    // The channel list has an FM too: the one under "Sons".
    await tester.tap(find.descendant(
      of: find.widgetWithText(GFSegmentedChoice, 'Sons'),
      matching: find.text('FM'),
    ));
    await tester.pump();
    expect(saved('dac'), 0);
    expect(find.text('Fréquence du DAC'), findsNothing);
    expect(find.text('Polyphonie'), findsOneWidget);
    expect(find.text('YM2612 · BATTERIE'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('an FM cartridge brings its own first preset', (tester) async {
    await pump(tester, 1280);
    await tester.tap(find.text('YM2612'));
    await tester.pump();
    expect(saved('chip'), ChipModel.ym2612.index);
    expect(saved('channel'), ChipChannel.fm.index);
    expect(saved('fm_alg'), 4);
    expect(saved('fm_bite'), 70);
    expect(find.text('YM2612 · FM · ALGO 5'), findsOneWidget);
    expect(find.text('Lead carré'), findsOneWidget);
    // Back to a square-wave chip: its own first preset.
    await tester.tap(find.text('SN76489'));
    await tester.pump();
    expect(saved('channel'), ChipChannel.square.index);
    expect(find.text('Lead'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('the 6581 shows its waves, ADSR, filter and model',
      (tester) async {
    await pump(tester, 1280);
    await tester.tap(find.text('6581').first);
    await tester.pump();
    expect(saved('chip'), ChipModel.sid6581.index);
    expect(saved('channel'), ChipChannel.voice.index);
    // Its first preset: a pulse whose width swings.
    expect(find.text('6581 · VOIX · PULSE'), findsOneWidget);
    expect(find.text('Balancement'), findsOneWidget);
    // A second wave: they combine, and the caption says so.
    await tester.tap(find.text('Scie'));
    await tester.pump();
    expect(saved('sid_saw'), 1);
    expect(find.text('6581 · VOIX · SCIE+PULSE'), findsOneWidget);
    // Sync brings its distance knob.
    expect(find.text('Écart'), findsNothing);
    await tester.tap(find.text('Synchro'));
    await tester.pump();
    expect(saved('sid_sync'), 1);
    expect(find.text('Écart'), findsOneWidget);
    await tester.tap(find.text('Réglages fins'));
    await tester.pump();
    expect(find.byType(ChipSidEnvelopeGraph), findsOneWidget);
    expect(find.byType(ChipFilterGraph), findsOneWidget);
    // The drawn envelope of the square-wave chips is not offered.
    expect(find.byType(ChipStepEditor), findsNothing);
    expect(find.text("Fausses notes d'origine"), findsNothing);
    await tester.tap(find.text('Passe-haut'));
    await tester.pump();
    expect(saved('sid_hp'), 1);
    await tester.tap(find.text('8580'));
    await tester.pump();
    expect(saved('sid_model'), 1);
    // Another preset keeps the model chosen.
    await tester.tap(find.text('Lead'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Basse résonante').last);
    await tester.pumpAndSettle();
    expect(saved('sid_model'), 1);
    expect(saved('sid_sync'), 0);
    expect(tester.takeException(), isNull);
    await finish(tester);
  });

  test('the 6581 envelope climbs, falls to the sustain, and lets go', () {
    const g = ChipSidEnvelopeGraph(
      attack: 4, decay: 7, sustain: 10, release: 7,
      accent: Colors.pink, heldLabel: '', releasedLabel: '', height: 80,
    );
    expect(g.levelAt(19), closeTo(0.5, 0.01)); // halfway up a 38 ms attack
    expect(g.levelAt(38), closeTo(1, 0.01));
    expect(g.levelAt(1400), closeTo(10 / 15, 0.01));
  });

  test('the filter graph passes, cuts and rings where it should', () {
    ChipFilterGraph graph({bool lp = false, bool hp = false, double res = 0}) =>
        ChipFilterGraph(
          lowPass: lp, bandPass: false, highPass: hp, cutoff: 0.5,
          resonance: res, accent: Colors.pink, lowLabel: '', highLabel: '',
          height: 80,
        );
    final fc = sidCutoffHz(0.5);
    expect(graph(lp: true).gainDb(fc / 20), closeTo(0, 0.5));
    expect(graph(lp: true).gainDb(fc * 10), lessThan(-35));
    expect(graph(hp: true).gainDb(fc / 10), lessThan(-35));
    expect(graph(lp: true, res: 1).gainDb(fc), greaterThan(12));
    // No type on: the filter is out of the path.
    expect(graph().gainDb(fc * 10), 0);
  });

  testWidgets('a diagram picks the FM algorithm', (tester) async {
    await pump(tester, 1280);
    await tester.tap(find.text('YM2612'));
    await tester.pump();
    final one = find.descendant(
      of: find.byType(ChipAlgorithmPicker),
      matching: find.text('1'),
    );
    await tester.tap(one);
    await tester.pump();
    expect(saved('fm_alg'), 0);
    expect(find.text('YM2612 · FM · ALGO 1'), findsOneWidget);
    await finish(tester);
  });

  testWidgets('the YM3812 edits one of its two operators at a time',
      (tester) async {
    await pump(tester, 1280);
    await tester.tap(find.text('YM3812'));
    await tester.pump();
    await tester.tap(find.text('Réglages fins'));
    await tester.pump();
    // One operator shown, picked among two.
    expect(find.text('Op 1'), findsOneWidget);
    expect(find.text('Op 2'), findsOneWidget);
    expect(find.text('Op 3'), findsNothing);
    expect(find.byType(ChipEnvelopeGraph), findsOneWidget);
    expect(find.textContaining('Opérateur 1 ·'), findsOneWidget);
    expect(find.textContaining('Opérateur 2 ·'), findsNothing);
    expect(find.text('Bosses'), findsOneWidget);
    // Only the YM2612 has detune and a second decay knob.
    expect(find.text('Désaccord'), findsNothing);
    expect(find.text('Extinction'), findsNothing);
    expect(find.text('9 voix, toute la puce'), findsOneWidget);
    expect(find.text('Grain du convertisseur'), findsNothing);
    expect(find.text("Fausses notes d'origine"), findsNothing);
    // Operator 2: its fade-while-held switch and its tremolo.
    await tester.tap(find.text('Op 2'));
    await tester.pump();
    expect(find.textContaining('Opérateur 2 ·'), findsOneWidget);
    // The preset's operator 2 already fades: the switch turns it off.
    final fading = saved('op2_fade') >= 0.5;
    await tester.tap(find.text("S'éteint touche tenue"));
    await tester.pump();
    expect(saved('op2_fade'), fading ? 0 : 100);
    await tester.tap(find.text('Trémolo'));
    await tester.pump();
    expect(saved('op2_trem'), 1);
    await tester.tap(find.text('Fort'));
    await tester.pump();
    expect(saved('op2_keys'), 3);
    // The fixed-speed LFO only has a depth.
    expect(find.text('Vitesse'), findsNothing);
    await tester.tap(find.text('Forte'));
    await tester.pump();
    expect(saved('fm_trem'), 100);
    // The additive link: both operators are heard.
    await tester.tap(find.text('Additif'));
    await tester.pump();
    expect(saved('fm_alg'), 1);
    expect(find.text("Opérateur 2 · porteur, on l'entend"), findsOneWidget);
    await tester.tap(find.text('Op 1'));
    await tester.pump();
    expect(find.text("Opérateur 1 · porteur, on l'entend"), findsOneWidget);
    await finish(tester);
  });

  for (final width in [1280.0, 390.0]) {
    testWidgets('the YM2612 shows detune, fade and its LFO at $width px',
        (tester) async {
      await pump(tester, width);
      await tester.tap(find.text('YM2612'));
      await tester.pump();
      if (width < 600) {
        await tester.tap(find.text('Opérateurs').first);
      } else {
        await tester.tap(find.text('Réglages fins'));
      }
      await tester.pump();
      for (final label in ['Op 4', 'Désaccord', 'Extinction', 'Vitesse']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      // The square lead detunes operator 2 up and holds it.
      await tester.tap(find.text('Op 2'));
      await tester.pump();
      expect(find.text('+1'), findsOneWidget);
      expect(find.text('Tenue'), findsOneWidget);
      expect(find.text('5,56 Hz'), findsNothing);
      expect(find.text('6,37 Hz'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await finish(tester);
    });
  }

  test('an operator that fades keeps falling while the key is held', () {
    const held = ChipOpEnvelope(attack: 0, decay: 0.3, sustain: 0.6, release: 0.3);
    const fading = ChipOpEnvelope(
      attack: 0, decay: 0.3, sustain: 0.6, release: 0.3, fade: 0.5);
    // Both reach the sustain; only the fading one goes on down.
    expect(held.levelAt(1400), closeTo(0.6, 0.01));
    expect(fading.levelAt(1400), lessThan(0.6 * 0.8));
    // Once released, both die away.
    expect(held.levelAt(2400), lessThan(0.05));
    // The YM3812's fade runs at its release speed.
    const opl = ChipOpEnvelope(attack: 0, decay: 0.3, sustain: 0.6,
        release: 0.3, fade: 1, fadeAtReleaseSpeed: true);
    expect(opl.levelAt(1400), lessThan(0.1));
  });

  testWidgets('dragging across the envelope draws it', (tester) async {
    await pump(tester, 1280);
    await tester.tap(find.text('Réglages fins'));
    await tester.pump();
    // Pick "Tenu", all 15, then paint the left half down to the bottom.
    await tester.tap(find.text('Tenu'));
    await tester.pump();
    expect(saved('env_0'), 15);
    final editor = find.byType(ChipStepEditor);
    final box = tester.getRect(editor);
    await tester.dragFrom(
      Offset(box.left + 2, box.bottom - 1),
      Offset(box.width / 2 - 4, 0),
    );
    await tester.pump();
    expect(saved('env_0'), 0);
    expect(saved('env_15'), 15);
    await finish(tester);
  });
}
