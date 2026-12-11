// A knob or fader inside the rack's scrolling list must take a vertical
// drag for itself: before the claim, the list's scroll won every drag with
// the slightest vertical component and the knob could not be turned.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';

void main() {
  /// A tall list with [control] near the top, so the list can scroll.
  Widget host(ScrollController scroll, Widget control) => MaterialApp(
        home: Scaffold(
          body: ListView(
            controller: scroll,
            children: [
              const SizedBox(height: 40),
              Center(child: control),
              const SizedBox(height: 3000),
            ],
          ),
        ),
      );

  testWidgets('a vertical drag on a knob turns it and leaves the list still',
      (tester) async {
    final scroll = ScrollController();
    double value = 0.5;
    await tester.pumpWidget(host(
      scroll,
      StatefulBuilder(
        builder: (context, setState) => RotaryKnob(
          key: const ValueKey('knob'),
          value: value,
          label: 'Gain',
          zoomOnDrag: false,
          onChanged: (v) => setState(() => value = v),
        ),
      ),
    ));

    // Upward drag, the way a knob is turned up.
    await tester.drag(find.byKey(const ValueKey('knob')), const Offset(0, -40));
    await tester.pumpAndSettle();

    expect(value, greaterThan(0.5), reason: 'the knob turned');
    expect(scroll.offset, 0, reason: 'the list did not scroll');
  });

  testWidgets('a drag elsewhere still scrolls the list', (tester) async {
    final scroll = ScrollController();
    await tester.pumpWidget(host(
      scroll,
      RotaryKnob(value: 0.5, label: 'Gain', zoomOnDrag: false, onChanged: (_) {}),
    ));

    await tester.dragFrom(const Offset(20, 300), const Offset(0, -120));
    await tester.pumpAndSettle();

    expect(scroll.offset, greaterThan(0));
  });

  testWidgets('a disabled knob lets the list scroll through it',
      (tester) async {
    final scroll = ScrollController();
    await tester.pumpWidget(host(
      scroll,
      RotaryKnob(
        key: const ValueKey('knob'),
        value: 0.5,
        label: 'Gain',
        enabled: false,
        onChanged: (_) {},
      ),
    ));

    await tester.drag(find.byKey(const ValueKey('knob')), const Offset(0, -120));
    await tester.pumpAndSettle();

    expect(scroll.offset, greaterThan(0));
  });
}
