import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'file_picker_service.dart';
import 'package:path_provider/path_provider.dart';
import 'project_history.dart';
import 'vst_host_service.dart';
import 'audio_engine.dart';
import 'audio_graph.dart';
import 'audio_looper_engine.dart';
import 'cc_mapping_service.dart';
import 'looper_engine.dart';
import 'project_migration_service.dart';
import 'rack_state.dart';
import 'song_structure.dart';
import 'transport_engine.dart';

/// Where the open project lives, so Save can write it again in place: a
/// file path on desktop, a document uri on Android.
class ProjectLocation {
  /// A location on disk.
  const ProjectLocation.file(String this.path)
      : uri = null,
        name = '';

  /// A document handed over by Android's picker, shown as [name].
  const ProjectLocation.document(String this.uri, this.name) : path = null;

  /// File path, on desktop.
  final String? path;

  /// Document uri, on Android.
  final String? uri;

  final String name;

  /// The file name as the user sees it, e.g. "project.gf".
  String get displayName => path?.split(RegExp(r'[/\\]')).last ?? name;
}

/// Thrown when the file chosen to open is not a GrooveForge project.
class NotAProjectException implements Exception {
  const NotAProjectException();
}

/// Manages loading and saving current project state to a .gf file.
class ProjectService extends ChangeNotifier {
  /// Android's document picker, through `ProjectDocumentPlugin`: keeps the
  /// ".gf" extension on a save and access to the file afterwards.
  static const MethodChannel _documents =
      MethodChannel('com.grooveforge/project_document');

  /// Whether projects go through [_documents] rather than file_picker.
  static bool get _usesDocumentPicker => !kIsWeb && Platform.isAndroid;

  /// Whether this platform writes the file itself after a save dialog
  /// (desktop) rather than handing the bytes to the dialog (web, iOS).
  static bool get _writesAfterDialog =>
      !kIsWeb && (Platform.isLinux || Platform.isMacOS || Platform.isWindows);

  ProjectLocation? _location;

  /// Where the open project was opened from or last saved to, if anywhere.
  ProjectLocation? get location => _location;

  /// The open project's file name, or null when it has never been saved.
  String? get currentProjectName => _location?.displayName;

  /// Whether [saveProjectInPlace] has somewhere to write.
  bool get canSaveInPlace => _location != null;

  /// Sets where the open project lives, as opening or saving it would.
  @visibleForTesting
  set locationForTest(ProjectLocation? location) => _location = location;

  /// Forgets the open project's location, for a new project.
  void forgetLocation() {
    _location = null;
    notifyListeners();
  }

  static const String _formatVersion = '2.4.0';

  /// Direct reference to the CC mapping service, set once at startup.
  ///
  /// This avoids going through [AudioEngine.ccMappingService] which is null
  /// during splash screen initialisation (assigned later in RackScreen).
  CcMappingService? ccMappingService;

  /// Direct reference to the audio looper engine for save/load.
  AudioLooperEngine? audioLooperEngine;

  /// Direct reference to the project's song form for save/load.
  SongStructure? songStructure;

  /// The project's history, fed by every autosave; null keeps none (web,
  /// tests that do not need it).
  ProjectHistory? history;

  String? _currentProjectPath;
  String? get currentProjectPath => _currentProjectPath;

  bool _isSaving = false;
  bool get isSaving => _isSaving;

  /// Debounce timer for [autosave].  Rapid mutations (e.g. a continuous knob
  /// drag) reset this timer on every call; the actual write only happens once
  /// the stream of changes quiets down for [_autosaveDelay].
  Timer? _autosaveDebounce;

  /// How long to wait after the last change before flushing an autosave.
  static const Duration _autosaveDelay = Duration(milliseconds: 500);

