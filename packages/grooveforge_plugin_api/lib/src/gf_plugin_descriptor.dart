import 'gf_localized_text.dart';
import 'gf_panel_layout.dart';
import 'gf_plugin_type.dart';

// ─────────────────────────────────────────────────────────────
//  Enums
// ─────────────────────────────────────────────────────────────

/// Visual type of a parameter control in the generated plugin UI.
enum GFControlType {
  /// Rotary knob (maps to RotaryKnob).
  knob,

  /// Vertical or horizontal fader (maps to GFSlider).
  slider,

  /// Stereo VU meter that monitors a DSP node output port.
  vumeter,

  /// Illuminated LED toggle (on/off boolean parameter).
  toggle,

  /// Segmented multi-option selector (enum/discrete parameter).
  selector,

  /// Momentary push button that triggers a named action.
  button,

  /// Horizontal semitone track for a musical interval, with step buttons
  /// either side (maps to GFIntervalBar).
  ///
  /// A knob is the wrong instrument for an interval: the value is a small
  /// integer the player picks deliberately, not a continuous amount they
  /// dial in by ear, and a knob shows neither which one is set nor how it
  /// sits against the others. The bar puts every voice on the same ruler,
  /// so four of them stacked read as the shape of the chord.
  interval,
}

/// Size hint for generated controls.
enum GFControlSize { small, medium, large }

/// Layout strategy for the auto-generated plugin UI panel.
enum GFUiLayout {
  /// All controls in a single horizontal row (compact rack view).
  row,

  /// Controls arranged in a grid (more parameters / wider panels).
  grid,

  /// One horizontal lane per group, lanes stacked vertically, each labelled
  /// at its left edge.
  ///
  /// Use when the groups are parallel instances of the same thing — the
  /// voices of a harmonizer, the bands of an EQ — rather than different
  /// sections of one machine. Reading down the lanes then reads down the
  /// list of voices, and every control belonging to a voice sits in that
  /// voice's own lane instead of in a column shared with its siblings.
  lanes,

  /// A front panel plus a collapsible fine-tuning panel, each made of cards
  /// (the groups, see [GFDescriptorControlGroup.zone]) split into blocks
  /// ([GFDescriptorControlGroup.blocks]).
  ///
  /// Wide screens lay a card's blocks side by side; phones show one card
  /// per tab. Use for an instrument or effect whose groups are different
  /// sections of one machine — the picking hand, the guitar, the noises —
  /// rather than parallel voices, which [lanes] suits better.
  panel,
}

// ─────────────────────────────────────────────────────────────
//  Parameter descriptor
// ─────────────────────────────────────────────────────────────

/// Type of a descriptor parameter value.
enum GFDescriptorParamType {
  /// Continuous float in [min, max] — shown as knob or slider.
  float,

  /// Boolean (0.0 = off, 1.0 = on) — shown as toggle button.
  toggle,

  /// Discrete integer index into an [options] list — shown as selector.
  selector,
}

/// How a parameter's current value should be spelled out under its control.
///
/// A knob shows a position, not a number, which is fine for "how much
/// reverb" and useless for "which interval". Declaring a display style in
/// the `.gfpd` opts a parameter into a small readout beneath its label,
/// without turning every knob in every plugin into a numeric field.
enum GFParamDisplay {
  /// No readout — the knob shows its label only. The default.
  none,

  /// The raw value rounded to a whole number, e.g. a voice count.
  integer,

  /// A musical interval: the signed semitone count plus the interval's
  /// name, e.g. `+7 st · P5`. The name itself is supplied by the host so
  /// it can be localised; see `GFDescriptorPluginUI.valueFormatter`.
  interval,

  /// The raw value with its unit, e.g. `120 ms` or `80 %` — for knobs whose
  /// setting only means something as a number, like a retune time.
  value,

  /// A MIDI note number named as a note, e.g. `C4` (or `Do3` in solfège)
  /// for 60: a key range reads as the keys, not as numbers. The name is
  /// supplied by the host, which knows the player's notation.
  note,
}

