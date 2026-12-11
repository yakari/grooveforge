// Tests for the `panel` layout keys of a `.gfpd`: zones, blocks, captions,
// conditions that hide a block or a control, locks, control-level options,
// controls whose widget follows their parameter, and the `center` /
// `zeroLabel` parameter keys.
//
// The descriptor below follows the Riff redesign (see
// docs/local/MODULE_UI_REDESIGN.md): it is the case the format was designed
// on, trimmed to what each test needs.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';

const _panelYaml = '''
spec: "1.0"
id: "com.example.guitar"
name: "Guitar"
version: "1.0.0"
type: instrument
parameters:
  - id: palm_mute
    paramId: 0
    name: "Palm mute"
    min: 0.0
    max: 100.0
    default: 0.0
  - id: legato
    paramId: 1
    name: "Legato"
    type: toggle
    min: 0.0
    max: 1.0
    default: 0.0
  - id: guitar
    paramId: 2
    name: "Guitar"
    type: selector
    min: 0.0
    max: 2.0
    default: 0.0
    options: ["Electric", "Folk", "Classical"]
  - id: hd
    paramId: 3
    name: "HD"
    type: toggle
    min: 0.0
    max: 1.0
    default: 0.0
  - id: body
    paramId: 4
    name: "Body"
    min: 0.0
    max: 100.0
    default: 60.0
  - id: level
    paramId: 5
    name: "Level"
    min: -24.0
    max: 12.0
    default: 0.0
    unit: "dB"
    center: 0.0
  - id: ghost_velocity
    paramId: 6
    name: "Ghost note velocity"
    min: 0.0
    max: 127.0
    default: 0.0
    zeroLabel: {en: "Off", fr: "Désactivé"}
ui:
  layout: panel
  groups:
    - label: {en: "Play", fr: "Jouer"}
      caption: "What you play."
      controls:
        - param: palm_mute
        - param: legato
        - param: level
          type: knob
    - label: "Guitar"
      blocks:
        - controls:
            - param: guitar
            - param: hd
              type: selector
              label: {en: "Strings", fr: "Cordes"}
              options: [{en: "Simulated", fr: "Simulées"}, {en: "Recorded", fr: "Enregistrées"}]
              lockedWhen:
                when: {param: guitar, atMost: 0}
                value: 0
          captions:
            - when: {param: guitar, atMost: 0}
              text: "The electric guitar has no recordings."
            - when: {param: hd, atLeast: 1}
              text: {en: "Recorded notes.", fr: "Des notes enregistrées."}
            - text: "Simulated strings."
        - label: "Body"
          below: 0
          knobsPerRow: 2
          visibleWhen:
            - {param: guitar, atLeast: 1}
            - {param: hd, atMost: 0}
          controls:
            - param: body
    - label: "Hands"
      zone: fine
      blocks:
        - label: "Fretting hand"
          below: true
          controls:
            - param: ghost_velocity
              caption: {en: "Softer notes become dead notes.", fr: "Les notes plus douces sont étouffées."}
              visibleWhen: {param: legato, atMost: 0}
''';

/// Raw values for the conditions, by parameter id; ids absent from [values]
/// read as "no such parameter".
GFRawValueOf _values(Map<String, double> values) => (id) => values[id];

