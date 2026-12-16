import 'dart:collection';
import 'package:flutter/foundation.dart';
import '../models/audio_graph_connection.dart';
import '../models/audio_port_id.dart';

/// Directed audio graph that records **MIDI and Audio** signal routing
/// between rack slots.
///
/// Each rack slot is an implicit node in this graph. Connections are directed
/// edges from an output port on one slot to a compatible input port on another.
///
/// **Data connections** (chord/scale Jam Mode routing) are NOT stored here —
/// they are derived from [RackState]'s `masterSlotId` / `targetSlotIds` fields
/// and rendered as cables in the patch view on top of this graph.
///
/// Typical usage:
/// ```dart
/// final graph = context.read<AudioGraph>();
/// graph.connect('slot-0', AudioPortId.audioOut, 'slot-1', AudioPortId.audioIn);
/// ```
///
/// The graph fires [notifyListeners] on every mutation, allowing widgets to
/// rebuild via [Consumer<AudioGraph>].
class AudioGraph extends ChangeNotifier {
  final List<AudioGraphConnection> _connections = [];

  /// All current MIDI and Audio connections in the graph.
  List<AudioGraphConnection> get connections =>
      UnmodifiableListView(_connections);

  /// Tells whether a cable from [fromSlotId]'s [fromPort] into [toSlotId]
  /// ends its signal there: the module at its end plays what comes in and
  /// passes none of it on.
  ///
  /// A MIDI FX's output cabled into an instrument is such a cable: the
  /// instrument plays those notes and sends none of them down its own MIDI
  /// OUT. So a cable from a MIDI FX back into the keyboard that feeds it
  /// draws a loop, but no note goes round it, and [wouldCreateCycle] lets
  /// it through. Set by [RackState], which knows which module is what;
  /// null (a graph on its own, in a test) means every cable passes its
  /// signal on.
  bool Function(String fromSlotId, AudioPortId fromPort, String toSlotId)?
      endsSignal;

  /// Whether [c] ends its signal at its target ([endsSignal]).
  bool _ends(AudioGraphConnection c) =>
      endsSignal?.call(c.fromSlotId, c.fromPort, c.toSlotId) ?? false;

  // ── Mutation ─────────────────────────────────────────────────────────────

  /// Adds a directed connection from [fromPort] on [fromSlotId] to [toPort]
  /// on [toSlotId].
  ///
  /// Validation performed before adding:
  ///   1. Port compatibility (enforced by [AudioGraphConnection.create]).
  ///   2. No duplicate edge (same endpoints).
  ///   3. No cycle (DFS reachability check).
  ///
  /// Throws [ArgumentError] if any validation fails.
  void connect(
    String fromSlotId,
    AudioPortId fromPort,
    String toSlotId,
    AudioPortId toPort,
  ) {
    // [AudioGraphConnection.create] validates port types and data-port guard.
    final connection = AudioGraphConnection.create(
      fromSlotId: fromSlotId,
      fromPort: fromPort,
      toSlotId: toSlotId,
      toPort: toPort,
    );

    // Guard: reject duplicate edges.
    if (_connections.any((c) => c.id == connection.id)) {
      throw ArgumentError('Connection already exists: ${connection.id}');
    }

    // Guard: reject cycles in the directed graph.
    if (wouldCreateCycle(fromSlotId, toSlotId, fromPort: fromPort)) {
      throw ArgumentError(
        'Cycle detected: connecting $fromSlotId → $toSlotId would '
        'create a feedback loop.',
      );
    }

    _connections.add(connection);
    notifyListeners();
  }

  /// Removes the connection with the given [connectionId].
  ///
  /// Does nothing if no matching connection is found.
  void disconnect(String connectionId) {
    final before = _connections.length;
    _connections.removeWhere((c) => c.id == connectionId);
    if (_connections.length != before) notifyListeners();
  }

