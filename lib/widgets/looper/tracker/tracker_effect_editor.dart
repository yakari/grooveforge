import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../models/tracker_effect.dart';

const Color _kCard = Color(0xFF1C1C2A);
const Color _kBorder = Color(0xFF2A2A3F);
const Color _kMuted = Color(0xFF9D9DB0);
const Color _kAccent = Color(0xFF9FE3FF);

/// The name of [command] in words ("Glide to the note").
String trackerCommandName(AppLocalizations l10n, TrackerCommand command) =>
    switch (command) {
      TrackerCommand.arpeggio => l10n.trackerEffectArpeggio,
      TrackerCommand.slideUp => l10n.trackerEffectSlideUp,
      TrackerCommand.slideDown => l10n.trackerEffectSlideDown,
      TrackerCommand.glide => l10n.trackerEffectGlide,
      TrackerCommand.vibrato => l10n.trackerEffectVibrato,
      TrackerCommand.volumeSlide => l10n.trackerEffectVolumeSlide,
      TrackerCommand.setVolume => l10n.trackerEffectSetVolume,
      TrackerCommand.retrigger => l10n.trackerEffectRetrigger,
      TrackerCommand.noteCut => l10n.trackerEffectNoteCut,
      TrackerCommand.noteDelay => l10n.trackerEffectNoteDelay,
    };

/// [effect] as a tracker writes it, three characters: the command digit
/// and the parameter's two ("308", "EC3").
String trackerEffectCode(TrackerEffect effect) =>
    '${effect.code.toRadixString(16)}${effect.param.toRadixString(16).padLeft(2, '0')}'
        .toUpperCase();

/// What [effect] does, in words, with its values ("glides to the note,
/// speed 8").
String trackerEffectSentence(AppLocalizations l10n, TrackerEffect effect) {
  final v = effect.value;
  return switch (effect.command) {
    null => l10n.trackerSayUnknown,
    TrackerCommand.arpeggio => l10n.trackerSayArpeggio(effect.x, effect.y),
    TrackerCommand.slideUp => l10n.trackerSaySlideUp(v),
    TrackerCommand.slideDown => l10n.trackerSaySlideDown(v),
    TrackerCommand.glide => v == 0 ? l10n.trackerSayGlideKeep : l10n.trackerSayGlide(v),
    TrackerCommand.vibrato => l10n.trackerSayVibrato(effect.x, effect.y),
    TrackerCommand.volumeSlide => effect.x > 0
        ? l10n.trackerSayVolumeUp(effect.x)
        : l10n.trackerSayVolumeDown(effect.y),
    TrackerCommand.setVolume => l10n.trackerSaySetVolume(v),
    TrackerCommand.retrigger => l10n.trackerSayRetrigger(v),
    TrackerCommand.noteCut => l10n.trackerSayNoteCut(v),
    TrackerCommand.noteDelay => l10n.trackerSayNoteDelay(v),
  };
}

/// The value a command starts at when picked in the list: something that
/// is heard at once (a major chord, a gentle vibrato…).
int _defaultValue(TrackerCommand command) => switch (command) {
      TrackerCommand.arpeggio => 0x47,
      TrackerCommand.slideUp || TrackerCommand.slideDown => 0x08,
      TrackerCommand.glide => 0x08,
      TrackerCommand.vibrato => 0x44,
      TrackerCommand.volumeSlide => 0x04,
      TrackerCommand.setVolume => 32,
      TrackerCommand.retrigger => 3,
      TrackerCommand.noteCut => 3,
      TrackerCommand.noteDelay => 2,
    };

/// Picks an effect by its name and sets its value with a slider, the
/// hexadecimal code written for the user: the list of the tracker's
/// effects, the chosen one's value(s), what it will do in words, then
/// "Write 308" and "Remove the effect".
///
/// Used in a bottom sheet on touch screens ([showTrackerEffectSheet]) and
/// in the desktop tracker's side panel.
class TrackerEffectEditor extends StatefulWidget {
  /// The effect already on the line, shown picked; null for an empty line.
  final TrackerEffect? initial;

  /// Writes the effect chosen: its command and value (for a two-digit
  /// effect, `x * 16 + y`).
  final void Function(TrackerCommand command, int value) onWrite;

  /// Takes the line's effect away; null hides the button.
  final VoidCallback? onRemove;

  /// Whether the list scrolls on its own (in a sheet) rather than taking
  /// the height it needs (in a panel that scrolls).
  final bool scrollable;

  const TrackerEffectEditor({
    super.key,
    required this.initial,
    required this.onWrite,
    this.onRemove,
    this.scrollable = true,
  });

  @override
  State<TrackerEffectEditor> createState() => _TrackerEffectEditorState();
}

class _TrackerEffectEditorState extends State<TrackerEffectEditor> {
  late TrackerCommand _command;
  late int _value;

  @override
  void initState() {
    super.initState();
    _load(widget.initial);
  }

  @override
  void didUpdateWidget(TrackerEffectEditor old) {
    super.didUpdateWidget(old);
    // The cursor moved to another line: show that line's effect.
    if (old.initial?.beat != widget.initial?.beat ||
        old.initial?.param != widget.initial?.param ||
        old.initial?.code != widget.initial?.code) {
      _load(widget.initial);
    }
  }

  /// Picks [effect]'s command and value, or a glide for an empty line.
  void _load(TrackerEffect? effect) {
    final command = effect?.command;
    _command = command ?? TrackerCommand.glide;
    _value = command == null ? _defaultValue(_command) : effect!.value;
  }

