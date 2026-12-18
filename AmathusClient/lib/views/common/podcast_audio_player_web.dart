// ignore_for_file: avoid_web_libraries_in_flutter, deprecated_member_use
import 'dart:async';
import 'dart:html' as html;
import 'dart:js' as js;
import 'package:amathus/views/common/podcast_jingle_synth.dart';
import 'package:flutter/foundation.dart';

class PodcastAudioPlayer {
  VoidCallback? onEnded;
  VoidCallback? onError;
  ValueChanged<double>? onPositionFractionChanged;
  ValueChanged<bool>? onLoadingChanged;
  VoidCallback? onRemotePlay;
  VoidCallback? onRemotePause;
  VoidCallback? onRemoteNext;
  VoidCallback? onRemotePrevious;

  html.AudioElement? _sharedAudio;
  html.AudioElement? _keepAliveAudio;
  Object? _wakeLockSentinel;
  bool _keepAliveActive = false;
  bool _mediaSessionHandlersRegistered = false;
  bool _isAudioUnlocked = false;
  bool _hasActiveTurnAudio = false;
  int _activePlayToken = 0;
  StreamSubscription<html.Event>? _endedSub;
  StreamSubscription<html.Event>? _errorSub;
  StreamSubscription<html.Event>? _timeUpdateSub;
  StreamSubscription<html.Event>? _playingSub;
  StreamSubscription<html.Event>? _waitingSub;
  StreamSubscription<html.Event>? _visibilitySub;
  Timer? _progressTimer;
  double _playbackRate = 1.0;

  static final Map<String, String> _cachedJingleUris = <String, String>{};
  static final Map<String, String> _cachedChimeUris = <String, String>{};
  static final Map<String, String> _blobUrlCache = <String, String>{};
  static final Map<String, Future<String?>> _inFlightBlobDownloads =
      <String, Future<String?>>{};
  static String? _silentWavDataUri;
  static String? _keepAliveWavDataUri;

  bool get hasActiveAudio => _hasActiveTurnAudio && _sharedAudio != null;

  bool get isInBackground => html.document.hidden == true;

  bool isUrlCached(String url) => _blobUrlCache.containsKey(url);

  void unlockAudio() {
    _unlockAudioSynchronously();
    startKeepAlive();
  }

  html.AudioElement _ensureAudioElement() {
    final el = _sharedAudio ??= (html.AudioElement()..preload = 'auto');
    el.setAttribute('playsinline', 'true');
    el.setAttribute('webkit-playsinline', 'true');
    return el;
  }

  html.AudioElement _ensureKeepAliveAudioElement() {
    if (_keepAliveAudio != null) return _keepAliveAudio!;
    final uri = _keepAliveWavDataUri ??= _encodeSamplesToWavDataUri(
      Float64List(22050), // 1.0s silent WAV
      22050,
    );
    final el = html.AudioElement()
      ..src = uri
      ..loop = true
      ..volume = 0.01
      ..preload = 'auto';
    el.setAttribute('playsinline', 'true');
    el.setAttribute('webkit-playsinline', 'true');
    _keepAliveAudio = el;
    return el;
  }

  void startKeepAlive() {
    _keepAliveActive = true;
    try {
      final keepAlive = _ensureKeepAliveAudioElement();
      if (keepAlive.paused) {
        keepAlive.play();
      }
    } catch (_) {}
    _requestWakeLock();
    _ensureVisibilityListener();
    _registerMediaSessionHandlers();
  }

  void stopKeepAlive() {
    _keepAliveActive = false;
    try {
      _keepAliveAudio?.pause();
    } catch (_) {}
    _releaseWakeLock();
  }

  void _ensureVisibilityListener() {
    if (_visibilitySub != null) return;
    _visibilitySub = html.document.onVisibilityChange.listen((_) {
      if (!_keepAliveActive) return;
      if (html.document.hidden == false) {
        _requestWakeLock();
      }
      try {
        final keepAlive = _keepAliveAudio;
        if (keepAlive != null && keepAlive.paused) {
          keepAlive.play();
        }
      } catch (_) {}
      try {
        final element = _sharedAudio;
        if (element != null &&
            _hasActiveTurnAudio &&
            element.paused &&
            element.ended != true) {
          element.playbackRate = _playbackRate;
          element.play();
        }
      } catch (_) {}
    });
  }

