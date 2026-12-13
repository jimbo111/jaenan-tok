import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/services.dart';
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

/// How the siren is routed.
///
/// Android: the alarm stream, so it sounds at alarm volume even when media
/// volume is zero; a trapped person may not reach the volume keys.
/// iOS: the playback category, which sounds with the silent switch on.
/// The level itself is never changed.
final AudioContext sirenAudioContext = AudioContext(
  android: const AudioContextAndroid(
    usageType: AndroidUsageType.alarm,
    contentType: AndroidContentType.sonification,
  ),
  iOS: AudioContextIOS(category: AVAudioSessionCategory.playback),
);

class DeviceFindMeEffects implements FindMeEffects {
  /// Implemented in ios/Runner/AppDelegate.swift.
  static const _audioSession = MethodChannel('jaenan_tok/audio_session');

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
    await player.setAudioContext(sirenAudioContext);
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
    if (player != null) {
      await _attempt(player.dispose);
      // The siren interrupted any music or podcast. Tell iOS we are done,
      // so the other app can resume; audioplayers has no option for this.
      if (Platform.isIOS) {
        await _attempt(() => _audioSession.invokeMethod<void>('release'));
      }
    }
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
