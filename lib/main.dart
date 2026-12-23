import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';
import 'package:provider/provider.dart';

import 'services/audio_engine.dart';
import 'package:grooveforge/services/custom_plugin_library.dart';
import 'package:grooveforge/services/custom_scale_library.dart';
import 'services/audio_graph.dart';
import 'services/cc_mapping_service.dart';
import 'services/drum_generator_engine.dart';
import 'services/drum_pattern_parser.dart';
import 'services/drum_pattern_registry.dart';
import 'services/audio_looper_engine.dart';
import 'services/live_input_source_engine.dart';
import 'services/looper_engine.dart';
import 'services/looper_rack_bridge.dart';
import 'services/midi_service.dart';
import 'services/locale_provider.dart';
import 'package:grooveforge_plugin_ui/grooveforge_plugin_ui.dart';
import 'services/display_density.dart';
import 'services/patch_drag_controller.dart';
import 'services/project_history.dart';
import 'services/project_service.dart';
import 'services/rack_state.dart';
import 'services/transport_engine.dart';
import 'services/rehearsal_engine.dart';
import 'services/audio_route_service.dart';
import 'services/rehearsal_library.dart';
import 'services/rehearsal_discovery.dart';
import 'services/rehearsal_sync_service.dart';
import 'services/bass_generator_engine.dart';
import 'services/drum_rack_bridge.dart';
import 'services/bass_rack_bridge.dart';
import 'services/song_chord_follower.dart';
import 'services/song_structure.dart';
import 'services/vst_host_service.dart';
import 'services/native_licenses.dart';
import 'screens/splash_screen.dart';
import 'l10n/app_localizations.dart';

/// Asset paths for all bundled `.gfdrum` drum pattern files.
const _kBundledGfdrumAssets = [
  // Rock / Pop / Funk
  'assets/drums/rock_basic.gfdrum',
  'assets/drums/funk_tight.gfdrum',
  'assets/drums/disco.gfdrum',
  // Jazz
  'assets/drums/jazz_swing.gfdrum',
  'assets/drums/jazz_halftime_shuffle.gfdrum',
  'assets/drums/jazz_waltz.gfdrum',
  // Latin
  'assets/drums/latin_bossa_nova.gfdrum',
  'assets/drums/latin_salsa.gfdrum',
  'assets/drums/latin_cha_cha.gfdrum',
  'assets/drums/samba_groove.gfdrum',
  // World
  'assets/drums/batucada.gfdrum',
  'assets/drums/batucada_directed.gfdrum',
  'assets/drums/afrobeat.gfdrum',
  'assets/drums/second_line.gfdrum',
  // Metal
  'assets/drums/metal.gfdrum',
  // Country
  'assets/drums/country.gfdrum',
  // Folk / Celtic
  'assets/drums/celtic_irish_jig.gfdrum',
  'assets/drums/celtic_breton_an_dro.gfdrum',
  'assets/drums/celtic_scottish_reel.gfdrum',
  'assets/drums/celtic_plinn.gfdrum',
  'assets/drums/celtic_reel.gfdrum',
  // Fanfare / March
  'assets/drums/fanfare_march.gfdrum',
  'assets/drums/festive_fanfare.gfdrum',
  // Electronic
  'assets/drums/techno.gfdrum',
  'assets/drums/electro.gfdrum',
  // Reggae / Dub
  'assets/drums/dub.gfdrum',
  // R&B
  'assets/drums/rnb.gfdrum',
  // Arabic / Turkish / Persian
  'assets/drums/arabic_maqsum.gfdrum',
  'assets/drums/turkish_karsilama.gfdrum',
  'assets/drums/turkish_ciftetelli.gfdrum',
  'assets/drums/persian_shesh_o_hasht.gfdrum',
  // Indian
  'assets/drums/indian_teental.gfdrum',
  'assets/drums/indian_bhangra.gfdrum',
  // Far East
  'assets/drums/japanese_taiko.gfdrum',
  'assets/drums/chinese_luogu.gfdrum',
];

