// Widget tests for the `panel` layout of a `.gfpd` panel: front panel and
// fine tuning on a wide screen, tabs on a phone, pads for switches, hidden
// and locked controls, captions, and the value under every knob.
//
// Every test drives a real GFDescriptorPlugin: taps go through the panel to
// the plugin's parameters, and what the panel shows is read back from them.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';

/// A guitar shaped like Riff after its redesign, trimmed to what the tests
/// need.
const _yaml = '''
spec: "1.0"
id: "com.example.panel_guitar"
name: "Panel guitar"
version: "1.0.0"
type: effect
parameters:
  - {id: palm_mute, paramId: 0, name: "Palm mute", min: 0.0, max: 100.0, default: 15.0, unit: "%"}
  - {id: attack, paramId: 1, name: "Attack", min: 0.0, max: 100.0, default: 70.0, unit: "%"}
  - {id: tone, paramId: 2, name: "Tone", min: 0.0, max: 100.0, default: 70.0, unit: "%"}
  - {id: level, paramId: 3, name: "Level", min: -24.0, max: 12.0, default: 0.0, unit: "dB", center: 0.0}
  - {id: legato, paramId: 4, name: "Legato", type: toggle, min: 0.0, max: 1.0, default: 0.0}
  - {id: overlap, paramId: 5, name: "Overlap", type: toggle, min: 0.0, max: 1.0, default: 0.0}
  - {id: fret_mute, paramId: 6, name: "Fret mute", type: toggle, min: 0.0, max: 1.0, default: 0.0}
  - {id: guitar, paramId: 7, name: "Guitar", type: selector, min: 0.0, max: 2.0, default: 0.0, options: ["Electric", "Folk", "Classical"]}
  - {id: hd, paramId: 8, name: "HD", type: toggle, min: 0.0, max: 1.0, default: 0.0}
  - {id: body, paramId: 9, name: "Body", min: 0.0, max: 100.0, default: 60.0, unit: "%"}
  - {id: ghosts, paramId: 10, name: "Ghosts", min: 0.0, max: 127.0, default: 0.0, zeroLabel: "Off"}
  - {id: slide_auto, paramId: 11, name: "Slide auto", type: toggle, min: 0.0, max: 1.0, default: 1.0}
ui:
  layout: panel
  groups:
    - label: "Play"
      controls:
        - param: palm_mute
        - param: attack
        - param: tone
        - param: level
        - param: legato
        - param: overlap
        - param: fret_mute
    - label: "Guitar"
      blocks:
        - controls:
            - param: guitar
            - param: hd
              type: selector
              label: "Strings"
              options: ["Simulated", "Recorded"]
              lockedWhen:
                when: {param: guitar, atMost: 0}
                value: 0
          captions:
            - when: {param: guitar, atMost: 0}
              text: "The electric guitar has no recordings."
            - text: "Pick simulated or recorded strings."
        - label: "Body"
          visibleWhen:
            - {param: guitar, atLeast: 1}
            - {param: hd, atMost: 0}
          controls:
            - param: body
    - label: "Hands"
      zone: fine
      blocks:
        - controls:
            - param: ghosts
            - param: slide_auto
              caption: "The hand squeaks on its own."
''';