  /// Loads the last autosave or initializes a default project if none exists.
  Future<void> loadOrInitDefault(
    RackState rackState,
    AudioEngine engine,
    TransportEngine transport,
    AudioGraph audioGraph,
    LooperEngine looperEngine,
  ) async {
    if (kIsWeb) {
      // No persistent filesystem on web — always start with defaults.
      debugPrint('ProjectService: web target — initializing defaults');
      rackState.initDefaults();
      ccMappingService?.clear();
      notifyListeners();
      return;
    }
    final docsDir = await getApplicationDocumentsDirectory();
    final autosavePath = '${docsDir.path}/autosave.gf';
    // Whatever happens below, the project the session starts with becomes
    // the history's first state of the session.
    try {
      await _loadOrInit(autosavePath, rackState, engine, transport, audioGraph,
          looperEngine);
    } finally {
      await _startHistory(docsDir, rackState, engine, transport, audioGraph,
          looperEngine);
    }
    notifyListeners();
  }

  /// Opens the history kept in [docsDir] and records the project as it
  /// starts this session.
  Future<void> _startHistory(
    Directory docsDir,
    RackState rackState,
    AudioEngine engine,
    TransportEngine transport,
    AudioGraph audioGraph,
    LooperEngine looperEngine,
  ) async {
    final h = history;
    if (h == null) return;
    try {
      await h.open(Directory('${docsDir.path}/history'));
      await h.record(
        _projectDataToJsonString(
            rackState, engine, transport, audioGraph, looperEngine),
        names: _moduleNames(rackState),
      );
    } catch (e) {
      // The history is a safety net: losing it must not stop the app.
      debugPrint('ProjectService: history unavailable: $e');
    }
  }

  /// The autosave project at [autosavePath], or the default rack.
  Future<void> _loadOrInit(
    String autosavePath,
    RackState rackState,
    AudioEngine engine,
    TransportEngine transport,
    AudioGraph audioGraph,
    LooperEngine looperEngine,
  ) async {
    if (await File(autosavePath).exists()) {
      try {
        await _readGfFile(
            autosavePath, rackState, engine, transport, audioGraph,
            looperEngine);
        _currentProjectPath = autosavePath;
      } catch (e) {
        debugPrint('ProjectService: autosave load failed ($e) — using defaults');
        rackState.initDefaults();
        ccMappingService?.clear();
        // Create per-slot FluidSynth instances for the default keyboard slots
        // so that GFPA routing works correctly on Android from the start.
        await rackState.initAndroidKeyboardSlots();
      }
    } else {
      debugPrint('ProjectService: no autosave found — initializing defaults');
      rackState.initDefaults();
      ccMappingService?.clear();
      // Create per-slot FluidSynth instances for the default keyboard slots
      // so that GFPA routing works correctly on Android from the start.
      await rackState.initAndroidKeyboardSlots();
    }
  }

  /// Each module's name by slot id, as the history names it.
  static Map<String, String> _moduleNames(RackState rackState) => {
        for (final p in rackState.plugins)
          p.id: (p.customName?.isNotEmpty ?? false)
              ? p.customName!
              : p.displayName,
      };

  /// Brings the project back to the history's entry [index]: loads its
  /// snapshot as if the project were opened, keeping the current file
  /// name. Returns false when there is no such state to go back to.
  ///
  /// The snapshot is written over the autosave and read from there, so the
  /// Audio Looper's takes (sidecar WAV files, which the history does not
  /// keep) stay those of the autosave.
  Future<bool> restoreHistory(
    int index,
    RackState rackState,
    AudioEngine engine,
    TransportEngine transport,
    AudioGraph audioGraph,
    LooperEngine looperEngine,
  ) async {
    final h = history;
    if (kIsWeb || h == null) return false;
    final snapshot = await h.snapshotAt(index);
    if (snapshot == null) return false;
    // A change still waiting to be saved belongs to the state being left.
    _autosaveDebounce?.cancel();
    final docsDir = await getApplicationDocumentsDirectory();
    final autosavePath = '${docsDir.path}/autosave.gf';
    final tmp = File('$autosavePath.tmp');
    await tmp.writeAsString(snapshot, flush: true);
    await tmp.rename(autosavePath);
    await _readGfFile(
        autosavePath, rackState, engine, transport, audioGraph, looperEngine);
    await rackState.finishProjectOpen();
    h.moveTo(
      index,
      _projectDataToJsonString(
          rackState, engine, transport, audioGraph, looperEngine),
      names: _moduleNames(rackState),
    );
    notifyListeners();
    return true;
  }

