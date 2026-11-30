import 'plugin_instance.dart';

/// A rack slot that acts as a multi-track MIDI looper.
///
/// The looper has no cables. It listens to every instrument in the rack
/// (what they actually play, after their MIDI FX and scale snapping) and,
/// when a recording pass ends, creates one [LoopTrack] per instrument that
/// played. Each track replays on its own instrument, synchronised to the
/// global [TransportEngine] beat clock. Multiple tracks play in parallel,
/// enabling live overdub layering.
///
/// There is at most one looper, and it always sits at the top of the rack
/// ([RackState.addPlugin]). Its back panel shows what it records and why,
/// instead of jacks.
///
/// When its controls scroll out of view, a compact copy of them shows up
/// below the transport bar on its own ([PinnedLooperBar]). Older projects
/// stored a "pinned" flag for that; it is ignored.
class LooperPluginInstance extends PluginInstance {
  @override
  final String id;

  @override
  String? customName;

  /// Always 0: the looper is not an instrument and has no channel. Kept to
  /// satisfy [PluginInstance]; old projects may carry another value, which
  /// is ignored.
  @override
  int midiChannel;

  LooperPluginInstance({
    required this.id,
    this.midiChannel = 0,
  });

  @override
  // Localised label resolved at widget layer; this fallback covers contexts
  // without a BuildContext (e.g. JSON log messages).
  String get displayName => 'MIDI Looper';

  // ── JSON persistence ──────────────────────────────────────────────────

  @override
  Map<String, dynamic> toJson() => {
        'type': 'looper',
        'id': id,
        'midiChannel': 0,
      };

  /// Deserialises a [LooperPluginInstance] from its JSON representation.
  factory LooperPluginInstance.fromJson(Map<String, dynamic> json) =>
      LooperPluginInstance(
        id: json['id'] as String,
        // Old projects stored a channel filter that was never applied.
        midiChannel: 0,
      );
}
