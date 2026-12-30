import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:photo_manager/photo_manager.dart';
import 'package:video_player/video_player.dart';

import '../services/driving_state_service.dart';
import '../services/gocar_audio_handler.dart';
import '../services/unified_media_controller.dart';

/// Local Device Video Library + Viondo-style Driver / Passenger Video Player.
///
/// Pulls videos stored directly on the device (iOS Photos Library / Android Gallery)
/// using [PhotoManager], displays real thumbnails & durations, and plays local files
/// via [VideoPlayerController.file] while respecting GoCar's Driver/Passenger
/// speed-cutoff safety gate (seamless Video <-> Audio-Only switch).
class ParkedMediaScreen extends StatefulWidget {
  const ParkedMediaScreen({
    super.key,
    required this.drivingStateService,
    required this.audioHandler,
    this.unifiedMediaController,
    this.isActive = true,
    this.isFullscreen = false,
    this.onToggleFullscreen,
    this.onOpenControlSheet,
  });

  final DrivingStateService drivingStateService;
  final GoCarAudioHandler audioHandler;
  final UnifiedMediaController? unifiedMediaController;
  final bool isActive;
  final bool isFullscreen;
  final VoidCallback? onToggleFullscreen;
  final VoidCallback? onOpenControlSheet;

  /// Formats a [Duration] into `MM:SS` or `H:MM:SS` for video badges & timelines.
  static String formatDuration(Duration duration) {
    final int totalSeconds = duration.inSeconds.clamp(0, 359999);
    final int hours = totalSeconds ~/ 3600;
    final int minutes = (totalSeconds % 3600) ~/ 60;
    final int seconds = totalSeconds % 60;
    final String mm = minutes.toString().padLeft(2, '0');
    final String ss = seconds.toString().padLeft(2, '0');
    if (hours > 0) {
      return '$hours:$mm:$ss';
    }
    return '$mm:$ss';
  }

  /// Returns a clean display title for a device video asset.
  static String cleanVideoTitle(String? rawTitle, int fallbackIndex) {
    final String trimmed = (rawTitle ?? '').trim();
    if (trimmed.isEmpty) {
      return 'วิดีโอในเครื่อง #${fallbackIndex + 1}';
    }
    final int dotIndex = trimmed.lastIndexOf('.');
    if (dotIndex > 0 && dotIndex >= trimmed.length - 5) {
      return trimmed.substring(0, dotIndex);
    }
    return trimmed;
  }

  /// Returns a concise resolution label (e.g. `4K`, `1080p`, `720p`) or null.
  static String? resolutionLabel(int width, int height) {
    final int shortSide = width < height ? width : height;
    if (shortSide <= 0) {
      return null;
    }
    if (shortSide >= 2100) {
      return '4K';
    }
    if (shortSide >= 1000) {
      return '1080p';
    }
    if (shortSide >= 700) {
      return '720p';
    }
    return '${shortSide}p';
  }

  @override
  State<ParkedMediaScreen> createState() => _ParkedMediaScreenState();
}