  /// Goes back one state in the history; false when there is none.
  Future<bool> undo(
    RackState rackState,
    AudioEngine engine,
    TransportEngine transport,
    AudioGraph audioGraph,
    LooperEngine looperEngine,
  ) async {
    final h = history;
    if (h == null || !h.canUndo) return false;
    return restoreHistory(h.cursor - 1, rackState, engine, transport,
        audioGraph, looperEngine);
  }

  /// Goes forward one state in the history, after an undo.
  Future<bool> redo(
    RackState rackState,
    AudioEngine engine,
    TransportEngine transport,
    AudioGraph audioGraph,
    LooperEngine looperEngine,
  ) async {
    final h = history;
    if (h == null || !h.canRedo) return false;
    return restoreHistory(h.cursor + 1, rackState, engine, transport,
        audioGraph, looperEngine);
  }

  /// Schedules an autosave, debounced by [_autosaveDelay].
  ///
  /// Each call resets the debounce timer, so a burst of rapid mutations
  /// (e.g. continuous knob drag) results in exactly one disk write that
  /// captures the final state once the stream of changes quiets down.
  ///
  /// Without debouncing, concurrent writes all target the same `.tmp` file:
  /// the first rename succeeds and every subsequent rename fails with ENOENT
  /// because the temp file has already been moved away.
  void autosave(
    RackState rackState,
    AudioEngine engine,
    TransportEngine transport,
    AudioGraph audioGraph,
    LooperEngine looperEngine,
  ) {
    if (kIsWeb) return;  // No filesystem on web; project state is not persisted.

    // Cancel any previously scheduled write and start a fresh countdown.
    _autosaveDebounce?.cancel();
    _autosaveDebounce = Timer(_autosaveDelay, () {
      _performAutosave(rackState, engine, transport, audioGraph, looperEngine);
    });
  }

  /// Executes the actual autosave write, guarded against concurrent runs.
  ///
  /// [autosave] is the public entry point; this method performs the I/O.
  Future<void> _performAutosave(
    RackState rackState,
    AudioEngine engine,
    TransportEngine transport,
    AudioGraph audioGraph,
    LooperEngine looperEngine,
  ) async {
    // Skip if a manual saveProject is already in flight (rare but possible).
    if (_isSaving) return;

    _isSaving = true;
    try {
      final docsDir = await getApplicationDocumentsDirectory();
      final autosavePath = '${docsDir.path}/autosave.gf';
      final json = _projectDataToJsonString(
          rackState, engine, transport, audioGraph, looperEngine);
      await _writeGfFile(
          autosavePath, rackState, engine, transport, audioGraph, looperEngine,
          json: json);
      _currentProjectPath = autosavePath;
      // Every saved state joins the history, so it can be undone.
      try {
        await history?.record(json, names: _moduleNames(rackState));
      } catch (e) {
        debugPrint('ProjectService: history record failed: $e');
      }
    } catch (e) {
      // Log but do not rethrow — autosave failures are non-fatal.
      debugPrint('ProjectService: autosave failed: $e');
    } finally {
      _isSaving = false;
    }
  }

  /// Opens a project chosen in a file picker. Returns its file name, or
  /// null if the user cancelled.
  ///
  /// Throws [NotAProjectException] when the file is not a project; the rack
  /// is left as it was.
  Future<String?> openProject(
    BuildContext context,
    RackState rackState,
    AudioEngine engine,
    TransportEngine transport,
    AudioGraph audioGraph,
    LooperEngine looperEngine,
  ) async {
    final String path;
    final ProjectLocation location;
    if (_usesDocumentPicker) {
      final picked =
          await _documents.invokeMapMethod<String, dynamic>('open');
      if (picked == null) return null;
      path = picked['path'] as String;
      location = ProjectLocation.document(
          picked['uri'] as String, picked['name'] as String);
    } else {
      final chosen = await FilePickerService.pickFile(
        context: context,
        allowedExtensions: ['gf'],
      );
      if (chosen == null) return null;
      path = chosen;
      location = ProjectLocation.file(chosen);
    }

    await checkIsProject(path);
    await loadProject(
        path, rackState, engine, transport, audioGraph, looperEngine);
    _location = location;
    notifyListeners();
    return location.displayName;
  }

