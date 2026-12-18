import 'dart:convert';
import 'package:amathus/views/common/podcast_jingle_synth.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('PodcastJingleSynth generates valid RIFF/WAVE bytes for all jingle and chime styles',
      () {
    for (final style in const [
      'warm_podcast',
      'mediterranean',
      'ambient_lounge',
      'broadcast_news',
    ]) {
      for (final isIntro in const [true, false]) {
        final bytes = PodcastJingleSynth.buildMusicJingleWavBytes(
          style: style,
          isIntro: isIntro,
        );
        expect(bytes.length, greaterThan(44));
        expect(ascii.decode(bytes.sublist(0, 4)), 'RIFF');
        expect(ascii.decode(bytes.sublist(8, 12)), 'WAVE');
      }
    }

    for (final chime in const [
      'soft_marimba',
      'glass_bell',
      'vibraphone_chord',
      'harp_pluck',
      'news_pulse',
    ]) {
      final bytes = PodcastJingleSynth.buildStoryChimeWavBytes(style: chime);
      expect(bytes.length, greaterThan(44));
      expect(ascii.decode(bytes.sublist(0, 4)), 'RIFF');
      expect(ascii.decode(bytes.sublist(8, 12)), 'WAVE');
    }
  });
}
