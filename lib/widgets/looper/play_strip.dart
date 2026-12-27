import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/app_localizations.dart';
import '../../models/keyboard_display_config.dart';
import '../../models/plugin_instance.dart';
import '../../services/audio_engine.dart';
import '../../services/rack_state.dart';
import '../virtual_piano.dart';

// ── Design tokens (the looper's own) ─────────────────────────────────────────

const _kBg = Color(0xFF16161E);
const _kBorder = Color(0xFF2A2A3F);
const _kLabel = Color(0xFF9D9DB0);
const _kAccent = Color(0xFF56E39F);

/// Height of the strip while folded: one line that opens it.
const double _kFoldedHeight = 48;

/// Dead space between the keys and the keyboard's scroll bar, as a GF
/// Keyboard's default ([ScrollbarGapOption.normal]).
const double _kScrollbarGap = 16;

/// How many keys in all a count of white keys makes, for the size menu:
/// the GF Keyboard's own choices.
const Map<int, int> _kKeyCounts = {15: 25, 22: 37, 29: 49, 52: 88};

/// Sends one MIDI message (status, then its two data bytes) into the app as
/// if a controller had played it.
typedef MidiMessageSink = void Function(int status, int data1, int data2);

/// The bottom of the looper's page on a phone: a keyboard to play, and so
/// record, one instrument of the rack without going back to it.
///
/// Folded, it is a single line ("Play · Chip"); open, it shows the
/// instrument picker and a keyboard. Its notes go into the app through
/// [onMidi], the way a hardware controller's do, on the instrument's
/// channel: they reach the instrument through its MIDI FX, scale lock and
/// cables, and the looper records them as it would a controller's.
class LooperPlayStrip extends StatefulWidget {
  /// Where the keyboard's notes go.
  final MidiMessageSink onMidi;

  /// Creates the strip, sending its notes to [onMidi].
  const LooperPlayStrip({super.key, required this.onMidi});

  @override
  State<LooperPlayStrip> createState() => _LooperPlayStripState();
}

class _LooperPlayStripState extends State<LooperPlayStrip> {
  /// Whether the keyboard shows.
  bool _open = false;

  /// The slot id of the instrument the keyboard plays, as picked; null (or
  /// gone from the rack) falls back to the rack's first instrument.
  String? _pickedId;

  /// The notes held on a sound track's keyboard: a sound track has no MIDI
  /// channel whose keys could light up, so the strip keeps its own.
  final ValueNotifier<Set<int>> _soundNotes = ValueNotifier(const {});

  @override
  void dispose() {
    _soundNotes.dispose();
    super.dispose();
  }

  /// The instruments the strip can play: the rack's modules with a MIDI
  /// channel, then the sound tracks that have a Chip to play on. A Vocoder
  /// takes its notes by slot, not by channel, so it is left out.
  List<PluginInstance> _instruments(RackState rack) => [
    for (final p in rack.plugins)
      if (p.midiChannel > 0) p,
    for (final v in rack.soundVoices)
      if (!rack.isSoundVoiceSilent(v.id)) v,
  ];

  /// The instrument the keyboard plays among [instruments].
  PluginInstance? _target(List<PluginInstance> instruments) {
    if (instruments.isEmpty) return null;
    return instruments.where((p) => p.id == _pickedId).firstOrNull ??
        instruments.first;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final rack = context.watch<RackState>();
    final instruments = _instruments(rack);
    final target = _target(instruments);

    return DecoratedBox(
      decoration: const BoxDecoration(
        color: _kBg,
        border: Border(top: BorderSide(color: _kBorder)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _header(l10n, instruments, target),
          if (_open && target != null) _keyboard(target),
        ],
      ),
    );
  }