  /// Throws [NotAProjectException] unless [path] holds a project: a JSON
  /// object with a rack in it. Checked before anything is loaded, so a wrong
  /// file (Android's picker offers every file) leaves the rack untouched.
  @visibleForTesting
  static Future<void> checkIsProject(String path) async {
    try {
      final data = jsonDecode(await File(path).readAsString());
      if (data is Map<String, dynamic> && data.containsKey('plugins')) return;
    } catch (_) {
      // Not text, or not JSON: not a project.
    }
    throw const NotAProjectException();
  }

  /// Saves the project to a file chosen in a save dialog, which becomes the
  /// open project's location. Returns its file name ('' on web, where the
  /// browser downloads it), or null if the user cancelled.
  ///
  /// Choosing an existing file replaces it, after a warning: the platform's
  /// own on desktop and Android, ours in the typed-path fallback on Linux.
  Future<String?> saveProjectAs(
    BuildContext context,
    RackState rackState,
    AudioEngine engine,
    TransportEngine transport,
    AudioGraph audioGraph,
    LooperEngine looperEngine,
  ) async {
    final jsonStr = _projectDataToJsonString(
        rackState, engine, transport, audioGraph, looperEngine);
    final bytes = Uint8List.fromList(utf8.encode(jsonStr));
    final suggested = currentProjectName ?? 'project.gf';

    if (_usesDocumentPicker) {
      final saved = await _documents.invokeMapMethod<String, dynamic>(
          'create', {'fileName': suggested, 'bytes': bytes});
      if (saved == null) return null;
      // Audio looper WAV sidecars need a directory, which a document uri
      // does not give: only the clip metadata travels with the project.
      _location = ProjectLocation.document(
          saved['uri'] as String, saved['name'] as String);
      notifyListeners();
      return _location!.displayName;
    }

    final result = await FilePickerService.saveFile(
      context: context,
      dialogTitle: 'Save Project As',
      fileName: suggested,
      allowedExtensions: ['gf'],
      // Desktop writes the file itself below, with its WAV sidecars.
      bytes: _writesAfterDialog ? null : bytes,
    );

    if (result == null) {
      // Web: saveFile triggers a download and returns null; treat as success.
      return kIsWeb ? '' : null;
    }
    final path = result.endsWith('.gf') ? result : '$result.gf';
    if (_writesAfterDialog) {
      await _writeGfFile(
          path, rackState, engine, transport, audioGraph, looperEngine);
    }
    _currentProjectPath = path;
    _location = ProjectLocation.file(path);
    notifyListeners();
    return _location!.displayName;
  }

  /// Saves the project over the file it was opened from or last saved to.
  /// Returns false when there is no such file or it could not be written.
  /// The caller warns the user first: this replaces the saved version.
  Future<bool> saveProjectInPlace(
    RackState rackState,
    AudioEngine engine,
    TransportEngine transport,
    AudioGraph audioGraph,
    LooperEngine looperEngine,
  ) async {
    final location = _location;
    if (location == null) return false;
    try {
      if (location.uri != null) {
        final jsonStr = _projectDataToJsonString(
            rackState, engine, transport, audioGraph, looperEngine);
        return await _documents.invokeMethod<bool>('write', {
              'uri': location.uri,
              'bytes': Uint8List.fromList(utf8.encode(jsonStr)),
            }) ??
            false;
      }
      await _writeGfFile(location.path!, rackState, engine, transport,
          audioGraph, looperEngine);
      return true;
    } catch (e) {
      debugPrint('ProjectService: save in place failed: $e');
      return false;
    }
  }

  /// Saves the project to the given path.
  Future<void> saveProject(
    String path,
    RackState rackState,
    AudioEngine engine,
    TransportEngine transport,
    AudioGraph audioGraph,
    LooperEngine looperEngine,
  ) async {
    _isSaving = true;
    notifyListeners();
    try {
      await _writeGfFile(
          path, rackState, engine, transport, audioGraph, looperEngine);
      _currentProjectPath = path;
    } finally {
      _isSaving = false;
      notifyListeners();
    }
  }

