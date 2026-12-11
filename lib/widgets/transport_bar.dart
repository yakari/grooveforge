import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';
import 'package:provider/provider.dart';
import '../services/song_structure.dart';
import '../services/transport_engine.dart';
import 'song_form_panel.dart';
import 'song_form_strip.dart';
import '../l10n/app_localizations.dart';

/// Transport bar with play/stop, BPM (tap-to-type, scroll-wheel, ± hold-to-repeat),
/// tap-tempo, time signature, a visual beat-pulse LED, and an audible metronome toggle.
///
/// [supplementaryBarsVisible] — when provided, a chevron toggle icon is shown
/// on the left side of the bar. Tapping it flips the notifier value so that
/// [RackScreen] can show or hide supplementary bars (audio settings, etc.)
/// below the transport strip without rebuilding the whole scaffold.
class TransportBar extends StatefulWidget {
  const TransportBar({
    super.key,
    this.supplementaryBarsVisible,
    this.topFolded,
  });

  /// Controls visibility of the supplementary bars (audio settings bar, …).
  /// When null, no toggle icon is rendered.
  final ValueNotifier<bool>? supplementaryBarsVisible;

  /// Compact display mode only: true folds every bar under the transport
  /// (song form, audio settings, pinned Jam and Looper bars) so the top of
  /// the screen is this one line. The bar draws the fold button at its end;
  /// [RackScreen] hides the other bars. Null draws no button.
  final ValueNotifier<bool>? topFolded;

  @override
  State<TransportBar> createState() => _TransportBarState();
}