  /// Removes all connections that involve [slotId] as either source or
  /// destination. Called by [RackState] whenever a slot is deleted so that
  /// dangling cables are cleaned up automatically.
  void onSlotRemoved(String slotId) {
    final before = _connections.length;
    _connections.removeWhere(
      (c) => c.fromSlotId == slotId || c.toSlotId == slotId,
    );
    if (_connections.length != before) notifyListeners();
  }

  /// Bulk-rewrites all connections so that every reference to [slotIdA]
  /// becomes [slotIdB] and vice versa.
  ///
  /// Used by the channel-swap macro to move an entire wiring topology from
  /// one rack slot to another in a single atomic operation (no intermediate
  /// state where cables are dangling).
  ///
  /// Each affected [AudioGraphConnection] is replaced with a new instance
  /// (connections are immutable) whose `id` is recomputed from the swapped
  /// endpoint pair.
  void swapSlotReferences(String slotIdA, String slotIdB) {
    // Quick exit: nothing to do if the two IDs are the same.
    if (slotIdA == slotIdB) return;

    bool changed = false;
    for (int i = 0; i < _connections.length; i++) {
      final c = _connections[i];
      final from = _swapId(c.fromSlotId, slotIdA, slotIdB);
      final to = _swapId(c.toSlotId, slotIdA, slotIdB);
      if (from != c.fromSlotId || to != c.toSlotId) {
        // Reconstruct via the private constructor — the port types and
        // direction are already validated from the original connection.
        _connections[i] = AudioGraphConnection.fromJson({
          'fromSlotId': from,
          'fromPort': c.fromPort.wireName,
          'toSlotId': to,
          'toPort': c.toPort.wireName,
          if (c.cableColorOverride != null)
            'cableColor': c.cableColorOverride!.toARGB32(),
        });
        changed = true;
      }
    }
    if (changed) notifyListeners();
  }

  /// Returns [slotIdB] if [current] equals [slotIdA], [slotIdA] if it equals
  /// [slotIdB], or [current] unchanged. Used by [swapSlotReferences].
  static String _swapId(String current, String slotIdA, String slotIdB) {
    if (current == slotIdA) return slotIdB;
    if (current == slotIdB) return slotIdA;
    return current;
  }

  /// Removes all connections and resets the graph to an empty state.
  void clear() {
    if (_connections.isEmpty) return;
    _connections.clear();
    notifyListeners();
  }

  // ── Query helpers ─────────────────────────────────────────────────────────

  /// All connections whose source is [slotId].
  List<AudioGraphConnection> connectionsFrom(String slotId) =>
      _connections.where((c) => c.fromSlotId == slotId).toList();

  /// All connections whose destination is [slotId].
  List<AudioGraphConnection> connectionsTo(String slotId) =>
      _connections.where((c) => c.toSlotId == slotId).toList();

  /// Returns `true` if a MIDI-OUT cable runs from [fromSlotId] to [toSlotId],
  /// without allocating a new [List].
  ///
  /// Use this instead of `connectionsFrom(...).any(...)` on the MIDI hot path
  /// to avoid the intermediate [List] allocation that [connectionsFrom] creates.
  bool hasMidiOutTo(String fromSlotId, String toSlotId) {
    for (final c in _connections) {
      if (c.fromSlotId == fromSlotId &&
          c.fromPort == AudioPortId.midiOut &&
          c.toSlotId == toSlotId) {
        return true;
      }
    }
    return false;
  }

  // ── Cycle detection (DFS) ─────────────────────────────────────────────────