/// A single automatable parameter declared in a `.gfpd` file.
///
/// The [id] is the string key used inside the descriptor (e.g. `"room_size"`).
/// The [paramId] is the integer index used by [GFPlugin.getParameter] /
/// [GFPlugin.setParameter] and stored in the `.gf` project file.
class GFDescriptorParameter {
  /// Internal string key — used in graph `params` bindings and UI `param` refs.
  final String id;

  /// Integer index for [GFPlugin.getParameter] / [GFPlugin.setParameter].
  final int paramId;

  /// Human-readable name shown in the generated UI.
  ///
  /// When the `.gfpd` gives the name in several languages this holds the
  /// default one (see [GFLocalizedText.defaultText]); use [nameIn] to show it
  /// in the player's language.
  final String name;

  /// The name in every language the `.gfpd` provides, or null when it was
  /// written as a plain string.
  final GFLocalizedText? localizedName;

  /// Minimum raw (un-normalised) value. Used for UI range display.
  final double min;

  /// Maximum raw (un-normalised) value.
  final double max;

  /// Default raw value. Must lie within [[min], [max]].
  final double defaultValue;

  /// Optional unit label (e.g. `"Hz"`, `"ms"`, `"dB"`, `"%"`).
  final String unit;

  /// How the parameter is edited in the UI.
  final GFDescriptorParamType type;

  /// Non-empty only when [type] is [GFDescriptorParamType.selector].
  /// Each string is a display label for one discrete value.
  final List<String> options;

  /// The [options] in every language the `.gfpd` provides, one entry per
  /// option, or null when every option was written as a plain string. An
  /// option written as a plain string inside a mixed list appears here with
  /// its text under `en`.
  final List<GFLocalizedText>? localizedOptions;

  /// Whether the generated UI prints the current value under the control,
  /// and in what form. Declared in the `.gfpd` as `display: integer` or
  /// `display: interval` or `display: value`; absent means
  /// [GFParamDisplay.none].
  final GFParamDisplay display;

  /// The raw value a knob's arc starts from, or null to start at [min].
  ///
  /// For a parameter with a natural middle: an output level from −24 to
  /// +12 dB reads best as an arc growing either way from 0 dB, not from
  /// −24 dB.
  final double? center;

  /// The word shown instead of the number when the value is [min] and that
  /// value means "off", e.g. `Off` for a ghost-note velocity threshold of 0.
  /// Null for none.
  final String? zeroLabel;

  /// [zeroLabel] in every language the `.gfpd` provides, or null.
  final GFLocalizedText? localizedZeroLabel;

  const GFDescriptorParameter({
    required this.id,
    required this.paramId,
    required this.name,
    required this.min,
    required this.max,
    required this.defaultValue,
    this.unit = '',
    this.type = GFDescriptorParamType.float,
    this.options = const [],
    this.display = GFParamDisplay.none,
    this.localizedName,
    this.localizedOptions,
    this.center,
    this.zeroLabel,
    this.localizedZeroLabel,
  });

  /// [name] in [languageCode], falling back to the default text.
  String nameIn(String languageCode) =>
      localizedName?.resolve(languageCode) ?? name;

  /// [zeroLabel] in [languageCode], or null when the parameter has none.
  String? zeroLabelIn(String languageCode) =>
      localizedZeroLabel?.resolve(languageCode) ?? zeroLabel;

  /// [options] in [languageCode], falling back to the default text.
  List<String> optionsIn(String languageCode) {
    final localized = localizedOptions;
    if (localized == null || localized.length != options.length) {
      return options;
    }
    return [for (final o in localized) o.resolve(languageCode)];
  }
}

// ─────────────────────────────────────────────────────────────
//  DSP graph descriptor
// ─────────────────────────────────────────────────────────────

