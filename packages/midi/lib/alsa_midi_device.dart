// ignore_for_file: non_constant_identifier_names

// Vendored from package:midi 0.1.0 (https://github.com/maks/dart_midi) and
// reworked for GrooveForge so that nothing in here can freeze the app:
// - the port is opened in non-blocking mode: a busy port fails at once
//   instead of waiting, on the UI thread, for its holder to let go;
// - the receive isolate polls with a timeout and checks a stop flag, so a
//   disconnect actually ends it and releases the port (it used to sit in a
//   blocking read until the next byte, keeping the port busy);
// - listing the cards skips a card that cannot be read yet (just plugged
//   in) instead of looping on it forever;
// - realtime bytes (clock, active sensing) and running status no longer
//   corrupt the messages around them.

import 'dart:async';
import 'dart:ffi';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:midi/midi.dart';

import 'alsa_generated_bindings.dart' as a;

/// The ALSA library, loaded once.
final alsa = a.ALSA(DynamicLibrary.open('libasound.so.2'));

final int SND_RAWMIDI_STREAM_INPUT = 1;
final int SND_RAWMIDI_STREAM_OUTPUT = 0;

/// How long the receive isolate waits for data before checking whether it
/// was asked to stop. Bounds how long a disconnect takes to free the port.
const int _pollTimeoutMs = 50;

/// Bytes read from the port at once.
const int _readChunk = 256;

String stringFromNative(Pointer<Char> pointer) {
  return pointer.cast<Utf8>().toDartString();
}

/// Number of bytes in a MIDI message starting with status byte [type],
/// -1 for a SysEx (ends with 0xF7), 0 when [type] is not a status byte.
int lengthOfMessageType(int type) {
  int midiType = type & 0xF0;

  switch (type) {
    case 0xF6:
    case 0xF8:
    case 0xFA:
    case 0xFB:
    case 0xFC:
    case 0xFF:
    case 0xFE:
      return 1;
    case 0xF1:
    case 0xF3:
      return 2;
    default:
      break;
  }

  switch (midiType) {
    case 0xC0:
    case 0xD0:
      return 2;
    case 0xF2:
    case 0x80:
    case 0x90:
    case 0xA0:
    case 0xB0:
    case 0xE0:
      return 3;
    case 0xF0:
      return -1;
    default:
      break;
  }
  return 0;
}

/// What the receive isolate needs: where to send messages, the input port
/// handle, and the stop flag (all as native addresses).
class _RxArgs {
  final SendPort sendPort;
  final int inPortAddress;
  final int stopFlagAddress;

  const _RxArgs(this.sendPort, this.inPortAddress, this.stopFlagAddress);
}

/// Splits the incoming byte stream into complete MIDI messages.
class _MidiParser {
  final void Function(Uint8List message) emit;

  final List<int> _buffer = [];
  int _expected = 0;
  bool _inSysex = false;

  /// Last channel status byte, reused when the device sends running status
  /// (data bytes without repeating the status byte).
  int? _runningStatus;

  _MidiParser(this.emit);

  void add(int byte) {
    // Realtime bytes (clock, start, stop, active sensing) may come in the
    // middle of any message: pass them on alone, leave the message intact.
    if (byte >= 0xF8) {
      emit(Uint8List.fromList([byte]));
      return;
    }
    if (_inSysex) return _addSysex(byte);
    if (byte & 0x80 != 0) return _startMessage(byte);
    _addData(byte);
  }

  void _addSysex(int byte) {
    _buffer.add(byte);
    if (byte != 0xF7) return;
    _flush();
    _inSysex = false;
  }

  void _startMessage(int status) {
    _buffer
      ..clear()
      ..add(status);
    _expected = lengthOfMessageType(status);
    if (_expected == -1) {
      _inSysex = true;
      return;
    }
    // Only channel messages set running status; system messages clear it.
    _runningStatus = status < 0xF0 ? status : null;
    if (_expected == 1) _flush();
  }

  void _addData(int byte) {
    if (_buffer.isEmpty) {
      // A data byte with no status: running status, or a stray byte.
      final status = _runningStatus;
      if (status == null) return;
      _buffer.add(status);
      _expected = lengthOfMessageType(status);
    }
    _buffer.add(byte);
    if (_buffer.length == _expected) _flush();
  }

  void _flush() {
    emit(Uint8List.fromList(_buffer));
    _buffer.clear();
  }
}