class _TransportBarState extends State<TransportBar>
    with SingleTickerProviderStateMixin {
  late AnimationController _beatAnim;
  TransportEngine? _transport;
  bool _isDownbeat = false;

  /// Active repeat timer for the ± nudge buttons.
  Timer? _nudgeTimer;

  @override
  void initState() {
    super.initState();
    _beatAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _transport = context.read<TransportEngine>();
      _transport!.beatCount.addListener(_onBeat);
    });
  }

  @override
  void dispose() {
    _nudgeTimer?.cancel();
    _transport?.beatCount.removeListener(_onBeat);
    _beatAnim.dispose();
    super.dispose();
  }

  /// Flashes the beat LED. Only the LED's [AnimatedBuilder] redraws: a
  /// `setState` here would rebuild the whole bar on every beat, on the
  /// thread that also sends the drum and bass notes.
  void _onBeat() {
    final transport = _transport;
    if (transport == null) return;
    final beat = transport.beatCount.value;
    // beat 1 is the immediate downbeat fired at play-start; subsequent
    // downbeats land at 1 + k*timeSigNumerator, so the check is (beat-1)%n==0.
    // Read by the LED's builder, which the animation below redraws.
    _isDownbeat = (beat - 1) % transport.timeSigNumerator == 0;
    _beatAnim.forward(from: 0.0);
  }

  // ── BPM nudge helpers ────────────────────────────────────────────────────

  void _nudgeBpm(TransportEngine transport, double delta) {
    transport.bpm = (transport.bpm + delta).clamp(20.0, 300.0);
  }

  /// Fires a nudge immediately, then repeats after a 400 ms delay at 80 ms intervals.
  void _startNudge(TransportEngine transport, double delta) {
    _stopNudge();
    _nudgeBpm(transport, delta);
    _nudgeTimer = Timer(const Duration(milliseconds: 400), () {
      _nudgeTimer = Timer.periodic(const Duration(milliseconds: 80), (_) {
        _nudgeBpm(transport, delta);
      });
    });
  }

  void _stopNudge() {
    _nudgeTimer?.cancel();
    _nudgeTimer = null;
  }

  // ── Build ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final dense = GFCompact.of(context);

    return Container(
      padding: dense
          ? const EdgeInsets.fromLTRB(6, 0, 2, 0)
          : const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: Colors.black45,
      child: Consumer<TransportEngine>(
        builder: (context, transport, child) {
          final isPlaying = transport.isPlaying;
          // Below 500 dp the single-row layout overflows — switch to two rows.
          final controls = LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 500;
              return compact
                  ? _buildCompact(context, transport, isPlaying, l10n)
                  : _buildWide(context, transport, isPlaying, l10n);
            },
          );
          // The song form under the controls, when the project has one:
          // where the song is, and a tap to go to a block.
          if (!dense || widget.topFolded == null) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [controls, const SongFormStrip()],
            );
          }
          // Compact mode: the fold button ends the controls' line, and a
          // folded top drops the song form too.
          return ValueListenableBuilder<bool>(
            valueListenable: widget.topFolded!,
            builder: (context, folded, _) => Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: [
                  Expanded(child: controls),
                  _topFoldButton(folded, l10n),
                ]),
                if (!folded) const SongFormStrip(),
              ],
            ),
          );
        },
      ),
    );
  }

  // ── Wide layout (≥ 500 dp) ───────────────────────────────────────────────

  /// Single-row layout for tablets and desktops.
  Widget _buildWide(
    BuildContext context,
    TransportEngine transport,
    bool isPlaying,
    AppLocalizations l10n,
  ) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _supplementaryToggle(l10n),
        _beatLed(isPlaying),
        const SizedBox(width: 12),
        _playStopButton(transport, isPlaying, l10n),
        const SizedBox(width: 8),
        _bpmControl(context, transport, l10n),
        const Spacer(),
        _tapButton(transport, l10n),
        const SizedBox(width: 16),
        _timeSigButton(context, transport, l10n),
        const SizedBox(width: 8),
        _songFormButton(context, l10n),
        _metronomeButton(transport, l10n),
      ],
    );
  }

  // ── Compact layout (< 500 dp) ────────────────────────────────────────────

  /// Single-row compact layout for phones.
  ///
  /// Controls are split into a left cluster (toggle + LED + play + BPM) and a
  /// right cluster (TAP + time sig + metronome), with [MainAxisAlignment.spaceBetween]
  /// distributing the free space between them. Each element uses reduced icon
  /// sizes, tighter padding, and no sub-labels to stay within ~350 dp.
  Widget _buildCompact(
    BuildContext context,
    TransportEngine transport,
    bool isPlaying,
    AppLocalizations l10n,
  ) {
    // On very narrow phones (≤ ~350 dp) the "already compact" controls can
    // still exceed the available width. FittedBox scales the row down so
    // it never overflows — on normal-width phones the scale stays 1.0 and
    // the layout is identical to the pre-existing compact variant.
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.center,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Left cluster: toggle · LED · play · BPM controls
          _supplementaryToggle(l10n),
          _beatLed(isPlaying),
          const SizedBox(width: 6),
          _playStopButton(transport, isPlaying, l10n, compact: true),
          const SizedBox(width: 2),
          _bpmControl(context, transport, l10n, compact: true),
          const SizedBox(width: 8),
          // Right cluster: TAP · time sig · metronome
          _tapButton(transport, l10n, compact: true),
          const SizedBox(width: 4),
          _timeSigButton(context, transport, l10n, compact: true),
          _songFormButton(context, l10n, compact: true),
          _metronomeButton(transport, l10n, compact: true),
        ],
      ),
    );
  }

  // ── Shared sub-widgets ───────────────────────────────────────────────────

  /// Chevron icon that toggles the supplementary bars visibility.
  /// Returns an empty [SizedBox] when no notifier is wired.
  Widget _supplementaryToggle(AppLocalizations l10n) {
    if (widget.supplementaryBarsVisible == null) return const SizedBox.shrink();
    return ValueListenableBuilder<bool>(
      valueListenable: widget.supplementaryBarsVisible!,
      builder: (ctx, visible, _) => Tooltip(
        message: l10n.audioSettingsBarToggleTooltip,
        child: IconButton(
          icon: Icon(
            visible ? Icons.expand_less : Icons.expand_more,
            size: 20,
          ),
          color: Colors.white54,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
          onPressed: () =>
              widget.supplementaryBarsVisible!.value = !visible,
        ),
      ),
    );
  }

  /// Compact mode's fold button: folds or unfolds the bars under the
  /// transport.
  Widget _topFoldButton(bool folded, AppLocalizations l10n) {
    return IconButton(
      icon: Icon(folded ? Icons.expand_more : Icons.expand_less, size: 20),
      color: Colors.amberAccent,
      tooltip: folded ? l10n.rackTopUnfold : l10n.rackTopFold,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      onPressed: () => widget.topFolded!.value = !folded,
    );
  }

  /// Animated beat-pulse LED.
  Widget _beatLed(bool isPlaying) {
    return AnimatedBuilder(
      animation: _beatAnim,
      builder: (context, child) {
        final t = _beatAnim.value;
        final targetColor =
            _isDownbeat ? Colors.redAccent : Colors.amberAccent;
        final color = Color.lerp(targetColor, Colors.grey[800], t)!;
        final scale = 1.0 + 0.35 * (1.0 - t);
        return Transform.scale(
          scale: scale,
          child: Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isPlaying ? color : Colors.grey[800],
              boxShadow: isPlaying && t < 0.5
                  ? [
                      BoxShadow(
                        color: (_isDownbeat
                                ? Colors.redAccent
                                : Colors.amberAccent)
                            .withValues(alpha: (1.0 - t * 2).clamp(0, 1)),
                        blurRadius: 8,
                        spreadRadius: 2,
                      ),
                    ]
                  : null,
            ),
          ),
        );
      },
    );
  }

  /// Play / Stop icon button.
  ///
  /// [compact] shrinks the icon size and removes default [IconButton] padding
  /// so the widget fits within the narrow-phone transport bar.
  Widget _playStopButton(
    TransportEngine transport,
    bool isPlaying,
    AppLocalizations l10n, {
    bool compact = false,
  }) {
    return IconButton(
      icon: Icon(isPlaying ? Icons.stop : Icons.play_arrow),
      color: isPlaying ? Colors.redAccent : Colors.greenAccent,
      tooltip: isPlaying ? l10n.transportStop : l10n.transportPlay,
      iconSize: compact ? 24 : 32,
      padding: compact ? EdgeInsets.zero : null,
      constraints: compact
          ? const BoxConstraints(minWidth: 32, minHeight: 32)
          : null,
      onPressed: () {
        if (isPlaying) {
          transport.stop();
        } else {
          transport.play();
        }
      },
    );
  }

  /// BPM nudge − · tappable BPM value · nudge +.
  ///
  /// [compact] reduces font size, button padding, and nudge button dimensions.
  Widget _bpmControl(
    BuildContext context,
    TransportEngine transport,
    AppLocalizations l10n, {
    bool compact = false,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _NudgeButton(
          icon: Icons.remove,
          onStart: () => _startNudge(transport, -1.0),
          onStop: _stopNudge,
          compact: compact,
        ),
        Listener(
          onPointerSignal: (event) {
            if (event is PointerScrollEvent) {
              // Scroll up (dy < 0) → increase BPM; scroll down → decrease.
              final delta = event.scrollDelta.dy > 0 ? -1.0 : 1.0;
              _nudgeBpm(transport, delta);
            }
          },
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => _showBpmDialog(context, transport),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 6 : 10,
                  vertical: 4,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${transport.bpm.round()}',
                      style: TextStyle(
                        fontSize: compact ? 15 : 18,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      l10n.transportBpm,
                      style: const TextStyle(
                        fontSize: 10,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        _NudgeButton(
          icon: Icons.add,
          onStart: () => _startNudge(transport, 1.0),
          onStop: _stopNudge,
          compact: compact,
        ),
      ],
    );
  }

  /// Tap Tempo button.
  ///
  /// [compact] reduces horizontal padding to save space on phones.
  Widget _tapButton(
    TransportEngine transport,
    AppLocalizations l10n, {
    bool compact = false,
  }) {
    return ElevatedButton(
      onPressed: () => transport.tapTempo(),
      style: ElevatedButton.styleFrom(
        padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 16),
        backgroundColor: Colors.blueGrey.shade800,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      child: Text(
        l10n.transportTapTempo.toUpperCase(),
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
    );
  }

  /// Time signature button — tap to change.
  ///
  /// [compact] hides the sub-label and tightens padding to save horizontal space.
  Widget _timeSigButton(
    BuildContext context,
    TransportEngine transport,
    AppLocalizations l10n, {
    bool compact = false,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _showTimeSigDialog(context, transport),
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 6 : 8,
            vertical: 4,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${transport.timeSigNumerator}/${transport.timeSigDenominator}',
                style: TextStyle(
                  fontSize: compact ? 14 : 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              if (!compact)
                Text(
                  l10n.transportTimeSignature,
                  style: const TextStyle(
                    fontSize: 10,
                    color: Colors.white70,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Opens the project's song form (see [showSongFormPanel]). Lit when
  /// the song form is on, so the bar shows whether the project follows one.
  ///
  /// [compact] shrinks the icon and removes padding to save horizontal space.
  Widget _songFormButton(
    BuildContext context,
    AppLocalizations l10n, {
    bool compact = false,
  }) {
    final active = context.select<SongStructure, bool>((s) => s.isActive);
    return IconButton(
      icon: const Icon(Icons.view_week_outlined),
      tooltip: l10n.transportSongFormTooltip,
      color: active ? Colors.orangeAccent : Colors.grey,
      iconSize: compact ? 18 : 22,
      padding: compact ? EdgeInsets.zero : null,
      constraints:
          compact ? const BoxConstraints(minWidth: 28, minHeight: 28) : null,
      onPressed: () => showSongFormPanel(context),
    );
  }

  /// Metronome on/off icon button.
  ///
  /// [compact] shrinks the icon and removes padding to save horizontal space.
  Widget _metronomeButton(
    TransportEngine transport,
    AppLocalizations l10n, {
    bool compact = false,
  }) {
    return Tooltip(
      message: l10n.transportMetronome,
      child: IconButton(
        icon: Icon(
          transport.metronomeEnabled ? Icons.music_note : Icons.music_off,
        ),
        color: transport.metronomeEnabled ? Colors.amberAccent : Colors.grey,
        iconSize: compact ? 18 : 22,
        padding: compact ? EdgeInsets.zero : null,
        constraints: compact
            ? const BoxConstraints(minWidth: 28, minHeight: 28)
            : null,
        onPressed: () {
          transport.metronomeEnabled = !transport.metronomeEnabled;
        },
      ),
    );
  }

  void _showTimeSigDialog(BuildContext context, TransportEngine transport) {
    showDialog(
      context: context,
      builder: (ctx) => _TimeSigDialog(transport: transport),
    );
  }

  void _showBpmDialog(BuildContext context, TransportEngine transport) {
    final TextEditingController controller = TextEditingController(
      text: '${transport.bpm.round()}',
    );
    final l10n = AppLocalizations.of(context)!;

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.transportBpm),
        content: TextField(
          controller: controller,
          keyboardType:
              const TextInputType.numberWithOptions(decimal: true),
          autofocus: true,
          decoration: InputDecoration(
            hintText: 'e.g. 120',
            suffixText: l10n.transportBpm,
          ),
          onSubmitted: (value) {
            _updateBpm(ctx, transport, value);
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l10n.cancelButton),
          ),
          ElevatedButton(
            onPressed: () {
              _updateBpm(ctx, transport, controller.text);
            },
            child: Text(l10n.actionSave),
          ),
        ],
      ),
    );
  }

  void _updateBpm(
      BuildContext context, TransportEngine transport, String value) {
    final normalizedValue = value.replaceAll(',', '.');
    final bpm = double.tryParse(normalizedValue);
    if (bpm != null && bpm > 0) {
      transport.bpm = bpm.roundToDouble();
    }
    Navigator.pop(context);
  }
}

// ── Time Signature Dialog ────────────────────────────────────────────────────

class _TimeSigDialog extends StatefulWidget {
  const _TimeSigDialog({required this.transport});
  final TransportEngine transport;

  @override
  State<_TimeSigDialog> createState() => _TimeSigDialogState();
}

class _TimeSigDialogState extends State<_TimeSigDialog> {
  late int _num;
  late int _den;

  static const _presets = [
    (2, 4), (3, 4), (4, 4), (5, 4), (6, 4), (7, 4),
    (3, 8), (5, 8), (6, 8), (7, 8), (9, 8), (12, 8),
  ];

  static const _validDens = [2, 4, 8, 16];

  @override
  void initState() {
    super.initState();
    _num = widget.transport.timeSigNumerator;
    _den = widget.transport.timeSigDenominator;
  }

  void _apply(int num, int den) {
    setState(() {
      _num = num;
      _den = den;
    });
    widget.transport.timeSigNumerator = num;
    widget.transport.timeSigDenominator = den;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l10n.transportTimeSignature),
      content: SizedBox(
        width: 320,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // ── Common presets ──────────────────────────────────────────
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _presets.map((p) {
                final selected = _num == p.$1 && _den == p.$2;
                return ChoiceChip(
                  label: Text('${p.$1}/${p.$2}'),
                  selected: selected,
                  onSelected: (_) {
                    _apply(p.$1, p.$2);
                    Navigator.pop(context);
                  },
                );
              }).toList(),
            ),
            const Divider(height: 28),

            // ── Custom picker ───────────────────────────────────────────
            Text(
              l10n.transportTimeSigCustom,
              style: const TextStyle(fontSize: 12, color: Colors.white54),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                // Numerator stepper (1–16)
                _ValueStepper(
                  value: _num,
                  label: l10n.transportTimeSigNumerator,
                  onDecrement:
                      _num > 1 ? () => _apply(_num - 1, _den) : null,
                  onIncrement:
                      _num < 16 ? () => _apply(_num + 1, _den) : null,
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    '/',
                    style: TextStyle(fontSize: 28, color: Colors.white70),
                  ),
                ),
                // Denominator cycles through [2, 4, 8, 16]
                _ValueStepper(
                  value: _den,
                  label: l10n.transportTimeSigDenominator,
                  onDecrement: () {
                    final i = _validDens.indexOf(_den);
                    if (i > 0) _apply(_num, _validDens[i - 1]);
                  },
                  onIncrement: () {
                    final i = _validDens.indexOf(_den);
                    if (i < _validDens.length - 1) {
                      _apply(_num, _validDens[i + 1]);
                    }
                  },
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.actionDone),
        ),
      ],
    );
  }
}