  void _requestWakeLock() {
    try {
      final nav = js.JsObject.fromBrowserObject(html.window.navigator);
      if (!nav.hasProperty('wakeLock')) return;
      final wakeLock = nav['wakeLock'];
      if (wakeLock is js.JsObject) {
        final promise = wakeLock.callMethod('request', <Object>['screen']);
        if (promise is js.JsObject) {
          promise.callMethod('then', <Object>[
            (Object? sentinel) {
              _wakeLockSentinel = sentinel;
            },
            (Object? _) {},
          ]);
        }
      }
    } catch (_) {}
  }

  void _releaseWakeLock() {
    final sentinel = _wakeLockSentinel;
    _wakeLockSentinel = null;
    if (sentinel is js.JsObject) {
      try {
        sentinel.callMethod('release', const <Object>[]);
      } catch (_) {}
    }
  }

  void _registerMediaSessionHandlers() {
    if (_mediaSessionHandlersRegistered) return;
    try {
      final nav = js.JsObject.fromBrowserObject(html.window.navigator);
      if (!nav.hasProperty('mediaSession')) return;
      final mediaSession = nav['mediaSession'];
      if (mediaSession is! js.JsObject) return;
      _mediaSessionHandlersRegistered = true;

      void setHandler(String action, VoidCallback callback) {
        try {
          mediaSession.callMethod(
            'setActionHandler',
            <Object>[
              action,
              ([Object? _]) => callback(),
            ],
          );
        } catch (_) {}
      }

      setHandler('play', () => onRemotePlay?.call());
      setHandler('pause', () => onRemotePause?.call());
      setHandler('previoustrack', () => onRemotePrevious?.call());
      setHandler('nexttrack', () => onRemoteNext?.call());
      setHandler('seekbackward', () => onRemotePrevious?.call());
      setHandler('seekforward', () => onRemoteNext?.call());
    } catch (_) {}
  }

  void updateMediaSession({
    required String title,
    required String subtitle,
    required bool isPlaying,
  }) {
    _registerMediaSessionHandlers();
    try {
      final nav = js.JsObject.fromBrowserObject(html.window.navigator);
      if (!nav.hasProperty('mediaSession')) return;
      final mediaSession = nav['mediaSession'];
      if (mediaSession is! js.JsObject) return;

      mediaSession['playbackState'] = isPlaying ? 'playing' : 'paused';

      if (js.context.hasProperty('MediaMetadata')) {
        final metadataCtor = js.context['MediaMetadata'];
        if (metadataCtor is js.JsFunction) {
          final metadata = js.JsObject(
            metadataCtor,
            <Object>[
              js.JsObject.jsify(<String, Object>{
                'title': title,
                'artist': subtitle,
                'album': 'Cyprus Bicommunal News',
              }),
            ],
          );
          mediaSession['metadata'] = metadata;
        }
      }
    } catch (_) {}
  }

  void _unlockAudioSynchronously() {
    if (_isAudioUnlocked) return;
    _isAudioUnlocked = true;
    final element = _ensureAudioElement();
    final silentUri = _silentWavDataUri ??= _encodeSamplesToWavDataUri(
      Float64List(400),
      22050,
    );
    try {
      element.src = silentUri;
      element.play();
    } catch (_) {}
  }

