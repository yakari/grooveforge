import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter_midi_command/flutter_midi_command.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Outcome of asking [MidiService] to look for Bluetooth LE MIDI devices.
///
/// The device picker uses it to tell the musician why a wireless controller
/// does not show up, since the cause is almost always outside the app.
enum BleScanStatus {
  /// The scan is running; discovered devices join [MidiService.devices].
  scanning,

  /// This platform cannot discover BLE MIDI from inside the app. On Linux
  /// and Windows the device is paired in the system settings instead and
  /// then appears like any other MIDI port.
  unsupported,

  /// The user refused the Bluetooth permission.
  permissionDenied,

  /// The permission was refused for good; only the system settings can
  /// grant it now.
  permissionPermanentlyDenied,

  /// The Bluetooth radio is switched off.
  bluetoothOff,
}

/// A wrapper service around [FlutterMidiCommand] to manage hardware connections.
class MidiService {
  final MidiCommand _midiCommand = MidiCommand();
  StreamSubscription<MidiPacket>? _rxSubscription;
  StreamSubscription<String>? _setupSubscription;

  Function(MidiPacket)? onMidiDataReceived;

  final Set<String> _knownDeviceIds = {};
  final Set<String> _blacklistedDeviceNames = {}; // Session-local blacklist
  final StreamController<MidiDevice> _newDeviceController =
      StreamController<MidiDevice>.broadcast();

  Stream<MidiDevice> get onNewDeviceDetected => _newDeviceController.stream;

  /// Fires whenever the list of MIDI devices may have changed: a device was
  /// plugged, unplugged, or found by a Bluetooth scan.
  final StreamController<void> _devicesChangedController =
      StreamController<void>.broadcast();

  /// Lets a device list refresh itself without polling.
  Stream<void> get onDevicesChanged => _devicesChangedController.stream;

  Timer? _pollingTimer;

  /// Number of callers that currently want a Bluetooth scan running: the
  /// device picker and the background reconnect each hold one. The scan
  /// stops only when the last one lets go, because stopping it also makes
  /// the plugin forget every device it discovered.
  int _bleScanHolders = 0;

  /// Whether the background reconnect scan currently holds the scan.
  bool _reconnectScanActive = false;

  /// Ends the background reconnect scan if the device never shows up, so a
  /// controller left at home does not keep the radio scanning forever.
  Timer? _reconnectScanTimer;

  /// When the last background reconnect scan started, to avoid restarting
  /// one on every MIDI setup event.
  DateTime? _lastReconnectScanStart;

  /// Device type the plugin reports for a device found by a BLE scan.
  static const String bleDeviceType = 'BLE';

  /// Device type Android reports for a Bluetooth device the system has
  /// bonded with and that is already connected over GATT.
  static const String bondedDeviceType = 'bonded';

  /// Preference key remembering the type of the last connected device, so
  /// a Bluetooth controller can be searched for again at startup.
  static const String _lastDeviceTypeKey = 'last_midi_device_type';

  /// How long the background reconnect scan runs before giving up.
  static const Duration _reconnectScanDuration = Duration(seconds: 60);

  /// Guards against concurrent [connect] calls
  bool _isConnecting = false;

  /// Backoff to avoid rapid reconnection loops for problematic hardware
  DateTime? _lastConnectAttemptTime;
  String? _lastConnectAttemptDevice;

  MidiService() {
    debugPrint('MidiService: Initializing...');

    // On Linux, the native stream listener can sometimes cause conflicts with the ALSA driver during connection.
    // We prefer the polling strategy for stability on Linux/Windows/macOS.
    final setupStream = _midiCommand.onMidiSetupChanged;
    if (!kIsWeb && setupStream != null && !Platform.isLinux) {
      debugPrint('MidiService: Subscribing to onMidiSetupChanged');
      _setupSubscription = setupStream.listen((event) {
        debugPrint('MidiService: onMidiSetupChanged event: $event');
        _notifyDevicesChanged();
        _handleSetupChanged(fromSetupEvent: true);
      });
    }

    if (!kIsWeb && (Platform.isLinux || Platform.isWindows || Platform.isMacOS)) {
      debugPrint('MidiService: Starting 5s polling timer for ${Platform.operatingSystem}');
      _pollingTimer = Timer.periodic(const Duration(seconds: 5), (_) {
        _notifyDevicesChanged();
        _handleSetupChanged();
      });
    }

    _midiCommand.onMidiDataReceived?.listen((packet) {
      if (onMidiDataReceived != null) {
        onMidiDataReceived!(packet);
      }
    });
    
    _tryAutoConnect();
  }

