import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_midi_command/flutter_midi_command.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../l10n/app_localizations.dart';
import '../services/midi_service.dart';

/// Dialog listing the MIDI controllers the app can connect to.
///
/// While it is open it also searches for Bluetooth LE MIDI devices (on the
/// platforms where the app does that itself), so a wireless controller or a
/// BLE MIDI dongle appears in the list a few seconds after it is switched
/// on. Wired devices are listed straight away.
///
/// Pops with the [MidiDevice] that was connected, or null when dismissed.
class MidiDevicePickerDialog extends StatefulWidget {
  /// The device currently connected, disconnected before switching to
  /// another one.
  final MidiDevice? connectedDevice;

  const MidiDevicePickerDialog({super.key, this.connectedDevice});

  @override
  State<MidiDevicePickerDialog> createState() => _MidiDevicePickerDialogState();
}

class _MidiDevicePickerDialogState extends State<MidiDevicePickerDialog> {
  late final MidiService _midiService;
  StreamSubscription<void>? _devicesSubscription;

  List<MidiDevice> _devices = [];

  /// State of the Bluetooth search, or null before it has been started.
  BleScanStatus? _bleStatus;

  /// Whether this dialog holds the Bluetooth scan and must release it.
  bool _holdsBleScan = false;

  /// Id of the device being connected, to show a spinner on its row.
  String? _connectingId;

  /// Error shown under the list after a failed connection.
  String? _connectError;

  @override
  void initState() {
    super.initState();
    _midiService = context.read<MidiService>();
    _devicesSubscription = _midiService.onDevicesChanged.listen(
      (_) => _reloadDevices(),
    );
    _reloadDevices();
    _startBluetoothScan();
  }

  @override
  void dispose() {
    _devicesSubscription?.cancel();
    if (_holdsBleScan) _midiService.stopBluetoothScan();
    super.dispose();
  }

  /// Fetches the current device list from the service.
  Future<void> _reloadDevices() async {
    final devices = await _midiService.devices;
    if (!mounted) return;
    setState(() => _devices = devices);
  }

  /// Starts (or retries) the Bluetooth search and records its outcome.
  Future<void> _startBluetoothScan() async {
    if (_holdsBleScan || !_midiService.supportsBluetooth) return;
    final status = await _midiService.startBluetoothScan();
    final holds = status == BleScanStatus.scanning;
    if (!mounted) {
      // Closed while the permission prompt was up: give the scan back.
      if (holds) _midiService.stopBluetoothScan();
      return;
    }
    setState(() {
      _bleStatus = status;
      _holdsBleScan = holds;
    });
    _reloadDevices();
  }

  /// Connects to [device], replacing the current connection, and closes
  /// the dialog on success.
  Future<void> _connect(MidiDevice device) async {
    if (_connectingId != null) return;
    setState(() {
      _connectingId = device.id;
      _connectError = null;
    });
    final previous = widget.connectedDevice;
    if (previous != null && previous.id != device.id) {
      _midiService.disconnect(previous);
    }
    try {
      await _midiService.connect(device);
      if (!mounted) return;
      Navigator.pop(context, device);
    } catch (_) {
      if (!mounted) return;
      final loc = AppLocalizations.of(context)!;
      setState(() {
        _connectingId = null;
        _connectError = loc.midiConnectFailed(device.name);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    // Fits a phone in portrait while keeping a comfortable width elsewhere.
    final size = MediaQuery.sizeOf(context);
    final width = (size.width - 96).clamp(240.0, 400.0);
    final height = (size.height * 0.6).clamp(200.0, 440.0);

    return AlertDialog(
      title: Text(loc.selectMidiDeviceDialogTitle),
      content: SizedBox(
        width: width,
        height: height,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildBluetoothBanner(loc),
            Expanded(child: _buildDeviceList(loc)),
            if (_connectError != null) _buildConnectError(),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(loc.actionCancel),
        ),
      ],
    );
  }

  /// Status line about the Bluetooth search: a spinner while it runs, or
  /// the reason it cannot run with a way to fix it.
  Widget _buildBluetoothBanner(AppLocalizations loc) {
    switch (_bleStatus) {
      case null:
      case BleScanStatus.unsupported:
        return const SizedBox.shrink();
      case BleScanStatus.scanning:
        return _BannerRow(
          leading: const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          text: loc.midiBluetoothScanning,
        );
      case BleScanStatus.bluetoothOff:
        return _BannerRow(
          leading: const Icon(Icons.bluetooth_disabled, size: 18),
          text: loc.midiBluetoothOff,
          actionLabel: loc.midiBluetoothRetry,
          onAction: _startBluetoothScan,
        );
      case BleScanStatus.permissionDenied:
        return _BannerRow(
          leading: const Icon(Icons.bluetooth_disabled, size: 18),
          text: loc.midiBluetoothPermissionDenied,
          actionLabel: loc.midiBluetoothRetry,
          onAction: _startBluetoothScan,
        );
      case BleScanStatus.permissionPermanentlyDenied:
        return _BannerRow(
          leading: const Icon(Icons.bluetooth_disabled, size: 18),
          text: loc.midiBluetoothPermissionDenied,
          actionLabel: loc.midiBluetoothOpenSettings,
          onAction: openAppSettings,
        );
    }
  }

  /// The devices found so far, or a hint when there are none.
  Widget _buildDeviceList(AppLocalizations loc) {
    if (_devices.isEmpty) {
      return Center(
        child: Text(loc.midiNoDevicesFound, textAlign: TextAlign.center),
      );
    }
    return ListView.builder(
      itemCount: _devices.length,
      itemBuilder: (context, index) => _buildDeviceTile(_devices[index], loc),
    );
  }

  /// One device row: transport icon, name, and connection state.
  Widget _buildDeviceTile(MidiDevice device, AppLocalizations loc) {
    final isBluetooth = MidiService.isBluetoothDevice(device);
    final isConnecting = _connectingId == device.id;
    return ListTile(
      leading: Icon(isBluetooth ? Icons.bluetooth : Icons.usb),
      title: Text(device.name),
      subtitle: device.connected ? Text(loc.midiDeviceConnected) : null,
      trailing: _buildTileTrailing(device, isConnecting),
      onTap: _connectingId == null ? () => _connect(device) : null,
    );
  }

  /// Spinner while connecting, check mark once connected.
  Widget? _buildTileTrailing(MidiDevice device, bool isConnecting) {
    if (isConnecting) {
      return const SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(strokeWidth: 2),
      );
    }
    if (device.connected) {
      return const Icon(Icons.check_circle, color: Colors.green);
    }
    return null;
  }

  Widget _buildConnectError() {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(
        _connectError!,
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      ),
    );
  }
}

/// A compact status line with an icon, a message and an optional action.
class _BannerRow extends StatelessWidget {
  final Widget leading;
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _BannerRow({
    required this.leading,
    required this.text,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          leading,
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: Theme.of(context).textTheme.bodySmall),
          ),
          if (actionLabel != null)
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ),
    );
  }
}