/// A binding that ties a DSP node's internal parameter to a value source.
///
/// Use [GFParamRefBinding] to link a node param to a plugin parameter (UI
/// controlled). Use [GFConstantBinding] for fixed values that never change.
sealed class GFNodeParamBinding {
  const GFNodeParamBinding();
}

/// Binds a DSP node parameter to a plugin parameter identified by [paramId].
///
/// When the user moves a knob or slider, the engine calls
/// [GFDspNode.setParam] on the node with the new normalised value.
class GFParamRefBinding extends GFNodeParamBinding {
  /// The [GFDescriptorParameter.id] of the plugin parameter to follow.
  final String paramId;
  const GFParamRefBinding(this.paramId);
}

/// Binds a DSP node parameter to a constant value baked at load time.
class GFConstantBinding extends GFNodeParamBinding {
  /// Normalised value in [0.0, 1.0].
  final double value;
  const GFConstantBinding(this.value);
}

/// A single node in the `.gfpd` DSP graph.
///
/// [type] names a built-in DSP algorithm (e.g. `"freeverb"`, `"wah_filter"`,
/// `"delay"`). The node library is registered in [GFDspNodeRegistry].
/// [params] maps node-internal parameter names (e.g. `"roomSize"`) to their
/// value sources ([GFParamRefBinding] or [GFConstantBinding]).
class GFDescriptorNode {
  /// Unique identifier within the graph (e.g. `"reverb"`, `"lfo1"`).
  final String id;

  /// Built-in node type key (e.g. `"freeverb"`, `"wet_dry"`, `"gain"`).
  final String type;

  /// Parameter bindings: node_param_name → binding.
  final Map<String, GFNodeParamBinding> params;

  const GFDescriptorNode({
    required this.id,
    required this.type,
    this.params = const {},
  });
}

/// A directed audio connection between two ports in the DSP graph.
///
/// Audio flows from [fromNode].[fromPort] to [toNode].[toPort].
/// Port names are node-specific (e.g. `"out"`, `"in"`, `"sidechain"`).
class GFDescriptorConnection {
  final String fromNode;

  /// Output port name on [fromNode] (most nodes use `"out"`).
  final String fromPort;

  final String toNode;

  /// Input port name on [toNode] (most nodes use `"in"`).
  final String toPort;

  const GFDescriptorConnection({
    required this.fromNode,
    required this.fromPort,
    required this.toNode,
    required this.toPort,
  });
}

// ─────────────────────────────────────────────────────────────
//  MIDI graph descriptor
// ─────────────────────────────────────────────────────────────

/// A single node in the `.gfpd` MIDI processing chain.
///
/// Analogous to [GFDescriptorNode] for the audio graph. [type] names a
/// built-in MIDI algorithm (e.g. `"transpose"`, `"harmonize"`, `"gate"`).
/// The available types are registered in [GFMidiNodeRegistry].
///
/// [params] maps node-internal parameter names to their value sources.
/// Same binding rules as audio DSP nodes ([GFParamRefBinding] /
/// [GFConstantBinding]).
class GFDescriptorMidiNode {
  /// Unique identifier within the MIDI chain (e.g. `"harmonizer1"`).
  final String id;

  /// Built-in MIDI node type key (e.g. `"transpose"`, `"harmonize"`).
  final String type;

  /// Parameter bindings: node_param_name → binding.
  final Map<String, GFNodeParamBinding> params;

  const GFDescriptorMidiNode({
    required this.id,
    required this.type,
    this.params = const {},
  });
}

// ─────────────────────────────────────────────────────────────
//  UI descriptor
// ─────────────────────────────────────────────────────────────

/// One control in the auto-generated plugin UI panel.
class GFDescriptorControl {
  /// Which widget type to render.
  final GFControlType type;

  /// [GFDescriptorParameter.id] this control reads/writes.
  /// Null for [GFControlType.vumeter] and [GFControlType.button].
  final String? paramId;

