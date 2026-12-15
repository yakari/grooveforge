// A MIDI FX descriptor that locks its notes to a scale, for tests.
//
// No bundled MIDI FX has a Scale Lock any more: their notes go back to a
// keyboard that keeps them in its own scale. A `.gfpd` module a user writes
// can still bind a node's `snapToScale`, so the host keeps finding the scale
// for it. This module is that case: Chord Expand's node with its lock bound.

/// Plugin id of [kLockedChordGfpd].
const kLockedChordId = 'com.test.locked_chord';

/// A chord expander whose added notes snap to the scale of the keyboard it
/// plays for. `chord_type` 0 is major, 0.1 minor; `snap_to_scale` is on.
const kLockedChordGfpd = '''
spec: "1.0"
id: "$kLockedChordId"
name: "Locked Chord"
version: "1.0.0"
type: midi_fx
parameters:
  - id: chord_type
    paramId: 0
    name: "Chord"
    min: 0
    max: 10
    default: 0
  - id: snap_to_scale
    paramId: 1
    name: "Scale Lock"
    min: 0
    max: 1
    default: 1
midi_nodes:
  - id: chordexp
    type: chord_expand
    params:
      chordType:   { param: chord_type }
      snapToScale: { param: snap_to_scale }
''';
