import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:amathus/views/common/podcast_jingle_synth.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';

class PodcastAudioPlayer {
  VoidCallback? onEnded;
  VoidCallback? onError;
  ValueChanged<double>? onPositionFractionChanged;
  ValueChanged<bool>? onLoadingChanged;
  VoidCallback? onRemotePlay;
  VoidCallback? onRemotePause;
  VoidCallback? onRemoteNext;
  VoidCallback? onRemotePrevious;

  AudioPlayer? _player;
  bool _audioSessionConfigured = false;
  bool _hasActiveTurnAudio = false;
  int _activePlayToken = 0;
  double _playbackRate = 1.0;

  StreamSubscription<PlayerState>? _playerStateSub;
  StreamSubscription<Duration>? _positionSub;
  StreamSubscription<void>? _becomingNoisySub;
  StreamSubscription<AudioInterruptionEvent>? _interruptionSub;

  static final Map<String, String> _fileCache = <String, String>{};
  static final Map<String, Future<String?>> _inFlightDownloads =
      <String, Future<String?>>{};
  static final Map<String, String> _cachedJingleFiles = <String, String>{};
  static final Map<String, String> _cachedChimeFiles = <String, String>{};

  static bool get _isTestEnv => Platform.environment.containsKey('FLUTTER_TEST');

  bool get hasActiveAudio => _hasActiveTurnAudio && _player != null;

  bool get isInBackground {
    if (_isTestEnv) return false;
    final state = WidgetsBinding.instance.lifecycleState;
    return state != null && state != AppLifecycleState.resumed;
  }

  bool isUrlCached(String url) {
    if (_isTestEnv) return true;
    final path = _fileCache[url];
    return path != null && File(path).existsSync();
  }

  void unlockAudio() {
    if (_isTestEnv) return;
    unawaited(_ensureAudioSessionConfigured());
  }

  void startKeepAlive() {
    if (_isTestEnv) return;
    unawaited(_ensureAudioSessionConfigured());
  }

  void stopKeepAlive() {}

  void updateMediaSession({
    required String title,
    required String subtitle,
    required bool isPlaying,
  }) {}

  Future<AudioPlayer> _ensurePlayer() async {
    await _ensureAudioSessionConfigured();
    return _player ??= AudioPlayer();
  }

