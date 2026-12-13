import 'package:flutter/foundation.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/location/geo_text.dart';

/// Opens [uri] in another app. Returns false when nothing can handle it.
typedef UrlOpener = Future<bool> Function(Uri uri);

/// The opener used by the app. Tests replace it to capture URIs.
UrlOpener openExternalUrl = _launch;

Future<bool> _launch(Uri uri) async {
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    // No handler (no maps or SMS app) surfaces as a PlatformException on
    // some platforms and as `false` on others.
    return false;
  }
}

/// Opens [point] in the platform maps app, falling back to a Google Maps
/// link. Returns false when no target could be opened.
Future<bool> openInMaps(GeoPoint point) async {
  for (final uri in mapUris(point, defaultTargetPlatform)) {
    if (await openExternalUrl(uri)) return true;
  }
  return false;
}
