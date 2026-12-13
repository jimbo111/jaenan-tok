import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// flutter_foreground_task resolves the notification small icon by looking up
/// a manifest meta-data name at runtime. A name that is missing or misspelled
/// resolves to resource 0 and the service notification has no valid icon, so
/// the three places that must agree are checked here.
void main() {
  final manifest = File(
    'android/app/src/main/AndroidManifest.xml',
  ).readAsStringSync();
  final service = File(
    'lib/core/ble/foreground_task_service.dart',
  ).readAsStringSync();

  final metaData = RegExp(
    r'<meta-data\s+android:name="([^"]+)"\s+android:resource="@drawable/([^"]+)"',
  ).firstMatch(manifest);

  test('manifest declares a drawable for the notification icon', () {
    expect(metaData, isNotNull);
    final drawable = File(
      'android/app/src/main/res/drawable/${metaData!.group(2)}.xml',
    );
    expect(drawable.existsSync(), isTrue);
    // Status bar icons are alpha masks: the art must be white only.
    final colors = RegExp(
      r'android:(?:fill|stroke)Color="([^"]+)"',
    ).allMatches(drawable.readAsStringSync()).map((m) => m.group(1)).toSet();
    expect(colors, {'#FFFFFFFF'});
  });

  test('service starts and updates with the declared icon', () {
    final name = metaData!.group(1)!;
    final uses = RegExp(
      "notificationIcon:\\s*(?:const\\s+)?NotificationIcon\\(\\s*metaDataName:\\s*'${RegExp.escape(name)}'",
    ).allMatches(service);
    // Once for startService, once for updateService: an already running
    // service keeps its old icon unless the update passes one.
    expect(uses.length, 2);
  });
}