  /// For [GFControlType.vumeter]: the [GFDescriptorNode.id] whose output
  /// amplitude this meter monitors.
  final String? sourceNodeId;

  /// Optional label override. If null, the parameter name is used.
  ///
  /// Holds the default text when the `.gfpd` gives the label in several
  /// languages; use [labelIn] for the player's language.
  final String? label;

  /// The label in every language the `.gfpd` provides, or null when it was
  /// written as a plain string or left out.
  final GFLocalizedText? localizedLabel;

  /// Size hint for the rendered widget.
  final GFControlSize size;

  /// For [GFControlType.button]: the action key to fire (e.g. `"reset"`).
  final String? action;

  /// Option labels of the control's own, overriding the parameter's.
  ///
  /// Lets an on/off parameter read as a choice between two modes: Riff's
  /// `hd` toggle shown as a selector with "Simulated" and "Recorded". Empty
  /// when the control uses the parameter's options.
  final List<String> options;

  /// [options] in every language the `.gfpd` provides, or null.
  final List<GFLocalizedText>? localizedOptions;

  /// One sentence explaining the control, or null.
  ///
  /// A toggle with a caption is drawn as a wide pad holding its label and
  /// its sentence, so the whole sentence is the touch target.
  final String? caption;

  /// [caption] in every language the `.gfpd` provides, or null.
  final GFLocalizedText? localizedCaption;

  /// When the control is shown, or null for always.
  final GFCondition? visibleWhen;

  /// When the control is locked, and on which value, or null if it never
  /// is (see [GFControlLock]).
  final GFControlLock? lockedWhen;

  const GFDescriptorControl({
    required this.type,
    this.paramId,
    this.sourceNodeId,
    this.label,
    this.size = GFControlSize.medium,
    this.action,
    this.localizedLabel,
    this.options = const [],
    this.localizedOptions,
    this.caption,
    this.localizedCaption,
    this.visibleWhen,
    this.lockedWhen,
  });

  /// [label] in [languageCode], falling back to the default text. Null when
  /// the control has no label of its own.
  String? labelIn(String languageCode) =>
      localizedLabel?.resolve(languageCode) ?? label;

  /// [options] in [languageCode], falling back to the default text. Empty
  /// when the control uses the parameter's options.
  List<String> optionsIn(String languageCode) {
    final localized = localizedOptions;
    if (localized == null || localized.length != options.length) {
      return options;
    }
    return [for (final o in localized) o.resolve(languageCode)];
  }

  /// [caption] in [languageCode], or null when the control has none.
  String? captionIn(String languageCode) =>
      localizedCaption?.resolve(languageCode) ?? caption;

  /// Whether the control is shown for the current parameter values.
  bool isVisible(GFRawValueOf rawValueOf) =>
      visibleWhen?.holds(rawValueOf) ?? true;

  /// The raw value the control is locked on for the current parameter
  /// values, or null when it can be changed.
  double? lockedValue(GFRawValueOf rawValueOf) {
    final lock = lockedWhen;
    if (lock == null || !lock.when.holds(rawValueOf)) return null;
    return lock.value;
  }
}

/// A named group of controls for the responsive plugin UI (Phase 10).
///
/// When a `.gfpd` file declares a `groups:` block, the generated UI renders
/// controls in labelled sections rather than a single flat list. On narrow
/// screens (< 600 px) each group becomes a collapsible [ExpansionTile]; on
/// wider screens all groups display simultaneously as labelled columns.
///
/// If no `groups:` block is present in the `.gfpd`, all controls fall into
/// one implicit un-labelled group and the layout degrades gracefully to the
/// previous flat behaviour.
class GFDescriptorControlGroup {
  /// Display label shown as the group heading (e.g. `"Reverb"`, `"Gate"`).
  ///
  /// Holds the default text when the `.gfpd` gives the label in several
  /// languages; use [labelIn] for the player's language.
  final String label;

  /// The label in every language the `.gfpd` provides, or null when it was
  /// written as a plain string.
  final GFLocalizedText? localizedLabel;