/// Receive isolate: waits for bytes on the input port and sends each
/// complete message back. Ends when the stop flag is set, or sends `null`
/// and ends when the device is gone (unplugged, switched off).
void _rxIsolate(_RxArgs args) {
  final sendPort = args.sendPort;
  final inPort = Pointer<a.snd_rawmidi_>.fromAddress(args.inPortAddress);
  final stop = Pointer<Int32>.fromAddress(args.stopFlagAddress);

  final fdCount = alsa.snd_rawmidi_poll_descriptors_count(inPort);
  final fds = calloc<a.pollfd>(fdCount);
  alsa.snd_rawmidi_poll_descriptors(inPort, fds, fdCount);
  final buffer = calloc<Uint8>(_readChunk);
  final parser = _MidiParser(sendPort.send);

  try {
    while (stop.value == 0) {
      final ready = alsa.poll(fds, fdCount, _pollTimeoutMs);
      if (ready == 0) continue; // timeout: check the stop flag again
      if (ready < 0) continue; // interrupted by a signal
      if (_deviceGone(fds, fdCount)) break;
      final count = alsa.snd_rawmidi_read(inPort, buffer.cast(), _readChunk);
      if (count == -a.EAGAIN) continue;
      if (count < 0) break;
      for (var i = 0; i < count; i++) {
        parser.add(buffer[i]);
      }
    }
    // Asked to stop: just end. Otherwise the device went away.
    if (stop.value == 0) sendPort.send(null);
  } finally {
    calloc.free(fds);
    calloc.free(buffer);
  }
}

/// Whether poll reported an error or a hang-up on the port: the device was
/// unplugged or switched off.
bool _deviceGone(Pointer<a.pollfd> fds, int count) {
  for (var i = 0; i < count; i++) {
    if ((fds[i].revents & (a.POLLERR | a.POLLHUP)) != 0) return true;
  }
  return false;
}

class AlsaMidiDevice {
  static final Map<String, AlsaMidiDevice> _connectedDevices = <String, AlsaMidiDevice>{};
  static final StreamController<AlsaMidiDevice> _disconnectStreamCtrl = StreamController.broadcast();
  static Stream<AlsaMidiDevice> get onDeviceDisconnected => _disconnectStreamCtrl.stream.asBroadcastStream();

  Pointer<Pointer<a.snd_rawmidi_>>? outPort;
  Pointer<Pointer<a.snd_rawmidi_>>? inPort;
  final StreamController<MidiMessage> _rxStreamCtrl;
  Isolate? _isolate;

  /// Set to 1 to ask the receive isolate to stop.
  Pointer<Int32>? _stopFlag;

  ReceivePort? errorPort;
  ReceivePort? receivePort;
  ReceivePort? _exitPort;

  /// Completes once the ports are closed after a [disconnect].
  Completer<void>? _closed;

  Pointer<a.snd_ctl_> ctl;

  String type;
  int cardId;
  int deviceId;

  bool connected = false;

  String name;

  Stream<MidiMessage> get receivedMessages => _rxStreamCtrl.stream;

  final List<String> _inputPorts = [];
  final List<String> _outputPorts = [];

  List<String> get inputPorts => _inputPorts;
  List<String> get outputPorts => _outputPorts;

  AlsaMidiDevice(
    this.ctl,
    this.cardId,
    this.deviceId,
    this.name,
    this.type,
    this._rxStreamCtrl,
  ) {
    // Fetch device info
    var info = calloc<Pointer<a.snd_rawmidi_info_>>();
    alsa.snd_rawmidi_info_malloc(info);
    alsa.snd_rawmidi_info_set_device(info.value, deviceId);

    var status = alsa.snd_ctl_rawmidi_info(ctl, info.value);
    if (status < 0) {
      print('error: cannot get device info.value ${alsa.snd_strerror(status).cast<Utf8>().toDartString()}');
      alsa.snd_rawmidi_info_free(info.value);
      calloc.free(info);
      return;
    }

    // Get input ports
    alsa.snd_rawmidi_info_set_stream(info.value, SND_RAWMIDI_STREAM_INPUT);
    status = alsa.snd_ctl_rawmidi_info(ctl, info.value);
    final inCount = alsa.snd_rawmidi_info_get_subdevices_count(info.value);
    for (var i = 0; i < inCount; i++) {
      if (alsa.snd_rawmidi_info_get_subdevice(info.value) < 0) {
        print('error: snd_rawmidi_info_get_subdevice in [$i] $status ${alsa.snd_rawmidi_info_get_subdevice_name(info.value).cast<Utf8>().toDartString()}');
      } else {
        _inputPorts.add('$i');
      }
    }

    // Get output ports
    alsa.snd_rawmidi_info_set_stream(info.value, SND_RAWMIDI_STREAM_OUTPUT);
    status = alsa.snd_ctl_rawmidi_info(ctl, info.value);
    final outCount = alsa.snd_rawmidi_info_get_subdevices_count(info.value);
    for (var i = 0; i < outCount; i++) {
      if (alsa.snd_rawmidi_info_get_subdevice(info.value) < 0) {
        print('error: snd_rawmidi_info_get_subdevice out [$i] $status ${alsa.snd_rawmidi_info_get_subdevice_name(info.value).cast<Utf8>().toDartString()}');
      } else {
        _outputPorts.add('$i');
      }
    }
    alsa.snd_rawmidi_info_free(info.value);
    calloc.free(info);
  }