void main() {
  late GFPluginDescriptor descriptor;
  late GFDescriptorPlugin plugin;
  late ValueNotifier<int> notifier;

  setUp(() {
    descriptor = GFDescriptorLoader.parse(_yaml)!;
    plugin = GFDescriptorPlugin(descriptor);
    notifier = ValueNotifier(0);
  });

  /// The panel at [width] logical pixels, inside a vertical scroll view as
  /// in the rack.
  Future<void> pumpPanel(
    WidgetTester tester,
    double width, {
    GFLabelResolver? labelResolver,
    double height = 1600,
  }) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = Size(width, height);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          backgroundColor: Colors.black,
          body: SingleChildScrollView(
            child: GFDescriptorPluginUI(
              plugin: plugin,
              paramNotifier: notifier,
              labelResolver: labelResolver,
            ),
          ),
        ),
      ),
    );
  }

  /// Opens the fine-tuning panel, closed at first, by its bar [title].
  Future<void> openFineTuning(
    WidgetTester tester, [
    String title = 'Fine tuning',
  ]) async {
    await tester.tap(find.text(title));
    await tester.pump();
  }

  /// Raw value of [id], read back from the plugin.
  double raw(String id) {
    final p = descriptor.paramById(id)!;
    return p.min + plugin.getParameter(p.paramId) * (p.max - p.min);
  }

  /// Sets [id] on the plugin, as the engine or a MIDI controller would.
  Future<void> setRaw(WidgetTester tester, String id, double value) async {
    final p = descriptor.paramById(id)!;
    plugin.setParameter(p.paramId, (value - p.min) / (p.max - p.min));
    notifier.value++;
    await tester.pump();
  }

  group('wide screen', () {
    testWidgets('front cards, then the fine-tuning bar and its cards', (
      tester,
    ) async {
      await pumpPanel(tester, 900);
      expect(find.text('PLAY'), findsOneWidget);
      expect(find.text('GUITAR'), findsOneWidget);
      expect(find.text('Fine tuning'), findsOneWidget);
      expect(
        find.text('HANDS'),
        findsNothing,
        reason: 'fine tuning starts closed',
      );
      expect(
        find.text('Hands'),
        findsOneWidget,
        reason: 'the closed bar still names what it holds',
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('fine cards that fit beside the front ones need no bar', (
      tester,
    ) async {
      await pumpPanel(tester, 1200);
      final play = tester.getTopLeft(find.text('PLAY'));
      final hands = tester.getTopLeft(find.text('HANDS'));
      expect(hands.dy, play.dy, reason: 'on the front row');
      expect(find.text('Fine tuning'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the bar opens and closes fine tuning', (tester) async {
      await pumpPanel(tester, 900);
      await openFineTuning(tester);
      expect(find.text('HANDS'), findsOneWidget);
      await tester.tap(find.text('Fine tuning'));
      await tester.pump();
      expect(find.text('HANDS'), findsNothing);
    });

    testWidgets('front cards in one row share the same height', (tester) async {
      await pumpPanel(tester, 900);
      // Each card's heading sits at the top of its card, and the cards'
      // decorated boxes are what IntrinsicHeight stretches.
      final cards = find.ancestor(
        of: find.text('PLAY'),
        matching: find.byType(Container),
      );
      final guitar = find.ancestor(
        of: find.text('GUITAR'),
        matching: find.byType(Container),
      );
      expect(
        tester.getSize(cards.first).height,
        tester.getSize(guitar.first).height,
      );
    });

    testWidgets('switches are pads, never knobs', (tester) async {
      await pumpPanel(tester, 900);
      await openFineTuning(tester);
      // Legato, Overlap, Fret mute, Slide auto.
      expect(find.byType(GFPadToggle), findsNWidgets(4));
      // Palm mute, Attack, Tone, Level, Ghosts: Body is hidden.
      expect(find.byType(RotaryKnob), findsNWidgets(5));

      await tester.tap(find.text('Legato'));
      await tester.pump();
      expect(raw('legato'), 1.0);
    });

    testWidgets('a pad with a caption shows its sentence', (tester) async {
      await pumpPanel(tester, 900);
      await openFineTuning(tester);
      expect(find.text('The hand squeaks on its own.'), findsOneWidget);
      await tester.tap(find.text('The hand squeaks on its own.'));
      await tester.pump();
      expect(
        raw('slide_auto'),
        0.0,
        reason: 'the whole sentence is the touch target',
      );
    });

    testWidgets('every knob prints its value, with "Off" at a zero label', (
      tester,
    ) async {
      await pumpPanel(tester, 900);
      await openFineTuning(tester);
      expect(find.text('15 %'), findsOneWidget);
      expect(find.text('0 dB'), findsOneWidget);
      expect(find.text('Off'), findsOneWidget);
      await setRaw(tester, 'ghosts', 64);
      expect(find.text('Off'), findsNothing);
      expect(find.text('64'), findsOneWidget);
    });
  });

  group('dragging a knob', () {
    testWidgets('turns it without popping up the enlarged bubble', (
      tester,
    ) async {
      await pumpPanel(tester, 900);
      final before = raw('palm_mute');
      final knob = find.byType(RotaryKnob).first;
      final gesture = await tester.startGesture(tester.getCenter(knob));
      for (var i = 0; i < 4; i++) {
        await gesture.moveBy(const Offset(0, -10));
        await tester.pump(const Duration(milliseconds: 120));
      }
      // The bubble repeats the knob's label; one label means no bubble.
      expect(find.text('Palm mute'), findsOneWidget);
      await gesture.up();
      await tester.pump();
      expect(raw('palm_mute'), greaterThan(before));
    });

    testWidgets('a rack knob still shows its bubble', (tester) async {
      var value = 0.5;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: RotaryKnob(
                value: value,
                label: 'Mix',
                onChanged: (v) => value = v,
              ),
            ),
          ),
        ),
      );
      final gesture = await tester.startGesture(
        tester.getCenter(find.byType(RotaryKnob)),
      );
      await gesture.moveBy(const Offset(0, -20));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Mix'), findsNWidgets(2));
      await gesture.up();
      await tester.pump();
    });
  });

  group('hidden and locked', () {
    testWidgets('the body appears on an acoustic guitar, simulated strings', (
      tester,
    ) async {
      await pumpPanel(tester, 900);
      expect(find.text('Body'), findsNothing);

      await tester.tap(find.text('Folk'));
      await tester.pump();
      expect(raw('guitar'), 1.0);
      expect(find.text('BODY'), findsNothing, reason: 'a subtitle, not a card');
      expect(
        find.text('Body'),
        findsNWidgets(2),
        reason: 'the block subtitle and the knob label',
      );

      await tester.tap(find.text('Recorded'));
      await tester.pump();
      expect(raw('hd'), 1.0);
      expect(find.text('Body'), findsNothing);
    });

    testWidgets('strings lock on Simulated on the electric guitar', (
      tester,
    ) async {
      await setRaw(tester, 'hd', 0);
      await pumpPanel(tester, 900);
      final strings = tester.widget<GFSegmentedChoice>(
        find.widgetWithText(GFSegmentedChoice, 'Recorded'),
      );
      expect(strings.locked, isTrue);
      expect(strings.selectedIndex, 0);
      expect(
        find.text('The electric guitar has no recordings.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Recorded'));
      await tester.pump();
      expect(raw('hd'), 0.0, reason: 'a locked choice ignores taps');
    });

    testWidgets('a locked choice shows the locked value, whatever is stored', (
      tester,
    ) async {
      await pumpPanel(tester, 900);
      // Recorded strings, then the electric guitar: the selector shows what
      // applies, Simulated, without rewriting the stored value.
      await setRaw(tester, 'guitar', 1);
      await setRaw(tester, 'hd', 1);
      await setRaw(tester, 'guitar', 0);
      final strings = tester.widget<GFSegmentedChoice>(
        find.widgetWithText(GFSegmentedChoice, 'Recorded'),
      );
      expect(strings.selectedIndex, 0);
      expect(raw('hd'), 1.0);
    });

    testWidgets('the caption follows the settings', (tester) async {
      await pumpPanel(tester, 900);
      await setRaw(tester, 'guitar', 2);
      expect(find.text('Pick simulated or recorded strings.'), findsOneWidget);
      expect(find.text('The electric guitar has no recordings.'), findsNothing);
    });
  });

  group('short screen', () {
    testWidgets('an unfolded Fold (707 x 823) gets tabs, not stacked cards', (
      tester,
    ) async {
      await pumpPanel(tester, 707, height: 823);
      expect(find.text('Fine tuning'), findsNothing);
      expect(find.text('Hands'), findsOneWidget, reason: 'one tab per card');
      expect(find.text('PLAY'), findsNothing, reason: 'no card headings');
      expect(tester.takeException(), isNull);
    });

    testWidgets('wide tabs put a card\'s blocks side by side', (
      tester,
    ) async {
      await pumpPanel(tester, 707, height: 823);
      await tester.tap(find.text('Guitar'));
      await tester.pump();
      // The Guitar card: its selectors, and Body beside them on an
      // acoustic guitar with simulated strings.
      await setRaw(tester, 'guitar', 1);
      final strings = tester.getTopLeft(find.text('Strings'));
      final body = tester.getTopLeft(find.text('Body').last);
      expect(body.dx, greaterThan(strings.dx + 200), reason: 'side by side');
      expect(tester.takeException(), isNull);
    });

    testWidgets('a phone still stacks a card\'s blocks', (tester) async {
      await pumpPanel(tester, 390, height: 823);
      await tester.tap(find.text('Guitar'));
      await tester.pump();
      await setRaw(tester, 'guitar', 1);
      final strings = tester.getTopLeft(find.text('Strings'));
      final body = tester.getTopLeft(find.text('Body').last);
      expect(body.dy, greaterThan(strings.dy), reason: 'one under the other');
      expect(tester.takeException(), isNull);
    });

    testWidgets('the same width on a tall tablet keeps its cards', (
      tester,
    ) async {
      await pumpPanel(tester, 707, height: 1365);
      expect(find.text('PLAY'), findsOneWidget);
      expect(find.text('Fine tuning'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('from 900 px a short screen keeps its cards', (tester) async {
      await pumpPanel(tester, 900, height: 700);
      expect(find.text('PLAY'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('phone', () {
    testWidgets('one tab per card, front cards first, no fine-tuning bar', (
      tester,
    ) async {
      await pumpPanel(tester, 390);
      expect(find.text('Play'), findsOneWidget);
      expect(find.text('Guitar'), findsOneWidget);
      expect(find.text('Hands'), findsOneWidget);
      expect(find.text('Fine tuning'), findsNothing);
      // Only the Play tab's controls are drawn.
      expect(find.text('Palm mute'), findsOneWidget);
      expect(find.text('Ghosts'), findsNothing);

      await tester.tap(find.text('Hands'));
      await tester.pump();
      expect(find.text('Ghosts'), findsOneWidget);
      expect(find.text('Palm mute'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a lone knob sits left of its selector or its sentence', (
      tester,
    ) async {
      const yaml = '''
spec: "1.0"
id: "com.example.lone_knob"
name: "Lone knob"
version: "1.0.0"
type: effect
parameters:
  - {id: feedback, paramId: 0, name: "Feedback", min: 0.0, max: 100.0, default: 0.0, unit: "%"}
  - {id: harmonic, paramId: 1, name: "Harmonic", type: selector, min: 0.0, max: 3.0, default: 0.0, options: ["Root", "Octave", "Oct+5th", "2 Oct"]}
  - {id: position, paramId: 2, name: "Position", min: 0.0, max: 100.0, default: 30.0, unit: "%"}
  - {id: auto, paramId: 3, name: "Auto", type: toggle, min: 0.0, max: 1.0, default: 0.0}
ui:
  layout: panel
  groups:
    - label: "Feedback"
      blocks:
        - label: "Howl"
          controls:
            - param: feedback
            - param: harmonic
        - label: "Hand"
          captions:
            - text: "Where the hand is."
          controls:
            - param: position
            - param: auto
              caption: "Squeaks on its own."
''';
      plugin = GFDescriptorPlugin(GFDescriptorLoader.parse(yaml)!);
      await pumpPanel(tester, 360);
      Offset at(String text) => tester.getCenter(find.text(text));
      // Feedback's knob on the left, the Harmonic selector on its right.
      expect(at('Root').dx, greaterThan(at('Feedback').dx + 40));
      expect(at('Root').dy, closeTo(at('Feedback').dy, 60));
      // Position's sentence beside it, the pad with its own sentence below.
      expect(at('Where the hand is.').dx, greaterThan(at('Position').dx));
      expect(at('Squeaks on its own.').dy, greaterThan(at('Position').dy));
      expect(tester.takeException(), isNull);
    });

    testWidgets('four knobs share one row, three pads share one row', (
      tester,
    ) async {
      await pumpPanel(tester, 390);
      final knobTops = {
        for (final e in find.byType(RotaryKnob).evaluate())
          tester.getTopLeft(find.byWidget(e.widget)).dy,
      };
      expect(knobTops, hasLength(1));
      final padTops = {
        for (final e in find.byType(GFPadToggle).evaluate())
          tester.getTopLeft(find.byWidget(e.widget)).dy,
      };
      expect(padTops, hasLength(1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('the tab is kept across rebuilds of the slot', (tester) async {
      await pumpPanel(tester, 390);
      await tester.tap(find.text('Guitar'));
      await tester.pump();
      // The rack rebuilds a slot from scratch as it scrolls.
      await tester.pumpWidget(const SizedBox());
      await pumpPanel(tester, 390);
      expect(find.text('Electric'), findsOneWidget);
    });
  });

  group('translation', () {
    testWidgets('the host translates the panel\'s own texts and captions', (
      tester,
    ) async {
      String resolve(GFLabelKind kind, String key, String fallback) => switch ((
        kind,
        key,
      )) {
        (GFLabelKind.panel, 'fine_tuning') => 'Réglages fins',
        (GFLabelKind.caption, 'guitar.0.0') => 'Pas d\'enregistrements.',
        (GFLabelKind.caption, 'slide_auto') => 'La main couine.',
        (GFLabelKind.zeroLabel, 'ghosts') => 'Désactivé',
        (GFLabelKind.block, 'guitar.1') => 'Caisse',
        (GFLabelKind.option, 'hd.1') => 'Enregistrées',
        _ => fallback,
      };
      await pumpPanel(tester, 900, labelResolver: resolve);
      await openFineTuning(tester, 'Réglages fins');
      expect(find.text('Réglages fins'), findsOneWidget);
      expect(find.text('Pas d\'enregistrements.'), findsOneWidget);
      expect(find.text('La main couine.'), findsOneWidget);
      expect(find.text('Désactivé'), findsOneWidget);
      expect(find.text('Enregistrées'), findsOneWidget);

      await tester.tap(find.text('Folk'));
      await tester.pump();
      expect(find.text('Caisse'), findsOneWidget);
    });
  });
}