  void _setHangFlagSync(bool value) {
    if (kIsWeb) return;  // No filesystem on web; hang-detection is native-only.
    try {
      final path = '${Directory.systemTemp.path}/grooveforge_midi_hang.flag';
      final file = File(path);
      if (value) {
        file.writeAsStringSync('hanging', flush: true);
      } else {
        if (file.existsSync()) file.deleteSync();
      }
    } catch (e) {
      debugPrint('MidiService: Failed to set hang flag: $e');
    }
  }

  bool _isHangFlagSetSync() {
    if (kIsWeb) return false;  // No filesystem on web.
    try {
      return File('${Directory.systemTemp.path}/grooveforge_midi_hang.flag').existsSync();
    } catch (_) {
      return false;
    }
  }

  /// Tells listeners of [onDevicesChanged] to reload the device list.
  void _notifyDevicesChanged() {
    if (_devicesChangedController.isClosed) return;
    _devicesChangedController.add(null);
  }

  /// Whether [device] talks to the app over Bluetooth rather than USB.
  ///
  /// Once Android has opened a BLE device it lists it as an ordinary MIDI
  /// device whose id is the Bluetooth MAC address, hence the id check.
  static bool isBluetoothDevice(MidiDevice device) {
    if (device.type == bleDeviceType) return true;
    if (device.type == bondedDeviceType) return true;
    return _macAddressPattern.hasMatch(device.id);
  }

  static final RegExp _macAddressPattern =
      RegExp(r'^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$');

  /// Re-scans the device list and auto-connects or prompts for new devices.
  ///
  /// [fromSetupEvent] is true when the platform reported a change (rather
  /// than the desktop polling timer); only then may a lost Bluetooth
  /// controller trigger a background search, so polling never keeps the
  /// radio busy.
  Future<void> _handleSetupChanged({bool fromSetupEvent = false}) async {
    if (kIsWeb) return;  // No MIDI device scanning on web.
    if (_isConnecting) {
      debugPrint('MidiService: Scan ignored, connection already in progress.');
      return;
    }

    // Debounce: don't scan too often
    final now = DateTime.now();
    if (_lastConnectAttemptTime != null && 
        now.difference(_lastConnectAttemptTime!) < const Duration(seconds: 2)) {
      debugPrint('MidiService: Scan debounced.');
      return;
    }

    final devs = await _midiCommand.devices;
    if (devs == null) return;

    final currentDeviceIds = devs.map((e) => e.id).toSet();
    
    // Remove disconnected devices from known list
    _knownDeviceIds.removeWhere((id) {
      bool removed = !currentDeviceIds.contains(id);
      if (removed) debugPrint('MidiService: Removed $id from known devices');
      return removed;
    });

    final prefs = await SharedPreferences.getInstance();
    final lastDeviceName = prefs.getString('last_midi_device_name');

    if (fromSetupEvent) {
      _searchAgainIfBluetoothDeviceLost(devs, lastDeviceName, prefs);
    }

    for (var device in devs) {
      final isLastDevice = (lastDeviceName != null && device.name == lastDeviceName);
      
      if (!_knownDeviceIds.contains(device.id)) {
        debugPrint('MidiService: New device found: ${device.id} (${device.name})');
        _knownDeviceIds.add(device.id);

        if (isLastDevice && !_blacklistedDeviceNames.contains(device.name)) {
          // Additional safety: don't auto-reconnect if we just tried recently
          if (_lastConnectAttemptDevice == device.name && 
              now.difference(_lastConnectAttemptTime!) < const Duration(seconds: 15)) {
            debugPrint('MidiService: Skipping rapid auto-reconnect for ${device.name} (backoff)');
            // Not "known" yet: a later poll tries again after the backoff.
            _knownDeviceIds.remove(device.id);
            continue;
          }

          if (device.connected) {
            debugPrint('MidiService: Device ${device.name} already connected, skipping auto-reconnect.');
            continue;
          }

          try {
            debugPrint('MidiService: Attempting auto-reconnect to ${device.name}...');
            await connect(device);
          } catch (e) {
            debugPrint('MidiService: Failed to auto-reconnect to ${device.name}: $e');
            // A device just plugged in may still be busy or not readable;
            // forget it so the next poll retries once the backoff is over.
            _knownDeviceIds.remove(device.id);
          }
        } else if (!device.connected && device.type != bleDeviceType) {
          // A device found by a Bluetooth scan is only advertising nearby:
          // it may be a bandmate's controller. The picker lists it; a popup
          // over the rack would be noise.
          debugPrint('MidiService: Prompting for new device: ${device.name}');
          _newDeviceController.add(device);
        }
      }
    }
  }

