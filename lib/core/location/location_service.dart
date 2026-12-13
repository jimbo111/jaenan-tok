import 'package:geolocator/geolocator.dart';

import 'geo_text.dart';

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

  /// "lat,lng" with six decimals (about 0.1 m).
  static String _coords(double lat, double lng) => GeoPoint(lat, lng).compact;

  /// " ±15m" for a usable accuracy radius, otherwise empty. Capped at four
  /// digits so the text length has a fixed upper bound.
  static String _accuracySuffix(double? meters) {
    if (meters == null || !meters.isFinite || meters <= 0) return '';
    return ' ±${meters.round().clamp(1, 9999)}m';
  }

  /// SOS text with a position, e.g. `[SOS] 구조 요청 37.566535,126.977969 ±15m`.
  ///
  /// Wire format, not UI text: it must stay within [sosMaxBytes] so the
  /// packet fits a single BLE write to v1.0.1 peers, and it must keep the
  /// literal `[SOS]` tag, which every version uses to detect an SOS. The
  /// receiver turns the coordinates into a map action, so no URL is sent.
  String sosMessageWithLocation(double lat, double lng, {double? accuracy}) =>
      '[SOS] 구조 요청 ${_coords(lat, lng)}${_accuracySuffix(accuracy)}';

  /// Largest SOS text, in UTF-8 bytes, that fits one 182-byte BLE write on
  /// the emergency channel: 182 - 86 (packet overhead) - 2 - 7 (channel id).
  static const int sosMaxBytes = 87;

  /// SOS text when no position is available.
  static const String sosMessageNoLocation = '[SOS] 구조 요청 (위치 확인 불가)';

  /// Location-share text, e.g. `📍 내 위치 37.566535,126.977969 ±15m`.
  String locationShareMessage(double lat, double lng, {double? accuracy}) =>
      '📍 내 위치 ${_coords(lat, lng)}${_accuracySuffix(accuracy)}';
}
