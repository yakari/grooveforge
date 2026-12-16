import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/app_localizations.dart';
import '../models/audio_port_id.dart';
import '../models/plugin_instance.dart';
import '../services/audio_graph.dart';
import '../services/patch_drag_controller.dart';
import '../services/rack_state.dart';
import 'patch_cable_edits.dart';
import 'patch_cable_end_picker.dart';
import 'patch_harmony_links.dart';
import 'patch_cable_routing.dart';

// ── Public overlay widgets ────────────────────────────────────────────────────

/// One cable of the patch, MIDI, audio or data, as the overlay draws it.
class PatchCable {
  /// Describes the cable [id] from [fromSlotId]'s [fromPort] to
  /// [toSlotId]'s [toPort], drawn in [color].
  const PatchCable({
    required this.id,
    required this.fromSlotId,
    required this.fromPort,
    required this.toSlotId,
    required this.toPort,
    required this.color,
    this.isReturnPath = false,
  });

  final String id;
  final String fromSlotId;
  final AudioPortId fromPort;
  final String toSlotId;
  final AudioPortId toPort;
  final Color color;

  /// A MIDI FX chain's return path ([RackState.midiReturnPaths]): no cable
  /// is plugged, the notes come back to the instrument on their own. Drawn
  /// dashed and without plugs; a tap explains it instead of selecting it.
  final bool isReturnPath;

  /// Whether the cable plugs into the module [slotId], at either end.
  bool touches(String slotId) => fromSlotId == slotId || toSlotId == slotId;

  @override
  bool operator ==(Object other) =>
      other is PatchCable &&
      other.id == id &&
      other.color == color &&
      other.isReturnPath == isReturnPath;

  @override
  int get hashCode => Object.hash(id, color, isReturnPath);
}

/// Prefix of a return path's id, which no graph cable or harmony link has.
const String _kReturnPathIdPrefix = 'return:';

/// Whether [cableId] names a MIDI FX chain's return path.
bool isReturnPathId(String cableId) =>
    cableId.startsWith(_kReturnPathIdPrefix);

/// The return paths of [rack]'s MIDI FX chains, as dashed cables from each
/// last FX's MIDI OUT back into the MIDI IN of the instrument that plays
/// what comes out ([RackState.midiReturnPaths]).
List<PatchCable> midiReturnCables(RackState rack) => [
      for (final (fxId, sourceId) in rack.midiReturnPaths())
        PatchCable(
          id: '$_kReturnPathIdPrefix$fxId>$sourceId',
          fromSlotId: fxId,
          fromPort: AudioPortId.midiOut,
          toSlotId: sourceId,
          toPort: AudioPortId.midiIn,
          color: AudioPortId.midiOut.color,
          isReturnPath: true,
        ),
    ];

/// Every cable of the patch: the [AudioGraph]'s MIDI and audio connections
/// and the harmony links derived from the modules ([deriveHarmonyCables]).
List<PatchCable> allPatchCables(
  AudioGraph graph,
  List<PluginInstance> plugins,
) {
  return [
    for (final c in graph.connections)
      PatchCable(
        id: c.id,
        fromSlotId: c.fromSlotId,
        fromPort: c.fromPort,
        toSlotId: c.toSlotId,
        toPort: c.toPort,
        color: c.cableColorOverride ?? c.fromPort.color,
      ),
    for (final h in deriveHarmonyCables(plugins))
      PatchCable(
        id: h.id,
        fromSlotId: h.fromSlotId,
        fromPort: h.fromPort,
        toSlotId: h.toSlotId,
        toPort: h.toPort,
        color: h.color,
      ),
  ];
}

/// Removes the cable [cableId], wherever it is stored: an [AudioGraph]
/// connection for notes and audio, the modules' fields for a harmony link.
void disconnectPatchCable(AudioGraph graph, RackState rack, String cableId) {
  if (isHarmonyLinkId(cableId)) {
    disconnectHarmonyLink(rack, cableId);
    return;
  }
  graph.disconnect(cableId);
}