void main() {
  late GFPluginDescriptor d;
  setUp(() => d = GFDescriptorLoader.parse(_panelYaml)!);

  group('layout and zones', () {
    test('`layout: panel` is read', () {
      expect(d.uiLayout, GFUiLayout.panel);
    });

    test('groups sit up front unless they say `zone: fine`', () {
      expect(d.groups.map((g) => g.zone), [
        GFPanelZone.front,
        GFPanelZone.front,
        GFPanelZone.fine,
      ]);
    });
  });

  group('blocks', () {
    test('a group with `controls:` is one block without a subtitle', () {
      final play = d.groups[0];
      expect(
        play.blocks,
        hasLength(1),
        reason: 'its group caption needs a block to live in',
      );
      final block = play.effectiveBlocks.single;
      expect(block.label, isNull);
      expect(block.controls.map((c) => c.paramId), [
        'palm_mute',
        'legato',
        'level',
      ]);
      expect(block.captionFor(_values({}))!.text, 'What you play.');
    });

    test('`blocks:` splits a group, and its controls stay listed flat', () {
      final guitar = d.groups[1];
      expect(guitar.effectiveBlocks, hasLength(2));
      expect(guitar.effectiveBlocks[0].label, isNull);
      expect(guitar.effectiveBlocks[1].label, 'Body');
      // Layouts that know nothing of blocks still draw every control.
      expect(guitar.controls.map((c) => c.paramId), ['guitar', 'hd', 'body']);
    });

    test('`below` names the previous block or a numbered one', () {
      final first = d.groups[1].effectiveBlocks[0];
      final body = d.groups[1].effectiveBlocks[1];
      final hand = d.groups[2].effectiveBlocks.single;
      expect(first.below, isFalse);
      expect(body.below, isTrue);
      expect(body.belowBlock, 0);
      expect(hand.below, isTrue);
      expect(hand.belowBlock, isNull, reason: 'the previous block');
    });

    test('`knobsPerRow` is read, and absent means no limit', () {
      expect(d.groups[1].effectiveBlocks[1].knobsPerRow, 2);
      expect(d.groups[1].effectiveBlocks[0].knobsPerRow, isNull);
    });

    test('block subtitles take language maps', () {
      expect(d.groups[2].effectiveBlocks.single.labelIn('fr'), 'Fretting hand');
      expect(d.groups[0].labelIn('fr'), 'Jouer');
    });
  });

  group('control types', () {
    test('a control without `type:` follows its parameter', () {
      final play = d.groups[0].controls;
      expect(play[0].type, GFControlType.knob, reason: 'float parameter');
      expect(play[1].type, GFControlType.toggle, reason: 'toggle parameter');
      final guitar = d.groups[1].controls;
      expect(
        guitar[0].type,
        GFControlType.selector,
        reason: 'selector parameter',
      );
    });

    test('an explicit `type:` still wins', () {
      expect(d.groups[0].controls[2].type, GFControlType.knob);
      expect(
        d.groups[1].controls[1].type,
        GFControlType.selector,
        reason: 'a toggle shown as two modes',
      );
    });

    test('a control can carry options of its own, in several languages', () {
      final strings = d.groups[1].controls[1];
      expect(strings.options, ['Simulated', 'Recorded']);
      expect(strings.optionsIn('fr'), ['Simulées', 'Enregistrées']);
      expect(strings.labelIn('fr'), 'Cordes');
      expect(
        d.groups[1].controls[0].options,
        isEmpty,
        reason: 'no options of its own: the parameter\'s apply',
      );
    });

    test('a control caption is read', () {
      final ghosts = d.groups[2].controls.single;
      expect(ghosts.caption, 'Softer notes become dead notes.');
      expect(ghosts.captionIn('fr'), 'Les notes plus douces sont étouffées.');
      expect(d.groups[0].controls[0].caption, isNull);
    });
  });

  group('visibility', () {
    late GFDescriptorBlock body;
    setUp(() => body = d.groups[1].effectiveBlocks[1]);

    test('the body shows on an acoustic guitar with simulated strings', () {
      expect(body.isVisible(_values({'guitar': 1, 'hd': 0})), isTrue);
      expect(body.isVisible(_values({'guitar': 2, 'hd': 0})), isTrue);
    });

    test('every range must hold: electric, or recorded strings, hide it', () {
      expect(body.isVisible(_values({'guitar': 0, 'hd': 0})), isFalse);
      expect(body.isVisible(_values({'guitar': 1, 'hd': 1})), isFalse);
    });

    test('a single range may be written without the list', () {
      final ghosts = d.groups[2].controls.single;
      expect(ghosts.isVisible(_values({'legato': 0})), isTrue);
      expect(ghosts.isVisible(_values({'legato': 1})), isFalse);
    });

    test('a parameter the plugin lacks never hides anything', () {
      expect(body.isVisible(_values({})), isTrue);
    });

    test('blocks and controls without a condition always show', () {
      expect(d.groups[1].effectiveBlocks[0].isVisible(_values({})), isTrue);
      expect(d.groups[0].controls[0].isVisible(_values({})), isTrue);
    });
  });

  group('captions', () {
    late GFDescriptorBlock strings;
    setUp(() => strings = d.groups[1].effectiveBlocks[0]);

    String? captionFor(Map<String, double> values) =>
        strings.captionFor(_values(values))?.text;

    test('the first caption that applies wins', () {
      expect(
        captionFor({'guitar': 0, 'hd': 1}),
        'The electric guitar has no recordings.',
      );
      expect(captionFor({'guitar': 1, 'hd': 1}), 'Recorded notes.');
    });

    test('a caption without `when` is the fallback', () {
      expect(captionFor({'guitar': 2, 'hd': 0}), 'Simulated strings.');
    });

    test('captions take language maps', () {
      final caption = strings.captionFor(_values({'guitar': 1, 'hd': 1}))!;
      expect(caption.textIn('fr'), 'Des notes enregistrées.');
    });

    test('a block without captions has none', () {
      expect(d.groups[1].effectiveBlocks[1].captionFor(_values({})), isNull);
    });
  });

  group('locks', () {
    late GFDescriptorControl strings;
    setUp(() => strings = d.groups[1].controls[1]);

    test('the strings lock on Simulated on the electric guitar', () {
      expect(strings.lockedValue(_values({'guitar': 0})), 0);
    });

    test('and are free on the acoustic ones', () {
      expect(strings.lockedValue(_values({'guitar': 1})), isNull);
      expect(strings.lockedValue(_values({'guitar': 2})), isNull);
    });

    test('a control without `lockedWhen` is never locked', () {
      expect(
        d.groups[1].controls[0].lockedValue(_values({'guitar': 0})),
        isNull,
      );
    });
  });

  group('parameter display', () {
    test('`center` is read, and absent means none', () {
      expect(d.paramById('level')!.center, 0.0);
      expect(d.paramById('body')!.center, isNull);
    });

    test('`zeroLabel` is read in several languages', () {
      final ghosts = d.paramById('ghost_velocity')!;
      expect(ghosts.zeroLabel, 'Off');
      expect(ghosts.zeroLabelIn('fr'), 'Désactivé');
      expect(d.paramById('body')!.zeroLabelIn('fr'), isNull);
    });
  });

  group('malformed keys fall back to "always" and "never"', () {
    const yaml = '''
spec: "1.0"
id: "com.example.broken"
name: "Broken"
version: "1.0.0"
type: effect
parameters:
  - id: a
    paramId: 0
    name: "A"
    min: 0.0
    max: 1.0
    default: 0.0
ui:
  layout: panel
  groups:
    - label: "Main"
      zone: sideways
      blocks:
        - visibleWhen: [{atLeast: 1}, "nonsense"]
          controls:
            - param: a
              lockedWhen: {when: {param: a, atLeast: 0}}
            - param: a
              lockedWhen: {value: 1}
      captions:
        - when: {param: a}
''';

    late GFPluginDescriptor broken;
    setUp(() => broken = GFDescriptorLoader.parse(yaml)!);

    test('an unknown zone is the front panel', () {
      expect(broken.groups.single.zone, GFPanelZone.front);
    });

    test('a condition with no usable range always holds', () {
      final block = broken.groups.single.effectiveBlocks.single;
      expect(block.visibleWhen, isNull);
      expect(block.isVisible(_values({'a': 0})), isTrue);
    });

    test('a lock missing its value or its condition never locks', () {
      final controls = broken.groups.single.controls;
      expect(controls[0].lockedWhen, isNull);
      expect(controls[1].lockedWhen, isNull);
    });
  });

  group('bundled descriptors', () {
    // Read from disk rather than rootBundle, which hangs the second test of
    // a file.
    final files =
        Directory('assets/plugins')
            .listSync()
            .whereType<File>()
            .where((f) => f.path.endsWith('.gfpd'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));

    test('are all found', () {
      expect(files, isNotEmpty);
    });

    for (final file in files) {
      final name = file.uri.pathSegments.last;
      test('$name parses exactly as before the panel keys', () {
        final descriptor = GFDescriptorLoader.parse(file.readAsStringSync());
        expect(descriptor, isNotNull);
        // A descriptor moved to the panel layout uses the new keys on
        // purpose (Riff first); the others must not have changed.
        if (descriptor!.uiLayout == GFUiLayout.panel) return;
        for (final group in descriptor.groups) {
          expect(group.zone, GFPanelZone.front);
          expect(
            group.blocks,
            isEmpty,
            reason: '${group.label}: no blocks declared',
          );
          final implicit = group.effectiveBlocks.single;
          expect(implicit.controls, same(group.controls));
          expect(implicit.label, isNull);
          expect(implicit.captions, isEmpty);
          for (final control in group.controls) {
            expect(control.options, isEmpty);
            expect(control.caption, isNull);
            expect(control.visibleWhen, isNull);
            expect(control.lockedWhen, isNull);
          }
        }
        for (final param in descriptor.parameters) {
          expect(param.center, isNull);
          expect(param.zeroLabel, isNull);
        }
      });
    }
  });
}
