import 'dart:typed_data';

import 'package:ble_peripheral/ble_peripheral.dart';
// ignore: implementation_imports
import 'package:ble_peripheral/src/ble_peripheral_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:jaenan_tok/core/ble/ble_peripheral_service.dart';
import 'package:jaenan_tok/core/constants.dart';

/// Stand-in for the platform plugin. Every call takes one event-loop turn or
/// more, like a real platform channel round trip.
class _FakePlatform extends BlePeripheralInterface {
  int initializeCalls = 0;
  int addServiceCalls = 0;
  int startAdvertisingCalls = 0;
  int stopAdvertisingCalls = 0;

  /// (deviceId, first byte of value) per notification, in send order.
  final List<(String, int)> sent = [];
  int inFlight = 0;
  int maxInFlight = 0;
  final Set<String> failingDevices = {};

  CharacteristicSubscriptionChangeCallback? onSubscription;
  AdvertisementStatusUpdateCallback? onAdvertisingStatus;
  WriteRequestCallback? onWrite;
  MtuChangeCallback? onMtu;

  @override
  Future initialize() async {
    initializeCalls++;
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }

  @override
  Future<void> addService(BleService service, {Duration? timeout}) async {
    addServiceCalls++;
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }

  @override
  Future<void> updateCharacteristic({
    required String characteristicId,
    required Uint8List value,
    String? deviceId,
  }) async {
    inFlight++;
    if (inFlight > maxInFlight) maxInFlight = inFlight;
    await Future<void>.delayed(const Duration(milliseconds: 2));
    inFlight--;
    if (failingDevices.contains(deviceId)) throw Exception('Device not found');
    sent.add((deviceId!, value.first));
  }

  @override
  Future<void> startAdvertising({
    required List<String> services,
    String? localName,
    int? timeout,
    ManufacturerData? manufacturerData,
    bool addManufacturerDataInScanResponse = false,
  }) async {
    startAdvertisingCalls++;
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }

  @override
  Future<void> stopAdvertising() async {
    stopAdvertisingCalls++;
  }

  @override
  Future<void> clearServices() async {}

  @override
  Future<bool> isSupported() async => true;
  @override
  Future<bool> askBlePermission() async => true;
  @override
  Future<bool?> isAdvertising() async => false;

  @override
  void setAdvertisingStatusUpdateCallback(
          AdvertisementStatusUpdateCallback callback) =>
      onAdvertisingStatus = callback;
  @override
  void setCharacteristicSubscriptionChangeCallback(
          CharacteristicSubscriptionChangeCallback callback) =>
      onSubscription = callback;
  @override
  void setReadRequestCallback(ReadRequestCallback callback) {}
  @override
  void setMtuChangeCallback(MtuChangeCallback callback) => onMtu = callback;
  @override
  void setWriteRequestCallback(WriteRequestCallback callback) =>
      onWrite = callback;
}

