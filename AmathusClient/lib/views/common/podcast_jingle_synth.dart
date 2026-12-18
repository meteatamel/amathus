import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

class PodcastJingleSynth {
  const PodcastJingleSynth._();

  static Uint8List buildMusicJingleWavBytes({
    required String style,
    required bool isIntro,
  }) {
    switch (style) {
      case 'mediterranean':
        return _buildMediterraneanGuitarWavBytes(isIntro: isIntro);
      case 'ambient_lounge':
        return _buildAmbientLoungeWavBytes(isIntro: isIntro);
      case 'broadcast_news':
        return _buildNewsJingleWavBytes(isIntro: isIntro);
      case 'warm_podcast':
      default:
        return _buildWarmPodcastMarimbaWavBytes(isIntro: isIntro);
    }
  }

  static String buildMusicJingleDataUri({
    required String style,
    required bool isIntro,
  }) {
    final bytes = buildMusicJingleWavBytes(style: style, isIntro: isIntro);
    return wavBytesToDataUri(bytes);
  }

  static Uint8List buildStoryChimeWavBytes({required String style}) {
    const sampleRate = 22050;
    const durationSeconds = 0.68;
    final numSamples = (sampleRate * durationSeconds).toInt();
    final samples = Float64List(numSamples);

    void addNote(
      double freq,
      double startSec,
      double durSec,
      double amp, {
      double decayRate = 8.5,
      double harmonic2 = 0.25,
      double harmonic4 = 0.0,
    }) {
      final startIdx = (startSec * sampleRate).toInt();
      final endIdx = math.min(
        numSamples,
        ((startSec + durSec) * sampleRate).toInt(),
      );
      for (var i = startIdx; i < endIdx; i++) {
        final t = (i - startIdx) / sampleRate;
        final attack = (t < 0.005) ? (t / 0.005) : 1.0;
        final env = attack * math.exp(-t * decayRate) * amp;
        final sig = math.sin(2 * math.pi * freq * t) +
            harmonic2 *
                math.sin(2 * math.pi * freq * 2.0 * t) *
                math.exp(-t * 12.0) +
            harmonic4 *
                math.sin(2 * math.pi * freq * 4.0 * t) *
                math.exp(-t * 25.0);
        samples[i] += env * sig;
      }
    }

    switch (style) {
      case 'glass_bell':
        addNote(659.25, 0.02, 0.62, 0.28, decayRate: 6.2, harmonic2: 0.35);
        addNote(987.77, 0.04, 0.55, 0.12, decayRate: 7.5, harmonic2: 0.20);
        break;
      case 'vibraphone_chord':
        addNote(349.23, 0.00, 0.62, 0.18, decayRate: 5.5, harmonic2: 0.15);
        addNote(440.00, 0.05, 0.58, 0.18, decayRate: 5.5, harmonic2: 0.15);
        addNote(523.25, 0.10, 0.54, 0.19, decayRate: 5.5, harmonic2: 0.15);
        addNote(659.25, 0.15, 0.50, 0.22, decayRate: 5.5, harmonic2: 0.18);
        break;
      case 'harp_pluck':
        addNote(587.33, 0.02, 0.55, 0.26, decayRate: 6.5, harmonic2: 0.45);
        addNote(880.00, 0.16, 0.50, 0.26, decayRate: 6.0, harmonic2: 0.45);
        break;
      case 'news_pulse':
        addNote(440.00, 0.02, 0.20, 0.24, decayRate: 22.0, harmonic2: 0.30);
        addNote(587.33, 0.13, 0.35, 0.28, decayRate: 14.0, harmonic2: 0.30);
        break;
      case 'soft_marimba':
      default:
        addNote(
          523.25,
          0.02,
          0.35,
          0.28,
          decayRate: 11.0,
          harmonic2: 0.12,
          harmonic4: 0.32,
        );
        addNote(
          783.99,
          0.14,
          0.48,
          0.30,
          decayRate: 9.0,
          harmonic2: 0.12,
          harmonic4: 0.30,
        );
        break;
    }

    return encodeSamplesToWavBytes(samples, sampleRate);
  }

  static String buildStoryChimeDataUri({required String style}) {
    return wavBytesToDataUri(buildStoryChimeWavBytes(style: style));
  }

  static String wavBytesToDataUri(Uint8List bytes) {
    return 'data:audio/wav;base64,${base64Encode(bytes)}';
  }