  /// The strip's line: what it plays, and the button that opens or folds
  /// it. Folded, the whole line opens it.
  Widget _header(
    AppLocalizations l10n,
    List<PluginInstance> instruments,
    PluginInstance? target,
  ) {
    final line = SizedBox(
      height: _kFoldedHeight,
      child: Row(
        children: [
          const SizedBox(width: 12),
          const Icon(Icons.piano, size: 20, color: _kAccent),
          const SizedBox(width: 8),
          Text(
            l10n.looperPlayStripPlay,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 10),
          // The rest of the line, so the buttons below sit at its end.
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: _picker(l10n, instruments, target),
            ),
          ),
          if (_open && target != null)
            IconButton(
              tooltip: l10n.kbConfigTitle,
              icon: const Icon(Icons.tune, size: 20, color: Colors.white70),
              onPressed: () => _showSizeDialog(l10n),
            ),
          IconButton(
            tooltip: _open ? l10n.looperPlayStripClose : l10n.looperPlayStripOpen,
            icon: Icon(
              _open ? Icons.expand_more : Icons.expand_less,
              color: Colors.white70,
            ),
            onPressed: target == null ? null : _toggle,
          ),
        ],
      ),
    );
    if (_open || target == null) return line;
    return InkWell(onTap: _toggle, child: line);
  }

  /// Opens or folds the keyboard.
  void _toggle() => setState(() => _open = !_open);

  /// The instrument the keyboard plays, as a menu of the rack's
  /// instruments; a sentence when the rack has none.
  Widget _picker(
    AppLocalizations l10n,
    List<PluginInstance> instruments,
    PluginInstance? target,
  ) {
    if (target == null) {
      return Text(
        l10n.looperPlayStripNoInstrument,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: _kLabel, fontSize: 12),
      );
    }
    return PopupMenuButton<String>(
      tooltip: l10n.looperPlayStripPick,
      onSelected: (id) => setState(() => _pickedId = id),
      itemBuilder: (_) => [
        for (final p in instruments)
          PopupMenuItem(value: p.id, child: Text(p.shownName)),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: _kAccent.withValues(alpha: 0.4)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                target.shownName,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
            ),
            const Icon(Icons.arrow_drop_down, size: 18, color: _kLabel),
          ],
        ),
      ),
    );
  }

  /// The keyboard, lit by the notes sounding on [target]'s channel (its
  /// own, a loop's, a controller's), at the size set in its dialog.
  Widget _keyboard(PluginInstance target) {
    final engine = context.read<AudioEngine>();
    final rack = context.read<RackState>();
    final channel = (target.midiChannel - 1).clamp(0, 15);
    final sound = rack.isSoundVoice(target.id);
    // A sound track takes its notes by id, straight from the strip, and
    // the looper records them under it; the rest goes in on its channel.
    final MidiMessageSink send = sound
        ? (status, a, b) => _playOnSound(rack, target.id, status, a, b)
        : widget.onMidi;
    return ListenableBuilder(
      listenable: Listenable.merge([
        engine.playStripKeysToShow,
        engine.playStripKeyHeight,
        engine.pianoKeysToShow,
        engine.playStripVerticalAction,
        engine.playStripHorizontalAction,
        engine.verticalGestureAction,
        engine.horizontalGestureAction,
      ]),
      builder: (context, _) => SizedBox(
        height: engine.playStripKeyHeight.value.pianoPixelHeight +
            _kScrollbarGap,
        child: _piano(engine, channel, send, sound ? _soundNotes : null),
      ),
    );
  }

  /// Plays one message on the sound track [voiceId] and lights its keys.
  void _playOnSound(RackState rack, String voiceId, int status, int a, int b) {
    rack.playOnSoundVoice(voiceId, status, a, b);
    final command = status & 0xF0;
    if (command == 0x90 && b > 0) {
      _soundNotes.value = {..._soundNotes.value, a};
    } else if (command == 0x80 || command == 0x90) {
      _soundNotes.value = {..._soundNotes.value}..remove(a);
    }
  }

  /// The piano itself, on [channel], sending to [send]; lit by [lit] when
  /// given (a sound track's keys), else by the channel's notes.
  Widget _piano(
    AudioEngine engine,
    int channel,
    MidiMessageSink send,
    ValueNotifier<Set<int>>? lit,
  ) {
    final keys = engine.playStripKeysToShow.value;
    return ValueListenableBuilder<Set<int>>(
        valueListenable: lit ?? engine.channels[channel].activeNotes,
        builder: (context, active, _) => VirtualPiano(
          activeNotes: active,
          keysToShow: keys > 0 ? keys : engine.pianoKeysToShow.value,
          scrollbarGap: _kScrollbarGap,
          // The gestures set in the strip's dialog, else the app's own.
          verticalAction: engine.playStripVerticalAction.value ??
              engine.verticalGestureAction.value,
          horizontalAction: engine.playStripHorizontalAction.value ??
              engine.horizontalGestureAction.value,
          scrollMemoryKey: 'looper-play-strip',
          onNotePressed: (note, touch) =>
              send(0x90 | channel, note, _velocity(engine, touch)),
          onNoteReleased: (note) => send(0x80 | channel, note, 0),
          // Bends and vibrato go out as a controller's would: a pitch bend
          // (14 bits, low byte first), a control change.
          onPitchBend: (value) =>
              send(0xE0 | channel, value & 0x7F, (value >> 7) & 0x7F),
          onControlChange: (cc, value) =>
              send(0xB0 | channel, _controller(engine, cc), value),
          onInteractingChanged: engine.updateGestureState,
        ),
    );
  }

  /// Opens the keyboard's settings, as on a GF Keyboard: how many keys
  /// show, how tall they are, and what sliding a finger up and down or
  /// across them does. Kept as preferences of the app, since they suit a
  /// screen and a player rather than a song.
  void _showSizeDialog(AppLocalizations l10n) {
    final engine = context.read<AudioEngine>();
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.kbConfigTitle),
        content: ListenableBuilder(
          listenable: Listenable.merge([
            engine.playStripKeysToShow,
            engine.playStripKeyHeight,
            engine.playStripVerticalAction,
            engine.playStripHorizontalAction,
          ]),
          builder: (ctx, _) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _settingRow(l10n.kbConfigKeysToShow, _keysMenu(l10n, engine)),
              _settingRow(l10n.kbConfigKeyHeight, _heightMenu(l10n, engine)),
              _settingRow(
                l10n.kbConfigVertGesture,
                _gestureMenu(
                  l10n,
                  engine.playStripVerticalAction,
                  engine.verticalGestureAction.value,
                  // Glissando only makes sense across the keys.
                  const [GestureAction.none, GestureAction.pitchBend, GestureAction.vibrato],
                ),
              ),
              _settingRow(
                l10n.kbConfigHorizGesture,
                _gestureMenu(
                  l10n,
                  engine.playStripHorizontalAction,
                  engine.horizontalGestureAction.value,
                  GestureAction.values,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(MaterialLocalizations.of(ctx).closeButtonLabel),
          ),
        ],
      ),
    );
  }

  /// One line of the size dialog: its [label], then its [menu].
  Widget _settingRow(String label, Widget menu) => Row(
    children: [
      Expanded(child: Text(label)),
      const SizedBox(width: 12),
      menu,
    ],
  );

  /// How many keys show: the app's default for keyboards, or one of a GF
  /// Keyboard's counts.
  Widget _keysMenu(AppLocalizations l10n, AudioEngine engine) {
    final global = engine.pianoKeysToShow.value;
    return DropdownButton<int>(
      value: engine.playStripKeysToShow.value,
      items: [
        DropdownMenuItem(
          value: 0,
          child: Text(l10n.kbConfigKeysDefault(_kKeyCounts[global] ?? global)),
        ),
        for (final entry in _kKeyCounts.entries)
          DropdownMenuItem(
            value: entry.key,
            child: Text(l10n.kbConfigKeysCount(entry.value)),
          ),
      ],
      onChanged: (v) => engine.playStripKeysToShow.value = v ?? 0,
    );
  }

  /// A gesture's choices, as on a GF Keyboard: the app's default (named
  /// after [global]), then [choices]. Saved in [setting].
  Widget _gestureMenu(
    AppLocalizations l10n,
    ValueNotifier<GestureAction?> setting,
    GestureAction global,
    List<GestureAction> choices,
  ) {
    return DropdownButton<GestureAction?>(
      value: setting.value,
      items: [
        DropdownMenuItem(
          value: null,
          child: Text(l10n.kbConfigDefault(_actionLabel(l10n, global))),
        ),
        for (final action in choices)
          DropdownMenuItem(value: action, child: Text(_actionLabel(l10n, action))),
      ],
      onChanged: (v) => setting.value = v,
    );
  }

  /// The name of a gesture's [action].
  String _actionLabel(AppLocalizations l10n, GestureAction action) =>
      switch (action) {
        GestureAction.none => l10n.actionNone,
        GestureAction.pitchBend => l10n.actionPitchBend,
        GestureAction.vibrato => l10n.actionVibrato,
        GestureAction.glissando => l10n.actionGlissando,
      };

  /// How tall the keys are, as a GF Keyboard's.
  Widget _heightMenu(AppLocalizations l10n, AudioEngine engine) {
    final labels = {
      KeyHeightOption.small: l10n.keyHeightSmall,
      KeyHeightOption.normal: l10n.keyHeightNormal,
      KeyHeightOption.large: l10n.keyHeightLarge,
      KeyHeightOption.extraLarge: l10n.keyHeightExtraLarge,
    };
    return DropdownButton<KeyHeightOption>(
      value: engine.playStripKeyHeight.value,
      items: [
        for (final entry in labels.entries)
          DropdownMenuItem(value: entry.key, child: Text(entry.value)),
      ],
      onChanged: (v) {
        if (v != null) engine.playStripKeyHeight.value = v;
      },
    );
  }

  /// The controller a gesture's [cc] goes out on: the vibrato gesture's
  /// CC 1 goes where the preferences send aftertouch, as on a GF Keyboard.
  int _controller(AudioEngine engine, int cc) =>
      cc == 1 ? engine.aftertouchDestCc.value : cc;

  /// The velocity of a key: the one read from the touch, unless the
  /// preferences fix one ([AudioEngine.pianoVelocity]).
  int _velocity(AudioEngine engine, int touch) {
    final fixed = engine.pianoVelocity.value;
    return fixed > 0 ? fixed : touch;
  }
}
