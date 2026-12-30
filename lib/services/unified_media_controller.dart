import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';

import 'gocar_audio_handler.dart';

/// Identifies which GoCar playback source currently owns the Home Launcher
/// center media player dock.
enum ActiveMediaSource {
  radio,
  localVideo,
  browser,
}

extension ActiveMediaSourceX on ActiveMediaSource {
  String get badgeLabel {
    switch (this) {
      case ActiveMediaSource.radio:
        return 'วิทยุ';
      case ActiveMediaSource.localVideo:
        return 'วิดีโอ';
      case ActiveMediaSource.browser:
        return 'เว็บ';
    }
  }
}

class UnifiedMediaState {
  const UnifiedMediaState({
    required this.source,
    required this.title,
    required this.subtitle,
    required this.isPlaying,
  });

  final ActiveMediaSource source;
  final String title;
  final String subtitle;
  final bool isPlaying;

  UnifiedMediaState copyWith({
    ActiveMediaSource? source,
    String? title,
    String? subtitle,
    bool? isPlaying,
  }) {
    return UnifiedMediaState(
      source: source ?? this.source,
      title: title ?? this.title,
      subtitle: subtitle ?? this.subtitle,
      isPlaying: isPlaying ?? this.isPlaying,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is UnifiedMediaState &&
        other.source == source &&
        other.title == title &&
        other.subtitle == subtitle &&
        other.isPlaying == isPlaying;
  }

  @override
  int get hashCode => Object.hash(source, title, subtitle, isPlaying);
}

class MediaSourceActions {
  const MediaSourceActions({
    required this.togglePlayPause,
    required this.skipNext,
    required this.skipPrevious,
  });

  final Future<void> Function() togglePlayPause;
  final Future<void> Function() skipNext;
  final Future<void> Function() skipPrevious;
}

/// Unified media hub connecting **GoCar Radio**, **Local Device Videos**, and
/// **Browser Web Media (YouTube / YT Music / Spotify / HTML5)** to the Home
/// Launcher's center player controls (Previous, Play/Pause, Next).
class UnifiedMediaController {
  UnifiedMediaController({GoCarAudioHandler? audioHandler})
      : _audioHandler = audioHandler {
    if (audioHandler != null) {
      _attachRadioHandler(audioHandler);
    }
  }

  final GoCarAudioHandler? _audioHandler;

  final ValueNotifier<UnifiedMediaState> state =
      ValueNotifier<UnifiedMediaState>(
    const UnifiedMediaState(
      source: ActiveMediaSource.radio,
      title: 'GoCar Radio',
      subtitle: 'แตะเพื่อเลือกสถานี',
      isPlaying: false,
    ),
  );

  StreamSubscription<MediaItem?>? _radioItemSub;
  StreamSubscription<PlaybackState>? _radioStateSub;

  MediaItem? _lastRadioItem;
  bool _lastRadioPlaying = false;

  MediaSourceActions? _localVideoActions;
  MediaSourceActions? _browserActions;

  void _attachRadioHandler(GoCarAudioHandler handler) {
    _radioItemSub = handler.mediaItem.listen((MediaItem? item) {
      _lastRadioItem = item;
      if (state.value.source == ActiveMediaSource.radio && item != null) {
        state.value = state.value.copyWith(
          title: item.title,
          subtitle: item.artist ?? 'GoCar Radio',
        );
      }
    });

    _radioStateSub = handler.playbackState.listen((PlaybackState pb) {
      final bool wasPlaying = _lastRadioPlaying;
      _lastRadioPlaying = pb.playing;
      if (pb.playing) {
        // Radio just started playing -> take over center media dock!
        state.value = UnifiedMediaState(
          source: ActiveMediaSource.radio,
          title: _lastRadioItem?.title ?? 'GoCar Radio',
          subtitle: _lastRadioItem?.artist ?? 'วิทยุออนไลน์',
          isPlaying: true,
        );
      } else if (state.value.source == ActiveMediaSource.radio && wasPlaying) {
        state.value = state.value.copyWith(isPlaying: false);
      }
    });
  }

  void registerLocalVideoActions(MediaSourceActions actions) {
    _localVideoActions = actions;
  }

  void registerBrowserActions(MediaSourceActions actions) {
    _browserActions = actions;
  }

  /// Updates state from the Local Video tab (`ParkedMediaScreen`).
  void reportLocalVideoState({
    required String title,
    required String subtitle,
    required bool isPlaying,
    bool activate = false,
  }) {
    if (isPlaying ||
        activate ||
        state.value.source == ActiveMediaSource.localVideo) {
      state.value = UnifiedMediaState(
        source: ActiveMediaSource.localVideo,
        title: title.trim().isNotEmpty ? title.trim() : 'วิดีโอในเครื่อง',
        subtitle: subtitle.trim().isNotEmpty ? subtitle.trim() : 'วิดีโอในเครื่อง',
        isPlaying: isPlaying,
      );
    }
  }

  /// Updates state from the Browser tab (`CarBrowserScreen` / YouTube / Web media).
  void reportBrowserMediaState({
    required String title,
    required String subtitle,
    required bool isPlaying,
    bool activate = false,
  }) {
    if (isPlaying ||
        activate ||
        state.value.source == ActiveMediaSource.browser) {
      state.value = UnifiedMediaState(
        source: ActiveMediaSource.browser,
        title: title.trim().isNotEmpty ? title.trim() : 'Browser Media',
        subtitle: subtitle.trim().isNotEmpty ? subtitle.trim() : 'Browser',
        isPlaying: isPlaying,
      );
    }
  }

  /// Dispatches Play/Pause to whichever media source is currently active.
  Future<void> togglePlayPause() async {
    switch (state.value.source) {
      case ActiveMediaSource.localVideo:
        if (_localVideoActions != null) {
          await _localVideoActions!.togglePlayPause();
          return;
        }
      case ActiveMediaSource.browser:
        if (_browserActions != null) {
          await _browserActions!.togglePlayPause();
          return;
        }
      case ActiveMediaSource.radio:
        break;
    }

    final GoCarAudioHandler? radio = _audioHandler;
    if (radio != null) {
      if (state.value.isPlaying) {
        await radio.pause();
      } else {
        await radio.play();
      }
    }
  }

  /// Dispatches Skip Next (`>|`) to whichever media source is currently active.
  Future<void> skipNext() async {
    switch (state.value.source) {
      case ActiveMediaSource.localVideo:
        if (_localVideoActions != null) {
          await _localVideoActions!.skipNext();
          return;
        }
      case ActiveMediaSource.browser:
        if (_browserActions != null) {
          await _browserActions!.skipNext();
          return;
        }
      case ActiveMediaSource.radio:
        break;
    }
    await _audioHandler?.skipToNext();
  }

  /// Dispatches Skip Previous (`|<`) to whichever media source is currently active.
  Future<void> skipPrevious() async {
    switch (state.value.source) {
      case ActiveMediaSource.localVideo:
        if (_localVideoActions != null) {
          await _localVideoActions!.skipPrevious();
          return;
        }
      case ActiveMediaSource.browser:
        if (_browserActions != null) {
          await _browserActions!.skipPrevious();
          return;
        }
      case ActiveMediaSource.radio:
        break;
    }
    await _audioHandler?.skipToPrevious();
  }

  void dispose() {
    _radioItemSub?.cancel();
    _radioStateSub?.cancel();
    state.dispose();
  }
}