  /// The effect as it would be written, for its code and its sentence.
  TrackerEffect get _preview => TrackerEffect.of(_command, _value, beat: 0, length: 1);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final list = [
      for (final c in TrackerCommand.values) _row(l10n, c),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.scrollable)
          Flexible(child: ListView(shrinkWrap: true, children: list))
        else
          ...list,
        const SizedBox(height: 8),
        ..._valueSliders(l10n),
        const SizedBox(height: 6),
        Text(
          trackerEffectSentence(l10n, _preview),
          style: const TextStyle(color: Colors.white, fontSize: 13),
        ),
        const SizedBox(height: 4),
        Text(l10n.trackerEffectHint,
            style: const TextStyle(color: _kMuted, fontSize: 11)),
        const SizedBox(height: 10),
        Row(
          children: [
            if (widget.onRemove != null)
              TextButton(
                onPressed: widget.onRemove,
                child: Text(l10n.trackerEffectRemove),
              ),
            const Spacer(),
            FilledButton(
              onPressed: () => widget.onWrite(_command, _value),
              child: Text(l10n.trackerEffectWrite(trackerEffectCode(_preview))),
            ),
          ],
        ),
      ],
    );
  }

  /// One effect of the list: its name and its code; tapping picks it.
  Widget _row(AppLocalizations l10n, TrackerCommand c) {
    final picked = c == _command;
    final code = c.sub == null
        ? c.code.toRadixString(16).toUpperCase()
        : 'E${c.sub!.toRadixString(16).toUpperCase()}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: picked ? const Color(0xFF243246) : _kCard,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: picked ? _kAccent : _kBorder),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => setState(() {
            _command = c;
            _value = _defaultValue(c);
          }),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 40),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(trackerCommandName(l10n, c),
                        style: TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: picked ? FontWeight.w700 : FontWeight.w500)),
                  ),
                  Text(code,
                      style: const TextStyle(
                          color: _kMuted, fontSize: 12, fontFamily: 'monospace')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The picked effect's value: one slider, or two for an effect whose
  /// digits mean two things (an arpeggio's two notes, a vibrato's speed
  /// and depth, a volume going up or down).
  List<Widget> _valueSliders(AppLocalizations l10n) {
    if (!_command.twoDigits) {
      return [
        _slider(_label(l10n, 0), _value, _command.maxValue, (v) => _value = v),
      ];
    }
    final x = _value >> 4;
    final y = _value & 0xF;
    if (_command == TrackerCommand.volumeSlide) {
      // Up or down, never both: moving one slider zeroes the other.
      return [
        _slider(l10n.trackerParamUp, x, 15, (v) => _value = v << 4),
        _slider(l10n.trackerParamDown, y, 15, (v) => _value = v),
      ];
    }
    return [
      _slider(_label(l10n, 1), x, 15, (v) => _value = (v << 4) | y),
      _slider(_label(l10n, 2), y, 15, (v) => _value = (x << 4) | v),
    ];
  }

  /// The label of the picked command's value: [digit] 0 for a whole
  /// value, 1 and 2 for the first and second digit.
  String _label(AppLocalizations l10n, int digit) => switch (_command) {
        TrackerCommand.arpeggio => digit == 1 ? l10n.trackerParamFirst : l10n.trackerParamSecond,
        TrackerCommand.vibrato => digit == 1 ? l10n.trackerParamSpeed : l10n.trackerParamDepth,
        TrackerCommand.setVolume => l10n.trackerParamVolume,
        TrackerCommand.retrigger ||
        TrackerCommand.noteCut ||
        TrackerCommand.noteDelay =>
          l10n.trackerParamTicks,
        _ => l10n.trackerParamSpeed,
      };

  /// A labelled slider from 0 to [max], its value shown in decimal and in
  /// the hexadecimal the tracker writes.
  Widget _slider(String label, int value, int max, ValueChanged<int> set) {
    final hex = value.toRadixString(16).toUpperCase().padLeft(max > 15 ? 2 : 1, '0');
    return Row(
      children: [
        SizedBox(
          width: 96,
          child: Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: _kMuted, fontSize: 12)),
        ),
        Expanded(
          child: Slider(
            value: value.toDouble().clamp(0, max.toDouble()),
            max: max.toDouble(),
            divisions: max,
            onChanged: (v) => setState(() => set(v.round())),
          ),
        ),
        SizedBox(
          width: 52,
          child: Text('$value · $hex',
              textAlign: TextAlign.right,
              style: const TextStyle(
                  color: Colors.white, fontSize: 12, fontFamily: 'monospace')),
        ),
      ],
    );
  }
}

/// Opens the effect list in a bottom sheet, for the line the cursor is on;
/// [onWrite] and [onRemove] act on that line and the sheet closes.
Future<void> showTrackerEffectSheet(
  BuildContext context, {
  required TrackerEffect? initial,
  required void Function(TrackerCommand command, int value) onWrite,
  required VoidCallback? onRemove,
}) {
  final l10n = AppLocalizations.of(context)!;
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: const Color(0xFF16161E),
    builder: (sheet) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.of(sheet).size.height * 0.9,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.trackerEffectsTitle,
                  style: const TextStyle(
                      color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Flexible(
                child: TrackerEffectEditor(
                  initial: initial,
                  onWrite: (c, v) {
                    onWrite(c, v);
                    Navigator.of(sheet).pop();
                  },
                  onRemove: onRemove == null
                      ? null
                      : () {
                          onRemove();
                          Navigator.of(sheet).pop();
                        },
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