  /// Loads a project from the given path.
  Future<void> loadProject(
    String path,
    RackState rackState,
    AudioEngine engine,
    TransportEngine transport,
    AudioGraph audioGraph,
    LooperEngine looperEngine,
  ) async {
    await _readGfFile(
        path, rackState, engine, transport, audioGraph, looperEngine);
    // Opened from inside the app, the audio host is already live: the audio
    // effects that the splash screen would initialise at startup must be
    // brought up here, or their slots never leave the loading state.
    await rackState.finishProjectOpen();
    _currentProjectPath = path;
    notifyListeners();
  }

  // ─── Internal I/O ────────────────────────────────────────────────────────

  /// Builds the project document as a JSON string (no file I/O).
  ///
  /// Used by [saveProjectAs] to pass bytes to the file picker on web and
  /// mobile, and by [_writeGfFile] for desktop autosave/save.
  String _projectDataToJsonString(
    RackState rackState,
    AudioEngine engine,
    TransportEngine transport,
    AudioGraph audioGraph,
    LooperEngine looperEngine,
  ) {
    final data = {
      'version': _formatVersion,
      'savedAt': DateTime.now().toIso8601String(),
      'transport': {
        'bpm': transport.bpm,
        'timeSigNumerator': transport.timeSigNumerator,
        'timeSigDenominator': transport.timeSigDenominator,
        'swing': transport.swing,
        'metronomeEnabled': transport.metronomeEnabled,
      },
      'audioGraph': audioGraph.toJson(),
      'looperSessions': looperEngine.toJson(),
      if (songStructure != null) 'song': songStructure!.toJson(),
      'plugins': rackState.toJson(),
      'ccMappings': ccMappingService?.toJson() ?? [],
      'audioLooperSessions': audioLooperEngine?.toJson() ?? {},
    };
    return const JsonEncoder.withIndent('  ').convert(data);
  }

  Future<void> _writeGfFile(
    String path,
    RackState rackState,
    AudioEngine engine,
    TransportEngine transport,
    AudioGraph audioGraph,
    LooperEngine looperEngine, {
    String? json,
  }) async {
    final jsonStr = json ??
        _projectDataToJsonString(
            rackState, engine, transport, audioGraph, looperEngine);

    final file = File(path);
    final tmpPath = '$path.tmp';
    final tmpFile = File(tmpPath);

    try {
      await tmpFile.writeAsString(jsonStr, flush: true);

      if (await file.exists()) {
        await file.delete();
      }

      await tmpFile.rename(path);

      // Export audio looper clips as sidecar WAV files.
      await _exportAudioLooperWavs(path);

      debugPrint('ProjectService: saved to $path');
    } catch (e) {
      debugPrint('ProjectService: Failed to save project: $e');
      if (await tmpFile.exists()) {
        try {
          await tmpFile.delete();
        } catch (_) {}
      }
      rethrow;
    }
  }

