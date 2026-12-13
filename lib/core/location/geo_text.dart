import 'package:flutter/foundation.dart';

/// A WGS84 coordinate pair found in a message.
@immutable
class GeoPoint {
  const GeoPoint(this.latitude, this.longitude);

  final double latitude;
  final double longitude;

  /// `lat,lng` with six decimals (about 0.1 m), the form used on the wire.
  String get compact =>
      '${latitude.toStringAsFixed(6)},${longitude.toStringAsFixed(6)}';

  @override
  bool operator ==(Object other) =>
      other is GeoPoint &&
      other.latitude == latitude &&
      other.longitude == longitude;

  @override
  int get hashCode => Object.hash(latitude, longitude);

  @override
  String toString() => 'GeoPoint($compact)';
}

/// A decimal `lat,lng` pair. At least four decimals are required so ordinary
/// numbers in chat ("3.5, 4.5") are not taken for a position. Matches the
/// compact format ("37.566535,126.977969"), the v1.0.1 text
/// ("위치: 37.566535, 126.977969") and the v1.0.1 maps link ("?q=37.5,127.0").
final _coordinatePair = RegExp(
  r'(?<![\d.])(-?\d{1,2}\.\d{4,8}),\s{0,2}(-?\d{1,3}\.\d{4,8})(?!\d)',
);

/// The first valid coordinate pair in [text], or null.
GeoPoint? parseGeoPoint(String text) {
  for (final match in _coordinatePair.allMatches(text)) {
    final lat = double.parse(match.group(1)!);
    final lng = double.parse(match.group(2)!);
    if (lat.abs() <= 90 && lng.abs() <= 180) return GeoPoint(lat, lng);
  }
  return null;
}

/// Google Maps link for [point]. Used as the last-resort map target and in
/// the SMS body, where the recipient needs something tappable.
Uri googleMapsUri(GeoPoint point) =>
    Uri.parse('https://maps.google.com/maps?q=${point.compact}');

/// Map targets for [point] in the order to try them on [platform].
///
/// Every URI is rebuilt from the parsed numbers, never from message text, so
/// a peer cannot make "Open in Maps" launch an arbitrary link.
List<Uri> mapUris(GeoPoint point, TargetPlatform platform) => [
      if (platform == TargetPlatform.android)
        Uri.parse('geo:${point.compact}?q=${point.compact}'),
      if (platform == TargetPlatform.iOS)
        Uri.parse('https://maps.apple.com/?q=${point.compact}'),
      googleMapsUri(point),
    ];