  static Uint8List encodeSamplesToWavBytes(
    Float64List samples,
    int sampleRate,
  ) {
    final numSamples = samples.length;
    final dataSize = numSamples * 2;
    final wav = ByteData(44 + dataSize);

    const riff = [0x52, 0x49, 0x46, 0x46];
    for (var i = 0; i < 4; i++) {
      wav.setUint8(i, riff[i]);
    }
    wav.setUint32(4, 36 + dataSize, Endian.little);
    const wave = [0x57, 0x41, 0x56, 0x45, 0x66, 0x6D, 0x74, 0x20];
    for (var i = 0; i < 8; i++) {
      wav.setUint8(8 + i, wave[i]);
    }
    wav.setUint32(16, 16, Endian.little);
    wav.setUint16(20, 1, Endian.little);
    wav.setUint16(22, 1, Endian.little);
    wav.setUint32(24, sampleRate, Endian.little);
    wav.setUint32(28, sampleRate * 2, Endian.little);
    wav.setUint16(32, 2, Endian.little);
    wav.setUint16(34, 16, Endian.little);
    const dataHeader = [0x64, 0x61, 0x74, 0x61];
    for (var i = 0; i < 4; i++) {
      wav.setUint8(36 + i, dataHeader[i]);
    }
    wav.setUint32(40, dataSize, Endian.little);

    for (var i = 0; i < numSamples; i++) {
      final clamped = samples[i].clamp(-0.95, 0.95);
      final pcm = (clamped * 32767).toInt();
      wav.setInt16(44 + i * 2, pcm, Endian.little);
    }

    return wav.buffer.asUint8List();
  }

  static Uint8List _buildWarmPodcastMarimbaWavBytes({required bool isIntro}) {
    const sampleRate = 22050;
    const durationSeconds = 2.35;
    final numSamples = (sampleRate * durationSeconds).toInt();
    final samples = Float64List(numSamples);

    void addRhodesPad(double freq, double startSec, double durSec, double amp) {
      final startIdx = (startSec * sampleRate).toInt();
      final endIdx = math.min(
        numSamples,
        ((startSec + durSec) * sampleRate).toInt(),
      );
      for (var i = startIdx; i < endIdx; i++) {
        final t = (i - startIdx) / sampleRate;
        final attack = (t < 0.06) ? (t / 0.06) : 1.0;
        final decay = math.exp(-t * 1.35);
        final fadeOut = ((durSec - t) < 0.35)
            ? ((durSec - t) / 0.35).clamp(0.0, 1.0)
            : 1.0;
        final tremolo = 1.0 + 0.08 * math.sin(2 * math.pi * 4.5 * t);
        final env = attack * decay * fadeOut * tremolo * amp;
        final sig = math.sin(2 * math.pi * freq * t) +
            0.28 * math.sin(2 * math.pi * freq * 2.0 * t) * math.exp(-t * 3.0) +
            0.08 * math.sin(2 * math.pi * freq * 3.0 * t) * math.exp(-t * 5.0);
        samples[i] += env * sig;
      }
    }

    void addMarimbaNote(double freq, double startSec, double amp) {
      const durSec = 0.42;
      final startIdx = (startSec * sampleRate).toInt();
      final endIdx = math.min(
        numSamples,
        ((startSec + durSec) * sampleRate).toInt(),
      );
      for (var i = startIdx; i < endIdx; i++) {
        final t = (i - startIdx) / sampleRate;
        final attack = (t < 0.004) ? (t / 0.004) : 1.0;
        final env = attack * math.exp(-t * 9.5) * amp;
        final sig = math.sin(2 * math.pi * freq * t) +
            0.35 * math.sin(2 * math.pi * freq * 4.0 * t) * math.exp(-t * 28.0);
        samples[i] += env * sig;
      }
    }

    for (final f in [174.61, 261.63, 329.63, 440.00]) {
      addRhodesPad(f, 0.0, 1.05, 0.13);
    }
    for (final f in [130.81, 261.63, 329.63, 392.00, 493.88]) {
      addRhodesPad(f, 0.90, 1.45, 0.13);
    }

    if (isIntro) {
      addMarimbaNote(261.63, 0.06, 0.25);
      addMarimbaNote(329.63, 0.24, 0.26);
      addMarimbaNote(392.00, 0.42, 0.27);
      addMarimbaNote(440.00, 0.60, 0.27);
      addMarimbaNote(523.25, 0.82, 0.30);
      addMarimbaNote(659.25, 1.04, 0.32);
      addMarimbaNote(587.33, 1.04, 0.16);
    } else {
      addMarimbaNote(659.25, 0.08, 0.27);
      addMarimbaNote(587.33, 0.28, 0.26);
      addMarimbaNote(523.25, 0.48, 0.26);
      addMarimbaNote(440.00, 0.68, 0.25);
      addMarimbaNote(392.00, 0.88, 0.28);
      addMarimbaNote(261.63, 1.08, 0.30);
      addMarimbaNote(523.25, 1.08, 0.22);
    }

    return encodeSamplesToWavBytes(samples, sampleRate);
  }

