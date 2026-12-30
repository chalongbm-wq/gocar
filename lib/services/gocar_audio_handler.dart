import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:just_audio/just_audio.dart';
import 'package:rxdart/rxdart.dart';

import '../models/media_catalog.dart';
import 'radio_repository.dart';
import 'user_media_store.dart';

/// Combines playback position, buffered position, and total duration for UI.
class PositionData {
  const PositionData({
    required this.position,
    required this.bufferedPosition,
    required this.duration,
  });

  final Duration position;
  final Duration bufferedPosition;
  final Duration duration;
}

/// Core background audio handler powering:
/// 1. Phone app playback + Lock Screen / Notification controls
/// 2. Android Auto (`MediaBrowserServiceCompat` via `audio_service`)
/// 3. Apple CarPlay (`MPNowPlayingInfoCenter` + `CarPlaySceneDelegate` bridge)
class GoCarAudioHandler extends BaseAudioHandler
    with QueueHandler, SeekHandler {
  GoCarAudioHandler({
    required this.userStore,
    required this.radioRepository,
  }) {
    _init();
  }

  final UserMediaStore userStore;
  final RadioDataSource radioRepository;
  final AudioPlayer _player = AudioPlayer();

  int _currentQueueIndex = -1;
  bool _resumeAfterInterruption = false;
  bool _audioSessionConfigured = false;

  /// Stream of live playback position data for the Flutter UI slider.
  Stream<PositionData> get positionDataStream =>
      Rx.combineLatest3<Duration, Duration, Duration?, PositionData>(
        _player.positionStream,
        _player.bufferedPositionStream,
        _player.durationStream,
        (Duration pos, Duration buffered, Duration? duration) => PositionData(
          position: pos,
          bufferedPosition: buffered,
          duration: duration ?? Duration.zero,
        ),
      );

  /// Ensures the shared OS audio session is configured for background media playback
  /// (iOS AVAudioSessionCategoryPlayback / Android USAGE_MEDIA) across Radio, Video, and Web.
  Future<void> ensurePlaybackAudioSession() => _ensureAudioSessionReady();

  Future<void> _ensureAudioSessionReady() async {
    final AudioSession session = await AudioSession.instance;
    if (!_audioSessionConfigured) {
      await session.configure(const AudioSessionConfiguration.music());
      _audioSessionConfigured = true;

      session.interruptionEventStream.listen((AudioInterruptionEvent event) {
        if (event.begin) {
          switch (event.type) {
            case AudioInterruptionType.duck:
              _player.setVolume(0.25);
            case AudioInterruptionType.pause:
            case AudioInterruptionType.unknown:
              _resumeAfterInterruption = _player.playing;
              pause();
          }
        } else {
          switch (event.type) {
            case AudioInterruptionType.duck:
              _player.setVolume(1.0);
            case AudioInterruptionType.pause:
              if (_resumeAfterInterruption) {
                _resumeAfterInterruption = false;
                play();
              }
            case AudioInterruptionType.unknown:
              _resumeAfterInterruption = false;
          }
        }
      });

      session.becomingNoisyEventStream.listen((_) {
        pause();
      });
    }
    await session.setActive(true);
  }

  Future<void> _init() async {
    // Do NOT grab AVAudioSession at startup so iOS WKWebView (YouTube) keeps
    // clean, unmuted audio until the user explicitly starts Radio/Podcast playback.
    final List<MediaItem> initialQueue = GoCarCatalog.liveRadioNotifier.value;
    queue.add(initialQueue);
    if (initialQueue.isNotEmpty) {
      mediaItem.add(initialQueue.first);
      playbackState.add(
        PlaybackState(
          controls: const <MediaControl>[
            MediaControl.skipToPrevious,
            MediaControl.play,
            MediaControl.skipToNext,
          ],
          systemActions: const <MediaAction>{
            MediaAction.play,
            MediaAction.pause,
            MediaAction.skipToNext,
            MediaAction.skipToPrevious,
          },
          androidCompactActionIndices: const <int>[0, 1, 2],
          processingState: AudioProcessingState.ready,
          playing: false,
          queueIndex: 0,
        ),
      );
    }

    _player.playbackEventStream.listen(_broadcastState);

    _player.processingStateStream.listen((ProcessingState state) {
      if (state == ProcessingState.completed) {
        skipToNext();
      }
    });

    _player.durationStream.listen((Duration? resolvedDuration) {
      final MediaItem? current = mediaItem.valueOrNull;
      if (current != null &&
          resolvedDuration != null &&
          current.extras?['isLive'] != true) {
        mediaItem.add(current.copyWith(duration: resolvedDuration));
      }
    });
  }

  /// Fetches fresh Thai radio stations from the public Radio Browser API
  /// and refreshes the shared catalog for Phone, Android Auto, and CarPlay.
  Future<int> refreshLiveStations() async {
    final List<MediaItem> stations =
        await radioRepository.fetchThaiStations(limit: 25);
    if (stations.isNotEmpty) {
      GoCarCatalog.updateLiveRadioStations(stations);
      if (mediaItem.valueOrNull == null) {
        queue.add(stations);
      }
    }
    return stations.length;
  }

  // ---------------------------------------------------------------------------
  // Android Auto Media Browser callbacks
  // ---------------------------------------------------------------------------

  @override
  Future<List<MediaItem>> getChildren(
    String parentMediaId, [
    Map<String, dynamic>? options,
  ]) async {
    return GoCarCatalog.getChildren(parentMediaId);
  }

  @override
  Future<MediaItem?> getMediaItem(String mediaId) async {
    return GoCarCatalog.findById(mediaId);
  }

  @override
  Future<List<MediaItem>> search(
    String query, [
    Map<String, dynamic>? extras,
  ]) async {
    final List<MediaItem> localMatches = GoCarCatalog.search(query);
    if (localMatches.isNotEmpty) {
      return localMatches;
    }
    return radioRepository.searchStations(query, limit: 10);
  }

  // ---------------------------------------------------------------------------
  // Playback & Queue controls (Phone, Android Auto, CarPlay, Steering Wheel)
  // ---------------------------------------------------------------------------

  @override
  Future<void> playFromMediaId(
    String mediaId, [
    Map<String, dynamic>? extras,
  ]) async {
    final MediaItem? target = GoCarCatalog.findById(mediaId);
    if (target == null) {
      return;
    }

    final List<MediaItem> categoryQueue =
        GoCarCatalog.getCategoryQueueForItem(mediaId);
    queue.add(categoryQueue);

    final int targetIndex =
        categoryQueue.indexWhere((MediaItem item) => item.id == mediaId);
    await _loadAndPlayIndex(targetIndex >= 0 ? targetIndex : 0);
  }

  /// Plays an arbitrary [MediaItem] (e.g., direct result from live radio search).
  Future<void> playMediaItemDirect(MediaItem item) async {
    final List<MediaItem> current = List<MediaItem>.from(queue.value);
    final int existingIndex =
        current.indexWhere((MediaItem element) => element.id == item.id);

    if (existingIndex >= 0) {
      await _loadAndPlayIndex(existingIndex);
      return;
    }

    current.insert(0, item);
    queue.add(current);
    await _loadAndPlayIndex(0);
  }

  @override
  Future<void> playFromSearch(
    String query, [
    Map<String, dynamic>? extras,
  ]) async {
    final List<MediaItem> results = await search(query, extras);
    if (results.isEmpty) {
      return;
    }
    queue.add(results);
    await _loadAndPlayIndex(0);
  }

  @override
  Future<void> skipToQueueItem(int index) async {
    final List<MediaItem> currentQueue = queue.value;
    if (index < 0 || index >= currentQueue.length) {
      return;
    }
    await _loadAndPlayIndex(index);
  }

  @override
  Future<void> play() async {
    if (_currentQueueIndex < 0 && queue.value.isNotEmpty) {
      await _loadAndPlayIndex(0);
      return;
    }
    await _ensureAudioSessionReady();
    await _player.play();
  }

  @override
  Future<void> pause() async {
    await _player.pause();
  }

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> skipToNext() async {
    final List<MediaItem> currentQueue = queue.value;
    if (currentQueue.isEmpty) {
      return;
    }
    final int nextIndex = (_currentQueueIndex + 1) % currentQueue.length;
    await _loadAndPlayIndex(nextIndex);
  }

  @override
  Future<void> skipToPrevious() async {
    final List<MediaItem> currentQueue = queue.value;
    if (currentQueue.isEmpty) {
      return;
    }
    if (_player.position > const Duration(seconds: 3) &&
        mediaItem.valueOrNull?.extras?['isLive'] != true) {
      await _player.seek(Duration.zero);
      return;
    }
    final int prevIndex =
        (_currentQueueIndex - 1 + currentQueue.length) % currentQueue.length;
    await _loadAndPlayIndex(prevIndex);
  }

  @override
  Future<void> fastForward() async {
    if (mediaItem.valueOrNull?.extras?['isLive'] == true) {
      return;
    }
    final Duration duration = _player.duration ?? Duration.zero;
    final Duration target = _player.position + const Duration(seconds: 10);
    await _player.seek(target > duration ? duration : target);
  }

  @override
  Future<void> rewind() async {
    if (mediaItem.valueOrNull?.extras?['isLive'] == true) {
      return;
    }
    final Duration target = _player.position - const Duration(seconds: 10);
    await _player.seek(target < Duration.zero ? Duration.zero : target);
  }

  @override
  Future<void> stop() async {
    await _player.stop();
    await super.stop();
  }

  Future<void> dispose() async {
    await _player.dispose();
  }

  Future<void> _loadAndPlayIndex(int index) async {
    final List<MediaItem> currentQueue = queue.value;
    if (index < 0 || index >= currentQueue.length) {
      return;
    }

    final MediaItem item = currentQueue[index];
    final String? url = item.extras?['url'] as String?;
    if (url == null || url.isEmpty) {
      return;
    }

    _currentQueueIndex = index;
    mediaItem.add(item);
    unawaited(userStore.recordPlayed(item));

    try {
      await _ensureAudioSessionReady();
      await _player.setAudioSource(AudioSource.uri(Uri.parse(url)));
      await _player.play();
    } catch (e) {
      playbackState.add(
        playbackState.value.copyWith(
          processingState: AudioProcessingState.error,
          errorMessage: 'ไม่สามารถเล่นเสียงได้: $e',
          playing: false,
        ),
      );
    }
  }

  void _broadcastState(PlaybackEvent event) {
    final bool playing = _player.playing;
    final bool isLive = mediaItem.valueOrNull?.extras?['isLive'] == true;

    playbackState.add(
      playbackState.value.copyWith(
        controls: <MediaControl>[
          MediaControl.skipToPrevious,
          if (!isLive) MediaControl.rewind,
          if (playing) MediaControl.pause else MediaControl.play,
          if (!isLive) MediaControl.fastForward,
          MediaControl.skipToNext,
        ],
        systemActions: <MediaAction>{
          if (!isLive) MediaAction.seek,
          if (!isLive) MediaAction.seekForward,
          if (!isLive) MediaAction.seekBackward,
          MediaAction.skipToNext,
          MediaAction.skipToPrevious,
        },
        androidCompactActionIndices: const <int>[0, 2, 4],
        processingState: const <ProcessingState, AudioProcessingState>{
          ProcessingState.idle: AudioProcessingState.idle,
          ProcessingState.loading: AudioProcessingState.loading,
          ProcessingState.buffering: AudioProcessingState.buffering,
          ProcessingState.ready: AudioProcessingState.ready,
          ProcessingState.completed: AudioProcessingState.completed,
        }[_player.processingState]!,
        playing: playing,
        updatePosition: _player.position,
        bufferedPosition: _player.bufferedPosition,
        speed: _player.speed,
        queueIndex: _currentQueueIndex >= 0 ? _currentQueueIndex : null,
      ),
    );
  }
}
