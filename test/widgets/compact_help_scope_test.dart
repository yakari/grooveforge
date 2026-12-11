// Compact mode gathers a module's explanations into one "?" in its header:
// the sentences and the pads' captions take no line in the panel, and the
// header's button opens them all in one dialog.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';

/// A module-like tree: a header with the scope's "?", a sentence and a
/// captioned pad, in compact mode when [compact].
Widget _module({required bool compact}) {
  return MaterialApp(
    home: Scaffold(
      body: GFCompact(
        compact: compact,
        child: GFHelpScope(
          child: Column(
            children: [
              const GFHelpScopeButton(tooltip: 'Help'),
              const GFHelpText('Sentence one.'),
              GFPadToggle(
                value: false,
                label: 'Lock',
                caption: 'Pad caption.',
                onChanged: (_) {},
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('standard look: the sentences show, no "?"', (tester) async {
    await tester.pumpWidget(_module(compact: false));
    await tester.pump();
    expect(find.text('Sentence one.'), findsOneWidget);
    expect(find.text('Pad caption.'), findsOneWidget);
    expect(find.byType(GFHelpButton), findsNothing);
  });

  testWidgets('compact: one "?" opens every sentence', (tester) async {
    await tester.pumpWidget(_module(compact: true));
    await tester.pump();
    expect(find.text('Sentence one.'), findsNothing);
    expect(find.text('Pad caption.'), findsNothing);
    expect(find.byType(GFHelpButton), findsOneWidget,
        reason: 'only the header carries a "?"');

    await tester.tap(find.byType(GFHelpButton));
    await tester.pumpAndSettle();
    expect(find.textContaining('Sentence one.'), findsOneWidget);
    expect(find.textContaining('Pad caption.'), findsOneWidget);
    expect(find.textContaining('Lock'), findsWidgets,
        reason: 'the pad names its caption');
  });

  testWidgets('switching back to standard empties the "?"', (tester) async {
    await tester.pumpWidget(_module(compact: true));
    await tester.pump();
    await tester.pumpWidget(_module(compact: false));
    await tester.pump();
    await tester.pump();
    expect(find.byType(GFHelpButton), findsNothing);
    expect(find.text('Sentence one.'), findsOneWidget);
  });

  testWidgets('the dialog heads each card and block with its name',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: GFCompact(
          compact: true,
          child: GFHelpScope(
            child: Column(
              children: [
                GFHelpScopeButton(),
                GFHelpSection(
                  title: 'Noises',
                  child: GFHelpSubsection(
                    title: 'Volumes',
                    child: GFHelpText('The volume of each noise.'),
                  ),
                ),
                GFHelpSection(
                  title: 'Feedback',
                  child: GFHelpText('Howl when held.'),
                ),
              ],
            ),
          ),
        ),
      ),
    ));
    await tester.pump();
    await tester.tap(find.byType(GFHelpButton));
    await tester.pumpAndSettle();
    final noises = tester.getRect(find.text('Noises'));
    final volumes = tester.getRect(find.text('Volumes'));
    final feedback = tester.getRect(find.text('Feedback'));
    expect(noises.top, lessThan(volumes.top));
    expect(volumes.top, lessThan(feedback.top));
    expect(find.textContaining('Howl when held.'), findsOneWidget);
  });
}
