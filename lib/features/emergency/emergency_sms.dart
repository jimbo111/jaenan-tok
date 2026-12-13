import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../../core/location/geo_text.dart';
import '../../core/location/location_service.dart';

/// Korea's fire and rescue number. It has accepted text reports since 2011,
/// so a report can be sent with mobile signal alone, without any mesh peer.
const String emergencySmsNumber = '119';

/// Report text for the SMS app: the SOS text, plus a maps link when a
/// position is known. Unlike the mesh packet, an SMS has room for the link,
/// and a dispatcher needs something tappable.
String emergencySmsBody(Position? position) {
  if (position == null) return LocationService.sosMessageNoLocation;
  final sos = LocationService.instance.sosMessageWithLocation(
    position.latitude,
    position.longitude,
    accuracy: position.accuracy,
  );
  final link = googleMapsUri(GeoPoint(position.latitude, position.longitude));
  return '$sos\n$link';
}

/// `sms:` URI that opens the SMS app with [number] and [body] filled in.
///
/// iOS only prefills the body when it follows `&`; Android expects `?`.
/// The body is percent-encoded by hand: [Uri.new] with `queryParameters`
/// encodes spaces as `+`, which SMS apps show literally.
Uri emergencySmsUri(
  String body, {
  String number = emergencySmsNumber,
  TargetPlatform? platform,
}) {
  final separator =
      (platform ?? defaultTargetPlatform) == TargetPlatform.iOS ? '&' : '?';
  return Uri.parse('sms:$number${separator}body=${Uri.encodeComponent(body)}');
}

/// `tel:` URI that opens the dialer on [number], for when no SMS app opens.
Uri emergencyCallUri({String number = emergencySmsNumber}) =>
    Uri.parse('tel:$number');
