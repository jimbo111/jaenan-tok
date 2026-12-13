import 'package:geolocator/geolocator.dart';

/// GPS 위치 서비스
///
/// 권한 요청과 위치 조회를 단일 진입점으로 제공합니다.
/// SOS 전송 및 채팅 위치 공유에서 공통으로 사용됩니다.
class LocationService {
  LocationService._();
  static final LocationService instance = LocationService._();

  /// 현재 위치를 가져옵니다.
  ///
  /// 권한 요청을 포함하며, 위치를 얻지 못하면 null을 반환합니다.
  /// Never throws: SOS callers send without a location when this returns
  /// null, so an exception here would block the SOS itself. Concurrent calls
  /// (e.g. SOS while a location share is pending) share one request, because
  /// a second permission request while one is open throws.
  Future<Position?> getCurrentPosition() =>
      _inFlight ??= _resolvePosition().whenComplete(() => _inFlight = null);

  Future<Position?>? _inFlight;

  /// Oldest last-known fix used when a fresh fix times out.
  static const _maxLastKnownAge = Duration(minutes: 2);

  Future<Position?> _resolvePosition() async {
    // 1. 위치 서비스 활성화 여부 + 2. 권한 확인 및 요청
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return null;

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission != LocationPermission.whileInUse &&
          permission != LocationPermission.always) {
        return null;
      }
    } catch (_) {
      return null;
    }

    // 3. 위치 조회 (5초 타임아웃)
    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 5),
        ),
      );
    } catch (_) {
      // Timeout (common indoors / cold GPS) or transient error: fall back to
      // a recent cached fix rather than sending no location at all.
      return _recentLastKnownPosition();
    }
  }

  Future<Position?> _recentLastKnownPosition() async {
    try {
      final last = await Geolocator.getLastKnownPosition();
      if (last == null) return null;
      final age = DateTime.now().difference(last.timestamp);
      return age.abs() <= _maxLastKnownAge ? last : null;
    } catch (_) {
      return null;
    }
  }

  /// 위도/경도를 Google Maps 딥링크 URL로 변환합니다.
  String mapsUrl(double lat, double lng) =>
      'https://maps.google.com/maps?q=${lat.toStringAsFixed(6)},${lng.toStringAsFixed(6)}';

  /// SOS 메시지 포맷 (위치 포함)
  String sosMessageWithLocation(double lat, double lng) {
    final url = mapsUrl(lat, lng);
    final latStr = lat.toStringAsFixed(6);
    final lngStr = lng.toStringAsFixed(6);
    return '[SOS] 구조 요청! 도움이 필요합니다!\n'
        '📍 위치: $latStr, $lngStr\n'
        '$url';
  }

  /// SOS 메시지 포맷 (위치 불가)
  static const String sosMessageNoLocation =
      '[SOS] 구조 요청! 도움이 필요합니다! (위치 확인 불가)';

  /// 채팅 위치 공유 메시지 포맷
  String locationShareMessage(double lat, double lng) {
    final url = mapsUrl(lat, lng);
    final latStr = lat.toStringAsFixed(6);
    final lngStr = lng.toStringAsFixed(6);
    return '📍 내 위치: $latStr, $lngStr\n$url';
  }
}
