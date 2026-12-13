import 'dart:math' as math;
import 'dart:typed_data';

/// Sample rate of the generated siren.
const int sirenSampleRate = 22050;

/// The two alternating tones. Small phone speakers are loudest, and hearing
/// most sensitive, between 2 and 4 kHz.
const List<int> sirenToneHz = [2400, 3200];

/// How long each tone sounds before switching to the other.
const Duration sirenToneDuration = Duration(milliseconds: 500);

/// A two-tone siren as a 16-bit mono PCM WAV, built to be played in a loop.
///
/// Every tone lasts a whole number of cycles, so the wave is continuous
/// where the tones meet and where the loop restarts: no clicks.
Uint8List buildSirenWav({int repeats = 2}) {
  final samplesPerTone =
      sirenSampleRate * sirenToneDuration.inMilliseconds ~/ 1000;
  final sampleCount = samplesPerTone * sirenToneHz.length * repeats;
  final dataBytes = sampleCount * 2;
  final wav = ByteData(44 + dataBytes);

  void tag(int offset, String text) {
    for (var i = 0; i < text.length; i++) {
      wav.setUint8(offset + i, text.codeUnitAt(i));
    }
  }

  tag(0, 'RIFF');
  wav.setUint32(4, 36 + dataBytes, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  wav.setUint32(16, 16, Endian.little); // fmt chunk size
  wav.setUint16(20, 1, Endian.little); // PCM
  wav.setUint16(22, 1, Endian.little); // mono
  wav.setUint32(24, sirenSampleRate, Endian.little);
  wav.setUint32(28, sirenSampleRate * 2, Endian.little); // byte rate
  wav.setUint16(32, 2, Endian.little); // block align
  wav.setUint16(34, 16, Endian.little); // bits per sample
  tag(36, 'data');
  wav.setUint32(40, dataBytes, Endian.little);

  for (var i = 0; i < sampleCount; i++) {
    final hz = sirenToneHz[(i ~/ samplesPerTone) % sirenToneHz.length];
    final phase = 2 * math.pi * hz * (i % samplesPerTone) / sirenSampleRate;
    // Overdriven and clipped: louder than a pure sine at the same peak.
    final sample = (1.5 * math.sin(phase)).clamp(-1.0, 1.0);
    wav.setInt16(44 + i * 2, (sample * 32767).round(), Endian.little);
  }
  return wav.buffer.asUint8List();
}
