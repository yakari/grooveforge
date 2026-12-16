import 'dart:io';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/file_picker_service.dart';
import 'package:flutter_midi_command/flutter_midi_command.dart';
import 'package:grooveforge/services/midi_service.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/models/usb_direct_output_status.dart';
import '../screens/cc_preferences.dart';
import 'package:grooveforge/services/cc_labels.dart';
import 'package:grooveforge/services/cc_mapping_service.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter/services.dart' show rootBundle;
import '../l10n/app_localizations.dart';
import '../services/locale_provider.dart';
import '../services/display_density.dart';
import '../services/audio_input_ffi.dart';
import 'latency_probe_screen.dart';
import 'usb_audio_debug_screen.dart';
import '../widgets/usb_direct_output_help.dart';
import '../widgets/midi_device_picker_dialog.dart';
import '../widgets/credits_dialog.dart';
import '../constants/distribution.dart';
import '../services/donation_pitch.dart';
import '../widgets/liberapay_button.dart';
import '../widgets/play_tip_dialog.dart';
import '../services/play_tips.dart';
import 'package:url_launcher/url_launcher.dart';
import '../widgets/sound_library_card.dart';
import '../services/vst_host_service.dart';
import 'dart:async';

/// The main settings interface for GrooveForge.
///
/// Provides user controls for:
/// - MIDI device connection and disconnection.
/// - Soundfont (`.sf2`) loading, managing, and unloading.
/// - Core synthesizer preferences including scale lock modes (Classic vs Jam),
///   notation format, and piano key visibility.
/// - Interactive gesture mapping (e.g., assigning vertical swipes to Pitch Bend).
/// - Global app state reset.
class PreferencesScreen extends StatefulWidget {
  const PreferencesScreen({super.key});

  @override
  State<PreferencesScreen> createState() => _PreferencesScreenState();
}

class _PreferencesScreenState extends State<PreferencesScreen> {
  MidiDevice? _connectedDevice;
  /// App version and build number, or null until package info has loaded
  /// (a localized "Loading..." placeholder is shown meanwhile).
  String? _appVersion;

  /// Whether the About card offers the Liberapay button (true) or a link to
  /// the website (false, on Play Store installs and iOS). Null until package
  /// info has loaded, so a Play install never shows the button, even for a
  /// frame.
  bool? _donationLinkAllowed;

  /// The joke shown next to the Liberapay button, drawn anew each time
  /// Preferences opens. Null until loaded, and on builds without the button.
  String? _donationPitch;

  /// The tips Google Play can sell, on the Play Store build. Empty everywhere
  /// else, and on Play until the products exist in Play Console; the support
  /// row is then left out and only the website row shows.
  List<PlayTip> _playTips = const [];

  @override
  void initState() {
    super.initState();
    _checkConnectedDevices();
    _loadVersionInfo();
  }

  Future<void> _loadVersionInfo() async {
    final info = await PackageInfo.fromPlatform();
    if (mounted) {
      setState(() {
        _appVersion = '${info.version}+${info.buildNumber}';
        _donationLinkAllowed =
            donationLinkAllowed(installerStore: info.installerStore);
      });
      if (_donationLinkAllowed == true) _drawDonationPitch();
      if (_donationLinkAllowed == false) _loadPlayTips();
    }
  }

  /// Asks Google Play for the tips it can sell, and draws a joke for the
  /// support row if there are any.
  Future<void> _loadPlayTips() async {
    final tips = await PlayTips.load();
    if (!mounted || tips.isEmpty) return;
    setState(() => _playTips = tips);
    _drawDonationPitch();
  }

