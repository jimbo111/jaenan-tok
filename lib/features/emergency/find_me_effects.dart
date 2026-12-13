import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:screen_brightness/screen_brightness.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'siren_tone.dart';

/// The device side of the find-me signal: sound, wakelock and brightness.
/// The screen strobe is drawn by the widget itself.
abstract class FindMeEffects {
  Future<void> start();

  /// Undoes [start]. Safe to call more than once, and before start finishes.
  Future<void> stop();
}

class DeviceFindMeEffects implements FindMeEffects {
  AudioPlayer? _player;
  Future<void>? _starting;
  bool _stopped = false;

  @override
  Future<void> start() => _starting ??= _start();

  Future<void> _start() async {
    // Each effect is independent: a missing plugin or a refused brightness
    // change must not keep the siren from sounding.
    await _attempt(WakelockPlus.enable);
    await _attempt(
      () => ScreenBrightness.instance.setApplicationScreenBrightness(1),
    );
    await _attempt(_startSiren);
  }

  Future<void> _startSiren() async {
    // audioplayers cannot play from memory on iOS, so the generated tone
    // goes through a file in the app's temporary directory.
    final file = File('${Directory.systemTemp.path}/jaenan_find_me_siren.wav');
    await file.writeAsBytes(buildSirenWav(), flush: true);
    if (_stopped) return;

    final player = _player = AudioPlayer();
    // iOS: the playback category sounds even with the silent switch on.
    // Android: media usage, so the volume keys control the siren. The level
    // itself is left at whatever the user has set.
    await player.setAudioContext(
      AudioContext(
        iOS: AudioContextIOS(category: AVAudioSessionCategory.playback),
        android: const AudioContextAndroid(),
      ),
    );
    await player.setReleaseMode(ReleaseMode.loop);
    if (_stopped) return;
    await player.play(DeviceFileSource(file.path));
  }

  @override
  Future<void> stop() async {
    if (_stopped) return;
    _stopped = true;
    // Let a start in flight reach its next checkpoint so nothing is switched
    // on after it has been switched off.
    await _starting;
    final player = _player;
    _player = null;
    if (player != null) await _attempt(player.dispose);
    await _attempt(ScreenBrightness.instance.resetApplicationScreenBrightness);
    await _attempt(WakelockPlus.disable);
  }

  static Future<void> _attempt(Future<void> Function() effect) async {
    try {
      await effect();
    } catch (_) {
      // Best effort: the remaining effects still run.
    }
  }
}