/// A labelled value with − / + arrow buttons.
class _ValueStepper extends StatelessWidget {
  const _ValueStepper({
    required this.value,
    required this.label,
    required this.onDecrement,
    required this.onIncrement,
  });

  final int value;
  final String label;
  final VoidCallback? onDecrement;
  final VoidCallback? onIncrement;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.remove_circle_outline),
              onPressed: onDecrement,
              iconSize: 22,
              color: onDecrement != null ? Colors.white70 : Colors.white24,
            ),
            SizedBox(
              width: 36,
              child: Text(
                '$value',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.add_circle_outline),
              onPressed: onIncrement,
              iconSize: 22,
              color: onIncrement != null ? Colors.white70 : Colors.white24,
            ),
          ],
        ),
        Text(
          label,
          style:
              const TextStyle(fontSize: 10, color: Colors.white54),
        ),
      ],
    );
  }
}

/// Small icon button with hold-to-repeat behaviour.
///
/// [compact] reduces the button size from 28×28 to 22×22, matching the
/// tighter spacing used in the narrow-phone single-row transport bar.
class _NudgeButton extends StatelessWidget {
  const _NudgeButton({
    required this.icon,
    required this.onStart,
    required this.onStop,
    this.compact = false,
  });

  final IconData icon;
  final VoidCallback onStart;
  final VoidCallback onStop;

  /// When true, reduces the button to 22×22 dp with a 14 dp icon.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final size = compact ? 22.0 : 28.0;
    final iconSize = compact ? 14.0 : 16.0;
    return GestureDetector(
      onTapDown: (_) => onStart(),
      onTapUp: (_) => onStop(),
      onTapCancel: onStop,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: Colors.white10,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Icon(icon, size: iconSize, color: Colors.white70),
      ),
    );
  }
}