  /// Lets the user pick a tip, sends it to Google Play, and says how it went.
  Future<void> _offerPlayTip() async {
    final tip = await showPlayTipDialog(context, _playTips);
    if (tip == null || !mounted) return;
    final outcome = await PlayTips.purchase(tip);
    if (!mounted) return;
    final message = _tipOutcomeMessage(AppLocalizations.of(context)!, outcome);
    if (message == null) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  /// What to tell the user after a tip, or null when they cancelled.
  String? _tipOutcomeMessage(AppLocalizations loc, PlayTipOutcome outcome) {
    switch (outcome) {
      case PlayTipOutcome.purchased:
        return loc.tipThanks;
      case PlayTipOutcome.pending:
        return loc.tipPending;
      case PlayTipOutcome.failed:
        return loc.tipFailed;
      case PlayTipOutcome.cancelled:
        return null;
    }
  }

  /// Loads the pitch file for the current language and draws one line.
  Future<void> _drawDonationPitch() async {
    final language = Localizations.localeOf(context).languageCode;
    final pitches = await DonationPitches.load(rootBundle, language);
    if (!mounted) return;
    setState(() => _donationPitch = pitches.draw(Random()));
  }

  /// Opens [url] in the browser, outside the app.
  void _openExternal(String url) {
    launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  /// The About card's support row on F-Droid, GitHub and desktop builds: a
  /// random joke from the pitch files and Liberapay's button. The fixed
  /// subtitle stands in until the joke has loaded.
  Widget _buildDonationTile(AppLocalizations loc) {
    return ListTile(
      leading: const Icon(Icons.volunteer_activism_outlined, color: Colors.grey),
      title: Text(loc.donateTitle),
      subtitle: Text(_donationPitch ?? loc.donateSubtitle),
      trailing: LiberapayButton(onPressed: () => _openExternal(kLiberapayUrl)),
      onTap: () => _openExternal(kLiberapayUrl),
    );
  }

  /// The About card's support row on the Play Store build: the same joke as
  /// the Liberapay row, and a button that opens the tip choices. Play does
  /// not allow a link to Liberapay, so tips go through Google Play Billing.
  Widget _buildPlayTipTile(AppLocalizations loc) {
    return ListTile(
      leading: const Icon(Icons.volunteer_activism_outlined, color: Colors.grey),
      title: Text(loc.donateTitle),
      subtitle: Text(_donationPitch ?? loc.tipDialogBody),
      trailing: FilledButton.tonal(
        onPressed: _offerPlayTip,
        child: Text(loc.tipButton),
      ),
      onTap: _offerPlayTip,
    );
  }

  /// The About card's row on Play Store installs and iOS, where the donation
  /// button is not allowed: a link to the website's home page.
  Widget _buildWebsiteTile(AppLocalizations loc) {
    final language = Localizations.localeOf(context).languageCode;
    return ListTile(
      leading: const Icon(Icons.public, color: Colors.grey),
      title: Text(loc.websiteTitle),
      subtitle: Text(loc.websiteSubtitle),
      trailing: const Icon(Icons.open_in_new),
      onTap: () => _openExternal(websiteUrlFor(language)),
    );
  }

  void _checkConnectedDevices() {
    final midiService = context.read<MidiService>();
    Future.microtask(() async {
      final devs = await midiService.devices;
      if (!mounted) return;

      for (var device in devs) {
        if (device.connected) {
          setState(() {
            _connectedDevice = device;
          });
          break;
        }
      }
    });
  }

  /// Opens the MIDI device picker, which also searches for Bluetooth
  /// controllers while it is open, and remembers the device picked.
  Future<void> _showMidiDevicesDialog() async {
    final device = await showDialog<MidiDevice>(
      context: context,
      builder: (_) =>
          MidiDevicePickerDialog(connectedDevice: _connectedDevice),
    );
    if (device == null || !mounted) return;
    setState(() => _connectedDevice = device);
  }

  Future<void> _loadSoundfont() async {
    final path = await FilePickerService.pickFile(
      context: context,
      allowedExtensions: ['sf2', 'SF2'],
    );

    if (path != null) {
      File file = File(path);
      if (!mounted) return;
      await context.read<AudioEngine>().loadSoundfont(file);
    }
  }

  void _showChangelogDialog() {
    showDialog(
      context: context,
      builder: (context) {
        final loc = AppLocalizations.of(context)!;
        final isFrench = Localizations.localeOf(context).languageCode == 'fr';
        final changelogAsset = isFrench ? 'CHANGELOG.fr.md' : 'CHANGELOG.md';

        return AlertDialog(
          backgroundColor: Colors.grey[900],
          title: Text(loc.changelogDialogTitle),
          content: SizedBox(
            width: 600,
            height: 500,
            child: FutureBuilder<String>(
              future: rootBundle.loadString(changelogAsset),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(child: Text(loc.errorLoadingChangelog));
                }
                return Markdown(
                  data: snapshot.data ?? '',
                  styleSheet: MarkdownStyleSheet(
                    h1: const TextStyle(color: Colors.blueAccent),
                    h2: const TextStyle(color: Colors.blueAccent),
                    h3: const TextStyle(color: Colors.deepPurpleAccent),
                    p: const TextStyle(color: Colors.white70),
                  ),
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(loc.closeButton),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: AppBar(title: Text(loc.preferencesTitle)),
      body: SafeArea(
        // Android 15+ runs the app edge-to-edge (targetSdk 36), so system bars and
        // display cutouts overlap the window. top is false because the AppBar
        // already covers the status-bar inset.
        top: false,
        child: ListView(
          padding: const EdgeInsets.all(16.0),
          children: [
            // ======== LANGUAGE SECTION ========
            Text(
              loc.languageTitle,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.lightBlueAccent,
              ),
            ),
            const SizedBox(height: 8),
            Card(
              child: Consumer<LocaleProvider>(
                builder: (context, localeProvider, _) {
                  return _ResponsivePreferenceRow(
                    icon: const Icon(
                      Icons.language,
                      color: Colors.lightBlueAccent,
                    ),
                    title: loc.languageTitle,
                    subtitle: loc.languageSubtitle,
                    trailing: DropdownButton<Locale?>(
                      value: localeProvider.locale,
                      items: [
                        DropdownMenuItem(
                          value: null,
                          child: Text(loc.languageSystem),
                        ),
                        const DropdownMenuItem(
                          value: Locale('en'),
                          child: Text('English'),
                        ),
                        const DropdownMenuItem(
                          value: Locale('fr'),
                          child: Text('Français'),
                        ),
                      ],
                      onChanged: (val) {
                        localeProvider.setLocale(val);
                      },
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 32),

            // ======== DISPLAY SECTION ========
            Text(
              loc.displaySection,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.tealAccent,
              ),
            ),
            const SizedBox(height: 8),
            Card(
              child: Consumer<DisplayDensity>(
                builder: (context, density, _) => _ResponsivePreferenceRow(
                  icon: const Icon(Icons.density_small, color: Colors.tealAccent),
                  title: loc.compactModeTitle,
                  subtitle: loc.compactModeSubtitle,
                  trailing: Switch(
                    value: density.compact,
                    onChanged: density.setCompact,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 32),

            Text(
              loc.midiConnectionSection,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.blueAccent,
              ),
            ),
            const SizedBox(height: 8),
            Card(
              child: ListTile(
                leading: const Icon(Icons.cable, color: Colors.blue),
                title: Text(loc.connectMidiDevice),
                subtitle: Text(_connectedDevice?.name ?? loc.notConnected),
                trailing: const Icon(Icons.chevron_right),
                onTap: _showMidiDevicesDialog,
              ),
            ),
            const SizedBox(height: 32),

            Text(
              loc.soundfontsSection,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.deepPurpleAccent,
              ),
            ),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.add, color: Colors.deepPurple),
                    title: Text(loc.loadSoundfont),
                    onTap: _loadSoundfont,
                  ),
                  const Divider(height: 1),
                  Consumer<AudioEngine>(
                    builder: (context, engine, child) {
                      return ValueListenableBuilder<int>(
                        valueListenable: engine.stateNotifier,
                        builder: (context, _, child) {
                          if (engine.loadedSoundfonts.isEmpty) {
                            return Padding(
                              padding: const EdgeInsets.all(16.0),
                              child: Text(loc.noSoundfontsLoaded),
                            );
                          }
                          // Sort: Put default soundfont at the top
                          final sortedPaths = List<String>.from(
                            engine.loadedSoundfonts,
                          );
                          sortedPaths.sort((a, b) {
                            bool isADefault = a.endsWith('default_soundfont.sf2');
                            bool isBDefault = b.endsWith('default_soundfont.sf2');
                            if (isADefault && !isBDefault) return -1;
                            if (!isADefault && isBDefault) return 1;
                            return a.compareTo(b);
                          });

                          return ListView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: sortedPaths.length,
                            itemBuilder: (context, index) {
                              String path = sortedPaths[index];
                              bool isDefault = path.endsWith(
                                'default_soundfont.sf2',
                              );
                              String filename =
                                  isDefault
                                      ? loc.defaultSoundfont
                                      : path.split(kIsWeb ? '/' : Platform.pathSeparator).last;
                              return ListTile(
                                leading: Icon(
                                  Icons.piano,
                                  color: isDefault ? Colors.blue : Colors.grey,
                                ),
                                title: Text(
                                  filename,
                                  style: TextStyle(
                                    fontWeight:
                                        isDefault
                                            ? FontWeight.bold
                                            : FontWeight.normal,
                                  ),
                                ),
                                subtitle: Text(
                                  path,
                                  style: const TextStyle(fontSize: 10),
                                ),
                                trailing:
                                    isDefault
                                        ? null
                                        : IconButton(
                                          icon: const Icon(
                                            Icons.delete,
                                            color: Colors.redAccent,
                                          ),
                                          onPressed: () {
                                            engine.unloadSoundfont(path);
                                          },
                                        ),
                              );
                            },
                          );
                        },
                      );
                    },
                  ),
                ],
              ),
            ),
            if (!kIsWeb) ...[
              const SizedBox(height: 16),
              Text(
                loc.soundLibraryTitle,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const SoundLibraryCard(),
            ],
            const SizedBox(height: 32),
            // ======== AUDIO INPUT SECTION ========
            Text(
              loc.micSelectionTitle,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.pinkAccent,
              ),
            ),
            const SizedBox(height: 8),
            Card(
              child: Consumer<AudioEngine>(
                builder: (context, engine, _) {
                  return Column(
                    children: [
                      FutureBuilder<List<dynamic>>(
                        future:
                            (!kIsWeb && Platform.isAndroid)
                                ? engine.getAndroidInputDevices()
                                : engine.getAvailableMicrophones(),
                        builder: (context, snapshot) {
                          final List<dynamic> devices = snapshot.data ?? [];
                          return ValueListenableBuilder<int>(
                            valueListenable: engine.vocoderInputDeviceIndex,
                            builder: (context, deviceIndex, _) {
                              return ValueListenableBuilder<int>(
                                valueListenable:
                                    engine.vocoderInputAndroidDeviceId,
                                builder: (context, androidId, _) {
                                  String currentName = loc.micSelectionDefault;
                                  if ((!kIsWeb && Platform.isAndroid)) {
                                    final dev = devices
                                        .cast<dynamic>()
                                        .firstWhere(
                                          (d) => (d as Map)['id'] == androidId,
                                          orElse: () => null,
                                        );
                                    if (dev != null) {
                                      currentName = (dev as Map)['name'];
                                    }
                                  } else if (deviceIndex >= 0 &&
                                      deviceIndex < devices.length) {
                                    currentName = devices[deviceIndex] as String;
                                  }

                                  final bool valueMissing =
                                      (!kIsWeb && Platform.isAndroid)
                                          ? (androidId != -1 &&
                                              !devices.any(
                                                (d) =>
                                                    (d as Map)['id'] == androidId,
                                              ))
                                          : (deviceIndex != -1 &&
                                              deviceIndex >= devices.length);

                                  return _ResponsivePreferenceRow(
                                    icon: const Icon(
                                      Icons.mic,
                                      color: Colors.pinkAccent,
                                    ),
                                    title: loc.micSelectionDevice,
                                    subtitle:
                                        valueMissing
                                            ? loc.audioDeviceDisconnected
                                            : currentName,
                                    trailing: DropdownButton<int>(
                                      value:
                                          (!kIsWeb && Platform.isAndroid)
                                              ? androidId
                                              : deviceIndex,
                                      items: [
                                        DropdownMenuItem(
                                          value: -1,
                                          child: Text(loc.micSelectionDefault),
                                        ),
                                        if (valueMissing)
                                          DropdownMenuItem(
                                            value:
                                                (!kIsWeb && Platform.isAndroid)
                                                    ? androidId
                                                    : deviceIndex,
                                            child: Text(
                                              loc.audioDeviceDisconnected,
                                            ),
                                          ),
                                        ...List.generate(devices.length, (i) {
                                          final device = devices[i];
                                          final int val =
                                              (!kIsWeb && Platform.isAndroid)
                                                  ? (device as Map)['id']
                                                  : i;
                                          final String name =
                                              (!kIsWeb && Platform.isAndroid)
                                                  ? (device as Map)['name']
                                                  : device as String;
                                          return DropdownMenuItem(
                                            value: val,
                                            child: Text(name),
                                          );
                                        }),
                                      ],
                                      onChanged: (val) {
                                        if (val != null) {
                                          if ((!kIsWeb && Platform.isAndroid)) {
                                            engine
                                                .vocoderInputAndroidDeviceId
                                                .value = val;
                                            final selected = devices
                                                .cast<dynamic>()
                                                .firstWhere(
                                                  (d) => (d as Map)['id'] == val,
                                                  orElse: () => null,
                                                );
                                            debugPrint(
                                              'GrooveForge: Selected device: ${selected?['name']} (ID: $val)',
                                            );
                                            if (selected != null &&
                                                (selected
                                                        as Map)['isBluetooth'] ==
                                                    true) {
                                              AudioEngine.audioConfigChannel
                                                  .invokeMethod(
                                                    'startBluetoothSco',
                                                  );
                                            } else {
                                              AudioEngine.audioConfigChannel
                                                  .invokeMethod(
                                                    'stopBluetoothSco',
                                                  );
                                            }
                                          } else {
                                            engine.vocoderInputDeviceIndex.value =
                                                val;
                                          }
                                          engine.stateNotifier.value++;
                                        }
                                      },
                                    ),
                                  );
                                },
                              );
                            },
                          );
                        },
                      ),
                      const Divider(height: 1),
                      Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.graphic_eq,
                                  color: Colors.pinkAccent,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                Text(loc.micSelectionLevel),
                              ],
                            ),
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 8.0),
                              child: _MicLevelMeter(),
                            ),
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 32),
            // ======== AUDIO OUTPUT SECTION ========
            Text(
              loc.audioOutputTitle,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.pinkAccent,
              ),
            ),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: [
                  Consumer<AudioEngine>(
                    builder: (context, engine, _) {
                      return FutureBuilder<List<Map<String, dynamic>>>(
                        future: engine.getAndroidOutputDevices(),
                        builder: (context, snapshot) {
                          final devices = snapshot.data ?? [];
                          return ValueListenableBuilder<int>(
                            valueListenable: engine.vocoderOutputAndroidDeviceId,
                            builder: (context, androidId, _) {
                              String currentName = loc.audioOutputDefault;
                              final dev = devices.firstWhere(
                                (d) => d['id'] == androidId,
                                orElse: () => <String, dynamic>{},
                              );
                              if (dev.isNotEmpty) {
                                currentName = dev['name'] as String;
                              }

                              final bool valueMissing =
                                  androidId != -1 &&
                                  !devices.any((d) => d['id'] == androidId);

                              return _ResponsivePreferenceRow(
                                icon: const Icon(
                                  Icons.headset,
                                  color: Colors.pinkAccent,
                                ),
                                title: loc.audioOutputDevice,
                                subtitle:
                                    valueMissing
                                        ? loc.audioDeviceDisconnected
                                        : currentName,
                                trailing: DropdownButton<int>(
                                  value: androidId,
                                  items: [
                                    DropdownMenuItem(
                                      value: -1,
                                      child: Text(loc.audioOutputDefault),
                                    ),
                                    if (valueMissing)
                                      DropdownMenuItem(
                                        value: androidId,
                                        child: Text(loc.audioDeviceDisconnected),
                                      ),
                                    ...devices.map((device) {
                                      return DropdownMenuItem(
                                        value: device['id'] as int,
                                        child: Text(device['name'] as String),
                                      );
                                    }),
                                  ],
                                  onChanged: (val) {
                                    if (val != null) {
                                      engine.vocoderOutputAndroidDeviceId.value = val;
                                      engine.stateNotifier.value++;
                                    }
                                  },
                                ),
                              );
                            },
                          );
                        },
                      );
                    },
                  ),
                  // Android only: the fallback exists because Android plays
                  // to one USB audio device at a time.
                  if (!kIsWeb && Platform.isAndroid) ...[
                    const Divider(height: 1),
                    const _UsbDirectOutputTile(),
                  ],
                  // The output's delay is measured here, next to the output
                  // it belongs to. Not Android-gated: the probe runs wherever
                  // the native audio library does, and a desktop reading is a
                  // useful baseline to compare a phone against.
                  if (!kIsWeb) ...[
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(
                        Icons.graphic_eq,
                        color: Colors.pinkAccent,
                      ),
                      title: Text(loc.latencyProbeTitle),
                      subtitle: Text(loc.latencyProbeSubtitle),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const LatencyProbeScreen(),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 32),

            Text(
              loc.routingControlSection,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.teal,
              ),
            ),
            const SizedBox(height: 8),
            Card(
              child: ListTile(
                leading: const Icon(Icons.tune, color: Colors.teal),
                title: Text(loc.ccMappingPreferences),
                subtitle: Text(loc.ccMappingPreferencesSubtitle),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const CcPreferencesScreen(),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 32),

            Text(
              loc.keyGesturesSection,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.orange,
              ),
            ),
            const SizedBox(height: 8),
            Card(
              child: Consumer<AudioEngine>(
                builder: (context, engine, _) {
                  return Column(
                    children: [
                      ValueListenableBuilder<GestureAction>(
                        valueListenable: engine.verticalGestureAction,
                        builder: (context, action, _) {
                          return _ResponsivePreferenceRow(
                            icon: const Icon(Icons.height, color: Colors.orange),
                            title: loc.verticalInteraction,
                            subtitle: loc.verticalInteractionSubtitle,
                            trailing: DropdownButton<GestureAction>(
                              value: action,
                              items: [
                                DropdownMenuItem(
                                  value: GestureAction.none,
                                  child: Text(loc.actionNone),
                                ),
                                DropdownMenuItem(
                                  value: GestureAction.pitchBend,
                                  child: Text(loc.actionPitchBend),
                                ),
                                DropdownMenuItem(
                                  value: GestureAction.vibrato,
                                  child: Text(loc.actionVibrato),
                                ),
                              ],
                              onChanged: (val) {
                                if (val != null) {
                                  engine.verticalGestureAction.value = val;
                                  engine.stateNotifier.value++;
                                }
                              },
                            ),
                          );
                        },
                      ),
                      const Divider(height: 1),
                      ValueListenableBuilder<GestureAction>(
                        valueListenable: engine.horizontalGestureAction,
                        builder: (context, action, _) {
                          return _ResponsivePreferenceRow(
                            icon: const Icon(
                              Icons.unfold_more,
                              color: Colors.blue,
                            ),
                            title: loc.horizontalInteraction,
                            subtitle: loc.horizontalInteractionSubtitle,
                            trailing: DropdownButton<GestureAction>(
                              value: action,
                              items: [
                                DropdownMenuItem(
                                  value: GestureAction.none,
                                  child: Text(loc.actionNone),
                                ),
                                DropdownMenuItem(
                                  value: GestureAction.pitchBend,
                                  child: Text(loc.actionPitchBend),
                                ),
                                DropdownMenuItem(
                                  value: GestureAction.vibrato,
                                  child: Text(loc.actionVibrato),
                                ),
                                DropdownMenuItem(
                                  value: GestureAction.glissando,
                                  child: Text(loc.actionGlissando),
                                ),
                              ],
                              onChanged: (val) {
                                if (val != null) {
                                  engine.horizontalGestureAction.value = val;
                                  engine.stateNotifier.value++;
                                }
                              },
                            ),
                          );
                        },
                      ),
                    ],
                  );
                },
              ),
            ),
            const SizedBox(height: 32),

            Text(
              loc.virtualPianoDisplaySection,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.orange,
              ),
            ),
            const SizedBox(height: 8),
            Card(
              child: Consumer<AudioEngine>(
                builder: (context, engine, _) {
                  return ValueListenableBuilder<int>(
                    valueListenable: engine.pianoKeysToShow,
                    builder: (context, keysToShow, _) {
                      return _ResponsivePreferenceRow(
                        icon: const Icon(Icons.piano, color: Colors.orange),
                        title: loc.visibleKeysTitle,
                        subtitle: loc.visibleKeysSubtitle,
                        trailing: DropdownButton<int>(
                          value: [15, 22, 29, 52].contains(keysToShow) ? keysToShow : 22,
                          items: [
                            DropdownMenuItem(value: 15, child: Text(loc.keys25)),
                            DropdownMenuItem(value: 22, child: Text(loc.keys37)),
                            DropdownMenuItem(value: 29, child: Text(loc.keys49)),
                            DropdownMenuItem(value: 52, child: Text(loc.keys88)),
                          ],
                          onChanged: (val) {
                            if (val != null) {
                              engine.pianoKeysToShow.value = val;
                              engine.stateNotifier.value++;
                            }
                          },
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            // How hard the on-screen keys play: from the touch position, or
            // one fixed strength (0 means "from the touch").
            Card(
              child: Consumer<AudioEngine>(
                builder: (context, engine, _) {
                  return ValueListenableBuilder<int>(
                    valueListenable: engine.pianoVelocity,
                    builder: (context, velocity, _) {
                      return _ResponsivePreferenceRow(
                        icon: const Icon(Icons.touch_app, color: Colors.orange),
                        title: loc.pianoVelocityTitle,
                        subtitle: loc.pianoVelocitySubtitle,
                        trailing: DropdownButton<int>(
                          value: [0, 64, 100, 127].contains(velocity)
                              ? velocity
                              : 0,
                          items: [
                            DropdownMenuItem(
                                value: 0, child: Text(loc.pianoVelocityTouch)),
                            DropdownMenuItem(
                                value: 64, child: Text(loc.pianoVelocitySoft)),
                            DropdownMenuItem(
                                value: 100,
                                child: Text(loc.pianoVelocityMedium)),
                            DropdownMenuItem(
                                value: 127, child: Text(loc.pianoVelocityLoud)),
                          ],
                          onChanged: (val) {
                            if (val != null) engine.pianoVelocity.value = val;
                          },
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Card(
              child: Consumer<AudioEngine>(
                builder: (context, engine, _) {
                  return ValueListenableBuilder<String>(
                    valueListenable: engine.notationFormat,
                    builder: (context, format, _) {
                      return _ResponsivePreferenceRow(
                        icon: const Icon(
                          Icons.music_note,
                          color: Colors.blueGrey,
                        ),
                        title: loc.notationFormatTitle,
                        subtitle: loc.notationFormatSubtitle,
                        trailing: DropdownButton<String>(
                          value: ['Standard', 'Solfege'].contains(format) ? format : 'Standard',
                          items: [
                            DropdownMenuItem(
                              value: 'Standard',
                              child: Text(loc.notationStandard),
                            ),
                            DropdownMenuItem(
                              value: 'Solfege',
                              child: Text(loc.notationSolfege),
                            ),
                          ],
                          onChanged: (val) {
                            if (val != null) {
                              engine.notationFormat.value = val;
                              // Forces _saveState
                              engine.stateNotifier.value++;
                            }
                          },
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Card(
              child: Consumer<AudioEngine>(
                builder: (context, engine, _) {
                  return ValueListenableBuilder<bool>(
                    valueListenable: engine.autoScrollEnabled,
                    builder: (context, autoScroll, _) {
                      return _ResponsivePreferenceRow(
                        icon: const Icon(
                          Icons.unfold_more,
                          color: Colors.greenAccent,
                        ),
                        title: loc.synthAutoScrollTitle,
                        subtitle: loc.synthAutoScrollSubtitle,
                        trailing: Switch(
                          value: autoScroll,
                          onChanged: (val) {
                            engine.autoScrollEnabled.value = val;
                            engine.stateNotifier.value++;
                          },
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Card(
              child: Consumer<AudioEngine>(
                builder: (context, engine, _) {
                  return ValueListenableBuilder<bool>(
                    valueListenable: engine.collapseRackWhileDragging,
                    builder: (context, collapse, _) {
                      return _ResponsivePreferenceRow(
                        icon: const Icon(
                          Icons.unfold_less,
                          color: Colors.greenAccent,
                        ),
                        title: loc.prefsCollapseRackOnDragTitle,
                        subtitle: loc.prefsCollapseRackOnDragSubtitle,
                        trailing: Switch(
                          value: collapse,
                          onChanged: (val) =>
                              engine.collapseRackWhileDragging.value = val,
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Card(
              child: Consumer<AudioEngine>(
                builder: (context, engine, _) {
                  return ValueListenableBuilder<bool>(
                    valueListenable: engine.patchCablesInLanes,
                    builder: (context, inLanes, _) {
                      return _ResponsivePreferenceRow(
                        icon: const Icon(
                          Icons.alt_route,
                          color: Colors.greenAccent,
                        ),
                        title: loc.prefsPatchCablesInLanesTitle,
                        subtitle: loc.prefsPatchCablesInLanesSubtitle,
                        trailing: Switch(
                          value: inLanes,
                          onChanged: (val) =>
                              engine.patchCablesInLanes.value = val,
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Card(
              child: Consumer<AudioEngine>(
                builder: (context, engine, _) {
                  return ValueListenableBuilder<int>(
                    valueListenable: engine.aftertouchDestCc,
                    builder: (context, destCc, _) {
                      final List<DropdownMenuItem<int>> ccItems = [];
                      for (int i = 0; i <= 127; i++) {
                        if (CcMappingService.standardGmCcs.containsKey(i)) {
                          final name = gmCcLabel(loc, i)!;
                          ccItems.add(
                            DropdownMenuItem(
                              value: i,
                              child: Text(loc.ccTargetEffectFormat(name, i)),
                            ),
                          );
                        }
                      }
                      return _ResponsivePreferenceRow(
                        icon: const Icon(Icons.waves, color: Colors.teal),
                        title: loc.aftertouchEffectTitle,
                        subtitle: loc.aftertouchEffectSubtitle,
                        alwaysStackTrailing: true,
                        trailing: DropdownButton<int>(
                          isExpanded: true,
                          value: ccItems.any((item) => item.value == destCc) ? destCc : 1,
                          items: ccItems,
                          menuMaxHeight: 300,
                          onChanged: (val) {
                            if (val != null) {
                              engine.aftertouchDestCc.value = val;
                              engine.stateNotifier.value++;
                            }
                          },
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            const Divider(height: 40),

            // ======== VST3 SECTION (desktop only) ========
            if (!kIsWeb && !Platform.isAndroid && !Platform.isIOS) ...[
              Text(
                loc.rackAddVstSectionLabel,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Colors.tealAccent,
                ),
              ),
              const SizedBox(height: 8),
              Card(
                child: _Vst3ScanTile(),
              ),
              const Divider(height: 40),
            ],

            Text(
              loc.aboutSection,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: Colors.grey,
              ),
            ),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.info_outline, color: Colors.grey),
                    title: Text(loc.versionTitle),
                    trailing: Text(
                      _appVersion ?? loc.prefsVersionLoading,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: Colors.blueAccent,
                      ),
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.history, color: Colors.grey),
                    title: Text(loc.viewChangelogTitle),
                    subtitle: Text(loc.viewChangelogSubtitle),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: _showChangelogDialog,
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.favorite_border, color: Colors.grey),
                    title: Text(loc.creditsTitle),
                    subtitle: Text(loc.creditsSubtitle),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => showCreditsDialog(context),
                  ),
                  // Play Store installs and iOS get the website instead of the
                  // donation button: their store rules forbid an outside
                  // donation link (see distribution.dart). The Play build
                  // adds optional tips through Google Play Billing.
                  if (_donationLinkAllowed == true) ...[
                    const Divider(height: 1),
                    _buildDonationTile(loc),
                  ],
                  if (_playTips.isNotEmpty) ...[
                    const Divider(height: 1),
                    _buildPlayTipTile(loc),
                  ],
                  if (_donationLinkAllowed == false) ...[
                    const Divider(height: 1),
                    _buildWebsiteTile(loc),
                  ],
                  if (!kIsWeb && Platform.isAndroid) ...[
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.usb, color: Colors.grey),
                      title: Text(loc.usbAudioDebugTitle),
                      subtitle: Text(loc.usbAudioDebugSubtitle),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const UsbAudioDebugScreen(),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 8),
            const Divider(height: 40),

            Consumer<AudioEngine>(
              builder: (context, engine, _) {
                return ElevatedButton.icon(
                  onPressed: () => _showResetConfirmation(context, engine),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red.withValues(alpha: 0.1),
                    foregroundColor: Colors.redAccent,
                    side: const BorderSide(color: Colors.redAccent),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                  icon: const Icon(Icons.restore),
                  label: Text(loc.resetPreferencesButton),
                );
              },
            ),

            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }

  void _showResetConfirmation(BuildContext context, AudioEngine engine) {
    showDialog(
      context: context,
      builder: (context) {
        final loc = AppLocalizations.of(context)!;
        return AlertDialog(
          backgroundColor: Colors.grey[900],
          title: Text(loc.resetPreferencesDialogTitle),
          content: Text(loc.resetPreferencesDialogBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(loc.cancelButton),
            ),
            ElevatedButton(
              onPressed: () async {
                Navigator.pop(context);
                await engine.resetAllPreferences();
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.redAccent,
              ),
              child: Text(loc.resetEverythingButton),
            ),
          ],
        );
      },
    );
  }
}

/// A reusable list item component specifically for preferences.
///
/// It intelligently adapts its layout based on screen width.
/// - On wider screens: Displays the icon, text, and control side-by-side [Row].
/// - On narrow screens (like unrotated smartphones): Stacks the control below the text [Column]
///   to prevent clipping and ensure touch targets remain large enough.
/// - [alwaysStackTrailing]: when true, always uses the stacked layout (e.g. long subtitle +
///   wide dropdown that do not fit beside each other even on desktop).
class _ResponsivePreferenceRow extends StatelessWidget {
  final Widget icon;
  final String title;
  final String subtitle;
  final Widget trailing;

  /// Forces the control below the title/subtitle regardless of width.
  final bool alwaysStackTrailing;

  const _ResponsivePreferenceRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.trailing,
    this.alwaysStackTrailing = false,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final useStackedLayout =
            alwaysStackTrailing || constraints.maxWidth < 450;

        if (useStackedLayout) {
          return Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 16.0,
              vertical: 12.0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    icon,
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: const TextStyle(fontSize: 16)),
                          Text(
                            subtitle,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.grey,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: DropdownButtonHideUnderline(child: trailing),
                ),
              ],
            ),
          );
        } else {
          return Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 16.0,
              vertical: 8.0,
            ),
            child: Row(
              children: [
                icon,
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: const TextStyle(fontSize: 16)),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          fontSize: 12,
                          color: Colors.grey,
                        ),
                      ),
                    ],
                  ),
                ),
                trailing,
              ],
            ),
          );
        }
      },
    );
  }
}

/// Preference row for the optional direct USB output (Android only).
///
/// A switch, a one-line explanation of when it is useful, and — while the
/// switch is on — a live status line. The status matters more than usual here:
/// the feature depends on hardware and on a USB permission dialog, and without
/// it "on but silent" could mean a declined permission, an unsupported DAC, or
/// simply that Android already plays through USB and nothing is needed.
class _UsbDirectOutputTile extends StatefulWidget {
  const _UsbDirectOutputTile();

  @override
  State<_UsbDirectOutputTile> createState() => _UsbDirectOutputTileState();
}

class _UsbDirectOutputTileState extends State<_UsbDirectOutputTile> {
  /// How often the status is re-read while the switch is on. USB events settle
  /// over about a second, so a faster refresh would show nothing new.
  static const _pollInterval = Duration(seconds: 1);

  Timer? _pollTimer;
  UsbDirectOutputStatus _status = UsbDirectOutputStatus.unavailable;

  late final AudioEngine _engine;

  @override
  void initState() {
    super.initState();
    _engine = context.read<AudioEngine>();
    _engine.usbDirectOutputEnabled.addListener(_onEnabledChanged);
    _onEnabledChanged();
  }

  @override
  void dispose() {
    _engine.usbDirectOutputEnabled.removeListener(_onEnabledChanged);
    _pollTimer?.cancel();
    super.dispose();
  }

  /// Polls only while enabled; the status of a switched-off feature is "off".
  void _onEnabledChanged() {
    _pollTimer?.cancel();
    _pollTimer = null;
    if (!_engine.usbDirectOutputEnabled.value) {
      if (mounted) setState(() => _status = UsbDirectOutputStatus.unavailable);
      return;
    }
    _refresh();
    _pollTimer = Timer.periodic(_pollInterval, (_) => _refresh());
  }

  Future<void> _refresh() async {
    final status = await _engine.getUsbDirectOutputStatus();
    if (mounted) setState(() => _status = status);
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    return ValueListenableBuilder<bool>(
      valueListenable: _engine.usbDirectOutputEnabled,
      builder: (context, enabled, _) {
        final statusText = enabled ? _statusText(loc) : null;
        return _ResponsivePreferenceRow(
          icon: const Icon(Icons.usb, color: Colors.pinkAccent),
          title: loc.usbDirectOutputTitle,
          subtitle: statusText == null
              ? loc.usbDirectOutputSubtitle
              : '${loc.usbDirectOutputSubtitle}\n$statusText',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                icon: const Icon(Icons.help_outline),
                tooltip: loc.usbDirectOutputHelpTooltip,
                onPressed: () => showUsbDirectOutputHelp(context),
              ),
              Switch(value: enabled, onChanged: _onSwitchChanged),
            ],
          ),
        );
      },
    );
  }

  /// Preference key remembering that the explanation was shown once.
  static const _helpSeenKey = 'usb_direct_output_help_seen';

  /// Applies the switch, and explains the feature the first time it is
  /// turned on: its effect depends on hardware and a USB permission dialog,
  /// so switching it on without knowing what to expect is confusing.
  Future<void> _onSwitchChanged(bool value) async {
    _engine.usbDirectOutputEnabled.value = value;
    if (!value) return;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_helpSeenKey) ?? false) return;
    await prefs.setBool(_helpSeenKey, true);
    if (mounted) showUsbDirectOutputHelp(context);
  }

  /// One localized line describing [_status], or null when there is nothing
  /// to add to the subtitle (the plugin has not reported yet).
  String? _statusText(AppLocalizations loc) {
    final device = _status.deviceLabel ?? loc.usbDirectOutputUnknownDevice;
    switch (_status.state) {
      case UsbDirectOutputState.off:
        return null;
      case UsbDirectOutputState.noDevice:
        return loc.usbDirectOutputStatusNoDevice;
      case UsbDirectOutputState.androidRoutes:
        return loc.usbDirectOutputStatusAndroidRoutes;
      case UsbDirectOutputState.permission:
        return loc.usbDirectOutputStatusPermission(device);
      case UsbDirectOutputState.denied:
        return loc.usbDirectOutputStatusDenied(device);
      case UsbDirectOutputState.active:
        return loc.usbDirectOutputStatusActive(
          device,
          _status.sampleRate,
          _status.bits,
        );
      case UsbDirectOutputState.unsupported:
        return loc.usbDirectOutputStatusUnsupported(device);
      case UsbDirectOutputState.error:
        return loc.usbDirectOutputStatusError(device);
    }
  }
}

class _MicLevelMeter extends StatefulWidget {
  const _MicLevelMeter();

  @override
  State<_MicLevelMeter> createState() => _MicLevelMeterState();
}

class _MicLevelMeterState extends State<_MicLevelMeter> {
  Timer? _timer;
  double _level = 0.0;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 50), (timer) {
      if (mounted) {
        final newLevel = AudioInputFFI().getInputPeakLevel();
        if ((newLevel - _level).abs() > 0.01 || newLevel == 0) {
          setState(() {
            _level = newLevel;
          });
        }
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          height: 8,
          width: double.infinity,
          decoration: BoxDecoration(
            color: Colors.white10,
            borderRadius: BorderRadius.circular(4),
          ),
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: _level.clamp(0.0, 1.0),
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    Colors.greenAccent,
                    Colors.yellowAccent,
                    if (_level > 0.8) Colors.redAccent else Colors.yellowAccent,
                  ],
                ),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

// ─── VST3 Scanner tile ────────────────────────────────────────────────────────

class _Vst3ScanTile extends StatefulWidget {
  @override
  State<_Vst3ScanTile> createState() => _Vst3ScanTileState();
}

class _Vst3ScanTileState extends State<_Vst3ScanTile> {
  bool _scanning = false;
  String? _result;

  Future<void> _scan(BuildContext context) async {
    final l10n = AppLocalizations.of(context)!;
    final vstSvc = context.read<VstHostService>();
    if (!vstSvc.isSupported) return;

    setState(() {
      _scanning = true;
      _result = null;
    });

    try {
      await vstSvc.initialize();
      final paths = await vstSvc.scanPluginPaths(VstHostService.defaultSearchPaths);
      setState(() {
        _result = paths.isEmpty
            ? l10n.vst3ScanNoneFound
            : l10n.vst3ScanFound(paths.length);
        _scanning = false;
      });
    } catch (e) {
      setState(() {
        _result = l10n.vst3ScanError(e.toString());
        _scanning = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final vstSvc = context.read<VstHostService>();

    return ListTile(
      leading: const Icon(Icons.search, color: Colors.tealAccent),
      title: Text(l10n.vst3ScanTitle),
      subtitle: Text(_result ?? l10n.vst3ScanSubtitle),
      trailing: _scanning
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : vstSvc.isSupported
              ? const Icon(Icons.chevron_right)
              : const Icon(Icons.block, color: Colors.white38),
      onTap: vstSvc.isSupported && !_scanning ? () => _scan(context) : null,
    );
  }
}