  static Uint8List _buildMediterraneanGuitarWavBytes({required bool isIntro}) {
    const sampleRate = 22050;
    const durationSeconds = 2.4;
    final numSamples = (sampleRate * durationSeconds).toInt();
    final samples = Float64List(numSamples);

    void addPluck(double freq, double startSec, double durSec, double amp) {
      final startIdx = (startSec * sampleRate).toInt();
      final endIdx = math.min(
        numSamples,
        ((startSec + durSec) * sampleRate).toInt(),
      );
      for (var i = startIdx; i < endIdx; i++) {
        final t = (i - startIdx) / sampleRate;
        final attack = (t < 0.005) ? (t / 0.005) : 1.0;
        final decay = math.exp(-t * 3.8);
        final env = attack * decay * amp;
        final sig = math.sin(2 * math.pi * freq * t) +
            0.50 * math.sin(2 * math.pi * freq * 2.0 * t) * math.exp(-t * 4.5) +
            0.22 * math.sin(2 * math.pi * freq * 3.0 * t) * math.exp(-t * 8.0) +
            0.10 * math.sin(2 * math.pi * freq * 4.0 * t) * math.exp(-t * 12.0);
        samples[i] += env * sig;
      }
    }

    if (isIntro) {
      final notes = <(double, double, double)>[
        (110.00, 0.00, 0.24),
        (220.00, 0.14, 0.22),
        (261.63, 0.28, 0.23),
        (329.63, 0.42, 0.24),
        (493.88, 0.56, 0.25),
        (440.00, 0.74, 0.26),
        (392.00, 0.92, 0.24),
        (523.25, 1.10, 0.28),
        (659.25, 1.18, 0.26),
      ];
      for (final (freq, start, amp) in notes) {
        addPluck(freq, start, 1.15, amp);
      }
    } else {
      final notes = <(double, double, double)>[
        (659.25, 0.00, 0.24),
        (523.25, 0.16, 0.23),
        (493.88, 0.32, 0.23),
        (440.00, 0.48, 0.24),
        (329.63, 0.66, 0.24),
        (261.63, 0.84, 0.24),
        (110.00, 1.02, 0.26),
        (220.00, 1.05, 0.24),
        (440.00, 1.08, 0.26),
      ];
      for (final (freq, start, amp) in notes) {
        addPluck(freq, start, 1.25, amp);
      }
    }

    return encodeSamplesToWavBytes(samples, sampleRate);
  }

  static Uint8List _buildAmbientLoungeWavBytes({required bool isIntro}) {
    const sampleRate = 22050;
    const durationSeconds = 2.3;
    final numSamples = (sampleRate * durationSeconds).toInt();
    final samples = Float64List(numSamples);

    void addSilkPad(double freq, double startSec, double durSec, double amp) {
      final startIdx = (startSec * sampleRate).toInt();
      final endIdx = math.min(
        numSamples,
        ((startSec + durSec) * sampleRate).toInt(),
      );
      for (var i = startIdx; i < endIdx; i++) {
        final t = (i - startIdx) / sampleRate;
        final attack = (t < 0.22) ? (t / 0.22) : 1.0;
        final fadeOut = ((durSec - t) < 0.55)
            ? ((durSec - t) / 0.55).clamp(0.0, 1.0)
            : 1.0;
        final env = attack * fadeOut * amp;
        final sig = math.sin(2 * math.pi * freq * t) +
            0.35 * math.sin(2 * math.pi * (freq * 1.003) * t) +
            0.15 * math.sin(2 * math.pi * (freq * 2.0) * t);
        samples[i] += env * sig;
      }
    }

    void addBellShimmer(double freq, double startSec, double amp) {
      const durSec = 0.95;
      final startIdx = (startSec * sampleRate).toInt();
      final endIdx = math.min(
        numSamples,
        ((startSec + durSec) * sampleRate).toInt(),
      );
      for (var i = startIdx; i < endIdx; i++) {
        final t = (i - startIdx) / sampleRate;
        final attack = (t < 0.01) ? (t / 0.01) : 1.0;
        final env = attack * math.exp(-t * 4.2) * amp;
        samples[i] += env *
            (math.sin(2 * math.pi * freq * t) +
                0.25 * math.sin(2 * math.pi * freq * 2.0 * t));
      }
    }

    for (final f in [155.56, 233.08, 293.66, 349.23, 392.00]) {
      addSilkPad(f, 0.0, 2.2, 0.13);
    }

    if (isIntro) {
      addBellShimmer(587.33, 0.20, 0.18);
      addBellShimmer(698.46, 0.50, 0.19);
      addBellShimmer(783.99, 0.80, 0.20);
      addBellShimmer(1046.50, 1.10, 0.18);
    } else {
      addBellShimmer(1046.50, 0.18, 0.18);
      addBellShimmer(783.99, 0.48, 0.19);
      addBellShimmer(698.46, 0.78, 0.19);
      addBellShimmer(587.33, 1.08, 0.20);
    }

    return encodeSamplesToWavBytes(samples, sampleRate);
  }