  /// Opens the port and starts receiving. Returns false at once, without
  /// waiting, when the port is busy (another app, or a previous connection
  /// still closing) or the device is not ready.
  Future<bool> connect() async {
    final pending = _closed;
    if (pending != null) await pending.future; // finish a previous close
    if (connected) return true;

    final inHandle = calloc<Pointer<a.snd_rawmidi_>>();
    final outHandle = calloc<Pointer<a.snd_rawmidi_>>();
    final portName = '${hardwareId(cardId, deviceId)},0'.toNativeUtf8().cast<Char>();
    // Non-blocking open: a blocking one waits, freezing the caller, for
    // as long as another client holds the port.
    final status = alsa.snd_rawmidi_open(inHandle, outHandle, portName, a.SND_RAWMIDI_NONBLOCK);
    calloc.free(portName);
    if (status < 0) {
      print('error: cannot open ${hardwareId(cardId, deviceId)}: ${stringFromNative(alsa.snd_strerror(status))}');
      calloc.free(inHandle);
      calloc.free(outHandle);
      return false;
    }
    // Writes stay blocking: a few bytes, never held up by another client.
    alsa.snd_rawmidi_nonblock(outHandle.value, 0);
    inPort = inHandle;
    outPort = outHandle;
    connected = true;
    _connectedDevices[hardwareId(cardId, deviceId)] = this;

    await _startReceiving();
    return true;
  }

  /// Spawns the receive isolate and forwards what it reads.
  Future<void> _startReceiving() async {
    final stopFlag = calloc<Int32>()..value = 0;
    _stopFlag = stopFlag;
    errorPort = ReceivePort();
    receivePort = ReceivePort();
    _exitPort = ReceivePort();

    errorPort!.listen((message) {
      print('isolate error message $message');
      disconnect();
    });
    receivePort!.listen((data) {
      // null: the device is gone. Close our side.
      if (data == null) {
        disconnect(deviceLost: true);
        return;
      }
      _rxStreamCtrl.add(MidiMessage(data as Uint8List, DateTime.now().millisecondsSinceEpoch, this));
    });
    // The ports are closed only once the isolate has stopped using them.
    _exitPort!.listen((_) => _closePorts());

    _isolate = await Isolate.spawn(
      _rxIsolate,
      _RxArgs(receivePort!.sendPort, inPort!.value.address, stopFlag.address),
      onError: errorPort!.sendPort,
      onExit: _exitPort!.sendPort,
    );
  }

  void send(Uint8List midiMessage) {
    if (outPort == null || !connected) return;
    final buffer = calloc<Uint8>(midiMessage.lengthInBytes);
    buffer.asTypedList(midiMessage.length).setAll(0, midiMessage);
    final status = alsa.snd_rawmidi_write(outPort!.value, buffer.cast<Void>(), midiMessage.length);
    if (status < 0) {
      print('failed to write ${alsa.snd_strerror(status).cast<Utf8>().toDartString()}');
    }
    calloc.free(buffer);
  }

  /// Stops receiving and releases the port. Returns once the port is free,
  /// within about [_pollTimeoutMs]; it may be ignored.
  ///
  /// [deviceLost] is true when the device went away: pending output is
  /// dropped rather than waited for.
  Future<void> disconnect({bool deviceLost = false}) {
    final pending = _closed;
    if (pending != null) return pending.future;
    if (!connected) return Future.value();

    connected = false;
    _deviceLost = deviceLost;
    final closed = _closed = Completer<void>();
    _connectedDevices.remove(hardwareId(cardId, deviceId));
    _disconnectStreamCtrl.add(this);

    if (_isolate == null) {
      _closePorts(); // never started receiving
    } else {
      _stopFlag?.value = 1; // the isolate ends; its exit closes the ports
    }
    return closed.future;
  }