  Future<void> _tryAutoConnect() async {
    if (kIsWeb) return;  // No MIDI hardware on web.
    debugPrint('MidiService: INITIAL _tryAutoConnect');
    final prefs = await SharedPreferences.getInstance();
    final lastDeviceName = prefs.getString('last_midi_device_name');
    
    if (lastDeviceName == null) {
      debugPrint('MidiService: No last device saved.');
      return;
    }

    // Check if the last session likely hung during a MIDI connection attempt
    if (_isHangFlagSetSync()) {
      debugPrint('MidiService: WARNING: Last session appears to have hung! Blacklisting $lastDeviceName.');
      _blacklistedDeviceNames.add(lastDeviceName);
      _setHangFlagSync(false);
      return;
    }

    if (_isConnecting) return;

    final devs = await _midiCommand.devices ?? [];
    // Devices present at boot are not "new": never prompt for them later.
    _knownDeviceIds.addAll(devs.map((d) => d.id));

    // A Bluetooth controller is invisible until a scan finds it, so start
    // one; the setup listener connects it as soon as it is discovered.
    final lastDeviceType = prefs.getString(_lastDeviceTypeKey);
    final lastIsPresent = devs.any((d) => d.name == lastDeviceName);
    if (!lastIsPresent && _isBluetoothType(lastDeviceType)) {
      await _startReconnectScan();
      return;
    }

    for (var device in devs) {
      if (device.name == lastDeviceName && !_blacklistedDeviceNames.contains(device.name)) {
        try {
          // Tight timeout for boot attempt
          await connect(device).timeout(const Duration(seconds: 4));
        } catch (e) {
          debugPrint('MidiService: Initial auto-connect failed or timed out: $e');
        }
        break;
      }
    }
  }

  /// Whether a stored device type denotes a Bluetooth device.
  static bool _isBluetoothType(String? type) =>
      type == bleDeviceType || type == bondedDeviceType;

  /// Starts a background scan when the last used controller was a
  /// Bluetooth one and has just vanished (switched off, out of range), so
  /// it reconnects by itself when it comes back.
  void _searchAgainIfBluetoothDeviceLost(
    List<MidiDevice> devs,
    String? lastDeviceName,
    SharedPreferences prefs,
  ) {
    if (lastDeviceName == null) return;
    if (!_isBluetoothType(prefs.getString(_lastDeviceTypeKey))) return;
    if (devs.any((d) => d.name == lastDeviceName)) return;
    unawaited(_startReconnectScan());
  }

