import 'dart:async';
import 'dart:typed_data';

import 'package:midi/midi.dart';
import 'package:flutter_midi_command_platform_interface/flutter_midi_command_platform_interface.dart';

class LinuxMidiDevice extends MidiDevice {
  final StreamController<MidiPacket> _rxStreamCtrl;
  int cardId;
  int deviceId;
  final AlsaMidiDevice _device;

  /// The ALSA device this wraps.
  AlsaMidiDevice get alsaDevice => _device;

  LinuxMidiDevice(this._device, this.cardId, this.deviceId, String name,
      String type, this._rxStreamCtrl, bool connected)
      : super(
          AlsaMidiDevice.hardwareId(cardId, deviceId),
          name,
          type,
          connected,
        ) {
    // Get input, output ports
    var i = 0;
    for (var _ in _device.inputPorts) {
      inputPorts.add(MidiPort(++i, MidiPortType.IN));
    }
    i = 0;
    for (var _ in _device.outputPorts) {
      outputPorts.add(MidiPort(++i, MidiPortType.OUT));
    }
  }

  /// Opens the device and starts forwarding what it sends.
  ///
  /// Returns false, without blocking, when the port cannot be opened right
  /// now (busy, or still being set up just after it was plugged in).
  Future<bool> connect() async {
    if (!await _device.connect()) return false;
    connected = true;

    // connect up incoming alsa midi data to our rx stream of MidiPackets
    _device.receivedMessages.listen((event) {
      _rxStreamCtrl.add(MidiPacket(event.data, event.timestamp, this));
    });
    return true;
  }

  void send(Uint8List buffer, int length) {
    _device.send(buffer);
  }

  void disconnect() {
    _device.disconnect();
    connected = false;
  }
}

class FlutterMidiCommandLinux extends MidiCommandPlatform {
  final StreamController<MidiPacket> _rxStreamController =
      StreamController<MidiPacket>.broadcast();
  late Stream<MidiPacket> _rxStream;
  final StreamController<String> _setupStreamController =
      StreamController<String>.broadcast();
  late Stream<String> _setupStream;

  final Map<String, LinuxMidiDevice> _connectedDevices = {};

  final List<AlsaMidiDevice> _allAlsaDevices = [];

  /// A constructor that allows tests to override the window object used by the plugin.
  FlutterMidiCommandLinux() {
    _setupStream = _setupStreamController.stream;
    _rxStream = _rxStreamController.stream;
    AlsaMidiDevice.onDeviceDisconnected.listen(_onAlsaDeviceClosed);
  }

  /// A device closed on its own (unplugged, switched off): forget it, so
  /// that when it comes back it is listed as not connected and the app
  /// connects it again.
  void _onAlsaDeviceClosed(AlsaMidiDevice device) {
    final id = AlsaMidiDevice.hardwareId(device.cardId, device.deviceId);
    final linuxDevice = _connectedDevices[id];
    if (linuxDevice == null || linuxDevice.alsaDevice != device) return;
    _connectedDevices.remove(id);
    linuxDevice.connected = false;
    if (!_setupStreamController.isClosed) {
      _setupStreamController.add("deviceDisconnected");
    }
  }

  /// The linux implementation of [MidiCommandPlatform]
  ///
  /// This class implements the `package:flutter_midi_command_platform_interface` functionality for linux
  static void registerWith() {
    // print("register FlutterMidiCommandLinux");
    MidiCommandPlatform.instance = FlutterMidiCommandLinux();
  }

  @override
  Future<List<MidiDevice>> get devices async {
    _allAlsaDevices.clear();
    _allAlsaDevices.addAll(AlsaMidiDevice.getDevices());

    return _allAlsaDevices
        .map(
          (alsMidiDevice) => LinuxMidiDevice(
            alsMidiDevice,
            alsMidiDevice.cardId,
            alsMidiDevice.deviceId,
            alsMidiDevice.name,
            "native",
            _rxStreamController,
            _connectedDevices.containsKey(AlsaMidiDevice.hardwareId(
                alsMidiDevice.cardId, alsMidiDevice.deviceId)),
          ),
        )
        .toList();
  }

  /// Prepares Bluetooth system
  @override
  Future<void> startBluetoothCentral() async {
    return Future.error("Not available on linux");
  }

  /// Starts scanning for BLE MIDI devices.
  ///
  /// Found devices will be included in the list returned by [devices].
  @override
  Future<void> startScanningForBluetoothDevices() async {
    return Future.error("Not available on linux");
  }

  /// Stops scanning for BLE MIDI devices.
  @override
  void stopScanningForBluetoothDevices() {}

  /// Connects to the device.
  @override
  Future<void> connectToDevice(MidiDevice device,
      {List<MidiPort>? ports}) async {
    // print('connect to $device');

    var linuxDevice = device as LinuxMidiDevice;
    final success = await linuxDevice.connect();
    if (!success) {
      // Report it, so the app neither saves it as the last device nor
      // shows it as connected; the next poll tries again.
      throw StateError('MIDI device ${device.name} is busy or not ready');
    }
    _connectedDevices[device.id] = device;
    _setupStreamController.add("deviceConnected");
  }

  /// Disconnects from the device.
  @override
  void disconnectDevice(MidiDevice device, {bool remove = true}) {
    if (_connectedDevices.containsKey(device.id)) {
      var linuxDevice = device as LinuxMidiDevice;
      linuxDevice.disconnect();
      if (remove) {
        _connectedDevices.remove(device.id);
        _setupStreamController.add("deviceDisconnected");
      }
    }
  }

  @override
  void teardown() {
    for (var device in _connectedDevices.values) {
      disconnectDevice(device, remove: false);
    }
    _connectedDevices.clear();
    _setupStreamController.add("deviceDisconnected");
    _rxStreamController.close();
  }

  /// Sends data to the currently connected device.wmidi hardware driver name
  ///
  /// Data is an UInt8List of individual MIDI command bytes.
  @override
  void sendData(Uint8List data, {int? timestamp, String? deviceId}) {
    for (var device in _connectedDevices.values) {
      // print("send to $device");
      device.send(data, data.length);
    }
  }

  /// Stream firing events whenever a midi package is received.
  ///
  /// The event contains the raw bytes contained in the MIDI package.
  @override
  Stream<MidiPacket>? get onMidiDataReceived {
    return _rxStream;
  }

  /// Stream firing events whenever a change in the MIDI setup occurs.
  ///
  /// For example, when a new BLE devices is discovered.
  @override
  Stream<String>? get onMidiSetupChanged {
    return _setupStream;
  }

  /// Creates a virtual MIDI source
  ///
  /// The virtual MIDI source appears as a virtual port in other apps.
  /// Currently only supported on iOS.
  @override
  void addVirtualDevice({String? name}) {
    // Not implemented
  }

  /// Removes a previously addd virtual MIDI source.
  @override
  void removeVirtualDevice({String? name}) {
    // Not implemented
  }
}
