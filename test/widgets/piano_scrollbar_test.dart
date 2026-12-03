// Tests for the scroll bar under the on-screen keyboard.
//
// Playing low on the keys used to brush the old scroll bar, whose whole
// track was a scrollable surface: a tap jumped the keyboard and a swipe
// flung it away. The bar now only moves when its thumb is dragged, sits
// below a gap, and the keyboard remembers where it was left when the rack
// scrolls it out of view and back.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:grooveforge/models/keyboard_display_config.dart';
import 'package:grooveforge/widgets/virtual_piano.dart';

void main() {
  /// Pumps a 22-white-key piano, or an empty box when [show] is false (to
  /// unmount it the way the lazy rack list does off screen).
  Future<void> pumpPiano(
    WidgetTester tester, {
    String? memoryKey,
    bool show = true,
    Set<int>? noteLog,
  }) async {
    tester.view.physicalSize = const Size(1000, 400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            height: 300,
            child: show
                ? VirtualPiano(
                    activeNotes: const {},
                    scrollMemoryKey: memoryKey,
                    onNotePressed: (note, _) => noteLog?.add(note),
                  )
                : const SizedBox.shrink(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  /// The horizontal scroll offset of the key strip.
  double keyOffset(WidgetTester tester) {
    final scrollable = tester.state<ScrollableState>(
      find.descendant(
        of: find.byType(VirtualPiano),
        matching: find.byType(Scrollable),
      ).first,
    );
    return scrollable.position.pixels;
  }

  /// A point on the scroll bar, [fraction] of the way across.
  Offset onBar(WidgetTester tester, double fraction) {
    final rect = tester.getRect(find.byType(VirtualPiano));
    return Offset(rect.left + rect.width * fraction, rect.bottom - 16);
  }

  testWidgets('tapping the track away from the thumb does not scroll',
      (tester) async {
    await pumpPiano(tester);
    final before = keyOffset(tester);

    // The keyboard starts centred on middle C, so both ends of the track
    // are clear of the thumb.
    await tester.tapAt(onBar(tester, 0.02));
    await tester.tapAt(onBar(tester, 0.98));
    await tester.pumpAndSettle();

    expect(keyOffset(tester), before);
  });

  testWidgets('a swipe that starts on the track does not scroll',
      (tester) async {
    await pumpPiano(tester);
    final before = keyOffset(tester);

    await tester.dragFrom(onBar(tester, 0.98), const Offset(-300, 0));
    await tester.pumpAndSettle();

    expect(keyOffset(tester), before);
  });

  testWidgets('dragging the thumb scrolls the keys, with no fling',
      (tester) async {
    await pumpPiano(tester);
    final before = keyOffset(tester);

    // Middle C sits a little left of the middle of an 88-key range; the
    // thumb is wide enough at 22 keys to cover the track's centre.
    await tester.flingFrom(onBar(tester, 0.4), const Offset(100, 0), 3000);
    await tester.pump();
    final afterDrag = keyOffset(tester);
    await tester.pumpAndSettle();

    expect(afterDrag, greaterThan(before));
    expect(keyOffset(tester), afterDrag, reason: 'no coasting after release');
  });

  testWidgets('a touch in the gap under the keys plays no note',
      (tester) async {
    final notes = <int>{};
    await pumpPiano(tester, noteLog: notes);
    final rect = tester.getRect(find.byType(VirtualPiano));

    // The default gap is the 16 px just above the 32 px bar.
    await tester.tapAt(Offset(rect.left + 8, rect.bottom - 32 - 8));

    expect(notes, isEmpty);
  });

  testWidgets('the keyboard keeps its place after leaving the screen',
      (tester) async {
    await pumpPiano(tester, memoryKey: 'slot-memory-test');
    await tester.dragFrom(onBar(tester, 0.4), const Offset(150, 0));
    await tester.pumpAndSettle();
    final scrolled = keyOffset(tester);

    await pumpPiano(tester, memoryKey: 'slot-memory-test', show: false);
    await pumpPiano(tester, memoryKey: 'slot-memory-test');

    expect(keyOffset(tester), scrolled);
  });

  group('KeyboardDisplayConfig.scrollbarGap', () {
    test('round-trips through JSON', () {
      const cfg = KeyboardDisplayConfig(scrollbarGap: ScrollbarGapOption.large);
      final back = KeyboardDisplayConfig.fromJson(cfg.toJson());
      expect(back.scrollbarGap, ScrollbarGapOption.large);
      expect(back.isDefault, isFalse);
    });

    test('older projects without the field get the normal gap', () {
      final cfg = KeyboardDisplayConfig.fromJson(
        const {'keyHeightOption': 'normal'},
      );
      expect(cfg.scrollbarGap, ScrollbarGapOption.normal);
      expect(cfg.isDefault, isTrue);
    });
  });
}