  /// Set by [disconnect]: output is dropped instead of drained.
  bool _deviceLost = false;

  /// Closes both ports and frees what [connect] allocated. Runs once the
  /// receive isolate has ended, so it never closes a port being read.
  void _closePorts() {
    if (connected) {
      // The isolate died on its own (error): close as a lost device.
      connected = false;
      _deviceLost = true;
      _closed ??= Completer<void>();
      _connectedDevices.remove(hardwareId(cardId, deviceId));
      _disconnectStreamCtrl.add(this);
    }
    receivePort?.close();
    errorPort?.close();
    _exitPort?.close();
    receivePort = errorPort = _exitPort = null;
    _isolate = null;

    final out = outPort;
    if (out != null) {
      // Let the last messages (notes off) out, unless the device is gone.
      if (_deviceLost) {
        alsa.snd_rawmidi_drop(out.value);
      } else {
        alsa.snd_rawmidi_drain(out.value);
      }
      alsa.snd_rawmidi_close(out.value);
      calloc.free(out);
      outPort = null;
    }
    final input = inPort;
    if (input != null) {
      alsa.snd_rawmidi_close(input.value);
      calloc.free(input);
      inPort = null;
    }
    final stopFlag = _stopFlag;
    if (stopFlag != null) calloc.free(stopFlag);
    _stopFlag = null;

    final closed = _closed;
    _closed = null;
    if (closed != null && !closed.isCompleted) closed.complete();
  }

  Map<String, Object> get toDictionary {
    return {
      'name': name,
      'id': cardId,
      'type': type,
      'connected': connected,
    };
  }

  /// Lists the raw MIDI devices of every sound card, plus the ones already
  /// open.
  ///
  /// A card that cannot be read is skipped. That happens right after a USB
  /// device is plugged in or switched on, while its files exist but the
  /// user's permissions are not set yet; the next call sees it. (The
  /// original looped forever on such a card.)
  static List<AlsaMidiDevice> getDevices() {
    final devices = <AlsaMidiDevice>[];
    final card = calloc<Int>()..value = -1;
    try {
      // snd_card_next walks the card numbers in order, then sets -1.
      while (alsa.snd_card_next(card) >= 0 && card.value >= 0) {
        devices.addAll(_cardMidiDevices(card.value));
      }
    } finally {
      calloc.free(card);
    }
    // Open devices are listed as the objects that hold them.
    devices.addAll(_connectedDevices.values);
    return devices;
  }

  /// The raw MIDI devices of sound card [cardNumber] that are not open yet;
  /// empty when the card cannot be read.
  static List<AlsaMidiDevice> _cardMidiDevices(int cardNumber) {
    final shortName = calloc<Pointer<Char>>();
    final ctl = calloc<Pointer<a.snd_ctl_>>();
    final device = calloc<Int>()..value = -1;
    final ctlName = 'hw:$cardNumber'.toNativeUtf8().cast<Char>();
    final devices = <AlsaMidiDevice>[];
    try {
      if (alsa.snd_card_get_name(cardNumber, shortName) < 0) return devices;
      final cardName = stringFromNative(shortName.value);
      malloc.free(shortName.value); // allocated by ALSA
      if (alsa.snd_ctl_open(ctl, ctlName, 0) < 0) return devices;

      // A card may expose several raw MIDI devices (hw:card,device).
      while (alsa.snd_ctl_rawmidi_next_device(ctl.value, device) >= 0 && device.value >= 0) {
        if (_connectedDevices.containsKey(hardwareId(cardNumber, device.value))) continue;
        devices.add(AlsaMidiDevice(ctl.value, cardNumber, device.value, cardName, 'native',
            StreamController<MidiMessage>.broadcast()));
      }
      // The device objects only read the control handle while being built.
      alsa.snd_ctl_close(ctl.value);
      return devices;
    } finally {
      calloc.free(shortName);
      calloc.free(ctl);
      calloc.free(device);
      calloc.free(ctlName);
    }
  }

  static String hardwareId(int card, int device) => 'hw:$card,$device';
}
