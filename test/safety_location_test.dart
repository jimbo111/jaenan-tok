import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:jaenan_tok/core/location/location_service.dart';

Position _position(DateTime timestamp) => Position(
      latitude: 37.5,
      longitude: 127.0,
      timestamp: timestamp,
      accuracy: 5,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );

class _FakeGeolocator extends GeolocatorPlatform {
  bool serviceEnabled = true;
  LocationPermission permission = LocationPermission.whileInUse;
  Object? requestError;
  Object? currentError;
  Position? current;
  Position? lastKnown;
  Completer<void>? gate;
  int currentCalls = 0;

  @override
  Future<bool> isLocationServiceEnabled() async => serviceEnabled;

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() async {
    if (requestError != null) throw requestError!;
    return permission;
  }

  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) async {
    currentCalls++;
    if (gate != null) await gate!.future;
    if (currentError != null) throw currentError!;
    return current!;
  }

  @override
  Future<Position?> getLastKnownPosition({
    bool forceLocationManager = false,
  }) async =>
      lastKnown;
}

void main() {
  late _FakeGeolocator fake;
  final service = LocationService.instance;

  setUp(() {
    fake = _FakeGeolocator();
    GeolocatorPlatform.instance = fake;
  });

  test('returns a fresh fix', () async {
    fake.current = _position(DateTime.now());
    expect((await service.getCurrentPosition())?.latitude, 37.5);
  });

  test('permission request errors return null instead of throwing', () async {
    fake.permission = LocationPermission.denied;
    fake.requestError = const PermissionRequestInProgressException('busy');
    expect(await service.getCurrentPosition(), isNull);
  });

  test('denied, denied forever and disabled service return null', () async {
    fake.permission = LocationPermission.deniedForever;
    expect(await service.getCurrentPosition(), isNull);
    fake.permission = LocationPermission.denied;
    expect(await service.getCurrentPosition(), isNull);
    fake.permission = LocationPermission.whileInUse;
    fake.serviceEnabled = false;
    expect(await service.getCurrentPosition(), isNull);
  });

  test('timeout falls back to a recent last-known fix only', () async {
    fake.currentError = TimeoutException('gps');
    fake.lastKnown =
        _position(DateTime.now().subtract(const Duration(seconds: 30)));
    expect(await service.getCurrentPosition(), isNotNull);

    fake.lastKnown =
        _position(DateTime.now().subtract(const Duration(minutes: 10)));
    expect(await service.getCurrentPosition(), isNull);
  });

  test('concurrent callers share one request', () async {
    fake.current = _position(DateTime.now());
    fake.gate = Completer<void>();
    final a = service.getCurrentPosition();
    final b = service.getCurrentPosition();
    await Future<void>.delayed(Duration.zero);
    fake.gate!.complete();
    expect(await a, isNotNull);
    expect(await b, isNotNull);
    expect(fake.currentCalls, 1);

    // A later call starts a new request.
    fake.gate = null;
    await service.getCurrentPosition();
    expect(fake.currentCalls, 2);
  });
}