  static Uint8List _buildNewsJingleWavBytes({required bool isIntro}) {
    const sampleRate = 22050;
    const durationSeconds = 2.0;
    final numSamples = (sampleRate * durationSeconds).toInt();
    final samples = Float64List(numSamples);

    void addWarmPad(double freq, double startSec, double durSec, double amp) {
      final startIdx = (startSec * sampleRate).toInt();
      final endIdx = math.min(
        numSamples,
        ((startSec + durSec) * sampleRate).toInt(),
      );
      for (var i = startIdx; i < endIdx; i++) {
        final t = (i - startIdx) / sampleRate;
        final attack = (t < 0.18) ? (t / 0.18) : 1.0;
        final fadeOut = ((durSec - t) < 0.45)
            ? ((durSec - t) / 0.45).clamp(0.0, 1.0)
            : 1.0;
        final env = attack * fadeOut * amp;
        final sig = math.sin(2 * math.pi * freq * t) +
            0.4 * math.sin(2 * math.pi * (freq * 1.002) * t) +
            0.2 * math.sin(2 * math.pi * (freq * 2.0) * t);
        samples[i] += env * sig;
      }
    }

    void addNewsTickerPulse(double startSec, double freq, double amp) {
      const durSec = 0.085;
      final startIdx = (startSec * sampleRate).toInt();
      final endIdx = math.min(
        numSamples,
        ((startSec + durSec) * sampleRate).toInt(),
      );
      for (var i = startIdx; i < endIdx; i++) {
        final t = (i - startIdx) / sampleRate;
        final attack = (t < 0.004) ? (t / 0.004) : 1.0;
        final decay = math.exp(-t * 42.0);
        final env = attack * decay * amp;
        samples[i] += env *
            (math.sin(2 * math.pi * freq * t) +
                0.3 * math.sin(2 * math.pi * freq * 2.0 * t));
      }
    }

    void addStingerNote(
      double freq,
      double startSec,
      double durSec,
      double amp,
    ) {
      final startIdx = (startSec * sampleRate).toInt();
      final endIdx = math.min(
        numSamples,
        ((startSec + durSec) * sampleRate).toInt(),
      );
      for (var i = startIdx; i < endIdx; i++) {
        final t = (i - startIdx) / sampleRate;
        final attack = (t < 0.008) ? (t / 0.008) : 1.0;
        final decay = math.exp(-t * 3.8);
        final env = attack * decay * amp;
        final tone = math.sin(2 * math.pi * freq * t) +
            0.45 * math.sin(2 * math.pi * freq * 2.0 * t) +
            0.18 * math.sin(2 * math.pi * freq * 3.0 * t);
        samples[i] += env * tone;
      }
    }

    addWarmPad(73.42, 0.0, 1.95, 0.16);
    addWarmPad(110.00, 0.0, 1.95, 0.13);
    addWarmPad(146.83, 0.0, 1.95, 0.11);

    const patternFreqs = [
      293.66,
      293.66,
      440.00,
      293.66,
      329.63,
      293.66,
      440.00,
      293.66,
      293.66,
      440.00,
      329.63,
      440.00,
    ];
    for (var s = 0; s < patternFreqs.length; s++) {
      final accent = (s % 4 == 0) ? 0.20 : 0.11;
      addNewsTickerPulse(s * 0.11, patternFreqs[s], accent);
    }

    if (isIntro) {
      addStingerNote(440.00, 0.22, 0.45, 0.22);
      addStingerNote(587.33, 0.44, 0.50, 0.25);
      addStingerNote(659.25, 0.77, 0.45, 0.24);
      addStingerNote(587.33, 0.99, 0.95, 0.26);
      addStingerNote(880.00, 0.99, 0.95, 0.20);
    } else {
      addStingerNote(659.25, 0.22, 0.45, 0.22);
      addStingerNote(440.00, 0.55, 0.45, 0.24);
      addStingerNote(293.66, 0.88, 1.05, 0.24);
      addStingerNote(440.00, 0.88, 1.05, 0.20);
      addStingerNote(587.33, 0.88, 1.05, 0.26);
    }

    return encodeSamplesToWavBytes(samples, sampleRate);
  }
}