  Future<String?> _fetchBlobUrl(String url) {
    final cached = _blobUrlCache[url];
    if (cached != null) {
      return Future<String?>.value(cached);
    }
    final inFlight = _inFlightBlobDownloads[url];
    if (inFlight != null) {
      return inFlight;
    }

    final future = () async {
      for (var attempt = 0; attempt < 2; attempt++) {
        if (attempt > 0) {
          await Future<void>.delayed(const Duration(milliseconds: 350));
        }
        try {
          final completer = Completer<html.Blob?>();
          final req = html.HttpRequest()
            ..open('GET', url, async: true)
            ..responseType = 'blob'
            ..timeout = 15000;
          req.onLoad.listen((_) {
            if (!completer.isCompleted) {
              if (req.status != null && req.status! >= 200 && req.status! < 300) {
                completer.complete(req.response as html.Blob?);
              } else {
                completer.complete(null);
              }
            }
          });
          req.onError.listen((_) {
            if (!completer.isCompleted) completer.complete(null);
          });
          req.onTimeout.listen((_) {
            if (!completer.isCompleted) completer.complete(null);
          });
          req.send();

          final blob = await completer.future;
          if (blob != null && blob.size > 0) {
            final objectUrl = html.Url.createObjectUrlFromBlob(blob);
            _blobUrlCache[url] = objectUrl;
            return objectUrl;
          }
        } catch (_) {}
      }
      return null;
    }();

    _inFlightBlobDownloads[url] = future;
    future.whenComplete(() {
      _inFlightBlobDownloads.remove(url);
    });
    return future;
  }

  Future<void> playIntroJingle({
    double playbackRate = 1.0,
    String style = 'warm_podcast',
  }) async {
    if (style == 'none') return;
    final key = 'intro:$style';
    final uri = _cachedJingleUris[key] ??= _buildMusicJingleDataUri(
      style: style,
      isIntro: true,
    );
    await _playJingleDataUri(uri, timeoutMs: 2800);
  }

  Future<void> playOutroJingle({
    double playbackRate = 1.0,
    String style = 'warm_podcast',
  }) async {
    if (style == 'none') return;
    final key = 'outro:$style';
    final uri = _cachedJingleUris[key] ??= _buildMusicJingleDataUri(
      style: style,
      isIntro: false,
    );
    await _playJingleDataUri(uri, timeoutMs: 2800);
  }

  Future<void> playStoryChime({
    double playbackRate = 1.0,
    String style = 'soft_marimba',
  }) async {
    if (style == 'none') return;
    final uri = _cachedChimeUris[style] ??= _buildStoryChimeDataUri(
      style: style,
    );
    await _playJingleDataUri(uri, timeoutMs: 1200);
  }

