import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';

const Color _kBar = Color(0xFF16161E);
const Color _kBorder = Color(0xFF2A2A3F);
const Color _kMuted = Color(0xFF9D9DB0);

/// Which page of the pad is open.
enum _PadPage { note, volume }

/// The tracker's pad on a touch screen, under the lines: what the
/// computer keyboard does on a desktop.
///
/// - **Note**: an octave of piano keys, the octave down and up, a note-off
///   ("=== off"), Clear, and how many lines the cursor moves after each
///   entry.
/// - **Volume**: a slider from 0 to 64 and the button that writes it on the
///   cursor's note.
/// - **Effect…**: opens the list of effects, picked in words.
class TrackerPad extends StatefulWidget {
  /// The octave the piano keys play (C-4 is middle C).
  final int octave;

  /// The volume the Volume page writes, 0-64.
  final int volume;

  /// Lines the cursor moves after each entry.
  final int step;

  /// Whether the volume reads in hexadecimal.
  final bool hex;

  /// Whether the screen is short (a phone on its side): smaller keys.
  final bool compact;

  final ValueChanged<int> onOctave;
  final ValueChanged<int> onVolume;
  final ValueChanged<int> onStep;

  /// Writes the MIDI note [pitch] on the cursor's line.
  final ValueChanged<int> onNote;

  /// Writes a note-off on the cursor's line.
  final VoidCallback onOff;

  /// Empties the cursor's cell.
  final VoidCallback onClear;

  /// Writes [volume] on the cursor's note.
  final VoidCallback onWriteVolume;

  /// Opens the effects.
  final VoidCallback onEffect;

  const TrackerPad({
    super.key,
    required this.octave,
    required this.volume,
    required this.step,
    required this.hex,
    required this.compact,
    required this.onOctave,
    required this.onVolume,
    required this.onStep,
    required this.onNote,
    required this.onOff,
    required this.onClear,
    required this.onWriteVolume,
    required this.onEffect,
  });

  @override
  State<TrackerPad> createState() => _TrackerPadState();
}

