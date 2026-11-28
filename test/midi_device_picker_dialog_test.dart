import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_midi_command/flutter_midi_command.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:grooveforge/l10n/app_localizations.dart';
import 'package:grooveforge/services/midi_service.dart';
import 'package:grooveforge/widgets/midi_device_picker_dialog.dart';
import 'package:provider/provider.dart';

/// Stand-in for [MidiService], which talks to the native MIDI plugin and
/// cannot run in a widget test. Records scan holds so the test can check
/// the dialog gives the Bluetooth scan back.
class _FakeMidiService implements MidiService {
  _FakeMidiService({required this.scanStatus});

  final BleScanStatus scanStatus;
  final StreamController<void> changes = StreamController<void>.broadcast();
  List<MidiDevice> deviceList = [];
  int scanHolds = 0;
  final List<String> connected = [];

  @override
  bool get supportsBluetooth => true;

  @override
  Stream<void> get onDevicesChanged => changes.stream;

  @override
  Future<List<MidiDevice>> get devices async => deviceList;

  @override
  Future<BleScanStatus> startBluetoothScan() async {
    if (scanStatus == BleScanStatus.scanning) scanHolds++;
    return scanStatus;
  }

  @override
  void stopBluetoothScan() => scanHolds--;

  @override
  Future<void> connect(MidiDevice device) async => connected.add(device.id);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Pumps a button that opens the picker, and opens it.
Future<void> _openPicker(WidgetTester tester, _FakeMidiService service) async {
  await tester.pumpWidget(
    Provider<MidiService>.value(
      value: service,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showDialog<MidiDevice>(
              context: context,
              builder: (_) => const MidiDevicePickerDialog(),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pump();
  await tester.pump();
}

void main() {
  testWidgets('a BLE device found while scanning appears and connects', (
    tester,
  ) async {
    final service = _FakeMidiService(scanStatus: BleScanStatus.scanning);
    await _openPicker(tester, service);

    expect(find.text('Searching for Bluetooth MIDI devices...'), findsOne);
    expect(service.scanHolds, 1);

    // The scan reports a dongle; the list refreshes without reopening.
    service.deviceList = [
      MidiDevice('AA:BB:CC:DD:EE:FF', 'BLE MIDI Dongle', 'BLE', false),
    ];
    service.changes.add(null);
    await tester.pump();
    await tester.pump();

    expect(find.text('BLE MIDI Dongle'), findsOne);
    expect(find.byIcon(Icons.bluetooth), findsOne);

    await tester.tap(find.text('BLE MIDI Dongle'));
    await tester.pumpAndSettle();

    expect(service.connected, ['AA:BB:CC:DD:EE:FF']);
    expect(find.byType(MidiDevicePickerDialog), findsNothing);
    expect(service.scanHolds, 0, reason: 'the dialog releases the scan');
  });

  testWidgets('a refused permission is explained and holds no scan', (
    tester,
  ) async {
    final service = _FakeMidiService(
      scanStatus: BleScanStatus.permissionPermanentlyDenied,
    );
    service.deviceList = [MidiDevice('3', 'USB Keys', 'native', false)];
    await _openPicker(tester, service);

    expect(find.textContaining('Nearby devices permission'), findsOne);
    expect(find.text('Open settings'), findsOne);
    expect(find.byIcon(Icons.usb), findsOne);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(service.scanHolds, 0);
  });
}