/// Asset paths for all bundled `.gfpd` plugin descriptor files.
const _kBundledGfpdAssets = [
  // Audio effect plugins.
  'assets/plugins/reverb.gfpd',
  'assets/plugins/delay.gfpd',
  'assets/plugins/wah.gfpd',
  'assets/plugins/eq.gfpd',
  'assets/plugins/compressor.gfpd',
  'assets/plugins/chorus.gfpd',
  'assets/plugins/audio_harmonizer.gfpd',
  'assets/plugins/autotune.gfpd',
  'assets/plugins/amp.gfpd',
  // Instruments behind a native engine.
  'assets/plugins/riff.gfpd',
  'assets/plugins/chip.gfpd',
  // MIDI FX plugins.
  'assets/plugins/harmonizer.gfpd',
  'assets/plugins/chord_expand.gfpd',
  'assets/plugins/arpeggiator.gfpd',
  'assets/plugins/transposer.gfpd',
  'assets/plugins/velocity_curve.gfpd',
  'assets/plugins/gate.gfpd',
  'assets/plugins/microtone.gfpd',
];

/// Loads and registers all bundled `.gfdrum` patterns before the first frame.
///
/// Each asset is parsed by [DrumPatternParser.parse] and added to
/// [DrumPatternRegistry.instance].  Failed assets are logged and skipped so
/// one malformed file cannot block the entire startup.
Future<void> _loadBundledGfdrumPatterns() async {
  for (final assetPath in _kBundledGfdrumAssets) {
    try {
      final yaml = await rootBundle.loadString(assetPath);
      // Derive the pattern id from the filename stem (e.g. 'rock_basic').
      final stem =
          assetPath.split('/').last.replaceAll('.gfdrum', '');
      final pattern = DrumPatternParser.parse(yaml, id: stem);
      if (pattern != null) {
        DrumPatternRegistry.instance.register(pattern);
      } else {
        debugPrint('[main] Failed to parse $assetPath');
      }
    } catch (e) {
      debugPrint('[main] Failed to load $assetPath: $e');
    }
  }
}