  /// Controls that belong to this group, in display order.
  final List<GFDescriptorControl> controls;

  /// Optional condition deciding whether this group is currently doing
  /// anything. When it evaluates false the group renders dimmed.
  ///
  /// A harmonizer set to two voices still shows four voice lanes, and
  /// without this the two silent ones look exactly as live as the two that
  /// are playing.
  final GFGroupActiveWhen? activeWhen;

  /// Which part of a [GFUiLayout.panel] the group's card sits in. Other
  /// layouts ignore it. Defaults to [GFPanelZone.front], so a descriptor
  /// that never mentions zones shows everything up front.
  final GFPanelZone zone;

  /// The group's blocks as the `.gfpd` declared them under `blocks:`, or
  /// empty when it used a plain `controls:` list. Read [effectiveBlocks]
  /// rather than this to lay the group out.
  final List<GFDescriptorBlock> blocks;

  const GFDescriptorControlGroup({
    required this.label,
    required this.controls,
    this.activeWhen,
    this.localizedLabel,
    this.zone = GFPanelZone.front,
    this.blocks = const [],
  });

  /// [label] in [languageCode], falling back to the default text.
  String labelIn(String languageCode) =>
      localizedLabel?.resolve(languageCode) ?? label;

  /// The blocks to lay out: [blocks], or the whole of [controls] as a
  /// single block without a subtitle when the group declared none.
  List<GFDescriptorBlock> get effectiveBlocks =>
      blocks.isNotEmpty ? blocks : [GFDescriptorBlock(controls: controls)];

  /// Whether this group is active given the plugin's current parameter
  /// values. [rawValueOf] returns a parameter's raw (un-normalised) value by
  /// id, or null when the descriptor has no such parameter.
  ///
  /// Groups with no condition are always active.
  bool isActive(GFRawValueOf rawValueOf) =>
      activeWhen?.matches(rawValueOf) ?? true;
}

/// "This group counts only while [paramId] lies between [atLeast] and
/// [atMost]."
///
/// Deliberately a range rather than a general expression: it is what an
/// N-of-M control needs (voice 3's lane is live once the voice count
/// reaches 3) and what a mode selector needs (Riff's pickups count only on
/// the electric guitar, its body only on the acoustic ones), and it stays
/// trivially parseable from the `.gfpd`.
class GFGroupActiveWhen {
  /// [GFDescriptorParameter.id] whose raw value is tested.
  final String paramId;

  /// The value the parameter must reach for the group to be active.
  final double atLeast;

  /// The value the parameter must not pass, or null for no upper bound.
  final double? atMost;

  const GFGroupActiveWhen({
    required this.paramId,
    this.atLeast = double.negativeInfinity,
    this.atMost,
  });

  /// Whether [paramId]'s current value lies within the range.
  ///
  /// A parameter the plugin does not have counts as matching: whatever this
  /// range guards (a dimmed lane, a hidden block) stays in plain sight
  /// rather than vanishing over a typo.
  bool matches(GFRawValueOf rawValueOf) {
    final value = rawValueOf(paramId);
    if (value == null) return true;
    final upper = atMost;
    if (upper != null && value > upper) return false;
    return value >= atLeast;
  }
}

// ─────────────────────────────────────────────────────────────
//  Top-level plugin descriptor
// ─────────────────────────────────────────────────────────────