  Future<void> _ensureAudioSessionConfigured() async {
    if (_audioSessionConfigured || _isTestEnv) return;
    _audioSessionConfigured = true;
    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.speech());
      _becomingNoisySub ??= session.becomingNoisyEventStream.listen((_) {
        onRemotePause?.call();
      });
      _interruptionSub ??= session.interruptionEventStream.listen((event) {
        if (event.begin) {
          switch (event.type) {
            case AudioInterruptionType.duck:
              unawaited(_player?.setVolume(0.3));
              break;
            case AudioInterruptionType.pause:
            case AudioInterruptionType.unknown:
              onRemotePause?.call();
              break;
          }
        } else {
          switch (event.type) {
            case AudioInterruptionType.duck:
              unawaited(_player?.setVolume(1.0));
              break;
            case AudioInterruptionType.pause:
              onRemotePlay?.call();
              break;
            case AudioInterruptionType.unknown:
              break;
          }
        }
      });
    } catch (e) {
      debugPrint('AudioSession configuration skipped: $e');
    }
  }

  static Future<Directory> _cacheDirectory() async {
    final dir = Directory(
      '${Directory.systemTemp.path}${Platform.pathSeparator}amathus_podcast_cache',
    );
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  static String _hashUrl(String input) {
    // 64-bit FNV-1a hash for compact deterministic cache filenames.
    var hash = 0xcbf29ce484222325;
    final bytes = utf8.encode(input);
    for (final b in bytes) {
      hash ^= b;
      hash = (hash * 0x100000001b3) & 0x7fffffffffffffff;
    }
    return hash.toRadixString(16).padLeft(16, '0');
  }

  Future<String?> _fetchCachedFile(String url) {
    if (_isTestEnv || url.isEmpty) {
      return Future<String?>.value(null);
    }
    final existing = _fileCache[url];
    if (existing != null && File(existing).existsSync()) {
      return Future<String?>.value(existing);
    }
    final inFlight = _inFlightDownloads[url];
    if (inFlight != null) {
      return inFlight;
    }

    final future = () async {
      for (var attempt = 0; attempt < 2; attempt++) {
        if (attempt > 0) {
          await Future<void>.delayed(const Duration(milliseconds: 350));
        }
        try {
          final response = await http
              .get(Uri.parse(url))
              .timeout(const Duration(seconds: 20));
          if (response.statusCode >= 200 &&
              response.statusCode < 300 &&
              response.bodyBytes.isNotEmpty) {
            final dir = await _cacheDirectory();
            final file = File(
              '${dir.path}${Platform.pathSeparator}turn_${_hashUrl(url)}.mp3',
            );
            await file.writeAsBytes(response.bodyBytes, flush: true);
            _fileCache[url] = file.path;
            return file.path;
          }
        } catch (e) {
          debugPrint('Podcast audio download attempt ${attempt + 1} failed: $e');
        }
      }
      return null;
    }();

    _inFlightDownloads[url] = future;
    future.whenComplete(() {
      _inFlightDownloads.remove(url);
    });
    return future;
  }

  Future<String> _ensureWavCacheFile(
    Map<String, String> cache,
    String key,
    String filename,
    Uint8List Function() buildBytes,
  ) async {
    final existing = cache[key];
    if (existing != null && File(existing).existsSync()) {
      return existing;
    }
    final dir = await _cacheDirectory();
    final file = File('${dir.path}${Platform.pathSeparator}$filename');
    if (!await file.exists()) {
      final bytes = buildBytes();
      await file.writeAsBytes(bytes, flush: true);
    }
    cache[key] = file.path;
    return file.path;
  }

  Future<void> playIntroJingle({
    double playbackRate = 1.0,
    String style = 'warm_podcast',
  }) async {
    if (_isTestEnv || style == 'none') return;
    final key = 'intro:$style';
    final path = await _ensureWavCacheFile(
      _cachedJingleFiles,
      key,
      'jingle_intro_$style.wav',
      () => PodcastJingleSynth.buildMusicJingleWavBytes(
        style: style,
        isIntro: true,
      ),
    );
    await _playJingleFile(path, timeoutMs: 2800);
  }

  Future<void> playOutroJingle({
    double playbackRate = 1.0,
    String style = 'warm_podcast',
  }) async {
    if (_isTestEnv || style == 'none') return;
    final key = 'outro:$style';
    final path = await _ensureWavCacheFile(
      _cachedJingleFiles,
      key,
      'jingle_outro_$style.wav',
      () => PodcastJingleSynth.buildMusicJingleWavBytes(
        style: style,
        isIntro: false,
      ),
    );
    await _playJingleFile(path, timeoutMs: 2800);
  }

  Future<void> playStoryChime({
    double playbackRate = 1.0,
    String style = 'soft_marimba',
  }) async {
    if (_isTestEnv || style == 'none') return;
    final path = await _ensureWavCacheFile(
      _cachedChimeFiles,
      style,
      'chime_$style.wav',
      () => PodcastJingleSynth.buildStoryChimeWavBytes(style: style),
    );
    await _playJingleFile(path, timeoutMs: 1200);
  }

  Future<void> _playJingleFile(
    String filePath, {
    int timeoutMs = 2600,
  }) async {
    _cancelSubscriptions();
    _hasActiveTurnAudio = false;
    final token = ++_activePlayToken;

    try {
      final player = await _ensurePlayer();
      if (token != _activePlayToken) return;

      await player.stop();
      await player.setFilePath(filePath);
      await player.setSpeed(1.0);
      if (token != _activePlayToken) return;

      final completer = Completer<void>();
      StreamSubscription<PlayerState>? sub;
      sub = player.playerStateStream.listen(
        (state) {
          if (token != _activePlayToken ||
              state.processingState == ProcessingState.completed) {
            if (!completer.isCompleted) completer.complete();
          }
        },
        onError: (_) {
          if (!completer.isCompleted) completer.complete();
        },
      );

      unawaited(player.play().catchError((_) {
        if (!completer.isCompleted) completer.complete();
      }));

      await completer.future.timeout(
        Duration(milliseconds: timeoutMs),
        onTimeout: () {},
      );
      await sub.cancel();
      if (token == _activePlayToken) {
        await player.stop();
      }
    } catch (e) {
      debugPrint('Podcast jingle playback skipped: $e');
    }
  }

  Future<void> playUrl(
    String url, {
    required double playbackRate,
    required String fallbackText,
    required String fallbackLang,
    required bool isHostA,
    double initialSeekFraction = 0.0,
  }) async {
    _cancelSubscriptions();
    _hasActiveTurnAudio = false;
    _playbackRate = playbackRate;
    final token = ++_activePlayToken;

    if (_isTestEnv) {
      _hasActiveTurnAudio = true;
      onPositionFractionChanged?.call(initialSeekFraction.clamp(0.0, 1.0));
      return;
    }

    String? cachedPath = _fileCache[url];
    if (cachedPath == null || !File(cachedPath).existsSync()) {
      onLoadingChanged?.call(true);
      cachedPath = await _fetchCachedFile(url);
      if (token != _activePlayToken) return;
    }

    try {
      final player = await _ensurePlayer();
      if (token != _activePlayToken) return;

      final session = await AudioSession.instance;
      await session.setActive(true);
      if (token != _activePlayToken) return;

      // Reset playWhenReady before loading the next audio source so seeking
      // and stream listeners attach before playback begins.
      await player.stop();
      if (token != _activePlayToken) return;

      Duration? duration;
      if (cachedPath != null) {
        duration = await player.setFilePath(cachedPath);
      } else {
        duration = await player.setUrl(url);
      }
      if (token != _activePlayToken) return;

      await player.setSpeed(_playbackRate);
      if (token != _activePlayToken) return;

      final clampedSeek = initialSeekFraction.clamp(0.0, 0.98);
      if (clampedSeek > 0.005 &&
          duration != null &&
          duration.inMilliseconds > 0) {
        await player.seek(
          Duration(
            milliseconds: (duration.inMilliseconds * clampedSeek).round(),
          ),
        );
        if (token != _activePlayToken) return;
        onPositionFractionChanged?.call(clampedSeek);
      }

      _hasActiveTurnAudio = true;
      var completedEmitted = false;

      _positionSub = player.positionStream.listen((pos) {
        if (token != _activePlayToken || !_hasActiveTurnAudio) return;
        final totalMs = player.duration?.inMilliseconds ??
            duration?.inMilliseconds ??
            0;
        if (totalMs > 0) {
          onLoadingChanged?.call(false);
          onPositionFractionChanged?.call(
            (pos.inMilliseconds / totalMs).clamp(0.0, 1.0),
          );
        }
      });

      _playerStateSub = player.playerStateStream.listen(
        (state) {
          if (token != _activePlayToken || !_hasActiveTurnAudio) return;
          if (state.processingState == ProcessingState.buffering ||
              state.processingState == ProcessingState.loading) {
            onLoadingChanged?.call(true);
          } else if (state.processingState == ProcessingState.ready) {
            onLoadingChanged?.call(false);
          } else if (state.processingState == ProcessingState.completed &&
              !completedEmitted) {
            completedEmitted = true;
            onLoadingChanged?.call(false);
            onPositionFractionChanged?.call(1.0);
            onEnded?.call();
          }
        },
        onError: (Object error, StackTrace stackTrace) {
          debugPrint('Podcast playback stream error: $error');
          if (token != _activePlayToken || !_hasActiveTurnAudio) return;
          onLoadingChanged?.call(false);
          onError?.call();
        },
      );

      onLoadingChanged?.call(false);
      // Do not await player.play() because just_audio resolves play() only
      // after playback pauses, stops, or reaches completion.
      unawaited(player.play().catchError((Object e) {
        debugPrint('Podcast play() failed: $e');
        if (token == _activePlayToken && _hasActiveTurnAudio) {
          onLoadingChanged?.call(false);
          onError?.call();
        }
      }));
    } catch (e) {
      debugPrint('Failed to start podcast audio playback: $e');
      if (token != _activePlayToken) return;
      _hasActiveTurnAudio = false;
      onLoadingChanged?.call(false);
      onError?.call();
    }
  }

  void seekWithinTurn(double fraction) {
    final clamped = fraction.clamp(0.0, 0.98);
    onPositionFractionChanged?.call(clamped);
    final player = _player;
    if (_isTestEnv || player == null || !_hasActiveTurnAudio) return;
    final totalMs = player.duration?.inMilliseconds ?? 0;
    if (totalMs > 0) {
      unawaited(
        player.seek(Duration(milliseconds: (totalMs * clamped).round())),
      );
    }
  }

  Future<void> prefetchUrl(String url) async {
    if (_isTestEnv || url.isEmpty) return;
    await _fetchCachedFile(url);
  }

  void pause() {
    if (!_hasActiveTurnAudio) {
      _activePlayToken++;
    }
    onLoadingChanged?.call(false);
    if (_isTestEnv) return;
    unawaited(_player?.pause());
  }

  Future<bool> resume() async {
    if (_isTestEnv) return _hasActiveTurnAudio;
    final player = _player;
    if (player != null &&
        _hasActiveTurnAudio &&
        player.processingState != ProcessingState.completed) {
      try {
        final session = await AudioSession.instance;
        await session.setActive(true);
        await player.setSpeed(_playbackRate);
        onLoadingChanged?.call(false);
        unawaited(player.play());
        return true;
      } catch (e) {
        debugPrint('Podcast resume failed: $e');
        return false;
      }
    }
    return false;
  }

  void setPlaybackRate(double rate) {
    _playbackRate = rate;
    if (_isTestEnv) return;
    if (_player != null && _hasActiveTurnAudio) {
      unawaited(_player!.setSpeed(rate));
    }
  }

  void _cancelSubscriptions() {
    _playerStateSub?.cancel();
    _playerStateSub = null;
    _positionSub?.cancel();
    _positionSub = null;
  }

  void stop() {
    _activePlayToken++;
    _hasActiveTurnAudio = false;
    onLoadingChanged?.call(false);
    _cancelSubscriptions();
    if (_isTestEnv) return;
    unawaited(_player?.stop());
  }

  void dispose() {
    stop();
    _becomingNoisySub?.cancel();
    _becomingNoisySub = null;
    _interruptionSub?.cancel();
    _interruptionSub = null;
    if (!_isTestEnv) {
      unawaited(_player?.dispose());
      _player = null;
    }
  }
}
