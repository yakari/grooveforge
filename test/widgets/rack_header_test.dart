// Tests for the first row of a rack module on narrow and wide screens.
//
// On a phone the row held a handle, a note dot, the icon, keyboard settings,
// a "MIDI CH 1" badge, the CC button and a delete cross, which left the
// module's name a few letters and an ellipsis. Below 600 dp the badge now
// shows its number alone, the secondary actions sit in a "⋮" menu, and the
// note dot is the icon itself lighting up.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:grooveforge/constants/soundfont_sentinels.dart';
import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/models/grooveforge_keyboard_plugin.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/cc_mapping_service.dart';
import 'package:grooveforge/services/rack_state.dart';
import 'package:grooveforge/services/transport_engine.dart';
import 'package:grooveforge/widgets/cc_target_labels.dart';
import 'package:grooveforge/widgets/rack/rack_slot_family.dart';
import 'package:grooveforge/widgets/rack_slot_widget.dart';

/// Pumps a real keyboard module [width] dp wide, runs [body], tears down.
Future<void> withKeyboardSlot(
  WidgetTester tester, {
  required double width,
  required Future<void> Function(RackState rack, AudioEngine engine) body,
  VoidCallback? onFlipToBack,
}) async {
  final engine = AudioEngine();
  final rack = RackState(engine, TransportEngine(), AudioGraph());
  final keyboard = GrooveForgeKeyboardPlugin(
    id: 'slot-0',
    midiChannel: 1,
    soundfontPath: kMidiControllerOnlySoundfont,
  );
  rack.addPlugin(keyboard);

  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider<RackState>.value(value: rack),
      ChangeNotifierProvider<AudioEngine>.value(value: engine),
      Provider<CcMappingService>.value(value: CcMappingService()),
    ],
    child: MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          child: RackSlotWidget(
            plugin: keyboard,
            pianoHeight: 140,
            onFlipToBack: onFlipToBack,
          ),
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();

  try {
    await body(rack, engine);
  } finally {
    await tester.pumpWidget(const SizedBox.shrink());
    rack.dispose();
    await tester.pump(const Duration(seconds: 2));
  }
}

