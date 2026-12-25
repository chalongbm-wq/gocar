import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../models/ev_station.dart';
import '../models/media_catalog.dart';
import 'gocar_audio_handler.dart';

/// Bridges the native iOS `CarPlaySceneDelegate.swift` with Flutter's
/// [GoCarAudioHandler], [GoCarCatalog], and nearby [EvStation] POIs.
class CarPlayBridge {
  CarPlayBridge(this._audioHandler);

  static const MethodChannel _channel = MethodChannel('com.gocar.app/carplay');

  final GoCarAudioHandler _audioHandler;
  final ValueNotifier<bool> isCarPlayConnected = ValueNotifier<bool>(false);

  List<EvStation> _latestEvStations = const <EvStation>[];
  StreamSubscription<MediaItem?>? _mediaItemSub;
  StreamSubscription<PlaybackState>? _playbackSub;

  void initialize() {
    _channel.setMethodCallHandler(_handleNativeCall);

    _mediaItemSub = _audioHandler.mediaItem.listen((MediaItem? item) {
      if (!isCarPlayConnected.value || item == null) {
        return;
      }
      _safeInvoke('onNowPlayingChanged', <String, dynamic>{
        'id': item.id,
        'title': item.title,
        'artist': item.artist ?? '',
        'playing': _audioHandler.playbackState.value.playing,
      });
    });

    _playbackSub = _audioHandler.playbackState.listen((PlaybackState state) {
      if (!isCarPlayConnected.value) {
        return;
      }
      _safeInvoke('onPlaybackStateChanged', <String, dynamic>{
        'playing': state.playing,
        'mediaId': _audioHandler.mediaItem.valueOrNull?.id,
      });
    });
  }

  /// Stores the latest EV stations so CarPlay POI targets can display them.
  void updateEvStations(List<EvStation> stations) {
    _latestEvStations = List<EvStation>.unmodifiable(stations);
    if (isCarPlayConnected.value) {
      _safeInvoke('onEvStationsUpdated', <String, dynamic>{
        'stations': _latestEvStations
            .map((EvStation s) => s.toCarPayload())
            .toList(growable: false),
      });
    }
  }

  /// Pushes updated catalog tabs (Live Radio / Favorites / Recents) to CarPlay.
  void notifyCatalogUpdated() {
    if (!isCarPlayConnected.value) {
      return;
    }
    _safeInvoke('onCatalogUpdated', <String, dynamic>{
      'categories': GoCarCatalog.toCarPlayPayload(),
    });
  }

  Future<dynamic> _handleNativeCall(MethodCall call) async {
    switch (call.method) {
      case 'getCatalog':
        return GoCarCatalog.toCarPlayPayload();

      case 'getEvStations':
        return _latestEvStations
            .map((EvStation s) => s.toCarPayload())
            .toList(growable: false);

      case 'playMediaId':
        final String? mediaId = call.arguments as String?;
        if (mediaId != null && mediaId.isNotEmpty) {
          await _audioHandler.playFromMediaId(mediaId);
        }
        return true;

      case 'togglePlayPause':
        if (_audioHandler.playbackState.value.playing) {
          await _audioHandler.pause();
        } else {
          await _audioHandler.play();
        }
        return true;

      case 'onCarPlayConnectionChanged':
        final bool connected = call.arguments == true;
        isCarPlayConnected.value = connected;
        return true;

      default:
        throw MissingPluginException('Method ${call.method} not implemented');
    }
  }

  Future<void> _safeInvoke(String method, Map<String, dynamic> arguments) async {
    try {
      await _channel.invokeMethod<void>(method, arguments);
    } on MissingPluginException {
      // Expected on non-CarPlay platforms (Android, Web, Desktop).
    } catch (_) {
      // Ignore transient errors while CarPlay disconnects.
    }
  }

  void dispose() {
    _mediaItemSub?.cancel();
    _playbackSub?.cancel();
    isCarPlayConnected.dispose();
  }
}