  /// Whether this platform can discover Bluetooth LE MIDI devices from
  /// inside the app. Linux and Windows pair them in the system settings,
  /// after which they show up as regular MIDI ports.
  bool get supportsBluetooth =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS || Platform.isMacOS);

  /// Starts looking for Bluetooth LE MIDI devices, asking for the Bluetooth
  /// permission first when needed.
  ///
  /// Every [BleScanStatus.scanning] result must be balanced by one
  /// [stopBluetoothScan] call. Devices found are added to [devices] and
  /// announced through [onDevicesChanged].
  Future<BleScanStatus> startBluetoothScan() async {
    if (!supportsBluetooth) return BleScanStatus.unsupported;

    final permission = await _ensureBluetoothPermission();
    if (permission != BleScanStatus.scanning) return permission;

    _bleScanHolders++;
    if (_bleScanHolders > 1) return BleScanStatus.scanning;

    final started = await _startPlatformScan();
    if (started != BleScanStatus.scanning) _bleScanHolders--;
    return started;
  }

  /// Releases one hold on the Bluetooth scan taken by [startBluetoothScan].
  /// The radio stops scanning when nobody holds it any more.
  void stopBluetoothScan() {
    if (_bleScanHolders == 0) return;
    _bleScanHolders--;
    if (_bleScanHolders > 0) return;
    debugPrint('MidiService: Stopping Bluetooth scan');
    _midiCommand.stopScanningForBluetoothDevices();
  }

  /// Makes sure the app may scan for and connect to Bluetooth devices.
  ///
  /// Only Android needs this: Android 12+ asks for "Nearby devices", and
  /// on older versions the plugin requests location itself. On iOS and
  /// macOS, CoreBluetooth shows its own prompt when the scan starts.
  Future<BleScanStatus> _ensureBluetoothPermission() async {
    if (!Platform.isAndroid) return BleScanStatus.scanning;
    final statuses = await [
      Permission.bluetoothScan,
      Permission.bluetoothConnect,
    ].request();
    if (statuses.values.every((s) => s.isGranted)) {
      return BleScanStatus.scanning;
    }
    if (statuses.values.any((s) => s.isPermanentlyDenied)) {
      return BleScanStatus.permissionPermanentlyDenied;
    }
    return BleScanStatus.permissionDenied;
  }

  /// Brings up the Bluetooth central and starts the platform scan, which
  /// only reports devices advertising the BLE MIDI service.
  Future<BleScanStatus> _startPlatformScan() async {
    debugPrint('MidiService: Starting Bluetooth scan');
    try {
      // On Android this also starts scanning when the radio is on; it
      // throws when the radio is off.
      await _midiCommand.startBluetoothCentral();
    } catch (e) {
      debugPrint('MidiService: startBluetoothCentral failed: $e');
    }
    try {
      // CoreBluetooth reports its state asynchronously; scanning before it
      // is powered on silently does nothing.
      await _midiCommand
          .waitUntilBluetoothIsInitialized()
          .timeout(const Duration(seconds: 3));
    } catch (_) {
      // Timeout: try anyway, the scan call reports a radio that is off.
    }
    if (_midiCommand.bluetoothState == BluetoothState.poweredOff) {
      return BleScanStatus.bluetoothOff;
    }
    try {
      await _midiCommand.startScanningForBluetoothDevices();
    } catch (e) {
      debugPrint('MidiService: Bluetooth scan failed: $e');
      return BleScanStatus.bluetoothOff;
    }
    return BleScanStatus.scanning;
  }

  /// Scans in the background for the last used Bluetooth controller, for
  /// at most [_reconnectScanDuration]. Never prompts for a permission: if
  /// it is missing, the user has to open the device picker anyway.
  Future<void> _startReconnectScan() async {
    if (!supportsBluetooth || _reconnectScanActive) return;
    final now = DateTime.now();
    final last = _lastReconnectScanStart;
    if (last != null && now.difference(last) < _reconnectScanDuration * 2) {
      return;
    }
    if (Platform.isAndroid && !await Permission.bluetoothConnect.isGranted) {
      return;
    }
    _lastReconnectScanStart = now;
    _reconnectScanActive = true;
    final status = await startBluetoothScan();
    if (status != BleScanStatus.scanning) {
      _reconnectScanActive = false;
      return;
    }
    debugPrint('MidiService: Background scan for the last Bluetooth device');
    _reconnectScanTimer = Timer(_reconnectScanDuration, _endReconnectScan);
  }

  /// Ends the background reconnect scan, either because the device was
  /// found and connected or because it did not show up in time.
  void _endReconnectScan() {
    _reconnectScanTimer?.cancel();
    _reconnectScanTimer = null;
    if (!_reconnectScanActive) return;
    _reconnectScanActive = false;
    stopBluetoothScan();
  }

  Stream<List<MidiDevice>>? get devicesStream =>
      _midiCommand.onMidiSetupChanged?.map((_) => []);

  Future<List<MidiDevice>> get devices async {
    if (kIsWeb) return [];  // flutter_midi_command has no web implementation.
    final devs = await _midiCommand.devices;
    return devs ?? [];
  }

  Future<void> connect(MidiDevice device) async {
    if (_isConnecting) {
      debugPrint('MidiService: connect IGNORED, another connection in progress');
      return;
    }

    _isConnecting = true;
    _lastConnectAttemptTime = DateTime.now();
    _lastConnectAttemptDevice = device.name;

    try {
      _setHangFlagSync(true);
      debugPrint('MidiService: connect START for ${device.name}');
      // If it truly blocks the thread, the timer won't fire. 
      // But we wrap it in a secondary guard to prevent recursion if Alsa fires events.
      await _midiCommand.connectToDevice(device).timeout(const Duration(seconds: 8));
      debugPrint('MidiService: connect SUCCESS for ${device.name}');
      
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('last_midi_device_id', device.id);
      await prefs.setString('last_midi_device_name', device.name);
      await prefs.setString(_lastDeviceTypeKey, device.type);

      _setHangFlagSync(false);
      // The controller is open; the plugin keeps it open after the scan
      // stops, so the background search is no longer needed.
      _endReconnectScan();
    } catch (e) {
      debugPrint('MidiService: connect ERROR for ${device.name}: $e');
      _setHangFlagSync(false);
      rethrow;
    } finally {
      _isConnecting = false;
    }
  }

  void disconnect(MidiDevice device) async {
    _midiCommand.disconnectDevice(device);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('last_midi_device_id');
    await prefs.remove('last_midi_device_name');
    await prefs.remove(_lastDeviceTypeKey);
  }

  void dispose() {
    _pollingTimer?.cancel();
    _reconnectScanTimer?.cancel();
    _devicesChangedController.close();
    _rxSubscription?.cancel();
    _setupSubscription?.cancel();
    _newDeviceController.close();
    _midiCommand.teardown();
  }
}
