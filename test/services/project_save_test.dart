// Tests for saving a project again over the file it came from.
//
// "Save As…" was the only way to save. On Android it went through
// file_picker, which announced the project to the system picker as "*/*":
// saving "project.gf" a second time gave "project.gf (1)", a file the Open
// dialog no longer offered, and there was no way to replace a project.
// Projects now remember where they were opened from or saved to, and Save
// writes there again; Open checks the file is a project before loading it.

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge/models/vocoder_settings.dart';
import 'package:grooveforge/models/gfpa_plugin_instance.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/looper_engine.dart';
import 'package:grooveforge/services/project_service.dart';
import 'package:grooveforge/services/rack_state.dart';
import 'package:grooveforge/services/transport_engine.dart';

/// The services a save reads, built the way the app builds them.
class _App {
  final engine = AudioEngine();
  final transport = TransportEngine();
  final graph = AudioGraph();
  late final rack = RackState(engine, transport, graph)..initDefaults();
  late final looper = LooperEngine(transport);
  final projects = ProjectService();

  Future<bool> save() => projects.saveProjectInPlace(
      rack, engine, transport, graph, looper);

  void dispose() => rack.dispose();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('gf_save_'));
  tearDown(() => tmp.deleteSync(recursive: true));

  test('nothing to save in place until the project has a file', () async {
    final app = _App();
    try {
      expect(app.projects.canSaveInPlace, isFalse);
      expect(await app.save(), isFalse);
      app.projects.locationForTest =
          ProjectLocation.file('${tmp.path}/song.gf');
      expect(app.projects.currentProjectName, 'song.gf');
      app.projects.forgetLocation();
      expect(app.projects.canSaveInPlace, isFalse);
    } finally {
      app.dispose();
    }
  });

  test('Save replaces the file, leaving no trace of the old one', () async {
    final app = _App();
    try {
      // A longer file than the project: what is left must still parse.
      final file = File('${tmp.path}/song.gf')
        ..writeAsStringSync('x' * 200000);
      app.projects.locationForTest = ProjectLocation.file(file.path);
      expect(await app.save(), isTrue);
      final data = jsonDecode(file.readAsStringSync());
      expect(data, containsPair('plugins', isNotEmpty));
      await ProjectService.checkIsProject(file.path);
    } finally {
      app.dispose();
    }
  });

  test('the vocoder\'s settings are saved with the project', () async {
    // Each Vocoder keeps its settings in its slot; the panel and its CCs
    // write them there through RackState.
    final app = _App();
    try {
      app.rack.addPlugin(GFpaPluginInstance(
        id: 'voc',
        pluginId: kVocoderPluginId,
      ));
      app.rack.setVocoderSetting('voc', kVocoderSharpness, 0.9);
      app.rack.setVocoderSetting('voc', kVocoderMode, 2);
      final file = File('${tmp.path}/song.gf');
      app.projects.locationForTest = ProjectLocation.file(file.path);
      expect(await app.save(), isTrue);
      final plugins = (jsonDecode(file.readAsStringSync())['plugins'] as List)
          .cast<Map<String, dynamic>>();
      final state = plugins.firstWhere((p) => p['id'] == 'voc')['state'];
      expect(state[kVocoderSharpness], 0.9);
      expect(state[kVocoderMode], 2);
    } finally {
      app.dispose();
    }
  });

  test('on Android, Save writes the project to the document it came from',
      () async {
    final app = _App();
    final calls = <MethodCall>[];
    const channel = MethodChannel('com.grooveforge/project_document');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });
    try {
      app.projects.locationForTest = const ProjectLocation.document(
          'content://docs/song', 'song.gf');
      expect(app.projects.currentProjectName, 'song.gf');
      expect(await app.save(), isTrue);
      expect(calls.single.method, 'write');
      final args = calls.single.arguments as Map;
      expect(args['uri'], 'content://docs/song');
      final json = jsonDecode(utf8.decode(args['bytes'] as Uint8List));
      expect(json, containsPair('plugins', isNotEmpty));
    } finally {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      app.dispose();
    }
  });

  test('Open refuses a file that is not a project', () async {
    Future<void> check(String content) {
      final file = File('${tmp.path}/f.gf')..writeAsStringSync(content);
      return ProjectService.checkIsProject(file.path);
    }

    await expectLater(check('hello'), throwsA(isA<NotAProjectException>()));
    await expectLater(
        check('{"tracks": []}'), throwsA(isA<NotAProjectException>()));
    await expectLater(check('[1, 2]'), throwsA(isA<NotAProjectException>()));
    await check('{"version": "2.0.0", "plugins": []}');
  });
}
