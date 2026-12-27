// Tests for the sound library and the tracks without a module (spec
// section 10): a sound is data in the project, and the rack runs a hidden
// Chip for each track that plays one, within the native pool of eight.

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';

import 'package:grooveforge/models/gfpa_plugin_instance.dart';
import 'package:grooveforge/models/library_sound.dart';
import 'package:grooveforge/models/sequencer.dart';
import 'package:grooveforge/services/audio_engine.dart';
import 'package:grooveforge/services/audio_graph.dart';
import 'package:grooveforge/services/gfpa_android_bindings.dart'
    show kMaxChips;
import 'package:grooveforge/services/looper_engine.dart';
import 'package:grooveforge/services/looper_rack_bridge.dart';
import 'package:grooveforge/services/rack_state.dart';
import 'package:grooveforge/services/transport_engine.dart';
import 'package:grooveforge_plugin_api/grooveforge_plugin_api.dart';

/// Collects what reaches the hidden instances, as "on id note vel" /
/// "off id note" / "bend id value".
class _VoiceSink implements SoundVoiceSink {
  final events = <String>[];

  @override
  void riffNoteOn(String id, int note, int velocity) =>
      events.add('on $id $note $velocity');

  @override
  void riffNoteOff(String id, int note) => events.add('off $id $note');

  @override
  void riffPitchBend(String id, double bend) =>
      events.add('bend $id ${bend.toStringAsFixed(2)}');

  @override
  void riffControlChange(String id, int controller, int value) =>
      events.add('cc $id $controller $value');
}

/// A transport the test moves by hand.
class _FakeTransport extends TransportEngine {
  double position = 1.0;

  @override
  bool get isPlaying => true;

  @override
  double get positionInBeats => position;

  @override
  int get timeSigNumerator => 4;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Loaded once: rootBundle reads hang the second test in a file.
  setUpAll(() async {
    final yaml = await rootBundle.loadString('assets/plugins/chip.gfpd');
    GFPluginRegistry.instance
        .register(GFDescriptorPlugin(GFDescriptorLoader.parse(yaml)!));
  });

  late AudioEngine engine;
  late _FakeTransport transport;
  late RackState rack;
  late LooperEngine looper;
  late _VoiceSink sink;

  setUp(() {
    engine = AudioEngine();
    transport = _FakeTransport();
    rack = RackState(engine, transport, AudioGraph());
    sink = _VoiceSink();
    rack.soundVoiceSink = sink;
    looper = LooperEngine(transport);
    connectLooperToRack(rack, looper);
  });

  tearDown(() async {
    looper.dispose();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    rack.dispose();
  });

  /// Adds [count] Chip modules to the rack.
  void addRackChips(int count) {
    for (var i = 0; i < count; i++) {
      rack.addPlugin(GFpaPluginInstance(
        id: 'chip$i',
        pluginId: kChipPluginId,
        midiChannel: i + 1,
      ));
    }
  }