  Future<void> _readGfFile(
    String path,
    RackState rackState,
    AudioEngine engine,
    TransportEngine transport,
    AudioGraph audioGraph,
    LooperEngine looperEngine,
  ) async {
    final content = await File(path).readAsString();
    if (content.isEmpty) throw FormatException('Empty project file');

    final Map<String, dynamic> data =
        jsonDecode(content) as Map<String, dynamic>;

    // Migrate data if necessary.
    ProjectMigrationService.migrate(data);

    // Restore transport if present.
    final transportJson = data['transport'] as Map<String, dynamic>?;
    if (transportJson != null) {
      transport.bpm = (transportJson['bpm'] as num?)?.toDouble() ?? 120.0;
      transport.timeSigNumerator =
          (transportJson['timeSigNumerator'] as num?)?.toInt() ?? 4;
      transport.timeSigDenominator =
          (transportJson['timeSigDenominator'] as num?)?.toInt() ?? 4;
      transport.swing = (transportJson['swing'] as num?)?.toDouble() ?? 0.0;
      transport.metronomeEnabled =
          (transportJson['metronomeEnabled'] as bool?) ?? false;
    }

    // Restore the song form before the plugins, so the drum generators
    // restored below plan their first bars along it.
    songStructure?.loadFromJson(
        data['song'] as Map<String, dynamic>? ?? const {});

    // Restore rack plugins first — slot IDs must exist before the audio graph
    // can reference them by ID.
    final pluginsJson = data['plugins'] as List<dynamic>? ?? [];
    rackState.loadFromJson(pluginsJson);

    // On Android, provision a dedicated FluidSynth instance per GF Keyboard
    // slot so GFPA effects on one keyboard cannot bleed into another.
    await rackState.initAndroidKeyboardSlots();

    // Restore the MIDI/Audio graph connections.
    // Older .gf files with 'audioGraph: {}' produce an empty connection list,
    // which is correct behaviour (no cables).
    final audioGraphJson =
        data['audioGraph'] as Map<String, dynamic>? ?? const {};
    audioGraph.loadFromJson(audioGraphJson);

    // Restore looper sessions (Phase 7). Older files without this key
    // produce an empty session map — correct for fresh projects.
    final looperJson =
        data['looperSessions'] as Map<String, dynamic>? ?? const {};
    looperEngine.loadFromJson(looperJson);

    // Restore CC mappings (Phase A of per-project CC mappings).
    // If the key is absent (older .gf files), migrate from SharedPreferences.
    final ccMappingsJson = data['ccMappings'] as List<dynamic>?;
    final ccService = ccMappingService;
    if (ccService != null) {
      if (ccMappingsJson != null) {
        ccService.loadFromJson(ccMappingsJson);
      } else {
        // Old project without ccMappings — migrate from SharedPreferences.
        final migrated = await ccService.migrateFromPrefs();
        if (migrated.isNotEmpty) {
          ccService.loadFromJson(
            migrated.map((m) => m.toJson()).toList(),
          );
          debugPrint(
            'ProjectService: migrated ${migrated.length} CC mapping(s) '
            'from SharedPreferences',
          );
          // The next autosave will persist them into the .gf file.
          // Legacy prefs are cleaned up after the first successful save.
        } else {
          ccService.clear();
        }
      }
    }

    // Restore audio looper clips (PCM data from sidecar WAVs).
    final alooperJson =
        data['audioLooperSessions'] as Map<String, dynamic>? ?? const {};
    debugPrint('ProjectService: _readGfFile alooperJson has '
        '${alooperJson.length} clip(s), engine=${audioLooperEngine != null}');
    if (audioLooperEngine != null && alooperJson.isNotEmpty) {
      // Save metadata and .gf path for deferred load.  Native clips can't be
      // created yet (_host is null — JACK starts later).  The widget's
      // initState calls finalizeLoad() after the host is available.
      audioLooperEngine!.loadFromJson(alooperJson);
      audioLooperEngine!.setPendingGfPath(path);
      debugPrint('ProjectService: _readGfFile pendingGfPath set to $path');
    }

    debugPrint(
      'ProjectService: loaded from $path '
      '(${pluginsJson.length} slots, '
      '${audioGraph.connections.length} cables, '
      '${ccMappingsJson?.length ?? 0} CC mappings, '
      '${alooperJson.length} audio looper clips)',
    );
  }

  // ── Audio looper WAV sidecar I/O ────────────────────────────────────────

  /// Exports all audio looper clips as sidecar WAV files.
  ///
  /// The actual FFI plumbing (reading native clip buffers, writing the WAV
  /// header + PCM, cleaning up orphans) lives in
  /// [VstHostService.exportAudioLooperWavs], which this method reaches via
  /// [AudioLooperEngine.wavExporter] (set up by `SplashScreen`).  Keeping
  /// the exporter behind a callback means `project_service.dart` does NOT
  /// import `dart:ffi`, so the `dart2js` / `dart2wasm` web build compiles
  /// cleanly — `vst_host_service.dart` already uses a conditional export to
  /// swap in a no-op stub on web, and `dart:ffi` stays confined to the
  /// native side of that split.
  Future<void> _exportAudioLooperWavs(String gfPath) async {
    final engine = audioLooperEngine;
    if (engine == null || engine.clips.isEmpty) return;
    final exporter = engine.wavExporter;
    if (exporter == null) return;
    await exporter(gfPath, engine.clips);
  }

}