  /// Returns true if adding the edge [fromSlotId] → [toSlotId] would
  /// introduce a cycle in the directed graph.
  ///
  /// Uses a depth-first search starting from [toSlotId]: if [fromSlotId]
  /// is reachable by following existing outgoing edges, a cycle would form.
  ///
  /// Cables that end their signal at their target ([endsSignal]) carry
  /// nothing further, so they are left out of the search; and when the new
  /// cable is one of them (its [fromPort] given), it cannot close a loop.
  bool wouldCreateCycle(
    String fromSlotId,
    String toSlotId, {
    AudioPortId? fromPort,
  }) {
    if (fromSlotId == toSlotId) return true;
    if (fromPort != null &&
        (endsSignal?.call(fromSlotId, fromPort, toSlotId) ?? false)) {
      return false;
    }
    // Build an adjacency map from existing connections only.
    // Each slot maps to the set of slots it feeds into.
    final adjacency = <String, Set<String>>{};
    for (final c in _connections) {
      if (_ends(c)) continue;
      adjacency.putIfAbsent(c.fromSlotId, () => {}).add(c.toSlotId);
    }

    // DFS from [toSlotId] to see if [fromSlotId] is reachable.
    final visited = <String>{};
    final stack = [toSlotId];
    while (stack.isNotEmpty) {
      final node = stack.removeLast();
      if (node == fromSlotId) return true; // cycle found
      if (visited.add(node)) {
        stack.addAll(adjacency[node] ?? {});
      }
    }
    return false;
  }

  // ── Topological order (Kahn's algorithm) ──────────────────────────────────

  /// Returns [allSlotIds] in topological processing order based on the
  /// current MIDI/Audio connections.
  ///
  /// Slots with no incoming connections are processed first; slots whose
  /// inputs depend on another slot's output come later.
  ///
  /// Used by Phase 5.4 (native audio graph execution) to determine the
  /// order in which the ALSA callback should process plugins.
  ///
  /// Any slot not involved in any connection retains its original order
  /// relative to other unconnected slots.
  List<String> topologicalOrder(List<String> allSlotIds) {
    // Count incoming edges per slot.
    final inDegree = {for (final id in allSlotIds) id: 0};
    final adjacency = <String, List<String>>{
      for (final id in allSlotIds) id: [],
    };

    for (final c in _connections) {
      if (!inDegree.containsKey(c.fromSlotId) ||
          !inDegree.containsKey(c.toSlotId)) {
        continue; // skip stale connections referencing removed slots
      }
      // A cable that ends its signal (a MIDI FX back into its keyboard)
      // orders nothing, and may close a drawn loop.
      if (_ends(c)) continue;
      adjacency[c.fromSlotId]!.add(c.toSlotId);
      inDegree[c.toSlotId] = (inDegree[c.toSlotId] ?? 0) + 1;
    }

    // Kahn's algorithm: start with zero-in-degree nodes.
    final queue = Queue<String>()
      ..addAll(allSlotIds.where((id) => inDegree[id] == 0));
    final result = <String>[];

    while (queue.isNotEmpty) {
      final node = queue.removeFirst();
      result.add(node);
      for (final neighbour in adjacency[node]!) {
        inDegree[neighbour] = inDegree[neighbour]! - 1;
        if (inDegree[neighbour] == 0) queue.add(neighbour);
      }
    }

    // If result length differs from input, a cycle existed (shouldn't happen
    // given our cycle-detection guard, but handle gracefully).
    if (result.length != allSlotIds.length) {
      debugPrint(
        'AudioGraph.topologicalOrder: cycle detected despite guard — '
        'returning original order.',
      );
      return allSlotIds;
    }
    return result;
  }

  // ── JSON persistence ───────────────────────────────────────────────────────

  /// Serialises all connections to a JSON-compatible map for .gf project files.
  Map<String, dynamic> toJson() => {
        'connections': _connections.map((c) => c.toJson()).toList(),
      };

  /// Restores connections from a JSON map read from a .gf project file.
  ///
  /// Must be called AFTER [RackState.loadFromJson] so that slot IDs referenced
  /// by the connections already exist.
  void loadFromJson(Map<String, dynamic> json) {
    _connections.clear();
    final list = json['connections'] as List<dynamic>? ?? [];
    for (final item in list) {
      try {
        _connections.add(
          AudioGraphConnection.fromJson(item as Map<String, dynamic>),
        );
      } catch (e) {
        debugPrint('AudioGraph.loadFromJson: skipping malformed connection — $e');
      }
    }
    notifyListeners();
  }
}
