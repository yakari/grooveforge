// The host rows that end the Autotune's and the harmonizers' cards.
//
// A scale can come from a Xen or Jam Mode module of the rack: picked from
// the effect's own card, or from the Xen's and Jam's target lists, all
// writing the same link (the module's target list, which is also the back
// panel's scale cable). A harmonizer's chords come from a keyboard, picked
// from its card and stored where the chord cable writes it.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';
import 'package:provider/provider.dart';

import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/models/autotune_pitch.dart';
import 'package:grooveforge/models/gfpa_plugin_instance.dart';
import 'package:grooveforge/models/grooveforge_keyboard_plugin.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/rack_state.dart';
import 'package:grooveforge/services/transport_engine.dart';
import 'package:grooveforge/widgets/rack/source_menus.dart';

/// A rack holding an Autotune and, when asked, a Xen and a Jam Mode.
RackState _rack({bool sources = true}) {
  final rack = RackState(AudioEngine(), TransportEngine(), AudioGraph());
  rack.addPlugin(GFpaPluginInstance(id: 'at', pluginId: kAutotunePluginId));
  if (sources) {
    rack.addPlugin(GFpaPluginInstance(
      id: 'xen',
      pluginId: 'com.grooveforge.xen',
      state: {'enabled': true, 'scaleId': 'major', 'rootPc': 0},
    ));
    rack.addPlugin(GFpaPluginInstance(
      id: 'jam',
      pluginId: 'com.grooveforge.jammode',
      midiChannel: 0,
    ));
  }
  return rack;
}

/// The targets of module [id].
List<String> _targets(RackState rack, String id) => rack.plugins
    .whereType<GFpaPluginInstance>()
    .firstWhere((p) => p.id == id)
    .targetSlotIds;

void main() {
  group('RackState.setScaleSource', () {
    test('patches the Autotune into one module at a time', () {
      final rack = _rack();
      expect(rack.scaleSourceFor('at'), isNull);

      rack.setScaleSource('at', 'xen');
      expect(rack.scaleSourceFor('at'), 'xen');
      expect(_targets(rack, 'xen'), ['at']);

      rack.setScaleSource('at', 'jam');
      expect(rack.scaleSourceFor('at'), 'jam');
      expect(_targets(rack, 'xen'), isEmpty, reason: 'unpatched from Xen');
      expect(_targets(rack, 'jam'), ['at']);

      rack.setScaleSource('at', null);
      expect(rack.scaleSourceFor('at'), isNull);
      expect(_targets(rack, 'jam'), isEmpty);
    });

    test('a Xen scale locks the Autotune\'s own key and scale', () {
      final rack = _rack();
      rack.setScaleSource('at', 'xen');
      expect(rack.hasPatchedScale('at'), isTrue);
      rack.setScaleSource('at', null);
      expect(rack.hasPatchedScale('at'), isFalse);
    });
  });

  group('SourceMenus: scale', () {
    Future<void> pump(WidgetTester tester, RackState rack) async {
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: rack,
          child: MaterialApp(
            locale: const Locale('fr'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const Scaffold(body: SourceMenus(slotId: 'at', scale: true)),
          ),
        ),
      );
      await tester.pump();
    }

    /// Tears down the tree, then the rack, whose constructor starts a MIDI
    /// FX ticker: in the test body, as the framework checks for pending
    /// timers before tear-downs run.
    Future<void> settle(WidgetTester tester, RackState rack) async {
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpWidget(const SizedBox.shrink());
      rack.dispose();
      await tester.pump();
    }

    testWidgets('without Xen or Jam, says one could set the scale', (
      tester,
    ) async {
      final rack = _rack(sources: false);
      await pump(tester, rack);
      expect(
        find.text(
          'Un module Xen ou Jam du rack peut piloter la gamme.',
        ),
        findsOneWidget,
      );
      expect(find.byType(GFDropdownSelector), findsNothing);
      await settle(tester, rack);
    });

    testWidgets('lists this panel then the modules, and follows the pick', (
      tester,
    ) async {
      final rack = _rack();
      await pump(tester, rack);
      final picker = find.byType(GFDropdownSelector);
      expect(tester.widget<GFDropdownSelector>(picker).selectedIndex, 0);
      expect(tester.widget<GFDropdownSelector>(picker).options.length, 3);

      tester.widget<GFDropdownSelector>(picker).onChanged(1);
      await tester.pump();
      expect(rack.scaleSourceFor('at'), 'xen');
      expect(tester.widget<GFDropdownSelector>(picker).selectedIndex, 1);

      // A cable patched elsewhere (here the Jam) shows here too.
      rack.setScaleSource('at', 'jam');
      await tester.pump();
      expect(tester.widget<GFDropdownSelector>(picker).selectedIndex, 2);
      await settle(tester, rack);
    });
  });

  group('SourceMenus: chords', () {
    testWidgets('lists none then the keyboards, and stores the pick', (
      tester,
    ) async {
      final rack = RackState(AudioEngine(), TransportEngine(), AudioGraph());
      rack.addPlugin(GrooveForgeKeyboardPlugin(id: 'kb', midiChannel: 1));
      rack.addPlugin(GFpaPluginInstance(
        id: 'h',
        pluginId: 'com.grooveforge.harmonizer',
        midiChannel: 1,
      ));
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: rack,
          child: MaterialApp(
            locale: const Locale('fr'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: const Scaffold(body: SourceMenus(slotId: 'h', chords: true)),
          ),
        ),
      );
      await tester.pump();
      final picker = find.byType(GFDropdownSelector);
      expect(tester.widget<GFDropdownSelector>(picker).selectedIndex, 0);
      expect(
        tester.widget<GFDropdownSelector>(picker).options.first,
        'Aucun : voix à la main',
      );

      tester.widget<GFDropdownSelector>(picker).onChanged(1);
      await tester.pump();
      final harmonizer = rack.plugins
          .whereType<GFpaPluginInstance>()
          .firstWhere((p) => p.id == 'h');
      expect(harmonizer.masterSlotId, 'kb');
      expect(tester.widget<GFDropdownSelector>(picker).selectedIndex, 1);

      await tester.pump(const Duration(seconds: 2));
      await tester.pumpWidget(const SizedBox.shrink());
      rack.dispose();
      await tester.pump();
    });
  });
}