void main() {
  final service = BlePeripheralService.instance;
  late _FakePlatform platform;

  Uint8List packet(int tag) => Uint8List.fromList([tag, 0, 0]);

  setUp(() async {
    // Reset the singleton, then point it at a fresh fake.
    BlePeripheral.setInstance(_FakePlatform());
    await service.dispose();
    platform = _FakePlatform();
    BlePeripheral.setInstance(platform);
  });

  tearDown(() {
    // Cancels the pending announce debounce timer.
    service.handleAdapterOff();
  });

  test('concurrent initialize() calls register the GATT service once',
      () async {
    await Future.wait([
      service.initialize(),
      service.initialize(),
      service.startAdvertising(),
    ]);
    await service.initialize();

    expect(platform.initializeCalls, 1);
    expect(platform.addServiceCalls, 1);
  });

  test('concurrent startAdvertising() calls start advertising once', () async {
    await service.initialize();
    await Future.wait([
      service.startAdvertising(),
      service.startAdvertising(),
    ]);

    expect(platform.startAdvertisingCalls, 1);
    expect(service.isAdvertising, isTrue);
  });

  test('a redundant-start failure from the platform keeps the flag set',
      () async {
    await service.startAdvertising();
    platform.onAdvertisingStatus!(false, 'Already started');
    expect(service.isAdvertising, isTrue);

    platform.onAdvertisingStatus!(false, 'Data too large');
    expect(service.isAdvertising, isFalse);
  });

  test('overlapping notifyAll() calls are sent one at a time, in order',
      () async {
    await service.initialize();
    platform.onSubscription!('dev-a', MeshConstants.characteristicUuid, true, null);
    platform.onSubscription!('dev-b', MeshConstants.characteristicUuid, true, null);

    await Future.wait([
      for (var i = 1; i <= 5; i++) service.notifyAll(packet(i)),
    ]);

    expect(platform.maxInFlight, 1);
    expect(platform.sent, [
      for (var i = 1; i <= 5; i++) ...[('dev-a', i), ('dev-b', i)],
    ]);
  });

  test('a device that keeps failing is dropped after three sends', () async {
    await service.initialize();
    platform.onSubscription!('gone', MeshConstants.characteristicUuid, true, null);
    platform.onSubscription!('ok', MeshConstants.characteristicUuid, true, null);
    platform.failingDevices.add('gone');

    for (var i = 1; i <= 3; i++) {
      await service.notifyAll(packet(i));
    }

    expect(service.subscribedDevices, {'ok'});
    expect(platform.sent.map((s) => s.$1).toSet(), {'ok'});
  });

  test('queue is bounded: packets beyond the limit are dropped', () async {
    await service.initialize();
    platform.onSubscription!('dev', MeshConstants.characteristicUuid, true, null);

    const extra = 10;
    final total = BlePeripheralService.maxPendingNotifies + extra;
    await Future.wait([
      for (var i = 0; i < total; i++) service.notifyAll(packet(i % 250)),
    ]);

    expect(platform.sent.length, BlePeripheralService.maxPendingNotifies);

    // The queue drains and accepts packets again.
    await service.notifyAll(packet(251));
    expect(platform.sent.last, ('dev', 251));
  });

  test('a packet larger than a subscriber MTU is not sent to it', () async {
    await service.initialize();
    platform.onSubscription!('small', MeshConstants.characteristicUuid, true, null);
    platform.onSubscription!('large', MeshConstants.characteristicUuid, true, null);
    platform.onMtu!('small', 182);
    platform.onMtu!('large', 509);

    final sos = Uint8List(229)..[0] = 9;
    expect(service.canNotify(sos.length), isTrue);
    await service.notifyAll(sos);
    expect(platform.sent, [('large', 9)]);

    expect(service.canNotify(600), isFalse);
  });

  test('notifyAll() reports whether any subscriber took the packet',
      () async {
    await service.initialize();
    expect(await service.notifyAll(packet(1)), isFalse); // nobody subscribed

    platform.onSubscription!('small', MeshConstants.characteristicUuid, true, null);
    platform.onMtu!('small', 182);
    expect(await service.notifyAll(Uint8List(182)), isTrue);
    expect(await service.notifyAll(Uint8List(183)), isFalse);

    platform.failingDevices.add('small');
    expect(await service.notifyAll(packet(2)), isFalse);

    platform.failingDevices.clear();
    final results = await Future.wait([
      for (var i = 0; i < BlePeripheralService.maxPendingNotifies + 1; i++)
        service.notifyAll(packet(3)),
    ]);
    expect(results.last, isFalse); // dropped: the queue was full
    expect(results.first, isTrue);
  });

  test('adapter off clears subscribers and advertising state', () async {
    await service.startAdvertising();
    platform.onSubscription!('dev', MeshConstants.characteristicUuid, true, null);
    expect(service.subscribedDevices, isNotEmpty);

    service.handleAdapterOff();

    expect(service.subscribedDevices, isEmpty);
    expect(service.isAdvertising, isFalse);
    // No native stop call: there is nothing to stop with the adapter off.
    await service.stopAdvertising();
    expect(platform.stopAdvertisingCalls, 0);
  });

  test('write handler failure still acknowledges the write', () async {
    await service.initialize();
    service.onDataReceived = (_, _) => throw StateError('boom');

    final result = platform.onWrite!(
        'dev', MeshConstants.characteristicUuid, 0, packet(1));

    expect(result?.status, 0);
    service.onDataReceived = null;
  });
}