void main() {
  testWidgets('the cable button turns the rack around, even on a phone',
      (tester) async {
    var flips = 0;
    await withKeyboardSlot(
      tester,
      // The Fold 6's cover screen.
      width: 380,
      onFlipToBack: () => flips++,
      body: (rack, engine) async {
        final button = find.byIcon(Icons.cable_outlined);
        expect(button, findsOneWidget);
        // The name still keeps the room it had before the button
        // (180 dp at this width), give or take the button's 28 dp.
        expect(
          tester.getSize(find.text('GrooveForge Keyboard')).width,
          greaterThan(150),
        );
        await tester.tap(button);
        expect(flips, 1);
      },
    );
  });

  testWidgets('Duplicate: a button on a wide screen, in the menu on a phone',
      (tester) async {
    await withKeyboardSlot(
      tester,
      width: 1280,
      body: (rack, engine) async {
        await tester.tap(find.byIcon(Icons.copy_all_outlined));
        await tester.pump();
        expect(rack.plugins, hasLength(2));
        expect(rack.plugins.last.midiChannel, 2);
      },
    );
    await withKeyboardSlot(
      tester,
      width: 380,
      body: (rack, engine) async {
        expect(find.byIcon(Icons.copy_all_outlined), findsNothing);
        await tester.tap(find.byIcon(Icons.more_vert));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Duplicate'));
        await tester.pumpAndSettle();
        expect(rack.plugins, hasLength(2));
      },
    );
  });

  testWidgets('no cable button without a way to the back', (tester) async {
    await withKeyboardSlot(
      tester,
      width: 1280,
      body: (rack, engine) async {
        expect(find.byIcon(Icons.cable_outlined), findsNothing);
      },
    );
  });

  testWidgets('on a phone the name gets the row', (tester) async {
    await withKeyboardSlot(tester, width: 400, body: (rack, engine) async {
      final name = find.text('GrooveForge Keyboard');
      expect(name, findsOneWidget);
      // The name's share of a 400 dp row. It used to get about 60 dp, hence
      // "Gro…". (The width of the text itself is not checked: the test
      // font draws every letter as wide as the font size, far wider than
      // Roboto on a phone.)
      expect(tester.getSize(name).width, greaterThan(200));

      expect(find.text('1'), findsOneWidget, reason: 'compact channel badge');
      expect(find.text('MIDI CH 1'), findsNothing);
      expect(find.byIcon(Icons.close), findsNothing,
          reason: 'delete moves into the menu');
      expect(find.byIcon(Icons.more_vert), findsOneWidget);
      expect(find.byIcon(Icons.power_settings_new), findsNothing,
          reason: 'a keyboard has no on/off switch');
    });
  });

  testWidgets('the menu holds the moved actions', (tester) async {
    await withKeyboardSlot(tester, width: 400, body: (rack, engine) async {
      await tester.tap(find.byIcon(Icons.more_vert));
      await tester.pumpAndSettle();
      expect(find.text('Keyboard Config'), findsOneWidget);
      expect(find.text('Assign CC'), findsOneWidget);
      expect(find.text('Remove Plugin'), findsOneWidget);

      // Removing still asks first.
      await tester.tap(find.text('Remove Plugin'));
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(rack.plugins, hasLength(1));
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
    });
  });

  testWidgets('the compact badge still opens the channel picker',
      (tester) async {
    await withKeyboardSlot(tester, width: 400, body: (rack, engine) async {
      await tester.tap(find.text('1'));
      await tester.pumpAndSettle();
      expect(find.text('MIDI CH'), findsOneWidget, reason: 'picker title');
      await tester.tap(find.text('CH 3'));
      await tester.pumpAndSettle();
      expect(rack.plugins.single.midiChannel, 3);
    });
  });

  testWidgets('on a wide screen every action keeps its button',
      (tester) async {
    await withKeyboardSlot(tester, width: 1000, body: (rack, engine) async {
      expect(find.text('MIDI CH 1'), findsOneWidget);
      expect(find.byIcon(Icons.close), findsOneWidget);
      expect(find.byIcon(Icons.more_vert), findsNothing);
    });
  });

  testWidgets('the icon lights up while notes play', (tester) async {
    await withKeyboardSlot(tester, width: 400, body: (rack, engine) async {
      Color? iconColor() => tester
          .widget<Icon>(find.byIcon(Icons.piano_outlined).first)
          .color;
      expect(iconColor(), RackSlotFamily.instrument.color);

      engine.channels[0].activeNotes.value = {60};
      await tester.pump(const Duration(milliseconds: 200));
      expect(iconColor(), Colors.greenAccent);

      engine.channels[0].activeNotes.value = {};
      await tester.pump(const Duration(milliseconds: 200));
      expect(iconColor(), RackSlotFamily.instrument.color);
    });
  });

  group('renaming', () {
    testWidgets('a tap on the name renames the module everywhere',
        (tester) async {
      await withKeyboardSlot(tester, width: 400, body: (rack, engine) async {
        await tester.tap(find.text('GrooveForge Keyboard'));
        await tester.pumpAndSettle();
        expect(find.text('Rename module'), findsOneWidget);

        await tester.enterText(find.byType(TextField), '  Bass  ');
        await tester.tap(find.widgetWithText(ElevatedButton, 'Rename'));
        await tester.pumpAndSettle();

        expect(find.text('Bass'), findsOneWidget, reason: 'header, trimmed');
        expect(rack.plugins.single.customName, 'Bass');
        // Other screens name the module through the same helpers.
        final l10n = await AppLocalizations.delegate.load(const Locale('en'));
        expect(ccSlotName(l10n, rack.plugins, 'slot-0'), startsWith('Bass'));
      });
    });

    testWidgets('the menu has Rename, and Default name undoes it',
        (tester) async {
      await withKeyboardSlot(tester, width: 400, body: (rack, engine) async {
        rack.renamePlugin('slot-0', 'Lead');
        await tester.pumpAndSettle();
        expect(find.text('Lead'), findsOneWidget);

        await tester.tap(find.byIcon(Icons.more_vert));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Rename'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Default name'));
        await tester.pumpAndSettle();

        expect(rack.plugins.single.customName, isNull);
        expect(find.text('GrooveForge Keyboard'), findsOneWidget);
      });
    });

    test('the name is saved with the project, cleaned and capped', () {
      final rack = RackState(AudioEngine(), TransportEngine(), AudioGraph());
      final reopened =
          RackState(AudioEngine(), TransportEngine(), AudioGraph());
      try {
        rack.initDefaults();
        rack.renamePlugin('slot-0', '   ');
        expect(rack.plugins.first.customName, isNull,
            reason: 'a blank name means the default one');

        rack.renamePlugin('slot-0', 'x' * 60);
        expect(rack.plugins.first.customName,
            hasLength(RackState.maxCustomNameLength));

        rack.renamePlugin('slot-0', 'Piano');
        final saved = rack.toJson();
        expect(saved.first[RackState.customNameJsonKey], 'Piano');
        expect(saved.last.containsKey(RackState.customNameJsonKey), isFalse,
            reason: 'unnamed modules save exactly as before');

        reopened.loadFromJson(saved);
        expect(reopened.plugins.first.customName, 'Piano');
        expect(reopened.plugins.last.customName, isNull);
      } finally {
        rack.dispose();
        reopened.dispose();
      }
    });
  });
}