/// Overlay that draws every MIDI and audio connection, harmony links included, of the patch
/// view, routed along lanes in a gutter on the right of the panels (see
/// patch_cable_routing.dart).
///
/// The overlay ignores the pointer: scrolling and the jacks work through it.
/// Taps are handed to [PatchCableOverlayState.handleTap] by the rack screen,
/// which follows the pointer above the whole rack: a tap on a cable selects
/// it (it lights up, the others fade) and offers to disconnect it.
class PatchCableOverlay extends StatefulWidget {
  final AudioGraph graph;
  final RackState rack;
  final Map<String, GlobalKey> jackKeys;

  /// When provided, the cable painter uses this as its [CustomPainter.repaint]
  /// listenable so that static cables are redrawn whenever the rack list scrolls
  /// (jack positions change on screen during auto-scroll or manual scroll while
  /// a drag is active).
  final ScrollController? scrollController;

  /// Also redraws the cables when this notifies: the rack's module drag,
  /// during which a back panel and its jacks move with the finger.
  final Listenable? moduleDrag;

  /// The module whose cables are in focus, if any: its cables stay bright,
  /// the others fade.
  final ValueListenable<String?>? focusSlot;

  /// Told how many lanes the cables need, so the panels can leave that
  /// gutter free on their right. Called after a paint, only on a change.
  final ValueChanged<int>? onLaneCount;

  /// Routes the cables in lanes beside the panels (a wiring diagram)
  /// instead of letting them hang from jack to jack. A user preference.
  final bool routeInLanes;

  const PatchCableOverlay({
    super.key,
    required this.graph,
    required this.rack,
    required this.jackKeys,
    this.scrollController,
    this.moduleDrag,
    this.focusSlot,
    this.onLaneCount,
    this.routeInLanes = false,
  });

  @override
  State<PatchCableOverlay> createState() => PatchCableOverlayState();
}

class PatchCableOverlayState extends State<PatchCableOverlay> {
  /// Key on the [CustomPaint] so painters can find this overlay's [RenderBox]
  /// and map jack global positions to local canvas coordinates.
  final GlobalKey _painterKey = GlobalKey();

  /// Key on the disconnect pill, so a tap on it is not read as a tap on the
  /// rack behind it.
  final GlobalKey _pillKey = GlobalKey();

  /// The selected cable, drawn bright and thick while the others fade.
  final ValueNotifier<String?> _selected = ValueNotifier<String?>(null);

  /// Where the disconnect pill points, in overlay coordinates.
  Offset? _pillAnchor;

  /// Points along each cable as last drawn, for hit-testing taps. Written by
  /// the painter; never triggers a rebuild.
  Map<String, List<Offset>> _samples = {};

  /// Lanes the panels leave room for, as last reported to [onLaneCount].
  int _laneCount = 0;

  /// The cables [_laneCount] was worked out for, as a sorted id list.
  String _laneCables = '';

  /// How close to a cable a tap must land to select it.
  static const double tapTolerance = 18;

  /// Taps closer than this to a jack belong to the jack, not to its cables.
  static const double _jackRadius = 16;

  RenderBox? _getOverlayBox() =>
      _painterKey.currentContext?.findRenderObject() as RenderBox?;

  @override
  void dispose() {
    _selected.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cables = [
      ...allPatchCables(widget.graph, widget.rack.plugins),
      ...midiReturnCables(widget.rack),
    ];
    final selected = _selected.value;
    final selectedCable = cables.where((c) => c.id == selected).firstOrNull;
    return Stack(
      children: [
        // Clipped to the rack's area: a cable whose jack has scrolled out of
        // view would otherwise run over the transport and pinned bars.
        IgnorePointer(
          child: ClipRect(
            child: CustomPaint(
            key: _painterKey,
            painter: _CablePainter(
              cables: cables,
              jackKeys: widget.jackKeys,
              overlayBoxGetter: _getOverlayBox,
              selected: _selected,
              focusSlot: widget.focusSlot,
              routeInLanes: widget.routeInLanes,
              gutterLanes: () => _laneCount,
              onLaidOut: _onLaidOut,
              repaint: Listenable.merge([
                widget.scrollController,
                widget.moduleDrag,
                widget.focusSlot,
                _selected,
              ]),
            ),
            child: const SizedBox.expand(),
          ),
          ),
        ),
        if (selectedCable != null && _pillAnchor != null)
          _buildPill(context, selectedCable, _pillAnchor!),
      ],
    );
  }

