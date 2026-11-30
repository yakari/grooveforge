import '../../l10n/app_localizations.dart';
import '../../models/plugin_instance.dart';
import '../../services/looper_engine.dart';
import 'gfpa_label.dart';

/// Labels the MIDI Looper uses for instruments and its own state, shared by
/// its front panel and its back (diagnostic) panel.

/// The name an instrument shows in the looper: its module name, as on its
/// rack header (custom name first).
String looperInstrumentName(AppLocalizations l10n, PluginInstance plugin) =>
    gfpaSlotHeaderName(l10n, plugin);

/// The name of an instrument with its MIDI channel, e.g. "Keyboard · ch 2",
/// so two instruments of the same type can be told apart.
String looperInstrumentLabel(AppLocalizations l10n, PluginInstance plugin) =>
    l10n.looperInstrumentOnChannel(
      looperInstrumentName(l10n, plugin),
      plugin.midiChannel,
    );

/// One sentence saying what the looper in [session] is doing, in words a
/// musician understands. [filterName] is the instrument the looper records
/// alone, or null when it records every instrument.
String looperStateSentence(
  AppLocalizations l10n,
  LooperSession session, {
  String? filterName,
}) {
  final hasTracks = session.hasCompletedTracks;
  return switch (session.state) {
    LooperState.idle =>
      hasTracks ? l10n.looperStateIdleWithTracks : l10n.looperStateIdle,
    LooperState.armed => l10n.looperStateArmed,
    LooperState.waitingToRecord => l10n.looperStateWaitingToRecord,
    LooperState.recording =>
      filterName == null
          ? l10n.looperStateRecording
          : l10n.looperStateRecordingOnly(filterName),
    LooperState.waitingForBar => l10n.looperStateWaitingForBar,
    LooperState.playing => l10n.looperStatePlaying,
    LooperState.waitingForOverdub => l10n.looperStateWaitingForOverdub,
    LooperState.overdubbing => l10n.looperStateOverdubbing,
  };
}