  Future<void> _playJingleDataUri(
    String dataUri, {
    int timeoutMs = 2600,
  }) async {
    _cancelSubscriptions();
    _hasActiveTurnAudio = false;
    _isAudioUnlocked = true;
    final token = ++_activePlayToken;
    final completer = Completer<void>();
    final element = _ensureAudioElement();
    element.pause();
    element.src = dataUri;
    element.playbackRate = 1.0;
    element.defaultPlaybackRate = 1.0;

    StreamSubscription<html.Event>? endSub;
    StreamSubscription<html.Event>? errSub;

    void finish() {
      endSub?.cancel();
      errSub?.cancel();
      if (!completer.isCompleted) {
        completer.complete();
      }
    }

    endSub = element.onEnded.listen((_) => finish());
    errSub = element.onError.listen((_) => finish());

    try {
      await element.play();
    } catch (_) {
      finish();
    }

    if (token != _activePlayToken) {
      finish();
      return;
    }

    await completer.future.timeout(
      Duration(milliseconds: timeoutMs),
      onTimeout: () {},
    );
    endSub.cancel();
    errSub.cancel();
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
    final element = _ensureAudioElement();

    // If not already cached in memory, signal loading state while downloading
    String? resolvedSrc = _blobUrlCache[url];
    if (resolvedSrc == null) {
      if (!_isAudioUnlocked) {
        _unlockAudioSynchronously();
      }
      onLoadingChanged?.call(true);
      resolvedSrc = await _fetchBlobUrl(url);
      if (token != _activePlayToken) {
        return;
      }
    }

    if (resolvedSrc == null && html.window.navigator.onLine == false) {
      onLoadingChanged?.call(false);
      await _playSpeechSynthesisFallback(
        token: token,
        text: fallbackText,
        lang: fallbackLang,
        isHostA: isHostA,
      );
      return;
    }

    final effectiveSrc = resolvedSrc ?? url;
    _hasActiveTurnAudio = true;
    final clampedSeek = initialSeekFraction.clamp(0.0, 0.98);
    element.src = effectiveSrc;
    element.playbackRate = _playbackRate;
    element.defaultPlaybackRate = _playbackRate;

    // Only await metadata before play() when seeking into the middle of a turn.
    // On normal turn transitions (clampedSeek == 0), calling play() immediately
    // without an async gap preserves mobile background audio sessions!
    if (clampedSeek > 0.005) {
      element.load();
      if (element.readyState < 1) {
        try {
          await Future.any([
            element.onLoadedMetadata.first,
            element.onError.first,
            Future<void>.delayed(const Duration(milliseconds: 2500)),
          ]);
        } catch (_) {}
        if (token != _activePlayToken) {
          return;
        }
      }
      final dur = element.duration;
      if (dur.isFinite && dur > 0) {
        try {
          element.currentTime = dur * clampedSeek;
        } catch (_) {}
      }
      onPositionFractionChanged?.call(clampedSeek);
    }

    void emitProgress() {
      if (token != _activePlayToken || !_hasActiveTurnAudio) return;
      final dur = element.duration;
      final cur = element.currentTime;
      if (dur.isFinite && dur > 0) {
        onLoadingChanged?.call(false);
        onPositionFractionChanged?.call((cur / dur).clamp(0.0, 1.0));
      }
    }

    _playingSub = element.onPlaying.listen((_) {
      if (token != _activePlayToken) return;
      onLoadingChanged?.call(false);
    });

    _waitingSub = element.onWaiting.listen((_) {
      if (token != _activePlayToken) return;
      onLoadingChanged?.call(true);
    });

    _timeUpdateSub = element.onTimeUpdate.listen((_) => emitProgress());

    _progressTimer = Timer.periodic(
      const Duration(milliseconds: 250),
      (_) {
        if (!element.paused && element.ended != true) {
          emitProgress();
        }
      },
    );

    _endedSub = element.onEnded.listen((_) {
      if (token != _activePlayToken || !_hasActiveTurnAudio) return;
      onLoadingChanged?.call(false);
      onPositionFractionChanged?.call(1.0);
      onEnded?.call();
    });

    _errorSub = element.onError.listen((_) {
      if (token != _activePlayToken || !_hasActiveTurnAudio) return;
      onLoadingChanged?.call(false);
      if (html.window.navigator.onLine == false &&
          fallbackText.trim().isNotEmpty) {
        _hasActiveTurnAudio = false;
        _playSpeechSynthesisFallback(
          token: token,
          text: fallbackText,
          lang: fallbackLang,
          isHostA: isHostA,
        );
      } else {
        onEnded?.call();
      }
    });

    try {
      await element.play();
      if (token == _activePlayToken) {
        element.playbackRate = _playbackRate;
        onLoadingChanged?.call(false);
      }
    } catch (_) {
      if (token != _activePlayToken) return;
      // Retry once after a short delay in case a previous pause()/load() caused an AbortError
      await Future<void>.delayed(const Duration(milliseconds: 140));
      if (token != _activePlayToken) return;
      try {
        await element.play();
        if (token == _activePlayToken) {
          element.playbackRate = _playbackRate;
          onLoadingChanged?.call(false);
        }
      } catch (_) {
        if (token != _activePlayToken) return;
        onLoadingChanged?.call(false);
        if (html.window.navigator.onLine == false &&
            fallbackText.trim().isNotEmpty) {
          _hasActiveTurnAudio = false;
          await _playSpeechSynthesisFallback(
            token: token,
            text: fallbackText,
            lang: fallbackLang,
            isHostA: isHostA,
          );
        } else {
          onError?.call();
        }
      }
    }
  }

  Future<void> _playSpeechSynthesisFallback({
    required int token,
    required String text,
    required String lang,
    required bool isHostA,
  }) async {
    final synth = html.window.speechSynthesis;
    if (synth == null || text.trim().isEmpty) {
      onError?.call();
      return;
    }
    try {
      synth.cancel();
      final utterance = html.SpeechSynthesisUtterance(text);
      utterance.lang = lang == 'tr'
          ? 'tr-TR'
          : (lang == 'el' ? 'el-GR' : 'en-US');
      utterance.rate = _playbackRate.clamp(0.75, 2.0);
      utterance.pitch = isHostA ? 1.06 : 0.94;

      final completer = Completer<void>();
      utterance.addEventListener('end', (_) {
        if (!completer.isCompleted) completer.complete();
      });
      utterance.addEventListener('error', (_) {
        if (!completer.isCompleted) completer.complete();
      });
      synth.speak(utterance);
      await completer.future.timeout(
        const Duration(seconds: 25),
        onTimeout: () {},
      );
      if (token == _activePlayToken) {
        onPositionFractionChanged?.call(1.0);
        onEnded?.call();
      }
    } catch (_) {
      if (token == _activePlayToken) {
        onError?.call();
      }
    }
  }

