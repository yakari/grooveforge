// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'GrooveForge Synth';

  @override
  String get loadingText => 'Initializing Synth Engine...';

  @override
  String get preferencesTitle => 'Preferences';

  @override
  String get midiConnectionSection => 'MIDI Connection';

  @override
  String get connectMidiDevice => 'Connect MIDI Device';

  @override
  String get notConnected => 'Not connected';

  @override
  String get selectMidiDeviceDialogTitle => 'Select MIDI Device';

  @override
  String get midiNewDeviceDetected => 'New MIDI Device Detected';

  @override
  String midiConnectNewDevicePrompt(String deviceName) {
    return 'Connect to $deviceName?';
  }

  @override
  String get midiBluetoothScanning => 'Searching for Bluetooth MIDI devices...';

  @override
  String get midiBluetoothOff =>
      'Bluetooth is off. Turn it on to find wireless MIDI devices.';

  @override
  String get midiBluetoothPermissionDenied =>
      'GrooveForge needs the Nearby devices permission to find Bluetooth MIDI devices.';

  @override
  String get midiBluetoothOpenSettings => 'Open settings';

  @override
  String get midiBluetoothRetry => 'Retry';

  @override
  String get midiNoDevicesFound =>
      'No MIDI device found. Plug in a USB controller or switch on a Bluetooth MIDI one.';

  @override
  String get midiDeviceConnected => 'Connected';

  @override
  String midiConnectFailed(String deviceName) {
    return 'Could not connect to $deviceName.';
  }

  @override
  String get actionConnect => 'Connect';

  @override
  String get actionIgnore => 'Ignore';

  @override
  String get soundfontsSection => 'Soundfonts';

  @override
  String get loadSoundfont => 'Load Soundfont (.sf2)';

  @override
  String get noSoundfontsLoaded => 'No soundfonts loaded.';

  @override
  String get defaultSoundfont => 'Default soundfont';

  @override
  String get routingControlSection => 'Routing & Control';

  @override
  String get ccMappingPreferences => 'CC Mapping Preferences';

  @override
  String get ccMappingPreferencesSubtitle =>
      'Map hardware knobs to GM Effects and System Actions';

  @override
  String get keyGesturesSection => 'Key Gestures';

  @override
  String get verticalInteraction => 'Vertical Interaction (default)';

  @override
  String get verticalInteractionSubtitle =>
      'Swipe up/down on a key — overridable per slot';

  @override
  String get horizontalInteraction => 'Horizontal Interaction (default)';

  @override
  String get horizontalInteractionSubtitle =>
      'Slide left/right on a key — overridable per slot';

  @override
  String get actionSave => 'SAVE';

  @override
  String get actionDone => 'Done';

  @override
  String chNumber(int channel) {
    return 'CH $channel';
  }

  @override
  String get patchLoadSoundfont => 'Load a soundfont from preferences';

  @override
  String get patchDefaultSoundfont => 'Default soundfont';

  @override
  String get patchSoundfontNoneMidiOnly => 'None (MIDI only)';

  @override
  String get rackSlotKeyboardMidiOnlyShort => 'MIDI only';

  @override
  String patchUnknownProgram(int program) {
    return 'Unknown Program $program';
  }

  @override
  String patchBank(int bank) {
    return 'Bank $bank';
  }

  @override
  String get ccTitle => 'CC Mapping Preferences';

  @override
  String get ccActiveMappings => 'Active Mappings';

  @override
  String get ccAddMapping => 'Add Mapping';

  @override
  String get ccWaitingForEvents => 'Waiting for incoming MIDI events...';

  @override
  String ccLastEventCC(int cc, int val) {
    return 'Last Event: CC $cc (Value: $val)';
  }

  @override
  String ccLastEventNote(String type, int note, int velocity) {
    return 'Last Event: $type Note $note (Velocity: $velocity)';
  }

  @override
  String ccReceivedOnChannel(int channel) {
    return 'Received on Channel $channel';
  }

  @override
  String get ccInstructions =>
      'Move a slider or play a note on your MIDI hardware controller to instantly identify its internal event data here.';

  @override
  String get ccNoMappings =>
      'No custom mappings defined.\nClick below to add one.';

  @override
  String ccUnknownSequence(int cc) {
    return 'CC $cc';
  }

  @override
  String get ccRoutingAllChannels => 'All Channels';

  @override
  String get ccRoutingSameAsIncoming => 'Same as Incoming';

  @override
  String ccRoutingChannel(int channel) {
    return 'Channel $channel';
  }

  @override
  String ccMappingHardwareToTarget(int incoming, String targetName) {
    return 'Hardware CC $incoming ➔ Mapped to $targetName';
  }

  @override
  String ccMappingRouting(String channelStr) {
    return 'Routing: $channelStr';
  }

  @override
  String get ccNewMappingTitle => 'New CC Mapping';

  @override
  String get ccIncomingLabel => 'Incoming Hardware CC (e.g., 20)';

  @override
  String get ccTargetEffectLabel => 'Target GM Effect';

  @override
  String get ccTargetChannelLabel => 'Target Channel';

  @override
  String get ccSaveBinding => 'Save Binding';

  @override
  String get ccMuteChannelsLabel => 'Channels to mute/unmute';

  @override
  String ccMuteChannelsSummary(String channels) {
    return 'Channels: $channels';
  }

  @override
  String get ccMuteNoChannels => 'No channels selected';

  @override
  String ccTargetEffectFormat(String name, int cc) {
    return '$name (CC $cc)';
  }

  @override
  String get actionNone => 'None';

  @override
  String get actionPitchBend => 'Pitch Bend';

  @override
  String get actionVibrato => 'Vibrato';

  @override
  String get actionGlissando => 'Glissando';

  @override
  String get virtualPianoDisplaySection => 'Virtual Piano Display';

  @override
  String get visibleKeysTitle => 'Default Key Count';

  @override
  String get visibleKeysSubtitle =>
      'Number of white keys shown when no per-slot override is set';

  @override
  String get pianoVelocityTitle => 'Key velocity';

  @override
  String get pianoVelocitySubtitle =>
      'How hard the on-screen keys play. By touch: the closer to the front edge of the key, the louder.';

  @override
  String get pianoVelocityTouch => 'By touch';

  @override
  String get pianoVelocitySoft => 'Soft';

  @override
  String get pianoVelocityMedium => 'Medium';

  @override
  String get pianoVelocityLoud => 'Loud';

  @override
  String get keys25 => '25 keys (15 white)';

  @override
  String get keys37 => '37 keys (22 white)';

  @override
  String get keys49 => '49 keys (29 white)';

  @override
  String get keys88 => '88 keys (52 white)';

  @override
  String get notationFormatTitle => 'Music Notation Format';

  @override
  String get notationFormatSubtitle => 'How chord names are displayed';

  @override
  String get notationStandard => 'Standard (C, D, E)';

  @override
  String get notationSolfege => 'Solfège (Do, Ré, Mi)';

  @override
  String get prefAboutMadeWith => 'Made with Flutter in Paris';

  @override
  String get splashStartingEngine => 'Starting audio engine...';

  @override
  String get splashLoadingPreferences => 'Loading preferences...';

  @override
  String get splashStartingFluidSynth => 'Starting FluidSynth backend...';

  @override
  String get splashRestoringState => 'Restoring saved state...';

  @override
  String get splashCheckingSoundfonts => 'Checking bundled soundfonts...';

  @override
  String get splashExtractingSoundfont => 'Extracting default soundfont...';

  @override
  String get splashReady => 'Ready';

  @override
  String get synthTooltipUserGuide => 'User Guide';

  @override
  String get synthTooltipSettings => 'Settings & Setup';

  @override
  String get actionCancel => 'Cancel';

  @override
  String get aftertouchEffectTitle => 'Aftertouch Effect (default)';

  @override
  String get aftertouchEffectSubtitle =>
      'Route keyboard pressure to this CC — overridable per slot';

  @override
  String get aboutSection => 'About';

  @override
  String get versionTitle => 'Version';

  @override
  String get viewChangelogTitle => 'View Changelog';

  @override
  String get viewChangelogSubtitle => 'History of changes and updates';

  @override
  String get changelogDialogTitle => 'Changelog';

  @override
  String get closeButton => 'Close';

  @override
  String get errorLoadingChangelog => 'Error loading changelog.';

  @override
  String get resetPreferencesButton => 'Reset All Preferences';

  @override
  String get resetPreferencesDialogTitle => 'Reset All Preferences?';

  @override
  String get resetPreferencesDialogBody =>
      'This will clear all your settings, loaded soundfonts, and custom assignments. This action cannot be undone.';

  @override
  String get cancelButton => 'Cancel';

  @override
  String get confirmButton => 'OK';

  @override
  String get selectFile => 'Select File';

  @override
  String get selectDirectory => 'Select Directory';

  @override
  String get filePickerAllowedTypes => 'Allowed types';

  @override
  String get resetEverythingButton => 'Reset Everything';

  @override
  String get languageTitle => 'Language';

  @override
  String get languageSubtitle => 'App interface language';

  @override
  String get languageSystem => 'System Default';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageFrench => 'French';

  @override
  String get guideTitle => 'User Guide';

  @override
  String get guideTabMidi => 'MIDI controllers';

  @override
  String get guideTabPatch => 'Cables';

  @override
  String get guidePatchGroupInstruments => 'Instruments';

  @override
  String get guidePatchGroupRhythm => 'Drums & loopers';

  @override
  String get guidePatchGroupCustom => 'Your own plugins';

  @override
  String get guidePatchSlotKeyboard => 'Keyboard';

  @override
  String get guidePatchSlotKeyboardDesc =>
      'Plays a piano or any sound from a soundfont (.sf2). Set it to None (MIDI only) to use it only to send notes to other modules. A key touched near its front edge plays louder than near the back; Preferences > Key velocity can fix one strength instead.';

  @override
  String get guidePatchSlotVocoder => 'Vocoder';

  @override
  String get guidePatchSlotVocoderDesc =>
      'Your voice through the microphone becomes a synth that plays the notes you hold.';

  @override
  String get guidePatchSlotJam => 'Jam Mode';

  @override
  String get guidePatchSlotJamDesc =>
      'Keeps one keyboard in the scale of the chords another keyboard plays.';

  @override
  String get guidePatchSlotVst3 => 'VST3 Plugin';

  @override
  String get guidePatchSlotVst3Desc =>
      'Loads a VST3 instrument or effect installed on your computer.';

  @override
  String get guidePatchSlotVst3DesktopOnly =>
      'VST3 plugins work on Linux, macOS and Windows only, not on Android or in the web demo.';

  @override
  String get guidePatchTitle => 'The cable view';

  @override
  String get guidePatchIntro =>
      'Tap the cable icon at the end of the looper\'s bar, under the transport, to see the back of every module. Tap the back arrow, or the rack icon beside the cables, to return. Inputs are on the left of each module, outputs on the right. Tap a module\'s handle to fold it: its sockets shrink onto one or two lines, cables still plugged in. To route the cables beside the modules instead of letting them hang, turn on the option in Preferences. Tap a module\'s name to highlight its cables. Hold a module\'s handle to move it, cables and all.';

  @override
  String get guidePatchDrawTitle => 'Drawing a cable';

  @override
  String get guidePatchDrawBody =>
      'Long-press a free socket and drag. Sockets that accept the cable light up. Release on one to connect, anywhere else to cancel. An output only connects to an input of the same colour. A socket that already has a cable shows a + under its name: long-press the + to draw one more cable from it. Quicker, and on a folded module too: tap the socket, then tap again and hold, and drag. On a computer, Shift + click on the socket.';

  @override
  String get guidePatchDisconnectTitle => 'Moving or removing a cable';

  @override
  String get guidePatchDisconnectBody =>
      'Tap a cable anywhere: it lights up and a bar appears above your finger. Its unplug button removes the cable. Tap the name of either end to plug that end into another module, picked from a list.\nOr hold a socket the cable is plugged into, input or output: the cable comes out on your finger, still plugged in at its other end. Drop it on another socket to move it, anywhere else to remove it. With several cables in a socket, the last one plugged comes out first. Removing a module removes its cables too.';

  @override
  String get guidePatchDataTitle => 'Harmony cables';

  @override
  String get guidePatchDataBody =>
      'Jam Mode and Xen have MIDI sockets only. A keyboard\'s MIDI OUT into their MIDI IN gives them its chords: Jam Mode builds its scale on them, Xen takes its root note from them. Their MIDI OUT into a keyboard\'s MIDI IN locks the keyboard to the scale. From Xen it also retunes the keyboard, always both: SNAP and TUNE in the Xen panel switch either off for all its keyboards. The Harmonizer and the Autotune take these cables on their MIDI IN too.\nThese cables are purple, teal for Xen, and carry no notes. While you drag a cable, sockets that could not use it stay dim. The cables and the menus in the panels always agree.';

  @override
  String get guidePatchSharedEffectTitle => 'One effect, one signal';

  @override
  String get guidePatchSharedEffectBody =>
      'An effect remembers the sound passing through it (a reverb tail, a delay line), so it can only process one signal. Two keyboards cabled straight into the same reverb is fine: they are mixed first. One keyboard straight into a reverb and another through a harmonizer into the same reverb is two different signals, and GrooveForge refuses the cable.';

  @override
  String get guidePatchSharedEffectWorkaround =>
      'If a cable is refused for this reason, add a second copy of the effect and cable the other signal into it.';

  @override
  String get guidePatchTip => 'Cables are saved with the project.';

  @override
  String get guideXenTitle => 'Xen: scales and tunings';

  @override
  String get guideXenBody =>
      'Xen keeps every note you play inside a scale. Hold a key and tap a scale: the key you hold becomes the root note, until you do it again. Picking a scale also switches Xen on.\nSNAP moves notes that are outside the scale to the nearest one that fits; the piano greys them out. TUNE plays the scale\'s own tuning, for scales whose notes fall between the piano keys: those keys get a teal band and their offset in cents. SNAP and TUNE switch on and off separately.\nThe Family menu has Western modes, Arabic and Turkish maqamat, Indian ragas, Chinese, Japanese and Korean scales, gamelan tunings, historical temperaments and more. My Scales holds the scales you build or import from Scala (.scl) files.';

  @override
  String get guideJamModeTitle => 'Jam Mode';

  @override
  String get guideJamModeBody =>
      'Jam Mode is for two keyboards: one plays chords, the other improvises. In its panel, Follow picks the keyboard whose chords set the scale, and the Modules tab lists the keyboards that follow it. Every note they play moves into that scale. Pick Song chord grid under Follow to follow the chords written in the song form instead, without anyone playing them. You can also draw the links in the cable view: the chord keyboard\'s MIDI OUT into Jam Mode\'s MIDI IN, Jam Mode\'s MIDI OUT into the MIDI IN of each keyboard that follows.';

  @override
  String get guideVocoderTitle => 'Vocoder';

  @override
  String get guideVocoderBody =>
      'Tap + and pick Vocoder: it comes cabled to a Live Input (your mic) and to your first keyboard. Sing or talk into the microphone while you hold notes on that keyboard: your voice shapes a synth that plays them, microtones from Xen included. Any audio can do the talking instead, a loop or a guitar. Try the carrier waves (Saw, Square, Choral), or Harmony, which drops the synth and moves your own voice onto the keys you hold.';

  @override
  String get guideThereminTitle => 'Theremin and Stiletto';

  @override
  String get guideThereminBody =>
      'The Theremin is played on its pad: slide up and down for pitch, left and right for volume. With Camera input (Android, iOS and macOS), the front camera senses how far your hand is: closer plays higher, far enough away is silent. Sound sets the lowest note, how many octaves the pad spans and the vibrato.\nThe Stiletto is a metal keyboard you play by touching or sliding along it with the stylus. It plays one note at a time and glides between keys without a click; move your finger up or down for vibrato. Span shows one or two octaves: one gives wider keys on a phone. Sound picks the waveform; 8-bit effects add noise, a sub-oscillator, a coarser resolution and a very fast arpeggio, as on old game consoles.';

  @override
  String get guideDrumGeneratorTitle => 'Drum Generator';

  @override
  String get guideDrumGeneratorBody =>
      'Plays a drum pattern at the transport tempo, from bossa nova to metal. Swing pushes the off-beats late. Human feel goes from a strict grid to a drummer who breathes. Count-in plays a few hits before the pattern starts, and Fill every adds a fill every few bars.\nThe song form (the blocks button in the transport bar, or Song form on this card) lays out a whole song as blocks (intro, verse, chorus, bridge, break, ending). Tap + to add one, tap a block to edit it, long-press to move it. Without an ending block the form loops; with one, the drums end the song and stop the transport.\nPlays on sends the hits to another instrument, a Chip\'s drum kit for instance: it lays a cable from the module\'s MIDI OUT, which you can also cable by hand, into several instruments. Cabled nowhere, the drums play their own soundfont.\nPatterns are .gfdrum files, so you can add your own.';

  @override
  String get guideBassGeneratorTitle => 'Bass Generator';

  @override
  String get guideBassGeneratorBody =>
      'Plays a bass line by itself on the chords written in the song form (tap a block of the song form to write them). Pick the instrument it plays on in Plays on, a Riff on its low octave for instance (the menu lays a cable from its MIDI OUT, which you can also cable by hand, into several instruments), then a style: root, root and fifth, octaves, walking (a jazz line that leads into each chord, never quite the same twice) or arpeggio (four patterns). Follow the kick makes it play with the Drum Generator\'s kick. It rests where no chord is written, and its notes are not recorded by the MIDI Looper.';

  @override
  String get guideLoopersTitle => 'Loopers';

  @override
  String get guideLoopersBody =>
      'The MIDI Looper records the notes you play and loops them. It needs no cables: it listens to every instrument in the rack, after its MIDI FX, and gives each instrument you play its own track, which replays on that instrument. Flip the rack to see what it listens to. With a song form (the blocks button in the transport bar), pick a section next to Rec: the looper records the next block of that section whole and replays it in every block of that section. Under the buttons, the looper says how long it waits; to skip ahead, tap that section in the song form strip under the transport bar. Stop silences the loops; a second press stops the transport, which the drums and bass follow. The Audio Looper records sound, and can also overdub and reverse.\nBoth wait for the next bar to start recording and round the loop to whole bars, so loops stay in time with each other.\nThe Audio Looper records what is cabled into its AUDIO IN: cable an instrument or a Live Input into it first.';

  @override
  String get guideMidiFxTitle => 'MIDI FX';

  @override
  String get guideMidiFxBody =>
      'MIDI FX change the notes on their way from a keyboard to its sound. Chord Expand turns one note into a chord. MIDI Harmonizer adds harmony notes above or below each note. Arpeggiator plays held notes one after another, in time. Transposer shifts everything by up to two octaves. Velocity Curve changes how loud soft and hard notes come out. Gate lets through only notes within a velocity or pitch range. Microtone merges held notes into one microtonal pitch.\nCable a keyboard\'s MIDI OUT into an FX\'s MIDI IN. To chain FX, cable one\'s MIDI OUT into the next one\'s MIDI IN. Left free, the last FX\'s MIDI OUT sends the notes back to the keyboard: the cable view shows it as a dashed line. Cable it into another instrument instead, Riff for example, and that instrument plays the result while the keyboard plays your notes as they are. To hear the result on both, also cable it back into the keyboard\'s MIDI IN: no note goes round that loop. Two FX cabled to the same keyboard run side by side.';

  @override
  String get guideMidiTitle => 'Connect a controller';

  @override
  String get guideMidiBody =>
      'GrooveForge works with USB MIDI keyboards and pads (through an OTG adapter on a phone) and with Bluetooth MIDI devices.';

  @override
  String get guideMidiBestPracticeTitle => 'One keyboard or two?';

  @override
  String get guideMidiBestPracticeBody =>
      'One keyboard is enough: a new project pairs a GrooveForge Keyboard with a Xen module. Xen starts off and switches on when you pick a scale: hold a note and tap a scale button.\nA second keyboard, or a controller split in two, is useful for Jam Mode: one hand plays the chords that set the scale, the other improvises over them.';

  @override
  String get guideSoundfontsTitle => 'Sounds (soundfonts)';

  @override
  String get guideSoundfontsBody =>
      'The keyboard plays its sounds from soundfont files (.sf2). To add one, open Preferences, then under Soundfonts tap Load Soundfont (.sf2). It then appears in the sound menu of every keyboard. A good soundfont can take several hundred MB.';

  @override
  String get guideTipsTitle => 'Improvising';

  @override
  String get guideTipsBody =>
      'New to improvising? A few ideas:\n• In a scale, every key fits the music. There are no wrong notes, only surprising ones.\n• Start or end your phrases on the root note: it sounds like coming home.\n• Rhythm first. A simple idea played in time beats a fast run.\n• Leave space. Short phrases with rests between them sound more musical than a stream of notes.';

  @override
  String guideWelcomeHeader(String version) {
    return 'Welcome to GrooveForge v$version';
  }

  @override
  String get guideWelcomeIntro =>
      'Short recipes to get going. Each one links to a clip of the gesture on the website.';

  @override
  String get guideChangelogExpand => 'What\'s new in this version';

  @override
  String get guideMidiHardwareStep1 =>
      'Plug the controller in, or switch on the Bluetooth one.';

  @override
  String get guideMidiHardwareStep2 =>
      'Open Preferences with the gear icon. Under MIDI Connection, tap Connect MIDI Device and pick it.';

  @override
  String get guideMidiCcMappings => 'Map knobs and pads';

  @override
  String get guideMidiCcMappingsBody =>
      'For a module\'s controls: open its MIDI controller card (under Fine tuning, or the MIDI controller tab on a phone; the CC button in its header in compact mode), tap Learn next to a control, then move a knob or press a pad.\nFor actions that concern the whole app (looper, transport, channel swap and more): open Preferences, then CC Mapping Preferences, then Add Mapping.';

  @override
  String get guideMidiTipSplit =>
      'Many controllers can split their keys into two zones on different MIDI channels, for example bass in the left hand and melody in the right.';

  @override
  String get guideAndroidUsbLimitation =>
      'Android keeps only one USB audio device at a time. If plugging in a USB microphone silences your USB headphones or sound card, turn on Direct USB output in Preferences, under Audio Output.';

  @override
  String get micSelectionTitle => 'Audio Input';

  @override
  String get micSelectionDevice => 'Microphone';

  @override
  String get micSelectionLevel => 'Input level';

  @override
  String get micSelectionDefault => 'System Default';

  @override
  String get audioOutputTitle => 'Audio Output';

  @override
  String get audioOutputDevice => 'Output Device';

  @override
  String get audioOutputDefault => 'System Default';

  @override
  String get usbDirectOutputTitle => 'Direct USB output';

  @override
  String get usbDirectOutputSubtitle =>
      'For a USB mic and a USB sound card (DAC) used together: Android only keeps one of them. Tap ? to learn more.';

  @override
  String get usbDirectOutputUnknownDevice => 'USB DAC';

  @override
  String get usbDirectOutputStatusNoDevice =>
      'Waiting: no compatible USB DAC is plugged in.';

  @override
  String get usbDirectOutputStatusAndroidRoutes =>
      'Not needed right now: Android already plays through your USB device.';

  @override
  String usbDirectOutputStatusPermission(String device) {
    return 'Android is asking for access to $device: tap Allow.';
  }

  @override
  String usbDirectOutputStatusDenied(String device) {
    return 'USB access to $device was declined. Replug it, or turn this off and on, to be asked again.';
  }

  @override
  String usbDirectOutputStatusActive(String device, int rate, int bits) {
    return 'Playing through $device ($rate Hz, $bits-bit). Set the volume in GrooveForge or on your speaker: the phone\'s volume keys don\'t reach this output.';
  }

  @override
  String usbDirectOutputStatusUnsupported(String device) {
    return '$device can\'t be used: only simple USB DACs (USB Audio Class 1) are supported.';
  }

  @override
  String usbDirectOutputStatusError(String device) {
    return '$device stopped. Unplug and replug it to try again.';
  }

  @override
  String get usbDirectOutputHelpTooltip => 'How does it work?';

  @override
  String get usbDirectOutputHelpProblemTitle => 'The problem';

  @override
  String get usbDirectOutputHelpProblemBody =>
      'Android can only use one USB audio device at a time. Plug in a USB microphone (a wireless mic receiver, for example) and a USB sound card (such as the headphone jack of a USB-C hub), and Android keeps the one it detected last and quietly ignores the other. Your music then comes out of the phone\'s speaker instead of your headphones or speakers.';

  @override
  String get usbDirectOutputHelpSolutionTitle => 'What this option does';

  @override
  String get usbDirectOutputHelpSolutionBody =>
      'GrooveForge sends its sound straight to the sound card Android ignored, over USB, without going through Android\'s audio system. Your microphone keeps working normally.';

  @override
  String get usbDirectOutputHelpWhenTitle => 'When it kicks in';

  @override
  String get usbDirectOutputHelpWhenBody =>
      'Only when it is needed: a compatible USB sound card is plugged in and Android is not already playing through a USB device. The rest of the time nothing changes, so you can leave it on.';

  @override
  String get usbDirectOutputHelpStepsTitle => 'How to use it';

  @override
  String get usbDirectOutputHelpStep1 => 'Turn the option on.';

  @override
  String get usbDirectOutputHelpStep2 =>
      'Plug in your sound card and your USB microphone.';

  @override
  String get usbDirectOutputHelpStep3 =>
      'When Android asks for access to the sound card, tap Allow.';

  @override
  String get usbDirectOutputHelpStep4 =>
      'The line under the switch shows \"Playing through…\": you\'re set.';

  @override
  String get usbDirectOutputHelpTipsTitle => 'Good to know';

  @override
  String get usbDirectOutputHelpTipVolume =>
      'The phone\'s volume keys don\'t change this output. Use GrooveForge\'s gain and your speaker\'s volume.';

  @override
  String get usbDirectOutputHelpTipCompat =>
      'Works with simple USB sound cards (USB Audio Class 1), which covers most USB-C hubs and jack adapters. High-end USB interfaces are shown as not supported.';

  @override
  String get usbDirectOutputHelpTipOtherApps =>
      'Only GrooveForge plays through the sound card this way. Notifications and other apps still use the phone.';

  @override
  String get usbDirectOutputHelpTipGiveBack =>
      'After turning the option off, unplug and replug the sound card so Android can use it again.';

  @override
  String get usbDirectOutputHelpTipCharger =>
      'Plug the charger into the hub before connecting the hub to the phone. Adding power while playing makes the phone reconnect every USB device, which cuts the sound and can even restart some phones.';

  @override
  String get usbDirectOutputHelpClose => 'Got it';

  @override
  String get audioSettingsBarGain => 'Gain';

  @override
  String get audioSettingsBarMicDevice => 'Input';

  @override
  String get audioSettingsBarOutputDevice => 'Output';

  @override
  String get audioSettingsBarToggleTooltip => 'Show/hide audio settings bar';

  @override
  String get synthAutoScrollTitle => 'Auto-scroll to Active Channel';

  @override
  String get synthAutoScrollSubtitle =>
      'Automatically scroll the list when MIDI is received';

  @override
  String get prefsCollapseRackOnDragTitle =>
      'Fold the rack while moving a module';

  @override
  String get prefsCollapseRackOnDragSubtitle =>
      'Every module folds while you hold one, so the whole rack fits on screen; in the patch view they keep their sockets';

  @override
  String get prefsPatchCablesInLanesTitle => 'Route patch cables in lanes';

  @override
  String get prefsPatchCablesInLanesSubtitle =>
      'Cables run beside the modules in parallel lanes, like a wiring diagram, instead of hanging between the jacks';

  @override
  String get rackTitle => 'Rack';

  @override
  String get rackTitleCables => 'Cables';

  @override
  String get rackAddPlugin => 'Add Plugin';

  @override
  String get rackAddGrooveForgeKeyboard => 'GrooveForge Keyboard';

  @override
  String get rackAddGrooveForgeKeyboardSubtitle =>
      'Soundfont synth or MIDI-only (None) for patch routing';

  @override
  String get rackAddVocoder => 'Vocoder';

  @override
  String get rackAddVocoderSubtitle =>
      'Your voice plays a synth; cabled to the mic and a keyboard';

  @override
  String get rackAddJamMode => 'Jam Mode';

  @override
  String get rackAddJamModeSubtitle =>
      'Scale-lock a keyboard slot to another\'s harmony';

  @override
  String get rackAddVst3 => 'Browse VST3 Plugin…';

  @override
  String get rackAddVst3Subtitle => 'Load an external .vst3 from disk';

  @override
  String get rackRemovePlugin => 'Remove Plugin';

  @override
  String get rackRenameModule => 'Rename';

  @override
  String get rackRenameTitle => 'Rename module';

  @override
  String get rackRenameReset => 'Default name';

  @override
  String get rackModuleOnOff => 'On / Off';

  @override
  String get rackHandleSemantics =>
      'Module handle: tap to fold or unfold, hold to move';

  @override
  String get rackRemovePluginConfirm =>
      'Remove this plugin slot? All unsaved settings will be lost.';

  @override
  String get rackRemove => 'Remove';

  @override
  String get rackPluginUnavailableOnMobile =>
      'This VST3 plugin is not available on mobile.';

  @override
  String get rackMidiChannel => 'MIDI CH';

  @override
  String rackChannelShort(int channel) {
    return 'CH $channel';
  }

  @override
  String rackChannelInUse(int channel) {
    return 'CH $channel (in use)';
  }

  @override
  String rackPluginNotInstalled(String pluginId) {
    return 'Plugin not installed: $pluginId';
  }

  @override
  String get rackInvalidMidiChannel => 'Invalid MIDI channel';

  @override
  String get rackMenuProject => 'Projects';

  @override
  String get rackOpenProject => 'Open Project';

  @override
  String get rackSaveProject => 'Save';

  @override
  String get rackSaveProjectAs => 'Save As…';

  @override
  String get rackNewProject => 'New Project';

  @override
  String get rackNewProjectConfirm =>
      'Start a new project? Unsaved changes will be lost.';

  @override
  String get rackNewProjectButton => 'New Project';

  @override
  String get rackProjectSaved => 'Project saved.';

  @override
  String get rackProjectSaveFailed => 'The project could not be saved.';

  @override
  String fileReplaceTitle(String name) {
    return 'Replace “$name”?';
  }

  @override
  String get fileReplaceBody =>
      'A file with this name already exists. Replacing it overwrites what it contains.';

  @override
  String get fileReplaceButton => 'Replace';

  @override
  String get rackSaveProjectBody =>
      'The saved project is overwritten with the rack as it is now.';

  @override
  String get rackProjectNotAProject =>
      'This file is not a GrooveForge project.';

  @override
  String get rackProjectOpened => 'Project opened.';

  @override
  String get rackAutosaveRestored => 'Session restored.';

  @override
  String get splashRestoringRack => 'Restoring rack state...';

  @override
  String get splashCheckingPermissions => 'Checking permissions...';

  @override
  String splashLoadingPlugin(String name) {
    return 'Loading $name…';
  }

  @override
  String get prefsVersionLoading => 'Loading...';

  @override
  String get vst3LoadFailed =>
      'Failed to load VST3 plugin. Make sure you selected the .vst3 bundle folder.';

  @override
  String get vst3EditorOpenFailed =>
      'Could not open plugin editor. If the plugin uses OpenGL, try launching GrooveForge with LIBGL_ALWAYS_SOFTWARE=1 or in a pure X11 session (unset WAYLAND_DISPLAY).';

  @override
  String get vst3EditorOpenFailedGeneric =>
      'Could not open the plugin\'s window.';

  @override
  String get vst3NotLoaded => 'Plugin not yet loaded.';

  @override
  String get vst3NotABundle =>
      'Selected folder is not a .vst3 bundle. Please select a folder that ends in .vst3.';

  @override
  String get vst3BrowseTitle => 'Browse for .vst3 folder…';

  @override
  String get vst3BrowseSubtitle =>
      'Select a .vst3 bundle directory from your filesystem.';

  @override
  String get vst3PickInstalledTitle => 'Pick from installed plugins';

  @override
  String get vst3PickInstalledSubtitle =>
      'Choose from plugins found in default system paths.';

  @override
  String get vst3ScanTitle => 'Scan for VST3 Plugins';

  @override
  String get vst3ScanSubtitle =>
      'Search default system paths for installed .vst3 plugins.';

  @override
  String get vst3Scanning => 'Scanning…';

  @override
  String vst3ScanFound(int count) {
    return '$count plugin(s) found.';
  }

  @override
  String get vst3ScanNoneFound => 'No .vst3 plugins found in default paths.';

  @override
  String vst3ScanError(String error) {
    return 'Scan failed: $error';
  }

  @override
  String get transportBpm => 'BPM';

  @override
  String get transportTapTempo => 'Tap';

  @override
  String get transportPlay => 'Play';

  @override
  String get transportStop => 'Stop';

  @override
  String get transportTimeSignature => 'Time Sig';

  @override
  String get transportMetronome => 'Metronome';

  @override
  String get transportTimeSigCustom => 'Custom';

  @override
  String get transportTimeSigNumerator => 'Beats / bar';

  @override
  String get transportTimeSigDenominator => 'Beat unit';

  @override
  String get disconnectCable => 'Disconnect';

  @override
  String get patchCableEndTooltip => 'Plug this end into another jack';

  @override
  String get patchCableMoveStartTitle => 'Take the signal from';

  @override
  String get patchCableMoveEndTitle => 'Send the signal to';

  @override
  String get patchCableJackCurrent => 'plugged here';

  @override
  String get patchCableJackTaken => 'already cabled';

  @override
  String get patchCableJackLoop => 'would make a loop';

  @override
  String get patchCableNoOtherJack =>
      'No other jack in the rack takes this cable.';

  @override
  String get cableColour => 'Cable colour';

  @override
  String get connectionCycleError =>
      'Cycle detected: this connection would create a feedback loop';

  @override
  String connectionSharedEffectError(String effectName) {
    return '$effectName is already cabled from another signal path. Duplicate the effect slot so each path has its own instance.';
  }

  @override
  String connectionEffectFanInError(String effectName) {
    return 'On Android an effect takes one source only, and $effectName already has one. Add another effect for this source.';
  }

  @override
  String get portMidiIn => 'MIDI IN';

  @override
  String get portMidiOut => 'MIDI OUT';

  @override
  String get portAudioIn => 'AUDIO IN';

  @override
  String get portAudioOut => 'AUDIO OUT';

  @override
  String get portShortMidi => 'MIDI';

  @override
  String get portShortAudio => 'AUDIO';

  @override
  String get looperSlotName => 'MIDI Looper';

  @override
  String get looperTabGrid => 'Grid';

  @override
  String get looperTabSettings => 'Settings';

  @override
  String get looperFreezeGenerator => 'generator';

  @override
  String get looperFreezeFrozen => 'frozen';

  @override
  String looperFreezeHead(String name) {
    return '$name: freeze into notes, or set it up';
  }

  @override
  String looperFreezeHeadFrozen(String name) {
    return '$name, frozen: options';
  }

  @override
  String looperFreezeBand(String name, String style) {
    return '$name · $style';
  }

  @override
  String get looperFreezeBandHint =>
      'Played by the generator as the song goes. Tap to freeze it into notes.';

  @override
  String looperFreezeBandKept(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count frozen clips kept aside, muted',
      one: '1 frozen clip kept aside, muted',
    );
    return '$_temp0';
  }

  @override
  String looperFreezeFrozenTitle(String name) {
    return '$name · frozen';
  }

  @override
  String get looperFreezeFrozenSubtitle =>
      'The generator no longer plays on this line';

  @override
  String get looperFreezePreview => 'What will be written';

  @override
  String get looperFreezeFrozenPreview => 'The frozen clips';

  @override
  String get looperFreezeKeptPreview => 'The clips kept aside';

  @override
  String looperFreezeBars(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count bars',
      one: '1 bar',
    );
    return '$_temp0';
  }

  @override
  String get looperFreezeText =>
      'Writes what the generator plays into one clip per part, which you can then edit. The generator stops playing on this line.';

  @override
  String looperFreezeTextDetached(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count blocks play something else (a different fill): they become detached blocks.',
      one:
          'One block plays something else (a different fill): it becomes a detached block.',
    );
    return '$_temp0';
  }

  @override
  String get looperFreezeKeptText =>
      'The generator plays again. Your frozen clips are kept, muted: play them again as they are, or freeze what the generator plays now, which replaces them.';

  @override
  String get looperFreezeFrozenText =>
      'These are ordinary notes now: fix a fill on the drum grid or move a bass note on the piano roll. “Back to the generator” lets it play again and keeps these clips aside, muted.';

  @override
  String get looperFreezeNoForm =>
      'Freezing needs a song form: each part of the song gets its own clip.';

  @override
  String get looperFreezeNothing =>
      'Nothing to freeze yet: load a style on the generator first.';

  @override
  String get looperFreezeGo => 'Freeze into notes';

  @override
  String get looperFreezeAgain => 'Freeze again';

  @override
  String looperFreezeReplayKept(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Play the $count kept clips again',
      one: 'Play the kept clip again',
    );
    return '$_temp0';
  }

  @override
  String get looperFreezeDeleteKept => 'Delete the kept clips';

  @override
  String get looperFreezeBack => 'Back to the generator';

  @override
  String get looperFreezeSettings => 'Set its style in the rack';

  @override
  String get looperFreezeHowTo => 'Freezing, how does it work?';

  @override
  String looperFreezeClips(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count clips',
      one: '1 clip',
    );
    return '$_temp0';
  }

  @override
  String looperFreezeDetachedCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count detached blocks',
      one: '1 detached block for its fill',
    );
    return '$_temp0';
  }

  @override
  String looperFreezeDone(String name, String what) {
    return '$name frozen: $what';
  }

  @override
  String get looperFreezeUndo => 'Undo';

  @override
  String get freezeHelpTitle => 'Freeze into notes';

  @override
  String get freezeHelpSubtitle =>
      'Turn what a generator plays into notes you can edit';

  @override
  String get freezeHelpBandName => 'Drum Generator';

  @override
  String get freezeHelpImproviseTitle => 'A generator improvises';

  @override
  String get freezeHelpImproviseBody =>
      'The Drum Generator and the Bass Generator make up their part while the song plays. They follow the style chosen for each part and change a little from bar to bar, like a musician improvising.\n\nHandy, but you cannot fix a note: it does not exist yet.';

  @override
  String get freezeHelpWriteTitle => 'Freezing writes down what it plays';

  @override
  String get freezeHelpWriteBody =>
      '“Freeze into notes” writes what the generator plays into one clip per part: Intro, Verse, Chorus… These notes no longer change. Like on a score, you can edit them one by one.\n\nFor instance to fix a fill, move a bass note, or keep a take you like.';

  @override
  String get freezeHelpChangesTitle => 'What changes then';

  @override
  String get freezeHelpChangesBody =>
      '• The generator goes quiet on this line: the line plays its clips. Never both at once.\n• The small changes from bar to bar are gone: each chorus plays the same clip.\n• A chorus that ended on another fill becomes a detached block: it keeps its own fill.';

  @override
  String get freezeHelpBackTitle => 'You can always go back';

  @override
  String get freezeHelpBackBody =>
      'Right after, “Undo” takes it all back.\n\nLater, “Back to the generator” lets it play again. Your clips are kept aside, muted, just in case: you can play them again or delete them.';

  @override
  String get freezeHelpLinked => 'linked';

  @override
  String get freezeHelpOwnFill => 'detached · its fill';

  @override
  String get freezeHelpKeptAside => 'Your clips, kept aside and muted:';

  @override
  String get freezeHelpPrevious => 'Previous';

  @override
  String get freezeHelpNext => 'Next';

  @override
  String get freezeHelpDone => 'Got it';

  @override
  String freezeHelpCard(int index, int count) {
    return 'Card $index of $count';
  }

  @override
  String get midiImportButton => 'Import a MIDI file';

  @override
  String get midiImportPickTitle => 'Choose a MIDI file';

  @override
  String get midiImportUnreadable => 'This file can\'t be read as a MIDI file';

  @override
  String get midiImportNoNotes => 'This MIDI file has no notes';

  @override
  String midiImportTitle(String name) {
    return 'Import $name';
  }

  @override
  String midiImportSummary(String bpm, String meter, int bars) {
    return '$bpm BPM · $meter · $bars bars';
  }

  @override
  String get midiImportTempoChanges =>
      'The file changes tempo: the first one is kept for the whole song.';

  @override
  String get midiImportMeterChanges =>
      'The file changes time signature: the first one is kept.';

  @override
  String get midiImportBlocks => 'Blocks';

  @override
  String midiImportBlockBars(int count) {
    return '$count bars';
  }

  @override
  String get midiImportForm => 'Song form';

  @override
  String get midiImportFormHint =>
      'Blocks that play the same notes share a part.';

  @override
  String get midiImportWhere => 'Where it goes';

  @override
  String get midiImportReplaceForm => 'Replace the form';

  @override
  String get midiImportReplaceFormHint =>
      'The file\'s parts and tempo replace the project\'s.';

  @override
  String get midiImportFree => 'Free column';

  @override
  String get midiImportFreeHint =>
      'One clip of the whole song per track, at the project\'s tempo.';

  @override
  String get midiImportTracks => 'Tracks';

  @override
  String midiImportTrackUnnamed(int number) {
    return 'Track $number';
  }

  @override
  String midiImportTrackInfo(int count, int channel) {
    return '$count notes · channel $channel';
  }

  @override
  String get midiImportDrums => 'Drums';

  @override
  String midiImportToSoundfont(String name) {
    return 'New keyboard · $name';
  }

  @override
  String midiImportToExisting(String name) {
    return '$name (in the rack)';
  }

  @override
  String get midiImportSkip => 'Leave out';

  @override
  String midiImportNoChannels(int count) {
    return 'The rack has $count free MIDI channels left: leave some tracks out.';
  }

  @override
  String get midiImportHow => 'How should it play?';

  @override
  String get midiImportHowGm => 'General MIDI sounds';

  @override
  String get midiImportHowChip => 'Chiptune';

  @override
  String get midiImportMachines => 'The machine that plays the song';

  @override
  String get chipMachinePlumbers => 'The plumbers\' console';

  @override
  String get chipMachinePlumbersSub =>
      '1980s: square-wave tunes, a triangle bass, noise drums';

  @override
  String get chipMachineBricks => 'The falling-bricks handheld';

  @override
  String get chipMachineBricksSub =>
      'The same spirit in a pocket, with a drawn wave for rounder basses';

  @override
  String get chipMachineRival => 'The plumbers\' rival';

  @override
  String get chipMachineRivalSub =>
      'Three pure squares and a noise: a clean sound, no frills';

  @override
  String get chipMachineTapes => 'The tape-loading computers';

  @override
  String get chipMachineTapesSub =>
      'Games loaded with a whistle; three squares and buzzing basses, the drums sharing one';

  @override
  String get chipMachineSinging => 'The singing computer';

  @override
  String get chipMachineSingingSub =>
      'The composers\' favourite: a resonant filter, thick sounds, three voices in all';

  @override
  String get chipMachineHedgehogs => 'The hedgehogs\' console';

  @override
  String get chipMachineHedgehogsSub =>
      '1990s: punchy FM basses, brass and guitars, drums on the square chip';

  @override
  String get chipMachineFloppy => 'The floppy-disk sound card';

  @override
  String get chipMachineFloppySub =>
      '1990s PC games: FM organs, bells and pads';

  @override
  String get chipMachineFree => 'Free mix';

  @override
  String get chipMachineFreeSub =>
      'Your own mix: any chip and sound for each track, no voice limit';

  @override
  String midiImportVoiceCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count voices',
      one: '1 voice',
    );
    return '$_temp0';
  }

  @override
  String get midiImportNoLimit => 'no limit';

  @override
  String get midiImportChangeMachine => 'Change';

  @override
  String get midiImportVoicesTitle => 'The machine\'s voices';

  @override
  String midiImportVoicesUsed(int used, int total) {
    return '$used of $total';
  }

  @override
  String midiImportVoiceName(String channel, int number) {
    return '$channel $number';
  }

  @override
  String midiImportVoiceSpan(String channel, int first, int last) {
    return '$channel $first–$last';
  }

  @override
  String get midiImportRoleMelody => 'melody';

  @override
  String get midiImportRoleHarmony => 'harmony';

  @override
  String get midiImportRoleBass => 'bass';

  @override
  String get midiImportRoleDrums => 'drums';

  @override
  String get midiImportNoTrack => 'No track';

  @override
  String midiImportPickTrack(String voice) {
    return '$voice: pick its track';
  }

  @override
  String get midiImportChords => 'Chords';

  @override
  String get midiImportChordArpeggio => 'arpeggio';

  @override
  String get midiImportChordTop => 'top note';

  @override
  String midiImportChordVoices(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count voices',
      one: '1 voice',
    );
    return '$_temp0';
  }

  @override
  String get midiImportSound => 'Sound';

  @override
  String midiImportLeftOut(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'No room · $count tracks',
      one: 'No room · 1 track',
    );
    return '$_temp0';
  }

  @override
  String get midiImportLeftOutHint =>
      'They won\'t be imported. To keep one, swap it with the track of a voice.';

  @override
  String get midiImportSwap => 'Swap';

  @override
  String midiImportSwapWith(String track, String voice) {
    return 'Instead of $track on $voice';
  }

  @override
  String get midiImportAllPlaced =>
      'Every track has a voice. Another sound keeps the machine; another chip for a track goes to the Free mix.';

  @override
  String midiImportFreeFrom(String machine) {
    return 'Your own mix, started from $machine.';
  }

  @override
  String get midiImportBackToMachine => 'Back to the machine';

  @override
  String get midiImportChip => 'Chip';

  @override
  String get midiImportGo => 'Import';

  @override
  String midiImportDone(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tracks imported',
      one: '1 track imported',
    );
    return '$_temp0';
  }

  @override
  String get looperGridFree => 'Free';

  @override
  String looperGridTimes(int count) {
    return '×$count';
  }

  @override
  String looperGridRecordCell(String instrument, String part) {
    return 'Record $instrument in $part';
  }

  @override
  String looperGridOpenClip(String instrument, String part, int layers) {
    String _temp0 = intl.Intl.pluralLogic(
      layers,
      locale: localeName,
      other: '$layers layers',
      one: '1 layer',
    );
    return '$instrument · $part, $_temp0: open the clip';
  }

  @override
  String get looperGridRec => 'REC';

  @override
  String looperGridInBars(int bars) {
    String _temp0 = intl.Intl.pluralLogic(
      bars,
      locale: localeName,
      other: 'in $bars bars',
      one: 'in 1 bar',
      zero: 'now',
    );
    return '$_temp0';
  }

  @override
  String looperGridBarOf(int bar, int bars) {
    return 'bar $bar/$bars';
  }

  @override
  String get looperGridWaiting => 'waiting';

  @override
  String get looperGridRecordingFree => 'recording';

  @override
  String get looperGridStopPass => 'Tap to stop';

  @override
  String get looperGridHint =>
      'Tap a clip to open it on the piano roll. Tap an empty cell to record that instrument the next time its part comes round (in Free, from the next bar until you tap it again); long-press it to write the notes yourself.';

  @override
  String get looperGridNoInstrument =>
      'Add an instrument to the rack to record it here.';

  @override
  String get looperGridInstrumentGone => 'Instrument removed';

  @override
  String get looperClipLayers => 'Layers';

  @override
  String looperClipLayer(int index) {
    return 'Layer $index';
  }

  @override
  String looperClipNotes(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count notes',
      one: '1 note',
      zero: 'no notes',
    );
    return '$_temp0';
  }

  @override
  String get looperClipLayerMute => 'Mute this layer';

  @override
  String get looperClipLayerUnmute => 'Hear this layer';

  @override
  String get looperClipEraseLayer => 'Erase this layer';

  @override
  String get looperClipAddLayer => 'Record a layer';

  @override
  String get looperClipErase => 'Erase the clip';

  @override
  String get looperClipPlaysOn => 'Plays on';

  @override
  String looperGridChannel(int channel) {
    return 'ch $channel';
  }

  @override
  String get pianoRollPlay => 'Play the song from this part';

  @override
  String get pianoRollStop => 'Stop';

  @override
  String get pianoRollGrid => 'Grid the notes snap to';

  @override
  String get pianoRollErase => 'Erase the selected note';

  @override
  String get pianoRollClipSettings => 'Clip settings';

  @override
  String get pianoRollHelpTooltip => 'How to write notes';

  @override
  String get pianoRollHelp =>
      'Tap an empty spot to add a note. Drag a note to move it, drag its right end, or the white handle of the note tapped last, to make it longer or shorter, double-tap it to erase it. Drag a bar in the lane below to change how loud a note is. Drag the empty space to move around; pinch (or Ctrl and the wheel) to zoom.';

  @override
  String get pianoRollFree => 'Free clip: plays all along, whatever the part';

  @override
  String pianoRollLinked(int count, String part) {
    return 'Changes all $count $part blocks';
  }

  @override
  String pianoRollOneBlock(String part) {
    return 'Plays in the only $part block';
  }

  @override
  String get pianoRollLayerTarget => 'receives the notes drawn';

  @override
  String get looperGridWriteCell => 'Long-press to write the notes';

  @override
  String looperGridDetached(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count blocks detached',
      one: '1 block detached',
    );
    return '$_temp0';
  }

  @override
  String get looperTabSong => 'Song';

  @override
  String looperSongBlockName(String part, int number) {
    return '$part $number';
  }

  @override
  String looperSongBars(int first, int last) {
    return 'bars $first–$last';
  }

  @override
  String looperSongLinked(String others) {
    return 'Linked: editing this block also changes $others.';
  }

  @override
  String looperSongAnd(String first, String last) {
    return '$first and $last';
  }

  @override
  String looperSongDetachedSentence(String part) {
    return 'Detached: this block has its own clip, the other $part blocks do not change.';
  }

  @override
  String get looperSongDetachedTag => 'detached';

  @override
  String get looperSongOwn => 'own';

  @override
  String get looperSongOnlyHere => 'This clip plays only here.';

  @override
  String get looperSongEmpty => 'Nothing plays here yet.';

  @override
  String get looperSongEdit => 'Edit the notes';

  @override
  String looperSongEditAll(int count, String part) {
    return 'all $count $part blocks at once';
  }

  @override
  String looperSongEditOnly(String block) {
    return 'only $block';
  }

  @override
  String get looperSongWrite => 'Write the notes';

  @override
  String get looperSongDetach => 'Detach this block';

  @override
  String looperSongReattach(String part) {
    return 'Back to the $part clip';
  }

  @override
  String looperSongReattachConfirm(String part) {
    return 'This block\'s own notes will be erased, and it will play the $part clip again, like the other $part blocks.';
  }

  @override
  String get looperSongPick =>
      'Tap a block to see what it plays, and which other blocks a change to it would reach.';

  @override
  String get looperSongNoForm =>
      'The song view lays the clips out along the song form. Make one to see it.';

  @override
  String pianoRollLinkedSome(int count, int total, String part) {
    return 'Changes $count of the $total $part blocks';
  }

  @override
  String pianoRollDetached(String block, String part) {
    return 'Only in $block: the other $part blocks do not change';
  }

  @override
  String get gmDrum35 => 'Acoustic kick';

  @override
  String get gmDrum36 => 'Kick';

  @override
  String get gmDrum37 => 'Side stick';

  @override
  String get gmDrum38 => 'Snare';

  @override
  String get gmDrum39 => 'Hand clap';

  @override
  String get gmDrum40 => 'Electric snare';

  @override
  String get gmDrum41 => 'Low floor tom';

  @override
  String get gmDrum42 => 'Closed hi-hat';

  @override
  String get gmDrum43 => 'High floor tom';

  @override
  String get gmDrum44 => 'Pedal hi-hat';

  @override
  String get gmDrum45 => 'Low tom';

  @override
  String get gmDrum46 => 'Open hi-hat';

  @override
  String get gmDrum47 => 'Low-mid tom';

  @override
  String get gmDrum48 => 'Hi-mid tom';

  @override
  String get gmDrum49 => 'Crash';

  @override
  String get gmDrum50 => 'High tom';

  @override
  String get gmDrum51 => 'Ride';

  @override
  String get gmDrum52 => 'China';

  @override
  String get gmDrum53 => 'Ride bell';

  @override
  String get gmDrum54 => 'Tambourine';

  @override
  String get gmDrum55 => 'Splash';

  @override
  String get gmDrum56 => 'Cowbell';

  @override
  String get gmDrum57 => 'Crash 2';

  @override
  String get gmDrum58 => 'Vibraslap';

  @override
  String get gmDrum59 => 'Ride 2';

  @override
  String get gmDrum60 => 'High bongo';

  @override
  String get gmDrum61 => 'Low bongo';

  @override
  String get gmDrum62 => 'Muted high conga';

  @override
  String get gmDrum63 => 'Open high conga';

  @override
  String get gmDrum64 => 'Low conga';

  @override
  String get gmDrum65 => 'High timbale';

  @override
  String get gmDrum66 => 'Low timbale';

  @override
  String get gmDrum67 => 'High agogo';

  @override
  String get gmDrum68 => 'Low agogo';

  @override
  String get gmDrum69 => 'Cabasa';

  @override
  String get gmDrum70 => 'Maracas';

  @override
  String get gmDrum71 => 'Short whistle';

  @override
  String get gmDrum72 => 'Long whistle';

  @override
  String get gmDrum73 => 'Short guiro';

  @override
  String get gmDrum74 => 'Long guiro';

  @override
  String get gmDrum75 => 'Claves';

  @override
  String get gmDrum76 => 'High wood block';

  @override
  String get gmDrum77 => 'Low wood block';

  @override
  String get gmDrum78 => 'Muted cuica';

  @override
  String get gmDrum79 => 'Open cuica';

  @override
  String get gmDrum80 => 'Muted triangle';

  @override
  String get gmDrum81 => 'Open triangle';

  @override
  String drumGridUnknown(int note) {
    return 'Note $note';
  }

  @override
  String drumGridBar(int bar, int count) {
    return 'Bar $bar / $count';
  }

  @override
  String drumGridBars(int first, int last, int count) {
    return 'Bars $first–$last / $count';
  }

  @override
  String drumGridVelocity(String drum) {
    return 'Velocity · $drum';
  }

  @override
  String get pianoRollModeNotes => 'Piano roll';

  @override
  String get pianoRollModeDrums => 'Drum grid';

  @override
  String get drumGridHelp =>
      'Tap a step to put a strong hit there. Tap it again for a medium hit, again for a soft one, and once more to take it away. Right click takes a hit away.\n\nTap a drum\'s name to hear it and see its velocities in the lane at the bottom; tap or drag in the lane to set them.\n\nThe bar buttons at the top pick which bars show.';

  @override
  String get looperShortLabel => 'Looper / Seq.';

  @override
  String get looperViewRack => 'Show the rack';

  @override
  String get looperViewLooper => 'Show the looper';

  @override
  String get looperViewCables => 'Show the cables';

  @override
  String get looperPlayStripPlay => 'Play';

  @override
  String get looperPlayStripOpen => 'Open the keyboard';

  @override
  String get looperPlayStripClose => 'Fold the keyboard';

  @override
  String get looperPlayStripPick => 'Choose the instrument to play';

  @override
  String get looperPlayStripNoInstrument =>
      'Add an instrument to the rack to play it here';

  @override
  String get addLooper => 'MIDI Looper';

  @override
  String get addLooperSubtitle => 'Record and loop MIDI patterns with bar sync';

  @override
  String get rackAddAudioLooper => 'Audio Looper';

  @override
  String get rackAddAudioLooperSubtitle =>
      'Record and loop live audio (PCM) with bar sync, overdub, and reverse';

  @override
  String get rackAddSourcesSectionLabel => 'Audio Sources';

  @override
  String get rackAddLiveInputSource => 'Live Input';

  @override
  String get rackAddLiveInputSourceSubtitle =>
      'Route a microphone or line-in into any effect (harmonizer, vocoder, reverb…)';

  @override
  String get liveInputNoDevice => 'No input device detected';

  @override
  String get liveInputDeviceHint =>
      'Change the input in Preferences › Audio Input';

  @override
  String get liveInputDisconnected =>
      'Microphone unplugged: input stopped. Plug it back in or choose another input in Preferences.';

  @override
  String get liveInputFeedbackMuted =>
      'Muted: the phone\'s mic would feed back through its speaker.';

  @override
  String get liveInputFeedbackUnmute => 'Unmute anyway';

  @override
  String get audioDeviceDisconnected => 'Disconnected';

  @override
  String get micDisconnectedToast =>
      'Microphone unplugged: input stopped instead of switching to the phone mic';

  @override
  String get liveInputGainLabel => 'Gain';

  @override
  String get liveInputMonitorMute => 'Mute local monitor (still feeds effects)';

  @override
  String get audioLooperWaveformRecording => 'Recording…';

  @override
  String get audioLooperWaveformCableInstrument =>
      'Pick a source, then press Record.';

  @override
  String get audioLooperWaveformEmpty => 'No audio recorded';

  @override
  String get audioLooperTooltipStop => 'Stop';

  @override
  String get audioLooperTooltipReverse => 'Reverse';

  @override
  String get audioLooperTooltipBarSyncOn => 'Bar sync: ON';

  @override
  String get audioLooperTooltipBarSyncOff => 'Bar sync: OFF';

  @override
  String get audioLooperTooltipClear => 'Clear';

  @override
  String get audioLooperTooltipRecord => 'Record';

  @override
  String get audioLooperTooltipPlay => 'Play';

  @override
  String get audioLooperTooltipCancel => 'Cancel';

  @override
  String get audioLooperTooltipStopRecordingAndPlay => 'Stop recording & play';

  @override
  String get audioLooperTooltipPaddingToBar => 'Padding to bar…';

  @override
  String get audioLooperTooltipOverdub => 'Overdub';

  @override
  String get audioLooperTooltipStopOverdub => 'Stop overdub';

  @override
  String get audioLooperStatusIdle => 'IDLE';

  @override
  String get audioLooperStatusArmed => 'ARMED';

  @override
  String get audioLooperStatusRecording => 'REC';

  @override
  String get audioLooperStatusPlaying => 'PLAY';

  @override
  String get audioLooperStatusOverdubbing => 'OVERDUB';

  @override
  String get audioLooperStatusStopping => 'BAR END';

  @override
  String get audioLooperSourceLabel => 'Source';

  @override
  String get audioLooperSourceTooltip =>
      'Pick which instrument feeds this looper';

  @override
  String get audioLooperSourceNone => 'None';

  @override
  String get audioLooperSourceUnknown => 'Unknown source';

  @override
  String audioLooperSourceMultiple(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Multiple ($count sources)',
      two: 'Multiple (2 sources)',
    );
    return '$_temp0';
  }

  @override
  String audioLooperMemoryCapWarning(String usedMb, int capMb) {
    return 'Audio looper memory: $usedMb MB / $capMb MB cap — consider clearing unused clips';
  }

  @override
  String get addJamModeAlreadyExists =>
      'A Jam Mode is already in the rack. Only one is allowed.';

  @override
  String get looperRecord => 'Record';

  @override
  String get looperPlay => 'Play';

  @override
  String get looperStop => 'Stop';

  @override
  String get looperClear => 'Clear';

  @override
  String get looperOverdub => 'Overdub';

  @override
  String get looperArmed => 'Armed — waiting for transport';

  @override
  String get looperWaitingForBar => 'Waiting for bar';

  @override
  String get looperWaitingForOverdub => 'Waiting for overdub';

  @override
  String looperTrack(int n) {
    return 'Track $n';
  }

  @override
  String get jamModePinBelow => 'Pin below transport';

  @override
  String get jamModeOn => 'ON';

  @override
  String get jamModeOff => 'OFF';

  @override
  String get jamModeScaleTypeStandard => 'Standard';

  @override
  String get jamModeScaleTypePentatonic => 'Pentatonic';

  @override
  String get jamModeScaleTypeBlues => 'Blues';

  @override
  String get jamModeScaleTypeRock => 'Rock';

  @override
  String get jamModeScaleTypeJazz => 'Jazz';

  @override
  String get jamModeScaleTypeDorian => 'Dorian';

  @override
  String get jamModeScaleTypeMixolydian => 'Mixolydian';

  @override
  String get jamModeScaleTypeHarmonicMinor => 'Harm. Minor';

  @override
  String get jamModeScaleTypeMelodicMinor => 'Mel. Minor';

  @override
  String get jamModeScaleTypeClassical => 'Classical';

  @override
  String get jamModeScaleTypeAsiatic => 'Asiatic';

  @override
  String get jamModeScaleTypeOriental => 'Oriental';

  @override
  String get jamModeScaleTypeWholeTone => 'Whole Tone';

  @override
  String get jamModeScaleTypeDiminished => 'Diminished';

  @override
  String get jamModeNoMaster => '— NO MASTER —';

  @override
  String jamModeScaleTypeTooltip(String scale) {
    return 'Tap to change the scale type\nCurrent: $scale';
  }

  @override
  String get jamModeScaleTypeLabel => 'SCALE TYPE';

  @override
  String get jamModeMasterLabel => 'MASTER';

  @override
  String get jamModePickHint => '— pick —';

  @override
  String get jamModeNone => '— none —';

  @override
  String get jamModeSongMaster => 'Song chord grid';

  @override
  String get jamModeTargetsLabel => 'TARGETS';

  @override
  String get jamModeAddTarget => 'Add';

  @override
  String get jamModeDetectLabel => 'DETECT';

  @override
  String get jamModeDetectTooltip =>
      '♪ Chord — detect the scale from all notes pressed simultaneously on the master channel.\n♩ Bass note — use only the lowest note (ideal for walking bass lines).';

  @override
  String get jamModeSyncLabel => 'SYNC';

  @override
  String get jamModeSyncTooltip =>
      'When to apply scale changes detected from the master channel.\n\nOff — apply immediately on each new note/chord\n1 beat — wait for the next beat\n½ bar — change every 2 beats\n1 bar — change every 4 beats';

  @override
  String get jamModeDetectChord => 'Chord';

  @override
  String get jamModeDetectBass => 'Bass';

  @override
  String get jamModeSyncOff => 'Off';

  @override
  String get jamModeSyncBeat => '1 beat';

  @override
  String get jamModeSyncHalfBar => '½ bar';

  @override
  String get jamModeSyncBar => '1 bar';

  @override
  String get jamModeShowBordersTooltip => 'Show scale borders on keys';

  @override
  String get jamModeDimWrongNotesTooltip => 'Dim out-of-scale notes';

  @override
  String get looperHalfSpeed => '½×';

  @override
  String get looperNormalSpeed => '1×';

  @override
  String get looperDoubleSpeed => '2×';

  @override
  String get looperReverse => 'Reverse';

  @override
  String get looperMute => 'Mute';

  @override
  String looperBar(int n) {
    return 'Bar $n';
  }

  @override
  String get looperCcAssign => 'Assign CC';

  @override
  String get looperCcAssignTitle => 'Assign hardware CC to looper';

  @override
  String get looperCcRemove => 'Remove CC binding';

  @override
  String get looperCcLearn => 'Move a knob or fader…';

  @override
  String get looperActionLoop => 'Loop';

  @override
  String get looperActionStop => 'Stop';

  @override
  String get looperCcConflictTitle => 'CC already assigned';

  @override
  String looperCcConflictBody(int cc, String target) {
    return 'CC $cc is already mapped to $target. Overwrite?';
  }

  @override
  String get looperCcConflictOverwrite => 'Overwrite';

  @override
  String get looperStatusIdle => 'IDLE';

  @override
  String looperCcTargetAction(int code) {
    return 'Action $code';
  }

  @override
  String looperCcTargetSlotParam(String param, String slot) {
    return '$param on $slot';
  }

  @override
  String looperCcTargetCategory(String category, String action) {
    return '$category: $action';
  }

  @override
  String get looperVolume => 'Volume';

  @override
  String get looperQuantize => 'Quantize';

  @override
  String get kbConfigTitle => 'Keyboard Config';

  @override
  String kbConfigDefault(String value) {
    return 'Default ($value)';
  }

  @override
  String get kbConfigKeysToShow => 'Keys to show';

  @override
  String get kbConfigKeysToShowSubtitle =>
      'Number of visible keys (overrides default)';

  @override
  String kbConfigKeysDefault(int count) {
    return 'Default ($count keys)';
  }

  @override
  String kbConfigKeysCount(int count) {
    return '$count keys';
  }

  @override
  String get kbConfigKeyHeight => 'Key height';

  @override
  String get kbConfigKeyHeightSubtitle =>
      'Taller keys are easier to play on phones';

  @override
  String get kbConfigScrollbarGap => 'Scroll bar gap';

  @override
  String get kbConfigScrollbarGapSubtitle =>
      'Keeps low key presses off the scroll bar';

  @override
  String get scrollbarGapNone => 'None';

  @override
  String get scrollbarGapSmall => 'Small';

  @override
  String get scrollbarGapNormal => 'Normal';

  @override
  String get scrollbarGapLarge => 'Large';

  @override
  String get kbConfigVertGesture => 'Vertical swipe';

  @override
  String get kbConfigVertGestureSubtitle => 'Swipe up/down on a key';

  @override
  String get kbConfigHorizGesture => 'Horizontal swipe';

  @override
  String get kbConfigHorizGestureSubtitle => 'Slide left/right across keys';

  @override
  String get kbConfigAftertouch => 'Aftertouch CC';

  @override
  String get kbConfigAftertouchSubtitle =>
      'Vertical pressure routes to this CC';

  @override
  String get kbConfigResetDefaults => 'Reset to defaults';

  @override
  String get keyHeightSmall => 'Small';

  @override
  String get keyHeightNormal => 'Normal';

  @override
  String get keyHeightLarge => 'Large';

  @override
  String get keyHeightExtraLarge => 'Extra Large';

  @override
  String get rackAddStylophone => 'Stiletto';

  @override
  String get rackAddStyloPhoneSubtitle =>
      'Pocket stylus synth with a metal keyboard (GFPA)';

  @override
  String get rackAddTheremin => 'Theremin';

  @override
  String get rackAddThereminSubtitle =>
      'Touch pad — vertical pitch, horizontal volume (GFPA)';

  @override
  String get thereminPadCard => 'Pad';

  @override
  String get thereminSoundCard => 'Sound';

  @override
  String get thereminInputCard => 'Input';

  @override
  String get thereminLowestOctave => 'Starts on';

  @override
  String get thereminRangeLabel => 'Range';

  @override
  String get thereminVibratoLabel => 'Vibrato';

  @override
  String get thereminInputTouch => 'Touch';

  @override
  String get thereminInputCamera => 'Camera';

  @override
  String get thereminInputTouchCaption =>
      'Slide up for higher notes, to the right to play louder.';

  @override
  String get thereminInputCameraCaption =>
      'The front camera follows your hand: the closer, the higher, at full volume.';

  @override
  String get thereminMuteSound => 'Mute the sound';

  @override
  String get thereminMuteSoundCaption =>
      'Only the notes go out, through MIDI OUT to the cabled instruments.';

  @override
  String get thereminPadHeightLabel => 'Pad height';

  @override
  String thereminNoteReadout(String note, int hz) {
    return '$note · $hz Hz';
  }

  @override
  String get thereminModePad => 'PAD';

  @override
  String get thereminModeCam => 'CAM';

  @override
  String get thereminCamHint =>
      'Move your hand towards or away from the camera to play';

  @override
  String get thereminCamErrUnsupported =>
      'Camera mode is not available on this platform.';

  @override
  String get thereminCamErrNoPermission =>
      'Camera permission denied. Switch to PAD mode to try again.';

  @override
  String get thereminCamErrNoCamera =>
      'No suitable camera found on this device.';

  @override
  String get thereminCamErrFixedFocus =>
      'This camera has fixed focus — hand tracking is not available.';

  @override
  String get thereminCamErrConfigError =>
      'Camera configuration error. Please switch to PAD mode.';

  @override
  String get styloWaveformSquare => 'SQR';

  @override
  String get styloWaveformSawtooth => 'SAW';

  @override
  String get styloWaveformSine => 'SIN';

  @override
  String get styloWaveformTriangle => 'TRI';

  @override
  String get chiptuneDuty => 'DUTY';

  @override
  String get chiptuneNoise => 'NOISE';

  @override
  String get chiptuneCrush => 'CRUSH';

  @override
  String get chiptuneSub => 'SUB';

  @override
  String get chiptuneOff => 'OFF';

  @override
  String get chiptuneArp => 'ARP';

  @override
  String get chiptuneChord => 'CHORD';

  @override
  String get thereminVibrato => 'VIB';

  @override
  String get thereminPadHeight => 'HEIGHT';

  @override
  String get thereminPadHigh => '▲ High';

  @override
  String get thereminPadLow => '▼ Low';

  @override
  String get thereminPadVolume => 'Vol ▶';

  @override
  String get thereminBaseNote => 'BASE';

  @override
  String get thereminRange => 'RANGE';

  @override
  String octaveCountShort(int count) {
    return '${count}oct';
  }

  @override
  String get stylophoneArpOctave => 'OCT';

  @override
  String get stylophoneArpFifth => '5TH';

  @override
  String get stylophoneArpLive => 'LIVE';

  @override
  String stylophoneBitDepth(int bits) {
    return '${bits}bit';
  }

  @override
  String stylophoneOctaveShift(String shift) {
    return 'OCT $shift';
  }

  @override
  String get stylophoneVibrato => 'VIB';

  @override
  String get midiMuteOwnSound => 'MUTE';

  @override
  String get vst3BrowseInstrumentTitle => 'Browse VST3 Instrument…';

  @override
  String get vst3BrowseInstrumentSubtitle =>
      'Load a synthesizer or sampler plugin (.vst3)';

  @override
  String get vst3BrowseEffectTitle => 'Browse VST3 Effect…';

  @override
  String get vst3BrowseEffectSubtitle => 'Load an audio effect plugin (.vst3)';

  @override
  String get vst3PickInstalledInstrumentTitle => 'Pick Installed Instrument';

  @override
  String get vst3PickInstalledEffectTitle => 'Pick Installed Effect';

  @override
  String get vst3EffectTypeReverb => 'Reverb';

  @override
  String get vst3EffectTypeCompressor => 'Compressor';

  @override
  String get vst3EffectTypeEq => 'EQ';

  @override
  String get vst3EffectTypeDelay => 'Delay';

  @override
  String get vst3EffectTypeModulation => 'Modulation';

  @override
  String get vst3EffectTypeDistortion => 'Distortion';

  @override
  String get vst3EffectTypeDynamics => 'Dynamics';

  @override
  String get vst3EffectTypeFx => 'FX';

  @override
  String get vst3FxInserts => 'FX';

  @override
  String get vst3FxAddEffect => 'Add effect';

  @override
  String get vst3FxNoEffects => 'No effects — connect via patch view';

  @override
  String get vst3ParamsDefaultGroup => 'Parameters';

  @override
  String vst3ParamsGroupNumber(int id) {
    return 'Group $id';
  }

  @override
  String get vst3ParamsHeader => 'PARAMETERS';

  @override
  String vst3ParamsAllGroups(int count) {
    return 'All groups ($count)';
  }

  @override
  String get vst3ParamsSearchHint => 'Search parameters…';

  @override
  String get vst3ParamsNoMatch => 'No parameters match.';

  @override
  String get vst3NoParamsTitle => 'No automatable parameters found.';

  @override
  String vst3NoParamsBody(String pluginName) {
    return '$pluginName doesn\'t share its settings with GrooveForge. Open its own window to tweak it.';
  }

  @override
  String get vst3ShowPluginUi => 'Show Plugin UI';

  @override
  String get vst3ClosePluginUi => 'Close Plugin UI';

  @override
  String get rackAddEffectsSectionLabel => 'Built-in Effects';

  @override
  String get rackAddNativeOnlyBadge => 'Apps only';

  @override
  String get rackAddNativeOnlyTooltip =>
      'Available in the GrooveForge apps for Android, Linux, macOS and Windows, not in this web demo.';

  @override
  String get rackAddVstSectionLabel => 'VST3 Plugins';

  @override
  String get rackAddReverb => 'Plate Reverb';

  @override
  String get rackAddReverbSubtitle => 'Lush stereo room reverb';

  @override
  String get rackAddDelay => 'Ping-Pong Delay';

  @override
  String get rackAddDelaySubtitle => 'Stereo delay with BPM sync';

  @override
  String get rackAddWah => 'Wah';

  @override
  String get rackAddWahSubtitle =>
      'Wah filter: LFO sweep with BPM sync, or played from a pedal / CC knob';

  @override
  String get rackAddEq => '4-Band EQ';

  @override
  String get rackAddEqSubtitle => 'Low shelf, 2× peaking, high shelf';

  @override
  String get rackAddCompressor => 'Compressor';

  @override
  String get rackAddCompressorSubtitle => 'RMS compressor with soft knee';

  @override
  String get rackAddChorus => 'Chorus / Flanger';

  @override
  String get rackAddChorusSubtitle => 'Stereo chorus with BPM sync';

  @override
  String get rackAddAudioHarmonizer => 'Audio Harmonizer';

  @override
  String get rackAddAudioHarmonizerSubtitle =>
      'Pitch-shifted copies of any sound, a voice included: sing one note, hear a chord';

  @override
  String get harmonizerVoiceCount => 'Number of voices';

  @override
  String get harmonizerSingleNoteMute => 'One Key Mutes';

  @override
  String get harmonizerSingleNoteMuteCaption =>
      'With a keyboard on MIDI IN, one key on its own leaves only the input; the next chord brings the voices back.';

  @override
  String get guideHarmonizerTitle => 'Audio and MIDI Harmonizers';

  @override
  String get guideHarmonizerBody =>
      'Two modules add harmony. The Audio Harmonizer (Built-in Effects) shifts copies of a sound, so it works on anything, a voice included. The MIDI Harmonizer (Built-in MIDI FX) adds notes before the instrument hears them: they come out in the instrument\'s own sound, with no shifting artefacts, but only on instruments played by notes.\nThe Audio Harmonizer adds up to four voices to a sound, each a set interval above or below it. Put it after any audio: Live Input for a voice or a guitar, a keyboard\'s soundfont, Riff, the Amp.\nSet the intervals by hand, or cable a keyboard\'s MIDI OUT into its MIDI IN (or pick it in Chords from): play a chord and the voices take its shape, measured from its lowest note. A single key changes nothing, so you can play a melody over the last chord. Turn on One Key Mutes and a single key leaves only the input instead, until the next chord. Scale Lock keeps the voices in the scale of a Xen or Jam Mode module.\nThe MIDI Harmonizer adds up to four notes above or below each key you play, and takes its intervals from a keyboard\'s chords the same way. It needs no scale lock: your keyboard plays its notes and keeps them in its own scale.';

  @override
  String get rackAddAutotune => 'Autotune';

  @override
  String get rackAddRiff => 'Riff';

  @override
  String get rackAddRiffSubtitle =>
      'Modelled electric guitar, string by string; cable it into the Amp';

  @override
  String get rackAddAmp => 'Amp';

  @override
  String get rackAddAmpSubtitle =>
      'Guitar amp: drive pedal, amp tone stack and speaker cabinet';

  @override
  String get ampIrNone => 'Cabinet IR: none loaded';

  @override
  String ampIrLoaded(String name) {
    return 'Cabinet IR: $name';
  }

  @override
  String get ampIrLoad => 'Load IR';

  @override
  String get ampIrRemove => 'Remove the IR';

  @override
  String get ampIrPickTitle => 'Choose a cabinet impulse response (.wav)';

  @override
  String get ampIrNotWav => 'This file is not a WAV file.';

  @override
  String get ampIrUnsupported =>
      'This WAV uses a compressed format. Export it as a PCM or float WAV.';

  @override
  String get ampIrEmpty => 'This file contains no sound.';

  @override
  String get ampIrUnreadable => 'Could not read this file.';

  @override
  String get ampIrRejected => 'The amp could not use this IR.';

  @override
  String get guideRiffTitle => 'Riff, the modelled guitar';

  @override
  String get guideRiffBody =>
      'Riff is a guitar modelled string by string: an electric, or with Guitar on Folk or Classical, an acoustic with steel or nylon strings, which sounds right without an amp. Body sets how much of its wooden body you hear. It has no keys: cable a keyboard\'s MIDI OUT into its MIDI IN, or play it from a controller on its MIDI channel.\nClose notes go to separate strings, so they ring together. With Legato on, a note close to the previous one hammers on or pulls off on the same string, as long as the previous key is still down; let go first and the next note is picked. Overlap does the same only when you press a key before letting go of the last one. Pick noise sets how much of the pick you hear on picked notes (its click, its scrape along the string); slurred notes have none, which is what sets them apart, even through a distorted amp. Fret mute turns every note into a dead note, the short \"chk\" of funk rhythm guitar (put it on a pad); with Ghosts above 0, keys played softer than that velocity are dead notes and harder ones ring. Buzz makes the strings slap the frets, like a guitar with a low action: a little buzzes only hard notes, more reaches every note. Fingers sets the fretting hand\'s noises: the squeak of fingers sliding along the wound strings as the hand moves, and the tick of a finger lifting off. With Slide auto, the hand squeaks now and then once you let go of every key after a held note; map Slide to a ribbon or a slider and the squeak follows your finger, up or down, louder the faster it moves. Noises only silences the strings and keeps their noises: give a keyboard a guitar soundfont and cable its MIDI OUT into Riff, set to another channel, and the sampled guitar gets the buzz and the fingers (turn Pick down: the samples have their own). Recorded plays the slides, finger noises and pick attacks of the Yamaha FG460s pack (Preferences, Sound library) instead of the synthesized ones; on the ribbon, the recorded slide follows your finger\'s speed.\nThe pitch wheel bends, the mod wheel adds vibrato, the sustain pedal lets strings ring. Feedback makes held strings bloom into a harmonic, like in front of an amp.\nPalm mute, Pick position, Tone, the guitar and the pickup selectors change strings that are already ringing: map them to a pedal or a knob with Learn and play them like a guitarist\'s hands. For crunch and distortion, cable Riff into the Amp.';

  @override
  String get guideAmpTitle => 'Amp and cabinet IRs';

  @override
  String get guideAmpBody =>
      'The Amp has three sections you can switch on and off, by hand or with a footswitch: a Drive pedal (Overdrive or Distortion), the amp itself (Gain, Bass, Middle, Treble) and the speaker cabinet.\nThe cabinet shapes most of a guitar sound. Besides the three built-in ones, the Amp can play an impulse response (IR), a recording of a real cabinet: tap Load IR under the Amp and pick a .wav file. It is saved in your project; the cross next to its name removes it.';

  @override
  String get guideAmpIrSourcesTitle => 'Where to find free cabinet IRs';

  @override
  String get guideAmpIrSourcesNote =>
      'Each pack comes with its own licence: free to play through, but usually not to share. Download them yourself from these sites.';

  @override
  String get guideIrSourceTone3000 =>
      'TONE3000: a community library with thousands of free IRs';

  @override
  String get guideIrSourceKalthallen =>
      'Kalthallen Cabs: free and paid packs of classic cabinets';

  @override
  String get guideIrSourceCelestion =>
      'Celestion: a free IR from the speaker maker';

  @override
  String get rackAddAutotuneSubtitle =>
      'Snaps your voice onto the notes of a scale, from subtle to robot';

  @override
  String get autotuneListening => 'Sing something…';

  @override
  String autotuneCents(String cents) {
    return '$cents ¢';
  }

  @override
  String get autotuneDisplayTooltip =>
      'Left: the note you are singing and how far off it is. Right: the note it is being tuned to.';

  @override
  String get autotuneScalePatched => 'Following the patched scale';

  @override
  String get scaleSourceFrom => 'Scale from';

  @override
  String get scaleSourceThisPanel => 'This panel';

  @override
  String get scaleSourceHint =>
      'A Xen or Jam module in the rack can set the scale.';

  @override
  String get rackAddLoadGfpd => 'Load .gfpd from file…';

  @override
  String get rackAddLoadGfpdSubtitle =>
      'Import a custom GrooveForge plugin descriptor';

  @override
  String get rackAddGfpdInvalid => 'That file is not a valid .gfpd plugin.';

  @override
  String get rackAddGfpdReadError => 'That file could not be read.';

  @override
  String get rackAddGfpdReserved =>
      'This plugin\'s id starts with com.grooveforge., which is kept for the modules that come with the app. Give it an id of your own.';

  @override
  String rackAddGfpdUpdated(String name) {
    return '$name updated. Its slots in the rack now use the new version.';
  }

  @override
  String get rackAddCustomPluginSubtitle => 'Your plugin, from a .gfpd file';

  @override
  String get rackAddCustomPluginRemove => 'Remove from this menu';

  @override
  String rackAddPluginNotFound(String pluginId) {
    return 'Plugin not found: $pluginId';
  }

  @override
  String get rackAddNoFreeMidiChannel =>
      'All 16 MIDI channels are already in use.';

  @override
  String get rackAddVst3Loading => 'Loading VST3 plugin…';

  @override
  String get rackAddMidiFxSectionLabel => 'Built-in MIDI FX';

  @override
  String get rackAddHarmonizer => 'MIDI Harmonizer';

  @override
  String get rackAddHarmonizerSubtitle =>
      'Adds harmony notes to what you play: the instrument plays them in its own sound';

  @override
  String get rackAddChordExpand => 'Chord Expand';

  @override
  String get rackAddChordExpandSubtitle =>
      'Expand each note into a full chord voicing (MIDI FX)';

  @override
  String get rackAddArpeggiator => 'Arpeggiator';

  @override
  String get rackAddArpeggiatorSubtitle =>
      'Arpeggiate held notes in a rhythmic sequence (MIDI FX)';

  @override
  String get rackAddTransposer => 'Transposer';

  @override
  String get rackAddTransposerSubtitle =>
      'Shift all notes up or down by ±24 semitones (MIDI FX)';

  @override
  String get rackAddVelocityCurve => 'Velocity Curve';

  @override
  String get rackAddVelocityCurveSubtitle =>
      'Remap velocity with a power, sigmoid, or fixed curve (MIDI FX)';

  @override
  String get rackAddGate => 'Gate';

  @override
  String get rackAddGateSubtitle =>
      'Filter notes by velocity range and pitch range (MIDI FX)';

  @override
  String get rackAddMicrotone => 'Microtone';

  @override
  String get rackAddMicrotoneSubtitle =>
      'Combine held notes into a single microtonal pitch via pitch-bend (MIDI FX)';

  @override
  String get rackAddXen => 'Xen';

  @override
  String get rackAddXenSubtitle =>
      'Lock the keyboard to a scale and retune it — maqam, raga, gamelan, historical temperaments (MIDI FX)';

  @override
  String get xenAbout =>
      'Hold a note, tap a scale: that note becomes the tonic, and the keyboard locks to the scale around it. Scales that are not equal-tempered — an Arabic maqam, an Indian raga, a Highland pipe chanter — also retune the keys they use, so the intervals sound as the tradition intends rather than as a piano approximates them. Unlike the Microtone module, which bends pitch one note at a time, Xen retunes each key independently: a whole chord can hold its own intonation.';

  @override
  String get xenSnap => 'Lock to the scale';

  @override
  String get xenTune => 'Retune';

  @override
  String get xenRoot => 'Tonic';

  @override
  String get xenFamily => 'Family';

  @override
  String get xenScale => 'Scale';

  @override
  String get xenLatch => 'Latch the held note';

  @override
  String get xenTargets => 'Modules';

  @override
  String get xenHint =>
      'Hold a note on a driven keyboard, then tap a scale: that note becomes its tonic.';

  @override
  String xenHolding(String note) {
    return '$note held: the scale you tap starts on $note.';
  }

  @override
  String get xenNoSlots => 'no slots';

  @override
  String get xenNoTargets =>
      'No module driven: add a keyboard, or an effect that follows a scale.';

  @override
  String get xenSnapCaption =>
      'A note outside the scale slides to the nearest one.';

  @override
  String get xenTuneCaption =>
      'Driven modules play the microtones (¢) of the scale.';

  @override
  String get xenRootCaption => 'Or hold a note and tap a scale.';

  @override
  String get xenAddTarget => 'Add a module';

  @override
  String get xenNewScale => 'New scale';

  @override
  String get xenMicrotonalTooltip => 'Retunes the keys it uses';

  @override
  String get xenTemperedTooltip => 'Equal-tempered — key layout only';

  @override
  String get xenFamilyWestern => 'Western';

  @override
  String get xenFamilyMaqam => 'Maqam';

  @override
  String get xenFamilyRaga => 'Raga';

  @override
  String get xenFamilyFarEast => 'Far East';

  @override
  String get xenFamilyPersian => 'Persian';

  @override
  String get xenFamilySoutheastAsia => 'SE Asia';

  @override
  String get xenFamilyAfrica => 'Africa';

  @override
  String get xenFamilyEurope => 'Europe';

  @override
  String get xenFamilyGamelan => 'Gamelan';

  @override
  String get xenFamilyTemperament => 'Temperaments';

  @override
  String get xenFamilyExperimental => 'Experimental';

  @override
  String get xenFamilyCustom => 'My Scales';

  @override
  String get xenEditorTitle => 'Scale editor';

  @override
  String get xenEditorName => 'Name';

  @override
  String get xenEditorLayout => 'Layout';

  @override
  String get xenEditorLayoutKeyboard => 'Keyboard';

  @override
  String get xenEditorLayoutLinear => 'Linear';

  @override
  String get xenEditorLayoutKeyboardHint =>
      'Each degree keeps its own key; the pattern repeats every octave.';

  @override
  String xenEditorLayoutLinearHint(int count) {
    return 'Degrees take successive keys; one period spans $count keys.';
  }

  @override
  String get xenEditorPeriod => 'Period (cents)';

  @override
  String get xenEditorKey => 'Key';

  @override
  String get xenEditorOffset => 'Offset';

  @override
  String xenEditorSounds(String cents) {
    return 'sounds $cents¢';
  }

  @override
  String get xenEditorAddDegree => 'Add degree';

  @override
  String get xenEditorRemoveDegree => 'Remove';

  @override
  String get xenEditorMute =>
      'Mute — playable and tuned, but the snap ignores it';

  @override
  String get xenEditorSeed => 'Start from';

  @override
  String get xenEditorSeedNone => 'Empty';

  @override
  String get xenEditorSave => 'Save';

  @override
  String get xenEditorCancel => 'Cancel';

  @override
  String get xenEditorImport => 'Import';

  @override
  String get xenEditorExport => 'Export';

  @override
  String get xenEditorExportJson => 'GrooveForge scale (.json)';

  @override
  String get xenEditorExportScala => 'Scala tuning (.scl)';

  @override
  String xenEditorDegreeCount(int count, int active) {
    return '$count degrees, $active active';
  }

  @override
  String get xenEditorNoDegrees =>
      'No degrees yet — add one, or start from an existing scale.';

  @override
  String get xenEditorDuplicateKeys =>
      'Two degrees share a key; the scale will use the linear layout.';

  @override
  String xenEditorImportFailed(String reason) {
    return 'Could not read that file: $reason';
  }

  @override
  String get scalaErrorNotScalaFile =>
      'Not a Scala file: expected a description line and a note count.';

  @override
  String scalaErrorBadNoteCount(String found) {
    return 'Expected a note count on line 2, found \"$found\".';
  }

  @override
  String scalaErrorMissingNotes(int declared, int actual) {
    return 'File declares $declared notes but contains $actual.';
  }

  @override
  String scalaErrorBadPitch(int line, String found) {
    return 'Line $line is not a pitch: \"$found\".';
  }

  @override
  String get scalaErrorNonPositivePeriod =>
      'The repeat interval must be greater than zero.';

  @override
  String get scalaErrorDegreeBelowTonic =>
      'Degrees below the tonic are not supported.';

  @override
  String get xenEditorNotGrooveForgeScale => 'not a GrooveForge scale';

  @override
  String xenEditorImported(String name) {
    return 'Imported “$name”';
  }

  @override
  String xenEditorExported(String path) {
    return 'Exported to $path';
  }

  @override
  String get xenEditorDelete => 'Delete scale';

  @override
  String get xenEditorUnnamed => 'Untitled scale';

  @override
  String get xenScaleMajor => 'Major';

  @override
  String get xenScaleNaturalMinor => 'Natural Minor';

  @override
  String get xenScaleHarmonicMinor => 'Harmonic Minor';

  @override
  String get xenScaleMelodicMinor => 'Melodic Minor';

  @override
  String get xenScaleMajorPentatonic => 'Major Pentatonic';

  @override
  String get xenScaleMinorPentatonic => 'Minor Pentatonic';

  @override
  String get xenScaleBlues => 'Blues';

  @override
  String get xenScaleRock => 'Rock';

  @override
  String get xenScaleDorian => 'Dorian';

  @override
  String get xenScalePhrygian => 'Phrygian';

  @override
  String get xenScaleLydian => 'Lydian';

  @override
  String get xenScaleMixolydian => 'Mixolydian';

  @override
  String get xenScaleLocrian => 'Locrian';

  @override
  String get xenScalePhrygianDominant => 'Phrygian Dominant';

  @override
  String get xenScaleWholeTone => 'Whole Tone';

  @override
  String get xenScaleDiminished => 'Diminished';

  @override
  String get xenScaleJustIntonation => 'Just Intonation';

  @override
  String get xenScalePythagorean => 'Pythagorean';

  @override
  String get xenScaleMeantone => 'Quarter-comma Meantone';

  @override
  String get xenScaleWerckmeisterIII => 'Werckmeister III';

  @override
  String get xenScaleRastTurkish => 'Rast (Turkish)';

  @override
  String get xenScaleUssakTurkish => 'Uşşak (Turkish)';

  @override
  String get xenScaleHuseyniTurkish => 'Hüseyni (Turkish)';

  @override
  String get xenScaleHighlandPipe => 'Highland Pipe';

  @override
  String get xenScaleByzantineSoftChromatic => 'Byzantine (soft chromatic)';

  @override
  String get xenScaleByzantineHardChromatic => 'Byzantine (hard chromatic)';

  @override
  String get xenScaleThai7Equal => 'Thai (7 equal)';

  @override
  String get xenScaleAmadinda => 'Amadinda (5 equal)';

  @override
  String get xenScaleEdo24 => '24-EDO (quarter-tone)';

  @override
  String get xenScaleHarmonicSeries => 'Harmonic Series 8-16';

  @override
  String get xenScaleQuarterToneCluster => 'Quarter-tone Cluster';

  @override
  String get xenScaleSubharmonicSeries => 'Subharmonic Series 16-8';

  @override
  String get xenProvenance12Tet => '12-TET';

  @override
  String get xenProvenanceArabicQuarterTones =>
      '24-tone Arabic convention (half-flats at −50 cents)';

  @override
  String get xenProvenanceEqualTemperedMaqam =>
      'Equal-tempered maqam — no quarter-tones';

  @override
  String get xenProvenanceTurkishRast =>
      'Arel-Ezgi-Uzdilek, 53 Holdrian commas of 22.641 cents';

  @override
  String get xenProvenanceTurkishUssak =>
      'Arel-Ezgi-Uzdilek: 8, 5, 9, 9, 4, 9, 9 Holdrian commas';

  @override
  String get xenProvenanceTurkishHuseyni =>
      'Arel-Ezgi-Uzdilek: 8, 5, 9, 9, 8, 5, 9 Holdrian commas';

  @override
  String get xenProvenancePersian =>
      '24-tone notation convention; performed koron size varies';

  @override
  String get xenProvenanceShruti =>
      'Just intonation from the shruti ratios (ascending form)';

  @override
  String get xenProvenanceDarbari =>
      'Shruti ratios; komal ga is oscillated in performance';

  @override
  String get xenProvenanceMelakarta15 =>
      'Carnatic melakarta 15, just intonation';

  @override
  String get xenProvenanceSanfen =>
      'Sanfen sunyi cycle of fifths (Pythagorean)';

  @override
  String get xenProvenanceKoto => 'Koto tuning, equal-tempered notation';

  @override
  String get xenProvenanceInSen => 'Japanese in scale, equal-tempered notation';

  @override
  String get xenProvenanceYo => 'Japanese yo scale, equal-tempered notation';

  @override
  String get xenProvenanceJeongak =>
      'Korean jeongak, Pythagorean cycle of fifths';

  @override
  String get xenProvenanceGagaku => 'Gagaku mode, equal-tempered notation';

  @override
  String get xenProvenanceThai =>
      'Idealised 7-fold equal division, 171.4 cents per step';

  @override
  String get xenProvenanceQenet => 'Ethiopian qenet; untempered in performance';

  @override
  String get xenProvenanceQenetNeutral =>
      'Ethiopian qenet; neutral degrees at 24-tone positions';

  @override
  String get xenProvenanceAmadinda =>
      'Ganda xylophone tuning, idealised 5-fold equal division';

  @override
  String get xenProvenanceHighlandPipe =>
      'Near-just chanter scale (9/8, 5/4, 4/3, 3/2, 27/16, 16/9)';

  @override
  String get xenProvenanceHardingfele =>
      'Averaged Norwegian fiddle intonation; varies by district';

  @override
  String get xenProvenanceByzantineSoft =>
      '72-division Byzantine theory, soft chromatic genus';

  @override
  String get xenProvenanceByzantineHard =>
      '72-division Byzantine theory, hard chromatic genus';

  @override
  String get xenProvenanceSlendro =>
      'Idealised 5-fold equal division; real gamelans vary widely';

  @override
  String get xenProvenancePelog =>
      'Averaged Javanese pelog; every gamelan differs';

  @override
  String get xenProvenancePelogBarang =>
      'Averaged Javanese pelog barang; every gamelan differs';

  @override
  String get xenProvenanceSelisir =>
      'Averaged Balinese selisir; every gamelan differs';

  @override
  String get xenProvenanceJustIntonation =>
      'Five-limit ratios: 16/15, 9/8, 6/5, 5/4, 4/3, 45/32, 3/2, 8/5, 5/3, 9/5, 15/8';

  @override
  String get xenProvenancePythagorean =>
      'Chain of pure 3/2 fifths, E♭–G♯; wolf between G♯ and E♭';

  @override
  String get xenProvenanceMeantone =>
      'Fifths narrowed by 1/4 syntonic comma (696.578 cents)';

  @override
  String get xenProvenanceWerckmeister =>
      'Werckmeister 1691, four fifths narrowed by 1/4 Pythagorean comma';

  @override
  String get xenProvenanceEdo24 =>
      '24 equal divisions of the octave, 50 cents apart';

  @override
  String get xenProvenanceEdo19 =>
      '19 equal divisions of the octave, 63.16 cents apart';

  @override
  String get xenProvenanceEdo31 =>
      '31 equal divisions of the octave, 38.71 cents apart';

  @override
  String get xenProvenanceBohlenPierce =>
      '13 equal divisions of the 3:1 tritave — no octave';

  @override
  String get xenProvenanceHarmonicSeries =>
      'Harmonics 8-16: 9/8, 5/4, 11/8, 3/2, 13/8, 7/4, 15/8';

  @override
  String get xenProvenanceQuarterToneCluster =>
      'Four keys at 0, 50, 100 and 150 cents, then the octave resumes';

  @override
  String get xenProvenanceEdo17 =>
      '17 equal divisions of the octave, 70.59 cents apart';

  @override
  String get xenProvenanceEdo22 =>
      '22 equal divisions of the octave, 54.55 cents apart';

  @override
  String get xenProvenanceEdo15 =>
      '15 equal divisions of the octave, 80 cents apart';

  @override
  String get xenProvenanceEdo13 =>
      '13 equal divisions of the octave, 92.31 cents apart';

  @override
  String get xenProvenanceEdo16 =>
      '16 equal divisions of the octave, 75 cents apart';

  @override
  String get xenProvenanceBlackwood =>
      'Ten notes of 15-EDO, alternating 80 and 160 cent steps';

  @override
  String get xenProvenanceCarlosAlpha =>
      'Wendy Carlos: steps of 78.0 cents, no octave';

  @override
  String get xenProvenanceCarlosBeta =>
      'Wendy Carlos: steps of 63.8 cents, no octave';

  @override
  String get xenProvenanceCarlosGamma =>
      'Wendy Carlos: steps of 35.1 cents, no octave';

  @override
  String get xenProvenanceBohlenPierceLambda =>
      'Steps 0, 1, 3, 4, 6, 7, 9, 10, 12 of 13-tone Bohlen-Pierce';

  @override
  String get xenProvenanceSubharmonicSeries =>
      'Undertones 16-8: 16/15, 8/7, 16/13, 4/3, 16/11, 8/5, 16/9';

  @override
  String get xenProvenanceImportedScala => 'Imported from Scala (.scl)';

  @override
  String get xenProvenanceMadeInGrooveForge => 'Made in GrooveForge';

  @override
  String get midiFxBypass => 'Bypass';

  @override
  String get midiFxCcAssign => 'Assign CC to bypass';

  @override
  String get midiFxCcAssignTitle => 'Assign hardware CC to bypass';

  @override
  String get midiFxCcWaiting =>
      'Move a knob or button on your MIDI controller to assign it...';

  @override
  String midiFxCcAssigned(int cc) {
    return 'CC $cc assigned to bypass';
  }

  @override
  String get midiFxCcRemove => 'Remove CC binding';

  @override
  String get drumGeneratorAddTitle => 'Drum Generator';

  @override
  String get drumGeneratorAddSubtitle =>
      'Beat patterns from bossa nova to metal, with human feel';

  @override
  String get bassGeneratorAddTitle => 'Bass Generator';

  @override
  String get bassGeneratorAddSubtitle =>
      'Plays a bass line on the chords of the song';

  @override
  String get bassActiveLabel => 'Active';

  @override
  String get bassPlaysOnLabel => 'Plays on';

  @override
  String get bassPickInstrument => 'Pick an instrument';

  @override
  String get bassStyleRoot => 'Root';

  @override
  String get bassStyleRootFifth => 'Root and fifth';

  @override
  String get bassStyleOctaves => 'Octaves';

  @override
  String get bassStyleWalking => 'Walking';

  @override
  String get bassStyleArpeggio => 'Arpeggio';

  @override
  String get bassArpPatternLabel => 'Pattern';

  @override
  String get bassArpUpDown => 'Up and down (1-3-5-7)';

  @override
  String get bassArpAlberti => 'Alberti (1-5-3-5)';

  @override
  String get bassArpRolling => 'Rolling (1-5-8-5)';

  @override
  String get bassArpRising => 'Rising (1-5-8-10)';

  @override
  String get bassWalkColorLabel => 'Colour';

  @override
  String get bassWalkSimple => 'Simple (chord and scale notes)';

  @override
  String get bassWalkJazz => 'Jazz (chromatic approaches)';

  @override
  String get bassOctaveLabel => 'Octave';

  @override
  String get bassOctaveDown => 'Lower';

  @override
  String get bassOctaveUp => 'Higher';

  @override
  String get bassFollowKickLabel => 'Follow the kick';

  @override
  String get bassFollowKickTooltip =>
      'Plays when the Drum Generator\'s kick plays, like a bass player locked with the drummer. Without drums, the style keeps its own rhythm.';

  @override
  String get bassVelocityLabel => 'Velocity';

  @override
  String get bassStatusReady =>
      'Ready: plays the chords of the song while the transport runs.';

  @override
  String bassStatusPlaying(String chord) {
    return 'Playing $chord';
  }

  @override
  String get bassWarnNoInstrument =>
      'Pick the instrument the bass plays on, or cable its MIDI OUT into one.';

  @override
  String get bassWarnNoSongForm =>
      'Turn the song form on and write its chords: the bass follows them.';

  @override
  String get bassWarnNoChords =>
      'No chords yet: tap a block of the song form to write them.';

  @override
  String get drumGeneratorStyleLabel => 'Style';

  @override
  String get drumGeneratorSwingLabel => 'Swing';

  @override
  String get drumGeneratorSwingPattern => 'Pattern';

  @override
  String get drumGeneratorHumanizeLabel => 'Human feel';

  @override
  String get drumGeneratorIntroLabel => 'Count-in';

  @override
  String get drumGeneratorFillLabel => 'Fills';

  @override
  String get drumGeneratorSoundfontLabel => 'Soundfont';

  @override
  String get drumGeneratorLoadPattern => 'Load .gfdrum…';

  @override
  String get drumGeneratorLoadFailed =>
      'That file is not a valid .gfdrum pattern.';

  @override
  String get drumGeneratorFormatGuide => 'Format guide';

  @override
  String get drumGeneratorIntroNone => 'None';

  @override
  String get drumGeneratorIntroCountIn1 => '1 bar';

  @override
  String get drumGeneratorIntroCountIn2 => '2 bars';

  @override
  String get drumGeneratorFillOff => 'Off';

  @override
  String get drumGeneratorFillEvery4 => 'Every 4 bars';

  @override
  String get drumGeneratorFillEvery8 => 'Every 8 bars';

  @override
  String get drumGeneratorFillEvery16 => 'Every 16 bars';

  @override
  String get drumGeneratorFillRandom => 'Random';

  @override
  String get drumGeneratorBreakLabel => 'Breaks';

  @override
  String get drumGeneratorBreakNone => 'None';

  @override
  String get drumGeneratorBreakRare => 'Rare';

  @override
  String get drumGeneratorBreakOccasional => 'Sometimes';

  @override
  String get drumGeneratorBreakFrequent => 'Often';

  @override
  String get drumGeneratorCrashAfterFill => 'Crash after fill';

  @override
  String get drumGeneratorDynamicBuild => 'Dynamic build';

  @override
  String get drumGeneratorPlay => 'Play';

  @override
  String get drumGeneratorIntroChopsticksShort => 'Chopsticks';

  @override
  String get drumGeneratorBreaksLocked =>
      'The song form places the breaks: this setting comes back when it is off.';

  @override
  String get drumGeneratorCustomPatternCaption =>
      'A pattern of your own, written in a .gfdrum file: the question mark explains the format.';

  @override
  String get drumGeneratorCardDrums => 'Drums';

  @override
  String get drumGeneratorCardStructure => 'Structure';

  @override
  String get drumGeneratorCardSound => 'Sound';

  @override
  String get songFormStripTooltip =>
      'Tap a block to go there: stopped, Play starts the song at it; playing, the song moves there at the next bar';

  @override
  String get songFormTitle => 'Song form';

  @override
  String get transportSongFormTooltip =>
      'Song form: the verses, choruses and other blocks of the song, followed by the drums and the looper';

  @override
  String get songFormPanelHint =>
      'The shape of the song, shared by the whole project: the drum generators play it, and the MIDI Looper plays each section\'s loop in its blocks.';

  @override
  String get songFormOff => 'Off';

  @override
  String get songFormOffHint =>
      'Without a song form, the drummer plays in phrases and ends each one with a fill.';

  @override
  String get songFormTemplates => 'Templates';

  @override
  String get songFormTemplatesHint => 'Replaces the current form';

  @override
  String get songFormTemplatePop => 'Pop: verse, chorus, bridge, ending';

  @override
  String get songFormTemplateRock => 'Rock: intro, verse, chorus, ending';

  @override
  String get songFormTemplateBlues => 'Blues: three 12-bar choruses, ending';

  @override
  String get songFormTemplateJam => 'Jam: one verse that loops';

  @override
  String get songFormKindIntro => 'Intro';

  @override
  String get songFormKindVerse => 'Verse';

  @override
  String get songFormKindChorus => 'Chorus';

  @override
  String get songFormKindBridge => 'Bridge';

  @override
  String get songFormKindBreak => 'Break';

  @override
  String get songFormKindEnding => 'Ending';

  @override
  String get songFormAddBlock => 'Add a block';

  @override
  String get songFormTagFill => 'FILL';

  @override
  String get songFormTagStop => 'STOP';

  @override
  String get songFormEventFill => 'FILL';

  @override
  String get songFormEventCrash => 'CRASH';

  @override
  String get songFormEventBreak => 'BREAK';

  @override
  String get songFormEventEnd => 'END';

  @override
  String songFormBlockTitle(int index, String kind) {
    return 'Block $index: $kind';
  }

  @override
  String get songFormType => 'Type';

  @override
  String get songFormPart => 'Part';

  @override
  String get songFormNewPart => 'New part';

  @override
  String get songFormRenamePart => 'Rename the part';

  @override
  String get songFormRenamePartHint =>
      'Every block of this part is renamed. Its clips and chords follow.';

  @override
  String get songFormPartNameTaken => 'Another part already has this name';

  @override
  String get songFormRenameOk => 'Rename';

  @override
  String get songFormBars => 'Bars';

  @override
  String get songFormFillAtEnd => 'Fill at the end';

  @override
  String get songFormVariation => 'Groove';

  @override
  String songFormVariationAuto(String name) {
    return 'Auto ($name)';
  }

  @override
  String get songFormStopTransport => 'Stop the transport';

  @override
  String get songFormStopTransportHint =>
      'Also stops the looper and the other modules.';

  @override
  String get songFormHintIntro =>
      'Plays the lightest groove of the style, with no crash at its start. The count-in, if any, comes before it.';

  @override
  String get songFormHintBreak =>
      'The band drops out: the style\'s break, or one hit on beat 1 then silence. With a fill at the end, its last bar is the drummer\'s pickup.';

  @override
  String get songFormHintEnding =>
      'Plays the style\'s ending, then the drums stop. Always the last block.';

  @override
  String get songFormMoveEarlier => 'Earlier';

  @override
  String get songFormMoveLater => 'Later';

  @override
  String get songFormDuplicate => 'Duplicate';

  @override
  String get songFormDelete => 'Delete';

  @override
  String get songFormClose => 'Close';

  @override
  String get songFormDragHint => 'Long-press a block to drag it.';

  @override
  String songFormChordsTitle(String kind) {
    return 'Chords of every $kind block';
  }

  @override
  String get songFormChordsDetect => 'Detect from the loop';

  @override
  String get songFormChordsDetectTooltip =>
      'Reads the chords of this section\'s MIDI Looper loop. Check them: the same notes can have several chord names.';

  @override
  String songFormChordsNoLoop(String kind) {
    return 'Record a $kind loop in the MIDI Looper to detect its chords.';
  }

  @override
  String get songFormChordsHint =>
      'Tap a bar to write its chords; long-press to remove it. A grid shorter than its block repeats. The Bass Generator and Jam Mode follow these chords.';

  @override
  String get songFormChordsReplaceTitle => 'Replace the chords?';

  @override
  String songFormChordsReplaceBody(String kind) {
    return 'The chords written for $kind will be replaced by the ones read from the loop.';
  }

  @override
  String get songFormChordsReplace => 'Replace';

  @override
  String get songFormLoops => 'No ending block: the form loops.';

  @override
  String get songFormStops => 'The form stops after its ending.';

  @override
  String get songFormEmpty => 'Add a first block with +.';

  @override
  String songFormBarCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count bars',
      one: '1 bar',
    );
    return '$_temp0';
  }

  @override
  String songFormSummary(int blocks, int bars, String duration, int bpm) {
    String _temp0 = intl.Intl.pluralLogic(
      blocks,
      locale: localeName,
      other: '$blocks blocks',
      one: '1 block',
    );
    String _temp1 = intl.Intl.pluralLogic(
      bars,
      locale: localeName,
      other: '$bars bars',
      one: '1 bar',
    );
    return '$_temp0 · $_temp1 · $duration at $bpm BPM';
  }

  @override
  String songFormPlaying(int index, int count, String kind, int bar, int bars) {
    return 'Block $index/$count · $kind · bar $bar/$bars';
  }

  @override
  String get drumGeneratorDefaultSoundfont => 'Default soundfont';

  @override
  String get drumGeneratorFormatGuideTitle => 'Drum Pattern Format (.gfdrum)';

  @override
  String get drumGeneratorFormatGuideContent =>
      'A .gfdrum file is a YAML text file describing a drum pattern.\n\nStep grid notation:\nX = strong hit (~100)\nx = medium hit (~75)\no = soft hit (~55)\ng = ghost note (~28)\n. = rest\nSpaces and | in a grid are ignored. A grid can span two bars; grid: triplet splits each beat in three.\n\nSwing: feel (straight, swing_light, swing_hard) and swing_unit (8 = eighths, 16 = sixteenths)\nKit: kit (standard, room, power, electronic, tr808, jazz, brush, orchestra)\nVelocity fields: base_velocity, velocity_range\nTiming fields: timing_jitter, rush (in beats; negative plays ahead of the beat)\nSections: groove, fill, break, crash, intro, ending\nSection types: loop (one variation per phrase), sequence (bars in order)\nGroove variations can have a role (intro, verse, chorus, bridge) for the song form.\n\nThe full format is described on the website, under .gfdrum.';

  @override
  String get drumGeneratorNoPatternsFound => 'No patterns loaded';

  @override
  String get drumGeneratorFamilyRock => 'Rock';

  @override
  String get drumGeneratorFamilyJazz => 'Jazz';

  @override
  String get drumGeneratorFamilyFunk => 'Funk';

  @override
  String get drumGeneratorFamilyLatin => 'Latin';

  @override
  String get drumGeneratorFamilyCeltic => 'Celtic';

  @override
  String get drumGeneratorFamilyPop => 'Pop';

  @override
  String get drumGeneratorFamilyElectronic => 'Electronic';

  @override
  String get drumGeneratorFamilyWorld => 'World';

  @override
  String get drumGeneratorFamilyMetal => 'Metal';

  @override
  String get drumGeneratorFamilyCountry => 'Country';

  @override
  String get drumGeneratorFamilyFolk => 'Folk';

  @override
  String get drumGeneratorFamilyMarch => 'March';

  @override
  String get drumGeneratorFamilyReggae => 'Reggae';

  @override
  String get drumGeneratorFamilyRnb => 'R&B';

  @override
  String get drumGeneratorFamilyArabic => 'Arabic';

  @override
  String get drumGeneratorFamilyTurkish => 'Turkish';

  @override
  String get drumGeneratorFamilyPersian => 'Persian';

  @override
  String get drumGeneratorFamilyIndian => 'Indian';

  @override
  String get drumGeneratorFamilyFarEast => 'Far East';

  @override
  String get drumGeneratorCustomPattern => 'Custom pattern';

  @override
  String get drumGeneratorNoSoundfonts =>
      'No soundfonts — add one in Preferences';

  @override
  String get audioDeviceDisconnectedInput =>
      'Audio input device disconnected — using default';

  @override
  String get audioDeviceDisconnectedOutput =>
      'Audio output device disconnected — using default';

  @override
  String get usbAudioDebugTitle => 'USB Audio Devices';

  @override
  String get usbAudioDebugSubtitle =>
      'Detailed device information for multi-USB investigation';

  @override
  String get usbAudioDebugNoDevices => 'No audio devices found';

  @override
  String get usbAudioDebugRefresh => 'Refresh';

  @override
  String get usbAudioDebugDeviceId => 'Device ID';

  @override
  String get usbAudioDebugDirection => 'Direction';

  @override
  String get usbAudioDebugInput => 'Input';

  @override
  String get usbAudioDebugOutput => 'Output';

  @override
  String get usbAudioDebugInputOutput => 'Input + Output';

  @override
  String get usbAudioDebugSampleRates => 'Sample rates';

  @override
  String get usbAudioDebugChannelCounts => 'Channel counts';

  @override
  String get usbAudioDebugEncodings => 'Encodings';

  @override
  String get usbAudioDebugAddress => 'Address';

  @override
  String get usbAudioDebugAny => 'Any';

  @override
  String get usbAudioDebugPlatformOnly =>
      'Android only — not available on this platform';

  @override
  String get ccCategoryTargetLabel => 'Target category';

  @override
  String get ccCategoryGmCc => 'Standard GM CC';

  @override
  String get ccCategoryInstruments => 'Instruments';

  @override
  String get ccCategoryAudioEffects => 'Audio Effects';

  @override
  String get ccCategoryMidiFx => 'MIDI FX';

  @override
  String get ccCategoryLooper => 'Looper';

  @override
  String get ccCategoryTransport => 'Transport';

  @override
  String get ccCategoryGlobal => 'Global';

  @override
  String get ccCategoryChannelSwap => 'Channel Swap';

  @override
  String get ccTransportPlayStop => 'Play / Stop';

  @override
  String get ccTransportTapTempo => 'Tap Tempo';

  @override
  String get ccTransportMetronomeToggle => 'Metronome Toggle';

  @override
  String get ccGlobalSystemVolume => 'System Volume';

  @override
  String get ccGlobalSystemVolumeHint =>
      'CC 0-127 → System media volume (0-100%)';

  @override
  String get ccSlotPickerLabel => 'Slot';

  @override
  String get ccParamPickerLabel => 'Parameter';

  @override
  String get ccDirectValueLabel => 'Value to recall';

  @override
  String get ccAssignAddValue => 'Assign a value…';

  @override
  String get ccAssignNoValues => 'Nothing assigned yet';

  @override
  String get ccAssignMoveKnobOrButton => 'Move a CC knob or press button…';

  @override
  String ccAssignTitle(String slot) {
    return 'CC Assign — $slot';
  }

  @override
  String get ccAssignNoParams => 'No CC-controllable parameters for this slot.';

  @override
  String get ccAssignLearn => 'Learn';

  @override
  String get ccAssignMoveKnob => 'Move a CC knob…';

  @override
  String get ccParamModeAbsolute => 'absolute';

  @override
  String get ccParamModeToggle => 'toggle';

  @override
  String get ccParamModeCycle => 'cycle';

  @override
  String get ccParamModeHold => 'hold';

  @override
  String get ccParamModeDirect => 'direct';

  @override
  String ccSlotChannelShort(int channel) {
    return 'Ch $channel';
  }

  @override
  String get ccActionPickerLabel => 'Action';

  @override
  String get ccNoSlotsOfType => 'No slots of this type in the rack.';

  @override
  String get ccSwapInstrumentA => 'Instrument A';

  @override
  String get ccSwapInstrumentB => 'Instrument B';

  @override
  String get ccSwapCablesLabel => 'Swap cables (effect chains, Jam Mode links)';

  @override
  String get ccSwapNeedTwoSlots =>
      'Need at least 2 instrument slots in the rack.';

  @override
  String ccSwapDisplayLabel(String slotA, String slotB) {
    return 'Swap: $slotA ↔ $slotB';
  }

  @override
  String get ccSwapCablesYes => 'with cables';

  @override
  String get ccSwapCablesNo => 'channels only';

  @override
  String toastSwapped(String slotA, String slotB) {
    return 'Swapped: $slotA ↔ $slotB';
  }

  @override
  String toastBypassOn(String slotName) {
    return '$slotName — bypassed';
  }

  @override
  String toastBypassOff(String slotName) {
    return '$slotName — active';
  }

  @override
  String toastSystemVolume(int percent) {
    return 'System volume: $percent%';
  }

  @override
  String get toastOutputDeviceDisconnected =>
      'Audio output disconnected — back to the default output';

  @override
  String toastSoundfontLoaded(String fileName) {
    return 'Loaded: $fileName';
  }

  @override
  String toastSoundfontLoadError(String error) {
    return 'Couldn\'t load the soundfont: $error';
  }

  @override
  String get toastSoundfontUnloaded => 'Soundfont unloaded';

  @override
  String toastScaleLockOn(int channel) {
    return 'Scale lock on — channel $channel';
  }

  @override
  String toastScaleLockOff(int channel) {
    return 'Scale lock off — channel $channel';
  }

  @override
  String toastScaleTypeChanged(String scaleName, int channel) {
    return 'Scale: $scaleName — channel $channel';
  }

  @override
  String toastPatchSweep(int program, int channel) {
    return 'Program $program — channel $channel';
  }

  @override
  String toastBankSweep(int bank, int channel) {
    return 'Bank $bank — channel $channel';
  }

  @override
  String get toastPreferencesReset => 'All preferences reset';

  @override
  String get intervalNameUnison => 'Unison';

  @override
  String get intervalNameMinor2 => 'Minor 2nd';

  @override
  String get intervalNameMajor2 => 'Major 2nd';

  @override
  String get intervalNameMinor3 => 'Minor 3rd';

  @override
  String get intervalNameMajor3 => 'Major 3rd';

  @override
  String get intervalNamePerfect4 => 'Perfect 4th';

  @override
  String get intervalNameTritone => 'Tritone';

  @override
  String get intervalNamePerfect5 => 'Perfect 5th';

  @override
  String get intervalNameMinor6 => 'Minor 6th';

  @override
  String get intervalNameMajor6 => 'Major 6th';

  @override
  String get intervalNameMinor7 => 'Minor 7th';

  @override
  String get intervalNameMajor7 => 'Major 7th';

  @override
  String get intervalNameOctave => 'Octave';

  @override
  String intervalNameOctaves(int count) {
    return '$count octaves';
  }

  @override
  String intervalNameCompound(String base, int octaves) {
    return '$base +$octaves oct';
  }

  @override
  String intervalSemitones(String semitones) {
    return '$semitones st';
  }

  @override
  String intervalTooltipAbove(String name, int semitones) {
    return '$name, $semitones semitones above the played note';
  }

  @override
  String intervalTooltipBelow(String name, int semitones) {
    return '$name, $semitones semitones below the played note';
  }

  @override
  String get intervalTooltipUnison =>
      'Unison — the same pitch as the played note';

  @override
  String get vocoderWaveSaw => 'Saw';

  @override
  String get vocoderWaveSquare => 'Square';

  @override
  String get vocoderWaveChoral => 'Choral';

  @override
  String get vocoderWaveHarmony => 'Harmony';

  @override
  String get vocoderKnobNoise => 'NOISE';

  @override
  String get vocoderKnobSpeed => 'SPEED';

  @override
  String get vocoderKnobBandwidth => 'BW';

  @override
  String get vocoderKnobGate => 'GATE';

  @override
  String get vocoderMeterMic => 'MIC';

  @override
  String get vocoderMeterOut => 'OUT';

  @override
  String get latencyProbeTitle => 'Overdub latency';

  @override
  String get latencyProbeSubtitle =>
      'Measure how late the mic hears what the app plays';

  @override
  String get latencyProbeExplain =>
      'Plays six short sweeps through the speaker and listens for them on the microphone. Use the speaker: a microphone cannot hear headphones, and the measurement will correctly report that it found nothing.';

  @override
  String get latencyProbeStart => 'Measure';

  @override
  String get latencyProbeMeasuring => 'Measuring…';

  @override
  String get latencyProbeRoundTrip => 'Round trip';

  @override
  String get latencyProbeJitter => 'Jitter';

  @override
  String get latencyProbeConfidence => 'Confidence';

  @override
  String get latencyProbeShots => 'Usable sweeps';

  @override
  String get latencyProbeDrift => 'Clock drift';

  @override
  String get latencyProbeSkew => 'Counter skew';

  @override
  String latencyProbeDriftOverTake(String ms) {
    return 'A 4-minute take would slide $ms ms';
  }

  @override
  String latencyProbeShotsValue(int found, int total) {
    return '$found of $total';
  }

  @override
  String latencyProbeMs(String value) {
    return '$value ms';
  }

  @override
  String latencyProbeFramesSuffix(int frames) {
    return '$frames frames';
  }

  @override
  String latencyProbePpm(String value) {
    return '$value ppm';
  }

  @override
  String get latencyProbeFailed => 'No usable measurement';

  @override
  String get latencyProbeSilentInput =>
      'The microphone heard nothing. Check the microphone permission, and play through the speaker rather than headphones.';

  @override
  String get latencyProbeNeedsAudio =>
      'Audio capture is not running. Open a live input or the vocoder first.';

  @override
  String get latencyProbeHint =>
      'Keep the room quiet and hold the phone so the speaker faces the mic.';

  @override
  String get rehearsalsBackToRack => 'Back to the rack';

  @override
  String get rehearsalsTabLabel => 'Rehearse';

  @override
  String get rehearsalsTitle => 'Rehearsals';

  @override
  String get rehearsalsEmpty => 'No rehearsals yet';

  @override
  String get rehearsalsEmptyHint =>
      'Start a tune, set the tempo, and record your part. The rest of the band can join later.';

  @override
  String get rehearsalsNew => 'Start a tune';

  @override
  String get rehearsalCreateTitle => 'New rehearsal';

  @override
  String get rehearsalFieldTitle => 'Tune';

  @override
  String get rehearsalFieldTitleHint => 'Autumn Leaves';

  @override
  String get rehearsalFieldYourName => 'Your name';

  @override
  String get rehearsalFieldInstrument => 'Your instrument';

  @override
  String get rehearsalFieldTempo => 'Tempo';

  @override
  String get rehearsalFieldTimeSignature => 'Time signature';

  @override
  String get rehearsalFieldCountIn => 'Count-in';

  @override
  String rehearsalCountInBars(int bars) {
    String _temp0 = intl.Intl.pluralLogic(
      bars,
      locale: localeName,
      other: '$bars bars',
      one: '$bars bar',
    );
    return '$_temp0';
  }

  @override
  String get rehearsalCountInNone => 'None';

  @override
  String get rehearsalCreate => 'Create';

  @override
  String get rehearsalCancel => 'Cancel';

  @override
  String rehearsalPartsProgress(int done, int total) {
    return '$done of $total parts recorded';
  }

  @override
  String rehearsalBpmValue(String bpm) {
    return '$bpm BPM';
  }

  @override
  String rehearsalMeter(int num, int den) {
    return '$num/$den';
  }

  @override
  String get rehearsalDelete => 'Delete';

  @override
  String rehearsalDeleteConfirm(String title) {
    return 'Delete \"$title\" and every recording in it?';
  }

  @override
  String get rehearsalAddPart => 'Add a part';

  @override
  String get rehearsalNotRecorded => 'Not recorded yet';

  @override
  String rehearsalTakeLength(String seconds) {
    return '${seconds}s';
  }

  @override
  String get rehearsalMetronome => 'Metronome';

  @override
  String get rehearsalPlay => 'Play';

  @override
  String get rehearsalStop => 'Stop';

  @override
  String get rehearsalRecord => 'Record';

  @override
  String get rehearsalRerecord => 'Record again';

  @override
  String get rehearsalCountingIn => 'Counting in';

  @override
  String rehearsalBarBeat(int bar, int beat) {
    return 'Bar $bar  ·  beat $beat';
  }

  @override
  String get rehearsalMute => 'Mute';

  @override
  String get rehearsalGridFrozen =>
      'Once a part is recorded, the tempo can no longer be set here: every take is aligned to it. You can still move the first beat.';

  @override
  String get rehearsalNoCompensation =>
      'Latency has not been measured on this device, so a new take may sit behind the beat.';

  @override
  String get instrumentVocals => 'Vocals';

  @override
  String get instrumentGuitar => 'Acoustic guitar';

  @override
  String get instrumentElectricGuitar => 'Electric guitar';

  @override
  String get instrumentBassGuitar => 'Bass';

  @override
  String get instrumentDrums => 'Drums';

  @override
  String get instrumentKeyboard => 'Keyboard';

  @override
  String get instrumentSynth => 'Synth';

  @override
  String get instrumentViolin => 'Violin';

  @override
  String get instrumentSaxophone => 'Saxophone';

  @override
  String get instrumentTrumpet => 'Trumpet';

  @override
  String get instrumentPercussion => 'Percussion';

  @override
  String get instrumentOther => 'Other';

  @override
  String get masterImport => 'Play along to a recording';

  @override
  String get masterImporting => 'Importing…';

  @override
  String masterImportFailed(String formats) {
    return 'That file could not be read. These formats work: $formats.';
  }

  @override
  String get masterTitle => 'Recording';

  @override
  String get masterRemove => 'Remove the recording';

  @override
  String masterRemoveConfirm(String name) {
    return 'Remove \"$name\" from this rehearsal?';
  }

  @override
  String get masterAlign => 'Set the first downbeat';

  @override
  String get masterAlignTitle => 'Align the grid';

  @override
  String get masterAlignHint =>
      'Play the recording and tap along on the beat to set the tempo, then drag the marker to the first downbeat.';

  @override
  String get masterTapTempo => 'Tap the beat';

  @override
  String get masterTapMore => 'Keep tapping…';

  @override
  String masterDownbeatAt(String time) {
    return 'First downbeat at $time';
  }

  @override
  String get masterNudgeBack => '10 ms earlier';

  @override
  String get masterNudgeForward => '10 ms later';

  @override
  String get masterCheck => 'Check two bars';

  @override
  String get masterDone => 'Done';

  @override
  String get masterVideoAudioOnly =>
      'Video files are imported for their audio only.';

  @override
  String get masterMetronomeOff =>
      'The click is off: the recording is the timing reference now.';

  @override
  String get nearbyTitle => 'Nearby';

  @override
  String get nearbyShare => 'Share this rehearsal';

  @override
  String get nearbyHint =>
      'Have the others scan this, or send them the link below.';

  @override
  String get nearbyStop => 'Stop sharing';

  @override
  String get nearbyStart => 'Start sharing';

  @override
  String get nearbyNoNetwork =>
      'This device is not on a network. Join the same Wi-Fi as the others, or turn on a hotspot.';

  @override
  String get nearbyWaiting => 'Waiting for someone to join…';

  @override
  String nearbyPeers(int count) {
    return '$count connected';
  }

  @override
  String get nearbyJoin => 'Join a rehearsal';

  @override
  String get nearbyScan => 'Scan the code';

  @override
  String get nearbyConnecting => 'Connecting…';

  @override
  String get nearbySyncing => 'Syncing…';

  @override
  String get nearbySynced => 'Up to date';

  @override
  String nearbySyncedWith(int takes) {
    return 'Received $takes parts';
  }

  @override
  String nearbyFailed(String reason) {
    return 'Could not sync: $reason';
  }

  @override
  String get nearbyWrongCode => 'That code does not match this rehearsal.';

  @override
  String get nearbyScanUnsupported =>
      'This device has no scanner. Type the code from the other device instead.';

  @override
  String nearbyHostAddress(String host, int port) {
    return '$host · port $port';
  }

  @override
  String get syncStepHandshake => 'Saying hello';

  @override
  String get syncStepManifest => 'Comparing';

  @override
  String get syncStepSending => 'Sending';

  @override
  String get syncStepReceiving => 'Receiving';

  @override
  String get syncStepDone => 'Done';

  @override
  String get nearbyLink => 'Link';

  @override
  String get nearbyCopyLink => 'Copy the link';

  @override
  String get nearbyCopied => 'Copied';

  @override
  String get nearbyLinkHint =>
      'No camera on the other device? Copy this link and send it to them — they paste it into Join.';

  @override
  String get nearbyPasteLink => 'Paste the link from the other device';

  @override
  String get nearbyPasteFromClipboard => 'Paste';

  @override
  String get nearbyLooksLikeCode =>
      'That is the short code, which is not enough on its own. Copy the whole link from the other device.';

  @override
  String get nearbyNotALink => 'That is not a GrooveForge rehearsal link.';

  @override
  String get nearbyScanTitle => 'Point the camera at the code';

  @override
  String get nearbyScanHint =>
      'Hold it steady over the code on the other device.';

  @override
  String get nearbyScanPermission =>
      'GrooveForge needs the camera to read the code. You can type the link instead.';

  @override
  String get nearbyScanOr => 'or';

  @override
  String get nearbyScanOpen => 'Scan a code';

  @override
  String get joinIdentityTitle => 'Who are you?';

  @override
  String get joinIdentityHint => 'The others will see this name on your part.';

  @override
  String get joinIdentityConfirm => 'Join';

  @override
  String get rehearsalDeleteTake => 'Delete this recording';

  @override
  String rehearsalTakeDropped(int ms) {
    return 'This take lost $ms ms of audio and will not line up with the click. Record it again.';
  }

  @override
  String get rehearsalCleanTake => 'Remove the speaker bleed';

  @override
  String get rehearsalCleaning => 'Removing the speaker…';

  @override
  String get rehearsalCleanDone =>
      'Speaker bleed removed. The original is kept beside it.';

  @override
  String get rehearsalCleanFailed =>
      'Could not remove the speaker from this take.';

  @override
  String rehearsalDeleteTakeConfirm(String instrument) {
    return 'Delete your recording of $instrument? The others will lose it too, next time you sync.';
  }

  @override
  String rehearsalOthersPart(String name) {
    return '$name\'s part';
  }

  @override
  String get rehearsalYourPart => 'Your part';

  @override
  String get liveConnected => 'Connected — parts appear as they are recorded';

  @override
  String get liveRefresh => 'Sync now';

  @override
  String get rehearsalRemovePart => 'Remove this part';

  @override
  String rehearsalRemovePartConfirm(String instrument) {
    return 'Remove your $instrument part? It disappears for everyone, along with anything recorded on it.';
  }

  @override
  String get rehearsalRecordFromRack => 'Record from the rack';

  @override
  String get rehearsalInputRack => 'Rack';

  @override
  String get rehearsalPartActions => 'More';

  @override
  String get rehearsalMemberHere => 'Here now';

  @override
  String get rehearsalMemberAway => 'Not connected';

  @override
  String get rehearsalsJoin => 'Join a tune';

  @override
  String get guideTabRehearsals => 'Rehearsals';

  @override
  String get guideRehearsalIntroTitle => 'Rehearsing together';

  @override
  String get guideRehearsalIntroBody =>
      'Rehearse, in the rack\'s project menu, is for a band learning a tune. Everyone records their own part over a shared click, on their own device, and every device ends up with all the parts.\n\nNothing is uploaded anywhere. The devices talk straight to each other, so a rehearsal works in a room with no internet at all.';

  @override
  String get guideRehearsalStartTitle => 'Starting a tune';

  @override
  String get guideRehearsalStartBody =>
      'Start a tune, give it a name, and say what you play. Set the tempo and the time signature, or tap the beat if you would rather feel it than count it.\n\nTo play along to a recording, import it as the master track: MP3, FLAC and WAV everywhere, and on Android also M4A, AAC and the sound of a video. Then tap along to the beat and drag the marker onto the first downbeat, so the bars line up with the music. The click then switches off: the recording sets the tempo.';

  @override
  String get guideRehearsalRecordTitle => 'Recording your part';

  @override
  String get guideRehearsalRecordBody =>
      'Add a part for your instrument and press record. A count-in plays first, two bars by default, and recording starts on the downbeat.\n\nEvery device takes a moment to play sound and another to record it, which would put your take late against the others. The app measures that delay on your device and moves your take back by it, so what you played on the beat lands on the beat. Measure it once with Calibrate in the tune, or from Preferences, and again when you change headphones or switch to a Bluetooth speaker: the delay belongs to the gear, not to the tune.\n\nYou record your own parts and nobody else\'s. Yours can be re-recorded or deleted as often as you like.';

  @override
  String get guideRehearsalMonitoringNote =>
      'Record with headphones, or with an external microphone kept away from the speaker. Through the built-in speaker, the microphone hears the click and the parts already recorded, and they all end up in your take.';

  @override
  String get guideRehearsalShareTitle => 'Getting the band together';

  @override
  String get guideRehearsalShareBody =>
      'The first time, one person opens the tune and taps the share icon; the others open Rehearse and tap Join a tune: on a phone they scan the code, on a computer they paste the link. After that, the devices know each other: opening the same tune is enough, and they find each other within a few seconds.\n\nA dot next to each part shows whether its player is connected. What you record reaches everyone in the room as soon as you stop, and what you missed while away arrives the next time you are all together.';

  @override
  String get guideRehearsalHotspotTitle => 'When there is no Wi-Fi';

  @override
  String get guideRehearsalHotspotBody =>
      'Everyone has to be on the same network. Phones on mobile data cannot see each other, and rehearsal rooms rarely have usable Wi-Fi, so one person makes the network:\n\n1. One phone turns on its personal hotspot, in the phone\'s own settings (usually under Connections or Network).\n2. Everyone else joins that hotspot from their Wi-Fi settings, like any network.\n3. Everyone opens the tune. The devices find each other within a few seconds.\n\nIt does not have to be the same person every time: if the usual host is away, anybody else turns theirs on and the rest join it. There is nothing to scan again.';

  @override
  String get guideRehearsalHotspotNote =>
      'Sharing parts uses no mobile data: it never leaves the room. Some phones ask to turn mobile data on before sharing a hotspot, but the rehearsal itself does not use any.';

  @override
  String get rehearsalTakePending => 'Not sent yet';

  @override
  String get rehearsalSyncIncomplete =>
      'Stay connected: not everyone has the latest takes yet.';

  @override
  String get rehearsalTakeAwaitingAudio => 'Waiting for audio';

  @override
  String get rehearsalTempoTitle => 'Tempo';

  @override
  String get rehearsalTuneTempo => 'Tune tempo';

  @override
  String get rehearsalTuneTempoHint =>
      'Shared with the band. Recordings are re-rendered to match.';

  @override
  String get rehearsalPracticeSpeed => 'Practice speed';

  @override
  String get rehearsalPracticeSpeedHint =>
      'Only on this device. Slow a passage down without changing pitch.';

  @override
  String rehearsalPracticeSpeedValue(int percent) {
    return '$percent%';
  }

  @override
  String get rehearsalRendering => 'Adjusting the recordings…';

  @override
  String get rehearsalMeterFrozen =>
      'Metre locked: a part is already recorded against it.';

  @override
  String get rehearsalCalibrate => 'Calibrate';

  @override
  String get rehearsalCalibrateTitle => 'Measure this device';

  @override
  String get rehearsalCalibrateBody =>
      'Your device takes a moment to play sound, and another to capture it. Together that delay would put every take behind the beat, so it is measured once and subtracted from what you record.\n\nThe measurement plays a few short sweeps and listens for them coming back through the microphone — so it has to be able to hear them:\n\n•  Use the speaker, not headphones. On headphones the microphone hears nothing and the measurement fails.\n•  Turn the volume up.\n•  Keep the room quiet for the few seconds it takes.\n\nMeasure again after switching to a Bluetooth speaker or headset: the delay belongs to the gear, not to the tune, and Bluetooth adds a great deal of it.';

  @override
  String get rehearsalCalibrateStart => 'Measure now';

  @override
  String get rehearsalRemoveMember => 'Remove this player';

  @override
  String rehearsalRemoveMemberConfirm(String name, int count) {
    return 'Remove $name from this tune? Their $count recording(s) go too, on every device.';
  }

  @override
  String get rehearsalRemoveMemberHere =>
      'For a device that is gone for good. Their parts go too.';

  @override
  String get rehearsalDocuments => 'Scores';

  @override
  String get rehearsalDocumentsEmpty => 'No scores yet';

  @override
  String get rehearsalDocumentsEmptyHint =>
      'Add a score, a chart or a photo of one. Everyone in the tune gets a copy.';

  @override
  String get rehearsalDocumentAdd => 'Add a score';

  @override
  String get rehearsalDocumentRemove => 'Remove';

  @override
  String rehearsalDocumentRemoveConfirm(String name) {
    return 'Remove \"$name\" from this tune? It goes from every device.';
  }

  @override
  String rehearsalDocumentAddedBy(String name) {
    return 'Added by $name';
  }

  @override
  String rehearsalDocumentSize(int kb) {
    return '$kb kB';
  }

  @override
  String get rehearsalDocumentWaiting => 'Waiting for the file';

  @override
  String get rehearsalDocumentNoViewer =>
      'Nothing on this device can open that file.';

  @override
  String get rehearsalChordGrid => 'Chords';

  @override
  String get rehearsalChordGridEmpty => 'Write the chords';

  @override
  String get rehearsalChordAddBar => 'Add a bar';

  @override
  String get rehearsalChordRemoveBar => 'Remove this bar';

  @override
  String rehearsalChordBar(int bar) {
    return 'Bar $bar';
  }

  @override
  String get rehearsalChordSlots => 'Chords per bar';

  @override
  String get rehearsalChordHint => 'Am7, C#m7, Gm7b5, C6/9, Am(M7)/B…';

  @override
  String get rehearsalChordInvalid => 'Not a chord I can read';

  @override
  String get rehearsalChordExpand => 'Show the whole chart';

  @override
  String get rehearsalChordCollapse => 'Collapse to one line';

  @override
  String get rehearsalChordClear => 'Clear';

  @override
  String get rehearsalChordSave => 'Save';

  @override
  String rehearsalChordBarCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count bars',
      one: '1 bar',
    );
    return '$_temp0';
  }

  @override
  String rehearsalRouteUncalibrated(String device) {
    return '$device has not been measured. A take recorded through it will sit well behind the beat.';
  }

  @override
  String get rehearsalRouteBluetoothHint =>
      'Bluetooth adds a long delay of its own, and it differs from one headset to the next.\n\nThe microphone cannot hear your headphones through the air, so hold one earcup against the phone\'s microphone while the measurement runs. That way it hears the sweeps coming back through the headset and measures the real delay, Bluetooth and all.';

  @override
  String get rehearsalRouteWiredHint =>
      'Wired headphones are plugged in, so the sweeps play in the headphones, not through the speaker.\n\nHold one earcup against the phone\'s microphone while the measurement runs, and keep the room quiet. If your headphones have their own microphone, hold the earcup against that one instead.';

  @override
  String get audioRouteWired => 'Your wired headset';

  @override
  String get masterZoomIn => 'Zoom in';

  @override
  String get masterZoomOut => 'Zoom out';

  @override
  String get masterZoomReset => 'Whole recording';

  @override
  String get masterSkipSilence => 'Skip the silence';

  @override
  String get masterBpmFiner => 'Slower by 0.1';

  @override
  String get masterBpmFaster => 'Faster by 0.1';

  @override
  String masterZoomLevel(int zoom) {
    return '×$zoom';
  }

  @override
  String get masterBeatLinesHint =>
      'The red lines are the beats. Zoom in and adjust the tempo until they land on the sound.';

  @override
  String get rehearsalTempoFromMaster =>
      'Set by the recording — change it on the grid alignment screen.';

  @override
  String rackAddOnlyOne(String name) {
    return '$name is already in the rack: one at a time for now, as it has a single synth.';
  }

  @override
  String get rackAddOnlyOneTheremin =>
      'The Theremin is already in the rack: there is only one, as it can play from the camera.';

  @override
  String get rackDuplicateModule => 'Duplicate';

  @override
  String rackDuplicateCopyName(String name) {
    return '$name (copy)';
  }

  @override
  String get rackFlipToBack => 'Turn the rack around: jacks and cables';

  @override
  String get rackFlipToFront => 'Turn the rack around: controls';

  @override
  String get audioOutputPathTitle => 'Audio output path';

  @override
  String audioOutputPathFast(String ms) {
    return 'Low latency ($ms ms buffer).';
  }

  @override
  String audioOutputPathFastShared(String ms) {
    return 'Low latency, shared endpoint ($ms ms buffer). A few milliseconds dearer than exclusive; nothing to do.';
  }

  @override
  String get audioOutputPathSlow =>
      'Slow path: Android refused low latency for this stream. Changing output device may get it back.';

  @override
  String get audioOutputPathLatched =>
      'Slow path, locked for this session: GrooveForge gave up low latency after the phone\'s audio service failed on it. Playing will feel delayed — around a quarter of a second — until you restore it below.';

  @override
  String get audioOutputPathUsbDirect =>
      'Direct USB output is driving the sound, so Android\'s latency does not apply.';

  @override
  String get audioOutputPathNoStream => 'No audio stream open yet.';

  @override
  String get audioOutputPathRestore => 'Restore low latency';

  @override
  String get audioOutputPathRestoring => 'Reopening the audio stream…';

  @override
  String get audioOutputPathRestoreFailed =>
      'Low latency is still refused. Restarting GrooveForge clears it; if it comes back at once, this phone\'s audio service is failing on the fast path.';

  @override
  String get audioOutputPathIndicatorTooltip =>
      'Audio is delayed — tap for details';

  @override
  String get audioOutputPathRestartHint =>
      'Force-quitting GrooveForge also clears this, and is the fastest fix if you are on stage.';

  @override
  String get ccReleaseValueTitle => 'Neutral value on release';

  @override
  String get ccReleaseValueHelp =>
      'For ribbons and touch strips that jump back to 0 when you lift your finger. Leave off for knobs, faders, wheels, pedals and pads. If your controller has a hold or latch mode, use it to keep the last value.';

  @override
  String ccReleaseValueLabel(int value) {
    return 'Value: $value';
  }

  @override
  String ccReleaseValueSummary(int value) {
    return 'returns to $value on release';
  }

  @override
  String ccReleaseValueDialogTitle(int cc) {
    return 'CC $cc: release';
  }

  @override
  String get ccGmBankSelect => 'Bank Select (MSB)';

  @override
  String get ccGmModWheel => 'Modulation Wheel (Vibrato)';

  @override
  String get ccGmBreath => 'Breath Control';

  @override
  String get ccGmFootPedal => 'Foot Pedal';

  @override
  String get ccGmPortamentoTime => 'Portamento Time';

  @override
  String get ccGmMainVolume => 'Main Volume';

  @override
  String get ccGmPan => 'Pan (Stereo)';

  @override
  String get ccGmExpression => 'Expression';

  @override
  String get ccGmSustainPedal => 'Sustain Pedal';

  @override
  String get ccGmPortamento => 'Portamento';

  @override
  String get ccGmResonance => 'Resonance (Filter)';

  @override
  String get ccGmCutoff => 'Frequency Cutoff (Filter)';

  @override
  String get ccGmReverbSend => 'Reverb Send Level';

  @override
  String get ccGmChorusSend => 'Chorus Send Level';

  @override
  String get ccSysNextSoundfont => '[System] Next Soundfont';

  @override
  String get ccSysPrevSoundfont => '[System] Prev Soundfont';

  @override
  String get ccSysNextPatch => '[System] Next Program/Patch';

  @override
  String get ccSysPrevPatch => '[System] Prev Program/Patch';

  @override
  String get ccSysPatchSweep => '[System] Absolute Patch Sweep';

  @override
  String get ccSysBankSweep => '[System] Absolute Bank/Tone Sweep';

  @override
  String get ccSysJamMode => '[System] Start/Stop Jam Mode';

  @override
  String get ccSysCycleScale => '[System] Cycle Scale Type';

  @override
  String get ccSysMidiLooperLoop => '[MIDI Looper] Loop Button';

  @override
  String get ccSysMidiLooperStop => '[MIDI Looper] Stop';

  @override
  String get ccSysAudioLooperLoop => '[Audio Looper] Loop Button';

  @override
  String get ccSysAudioLooperStop => '[Audio Looper] Stop';

  @override
  String get ccSysMuteChannels => '[System] Mute / Unmute Channels';

  @override
  String get ccParamMix => 'Mix';

  @override
  String get ccParamWaveform => 'Waveform';

  @override
  String get ccParamVolume => 'Volume';

  @override
  String get ccParamToggleOnOff => 'Toggle On/Off';

  @override
  String get ccParamStop => 'Stop';

  @override
  String get ccParamLevel => 'Level';

  @override
  String get ccParamBypass => 'Bypass';

  @override
  String get ccParamVibratoDepth => 'Vibrato Depth';

  @override
  String get ccParamVibrato => 'Vibrato';

  @override
  String get ccParamTuneOnOff => 'Tune On/Off';

  @override
  String get ccParamTone => 'Tone';

  @override
  String get ccParamTime => 'Time';

  @override
  String get ccParamThreshold => 'Threshold';

  @override
  String get ccParamSwing => 'Swing';

  @override
  String get ccParamSustain => 'Sustain';

  @override
  String get ccParamStrength => 'Strength';

  @override
  String get ccParamStartStop => 'Start / Stop';

  @override
  String get ccParamSnapOnOff => 'Snap On/Off';

  @override
  String get ccParamSemitones => 'Semitones';

  @override
  String get ccParamSelectPatch => 'Select Patch';

  @override
  String get ccParamScaleType => 'Scale Type';

  @override
  String get ccParamRetune => 'Retune';

  @override
  String get ccParamRecallScale => 'Recall Scale';

  @override
  String get ccParamRecallRoot => 'Recall Root';

  @override
  String get ccParamRate => 'Rate';

  @override
  String get ccParamRangeOctaves => 'Range (octaves)';

  @override
  String get ccParamPrevSoundfont => 'Previous Soundfont';

  @override
  String get ccParamPrevPattern => 'Previous Pattern';

  @override
  String get ccParamPrevPatch => 'Previous Patch';

  @override
  String get ccParamPickupType => 'Pickup type';

  @override
  String get ccParamPickup => 'Pickup';

  @override
  String get ccParamPickPosition => 'Pick position';

  @override
  String get ccParamPedalSustain => 'Pedal sustain';

  @override
  String get ccParamPedal => 'Pedal';

  @override
  String get ccParamPattern => 'Pattern';

  @override
  String get ccParamPatchKnob => 'Patch (knob)';

  @override
  String get ccParamPalmMuteOnOff => 'Palm mute on/off';

  @override
  String get ccParamPalmMute => 'Palm mute';

  @override
  String get ccParamPickNoise => 'Pick noise';

  @override
  String get ccParamFretMute => 'Fret mute on/off';

  @override
  String get ccParamGhostVelocity => 'Ghost note velocity';

  @override
  String get ccParamLegatoHold => 'Legato (hold)';

  @override
  String get ccParamFretMuteHold => 'Fret mute (hold)';

  @override
  String get ccParamPalmMuteHold => 'Palm mute (hold)';

  @override
  String get ccParamFretMuteSlider => 'Fret mute (slider)';

  @override
  String get ccParamFretBuzz => 'Fret buzz';

  @override
  String get ccParamFingerNoise => 'Finger noise';

  @override
  String get ccParamFingerSlide => 'Finger slide';

  @override
  String get ccParamSlideAuto => 'Slide auto on/off';

  @override
  String get ccParamGuitar => 'Guitar';

  @override
  String get ccParamBody => 'Body';

  @override
  String get ccParamNoisesOnly => 'Noises only on/off';

  @override
  String get ccParamNoiseSamples => 'Recorded noises on/off';

  @override
  String get ccParamHd => 'HD strings on/off';

  @override
  String get ccParamOverlapLegato => 'Overlap legato on/off';

  @override
  String get ccParamNoiseMix => 'Noise Mix';

  @override
  String get ccParamNextSoundfont => 'Next Soundfont';

  @override
  String get ccParamNextScaleInFamily => 'Next Scale (in family)';

  @override
  String get ccParamNextPattern => 'Next Pattern';

  @override
  String get ccParamNextPatch => 'Next Patch';

  @override
  String get ccParamMute => 'Mute';

  @override
  String get ccParamMode => 'Mode';

  @override
  String get ccParamMidiLoopButton => 'Loop Button (Record/Play/Overdub)';

  @override
  String get ccParamAudioLoopButton => 'Loop Button (Arm/Record/Play/Overdub)';

  @override
  String get ccParamLegatoOnOff => 'Legato on/off (hammer-on / pull-off)';

  @override
  String get ccParamLatchRoot => 'Latch Root from Held Notes';

  @override
  String get ccParamInputGain => 'Input Gain';

  @override
  String get ccParamHumanFeel => 'Human Feel';

  @override
  String get ccParamGateThreshold => 'Gate Threshold';

  @override
  String get ccParamGain => 'Gain';

  @override
  String get ccParamFeedback => 'Feedback (larsen)';

  @override
  String get ccParamFeedbackHarmonic => 'Feedback harmonic';

  @override
  String get ccParamEnvRelease => 'Envelope Release';

  @override
  String get ccParamDriveType => 'Drive type';

  @override
  String get ccParamDriveOnOff => 'Drive on/off';

  @override
  String get ccParamDrive => 'Drive';

  @override
  String get ccParamDivision => 'Division';

  @override
  String get ccParamDetectionMode => 'Detection Mode';

  @override
  String get ccParamDepth => 'Depth';

  @override
  String get ccParamChordType => 'Chord Type';

  @override
  String get ccParamChipArpOnOff => 'Chiptune Arp On/Off';

  @override
  String get ccParamChipArpChord => 'Chiptune Arp Chord';

  @override
  String get ccParamCenter => 'Center';

  @override
  String get ccParamCabOnOff => 'Cab on/off';

  @override
  String get ccParamBpmSync => 'BPM Sync';

  @override
  String get ccParamBaseNote => 'Base Note';

  @override
  String get ccParamBandwidth => 'Bandwidth';

  @override
  String get ccParamAttack => 'Attack';

  @override
  String get ccParamArpRate => 'Arp Rate (PAL/NTSC)';

  @override
  String get ccParamAmpOnOff => 'Amp on/off';

  @override
  String get ccParamAmount => 'Amount';

  @override
  String get guideTabStart => 'Start here';

  @override
  String get guideTabModules => 'Modules';

  @override
  String get guideRulesTitle => 'How sound moves between modules';

  @override
  String get guideRulesIntro =>
      'Tap the cable icon at the end of the looper\'s bar, under the transport, to see the back of your modules. That is where you connect them with cables.';

  @override
  String get guideRuleInstrument =>
      'An instrument plays through the speakers on its own. You do not need a cable to hear it.';

  @override
  String get guideRuleColours =>
      'Yellow cables carry notes (MIDI), from a keyboard to an instrument. Red cables carry sound, both channels of it.';

  @override
  String get guideRuleEffect =>
      'To put an effect after an instrument, cable the instrument\'s AUDIO OUT into the effect\'s AUDIO IN. What comes out of the effect goes to the speakers.';

  @override
  String get guideRuleDraw =>
      'To draw a cable, long-press a socket and drag it to another one. Sockets that accept it light up while you drag.';

  @override
  String get guideWatchClip => 'Watch the clip';

  @override
  String get guideRecipeScaleTitle => 'Play in a scale';

  @override
  String get guideRecipeScaleSteps =>
      'Every new project has a keyboard and a Xen module.\nHold a key and tap a scale, for example Blues. Xen switches on, and the key you hold becomes the root note.\nOpen Family for other traditions: maqamat, ragas, Japanese scales and more.';

  @override
  String get guideRecipeScaleResult =>
      'Grey keys are outside the scale: press one and you hear the nearest note that fits.';

  @override
  String get guideRecipeEffectTitle => 'Add an effect to your keyboard';

  @override
  String get guideRecipeEffectSteps =>
      'Tap + and pick an effect, for example Reverb.\nTap the cable icon at the end of the looper\'s bar.\nLong-press the keyboard\'s red AUDIO OUT and drag it to the effect\'s AUDIO IN.\nTap the back arrow and play.';

  @override
  String get guideRecipeEffectResult =>
      'You hear the keyboard through the effect. Turn its knobs to change the sound.';

  @override
  String get guideRecipeRemoveTitle => 'Remove a cable or a module';

  @override
  String get guideRecipeRemoveSteps =>
      'A cable: in the cable view, tap the small ✕ in the middle of the cable, then Disconnect.\nA module: tap the bin icon at the top of the module, then Remove. Its cables go with it.';

  @override
  String get guideRecipeRemoveResult => '';

  @override
  String get guideRecipeGuitarTitle => 'Play the guitar from the keyboard';

  @override
  String get guideRecipeGuitarSteps =>
      'Tap + and pick Riff.\nIn the cable view, drag the keyboard\'s yellow MIDI OUT to Riff\'s MIDI IN.\nPlay: you hear the piano and the guitar together.\nTo hear only the guitar, set the keyboard\'s sound menu to None (MIDI only).';

  @override
  String get guideRecipeGuitarResult =>
      'Riff has no keys of its own: the keyboard sends it the notes.';

  @override
  String get guideRecipeAmpTitle => 'Put the guitar through the amp';

  @override
  String get guideRecipeAmpSteps =>
      'Tap + and pick Amp.\nIn the cable view, drag Riff\'s AUDIO OUT to the Amp\'s AUDIO IN.\nPlay, and turn Drive on the Amp.';

  @override
  String get guideRecipeAmpResult =>
      'The clean guitar gets crunchy or distorted.';

  @override
  String get guideRecipeControllerTitle => 'Connect a MIDI controller';

  @override
  String get guideRecipeControllerSteps =>
      'Plug it in over USB (with an OTG adapter on a phone), or switch on a Bluetooth MIDI controller.\nOpen Preferences with the gear icon.\nUnder MIDI Connection, tap Connect MIDI Device and pick it.';

  @override
  String get guideRecipeControllerResult =>
      'It plays the module whose MIDI CH badge (just the number on a phone) matches the channel it sends on, usually 1.';

  @override
  String get guideRecipeLearnTitle => 'Map a knob';

  @override
  String get guideRecipeLearnSteps =>
      'Tap the sliders icon at the top of a module.\nTap Learn next to a control, for example Palm mute.\nMove a knob or press a pad on your controller.';

  @override
  String get guideRecipeLearnResult =>
      'The control now follows your hardware. The mapping is saved with the project.';

  @override
  String get guideRecipeDrumsTitle => 'Start a drum beat';

  @override
  String get guideRecipeDrumsSteps =>
      'Tap + and pick Drum Generator.\nPick a pattern from the menu.\nSwitch Active on and press play at the top.';

  @override
  String get guideRecipeDrumsResult =>
      'The beat follows the tempo in the transport bar.';

  @override
  String get guideRecipeLoopTitle => 'Record a loop';

  @override
  String get guideRecipeLoopSteps =>
      'Tap + and pick Audio Looper.\nIn the cable view, cable the keyboard\'s AUDIO OUT into the looper\'s AUDIO IN.\nPress the looper\'s record button. Recording starts on the first beat of the next bar.\nPlay, then press it again: recording stops at the end of the bar and the loop plays. Press it once more to add a layer.';

  @override
  String get guideRecipeLoopResult =>
      'If the tempo was stopped, it starts and gives you one bar to get ready.';

  @override
  String get guideRecipeProjectsTitle => 'Save and open projects';

  @override
  String get guideRecipeProjectsSteps =>
      'Tap the folder icon at the top.\nSave As… writes your modules, cables and settings to a .gf file. Save writes them back to the open project\'s file, after a warning.\nNew Project starts over with a keyboard and Xen. Anything not saved is lost.\nOpen Project loads a saved file.';

  @override
  String get guideRecipeProjectsResult =>
      'The app also keeps your current session between launches, except in the web demo. Made a mistake? Undo, at the top, steps back one change (Ctrl+Z on a computer); History, in the folder menu, lists every change with its time: tap one to bring the project back to that moment.';

  @override
  String get guideModulesIntro =>
      'Everything the + button at the bottom of the rack can add. Hold the handle on the left of a module to move it; tap the handle to fold the module down to its header (it keeps playing), and its name to rename it. Duplicate, in its header or its ⋮ menu, adds a copy with the same settings right under it, without cables. To fit more modules on screen, turn on Compact mode in Preferences (on by default on a phone): smaller controls, explanations behind the ? in each header, and MIDI controller settings behind its CC button.';

  @override
  String get guideVocoderNote =>
      'Use wired headphones or speakers: Bluetooth adds too much delay to sing live.';

  @override
  String get guideJackLegendTitle => 'Socket and cable colours';

  @override
  String get guideJackMidi => 'notes and controls (MIDI)';

  @override
  String get guideJackAudioL => 'sound, left';

  @override
  String get guideJackAudioR => 'sound, right';

  @override
  String get guideJackData => 'a MIDI cable carrying chords or a scale';

  @override
  String get guideJackTune =>
      'a MIDI cable carrying a Xen scale and its tuning';

  @override
  String get guideJackLegendData => 'Harmony cables';

  @override
  String get guideMidiHardwareStep3 =>
      'It plays the module whose MIDI CH badge (just the number on a phone) matches the channel it sends on, usually 1. Tap the badge on a module to change its channel.';

  @override
  String get gfpaAmpAmp => 'Amp';

  @override
  String get gfpaAmpBass => 'Bass';

  @override
  String get gfpaAmpCaptionCab =>
      'One, two or four 12-inch speakers, or IR: a real cabinet\'s response, loaded from a file.';

  @override
  String get gfpaAmpCab => 'Cab';

  @override
  String get gfpaAmpDrive => 'Drive';

  @override
  String get gfpaAmpGain => 'Gain';

  @override
  String get gfpaAmpMiddle => 'Middle';

  @override
  String get gfpaAmpModel => 'Model';

  @override
  String get gfpaAmpPreamp => 'Preamp';

  @override
  String get gfpaAmpOverdrive => 'Overdrive';

  @override
  String get gfpaAmpSpeakers => 'Speakers';

  @override
  String get gfpaAmpTreble => 'Treble';

  @override
  String get gfpaArpeggiatorCaptionGate =>
      'Gate is how long each note lasts in its step: short for staccato, full for legato.';

  @override
  String get gfpaArpeggiatorDivision => 'Division';

  @override
  String get gfpaArpeggiatorDnUp => 'DnUp';

  @override
  String get gfpaArpeggiatorDown => 'Down';

  @override
  String get gfpaArpeggiatorGate => 'Gate';

  @override
  String get gfpaArpeggiatorOctaves => 'Octaves';

  @override
  String get gfpaArpeggiatorPattern => 'Pattern';

  @override
  String get gfpaArpeggiatorPlayed => 'Played';

  @override
  String get gfpaArpeggiatorRange => 'Range';

  @override
  String get gfpaArpeggiatorRhythm => 'Rhythm';

  @override
  String get gfpaArpeggiatorUp => 'Up';

  @override
  String get gfpaArpeggiatorUpDown => 'UpDown';

  @override
  String get gfpaAudioHarmonizerCaptionScaleLock =>
      'Bends every voice to the scale of the Xen or Jam module it follows, so a third stays a third whatever the chord.';

  @override
  String get gfpaAudioHarmonizerDryWet => 'Dry/Wet';

  @override
  String get gfpaAutotuneBlues => 'Blues';

  @override
  String get gfpaAutotuneCaptionTune =>
      'Retune at 0 ms is the robot, from 50 ms a singer simply in tune; Humanize spares the vibrato of held notes, Flex the slides far from the scale.';

  @override
  String get gfpaAutotuneChromatic => 'Chromatic';

  @override
  String get gfpaAutotuneHarmonicMinor => 'Harmonic Minor';

  @override
  String get gfpaAutotuneHumanize => 'Humanize';

  @override
  String get gfpaAutotuneKey => 'Key';

  @override
  String get gfpaAutotuneMajor => 'Major';

  @override
  String get gfpaAutotuneMajorPenta => 'Major Penta';

  @override
  String get gfpaAutotuneMinor => 'Minor';

  @override
  String get gfpaAutotuneMinorPenta => 'Minor Penta';

  @override
  String get gfpaAutotuneNotes => 'Notes';

  @override
  String get gfpaAutotuneRetune => 'Retune';

  @override
  String get gfpaAutotuneStrength => 'Strength';

  @override
  String get gfpaAutotuneTranspose => 'Transpose';

  @override
  String get gfpaAutotuneTune => 'Tune';

  @override
  String get gfpaAutotuneVoice => 'Voice';

  @override
  String get gfpaChordCaptionClose =>
      'Every added note within the octave above the one played.';

  @override
  String get gfpaChordCaptionOpen =>
      'Every other added note an octave up, as in a drop-2 voicing.';

  @override
  String get gfpaChordCaptionWide =>
      'Every added note an octave up, the one played left alone.';

  @override
  String get gfpaChordChord => 'Chord';

  @override
  String get gfpaChordChordType => 'Chord Type';

  @override
  String get gfpaChordClose => 'Close';

  @override
  String get gfpaChordOpen => 'Open';

  @override
  String get gfpaChordSpread => 'Spread';

  @override
  String get gfpaChordVoicing => 'Voicing';

  @override
  String get gfpaChordWide => 'Wide';

  @override
  String get gfpaChorusCaption =>
      'A short delay and a deep LFO give a flanger; a longer delay and a light LFO, a chorus.';

  @override
  String get gfpaCompressorCompression => 'Compression';

  @override
  String get gfpaCompressorEnvelope => 'Envelope';

  @override
  String get gfpaCompressorMakeup => 'Makeup';

  @override
  String get gfpaCompressorRatio => 'Ratio';

  @override
  String get gfpaCompressorRelease => 'Release';

  @override
  String get gfpaCompressorThresh => 'Thresh';

  @override
  String get gfpaDelayTime => 'Time';

  @override
  String get gfpaEqCaptionQ =>
      'A high Q narrows the band to a few notes; a low Q spreads it wide.';

  @override
  String get gfpaEqFlat => 'Flat';

  @override
  String get gfpaEqFrequencies => 'Frequencies';

  @override
  String get gfpaEqGains => 'Gains';

  @override
  String get gfpaEqHM => 'HM';

  @override
  String get gfpaEqHMHz => 'HM Hz';

  @override
  String get gfpaEqHMQ => 'HM Q';

  @override
  String get gfpaEqHiHz => 'Hi Hz';

  @override
  String get gfpaEqHigh => 'High';

  @override
  String get gfpaEqHighGain => 'High';

  @override
  String get gfpaEqHighMid => 'High Mid';

  @override
  String get gfpaEqLM => 'LM';

  @override
  String get gfpaEqLMHz => 'LM Hz';

  @override
  String get gfpaEqLMQ => 'LM Q';

  @override
  String get gfpaEqLow => 'Low';

  @override
  String get gfpaEqLowGain => 'Low';

  @override
  String get gfpaEqLowHz => 'Low Hz';

  @override
  String get gfpaEqLowMid => 'Low Mid';

  @override
  String get gfpaEqWidthQ => 'Width (Q)';

  @override
  String get gfpaGateCaption =>
      'Only notes inside both ranges pass: raise the minimum velocity to drop ghost notes, narrow the notes to split the keyboard.';

  @override
  String get gfpaGateMaxNote => 'Max Note';

  @override
  String get gfpaGateMaxVel => 'Max Vel';

  @override
  String get gfpaGateMinNote => 'Min Note';

  @override
  String get gfpaGateMinVel => 'Min Vel';

  @override
  String get gfpaGatePitch => 'Pitch';

  @override
  String get gfpaLabelAttack => 'Attack';

  @override
  String get gfpaLabelDelay => 'Delay';

  @override
  String get gfpaLabelDepth => 'Depth';

  @override
  String get gfpaLabelFeedback => 'Feedback';

  @override
  String get gfpaLabelLevel => 'Level';

  @override
  String get gfpaLabelMix => 'Mix';

  @override
  String get gfpaLabelMode => 'Mode';

  @override
  String get gfpaLabelOutput => 'Output';

  @override
  String get gfpaLabelRate => 'Rate';

  @override
  String get gfpaLabelScale => 'Scale';

  @override
  String get gfpaLabelScaleLock => 'Scale Lock';

  @override
  String get gfpaLabelSetup => 'Setup';

  @override
  String get gfpaLabelTone => 'Tone';

  @override
  String get gfpaLabelType => 'Type';

  @override
  String get gfpaLabelVelocity => 'Velocity';

  @override
  String get gfpaLabelVoices => 'Voices';

  @override
  String get gfpaHarmonizerFollowing => 'Following';

  @override
  String get gfpaMicrotoneAverage => 'Average';

  @override
  String get gfpaMicrotoneBendRange => 'Bend Range';

  @override
  String get gfpaMicrotoneCaptionBend =>
      'The bend range must match the synth\'s own, or the note will be off.';

  @override
  String get gfpaMicrotoneCaptionCluster =>
      'Keys held together play one note between them: C and E give a D, C and C# a quarter tone. The delay gathers the keys of one press.';

  @override
  String get gfpaMicrotoneCluster => 'Cluster';

  @override
  String get gfpaMicrotoneLastNote => 'Last Note';

  @override
  String get gfpaMicrotoneMean => 'Mean';

  @override
  String get gfpaMicrotoneOuterAvg => 'Outer Avg';

  @override
  String get gfpaReverbDamp => 'Damp';

  @override
  String get gfpaReverbRoom => 'Room';

  @override
  String get gfpaReverbRoomSize => 'Room';

  @override
  String get gfpaReverbWidth => 'Width';

  @override
  String get gfpaRiff2Oct => '2 Oct';

  @override
  String get gfpaRiffBend => 'Bend';

  @override
  String get gfpaRiffBridge => 'Bridge';

  @override
  String get gfpaRiffHarmonic => 'Harmonic';

  @override
  String get gfpaRiffHumbucker => 'Humbucker';

  @override
  String get gfpaRiffLegato => 'Legato';

  @override
  String get gfpaRiffMiddle => 'Middle';

  @override
  String get gfpaRiffNeck => 'Neck';

  @override
  String get gfpaRiffNeckPlusBridge => 'Neck+Bridge';

  @override
  String get gfpaRiffOctPlus5th => 'Oct+5th';

  @override
  String get gfpaPanelFineTuning => 'Fine tuning';

  @override
  String get gfpaRiffPlay => 'Play';

  @override
  String get gfpaRiffHands => 'Hands';

  @override
  String get gfpaRiffSimulated => 'Simulated';

  @override
  String get gfpaRiffRecordedStrings => 'Recorded';

  @override
  String get gfpaRiffSynthesized => 'Synthesized';

  @override
  String get gfpaRiffPosition => 'Position';

  @override
  String get gfpaRiffVolumes => 'Volumes';

  @override
  String get gfpaRiffSlidingHand => 'Sliding hand';

  @override
  String get gfpaRiffSource => 'Source';

  @override
  String get gfpaRiffRinging => 'Ringing';

  @override
  String get gfpaRiffHowl => 'Howl';

  @override
  String get gfpaRiffOff => 'Off';

  @override
  String get gfpaRiffCaptionStringsElectric =>
      'The electric guitar has no recordings: its strings are always simulated.';

  @override
  String get gfpaRiffCaptionStringsRecorded =>
      'Notes recorded on a real guitar, very realistic, played by Riff\'s hands: bends, slides, hammer-ons and damping follow. Needs the sound pack, in Preferences › Sound library.';

  @override
  String get gfpaRiffCaptionStringsSimulated =>
      'Riff simulates every string. Switch to Recorded for the sound of a real guitar.';

  @override
  String get gfpaRiffCaptionBody =>
      'From the bridge alone (an under-saddle pickup) to a full, round body (a microphone up close).';

  @override
  String get gfpaRiffCaptionGhosts =>
      'Ghosts: notes played softer than this threshold become dead notes. Off = never.';

  @override
  String get gfpaRiffCaptionVolumes => 'The volume of each noise, 0 = none.';

  @override
  String get gfpaRiffCaptionSlidingHand =>
      'The hand\'s position along the neck, for a ribbon or a slider: when it moves, the wound strings squeak. Its volume follows Fingers.';

  @override
  String get gfpaRiffCaptionSlideAuto =>
      'The hand also squeaks on its own when a held note on a wound string is let go.';

  @override
  String get gfpaRiffCaptionNoisesRecorded =>
      'Slides, fingers and pick attacks recorded on a real guitar. The buzz and the rattle stay synthesized: they follow the string\'s motion. Needs the Yamaha FG460s pack.';

  @override
  String get gfpaRiffCaptionNoisesSynthesized =>
      'Riff synthesizes every noise. Switch to Recorded for the slides and fingers of a real guitar.';

  @override
  String get gfpaRiffCaptionNoisesOnly =>
      'The strings play silently and only their noises come out: to dress a soundfont guitar played from the same keyboard.';

  @override
  String get gfpaRiffCaptionRinging =>
      'Sustain: from 2 s to 20 s on the low E. Pedal sus.: how many times longer the strings ring with the pedal down.';

  @override
  String get gfpaRiffNoises => 'Noises';

  @override
  String get gfpaRiffPickNoise => 'Pick';

  @override
  String get gfpaRiffFretMute => 'Fret mute';

  @override
  String get gfpaRiffGhosts => 'Ghosts';

  @override
  String get gfpaRiffBuzz => 'Buzz';

  @override
  String get gfpaRiffFingers => 'Fingers';

  @override
  String get gfpaRiffSlideAuto => 'Slide auto';

  @override
  String get gfpaRiffGuitar => 'Guitar';

  @override
  String get gfpaRiffElectric => 'Electric';

  @override
  String get gfpaRiffFolk => 'Folk';

  @override
  String get gfpaRiffClassical => 'Classical';

  @override
  String get gfpaRiffBody => 'Body';

  @override
  String get gfpaRiffNoisesOnly => 'Noises only';

  @override
  String get gfpaRiffNoiseSamples => 'Recorded';

  @override
  String get gfpaRiffOverlap => 'Overlap';

  @override
  String get gfpaRiffPalmMute => 'Palm mute';

  @override
  String get gfpaRiffPedalSus => 'Pedal sus.';

  @override
  String get gfpaRiffPickPos => 'Pick pos.';

  @override
  String get gfpaRiffPickup => 'Pickup';

  @override
  String get gfpaRiffPickups => 'Pickups';

  @override
  String get gfpaRiffRoot => 'Root';

  @override
  String get gfpaRiffSingleCoil => 'Single coil';

  @override
  String get gfpaRiffStrings => 'Strings';

  @override
  String get gfpaRiffSustain => 'Sustain';

  @override
  String get gfpaTransposerPitchShift => 'Pitch Shift';

  @override
  String get gfpaTransposerSemitones => 'Semitones';

  @override
  String get gfpaVelocityCurveAmount => 'Amount';

  @override
  String get gfpaVelocityCurveCaptionFixed =>
      'Every note plays at the same velocity, from the softest at 0 to the loudest at 100 %.';

  @override
  String get gfpaVelocityCurveCaptionPower =>
      'Below the middle, a light touch plays louder; above it, notes need a firmer hit. In the middle nothing changes.';

  @override
  String get gfpaVelocityCurveCaptionSigmoid =>
      'Soft notes softer and loud notes louder; Amount sets how sharp the step between them.';

  @override
  String get gfpaVelocityCurveCurveType => 'Curve Type';

  @override
  String get gfpaVelocityCurveFixed => 'Fixed';

  @override
  String get gfpaVelocityCurveIntensity => 'Intensity';

  @override
  String get gfpaVelocityCurvePower => 'Power';

  @override
  String get gfpaVelocityCurveSigmoid => 'Sigmoid';

  @override
  String get gfpaWahAuto => 'Auto';

  @override
  String get gfpaWahCaptionManual =>
      'The Pedal opens and closes the filter by hand. In Auto, the LFO sweeps it.';

  @override
  String get gfpaWahCenter => 'Center';

  @override
  String get gfpaWahFilter => 'Filter';

  @override
  String get gfpaWahManual => 'Manual';

  @override
  String get gfpaWahPedal => 'Pedal';

  @override
  String get gfpaWahReso => 'Reso';

  @override
  String get gfpaWahSaw => 'Saw';

  @override
  String get gfpaWahSine => 'Sine';

  @override
  String get gfpaWahSweep => 'Sweep';

  @override
  String get gfpaWahWave => 'Wave';

  @override
  String get scaleNameIonian => 'Ionian';

  @override
  String get scaleNameDorian => 'Dorian';

  @override
  String get scaleNamePhrygian => 'Phrygian';

  @override
  String get scaleNameLydian => 'Lydian';

  @override
  String get scaleNameMixolydian => 'Mixolydian';

  @override
  String get scaleNameAeolian => 'Aeolian';

  @override
  String get scaleNameLocrian => 'Locrian';

  @override
  String get scaleNameLocrianSharp2 => 'Locrian #2';

  @override
  String get scaleNameLydianDominant => 'Lydian Dominant';

  @override
  String get scaleNamePhrygianDominant => 'Phrygian Dominant';

  @override
  String get scaleNameAltered => 'Altered Scale';

  @override
  String get scaleNameMajor => 'Major';

  @override
  String get scaleNameNaturalMajor => 'Natural Major';

  @override
  String get scaleNameHarmonicMinor => 'Harmonic Minor';

  @override
  String get scaleNameMelodicMinor => 'Melodic Minor';

  @override
  String get scaleNameMajorPentatonic => 'Major Pentatonic';

  @override
  String get scaleNameMinorPentatonic => 'Minor Pentatonic';

  @override
  String get scaleNameMajorBlues => 'Major Blues';

  @override
  String get scaleNameMinorBlues => 'Minor Blues';

  @override
  String get scaleNameRockHexatonic => 'Rock Hexatonic';

  @override
  String get scaleNameWholeTone => 'Whole Tone';

  @override
  String get scaleNameDiminished => 'Diminished';

  @override
  String get scaleNameStandard => 'Standard';

  @override
  String get looperQuantizeOff => 'off';

  @override
  String get gfpdSilentEffect =>
      'No sound: this plugin\'s graph could not be built, so it leaves the audio unchanged. Check its node types and connections against the plugin guide.';

  @override
  String get soundLibraryTitle => 'Sound library';

  @override
  String soundLibraryDetails(int megabytes, String author, String license) {
    return '$megabytes MB · $author · $license';
  }

  @override
  String get soundLibrarySource => 'Original source';

  @override
  String get soundLibraryDownload => 'Download';

  @override
  String get soundLibraryInstalled => 'Installed';

  @override
  String get soundLibraryNotNow => 'Not now';

  @override
  String get riffHdNeedsNylonPack =>
      'HD plays the notes recorded on a real Spanish classical guitar. Download the pack to use it; until then Riff keeps its modelled strings.';

  @override
  String get riffHdNeedsPack =>
      'HD plays the notes recorded on a real Yamaha FG460s guitar. Download the pack to use it; until then Riff keeps its modelled strings.';

  @override
  String get soundLibraryNetworkError =>
      'The download failed. Check your connection and try again.';

  @override
  String get soundLibraryCorrupted =>
      'The downloaded file was damaged and has been deleted. Try again.';

  @override
  String get creditsTitle => 'Credits';

  @override
  String get creditsSubtitle => 'Sounds and software GrooveForge is built with';

  @override
  String get donateTitle => 'Support GrooveForge';

  @override
  String get donateSubtitle =>
      'GrooveForge is free. If it helps you, you can chip in on Liberapay.';

  @override
  String get donateButton => 'Donate';

  @override
  String get websiteTitle => 'GrooveForge website';

  @override
  String get websiteSubtitle =>
      'The guide with videos, the modules and every feature in detail';

  @override
  String get tipButton => 'Tip';

  @override
  String get tipDialogTitle => 'Leave a tip';

  @override
  String get tipDialogBody =>
      'Completely optional: a tip unlocks nothing, and all of GrooveForge stays free. It\'s just a thank-you that helps pay for test phones and audio gear.';

  @override
  String get tipSmall => 'A few picks';

  @override
  String get tipMedium => 'A set of strings';

  @override
  String get tipLarge => 'A jack cable';

  @override
  String get tipThanks => 'Thank you! It really means a lot.';

  @override
  String get tipPending => 'Payment pending. Thank you in advance!';

  @override
  String get tipFailed => 'Google Play could not complete the payment.';

  @override
  String get creditsAllLicenses => 'All licenses';

  @override
  String get creditsModified => 'modified';

  @override
  String get creditsUnmodified => 'unmodified';

  @override
  String get creditsRoleDefaultSoundfont => 'default soundfont';

  @override
  String get creditsRoleDownloadable => 'sound library';

  @override
  String get creditsRoleFluidSynth => 'soundfont playback';

  @override
  String get creditsRoleVst3 => 'VST3 plugin hosting';

  @override
  String get creditsRoleMidiPro => 'MIDI and soundfonts on mobile';

  @override
  String get creditsRoleFlutterVst3 => 'VST3 host and audio backends';

  @override
  String get looperRecordFilterLabel => 'Rec';

  @override
  String get looperRecordAll => 'Every instrument';

  @override
  String looperRecordOnly(String name) {
    return 'Only $name';
  }

  @override
  String get looperRecordFilterTooltip =>
      'Which instruments the next recording takes';

  @override
  String looperInstrumentOnChannel(String name, int channel) {
    return '$name · ch $channel';
  }

  @override
  String get looperTrackPlaysOnTooltip =>
      'Instrument this track plays on: tap to move it';

  @override
  String get looperNoInstrument => 'No instrument';

  @override
  String get looperBackRecordsTitle => 'Listens to';

  @override
  String get looperBackNoInstrument =>
      'No instrument in the rack yet. Add a keyboard or another instrument to record it.';

  @override
  String get looperBackTracksTitle => 'Tracks';

  @override
  String get looperBackNoTracks =>
      'No track yet. Press Record and play: each instrument you play gets its own track.';

  @override
  String looperBackTrackLine(int n, String name) {
    return 'Track $n → $name';
  }

  @override
  String looperBackViaFx(String fx) {
    return 'via $fx';
  }

  @override
  String looperBackOrphan(int n) {
    return 'Track $n: its instrument was removed. Tap its clip on the grid to pick another one.';
  }

  @override
  String get looperBackMuted => 'muted';

  @override
  String get looperBackStateTitle => 'State';

  @override
  String get looperStateIdle => 'Stopped.';

  @override
  String get looperStateIdleWithTracks =>
      'Stopped. Press Play to start the tracks.';

  @override
  String get looperStateArmed => 'Armed: recording starts with the transport.';

  @override
  String get looperStateWaitingToRecord => 'Recording starts on the next bar.';

  @override
  String get looperStateRecording => 'Recording every instrument you play.';

  @override
  String looperStateRecordingOnly(String name) {
    return 'Recording $name only.';
  }

  @override
  String get looperStateWaitingForBar => 'Playback starts on the next bar.';

  @override
  String get looperStatePlaying => 'Playing.';

  @override
  String get looperStateWaitingForOverdub =>
      'Overdub starts at the end of the loop.';

  @override
  String get looperStateOverdubbing =>
      'Overdubbing: each instrument you play adds a track.';

  @override
  String get looperWarnNothingHeard =>
      'Nothing heard yet: play an instrument to record it.';

  @override
  String get looperSectionLabel => 'Section';

  @override
  String get looperSectionFree => 'Free loop';

  @override
  String get looperSectionNext => 'Next block';

  @override
  String get looperSectionTooltip =>
      'What the next recording is: a free loop you start and stop yourself, or a section of the song form, recorded whole and played in every block of that section.';

  @override
  String looperLcdWaitSection(String section) {
    return 'WAIT $section';
  }

  @override
  String looperLcdRecSection(String section) {
    return 'REC $section';
  }

  @override
  String get looperTrackFree => 'Free loop: plays all along';

  @override
  String looperStateWaitingForSection(String section, int bars) {
    String _temp0 = intl.Intl.pluralLogic(
      bars,
      locale: localeName,
      other: '$bars bars',
      one: '1 bar',
      zero: 'a moment',
    );
    return 'Next $section block in $_temp0: it will be recorded whole.';
  }

  @override
  String looperStateRecordingSection(String section, int bar, int bars) {
    return 'Recording $section: bar $bar of $bars.';
  }

  @override
  String get looperWarnNoBlockAhead =>
      'No block of that section is left before the end of the song.';

  @override
  String looperBackSection(String section) {
    return 'in $section';
  }

  @override
  String get looperLoopCard => 'Loop';

  @override
  String get looperRecordCard => 'Recording';

  @override
  String get looperPedalCard => 'MIDI pedal';

  @override
  String get looperPedalPlay => 'Play';

  @override
  String get looperPedalCancel => 'Cancel';

  @override
  String get looperPedalPlayLoop => 'Play the loop';

  @override
  String get looperPedalOverdub => 'Add a layer';

  @override
  String get looperPedalEndLayer => 'End the layer';

  @override
  String get looperPedalEndNow => 'End now';

  @override
  String get looperClearAll => 'Clear all';

  @override
  String looperClearConfirm(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Clear $count tracks?',
      one: 'Clear 1 track?',
    );
    return '$_temp0';
  }

  @override
  String looperLcdBar(int bar, int bars) {
    return 'Bar $bar / $bars';
  }

  @override
  String get looperInstrumentsLabel => 'Instruments';

  @override
  String get looperQuantizeLabel => 'Snap notes to';

  @override
  String get looperQuantizeNone => 'Off';

  @override
  String get looperTransportCaption =>
      'Stop silences the loops; a second press stops the transport, which the drums and bass follow.';

  @override
  String looperSectionWait(int bars, int seconds) {
    String _temp0 = intl.Intl.pluralLogic(
      bars,
      locale: localeName,
      other: '$bars bars',
      one: '1 bar',
    );
    return 'Starts in $_temp0 · $seconds s';
  }

  @override
  String get looperSectionWaitNow => 'Starts right away';

  @override
  String get looperStopTransport => 'Stop transport';

  @override
  String get looperQuantizeCaption =>
      'Recorded notes land on this grid when the take ends.';

  @override
  String get looperGroupFree => 'plays all the time';

  @override
  String looperGroupSection(String section) {
    return 'plays in every $section';
  }

  @override
  String looperChannelCaption(int channel) {
    return 'channel $channel';
  }

  @override
  String looperRecSection(String section) {
    return 'Rec $section';
  }

  @override
  String get looperSectionNextShort => 'next';

  @override
  String get looperTrackUnfold => 'Show the track\'s settings';

  @override
  String get looperTrackFold => 'Hide the track\'s settings';

  @override
  String get looperTrackDelete => 'Delete the track';

  @override
  String get looperCcNone => 'none';

  @override
  String get looperCcLearnButton => 'Learn';

  @override
  String get looperCcChange => 'Change';

  @override
  String get looperPedalCaption =>
      'A button or pedal on your MIDI controller runs the looper without letting go of the instrument.';

  @override
  String get audioLooperSettingsCard => 'Settings';

  @override
  String get audioLooperBarSync => 'Lock to the bar';

  @override
  String get audioLooperBarSyncCaption =>
      'The take starts and ends on a bar line, so the loop stays in time.';

  @override
  String get audioLooperPedalPadding => 'Finishing the bar…';

  @override
  String get audioLooperClearConfirm => 'Clear the recording?';

  @override
  String get audioLooperVolume => 'Volume';

  @override
  String audioLooperLength(String seconds, String size) {
    return '$seconds s · $size';
  }

  @override
  String ccCardPads(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count pads',
      one: '1 pad',
      zero: 'no pad',
    );
    return '$_temp0';
  }

  @override
  String get ccCardSetUp => 'Set up';

  @override
  String get vocoderSoundCard => 'Sound';

  @override
  String get vocoderMicCard => 'Input';

  @override
  String get vocoderModeLabel => 'Mode';

  @override
  String get vocoderModeSawCaption =>
      'The classic robot: a bright synth, rich in harmonics, that your voice shapes.';

  @override
  String get vocoderModeSquareCaption =>
      'Hollower and rounder, like a retro synth.';

  @override
  String get vocoderModeChoralCaption =>
      'A small choir of synthetic voices: softer, almost human.';

  @override
  String get vocoderModeHarmonyCaption =>
      'No synth: your own voice, shifted onto each held note. The robot\'s settings do not apply.';

  @override
  String get vocoderSharpness => 'Sharpness';

  @override
  String get vocoderResponse => 'Response';

  @override
  String get vocoderBreath => 'Breath';

  @override
  String get vocoderSoundCaption =>
      'Sharpness: robotic at full. Response: follows each syllable. Breath: clearer consonants.';

  @override
  String get vocoderSensitivity => 'Sensitivity';

  @override
  String get vocoderGate => 'Gate';

  @override
  String get vocoderMicCaption =>
      'Sensitivity: the gain applied to the voice. Gate: below this level the voice goes quiet, to cut the breath between two phrases.';

  @override
  String get vocoderLevelMic => 'In';

  @override
  String get vocoderLevelOut => 'Out';

  @override
  String get vocoderLevelIdle =>
      'Sing or speak into the mic while holding notes on the keyboard.';

  @override
  String get vocoderLevelShaping =>
      'Your voice shapes the synth on the held notes.';

  @override
  String get vocoderLevelHarmony =>
      'Your voice is shifted onto the held notes.';

  @override
  String get vocoderOff => 'Off';

  @override
  String get vocoderNextMode => 'Next mode';

  @override
  String get vocoderNoAudioInput =>
      'Nothing feeds its input yet: cable a Live Input (your mic) into it. Any audio works too, a loop or a guitar.';

  @override
  String get vocoderNoKeyboard =>
      'No keyboard plays it yet: cable a keyboard\'s MIDI OUT into its MIDI IN.';

  @override
  String get ccCardTitle => 'MIDI controller';

  @override
  String get ccCardCaption =>
      'A knob, button or pedal on your MIDI controller drives these settings while you play.';

  @override
  String get jamCcCard => 'MIDI controller';

  @override
  String get jamCcCaption =>
      'A knob or button on your controller switches the module, steps through the scale types or the detection, while you play.';

  @override
  String get jamFollowLabel => 'Follow';

  @override
  String get jamFollowNone => 'Nothing';

  @override
  String get jamNoSource => 'No source';

  @override
  String jamFollowsChords(String type, String name) {
    return '$type · follows the chords played on $name.';
  }

  @override
  String jamFollowsSong(String type) {
    return '$type · follows the song\'s chord grid, chord by chord.';
  }

  @override
  String get jamFollowsNothing =>
      'Pick what the scale follows: a keyboard, or the song\'s chord grid.';

  @override
  String get jamModulesCaption => 'These modules play in the scale shown.';

  @override
  String get jamNoTargets =>
      'No module follows the scale: add a keyboard, or an effect that follows a scale.';

  @override
  String get jamListenCard => 'Listening';

  @override
  String get jamDetectLabel => 'Read the scale from';

  @override
  String get jamDetectChord => 'The chord';

  @override
  String get jamDetectBass => 'The bass note';

  @override
  String get jamDetectChordCaption =>
      'Every note played together on the source gives the scale.';

  @override
  String get jamDetectBassCaption =>
      'Only the lowest note counts: ideal for a walking bass.';

  @override
  String get jamSyncLabel => 'Change the scale';

  @override
  String get jamSyncNow => 'Right away';

  @override
  String get jamSyncBeat => 'On the beat';

  @override
  String get jamSyncHalfBar => '½ bar';

  @override
  String get jamSyncBar => 'On the bar';

  @override
  String get jamSyncNowCaption =>
      'The scale changes as soon as a new chord is played.';

  @override
  String get jamSyncLaterCaption =>
      'A chord played early waits for this moment to change the scale.';

  @override
  String get jamDisplayCard => 'Display';

  @override
  String get jamBorders => 'Frame the scale';

  @override
  String get jamBordersCaption =>
      'The keys of the scale are framed on the keyboards.';

  @override
  String get jamDim => 'Dim wrong notes';

  @override
  String get jamDimCaption => 'Keys outside the scale go dark.';

  @override
  String get jamPinCaption =>
      'The scale stays in sight at the top of the screen.';

  @override
  String get guideJackLegendXen => 'Xen cables';

  @override
  String connectionHarmonyError(String source, String target) {
    return '$target has no use for what $source sends.';
  }

  @override
  String patchReturnPathExplained(String fx, String instrument) {
    return 'What comes out of $fx goes back to $instrument, which plays it. Plug $fx\'s MIDI OUT into a module to send it there instead, or back into $instrument and another one to hear it on both.';
  }

  @override
  String get harmonizerChordSourceLabel => 'Chords from';

  @override
  String get harmonizerChordSourceNone => 'None: voices by hand';

  @override
  String get stilettoKeyboardCard => 'Keyboard';

  @override
  String get stilettoSoundCard => 'Sound';

  @override
  String get stiletto8BitCard => '8-bit effects';

  @override
  String get stilettoRail => 'STYLUS';

  @override
  String get stilettoVibratoSwitch => 'VIBRATO';

  @override
  String get stilettoSpan => 'Span';

  @override
  String get stilettoOctaveDown => 'Octave down';

  @override
  String get stilettoOctaveUp => 'Octave up';

  @override
  String get stilettoHint =>
      'Press and slide from key to key; move your finger up or down for vibrato.';

  @override
  String get stilettoWaveform => 'Waveform';

  @override
  String get stilettoWaveSquare => 'Square';

  @override
  String get stilettoWaveSaw => 'Sawtooth';

  @override
  String get stilettoWaveSine => 'Sine';

  @override
  String get stilettoWaveTriangle => 'Triangle';

  @override
  String get stilettoWaveSquareCaption =>
      'The classic pocket-synth and 8-bit console sound. The duty cycle makes it thinner or rounder.';

  @override
  String get stilettoWaveSawCaption =>
      'Bright and biting, like an analogue synth.';

  @override
  String get stilettoWaveSineCaption => 'Soft and pure, almost a flute.';

  @override
  String get stilettoWaveTriangleCaption =>
      'Round and a little hollow: the bass of old consoles.';

  @override
  String get stilettoDuty => 'Duty cycle';

  @override
  String get stilettoMute => 'Mute the sound';

  @override
  String get stilettoMuteCaption =>
      'The Stiletto goes silent; its notes still leave through MIDI OUT, to play another instrument.';

  @override
  String get stilettoNoise => 'Noise';

  @override
  String get stilettoSub => 'Sub-oscillator';

  @override
  String get stilettoArp => 'Arpeggio';

  @override
  String get stilettoArpCaption => 'Plays the chord note by note, very fast.';

  @override
  String get stilettoSubOctave => 'Sub-oscillator octave';

  @override
  String get stilettoResolution => 'Resolution';

  @override
  String get stilettoArpChord => 'Arpeggio chord';

  @override
  String get stilettoChordMajor => 'Major';

  @override
  String get stilettoChordMinor => 'Minor';

  @override
  String get stilettoChordDim => 'Diminished';

  @override
  String get stilettoChordMaj7 => 'Maj 7';

  @override
  String get stilettoChordMin7 => 'Min 7';

  @override
  String get stilettoChordDom7 => '7th';

  @override
  String get stilettoChordOctave => 'Octave';

  @override
  String get stilettoChordFifth => 'Fifth';

  @override
  String get stilettoChordHeld => 'Held notes';

  @override
  String get stilettoChordHeldSub => 'keyboard';

  @override
  String get stilettoHeldCaption =>
      'The chord comes from the notes held on the keyboard wired to the Stiletto\'s MIDI IN.';

  @override
  String get stilettoCadence => 'Rate';

  @override
  String get stilettoCadencePal => '50 Hz · Europe';

  @override
  String get stilettoCadenceNtsc => '60 Hz · Japan, USA';

  @override
  String get stiletto8BitCaption =>
      'Noise: a breath mixed into the sound.\nSub-oscillator: a lower note under the one played.\nResolution: fewer bits, more grit.';

  @override
  String stilettoArpTag(String chord) {
    return 'Arpeggio $chord';
  }

  @override
  String stilettoOctDown(int count) {
    return '−$count oct';
  }

  @override
  String stilettoBits(int count) {
    return '$count bits';
  }

  @override
  String get stilettoVolume => 'Volume';

  @override
  String get jamSourceCard => 'Source';

  @override
  String get displaySection => 'Display';

  @override
  String get compactModeTitle => 'Compact mode';

  @override
  String get compactModeSubtitle =>
      'Smaller controls and tighter modules, so more of them fit on the screen. Explanations fold into a ? button and MIDI controller settings open from the module header. On by default on a phone.';

  @override
  String get rackCcChip => 'CC';

  @override
  String get rackHelpTooltip => 'How this module works';

  @override
  String get historyTitle => 'History';

  @override
  String get historyUndo => 'Undo';

  @override
  String get historyRedo => 'Redo';

  @override
  String get historyEmpty => 'No change yet.';

  @override
  String get historyNow => 'Now';

  @override
  String get historyHint =>
      'Tap a state to bring the project back to it. Nothing is lost: the state you leave stays in the list.';

  @override
  String historyBackTo(String time) {
    return 'Back to $time';
  }

  @override
  String historyMore(int count) {
    return '+$count more';
  }

  @override
  String get historyStart => 'Project as opened';

  @override
  String historyTempo(String from, String to) {
    return 'Tempo $from → $to';
  }

  @override
  String historyTimeSignature(String from, String to) {
    return 'Time signature $from → $to';
  }

  @override
  String get historyTransport => 'Swing or metronome';

  @override
  String historyModuleAdded(String name) {
    return 'Added $name';
  }

  @override
  String historyModuleRemoved(String name) {
    return 'Removed $name';
  }

  @override
  String historyModuleChanged(String name) {
    return '$name settings';
  }

  @override
  String get historyRackReordered => 'Modules reordered';

  @override
  String get historyCables => 'Cables';

  @override
  String get historySongForm => 'Song form';

  @override
  String get historyCcMappings => 'MIDI controller mappings';

  @override
  String historyLooperAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'MIDI Looper: $count tracks recorded',
      one: 'MIDI Looper: 1 track recorded',
    );
    return '$_temp0';
  }

  @override
  String historyLooperRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'MIDI Looper: $count tracks erased',
      one: 'MIDI Looper: 1 track erased',
    );
    return '$_temp0';
  }

  @override
  String get historyLooperEdited => 'MIDI Looper: tracks edited';

  @override
  String get historyAudioLooper => 'Audio Looper take';

  @override
  String historyRestored(String time) {
    return 'Back to the state of $time';
  }

  @override
  String get historyOther => 'Other change';

  @override
  String get rackAddChip => 'Chip';

  @override
  String get rackAddChipSubtitle =>
      'One channel of a vintage sound chip, like a tracker instrument';

  @override
  String get chipChipCard => 'Chip';

  @override
  String get chipChannel => 'Channel';

  @override
  String get chipSoundCard => 'Sound';

  @override
  String get chipPlayCard => 'Play';

  @override
  String get chipEnvelopeCard => 'Envelope';

  @override
  String get chipFidelityCard => 'Fidelity';

  @override
  String get chipSub2a03 => '4 channels · 8-bit home console';

  @override
  String get chipSubLr35902 => '4 channels · handheld console';

  @override
  String get chipSubSn76489 => '4 channels · consoles and computers';

  @override
  String get chipSubAy8910 => '3 channels · home computers';

  @override
  String get chipCaption2a03 =>
      'Two pulses, a stepped triangle and a noise: the sound of 8-bit home consoles.';

  @override
  String get chipCaptionLr35902 =>
      'Like the 2A03, with a wave you draw yourself: the sound of handheld consoles.';

  @override
  String get chipCaptionSn76489 =>
      'Three pure squares and a noise, with the volume in 16 steps.';

  @override
  String get chipCaptionAy8910 =>
      'Three squares, a noise, and a hardware envelope that makes basses buzz: the sound of European home computers.';

  @override
  String get chipChPulse => 'Pulse';

  @override
  String get chipChSquare => 'Square';

  @override
  String get chipChTriangle => 'Triangle';

  @override
  String get chipChWave => 'Wave';

  @override
  String get chipChNoise => 'Noise';

  @override
  String get chipChToneNoise => 'Square + noise';

  @override
  String get chipChKit => 'Drums';

  @override
  String get chipChPulseCaption =>
      'The lead of 8-bit tunes: thin and nasal at 12.5 %, round at 50 %.';

  @override
  String get chipChSquareCaption =>
      'A pure square: hollow, steady, made for melodies and chords.';

  @override
  String get chipChTriangleCaption =>
      'The consoles\' bass: soft, in 32 steps, and always at full volume.';

  @override
  String get chipChWaveCaption =>
      '32 points of 16 levels: draw any tone, from a flute to a growling bass.';

  @override
  String get chipChNoiseCaption =>
      'Hiss for cymbals and explosions, metallic for hats and engines.';

  @override
  String get chipChToneNoiseCaption =>
      'A square with the noise over it: gritty leads and sound effects.';

  @override
  String get chipChKitCaption =>
      'General MIDI drum notes play sounds made of the chip\'s own channels.';

  @override
  String get chipDuty => 'Duty cycle';

  @override
  String get chipNoiseMode => 'Noise';

  @override
  String get chipNoiseLong => 'Hiss';

  @override
  String get chipNoiseShort => 'Metallic';

  @override
  String get chipNoiseWhite => 'White';

  @override
  String get chipNoisePeriodic => 'Periodic';

  @override
  String get chipNoiseKeyCaption => 'The key you play sets the noise\'s pitch.';

  @override
  String get chipWaveDraw => 'Wave: draw it';

  @override
  String get chipStartFrom => 'Start from';

  @override
  String get chipWaveSine => 'Sine';

  @override
  String get chipWaveSaw => 'Sawtooth';

  @override
  String get chipWaveSquare => 'Square';

  @override
  String get chipWaveOrgan => 'Organ';

  @override
  String get chipAyEnv => 'Hardware envelope';

  @override
  String get chipAyEnvCaption =>
      'The AY\'s own envelope sets the volume instead of the drawn one.';

  @override
  String get chipAyShape => 'Shape';

  @override
  String get chipAyFall => 'Fall';

  @override
  String get chipAyRise => 'Rise';

  @override
  String get chipAySaw => 'Saw';

  @override
  String get chipAyTriangle => 'Triangle';

  @override
  String get chipAyFollow => 'Follow the note';

  @override
  String get chipAyFollowCaption =>
      'The shape repeats at the note\'s pitch: the buzzing bass of home computers.';

  @override
  String get chipKitKick => 'Kick';

  @override
  String get chipKitSnare => 'Snare';

  @override
  String get chipKitClosedHat => 'Closed hat';

  @override
  String get chipKitOpenHat => 'Open hat';

  @override
  String get chipKitTom => 'Tom';

  @override
  String get chipKitCrash => 'Crash';

  @override
  String get chipKitPitch => 'Pitch';

  @override
  String get chipVolume => 'Volume';

  @override
  String get chipVibrato => 'Vibrato';

  @override
  String get chipGlide => 'Glide';

  @override
  String get chipSweep => 'Sweep';

  @override
  String chipSweepDown(String pct) {
    return 'Down $pct';
  }

  @override
  String chipSweepUp(String pct) {
    return 'Up $pct';
  }

  @override
  String chipMs(int ms) {
    return '$ms ms';
  }

  @override
  String chipSemitones(String value) {
    return '$value st';
  }

  @override
  String get chipArp => 'Arpeggio';

  @override
  String get chipArpCaption => 'Plays the chord note by note, very fast.';

  @override
  String get chipArpChord => 'Arpeggio chord';

  @override
  String get chipArpHeldCaption =>
      'The chord comes from the notes held on the keyboard cabled into MIDI IN.';

  @override
  String get chipEnvDraw => 'Volume, frame by frame';

  @override
  String get chipEnvHeld => 'Held';

  @override
  String get chipEnvPluck => 'Plucked';

  @override
  String get chipEnvEcho => 'Echo';

  @override
  String get chipEnvSwell => 'Swell';

  @override
  String get chipEnvLoop => 'Loop';

  @override
  String get chipEnvLoopCaption =>
      'Repeats the envelope while the key is held.';

  @override
  String get chipEnvAyCaption =>
      'The hardware envelope sets the volume: switch it off in Sound to use this one.';

  @override
  String get chipPolyphony => 'Polyphony';

  @override
  String get chipOneVoice => '1 voice, like the chip';

  @override
  String get chipEightVoices => '8 voices';

  @override
  String get chipAuthentic => 'Original detuning';

  @override
  String get chipAuthenticCaption =>
      'High notes come out slightly off, as on the real chip.';

  @override
  String get chipOutFilter => 'Original output filter';

  @override
  String get chipOutFilterCaption =>
      'The machine\'s own filters: a softer top and a lighter bottom.';

  @override
  String get chipXenCaption =>
      'Cabled to Xen, Chip takes its microtonal tuning; the original detuning then goes away.';

  @override
  String get chipBendRange => 'Bend range';

  @override
  String get chipPresetLabel => 'Preset';

  @override
  String get chipPresetNone => '—';

  @override
  String get chipPresetLead => 'Lead';

  @override
  String get chipPresetBass => 'Bass';

  @override
  String get chipPresetChord => 'Fast chord';

  @override
  String get chipPresetEcho => 'Echo';

  @override
  String get chipPresetLaser => 'Laser';

  @override
  String get chipPresetDrums => 'Drums';

  @override
  String get chipTry => 'Try';

  @override
  String get chipCcChip => 'Chip (next)';

  @override
  String get chipCcChannel => 'Channel (next)';

  @override
  String get chipCcDuty => 'Duty cycle (next)';

  @override
  String get chipCcArp => 'Arpeggio (on/off)';

  @override
  String get chipCcChord => 'Arpeggio chord (next)';

  @override
  String get chipSubYm2612 => '6 channels · 4-operator FM · 16-bit console';

  @override
  String get chipSubYm3812 => '9 channels · 2-operator FM · PC sound card';

  @override
  String get chipCaptionYm2612 =>
      'Four operators per voice: the brass, slap basses and electric pianos of 16-bit consoles.';

  @override
  String get chipCaptionYm3812 =>
      'Two operators per voice: the organs, bells and soft leads of early PC sound cards.';

  @override
  String get chipChFm => 'FM';

  @override
  String get chipChFmCaption =>
      'Operators are sines that bend each other\'s pitch: the deeper they modulate, the brighter and richer the sound.';

  @override
  String get chipFmAlgorithm => 'Algorithm: who modulates whom';

  @override
  String get chipFmLink => 'Operator link';

  @override
  String chipFmAlgo(int n) {
    return 'Algorithm $n';
  }

  @override
  String chipFmAlgoShort(int n) {
    return 'ALGO $n';
  }

  @override
  String get chipFmModulates => 'FM';

  @override
  String get chipFmAdditive => 'Additive';

  @override
  String get chipFmBright => 'Brightness';

  @override
  String get chipFmBite => 'Bite';

  @override
  String get chipFmSoundCaption =>
      'Filled boxes are carriers: you hear them. The others, the modulators, give them their colour.\nBrightness: how hard the modulators push. Bite: operator 1 modulates itself and the sound turns raspy.';

  @override
  String get chipOperatorsCard => 'Operators';

  @override
  String chipOperatorCarrier(int n) {
    return 'Operator $n · carrier, you hear it';
  }

  @override
  String chipOperatorModulator(int n) {
    return 'Operator $n · modulator, it colours the sound';
  }

  @override
  String get chipOpRatio => 'Ratio';

  @override
  String get chipOpRatioHalf => '× 0.5';

  @override
  String get chipOpLevel => 'Level';

  @override
  String get chipOpAttack => 'Attack';

  @override
  String get chipOpDecay => 'Decay';

  @override
  String get chipOpSustain => 'Sustain';

  @override
  String get chipOpRelease => 'Release';

  @override
  String get chipOpInstant => 'Instant';

  @override
  String get chipOpWave => 'Wave';

  @override
  String get chipOpWaveHalf => 'Half';

  @override
  String get chipOpWaveAbs => 'Humps';

  @override
  String get chipOpWaveQuarter => 'Quarters';

  @override
  String get chipOneChannel => '1 voice, one channel';

  @override
  String chipWholeChip(int n) {
    return '$n voices, the whole chip';
  }

  @override
  String chipFmVoicesCaption(int n) {
    return 'With $n voices, each note takes a free channel of the chip, with the same sound.';
  }

  @override
  String get chipFmXenCaption =>
      'Cabled to Xen, Chip takes its microtonal tuning.';

  @override
  String get chipFmGrain => 'DAC grain';

  @override
  String get chipFmGrainCaption =>
      'The faint grit of the chip\'s 9-bit converter, heard on soft notes.';

  @override
  String get chipDacSounds => 'Sounds';

  @override
  String get chipDacSoundsFm => 'FM';

  @override
  String get chipDacSoundsSamples => 'Samples (DAC)';

  @override
  String get chipDacCaption =>
      'Kick, snares, clap, toms, hats and cymbals play as 8-bit samples on the chip\'s DAC, as the console\'s games did; the rest of the kit stays FM. The DAC takes the chip\'s sixth channel.';

  @override
  String get chipDacKit => 'Kit';

  @override
  String get chipDacKitRock => 'Rock';

  @override
  String get chipDacKitElectro => 'Electro';

  @override
  String get chipDacKitHeavy => 'Heavy';

  @override
  String get chipDacRate => 'DAC rate';

  @override
  String get chipDacRateCaption =>
      'Lower is grittier: the sound driver fed the DAC fewer points a second.';

  @override
  String get chipDacMix => 'Samples at once';

  @override
  String get chipDacMixOne => '1, like the early games';

  @override
  String get chipDacMixThree => '3, mixed';

  @override
  String get chipDacMixCaption =>
      'With 1, a new sample cuts the last one, as early sound drivers did: a hat stops the kick.';

  @override
  String get chipDacTitle => 'DAC';

  @override
  String get chipPresetEPiano => 'Electric piano';

  @override
  String get chipPresetBrass => 'Brass';

  @override
  String get chipPresetOrgan => 'Organ';

  @override
  String get chipPresetBell => 'Bell';

  @override
  String get chipCatLead => 'Leads';

  @override
  String get chipCatBass => 'Basses';

  @override
  String get chipCatKeys => 'Keys';

  @override
  String get chipCatBrass => 'Brass';

  @override
  String get chipCatPad => 'Pads';

  @override
  String get chipCatFx => 'Effects';

  @override
  String get chipCatDrums => 'Drums';

  @override
  String get chipPresetThinLead => 'Thin lead';

  @override
  String get chipPresetSoftLead => 'Soft lead';

  @override
  String get chipPresetGlideLead => 'Glide lead';

  @override
  String get chipPresetFlute => 'Flute';

  @override
  String get chipPresetPulseBass => 'Pulse bass';

  @override
  String get chipPresetPluckBass => 'Plucked bass';

  @override
  String get chipPresetBuzzBass => 'Buzz bass';

  @override
  String get chipPresetMinorChord => 'Minor chord';

  @override
  String get chipPresetHeldChord => 'Chord from your keys';

  @override
  String get chipPresetChime => 'Chime';

  @override
  String get chipPresetToyPiano => 'Toy piano';

  @override
  String get chipPresetPad => 'Pad';

  @override
  String get chipPresetTremoloPad => 'Tremolo pad';

  @override
  String get chipPresetJump => 'Jump';

  @override
  String get chipPresetCoin => 'Coin';

  @override
  String get chipPresetSiren => 'Siren';

  @override
  String get chipPresetBlast => 'Explosion';

  @override
  String get chipPresetSquareLead => 'Square lead';

  @override
  String get chipPresetBrightLead => 'Bright lead';

  @override
  String get chipPresetGuitar => 'Overdriven guitar';

  @override
  String get chipPresetSlapBass => 'Slap bass';

  @override
  String get chipPresetSynthBass => 'Synth bass';

  @override
  String get chipPresetDeepBass => 'Round bass';

  @override
  String get chipPresetPiano => 'Piano';

  @override
  String get chipPresetMarimba => 'Marimba';

  @override
  String get chipPresetVibraphone => 'Vibraphone';

  @override
  String get chipPresetHarpsichord => 'Harpsichord';

  @override
  String get chipPresetSynthBrass => 'Synth brass';

  @override
  String get chipPresetOrchHit => 'Orchestra hit';

  @override
  String get chipPresetStrings => 'Strings';

  @override
  String get chipPresetMetal => 'Metal hit';

  @override
  String get chipCcAlgorithm => 'Algorithm (next)';

  @override
  String get guideChipTitle => 'Chip';

  @override
  String get guideChipBody =>
      'Chip plays one channel of a vintage sound chip, the way one instrument of a tracker does: pick the chip (2A03, LR35902, SN76489 or AY-3-8910, the FM chips YM2612 and YM3812, or the 6581), then its channel. Add one Chip per channel to build a whole console: two pulses for the melody and the chords, the triangle or the drawn wave for the bass, the noise and the drum kit for the rhythm. The Bass Generator can play on a Chip, and the Drum Generator on a Chip set to Drums. The presets, listed by heading (leads, basses, keys, brass, pads, effects, drums), set everything at once; the arpeggio plays chords the way chiptunes do, one note per frame; the envelope is drawn step by step under Fine tuning. On an FM chip, the algorithm drawings choose which operators modulate which, and each operator\'s ratio and envelope are under Fine tuning. On the 6581, switch on one wave or several, add sync or ring modulation, and shape the sound with its ADSR and its resonant filter under Fine tuning. On the YM2612, the drum kit can play 8-bit samples on the chip\'s DAC: switch Sounds to Samples, then pick the kit and the rate.';

  @override
  String get drumPlaysOnLabel => 'Plays on';

  @override
  String get drumPlaysOnOwnSound => 'Its soundfont';

  @override
  String get drumPlaysOnNotKit =>
      'That Chip is not set to Drums: pick its Drums channel to hear a kit.';

  @override
  String generatorPlaysOnSeveral(int count) {
    return 'Plays on $count instruments, by cable';
  }

  @override
  String get chipOpToEdit => 'Operator to edit';

  @override
  String chipOpShort(int n) {
    return 'Op $n';
  }

  @override
  String get chipOpGraphHeld => 'key held';

  @override
  String get chipOpGraphReleased => 'released';

  @override
  String get chipOpGraphCaption4 =>
      'Detune: the operator drifts a hair off the note. Two operators detuned in opposite directions give a wide sound that choruses.\nFade: while the key is held, the sound keeps falling. Pianos, basses and guitars need it; organs and brass do not.';

  @override
  String get chipOpGraphCaption2 =>
      'Key tracking: the higher the note, the faster the envelope and the softer the operator, as on a real instrument.';

  @override
  String get chipOpDetune => 'Detune';

  @override
  String get chipOpFade => 'Fade';

  @override
  String get chipOpHeld => 'Held';

  @override
  String get chipOpKeys => 'Key tracking';

  @override
  String get chipOpKeysNone => 'None';

  @override
  String get chipOpKeysLight => 'Light';

  @override
  String get chipOpKeysMedium => 'Medium';

  @override
  String get chipOpKeysStrong => 'Strong';

  @override
  String get chipOpFadesHeld => 'Fades while held';

  @override
  String get chipOpFadesHeldCaption =>
      'After the decay, the sound keeps falling at the release speed, like a plucked string.';

  @override
  String get chipOpTremolo => 'Tremolo';

  @override
  String get chipOpTremoloCaption =>
      'The chip\'s LFO makes this operator\'s volume wobble.';

  @override
  String get chipLfoTitle => 'Chip LFO';

  @override
  String get chipLfoSpeed => 'Speed';

  @override
  String chipLfoHz(double hz) {
    final intl.NumberFormat hzNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String hzString = hzNumberFormat.format(hz);

    return '$hzString Hz';
  }

  @override
  String get chipLfoTremolo => 'Tremolo';

  @override
  String get chipLfoCaption =>
      'One LFO for the whole chip. The Play card\'s Vibrato goes through it too, at this speed.\nAt 48 and 72 Hz it no longer wobbles: it buzzes, for metallic sounds.';

  @override
  String get chipLfoDepth => 'Depth';

  @override
  String get chipLfoLight => 'Light';

  @override
  String get chipLfoDeep => 'Deep';

  @override
  String get chipLfoFixedCaption =>
      'This chip\'s LFO has a fixed speed: 6 Hz for vibrato, 3.7 Hz for tremolo. The Play card\'s Vibrato goes through it.';

  @override
  String get chipFmVibratoCaption =>
      'On an FM chip, the Vibrato goes through the chip\'s LFO, set in Operators.';

  @override
  String get chipSub6581 => '1 voice · filter · home computer';

  @override
  String get chipCaption6581 =>
      'Three waves you can combine, sync and ring modulation, and a resonant filter: the growling basses and swinging leads of 8-bit home computers.';

  @override
  String get chipChVoice => 'Voice';

  @override
  String get chipChVoiceCaption =>
      'One voice of the chip: its waves, an ADSR envelope and its filter, each note with its own.';

  @override
  String get chipSidWaves => 'Waves';

  @override
  String get chipSidTri => 'Tri';

  @override
  String get chipSidSaw => 'Saw';

  @override
  String get chipSidPulse => 'Pulse';

  @override
  String get chipSidNoise => 'Noise';

  @override
  String get chipSidWavesOne =>
      'One wave plays as it is. Switch on several to combine them the chip\'s way: thinner, more metallic.';

  @override
  String get chipSidWavesSeveral =>
      'Several waves are combined bit by bit, as the chip does: a thin, metallic sound.';

  @override
  String get chipSidWavesSilent =>
      'No wave on: the voice is silent, as on the chip.';

  @override
  String get chipSidPw => 'Width';

  @override
  String get chipSidPwmDepth => 'Swing';

  @override
  String get chipSidPwmRate => 'Speed';

  @override
  String get chipSidSync => 'Sync';

  @override
  String get chipSidSyncCaption =>
      'The note restarts a wave tuned higher: a biting, vocal sound.';

  @override
  String get chipSidRing => 'Ring';

  @override
  String get chipSidRingCaption =>
      'The triangle is folded by a second wave: bells and metal.';

  @override
  String get chipSidSemis => 'Distance';

  @override
  String get chipSidModCaption =>
      'How far above the note the second wave is. It takes no voice.';

  @override
  String get chipSidRingTriCaption =>
      'Ring modulation only acts on the triangle: switch it on to hear it.';

  @override
  String get chipSidEnvGraph => 'Volume over time';

  @override
  String get chipSidEnvCaption =>
      'The chip\'s sixteen steps for each time; sustain is the level held while the key is down.';

  @override
  String chipSidSeconds(double s) {
    final intl.NumberFormat sNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String sString = sNumberFormat.format(s);

    return '$sString s';
  }

  @override
  String get chipSidFilterCard => 'Filter';

  @override
  String get chipSidFilterTypes => 'Types (combine them)';

  @override
  String get chipSidLp => 'Low pass';

  @override
  String get chipSidBp => 'Band pass';

  @override
  String get chipSidHp => 'High pass';

  @override
  String get chipSidCutoff => 'Cutoff';

  @override
  String get chipSidRes => 'Resonance';

  @override
  String get chipSidFenv => 'Envelope';

  @override
  String chipSidFenvOpen(String pct) {
    return 'Opens $pct';
  }

  @override
  String chipSidFenvClose(String pct) {
    return 'Closes $pct';
  }

  @override
  String get chipSidFilterGraph => 'What the filter lets through';

  @override
  String get chipSidFilterBypass => 'No type on: the filter is out of the path';

  @override
  String get chipSidGraphLow => 'Low';

  @override
  String get chipSidGraphHigh => 'High';

  @override
  String get chipSidFilterCaption =>
      'On the chip the three voices share one filter; here each note has its own, so chords stay in tune.';

  @override
  String chipHz(int hz) {
    return '$hz Hz';
  }

  @override
  String chipKhz(double khz) {
    final intl.NumberFormat khzNumberFormat = intl.NumberFormat.decimalPattern(
      localeName,
    );
    final String khzString = khzNumberFormat.format(khz);

    return '$khzString kHz';
  }

  @override
  String get chipSidModel => 'Model';

  @override
  String get chipSidModel6581 => '6581';

  @override
  String get chipSidModel8580 => '8580';

  @override
  String get chipSidFidelityCaption =>
      'The 6581 is the original: its filter growls as the resonance rises, its combined waves are faint. The 8580 is cleaner, with louder combined waves.';

  @override
  String get chipPresetSyncLead => 'Sync lead';

  @override
  String get chipPresetResoBass => 'Resonant bass';

  @override
  String get chipPresetFilteredPad => 'Filtered pad';

  @override
  String get chipPresetPwmPad => 'PWM pad';

  @override
  String get chipPresetWind => 'Wind';

  @override
  String get trackerEffectArpeggio => 'Arpeggio';

  @override
  String get trackerEffectSlideUp => 'Slide up';

  @override
  String get trackerEffectSlideDown => 'Slide down';

  @override
  String get trackerEffectGlide => 'Glide to the note';

  @override
  String get trackerEffectVibrato => 'Vibrato';

  @override
  String get trackerEffectVolumeSlide => 'Volume slide';

  @override
  String get trackerEffectSetVolume => 'Set the volume';

  @override
  String get trackerEffectRetrigger => 'Strike again';

  @override
  String get trackerEffectNoteCut => 'Cut the note';

  @override
  String get trackerEffectNoteDelay => 'Delay the note';

  @override
  String get trackerSayUnknown =>
      'an effect the tracker does not play (kept as it is)';

  @override
  String trackerSayArpeggio(int x, int y) {
    return 'plays the note, then $x and $y semitones above, one per tick';
  }

  @override
  String trackerSaySlideUp(int speed) {
    return 'the pitch rises by $speed sixteenths of a semitone per tick';
  }

  @override
  String trackerSaySlideDown(int speed) {
    return 'the pitch falls by $speed sixteenths of a semitone per tick';
  }

  @override
  String trackerSayGlide(int speed) {
    return 'glides to the note, speed $speed';
  }

  @override
  String get trackerSayGlideKeep =>
      'glides to the note as fast as the last glide';

  @override
  String trackerSayVibrato(int speed, int depth) {
    return 'vibrato, speed $speed, depth $depth';
  }

  @override
  String trackerSayVolumeUp(int amount) {
    return 'the volume rises by $amount per tick';
  }

  @override
  String trackerSayVolumeDown(int amount) {
    return 'the volume falls by $amount per tick';
  }

  @override
  String trackerSaySetVolume(int volume) {
    return 'the volume goes to $volume of 64';
  }

  @override
  String trackerSayRetrigger(int ticks) {
    return 'strikes the note again every $ticks ticks';
  }

  @override
  String trackerSayNoteCut(int ticks) {
    return 'cuts the note after $ticks ticks';
  }

  @override
  String trackerSayNoteDelay(int ticks) {
    return 'strikes the note $ticks ticks late';
  }

  @override
  String get trackerEffectHint =>
      'A line lasts 6 ticks. Slides, glides and vibrato bend the pitch of the whole instrument; the volume effects use its expression (CC 11).';

  @override
  String get trackerEffectRemove => 'Remove the effect';

  @override
  String trackerEffectWrite(String code) {
    return 'Write $code';
  }

  @override
  String get trackerEffectsTitle => 'Effects';

  @override
  String get trackerParamUp => 'Up';

  @override
  String get trackerParamDown => 'Down';

  @override
  String get trackerParamFirst => '1st interval';

  @override
  String get trackerParamSecond => '2nd interval';

  @override
  String get trackerParamSpeed => 'Speed';

  @override
  String get trackerParamDepth => 'Depth';

  @override
  String get trackerParamVolume => 'Volume';

  @override
  String get trackerParamTicks => 'Ticks';

  @override
  String trackerTitle(String part) {
    return '$part · tracker';
  }

  @override
  String get trackerNoTrack =>
      'Add an instrument to the rack to write in the tracker.';

  @override
  String get trackerLinesPerBeatTooltip => 'Lines per beat';

  @override
  String trackerLinesPerBeat(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count lines per beat',
      one: '1 line per beat',
    );
    return '$_temp0';
  }

  @override
  String get trackerStepTooltip => 'Lines the cursor moves after each entry';

  @override
  String trackerStep(int count) {
    return 'Step: $count';
  }

  @override
  String get trackerHex => 'Hexadecimal';

  @override
  String get trackerDecimal => 'Decimal';

  @override
  String get trackerSettingsTooltip => 'Tracker settings';

  @override
  String get trackerHelpTooltip => 'How the tracker works';

  @override
  String trackerLayer(int index, int count) {
    return 'layer $index/$count';
  }

  @override
  String get trackerOpenPianoRoll => 'Open on the piano roll';

  @override
  String trackerStatusLine(String line) {
    return 'Line $line';
  }

  @override
  String trackerLineEffect(String line) {
    return 'Effect of line $line';
  }

  @override
  String get trackerKeysTitle => 'Keyboard';

  @override
  String trackerKeysHelp(int octave) {
    return 'Notes: the two bottom letter rows play octave $octave like a piano (Z is C on QWERTY, W on AZERTY), the two top rows the octave above (Q, or A on AZERTY). 1: note-off. Delete: clear. Arrows: move; Tab: next track. Digits type a volume or an effect (3 hex digits: 308). Space: play. Number pad + and -: octave.';
  }

  @override
  String get trackerHelp =>
      'The tracker shows the part line by line, from top to bottom, one column per instrument. Each line holds a note, its volume (0 to 64, 40 in hexadecimal), and the track\'s effect. A note rings until the next note of its column or a note-off (===). A chord takes several columns. What you write changes the part\'s clips: it is heard in every block of the part, as the line under the title says.';

  @override
  String get trackerTrackMenu => 'Track options';

  @override
  String get trackerAddColumn => 'Add a note column';

  @override
  String get trackerNextLayer => 'Write to the next layer';

  @override
  String get trackerPadNote => 'Note';

  @override
  String get trackerPadVolume => 'Volume';

  @override
  String get trackerPadEffect => 'Effect…';

  @override
  String get trackerOctaveDown => 'Octave down';

  @override
  String get trackerOctaveUp => 'Octave up';

  @override
  String trackerOctave(int octave) {
    return 'Octave $octave';
  }

  @override
  String get trackerOff => '=== off';

  @override
  String get trackerClear => 'Clear';

  @override
  String get trackerVolumeHint =>
      'Sets the volume of the note on the cursor\'s line.';

  @override
  String trackerVolumeWrite(String volume) {
    return 'Write $volume';
  }

  @override
  String get trackerOpen => 'Tracker';

  @override
  String get trackerOpenTooltip => 'Open the part in the tracker';

  @override
  String trackerStepShort(int count) {
    return 'Step $count';
  }

  @override
  String midiImportChipBudget(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'The rack can play $count more Chips: each track is one, so the other voices stay empty.',
      one:
          'The rack can play one more Chip: each track is one, so the other voices stay empty.',
      zero: 'The rack plays no more Chips: remove one to import.',
    );
    return '$_temp0';
  }

  @override
  String midiImportTooManyChips(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'The rack can play $count more Chips: leave some tracks out.',
      one: 'The rack can play one more Chip: leave some tracks out.',
      zero:
          'The rack plays no more Chips: leave the tracks out, or remove a Chip.',
    );
    return '$_temp0';
  }

  @override
  String rackAddNoFreeChip(int count) {
    return 'The rack already plays $count Chips, the most it can.';
  }

  @override
  String get midiImportMerge => 'Merge what has no room';

  @override
  String get midiImportMergeHint =>
      'Each track plays with a placed one of its kind; the voice plays both as one fast arpeggio, the chiptune way.';

  @override
  String midiImportMergeWith(String track) {
    return 'Plays with $track';
  }

  @override
  String get midiImportMergeNone => 'Left out';

  @override
  String midiImportMergedInto(String tracks) {
    return '+ $tracks';
  }

  @override
  String get soundLibraryNewTrack => 'New track';

  @override
  String get soundLibraryNewTrackHint => 'Choose the sound it plays';

  @override
  String get soundLibraryChangeSound => 'Change the sound';

  @override
  String get soundLibraryChangeSoundHint =>
      'Its clips stay, and play with the new sound';

  @override
  String soundLibraryTabProject(int count) {
    return 'This project · $count';
  }

  @override
  String get soundLibraryTabFactory => 'Factory bank';

  @override
  String get soundLibraryTabRack => 'Rack';

  @override
  String get soundLibraryGaugeTitle => 'Chip sounds';

  @override
  String soundLibraryGaugeCount(int used, int total) {
    return '$used of $total places';
  }

  @override
  String soundLibraryGaugeDetail(int rack, int tracks) {
    return 'Chip modules in the rack: $rack. Sound tracks: $tracks. Each one takes a place.';
  }

  @override
  String soundLibraryFull(int max) {
    return 'The rack already plays $max Chips: remove one to add a track.';
  }

  @override
  String get soundLibraryEmpty =>
      'No sound in this project yet. Start from a factory preset, or copy a Chip module of the rack.';

  @override
  String soundLibraryUses(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count tracks',
      one: '1 track',
      zero: 'free',
    );
    return '$_temp0';
  }

  @override
  String get soundLibraryRename => 'Rename the sound';

  @override
  String get soundLibraryDelete => 'Delete the sound';

  @override
  String get soundLibraryDeleteInUse =>
      'A track plays it: give that track another sound first';

  @override
  String get soundLibraryNameHint => 'Sound name';

  @override
  String get soundLibraryRackEmpty => 'The rack has no Chip module.';

  @override
  String get soundLibraryRackCopy => 'Copies its settings into the library';

  @override
  String get soundLibraryShareNote =>
      'A Chip module of the rack can load one of these sounds too, or save its settings here: live playing and the sequencer share the same sounds.';

  @override
  String soundTrackSheetSubtitle(String detail) {
    return 'Sound track · $detail';
  }

  @override
  String get soundTrackEdit => 'Edit the sound';

  @override
  String get soundTrackRemove => 'Remove the track';

  @override
  String soundTrackRemoveConfirm(String name) {
    return 'Remove the track $name and its clips? The sound stays in the library.';
  }

  @override
  String soundTrackSilent(int max) {
    return 'No room: the rack already plays $max Chips, so this track stays silent.';
  }

  @override
  String get soundTrackMissing =>
      'This track’s sound is no longer in the library: it plays nothing.';

  @override
  String soundTrackShared(int count) {
    return '$count tracks play this sound: your settings change them all.';
  }

  @override
  String get looperGridSoundRow => 'Sound';

  @override
  String get looperGridSoundSilent => 'Silent';

  @override
  String get looperGridSoundMissing => 'Sound missing';

  @override
  String get chipLibraryMenu => 'Sound library';

  @override
  String get chipLibraryLoad => 'Load a sound';

  @override
  String get chipLibrarySave => 'Save to the library';

  @override
  String chipLibrarySaved(String name) {
    return 'Saved in the library: $name';
  }

  @override
  String get chipLibraryEmpty => 'The library has no sound yet';
}