class _ParkedMediaScreenState extends State<ParkedMediaScreen>
    with WidgetsBindingObserver {
  static const int _pageSize = 60;

  PermissionState _permissionState = PermissionState.notDetermined;
  bool _hasRequestedLibrary = false;
  bool _loadingLibrary = false;
  bool _loadingMore = false;
  String? _libraryError;

  List<AssetPathEntity> _albums = <AssetPathEntity>[];
  int _selectedAlbumIndex = 0;
  List<AssetEntity> _videos = <AssetEntity>[];
  int _totalAlbumVideos = 0;
  int _currentPage = 0;

  final Map<String, Future<Uint8List?>> _thumbnailFutures =
      <String, Future<Uint8List?>>{};

  VideoPlayerController? _controller;
  int _selectedIndex = -1;
  bool _initializingVideo = false;
  String? _videoError;
  int _loadRequestId = 0;
  bool _isAppInBackground = false;
  bool _wasPlayingBeforeBackground = false;
  bool? _lastReportedPlaying;

  bool get _hasPermission =>
      _permissionState == PermissionState.authorized ||
      _permissionState == PermissionState.limited;

  bool get _isLimitedAccess => _permissionState == PermissionState.limited;

  AssetEntity? get _currentVideo =>
      (_selectedIndex >= 0 && _selectedIndex < _videos.length)
          ? _videos[_selectedIndex]
          : null;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.unifiedMediaController?.registerLocalVideoActions(
      MediaSourceActions(
        togglePlayPause: _togglePlayback,
        skipNext: () => _skipBy(1),
        skipPrevious: () => _skipBy(-1),
      ),
    );
    if (widget.isActive) {
      _loadDeviceLibrary();
    }
  }

  @override
  void didUpdateWidget(covariant ParkedMediaScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !_hasRequestedLibrary && !_loadingLibrary) {
      _loadDeviceLibrary();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.removeListener(_onPlayingStateEdge);
    _controller?.dispose();
    super.dispose();
  }

  /// Edge-triggered listener that ONLY notifies [UnifiedMediaController] when
  /// `isPlaying` flips (ZERO `setState`, ZERO 10Hz rebuild overhead).
  void _onPlayingStateEdge() {
    final VideoPlayerController? ctrl = _controller;
    if (ctrl == null || !ctrl.value.isInitialized) return;
    final bool playing = ctrl.value.isPlaying;
    if (playing != _lastReportedPlaying) {
      _lastReportedPlaying = playing;
      final AssetEntity? asset = _currentVideo;
      final String title = asset != null
          ? ParkedMediaScreen.cleanVideoTitle(asset.title, _selectedIndex)
          : 'วิดีโอในเครื่อง';
      widget.unifiedMediaController?.reportLocalVideoState(
        title: title,
        subtitle: 'วิดีโอในเครื่อง',
        isPlaying: playing,
        activate: playing,
      );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _isAppInBackground = false;
      _wasPlayingBeforeBackground = false;
    } else if (state == AppLifecycleState.inactive) {
      if (_controller?.value.isPlaying == true) {
        _wasPlayingBeforeBackground = true;
      }
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _isAppInBackground = true;
      _resumeLocalVideoAudioInBackground();
    }
  }

  Future<void> _resumeLocalVideoAudioInBackground() async {
    if (!_wasPlayingBeforeBackground) {
      return;
    }
    for (final int delayMs in const <int>[150, 500]) {
      await Future<void>.delayed(Duration(milliseconds: delayMs));
      final VideoPlayerController? controller = _controller;
      if (!mounted || !_isAppInBackground || !_wasPlayingBeforeBackground) {
        return;
      }
      if (controller != null &&
          controller.value.isInitialized &&
          !controller.value.isPlaying) {
        await controller.play();
      }
    }
  }

  Future<Uint8List?> _thumbnailFor(AssetEntity asset) {
    return _thumbnailFutures.putIfAbsent(
      asset.id,
      () => asset.thumbnailDataWithSize(
        const ThumbnailSize(220, 124),
        quality: 70,
      ),
    );
  }

  Future<void> _loadDeviceLibrary({bool preserveSelection = false}) async {
    if (_loadingLibrary) {
      return;
    }
    setState(() {
      _hasRequestedLibrary = true;
      _loadingLibrary = true;
      _libraryError = null;
    });

    try {
      final PermissionState ps = await PhotoManager.requestPermissionExtend(
        requestOption: const PermissionRequestOption(
          androidPermission: AndroidPermission(
            type: RequestType.video,
            mediaLocation: false,
          ),
        ),
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _permissionState = ps;
      });

      if (ps != PermissionState.authorized && ps != PermissionState.limited) {
        setState(() {
          _loadingLibrary = false;
          _albums = <AssetPathEntity>[];
          _videos = <AssetEntity>[];
          _totalAlbumVideos = 0;
        });
        return;
      }

      final List<AssetPathEntity> rawAlbums =
          await PhotoManager.getAssetPathList(
        type: RequestType.video,
        hasAll: true,
        onlyAll: false,
        filterOption: FilterOptionGroup(
          orders: <OrderOption>[
            const OrderOption(
              type: OrderOptionType.createDate,
              asc: false,
            ),
          ],
        ),
      );

      // Keep only non-empty albums and put the root "All Videos" album first.
      final List<AssetPathEntity> nonEmptyAlbums = <AssetPathEntity>[];
      for (final AssetPathEntity album in rawAlbums) {
        final int count = await album.assetCountAsync;
        if (count > 0) {
          nonEmptyAlbums.add(album);
        }
      }
      nonEmptyAlbums.sort((AssetPathEntity a, AssetPathEntity b) {
        if (a.isAll && !b.isAll) return -1;
        if (!a.isAll && b.isAll) return 1;
        return 0;
      });

      if (!mounted) {
        return;
      }

      if (nonEmptyAlbums.isEmpty) {
        await _disposePlayer();
        setState(() {
          _albums = <AssetPathEntity>[];
          _selectedAlbumIndex = 0;
          _videos = <AssetEntity>[];
          _totalAlbumVideos = 0;
          _selectedIndex = -1;
          _loadingLibrary = false;
        });
        return;
      }

      final int albumIndex = _selectedAlbumIndex < nonEmptyAlbums.length
          ? _selectedAlbumIndex
          : 0;
      _albums = nonEmptyAlbums;
      _selectedAlbumIndex = albumIndex;

      await _loadAlbumVideos(
        albumIndex,
        preserveSelection: preserveSelection,
      );
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loadingLibrary = false;
        _libraryError = 'ไม่สามารถอ่านรายการวิดีโอในเครื่องได้: $e';
      });
    }
  }

  Future<void> _loadAlbumVideos(
    int albumIndex, {
    bool preserveSelection = false,
  }) async {
    if (albumIndex < 0 || albumIndex >= _albums.length) {
      return;
    }
    final String? previousAssetId =
        preserveSelection ? _currentVideo?.id : null;

    setState(() {
      _selectedAlbumIndex = albumIndex;
      _loadingLibrary = true;
      _currentPage = 0;
    });
    if (!preserveSelection) {
      _thumbnailFutures.clear();
    }

    try {
      final AssetPathEntity album = _albums[albumIndex];
      final int total = await album.assetCountAsync;
      final List<AssetEntity> firstPage = await album.getAssetListPaged(
        page: 0,
        size: _pageSize,
      );

      if (!mounted) {
        return;
      }

      int nextIndex = -1;
      if (firstPage.isNotEmpty) {
        if (previousAssetId != null) {
          final int found =
              firstPage.indexWhere((AssetEntity e) => e.id == previousAssetId);
          nextIndex = found >= 0 ? found : 0;
        } else {
          nextIndex = 0;
        }
      }

      final bool sameVideoStillLoaded = previousAssetId != null &&
          nextIndex >= 0 &&
          firstPage[nextIndex].id == previousAssetId &&
          _controller != null;

      setState(() {
        _videos = firstPage;
        _totalAlbumVideos = total;
        _selectedIndex = nextIndex;
        _loadingLibrary = false;
      });

      if (firstPage.isEmpty) {
        await _disposePlayer();
      } else if (!sameVideoStillLoaded && nextIndex >= 0) {
        await _loadVideo(nextIndex, autoPlay: false);
      }
    } catch (e) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loadingLibrary = false;
        _libraryError = 'โหลดอัลบั้มวิดีโอไม่สำเร็จ: $e';
      });
    }
  }

  Future<void> _loadMoreVideos() async {
    if (_loadingMore ||
        _albums.isEmpty ||
        _videos.length >= _totalAlbumVideos) {
      return;
    }
    setState(() => _loadingMore = true);
    try {
      final int nextPage = _currentPage + 1;
      final List<AssetEntity> more =
          await _albums[_selectedAlbumIndex].getAssetListPaged(
        page: nextPage,
        size: _pageSize,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _currentPage = nextPage;
        _videos = <AssetEntity>[..._videos, ...more];
        _loadingMore = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _loadingMore = false);
      }
    }
  }

  Future<void> _selectMoreLimitedVideos() async {
    await PhotoManager.presentLimited(type: RequestType.video);
    await _loadDeviceLibrary(preserveSelection: true);
  }

  Future<void> _disposePlayer() async {
    final VideoPlayerController? previous = _controller;
    previous?.removeListener(_onPlayingStateEdge);
    _controller = null;
    _lastReportedPlaying = null;
    await previous?.dispose();
  }

  String _loadingVideoLabel = 'กำลังเตรียมไฟล์วิดีโอ...';

  Future<void> _loadVideo(int index, {bool autoPlay = true}) async {
    if (index < 0 || index >= _videos.length) {
      return;
    }
    final int requestId = ++_loadRequestId;
    final AssetEntity asset = _videos[index];

    setState(() {
      _selectedIndex = index;
      _initializingVideo = true;
      _loadingVideoLabel = 'กำลังเตรียมไฟล์วิดีโอ...';
      _videoError = null;
    });

    await _disposePlayer();

    try {
      final bool localReady = await asset.isLocallyAvailable();
      if (!mounted || requestId != _loadRequestId) {
        return;
      }
      if (!localReady) {
        setState(() {
          _loadingVideoLabel = 'กำลังดาวน์โหลดวิดีโอจาก iCloud...';
        });
      }

      // Prefer originFile first so iOS AVPlayer hardware-decodes native MOV/MP4/HEVC
      // directly without slow temp transcoding, falling back to asset.file if needed.
      File? file = await asset.originFile;
      file ??= await asset.file;
      if (!mounted || requestId != _loadRequestId) {
        return;
      }
      if (file == null || !await file.exists()) {
        setState(() {
          _initializingVideo = false;
          _videoError =
              'ไม่พบไฟล์วิดีโอในเครื่อง (ไฟล์อาจอยู่บน iCloud หรือถูกลบ)';
        });
        return;
      }

      final VideoPlayerController next = VideoPlayerController.file(
        file,
        videoPlayerOptions: VideoPlayerOptions(
          mixWithOthers: false,
          allowBackgroundPlayback: true,
        ),
      );

      await next.initialize();
      if (!mounted || requestId != _loadRequestId) {
        await next.dispose();
        return;
      }

      // Edge-triggered listener only notifies UnifiedMediaController on play/pause flip
      // (NO setState here, so 0 full-tree rebuilds while video plays!).
      next.addListener(_onPlayingStateEdge);
      setState(() {
        _controller = next;
        _initializingVideo = false;
      });

      final String cleanTitle =
          ParkedMediaScreen.cleanVideoTitle(asset.title, index);
      if (autoPlay) {
        await widget.audioHandler.pause();
        await widget.audioHandler.ensurePlaybackAudioSession();
        await next.play();
        _lastReportedPlaying = true;
        widget.unifiedMediaController?.reportLocalVideoState(
          title: cleanTitle,
          subtitle: 'วิดีโอในเครื่อง',
          isPlaying: true,
          activate: true,
        );
      } else {
        _lastReportedPlaying = false;
        widget.unifiedMediaController?.reportLocalVideoState(
          title: cleanTitle,
          subtitle: 'วิดีโอในเครื่อง',
          isPlaying: false,
          activate: false,
        );
      }
    } catch (e) {
      if (!mounted || requestId != _loadRequestId) {
        return;
      }
      setState(() {
        _initializingVideo = false;
        _videoError = 'ไม่สามารถเปิดวิดีโอนี้ได้: $e';
      });
    }
  }

  Future<void> _togglePlayback() async {
    final VideoPlayerController? controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      if (_selectedIndex >= 0 && _selectedIndex < _videos.length) {
        await _loadVideo(_selectedIndex, autoPlay: true);
      }
      return;
    }
    if (controller.value.isPlaying) {
      await controller.pause();
    } else {
      final Duration total = controller.value.duration;
      final Duration pos = controller.value.position;
      if (total > Duration.zero &&
          pos >= total - const Duration(milliseconds: 350)) {
        await controller.seekTo(Duration.zero);
      }
      await widget.audioHandler.pause();
      await widget.audioHandler.ensurePlaybackAudioSession();
      await controller.play();
    }
  }

  Future<void> _seekRelative(int seconds) async {
    final VideoPlayerController? controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return;
    }
    final Duration current = controller.value.position;
    final Duration total = controller.value.duration;
    final int targetMs = (current.inMilliseconds + seconds * 1000)
        .clamp(0, total.inMilliseconds);
    await controller.seekTo(Duration(milliseconds: targetMs));
  }

  Future<void> _skipBy(int delta) async {
    if (_videos.isEmpty) {
      return;
    }
    final int base = _selectedIndex < 0 ? 0 : _selectedIndex;
    final int nextIndex = (base + delta + _videos.length) % _videos.length;
    final bool wasPlaying = _controller?.value.isPlaying ?? true;
    await _loadVideo(nextIndex, autoPlay: wasPlaying);
  }

  String _formatDate(DateTime dt) {
    final String d = dt.day.toString().padLeft(2, '0');
    final String m = dt.month.toString().padLeft(2, '0');
    final String y = dt.year.toString();
    final String hh = dt.hour.toString().padLeft(2, '0');
    final String mm = dt.minute.toString().padLeft(2, '0');
    return '$d/$m/$y $hh:$mm';
  }

  String _albumDisplayName(AssetPathEntity album) {
    if (album.isAll) {
      return 'ทั้งหมด';
    }
    return album.name;
  }

  @override
  Widget build(BuildContext context) {
    final bool isDark = Theme.of(context).brightness == Brightness.dark;

    // Listen only to videoAllowed (flips on stop <-> moving cutoff) so continuous
    // GPS speed ticks while driving never rebuild VideoPlayer or the video list.
    return ValueListenableBuilder<bool>(
      valueListenable: widget.drivingStateService.videoAllowed,
      builder: (BuildContext context, bool videoAllowed, _) {
        if (widget.isFullscreen && _currentVideo != null) {
          return _buildFullscreenView(videoAllowed);
        }

        if (_loadingLibrary && _videos.isEmpty) {
          return _buildLoadingLibraryView(isDark);
        }

        if (!_hasPermission && _hasRequestedLibrary) {
          return _buildPermissionPrompt(isDark);
        }

        if (_libraryError != null && _videos.isEmpty) {
          return _buildEmptyOrErrorView(
            isDark: isDark,
            icon: Icons.error_outline_rounded,
            title: 'ไม่สามารถโหลดคลังวิดีโอได้',
            subtitle: _libraryError!,
          );
        }

        if (_videos.isEmpty && _hasRequestedLibrary) {
          return _buildEmptyOrErrorView(
            isDark: isDark,
            icon: Icons.video_library_outlined,
            title: 'ยังไม่มีวิดีโอในเครื่อง',
            subtitle: _isLimitedAccess
                ? 'คุณอนุญาตเข้าถึงแบบจำกัด และยังไม่ได้เลือกไฟล์วิดีโอ กดปุ่มด้านล่างเพื่อเลือกวิดีโอจากเครื่อง'
                : 'บันทึกหรือดาวน์โหลดไฟล์วิดีโอไว้ในแอป "รูปภาพ" (Photos / Gallery) แล้วกดรีเฟรชเพื่อเล่นที่นี่',
          );
        }

        return LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final bool isLandscape = constraints.maxWidth > constraints.maxHeight;

            if (isLandscape) {
              return Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      flex: 6,
                      child: _buildPlayerCard(
                        videoAllowed,
                        isDark: isDark,
                        expandToFill: true,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 4,
                      child: Column(
                        children: <Widget>[
                          _buildLibraryHeader(isDark, compact: true),
                          if (_albums.length > 1) ...<Widget>[
                            const SizedBox(height: 6),
                            _buildAlbumChips(isDark),
                          ],
                          if (kDebugMode) ...<Widget>[
                            const SizedBox(height: 8),
                            ValueListenableBuilder<DrivingTelemetry>(
                              valueListenable:
                                  widget.drivingStateService.telemetry,
                              builder: (_, DrivingTelemetry telemetry, __) =>
                                  _CompactDebugSpeedStrip(
                                telemetry: telemetry,
                                isDark: isDark,
                                onSpeedChanged: widget
                                    .drivingStateService.setDebugSpeedKmh,
                                onTapSettings: widget.onOpenControlSheet,
                              ),
                            ),
                          ],
                          const SizedBox(height: 8),
                          Expanded(
                            child: _buildVideoListView(
                              videoAllowed,
                              isDark: isDark,
                              bottomPadding: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }

            // Portrait Phone layout (with bottom clearance for Floating Pill Nav Bar)
            return RefreshIndicator(
              onRefresh: () => _loadDeviceLibrary(preserveSelection: true),
              child: CustomScrollView(
                slivers: <Widget>[
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    sliver: SliverToBoxAdapter(
                      child: _buildLibraryHeader(isDark, compact: false),
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    sliver: SliverToBoxAdapter(
                      child: _buildPlayerCard(
                        videoAllowed,
                        isDark: isDark,
                        expandToFill: false,
                      ),
                    ),
                  ),
                  if (kDebugMode)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                      sliver: SliverToBoxAdapter(
                        child: ValueListenableBuilder<DrivingTelemetry>(
                          valueListenable: widget.drivingStateService.telemetry,
                          builder: (_, DrivingTelemetry telemetry, __) =>
                              _CompactDebugSpeedStrip(
                            telemetry: telemetry,
                            isDark: isDark,
                            onSpeedChanged:
                                widget.drivingStateService.setDebugSpeedKmh,
                            onTapSettings: widget.onOpenControlSheet,
                          ),
                        ),
                      ),
                    ),
                  if (_albums.length > 1)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 2),
                      sliver: SliverToBoxAdapter(
                        child: _buildAlbumChips(isDark),
                      ),
                    ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 98),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (BuildContext context, int index) {
                          if (index == _videos.length) {
                            return _buildLoadMoreButton(isDark);
                          }
                          return _buildVideoListItem(
                            index,
                            videoAllowed,
                            isDark,
                          );
                        },
                        childCount: _videos.length +
                            (_videos.length < _totalAlbumVideos ? 1 : 0),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildLibraryHeader(bool isDark, {required bool compact}) {
    final Color titleColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final Color mutedColor =
        isDark ? Colors.white60 : const Color(0xFF64748B);

    return Row(
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'วิดีโอในเครื่อง',
                style: TextStyle(
                  fontSize: compact ? 16 : 24,
                  fontWeight: FontWeight.w800,
                  color: titleColor,
                ),
              ),
              Text(
                'พบทั้งหมด $_totalAlbumVideos คลิป${_isLimitedAccess ? ' (สิทธิ์จำกัด)' : ''}',
                style: TextStyle(
                  fontSize: compact ? 11 : 12,
                  color: mutedColor,
                ),
              ),
            ],
          ),
        ),
        if (_isLimitedAccess)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              ),
              onPressed: _selectMoreLimitedVideos,
              icon: const Icon(Icons.add_photo_alternate_outlined, size: 16),
              label: const Text('เลือกเพิ่ม', style: TextStyle(fontSize: 12)),
            ),
          ),
        IconButton(
          tooltip: 'รีเฟรชรายการวิดีโอในเครื่อง',
          icon: _loadingLibrary
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(Icons.refresh_rounded, color: titleColor),
          onPressed: _loadingLibrary
              ? null
              : () => _loadDeviceLibrary(preserveSelection: true),
        ),
      ],
    );
  }

  Widget _buildAlbumChips(bool isDark) {
    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _albums.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (BuildContext context, int i) {
          final bool selected = i == _selectedAlbumIndex;
          return ChoiceChip(
            label: Text(
              _albumDisplayName(_albums[i]),
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
            selected: selected,
            showCheckmark: false,
            onSelected: (_) => _loadAlbumVideos(i, preserveSelection: true),
          );
        },
      ),
    );
  }

  Widget _buildVideoListView(
    bool videoAllowed, {
    required bool isDark,
    required double bottomPadding,
  }) {
    final bool hasMore = _videos.length < _totalAlbumVideos;
    return ListView.builder(
      padding: EdgeInsets.only(bottom: bottomPadding),
      itemCount: _videos.length + (hasMore ? 1 : 0),
      itemBuilder: (BuildContext context, int index) {
        if (index == _videos.length) {
          return _buildLoadMoreButton(isDark);
        }
        return _buildVideoListItem(index, videoAllowed, isDark);
      },
    );
  }

  Widget _buildLoadMoreButton(bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 8),
      child: Center(
        child: OutlinedButton.icon(
          onPressed: _loadingMore ? null : _loadMoreVideos,
          icon: _loadingMore
              ? const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.expand_more_rounded),
          label: Text(
            _loadingMore
                ? 'กำลังโหลดเพิ่ม...'
                : 'โหลดวิดีโอเพิ่ม (${_videos.length}/$_totalAlbumVideos)',
          ),
        ),
      ),
    );
  }

  Widget _buildLoadingLibraryView(bool isDark) {
    final Color textColor = isDark ? Colors.white70 : const Color(0xFF475569);
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const CircularProgressIndicator(),
          const SizedBox(height: 14),
          Text(
            'กำลังสแกนวิดีโอในเครื่อง...',
            style: TextStyle(fontSize: 15, color: textColor),
          ),
        ],
      ),
    );
  }

  Widget _buildPermissionPrompt(bool isDark) {
    final Color cardBg =
        isDark ? const Color(0xFF11192B) : const Color(0xFFF8FAFC);
    final Color borderColor =
        isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0);
    final Color titleColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final Color subColor = isDark ? Colors.white70 : const Color(0xFF475569);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 108),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 420),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: borderColor),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: const Color(0xFF16A34A).withValues(alpha: 0.14),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.video_library_rounded,
                  size: 32,
                  color: Color(0xFF16A34A),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'อนุญาตเข้าถึงวิดีโอในเครื่อง',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: titleColor,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'GoCar ต้องการสิทธิ์เข้าถึงคลังวิดีโอในอุปกรณ์ของคุณ เพื่อแสดงและเล่นวิดีโอที่คุณเก็บไว้ในเครื่องโดยไม่ต้องใช้อินเทอร์เน็ต',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, height: 1.45, color: subColor),
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () => _loadDeviceLibrary(),
                  icon: const Icon(Icons.lock_open_rounded),
                  label: const Text('อนุญาตเข้าถึงวิดีโอ'),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => PhotoManager.openSetting(),
                  icon: const Icon(Icons.settings_outlined),
                  label: const Text('เปิดการตั้งค่า (Settings)'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyOrErrorView({
    required bool isDark,
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    final Color cardBg =
        isDark ? const Color(0xFF11192B) : const Color(0xFFF8FAFC);
    final Color borderColor =
        isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0);
    final Color titleColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final Color subColor = isDark ? Colors.white70 : const Color(0xFF475569);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 108),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 420),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: borderColor),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(icon, size: 48, color: const Color(0xFF0284C7)),
              const SizedBox(height: 14),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: titleColor,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, height: 1.45, color: subColor),
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: <Widget>[
                  FilledButton.icon(
                    onPressed: () => _loadDeviceLibrary(),
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('รีเฟรชรายการ'),
                  ),
                  if (_isLimitedAccess)
                    OutlinedButton.icon(
                      onPressed: _selectMoreLimitedVideos,
                      icon: const Icon(Icons.add_photo_alternate_outlined),
                      label: const Text('เลือกวิดีโอจากเครื่อง'),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFullscreenView(bool videoAllowed) {
    final VideoPlayerController? controller = _controller;
    final bool initialized = controller?.value.isInitialized ?? false;
    final AssetEntity? current = _currentVideo;
    final String title = current != null
        ? ParkedMediaScreen.cleanVideoTitle(current.title, _selectedIndex)
        : 'วิดีโอในเครื่อง';
    final String subtitle = current != null
        ? '${_formatDate(current.createDateTime)} • ${ParkedMediaScreen.formatDuration(current.videoDuration)}'
        : '';

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        if (videoAllowed && initialized && controller != null)
          GestureDetector(
            onTap: _togglePlayback,
            child: Container(
              color: Colors.black,
              child: Center(
                child: AspectRatio(
                  aspectRatio: controller.value.aspectRatio,
                  child: RepaintBoundary(
                    child: VideoPlayer(
                      controller,
                      key: ValueKey<int>(controller.hashCode),
                    ),
                  ),
                ),
              ),
            ),
          )
        else
          _AudioOnlyCoverSurface(
            title: title,
            subtitle: subtitle,
            controller: controller,
            telemetryListenable: widget.drivingStateService.telemetry,
          ),
        Positioned(
          top: 12,
          left: 12,
          right: 64,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: 12,
          right: 12,
          child: Material(
            color: Colors.black54,
            borderRadius: BorderRadius.circular(24),
            child: IconButton(
              tooltip: 'ออกจากเต็มจอ',
              icon: const Icon(
                Icons.fullscreen_exit_rounded,
                color: Colors.white,
              ),
              onPressed: widget.onToggleFullscreen,
            ),
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: 12,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (initialized && controller != null) ...<Widget>[
                VideoProgressIndicator(
                  controller,
                  allowScrubbing: true,
                  colors: const VideoProgressColors(
                    playedColor: Color(0xFF38BDF8),
                    bufferedColor: Colors.white30,
                    backgroundColor: Colors.white12,
                  ),
                ),
                const SizedBox(height: 8),
              ],
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    IconButton(
                      icon: const Icon(
                        Icons.skip_previous_rounded,
                        color: Colors.white,
                      ),
                      onPressed: () => _skipBy(-1),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.replay_10_rounded,
                        color: Colors.white,
                      ),
                      onPressed: () => _seekRelative(-10),
                    ),
                    _PlayPauseIconButton(
                      controller: controller,
                      iconSize: 42,
                      color: const Color(0xFF38BDF8),
                      onPressed: _togglePlayback,
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.forward_10_rounded,
                        color: Colors.white,
                      ),
                      onPressed: () => _seekRelative(10),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.skip_next_rounded,
                        color: Colors.white,
                      ),
                      onPressed: () => _skipBy(1),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPlayerCard(
    bool videoAllowed, {
    required bool isDark,
    required bool expandToFill,
  }) {
    final AssetEntity? current = _currentVideo;
    final String title = current != null
        ? ParkedMediaScreen.cleanVideoTitle(current.title, _selectedIndex)
        : 'เลือกวิดีโอในเครื่องเพื่อเล่น';
    final String subtitle = current != null
        ? _formatDate(current.createDateTime)
        : '';

    final VideoPlayerController? controller = _controller;
    final bool initialized = controller?.value.isInitialized ?? false;
    final Duration fallbackDuration = current?.videoDuration ?? Duration.zero;

    final Color cardBg =
        isDark ? const Color(0xFF0E1627) : const Color(0xFFF8FAFC);
    final Color borderColor =
        isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0);
    final Color iconColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final Color subColor = isDark ? Colors.white60 : const Color(0xFF64748B);

    final Widget visualLayer;
    if (_initializingVideo) {
      visualLayer = Container(
        color: Colors.black,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const CircularProgressIndicator(color: Color(0xFF38BDF8)),
              const SizedBox(height: 10),
              Text(
                _loadingVideoLabel,
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ],
          ),
        ),
      );
    } else if (_videoError != null) {
      visualLayer = Container(
        color: const Color(0xFF0B1120),
        padding: const EdgeInsets.all(16),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(Icons.error_outline, color: Colors.amber, size: 32),
              const SizedBox(height: 6),
              Text(
                _videoError!,
                textAlign: TextAlign.center,
                maxLines: 3,
                style: const TextStyle(color: Colors.white, fontSize: 12),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () => _loadVideo(_selectedIndex),
                child: const Text('ลองโหลดใหม่'),
              ),
            ],
          ),
        ),
      );
    } else if (videoAllowed && initialized && controller != null) {
      visualLayer = Stack(
        fit: StackFit.expand,
        children: <Widget>[
          GestureDetector(
            onTap: _togglePlayback,
            child: Container(
              color: Colors.black,
              child: Center(
                child: AspectRatio(
                  aspectRatio: controller.value.aspectRatio,
                  child: RepaintBoundary(
                    child: VideoPlayer(
                      controller,
                      key: ValueKey<int>(controller.hashCode),
                    ),
                  ),
                ),
              ),
            ),
          ),
          // Localized play/buffering overlay — only this tiny overlay rebuilds on ticks.
          IgnorePointer(
            child: ValueListenableBuilder<VideoPlayerValue>(
              valueListenable: controller,
              builder: (_, VideoPlayerValue val, __) {
                if (val.isBuffering) {
                  return const Center(
                    child: CircularProgressIndicator(color: Color(0xFF38BDF8)),
                  );
                }
                if (!val.isPlaying) {
                  return Center(
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: const BoxDecoration(
                        color: Colors.black45,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.play_arrow_rounded,
                        color: Colors.white,
                        size: 40,
                      ),
                    ),
                  );
                }
                return const SizedBox.shrink();
              },
            ),
          ),
          if (widget.onToggleFullscreen != null)
            Positioned(
              top: 8,
              right: 8,
              child: Material(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(20),
                child: IconButton(
                  tooltip: 'เต็มจอ',
                  icon: const Icon(
                    Icons.fullscreen_rounded,
                    size: 20,
                    color: Colors.white,
                  ),
                  onPressed: widget.onToggleFullscreen,
                ),
              ),
            ),
        ],
      );
    } else {
      visualLayer = _AudioOnlyCoverSurface(
        title: title,
        subtitle: subtitle,
        controller: controller,
        telemetryListenable: widget.drivingStateService.telemetry,
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Container(
        decoration: BoxDecoration(
          color: cardBg,
          border: Border.all(color: borderColor),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          children: <Widget>[
            if (expandToFill)
              Expanded(child: visualLayer)
            else
              AspectRatio(aspectRatio: 16 / 9, child: visualLayer),
            if (initialized && controller != null)
              VideoProgressIndicator(
                controller,
                allowScrubbing: true,
                colors: VideoProgressColors(
                  playedColor: const Color(0xFF0284C7),
                  bufferedColor: isDark ? Colors.white24 : Colors.black12,
                  backgroundColor: isDark ? Colors.white10 : Colors.black12,
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: iconColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (controller != null)
                    ValueListenableBuilder<VideoPlayerValue>(
                      valueListenable: controller,
                      builder: (_, VideoPlayerValue val, __) {
                        final Duration total = val.duration > Duration.zero
                            ? val.duration
                            : fallbackDuration;
                        return Text(
                          '${ParkedMediaScreen.formatDuration(val.position)} / ${ParkedMediaScreen.formatDuration(total)}',
                          style: TextStyle(
                            fontSize: 11,
                            fontFeatures: const <FontFeature>[
                              FontFeature.tabularFigures(),
                            ],
                            color: subColor,
                          ),
                        );
                      },
                    )
                  else
                    Text(
                      '00:00 / ${ParkedMediaScreen.formatDuration(fallbackDuration)}',
                      style: TextStyle(
                        fontSize: 11,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                        color: subColor,
                      ),
                    ),
                ],
              ),
            ),
            SizedBox(
              height: 52,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  IconButton(
                    iconSize: 26,
                    color: iconColor,
                    icon: const Icon(Icons.skip_previous_rounded),
                    onPressed: () => _skipBy(-1),
                  ),
                  IconButton(
                    iconSize: 24,
                    color: iconColor,
                    icon: const Icon(Icons.replay_10_rounded),
                    onPressed: () => _seekRelative(-10),
                  ),
                  const SizedBox(width: 4),
                  _PlayPauseIconButton(
                    controller: controller,
                    iconSize: 44,
                    color: const Color(0xFF0284C7),
                    onPressed: _togglePlayback,
                  ),
                  const SizedBox(width: 4),
                  IconButton(
                    iconSize: 24,
                    color: iconColor,
                    icon: const Icon(Icons.forward_10_rounded),
                    onPressed: () => _seekRelative(10),
                  ),
                  IconButton(
                    iconSize: 26,
                    color: iconColor,
                    icon: const Icon(Icons.skip_next_rounded),
                    onPressed: () => _skipBy(1),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildVideoListItem(
    int index,
    bool videoAllowed,
    bool isDark,
  ) {
    final AssetEntity asset = _videos[index];
    final bool selected = index == _selectedIndex;
    final String title = ParkedMediaScreen.cleanVideoTitle(asset.title, index);
    final String durationText =
        ParkedMediaScreen.formatDuration(asset.videoDuration);
    final String? res = ParkedMediaScreen.resolutionLabel(
      asset.orientatedWidth,
      asset.orientatedHeight,
    );

    final Color bgColor = selected
        ? (isDark ? const Color(0xFF0E2942) : const Color(0xFFE0F2FE))
        : (isDark ? const Color(0xFF11192B) : Colors.white);
    final Color borderColor = selected
        ? const Color(0xFF0284C7)
        : (isDark ? const Color(0xFF1E293B) : const Color(0xFFE5E7EB));
    final Color titleColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final Color subColor = isDark ? Colors.white60 : const Color(0xFF64748B);

    return RepaintBoundary(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _loadVideo(index, autoPlay: true),
          child: Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: borderColor, width: selected ? 1.5 : 1),
            ),
            child: Row(
              children: <Widget>[
                // 16:9 local video thumbnail with duration pill
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: SizedBox(
                    width: 96,
                    height: 56,
                    child: Stack(
                      fit: StackFit.expand,
                      children: <Widget>[
                        FutureBuilder<Uint8List?>(
                          future: _thumbnailFor(asset),
                          builder: (
                            BuildContext context,
                            AsyncSnapshot<Uint8List?> snapshot,
                          ) {
                            final Uint8List? bytes = snapshot.data;
                            if (bytes != null && bytes.isNotEmpty) {
                              return Image.memory(
                                bytes,
                                fit: BoxFit.cover,
                                cacheWidth: 220,
                                gaplessPlayback: true,
                              );
                            }
                            return Container(
                              color: isDark
                                  ? const Color(0xFF1E293B)
                                  : const Color(0xFFE2E8F0),
                              child: Icon(
                                videoAllowed
                                    ? Icons.movie_creation_outlined
                                    : Icons.headphones_rounded,
                                size: 22,
                                color: subColor,
                              ),
                            );
                          },
                        ),
                        if (selected)
                          Container(
                            color: Colors.black38,
                            child: const Center(
                              child: Icon(
                                Icons.graphic_eq_rounded,
                                color: Color(0xFF38BDF8),
                                size: 22,
                              ),
                            ),
                          ),
                        Positioned(
                          right: 4,
                          bottom: 4,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 5,
                              vertical: 1.5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.78),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              durationText,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: titleColor,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: <Widget>[
                          Flexible(
                            child: Text(
                              _formatDate(asset.createDateTime),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11, color: subColor),
                            ),
                          ),
                          if (res != null) ...<Widget>[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0284C7)
                                    .withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                res,
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF0284C7),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
                Icon(
                  selected
                      ? Icons.play_circle_filled_rounded
                      : Icons.chevron_right_rounded,
                  size: selected ? 24 : 20,
                  color: selected ? const Color(0xFF0284C7) : subColor,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PlayPauseIconButton extends StatelessWidget {
  const _PlayPauseIconButton({
    required this.controller,
    required this.iconSize,
    required this.color,
    required this.onPressed,
  });

  final VideoPlayerController? controller;
  final double iconSize;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final VideoPlayerController? ctrl = controller;
    if (ctrl == null) {
      return IconButton(
        iconSize: iconSize,
        icon: Icon(Icons.play_circle_filled_rounded, color: color),
        onPressed: onPressed,
      );
    }
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: ctrl,
      builder: (_, VideoPlayerValue val, __) {
        return IconButton(
          iconSize: iconSize,
          icon: Icon(
            val.isPlaying
                ? Icons.pause_circle_filled_rounded
                : Icons.play_circle_filled_rounded,
            color: color,
          ),
          onPressed: onPressed,
        );
      },
    );
  }
}

class _AudioOnlyCoverSurface extends StatelessWidget {
  const _AudioOnlyCoverSurface({
    required this.title,
    required this.subtitle,
    required this.controller,
    required this.telemetryListenable,
  });

  final String title;
  final String subtitle;
  final VideoPlayerController? controller;
  final ValueListenable<DrivingTelemetry> telemetryListenable;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[Color(0xFF0A1426), Color(0xFF17253D)],
        ),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          ValueListenableBuilder<DrivingTelemetry>(
            valueListenable: telemetryListenable,
            builder: (_, DrivingTelemetry telemetry, __) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.orangeAccent.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: Colors.orangeAccent.withValues(alpha: 0.6),
                ),
              ),
              child: Text(
                'ตัดภาพเหลือเฉพาะเสียง (${telemetry.speedKmh.toStringAsFixed(0)} กม./ชม.)',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  color: Colors.orangeAccent,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (controller != null)
            ValueListenableBuilder<VideoPlayerValue>(
              valueListenable: controller!,
              builder: (_, VideoPlayerValue val, __) => Icon(
                val.isPlaying
                    ? Icons.graphic_eq_rounded
                    : Icons.music_note_rounded,
                size: 42,
                color: const Color(0xFF38BDF8),
              ),
            )
          else
            const Icon(
              Icons.music_note_rounded,
              size: 42,
              color: Color(0xFF38BDF8),
            ),
          const SizedBox(height: 8),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          if (subtitle.isNotEmpty)
            Text(
              subtitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: Colors.white60),
            ),
        ],
      ),
    );
  }
}

class _CompactDebugSpeedStrip extends StatelessWidget {
  const _CompactDebugSpeedStrip({
    required this.telemetry,
    required this.isDark,
    required this.onSpeedChanged,
    this.onTapSettings,
  });

  final DrivingTelemetry telemetry;
  final bool isDark;
  final ValueChanged<double?> onSpeedChanged;
  final VoidCallback? onTapSettings;

  @override
  Widget build(BuildContext context) {
    final Color bg =
        isDark ? const Color(0xFF11192B) : const Color(0xFFF1F5F9);
    final Color border =
        isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: border),
      ),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                _SpeedChip(
                  label: 'หยุด 0',
                  active: telemetry.speedKmh < 1,
                  isDark: isDark,
                  onTap: () => onSpeedChanged(0),
                ),
                _SpeedChip(
                  label: 'วิ่ง 25',
                  active: telemetry.speedKmh >= 15 && telemetry.speedKmh < 50,
                  isDark: isDark,
                  onTap: () => onSpeedChanged(25),
                ),
                _SpeedChip(
                  label: '80 km/h',
                  active: telemetry.speedKmh >= 50,
                  isDark: isDark,
                  onTap: () => onSpeedChanged(80),
                ),
              ],
            ),
          ),
          if (onTapSettings != null)
            IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
              tooltip: 'ตั้งค่าโหมดและเกณฑ์ความเร็ว',
              icon: const Icon(
                Icons.tune_rounded,
                size: 18,
                color: Color(0xFF0284C7),
              ),
              onPressed: onTapSettings,
            ),
        ],
      ),
    );
  }
}

class _SpeedChip extends StatelessWidget {
  const _SpeedChip({
    required this.label,
    required this.active,
    required this.isDark,
    required this.onTap,
  });

  final String label;
  final bool active;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final Color inactiveBg =
        isDark ? const Color(0xFF1A253D) : Colors.white;
    final Color inactiveText =
        isDark ? Colors.white70 : const Color(0xFF334155);

    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: active ? const Color(0xFF0284C7) : inactiveBg,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: active ? Colors.white : inactiveText,
          ),
        ),
      ),
    );
  }
}