  void seekWithinTurn(double fraction) {
    final element = _sharedAudio;
    if (element == null || !_hasActiveTurnAudio) return;
    final clamped = fraction.clamp(0.0, 0.98);
    onPositionFractionChanged?.call(clamped);
    final dur = element.duration;
    if (element.readyState >= 1 && dur.isFinite && dur > 0) {
      try {
        element.currentTime = dur * clamped;
      } catch (_) {}
    } else {
      element.onLoadedMetadata.first.then((_) {
        if (!_hasActiveTurnAudio) return;
        final loadedDur = element.duration;
        if (loadedDur.isFinite && loadedDur > 0) {
          try {
            element.currentTime = loadedDur * clamped;
          } catch (_) {}
        }
      });
    }
  }

  Future<void> prefetchUrl(String url) async {
    if (url.isEmpty) return;
    await _fetchBlobUrl(url);
  }

  void pause() {
    // Only invalidate _activePlayToken if no active turn audio is attached yet
    // (e.g., during intro jingle or initial download). Keeping _activePlayToken
    // intact when _hasActiveTurnAudio is true ensures _timeUpdateSub and
    // _endedSub continue working when resume() is called!
    if (!_hasActiveTurnAudio) {
      _activePlayToken++;
    }
    stopKeepAlive();
    onLoadingChanged?.call(false);
    _sharedAudio?.pause();
    try {
      html.window.speechSynthesis?.cancel();
    } catch (_) {}
  }

  Future<bool> resume() async {
    final element = _sharedAudio;
    if (element != null && _hasActiveTurnAudio && element.ended != true) {
      try {
        startKeepAlive();
        element.playbackRate = _playbackRate;
        await element.play();
        onLoadingChanged?.call(false);
        return true;
      } catch (_) {
        return false;
      }
    }
    return false;
  }

  void setPlaybackRate(double rate) {
    _playbackRate = rate;
    if (_sharedAudio != null && _hasActiveTurnAudio) {
      _sharedAudio!.playbackRate = rate;
      _sharedAudio!.defaultPlaybackRate = rate;
    }
  }

  void _cancelSubscriptions() {
    _progressTimer?.cancel();
    _progressTimer = null;
    _endedSub?.cancel();
    _endedSub = null;
    _errorSub?.cancel();
    _errorSub = null;
    _timeUpdateSub?.cancel();
    _timeUpdateSub = null;
    _playingSub?.cancel();
    _playingSub = null;
    _waitingSub?.cancel();
    _waitingSub = null;
  }

  void stop() {
    _activePlayToken++;
    _hasActiveTurnAudio = false;
    onLoadingChanged?.call(false);
    _cancelSubscriptions();
    if (_sharedAudio != null) {
      try {
        _sharedAudio!.pause();
      } catch (_) {}
    }
    try {
      html.window.speechSynthesis?.cancel();
    } catch (_) {}
  }

  void dispose() {
    stopKeepAlive();
    stop();
  }

  static String _buildMusicJingleDataUri({
    required String style,
    required bool isIntro,
  }) =>
      PodcastJingleSynth.buildMusicJingleDataUri(
        style: style,
        isIntro: isIntro,
      );

  static String _buildStoryChimeDataUri({required String style}) =>
      PodcastJingleSynth.buildStoryChimeDataUri(style: style);

  static String _encodeSamplesToWavDataUri(
    Float64List samples,
    int sampleRate,
  ) =>
      PodcastJingleSynth.wavBytesToDataUri(
        PodcastJingleSynth.encodeSamplesToWavBytes(samples, sampleRate),
      );
}