  /// Keeps the hit-test samples, and reports a change of lane count.
  ///
  /// The lane count changes the gutter, the gutter changes the panels'
  /// width, and a narrower panel can wrap a jack family onto a new line,
  /// which moves its jacks and so the lanes they need. Left free, that
  /// loop can settle on nothing: two lanes narrow a panel until one is
  /// enough, one lane widens it until two are needed again, and the whole
  /// rack is laid out anew on every frame (issue #32). So while the same
  /// cables are plugged in the count only grows; it may shrink again once
  /// a cable is added or removed.
  void _onLaidOut(
    Map<String, List<Offset>> samples,
    int needed,
    String cableIds,
  ) {
    _samples = samples;
    final sameCables = cableIds == _laneCables;
    _laneCables = cableIds;
    final laneCount = sameCables ? math.max(needed, _laneCount) : needed;
    if (laneCount == _laneCount) return;
    _laneCount = laneCount;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onLaneCount?.call(laneCount);
    });
  }

  // ── Selection ───────────────────────────────────────────────────────────────

  /// Handles a tap at [globalPosition] anywhere over the rack.
  ///
  /// A tap on or near a cable selects it; tapping again where several
  /// cables meet steps to the next one. A tap on a jack is left to the jack,
  /// one on the disconnect pill to the pill, and anywhere else clears the
  /// selection.
  void handleTap(Offset globalPosition) {
    if (_hitsPill(globalPosition)) return;
    final box = _getOverlayBox();
    if (box == null) return;
    final local = box.globalToLocal(globalPosition);
    if (_nearJack(local)) return;
    final allHits = cableIdsAt(local);
    final hit = allHits.where((id) => !isReturnPathId(id)).toList();
    if (hit.isEmpty) {
      _select(null, null);
      // A return path is no cable to select: say what it is.
      if (allHits.isNotEmpty) _explainReturnPath(allHits.first);
      return;
    }
    // Tapping the same spot again cycles through the cables under it.
    final current = hit.indexOf(_selected.value ?? '');
    final next = current == -1 ? hit.first : hit[(current + 1) % hit.length];
    HapticFeedback.selectionClick();
    _select(next, local);
  }

  /// Shows what the return path [id] is: the notes coming back to the
  /// instrument that played them, and how to send them elsewhere.
  void _explainReturnPath(String id) {
    final ends = id.substring(_kReturnPathIdPrefix.length).split('>');
    if (ends.length != 2) return;
    final l10n = AppLocalizations.of(context)!;
    HapticFeedback.selectionClick();
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    messenger?.showSnackBar(SnackBar(
      content: Text(l10n.patchReturnPathExplained(
        patchModuleName(l10n, widget.rack, ends[0]),
        patchModuleName(l10n, widget.rack, ends[1]),
      )),
    ));
  }

  /// Ids of the cables within [tapTolerance] of [local], nearest first.
  @visibleForTesting
  List<String> cableIdsAt(Offset local) {
    final hits = <(String, double)>[];
    _samples.forEach((id, points) {
      final d = distanceToSamples(local, points);
      if (d <= tapTolerance) hits.add((id, d));
    });
    hits.sort((a, b) => a.$2.compareTo(b.$2));
    return [for (final h in hits) h.$1];
  }

  /// The selected cable's id, for tests.
  @visibleForTesting
  String? get selectedCableId => _selected.value;

  void _select(String? id, Offset? anchor) {
    if (id == _selected.value && anchor == _pillAnchor) return;
    setState(() {
      _selected.value = id;
      _pillAnchor = anchor;
    });
  }

  bool _hitsPill(Offset globalPosition) {
    final box = _pillKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return false;
    return (box.localToGlobal(Offset.zero) & box.size).contains(globalPosition);
  }

  bool _nearJack(Offset local) {
    final box = _getOverlayBox();
    for (final key in widget.jackKeys.values) {
      final centre = _jackCenter(key, box);
      if (centre != null && (centre - local).distance < _jackRadius) {
        return true;
      }
    }
    return false;
  }

  /// The pill above the tap: which cable this is, and a disconnect button.
  /// Each end of the cable, module and jack, is a button of its own that
  /// offers the other jacks it could be plugged into.
  Widget _buildPill(BuildContext context, PatchCable cable, Offset anchor) {
    final l10n = AppLocalizations.of(context)!;
    final box = _getOverlayBox();
    final width = box?.size.width ?? 400;
    final pillWidth = (width - 16).clamp(200.0, 340.0);
    final left = (anchor.dx - pillWidth / 2).clamp(8.0, width - pillWidth - 8);
    final top = (anchor.dy - 64).clamp(8.0, double.infinity);
    return Positioned(
      left: left,
      top: top,
      width: pillWidth,
      child: Material(
        key: _pillKey,
        color: const Color(0xEE1A1A2E),
        elevation: 8,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: cable.color, width: 1.5),
        ),
        child: Padding(
          padding: const EdgeInsets.only(left: 6),
          child: Row(
            children: [
              Expanded(child: _pillEnd(context, l10n, cable, moveStart: true)),
              const Text(
                '→',
                style: TextStyle(fontSize: 12, color: Colors.white54),
              ),
              Expanded(child: _pillEnd(context, l10n, cable, moveStart: false)),
              IconButton(
                icon: const Icon(Icons.link_off, color: Colors.white),
                tooltip: l10n.disconnectCable,
                onPressed: () {
                  disconnectPatchCable(widget.graph, widget.rack, cable.id);
                  _select(null, null);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// One end of the cable in the pill, "Riff · MIDI IN": a tap offers to
  /// plug it elsewhere ([moveStart] for the output end).
  Widget _pillEnd(
    BuildContext context,
    AppLocalizations l10n,
    PatchCable cable, {
    required bool moveStart,
  }) {
    final slotId = moveStart ? cable.fromSlotId : cable.toSlotId;
    final port = moveStart ? cable.fromPort : cable.toPort;
    return Tooltip(
      message: l10n.patchCableEndTooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _moveEnd(context, cable, moveStart: moveStart),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Text(
            '${patchModuleName(l10n, widget.rack, slotId)}'
            ' · ${port.localizedLabel(l10n)}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 11,
              color: Colors.white,
              decoration: TextDecoration.underline,
              decorationColor: Colors.white38,
            ),
          ),
        ),
      ),
    );
  }

  /// Asks where to plug one end of [cable] instead, and moves it there.
  /// The moved cable stays selected, so the user sees where it went; a
  /// refused move leaves the cable where it was and says why.
  Future<void> _moveEnd(
    BuildContext context,
    PatchCable cable, {
    required bool moveStart,
  }) async {
    final l10n = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final jack = await showPatchCableEndPicker(
      context,
      graph: widget.graph,
      rack: widget.rack,
      cable: cable,
      moveStart: moveStart,
    );
    if (jack == null || !mounted) return;
    final from =
        moveStart ? jack : (slotId: cable.fromSlotId, port: cable.fromPort);
    final to = moveStart ? (slotId: cable.toSlotId, port: cable.toPort) : jack;
    final refusal = reroutePatchCable(
      widget.graph,
      widget.rack,
      cable,
      fromSlotId: from.slotId,
      fromPort: from.port,
      toSlotId: to.slotId,
      toPort: to.port,
    );
    if (refusal != null) {
      messenger?.showSnackBar(
        SnackBar(content: Text(patchRefusalText(l10n, widget.rack, refusal))),
      );
      return;
    }
    final id = patchCableIdIn(
        widget.rack, from.slotId, from.port, to.slotId, to.port);
    setState(() => _selected.value = id);
  }
}

// ── Drag cable overlay ────────────────────────────────────────────────────────

/// Overlay that draws the in-progress cable while a drag gesture is active.
///
/// Kept in the widget tree for the entire duration of the patch view so that
/// its [_painterKey]'s [RenderBox] is available as soon as dragging begins —
/// avoiding a one-frame coordinate miss on the very first drag event.
///
/// [ListenableBuilder] inside the state drives repaints on every pointer-move
/// without needing an outer [Consumer].
class DragCableOverlay extends StatefulWidget {
  final PatchDragController controller;
  final Map<String, GlobalKey> jackKeys;

  const DragCableOverlay({
    super.key,
    required this.controller,
    required this.jackKeys,
  });

  @override
  State<DragCableOverlay> createState() => _DragCableOverlayState();
}

class _DragCableOverlayState extends State<DragCableOverlay> {
  final GlobalKey _painterKey = GlobalKey();

  RenderBox? _getOverlayBox() =>
      _painterKey.currentContext?.findRenderObject() as RenderBox?;

  @override
  Widget build(BuildContext context) {
    // ListenableBuilder repaints on every PatchDragController.notifyListeners()
    // (position updates and start/end of drag) without rebuilding the full Stack.
    return ListenableBuilder(
      listenable: widget.controller,
      builder:
          (context, _) => IgnorePointer(
            // Clipped to the rack's area, like the laid cables.
            child: ClipRect(
              child: CustomPaint(
                key: _painterKey,
                painter: _DragCablePainter(
                  controller: widget.controller,
                  jackKeys: widget.jackKeys,
                  overlayBoxGetter: _getOverlayBox,
                ),
                child: const SizedBox.expand(),
              ),
            ),
          ),
    );
  }
}

// ── Bezier geometry helpers ───────────────────────────────────────────────────

/// Computes cubic bezier control points for a cable hanging from [p0] to
/// [p3]: a straight diagonal bowed down by its weight.
///
/// The control points sit a third and two thirds of the way along the
/// straight line, both lowered by [cableSag]; the curve then dips about
/// three quarters of that below the line at its middle. A light dip keeps
/// the cable a diagonal, rather than a loop dropping onto the jacks below
/// its far end.
({Offset p1, Offset p2}) _controlPoints(Offset p0, Offset p3) {
  final sag = Offset(0, cableSag(p0, p3));
  final step = (p3 - p0) / 3;
  return (p1: p0 + step + sag, p2: p0 + step * 2 + sag);
}

/// Returns the centre of [jackKey]'s widget in [overlayBox]-local coordinates.
///
/// Jack centres are first computed in global screen coords via
/// [RenderBox.localToGlobal], then mapped to the overlay's local canvas space
/// with [RenderBox.globalToLocal].  Returns null if the key is not yet
/// attached or [overlayBox] is not ready (first frame after entering patch view).
Offset? _jackCenter(GlobalKey jackKey, RenderBox? overlayBox) {
  final ctx = jackKey.currentContext;
  if (ctx == null) return null;
  final box = ctx.findRenderObject() as RenderBox?;
  if (box == null || !box.hasSize) return null;
  final globalCenter = box.localToGlobal(box.size.center(Offset.zero));
  if (overlayBox == null) return globalCenter;
  return overlayBox.globalToLocal(globalCenter);
}

// ── CustomPainters ────────────────────────────────────────────────────────────

/// Draws every cable, hanging from jack to jack or along its lane, with plug
/// endpoints, and hands the overlay what it needs for taps and for the
/// gutter.
class _CablePainter extends CustomPainter {
  final List<PatchCable> cables;
  final Map<String, GlobalKey> jackKeys;
  final RenderBox? Function() overlayBoxGetter;
  final ValueListenable<String?> selected;
  final ValueListenable<String?>? focusSlot;
  final bool routeInLanes;

  /// Lanes the gutter was last sized for: never fewer than the cables use,
  /// so the lane spacing always matches the gutter the panels left free.
  final int Function() gutterLanes;

  /// Hands the overlay the tap samples, the lanes the cables need, and the
  /// ids of the cables that were routed.
  final void Function(
    Map<String, List<Offset>> samples,
    int laneCount,
    String cableIds,
  )
  onLaidOut;

  _CablePainter({
    required this.cables,
    required this.jackKeys,
    required this.overlayBoxGetter,
    required this.selected,
    required this.focusSlot,
    required this.routeInLanes,
    required this.gutterLanes,
    required this.onLaidOut,
    super.repaint,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final overlayBox = overlayBoxGetter();
    final placed = <(PatchCable, CableEnds)>[];
    for (final cable in cables) {
      final fromKey = jackKeys['${cable.fromSlotId}:${cable.fromPort.name}'];
      final toKey = jackKeys['${cable.toSlotId}:${cable.toPort.name}'];
      if (fromKey == null || toKey == null) continue;
      final from = _jackCenter(fromKey, overlayBox);
      final to = _jackCenter(toKey, overlayBox);
      if (from == null || to == null) continue;
      placed.add((cable, CableEnds(id: cable.id, from: from, to: to)));
    }

    // Hanging cables need no lanes, so the panels keep their full width.
    final lanes =
        routeInLanes
            ? assignCableLanes([for (final p in placed) p.$2])
            : const CableLanes({}, 0);
    final drawnLanes = math.max(lanes.count, gutterLanes());
    // The routing mode is part of the key: hanging cables need no gutter,
    // so switching lanes off must drop the count at once.
    final ids = placed.map((p) => p.$1.id).toList()..sort();
    final cableIds = '$routeInLanes|${ids.join(',')}';
    final selectedId = selected.value;
    final focus = focusSlot?.value;
    final samples = <String, List<Offset>>{};

    // The selected cable is drawn last, on top of the others.
    placed.sort(
      (a, b) =>
          (a.$1.id == selectedId ? 1 : 0) - (b.$1.id == selectedId ? 1 : 0),
    );
    for (final (cable, ends) in placed) {
      final path =
          routeInLanes
              ? routeCable(
                ends,
                lanes.laneOf[cable.id]!,
                drawnLanes,
                size.width,
              )
              : _hangingCable(ends);
      samples[cable.id] = samplePath(path);
      final isSelected = cable.id == selectedId;
      if (cable.isReturnPath) {
        _drawReturnPath(canvas, path, cable.color,
            alpha: _alphaFor(cable, selectedId, focus));
        continue;
      }
      _drawCable(
        canvas,
        path,
        ends,
        cable.color,
        alpha: _alphaFor(cable, selectedId, focus),
        selected: isSelected,
      );
    }
    onLaidOut(samples, lanes.count, cableIds);
  }

  /// A cable hanging from jack to jack, sagging under its own weight.
  Path _hangingCable(CableEnds ends) {
    final cp = _controlPoints(ends.from, ends.to);
    return Path()
      ..moveTo(ends.from.dx, ends.from.dy)
      ..cubicTo(cp.p1.dx, cp.p1.dy, cp.p2.dx, cp.p2.dy, ends.to.dx, ends.to.dy);
  }

  /// How strongly [cable] is drawn: a selection fades every other cable, a
  /// focused module fades the cables it does not plug into.
  double _alphaFor(PatchCable cable, String? selectedId, String? focus) {
    if (selectedId != null) return cable.id == selectedId ? 1 : 0.3;
    if (focus != null) return cable.touches(focus) ? 1 : 0.15;
    return 1;
  }

  /// Draws a MIDI FX chain's return path: dashed and thinner than a cable,
  /// with no plugs, since nothing is plugged in.
  void _drawReturnPath(
    Canvas canvas,
    Path path,
    Color color, {
    required double alpha,
  }) {
    canvas.drawPath(
      dashPath(path),
      Paint()
        ..color = color.withValues(alpha: 0.7 * alpha)
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );
  }

  void _drawCable(
    Canvas canvas,
    Path path,
    CableEnds ends,
    Color color, {
    required double alpha,
    required bool selected,
  }) {
    if (selected) {
      // A halo in the cable's colour, so the selection reads at a glance.
      canvas.drawPath(
        path,
        Paint()
          ..color = color.withValues(alpha: 0.45)
          ..strokeWidth = 12
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      );
    }

    // Shadow pass for visual depth.
    canvas.drawPath(
      path,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.35 * alpha)
        ..strokeWidth = 6
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4),
    );

    // Cable body.
    canvas.drawPath(
      path,
      Paint()
        ..color = color.withValues(alpha: alpha)
        ..strokeWidth = selected ? 5 : 3.5
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    // Plug endpoints.
    _drawPlug(canvas, ends.from, color.withValues(alpha: alpha));
    _drawPlug(canvas, ends.to, color.withValues(alpha: alpha));
  }

  @override
  bool shouldRepaint(_CablePainter old) =>
      !listEquals(old.cables, cables) ||
      old.jackKeys != jackKeys ||
      old.routeInLanes != routeInLanes;
}

/// Draws the live drag cable from the source jack to the pointer position.
/// No-op when [PatchDragController.isDragging] is false.
class _DragCablePainter extends CustomPainter {
  final PatchDragController controller;
  final Map<String, GlobalKey> jackKeys;
  final RenderBox? Function() overlayBoxGetter;

  _DragCablePainter({
    required this.controller,
    required this.jackKeys,
    required this.overlayBoxGetter,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (!controller.isDragging || controller.pointerPosition == null) return;

    final fromKey =
        jackKeys['${controller.anchorSlotId}:${controller.anchorPort!.name}'];
    if (fromKey == null) return;

    final overlayBox = overlayBoxGetter();
    final p0 = _jackCenter(fromKey, overlayBox);
    if (p0 == null) return;

    // Convert pointer position (global) to overlay-local canvas space.
    final p3 =
        overlayBox != null
            ? overlayBox.globalToLocal(controller.pointerPosition!)
            : controller.pointerPosition!;

    final (:p1, :p2) = _controlPoints(p0, p3);
    final path =
        Path()
          ..moveTo(p0.dx, p0.dy)
          ..cubicTo(p1.dx, p1.dy, p2.dx, p2.dy, p3.dx, p3.dy);

    // Semi-transparent stroke shows the cable is not yet connected.
    canvas.drawPath(
      path,
      Paint()
        ..color = controller.anchorPort!.color.withValues(alpha: 0.75)
        ..strokeWidth = 3
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round,
    );

    // Plug tip on the source jack only (free end trails the pointer).
    _drawPlug(canvas, p0, controller.anchorPort!.color);
  }

  @override
  bool shouldRepaint(_DragCablePainter old) =>
      old.controller.pointerPosition != controller.pointerPosition ||
      old.controller.isDragging != controller.isDragging;
}

// ── Shared drawing helpers ────────────────────────────────────────────────────

/// Draws a filled plug-tip circle at [center].
///
/// Outer disc: cable colour. Inner pin dot: dark, mimicking a TRS connector.
void _drawPlug(Canvas canvas, Offset center, Color color) {
  canvas.drawCircle(
    center,
    6.0,
    Paint()
      ..color = color
      ..style = PaintingStyle.fill,
  );
  canvas.drawCircle(
    center,
    2.5,
    Paint()
      ..color = Colors.black.withValues(alpha: 0.6)
      ..style = PaintingStyle.fill,
  );
}