/// Load and register all bundled `.gfpd` plugins before the first frame.
///
/// Each asset is parsed by [GFDescriptorLoader.loadAndRegister], which adds
/// the resulting plugin to [GFPluginRegistry]. Built-in DSP node factories
/// ([GFDspNodeRegistry]) and MIDI node factories ([GFMidiNodeRegistry]) are
/// registered first so every node type referenced in the descriptors resolves.
Future<void> _loadBundledGfpdPlugins() async {
  GFDescriptorLoader.registerBuiltinNodes();
  GFDescriptorLoader.registerBuiltinMidiNodes();
  for (final assetPath in _kBundledGfpdAssets) {
    try {
      final yaml = await rootBundle.loadString(assetPath);
      GFDescriptorLoader.loadAndRegister(yaml);
    } catch (e) {
      debugPrint('[main] Failed to load $assetPath: $e');
    }
  }
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  registerNativeLicenses();
  await _loadBundledGfdrumPatterns();
  await _loadBundledGfpdPlugins();
  // The user's own .gfpd plugins, after the bundled ones (their ids cannot
  // overlap) and before the first frame, so a project that uses one opens
  // with it already registered.
  await CustomPluginLibrary.instance.load();
  // The player's own scales, loaded before the first frame so a project that
  // opens straight into a Xen slot finds its custom scale already registered.
  final customScales = CustomScaleLibrary();
  await customScales.load();
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<LocaleProvider>(create: (_) => LocaleProvider()),
        ChangeNotifierProvider<DisplayDensity>(create: (_) => DisplayDensity()),
        Provider<CcMappingService>(create: (_) => CcMappingService()),
        Provider<MidiService>(create: (_) => MidiService()),
        ChangeNotifierProvider<CustomScaleLibrary>.value(value: customScales),
        ChangeNotifierProvider<AudioEngine>(create: (_) => AudioEngine()),
        ChangeNotifierProvider<TransportEngine>(create: (_) => TransportEngine()),
        // AudioGraph must be registered before RackState so that RackState can
        // call audioGraph.onSlotRemoved when a slot is deleted.
        ChangeNotifierProvider<AudioGraph>(create: (_) => AudioGraph()),
        ChangeNotifierProvider<PatchDragController>(
          create: (_) => PatchDragController(),
        ),
        // The project's song form, shared by the drum generators and the
        // looper.
        ChangeNotifierProxyProvider<TransportEngine, SongStructure>(
          create: (ctx) => SongStructure(ctx.read<TransportEngine>()),
          update: (ctx, transport, previous) =>
              previous ?? SongStructure(transport),
        ),
        // LooperEngine needs TransportEngine for beat-clock access, and the
        // song to play each section's loop.
        ChangeNotifierProxyProvider<TransportEngine, LooperEngine>(
          create: (ctx) => LooperEngine(
            ctx.read<TransportEngine>(),
            song: ctx.read<SongStructure>(),
          ),
          update: (ctx, transport, previous) =>
              previous ?? LooperEngine(transport),
        ),
        // AudioLooperEngine — PCM audio looper (same transport dependency).
        ChangeNotifierProxyProvider<TransportEngine, AudioLooperEngine>(
          create: (ctx) => AudioLooperEngine(ctx.read<TransportEngine>()),
          update: (ctx, transport, previous) =>
              previous ?? AudioLooperEngine(transport),
        ),
        // LiveInputSourceEngine — hardware input source slots. Depends on
        // AudioEngine for Android-side capture device enumeration.
        ChangeNotifierProxyProvider<AudioEngine, LiveInputSourceEngine>(
          create: (ctx) => LiveInputSourceEngine(ctx.read<AudioEngine>()),
          update: (ctx, audio, previous) =>
              previous ?? LiveInputSourceEngine(audio),
        ),
        // DrumGeneratorEngine needs both TransportEngine and AudioEngine.
        ChangeNotifierProxyProvider2<TransportEngine, AudioEngine,
            DrumGeneratorEngine>(
          create: (ctx) => DrumGeneratorEngine(
            ctx.read<TransportEngine>(),
            ctx.read<AudioEngine>(),
            ctx.read<SongStructure>(),
          ),
          update: (ctx, transport, engine, previous) =>
              previous ?? DrumGeneratorEngine(transport, engine),
        ),
        ChangeNotifierProxyProvider3<AudioEngine, TransportEngine, AudioGraph,
            RackState>(
          create: (ctx) {
            final rack = RackState(
              ctx.read<AudioEngine>(),
              ctx.read<TransportEngine>(),
              ctx.read<AudioGraph>(),
            );
            // The MIDI Looper hears every instrument and replays on it.
            connectLooperToRack(rack, ctx.read<LooperEngine>());
            // A drum slot plays on the instruments its MIDI OUT is cabled to.
            connectDrumsToRack(
              rack,
              ctx.read<DrumGeneratorEngine>(),
              ctx.read<AudioGraph>(),
            );
            // A drum line frozen into notes plays its looper clips instead.
            ctx.read<DrumGeneratorEngine>().isFrozen =
                ctx.read<LooperEngine>().isFrozenLine;
            return rack;
          },
          update: (ctx, engine, transport, graph, previous) =>
              previous ?? RackState(engine, transport, graph),
        ),
        // Jam Mode slots can follow the song's chord grid: this keeps the
        // engine on the chord written at the transport position.
        Provider<SongChordFollower>(
          create: (ctx) => SongChordFollower(
            ctx.read<TransportEngine>(),
            ctx.read<SongStructure>(),
            ctx.read<AudioEngine>(),
          ),
          dispose: (_, follower) => follower.dispose(),
          lazy: false,
        ),
        // The Bass Generator plays the song's chords on rack instruments,
        // optionally locked to the drums' kick.
        ChangeNotifierProvider<BassGeneratorEngine>(
          create: (ctx) {
            final bass = BassGeneratorEngine(
              ctx.read<TransportEngine>(),
              ctx.read<SongStructure>(),
              drums: ctx.read<DrumGeneratorEngine>(),
            );
            connectBassToRack(
              ctx.read<RackState>(),
              bass,
              ctx.read<AudioGraph>(),
            );
            // A bass line frozen into notes plays its looper clips instead.
            bass.isFrozen = ctx.read<LooperEngine>().isFrozenLine;
            return bass;
          },
          lazy: false,
        ),
        // The project's history (undo, and going back to an earlier state),
        // fed by the project service's autosave.
        ChangeNotifierProvider<ProjectHistory>(create: (_) => ProjectHistory()),
        ChangeNotifierProvider<ProjectService>(create: (_) => ProjectService()),
        // The rehearsal library reads its own folder under the documents
        // directory and never touches ProjectService or the .gf format.
        ChangeNotifierProvider<RehearsalLibrary>(
          create: (_) => RehearsalLibrary(),
        ),
        // Overdub compensation belongs to the route, not the device: the
        // phone's speaker, a wired headset and a Bluetooth headset are three
        // very different delays. Started eagerly so the answer is already
        // there when a rehearsal opens.
        ChangeNotifierProvider<AudioRouteService>(
          create: (_) => AudioRouteService()..start(),
          lazy: false,
        ),
        // Declared before the rehearsal engine, which reads it.
        Provider<VstHostService>(
          create: (_) => VstHostService.instance,
          dispose: (_, svc) => svc.dispose(),
        ),
        // The engine follows the output route itself, so compensation is
        // right whatever is on screen when somebody presses record — and the
        // rack's audio host, because on desktop it plays through the rack's
        // device so the two share a clock. That shared clock is what lets a
        // take be recorded straight from the rack.
        ChangeNotifierProxyProvider3<RehearsalLibrary, AudioRouteService,
            VstHostService, RehearsalEngine>(
          create: (ctx) => RehearsalEngine(ctx.read<RehearsalLibrary>())
            ..followRoutes(ctx.read<AudioRouteService>())
            ..followHost(ctx.read<VstHostService>()),
          update: (ctx, library, routes, host, RehearsalEngine? previous) =>
              (previous ?? RehearsalEngine(library))
                ..followRoutes(routes)
                ..followHost(host),
        ),
        ChangeNotifierProvider<RehearsalDiscovery>(
          create: (_) => RehearsalDiscovery(),
        ),
        ChangeNotifierProxyProvider2<RehearsalLibrary, RehearsalDiscovery,
            RehearsalSyncService>(
          create: (ctx) => RehearsalSyncService(
            ctx.read<RehearsalLibrary>(),
            ctx.read<RehearsalDiscovery>(),
          ),
          update: (ctx, library, discovery, previous) =>
              previous ?? RehearsalSyncService(library, discovery),
        ),
      ],
      child: const GrooveForgeApp(),
    ),
  );
}

class GrooveForgeApp extends StatelessWidget {
  const GrooveForgeApp({super.key});

  @override
  Widget build(BuildContext context) {
    final localeProvider = Provider.of<LocaleProvider>(context);
    final compact = context.watch<DisplayDensity>().compact;

    return MaterialApp(
      // Every screen, dialog and module panel reads the display density
      // from this scope (GFCompact.of).
      builder: (context, child) =>
          GFCompact(compact: compact, child: child ?? const SizedBox.shrink()),
      onGenerateTitle: (context) => AppLocalizations.of(context)!.appTitle,
      locale: localeProvider.locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      theme: ThemeData.dark(useMaterial3: true).copyWith(
        colorScheme: ColorScheme.fromSeed(
          seedColor: Colors.deepPurple,
          brightness: Brightness.dark,
        ),
      ),
      home: const SplashScreen(),
    );
  }
}