  group('a track without a module', () {
    test('plays on a hidden Chip set to its sound, outside the rack', () {
      final lead = looper.addSound('Lead', {'duty': 0.25});
      final voiceId = looper.addSoundTrack(lead.id);

      final voice = rack.soundVoice(voiceId)!;
      expect(voice.pluginId, kChipPluginId);
      expect(voice.customName, 'Lead');
      expect(voice.state['duty'], 0.25);
      expect(voice.midiChannel, 0, reason: 'no MIDI channel is taken');
      expect(rack.plugins, isEmpty);
      expect(rack.routedPlugins, contains(voice));
      expect(rack.chipSlotsLeft, kMaxChips - 1);
    });

    test('replays its loops on the hidden Chip, by id', () {
      final voiceId = looper.addSoundTrack(looper.addSound('Lead', {}).id);

      rack.replayLoopNote(voiceId, 0x90, 60, 100);
      rack.replayLoopNote(voiceId, 0xE0, 0, 0x60);
      rack.replayLoopNote(voiceId, 0x80, 60, 0);

      expect(sink.events, [
        'on $voiceId 60 100',
        'bend $voiceId 0.50',
        'off $voiceId 60',
      ]);
    });

    test('records what the sequencer keyboard plays on it', () {
      final voiceId = looper.addSoundTrack(looper.addSound('Lead', {}).id);
      looper.startRecording(kProjectLooperId);

      rack.playOnSoundVoice(voiceId, 0x90, 64, 90);
      transport.position = 1.5;
      rack.playOnSoundVoice(voiceId, 0x80, 64, 0);
      transport.position = 5.0;
      looper.stopRecording(kProjectLooperId);

      final layer = looper.projectSession.tracks.single;
      expect(layer.sourceSlotId, voiceId);
      expect(sink.events, ['on $voiceId 64 90', 'off $voiceId 64']);
    });

    test('changes sound with its library sound, on every track', () {
      final lead = looper.addSound('Lead', {'duty': 0.25});
      final a = looper.addSoundTrack(lead.id);
      final b = looper.addSoundTrack(lead.id);

      looper.setSoundParams(lead.id, {'duty': 0.75});
      looper.renameSound(lead.id, 'Bright lead');

      for (final id in [a, b]) {
        expect(rack.soundVoice(id)!.state['duty'], 0.75);
        expect(rack.soundVoice(id)!.customName, 'Bright lead');
      }
    });

    test('a knob turned on one instance changes the sound and the others',
        () async {
      final lead = looper.addSound('Lead', {'duty': 0.25});
      final a = looper.addSoundTrack(lead.id);
      final b = looper.addSoundTrack(lead.id);
      // The native host is "up": the instances get their panels' plugins.
      await rack.initializeAudioEffects();
      await Future<void>.delayed(Duration.zero);

      final plugin = rack.audioEffectInstanceForSlot(a)!;
      plugin.setParameter(2, 1.0); // duty, normalised
      rack.audioEffectParamNotifierForSlot(a)!.value++;

      expect(looper.soundById(lead.id)!.params['duty'], 1.0);
      expect(rack.soundVoice(b)!.state['duty'], 1.0);
    });

    test('plays another sound when given one, its clips kept', () {
      final lead = looper.addSound('Lead', {'duty': 0.25});
      final bass = looper.addSound('Bass', {'duty': 0.5});
      final voiceId = looper.addSoundTrack(lead.id);
      looper.createClip(kProjectLooperId, voiceId, null);

      looper.setTrackSound(voiceId, bass.id);

      expect(rack.soundVoice(voiceId)!.customName, 'Bass');
      expect(rack.soundVoice(voiceId)!.state['duty'], 0.5);
      expect(looper.projectSession.tracks.single.sourceSlotId, voiceId);
    });

    test('removing it frees its Chip and drops its clips, not its sound', () {
      final lead = looper.addSound('Lead', {});
      final voiceId = looper.addSoundTrack(lead.id);
      looper.createClip(kProjectLooperId, voiceId, null);
      expect(looper.deleteSound(lead.id), isFalse, reason: 'still played');

      looper.removeSoundTrack(voiceId);

      expect(rack.soundVoice(voiceId), isNull);
      expect(rack.chipSlotsLeft, kMaxChips);
      expect(looper.projectSession.tracks, isEmpty);
      expect(looper.soundById(lead.id), isNotNull);
      expect(looper.deleteSound(lead.id), isTrue);
    });
  });

  group('the pool of eight Chips', () {
    test('a sound track past the pool stays silent until a Chip leaves', () {
      addRackChips(kMaxChips - 1);
      final sound = looper.addSound('Lead', {});
      final first = looper.addSoundTrack(sound.id);
      final second = looper.addSoundTrack(sound.id);

      expect(rack.isSoundVoiceSilent(first), isFalse);
      expect(rack.isSoundVoiceSilent(second), isTrue);
      expect(rack.chipSlotsLeft, 0);

      rack.removePlugin('chip0');

      expect(rack.isSoundVoiceSilent(second), isFalse);
      expect(rack.chipSlotsLeft, 0);
    });
  });

  group('the project file', () {
    test('keeps the library and its tracks', () {
      final lead = looper.addSound('Lead', {'duty': 0.25});
      final voiceId = looper.addSoundTrack(lead.id);
      final layer = looper.createClip(kProjectLooperId, voiceId, null);
      looper.setLayerNotes(kProjectLooperId, layer.id, const [
        ClipNote(start: 0, length: 1, pitch: 60, velocity: 100, channel: 0),
      ]);

      final json = looper.toJson();
      final other = LooperEngine(transport)..loadFromJson(json);

      expect(other.sounds.single.name, 'Lead');
      expect(other.sounds.single.params['duty'], 0.25);
      expect(other.soundTracks.single.voiceId, voiceId);
      expect(other.soundOfTrack(voiceId)!.id, lead.id);
      expect(other.projectSession.tracks.single.sourceSlotId, voiceId);
      other.dispose();
    });

    test('loading a project rebuilds the hidden instances it names', () {
      final lead = looper.addSound('Lead', {});
      final kept = looper.addSoundTrack(lead.id);
      final json = looper.toJson();
      looper.removeSoundTrack(kept);
      expect(rack.soundVoice(kept), isNull);

      looper.loadFromJson(json);

      expect(rack.soundVoice(kept), isNotNull);
    });

    test('a rack reload keeps the hidden instances', () {
      final voiceId = looper.addSoundTrack(looper.addSound('Lead', {}).id);

      rack.loadFromJson(const []);

      expect(rack.soundVoice(voiceId), isNotNull);
    });

    test('a track whose sound is missing plays nothing', () {
      looper.loadFromJson({
        'soundTracks': [
          {'id': '${kSoundVoicePrefix}1', 'sound': 'snd_gone'},
        ],
      });

      expect(looper.soundTracks, hasLength(1));
      expect(rack.soundVoice('${kSoundVoicePrefix}1'), isNull);
    });
  });
}