/// Immutable Dart model of a `.gfpd` plugin descriptor file.
///
/// A `.gfpd` file is a YAML document that fully describes a GFPA plugin:
/// its metadata, the DSP signal graph (which built-in processing blocks to
/// use and how to chain them), its automatable parameters, and the UI layout
/// (which controls to render in the rack slot panel).
///
/// Plugin developers write `.gfpd` files; GrooveForge reads them at startup
/// via [GFDescriptorLoader] and registers the resulting [GFDescriptorPlugin]
/// instances in [GFPluginRegistry].
///
/// Example `.gfpd` (YAML):
/// ```yaml
/// spec: "1.0"
/// id: "com.mycompany.myreverb"
/// name: "My Reverb"
/// version: "1.0.0"
/// type: effect
///
/// parameters:
///   - id: mix   paramId: 0   name: "Mix"   min: 0.0   max: 100.0   default: 50.0   unit: "%"
///
/// graph:
///   nodes:
///     - id: in    type: audio_in
///     - id: rev   type: freeverb
///     - id: out   type: audio_out
///   connections:
///     - from: in.out   to: rev.in
///     - from: rev.out  to: out.in
///
/// ui:
///   layout: row
///   controls:
///     - type: knob     param: mix
///     - type: vumeter  source: out
/// ```
class GFPluginDescriptor {
  /// `.gfpd` spec version (currently `"1.0"`).
  final String specVersion;

  /// Reverse-DNS plugin identifier (globally unique, stable across versions).
  final String id;

  /// Human-readable plugin name.
  ///
  /// Holds the default text when the `.gfpd` gives the name in several
  /// languages; use [nameIn] for the player's language.
  final String name;

  /// The name in every language the `.gfpd` provides, or null when it was
  /// written as a plain string.
  final GFLocalizedText? localizedName;

  /// Semantic version string.
  final String version;

  /// Whether the plugin is an effect, instrument, MIDI FX, or analyser.
  final GFPluginType type;

  /// All automatable parameters exposed by this plugin.
  final List<GFDescriptorParameter> parameters;

  /// DSP processing nodes (empty for `type: midi_fx` plugins).
  final List<GFDescriptorNode> nodes;

  /// Audio connections between node ports (empty for `type: midi_fx` plugins).
  final List<GFDescriptorConnection> connections;

  /// MIDI processing nodes in execution order (empty for `type: effect` plugins).
  ///
  /// For `type: midi_fx` plugins the chain is linear: events flow from index 0
  /// to the last node, with each node's output feeding the next node's input.
  final List<GFDescriptorMidiNode> midiNodes;

  /// How controls are arranged in the auto-generated rack slot UI.
  final GFUiLayout uiLayout;

  /// Controls rendered in the rack slot panel (flat list, no grouping).
  ///
  /// When [groups] is non-empty, individual [controls] are embedded inside
  /// groups and this field should be treated as empty by the UI renderer.
  final List<GFDescriptorControl> controls;

  /// Grouped controls for the responsive Phase 10 UI.
  ///
  /// If empty, the UI falls back to the flat [controls] list with the legacy
  /// row/grid layout. If non-empty, each [GFDescriptorControlGroup] renders
  /// as a labelled section (tab on wide screens, collapsible on narrow screens).
  final List<GFDescriptorControlGroup> groups;

  /// The `.gfpd` text this descriptor was parsed from, or null when it was
  /// built in code.
  ///
  /// A host keeps it so a project can carry the plugins it uses: a user's
  /// own `.gfpd` is saved inside the project, and the project still plays on
  /// a machine that never had the file.
  final String? source;

  const GFPluginDescriptor({
    required this.specVersion,
    required this.id,
    required this.name,
    required this.version,
    required this.type,
    required this.parameters,
    required this.nodes,
    required this.connections,
    this.midiNodes = const [],
    required this.uiLayout,
    required this.controls,
    this.groups = const [],
    this.source,
    this.localizedName,
  });

  /// [name] in [languageCode], falling back to the default text.
  String nameIn(String languageCode) =>
      localizedName?.resolve(languageCode) ?? name;

  /// Look up a parameter descriptor by its string [id].
  GFDescriptorParameter? paramById(String id) {
    for (final p in parameters) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// Look up a parameter descriptor by its integer [paramId].
  GFDescriptorParameter? paramByIndex(int paramId) {
    for (final p in parameters) {
      if (p.paramId == paramId) return p;
    }
    return null;
  }
}
