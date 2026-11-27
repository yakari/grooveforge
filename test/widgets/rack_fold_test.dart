// Tests for folding a rack module down to its header.
//
// Some modules (a Xen set once, an effect never touched again) do not need
// their panel on screen all the time. A tap on the handle folds the panel
// away: the module keeps playing, and the fold is saved with the project.

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/models/gfpa_plugin_instance.dart';
import 'package:grooveforge/models/grooveforge_keyboard_plugin.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/cc_mapping_service.dart';
import 'package:grooveforge/services/rack_state.dart';
import 'package:grooveforge/services/transport_engine.dart';
import 'package:grooveforge/widgets/rack/gfpa_xen_slot_ui.dart';
import 'package:grooveforge/widgets/rack/rack_reorder.dart';
import 'package:grooveforge/widgets/rack_slot_widget.dart';

/// Builds the factory rack (a keyboard and a Xen), runs [body], disposes.
Future<void> withDefaultRack(Future<void> Function(RackState) body) async {
  final rack = RackState(AudioEngine(), TransportEngine(), AudioGraph());
  rack.initDefaults();
  try {
    await body(rack);
  } finally {
    rack.dispose();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a fold is saved with the project and restored on load', () async {
    await withDefaultRack((rack) async {
      rack.setCollapsed('slot-xen-0', collapsed: true);
      final saved = rack.toJson();
      expect(saved[1][RackState.collapsedJsonKey], isTrue);
      expect(saved[0].containsKey(RackState.collapsedJsonKey), isFalse,
          reason: 'unfolded modules save exactly as before');

      final reopened =
          RackState(AudioEngine(), TransportEngine(), AudioGraph());
      try {
        reopened.loadFromJson(saved);
        expect(reopened.isCollapsed('slot-xen-0'), isTrue);
        expect(reopened.isCollapsed('slot-0'), isFalse);
      } finally {
        reopened.dispose();
      }
    });
  });

  test('a project saved before folding existed opens unfolded', () async {
    await withDefaultRack((rack) async {
      final legacy = rack.toJson(); // no module carries the key
      rack.setCollapsed('slot-0', collapsed: true);
      rack.loadFromJson(legacy);
      expect(rack.isCollapsed('slot-0'), isFalse,
          reason: 'loading replaces the folds of the previous project');
    });
  });

  test('folding notifies, and only when it changes something', () async {
    await withDefaultRack((rack) async {
      var notifications = 0;
      rack.addListener(() => notifications++);
      rack.setCollapsed('slot-0', collapsed: true);
      rack.setCollapsed('slot-0', collapsed: true);
      expect(notifications, 1);
    });
  });

  test('a removed module does not leave its fold behind', () async {
    await withDefaultRack((rack) async {
      rack.setCollapsed('slot-0', collapsed: true);
      rack.removePlugin('slot-0');
      rack.addPlugin(GrooveForgeKeyboardPlugin(id: 'slot-0', midiChannel: 1));
      expect(rack.isCollapsed('slot-0'), isFalse);
    });
  });

  /// Pumps a real Xen [RackSlotWidget], wired for reordering the way the
  /// rack screen is, runs [body], then tears everything down.
  Future<void> withXenSlot(
    WidgetTester tester,
    Future<void> Function(RackState rack) body,
  ) async {
    final engine = AudioEngine();
    final rack = RackState(engine, TransportEngine(), AudioGraph());
    final cc = CcMappingService();
    final xen = GFpaPluginInstance(
      id: 'slot-xen',
      pluginId: 'com.grooveforge.xen',
      midiChannel: 0,
    );
    rack.addPlugin(xen);
    final areaKey = GlobalKey();
    final reorder = RackReorderController(
      areaKey: areaKey,
      // The preference is off: the held module must fold all the same.
      collapseWhileDragging: () => false,
    );

    tester.view.physicalSize = const Size(1000, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<RackState>.value(value: rack),
        ChangeNotifierProvider<AudioEngine>.value(value: engine),
        Provider<CcMappingService>.value(value: cc),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Listener(
            onPointerMove: reorder.move,
            onPointerUp: reorder.release,
            onPointerCancel: reorder.cancel,
            child: RackReorderScope(
              controller: reorder,
              child: SingleChildScrollView(
                key: areaKey,
                child: RackSlotWidget(plugin: xen, pianoHeight: 140),
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    try {
      await body(rack);
    } finally {
      await tester.pumpWidget(const SizedBox.shrink());
      reorder.dispose();
      rack.dispose();
      await tester.pump(const Duration(seconds: 2));
    }
  }

  testWidgets('a tap on the handle folds the panel away and brings it back',
      (tester) async {
    await withXenSlot(tester, (rack) async {
      expect(find.byType(GFpaXenSlotUI), findsOneWidget);

      RackReorderHandle handle() =>
          tester.widget<RackReorderHandle>(find.byType(RackReorderHandle));
      double turns() => tester
          .widget<AnimatedRotation>(find.descendant(
            of: find.byType(RackReorderHandle),
            matching: find.byType(AnimatedRotation),
          ))
          .turns;
      expect(handle().folded, isFalse);
      expect(turns(), 0);

      await tester.tap(find.byType(RackReorderHandle));
      await tester.pumpAndSettle();
      expect(find.byType(GFpaXenSlotUI), findsNothing);
      expect(rack.isCollapsed('slot-xen'), isTrue);
      // A folded module shows it on its handle.
      expect(handle().folded, isTrue);
      expect(turns(), 0.25);

      await tester.tap(find.byType(RackReorderHandle));
      await tester.pumpAndSettle();
      expect(find.byType(GFpaXenSlotUI), findsOneWidget);
    });
  });

  testWidgets('a tap on the name renames rather than folds', (tester) async {
    await withXenSlot(tester, (rack) async {
      await tester.tap(find.text('Xen'));
      await tester.pumpAndSettle();
      expect(rack.isCollapsed('slot-xen'), isFalse);
      expect(find.text('Rename module'), findsOneWidget);
    });
  });

  testWidgets('the header power button switches Xen on and off',
      (tester) async {
    await withXenSlot(tester, (rack) async {
      final power = find.byIcon(Icons.power_settings_new);
      expect(power, findsOneWidget);
      final before = rack.isModuleOn('slot-xen');
      await tester.tap(power);
      await tester.pumpAndSettle();
      expect(rack.isModuleOn('slot-xen'), isNot(before));
    });
  });

  testWidgets('a held module folds while moved, and its saved fold is kept',
      (tester) async {
    await withXenSlot(tester, (rack) async {
      final gesture = await tester
          .startGesture(tester.getCenter(find.byType(RackReorderHandle)));
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      expect(find.byType(GFpaXenSlotUI), findsNothing,
          reason: 'only the header travels, so the panel folds');
      expect(rack.isCollapsed('slot-xen'), isFalse,
          reason: 'a temporary fold, not saved with the project');

      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.byType(GFpaXenSlotUI), findsOneWidget);
    });
  });
}