class _TrackerPadState extends State<TrackerPad> {
  _PadPage _page = _PadPage.note;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      decoration: const BoxDecoration(
        color: _kBar,
        border: Border(top: BorderSide(color: _kBorder)),
      ),
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _tabs(l10n),
          const SizedBox(height: 4),
          if (_page == _PadPage.note) ..._notePage(l10n) else _volumePage(l10n),
        ],
      ),
    );
  }

  /// Note, Volume, and Effect… which opens the list straight away.
  Widget _tabs(AppLocalizations l10n) => Row(children: [
        // A narrow phone wraps the chips rather than cutting them.
        Expanded(
          child: Wrap(spacing: 6, runSpacing: 4, children: [
            _tab(l10n.trackerPadNote, _PadPage.note),
            _tab(l10n.trackerPadVolume, _PadPage.volume),
            ActionChip(
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              label: Text(l10n.trackerPadEffect, style: const TextStyle(fontSize: 12)),
              onPressed: widget.onEffect,
            ),
          ]),
        ),
        PopupMenuButton<int>(
          tooltip: l10n.trackerStepTooltip,
          initialValue: widget.step,
          onSelected: widget.onStep,
          itemBuilder: (_) => [
            for (var n = 0; n <= 8; n++)
              PopupMenuItem(value: n, child: Text(l10n.trackerStep(n))),
          ],
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            child: Text(l10n.trackerStepShort(widget.step),
                style: const TextStyle(color: Colors.white, fontSize: 12)),
          ),
        ),
      ]);

  /// A page of the pad as a chip, lit when open.
  Widget _tab(String label, _PadPage page) => ChoiceChip(
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        showCheckmark: false,
        label: Text(label, style: const TextStyle(fontSize: 12)),
        selected: _page == page,
        onSelected: (_) => setState(() => _page = page),
      );

  /// The piano keys, then the octave, the note-off and Clear.
  List<Widget> _notePage(AppLocalizations l10n) => [
        SizedBox(
          height: widget.compact ? 46 : 64,
          child: _OctaveKeys(
            base: (widget.octave + 1) * 12,
            onNote: widget.onNote,
          ),
        ),
        const SizedBox(height: 4),
        Row(children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: l10n.trackerOctaveDown,
            icon: const Icon(Icons.remove, size: 18),
            color: Colors.white,
            onPressed: widget.octave > 0 ? () => widget.onOctave(widget.octave - 1) : null,
          ),
          Text(l10n.trackerOctave(widget.octave),
              style: const TextStyle(color: Colors.white, fontSize: 12)),
          IconButton(
            visualDensity: VisualDensity.compact,
            tooltip: l10n.trackerOctaveUp,
            icon: const Icon(Icons.add, size: 18),
            color: Colors.white,
            onPressed: widget.octave < 8 ? () => widget.onOctave(widget.octave + 1) : null,
          ),
          Expanded(
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: 6,
              runSpacing: 4,
              children: [
                OutlinedButton(
                  style: _smallButton,
                  onPressed: widget.onOff,
                  child: Text(l10n.trackerOff, style: const TextStyle(fontFamily: 'monospace')),
                ),
                OutlinedButton(
                  style: _smallButton,
                  onPressed: widget.onClear,
                  child: Text(l10n.trackerClear),
                ),
              ],
            ),
          ),
        ]),
      ];

  /// The volume slider and the button that writes it.
  Widget _volumePage(AppLocalizations l10n) {
    final shown = widget.hex
        ? widget.volume.toRadixString(16).toUpperCase().padLeft(2, '0')
        : '${widget.volume}';
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Slider(
          value: widget.volume.toDouble(),
          max: 64,
          divisions: 64,
          label: shown,
          onChanged: (v) => widget.onVolume(v.round()),
        ),
        Row(children: [
          Expanded(
            child: Text(l10n.trackerVolumeHint,
                style: const TextStyle(color: _kMuted, fontSize: 11)),
          ),
          FilledButton(
            onPressed: widget.onWriteVolume,
            child: Text(l10n.trackerVolumeWrite(shown)),
          ),
        ]),
      ],
    );
  }
}

/// A pad button that takes no more room than its label.
final ButtonStyle _smallButton = OutlinedButton.styleFrom(
  visualDensity: VisualDensity.compact,
  padding: const EdgeInsets.symmetric(horizontal: 10),
  minimumSize: const Size(0, 34),
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
);

/// One octave of piano keys, from [base] (a C): seven white keys with the
/// five black ones over them, and the C of the next octave.
class _OctaveKeys extends StatelessWidget {
  final int base;
  final ValueChanged<int> onNote;

  const _OctaveKeys({required this.base, required this.onNote});

  /// The white keys' semitones from C, the next C included.
  static const List<int> _white = [0, 2, 4, 5, 7, 9, 11, 12];

  /// The black keys' semitones from C, by the white key they follow.
  static const Map<int, int> _black = {0: 1, 1: 3, 3: 6, 4: 8, 5: 10};

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final key = box.maxWidth / _white.length;
      return Stack(children: [
        Row(children: [
          for (final s in _white)
            SizedBox(
              width: key,
              child: _key(s, white: true),
            ),
        ]),
        for (final e in _black.entries)
          Positioned(
            left: key * (e.key + 1) - key * 0.3,
            width: key * 0.6,
            top: 0,
            height: box.maxHeight * 0.58,
            child: _key(e.value, white: false),
          ),
      ]);
    });
  }

  /// The key [semitone] above [base].
  Widget _key(int semitone, {required bool white}) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 1),
        child: Material(
          color: white ? const Color(0xFFE8E8EE) : const Color(0xFF26262F),
          borderRadius: BorderRadius.circular(4),
          child: InkWell(
            key: ValueKey('tracker-key-${base + semitone}'),
            borderRadius: BorderRadius.circular(4),
            onTap: () => onNote(base + semitone),
          ),
        ),
      );
}
