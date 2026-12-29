import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../services/driving_state_service.dart';
import '../services/gocar_audio_handler.dart';

class _SampleVideo {
  const _SampleVideo({
    required this.title,
    required this.artist,
    required this.subtitle,
    required this.url,
  });

  final String title;
  final String artist;
  final String subtitle;
  final String url;
}

/// Viondo-style Driver / Passenger Video Player with edge-to-edge Fullscreen
/// Cinema mode, compact landscape 2-column split, and seamless Video <-> Audio-Only switch.
class ParkedMediaScreen extends StatefulWidget {
  const ParkedMediaScreen({
    super.key,
    required this.drivingStateService,
    required this.audioHandler,
    this.isFullscreen = false,
    this.onToggleFullscreen,
    this.onOpenControlSheet,
  });

  final DrivingStateService drivingStateService;
  final GoCarAudioHandler audioHandler;
  final bool isFullscreen;
  final VoidCallback? onToggleFullscreen;
  final VoidCallback? onOpenControlSheet;

  @override
  State<ParkedMediaScreen> createState() => _ParkedMediaScreenState();
}

class _ParkedMediaScreenState extends State<ParkedMediaScreen> {
  static const List<_SampleVideo> _videos = <_SampleVideo>[
    _SampleVideo(
      title: 'Big Buck Bunny (HD + เสียงประกอบ)',
      artist: 'Blender Studio • HLS Stream',
      subtitle: 'สตรีม HD มีเสียงครบ — ลองปรับความเร็วดูระบบตัดภาพเหลือแต่เสียง',
      url: 'https://test-streams.mux.dev/x36xhzz/x36xhzz.m3u8',
    ),
    _SampleVideo(
      title: 'Apple Official HLS Demo (HD)',
      artist: 'Apple Streaming Demo',
      subtitle: 'สตรีม fMP4 HLS ภาพและเสียงคมชัด',
      url:
          'https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_fmp4/master.m3u8',
    ),
    _SampleVideo(
      title: 'Butterfly Nature Clip (MP4)',
      artist: 'Flutter Media Sample',
      subtitle: 'วิดีโอ MP4 โหลดเร็วทันที',
      url:
          'https://flutter.github.io/assets-for-api-docs/assets/videos/butterfly.mp4',
    ),
    _SampleVideo(
      title: 'Bee Garden Clip (MP4)',
      artist: 'Flutter Media Sample',
      subtitle: 'คลิปสั้นทดสอบสลับโหมดผู้ขับขี่ / ผู้โดยสาร',
      url: 'https://flutter.github.io/assets-for-api-docs/assets/videos/bee.mp4',
    ),
  ];

  VideoPlayerController? _controller;
  int _selectedIndex = 0;
  bool _initializing = false;
  String? _videoError;

  @override
  void initState() {
    super.initState();
    widget.drivingStateService.telemetry.addListener(_onDrivingStateChanged);
    _loadVideo(0, autoPlay: false);
  }

  @override
  void dispose() {
    widget.drivingStateService.telemetry.removeListener(_onDrivingStateChanged);
    _controller?.removeListener(_onControllerTick);
    _controller?.dispose();
    super.dispose();
  }

  void _onDrivingStateChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  void _onControllerTick() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _loadVideo(int index, {bool autoPlay = true}) async {
    setState(() {
      _selectedIndex = index;
      _initializing = true;
      _videoError = null;
    });

    final VideoPlayerController? previous = _controller;
    previous?.removeListener(_onControllerTick);
    _controller = null;
    await previous?.dispose();

    final VideoPlayerController next = VideoPlayerController.networkUrl(
      Uri.parse(_videos[index].url),
      videoPlayerOptions: VideoPlayerOptions(
        mixWithOthers: false,
        allowBackgroundPlayback: true,
      ),
    );

    try {
      await next.initialize();
      next.addListener(_onControllerTick);
      if (!mounted) {
        next.removeListener(_onControllerTick);
        await next.dispose();
        return;
      }
      setState(() {
        _controller = next;
        _initializing = false;
      });
      if (autoPlay) {
        await widget.audioHandler.pause();
        await next.play();
      }
    } catch (e) {
      await next.dispose();
      if (!mounted) {
        return;
      }
      setState(() {
        _initializing = false;
        _videoError = 'ไม่สามารถโหลดสื่อได้: $e';
      });
    }
  }

  Future<void> _togglePlayback() async {
    final VideoPlayerController? controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return;
    }
    if (controller.value.isPlaying) {
      await controller.pause();
    } else {
      await widget.audioHandler.pause();
      await controller.play();
    }
  }

  Future<void> _skipBy(int delta) async {
    final int nextIndex =
        (_selectedIndex + delta + _videos.length) % _videos.length;
    final bool wasPlaying = _controller?.value.isPlaying ?? true;
    await _loadVideo(nextIndex, autoPlay: wasPlaying);
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<DrivingTelemetry>(
      valueListenable: widget.drivingStateService.telemetry,
      builder: (BuildContext context, DrivingTelemetry telemetry, _) {
        if (widget.isFullscreen) {
          return _buildFullscreenView(telemetry);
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
                      child: _buildPlayerCard(telemetry, expandToFill: true),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 4,
                      child: Column(
                        children: <Widget>[
                          if (kDebugMode) ...<Widget>[
                            _CompactDebugSpeedStrip(
                              telemetry: telemetry,
                              onSpeedChanged:
                                  widget.drivingStateService.setDebugSpeedKmh,
                              onTapSettings: widget.onOpenControlSheet,
                            ),
                            const SizedBox(height: 8),
                          ],
                          Expanded(
                            child: ListView(
                              children: _buildPlaylistItems(telemetry),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }

            return ListView(
              padding: const EdgeInsets.all(14),
              children: <Widget>[
                _buildPlayerCard(telemetry, expandToFill: false),
                const SizedBox(height: 10),
                if (kDebugMode) ...<Widget>[
                  _CompactDebugSpeedStrip(
                    telemetry: telemetry,
                    onSpeedChanged: widget.drivingStateService.setDebugSpeedKmh,
                    onTapSettings: widget.onOpenControlSheet,
                  ),
                  const SizedBox(height: 10),
                ],
                ..._buildPlaylistItems(telemetry),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildFullscreenView(DrivingTelemetry telemetry) {
    final VideoPlayerController? controller = _controller;
    final bool initialized = controller?.value.isInitialized ?? false;
    final bool isPlaying = controller?.value.isPlaying ?? false;
    final _SampleVideo current = _videos[_selectedIndex];

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        if (telemetry.shouldShowVideo && initialized && controller != null)
          Center(
            child: AspectRatio(
              aspectRatio: controller.value.aspectRatio,
              child: VideoPlayer(controller),
            ),
          )
        else
          _AudioOnlyCoverSurface(
            title: current.title,
            artist: current.artist,
            isPlaying: isPlaying,
            telemetry: telemetry,
          ),
        Positioned(
          top: 12,
          right: 12,
          child: Material(
            color: Colors.black54,
            borderRadius: BorderRadius.circular(24),
            child: IconButton(
              tooltip: 'ออกจากเต็มจอ',
              icon: const Icon(Icons.fullscreen_exit_rounded,
                  color: Colors.white),
              onPressed: widget.onToggleFullscreen,
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 12,
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(30),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  IconButton(
                    icon: const Icon(Icons.skip_previous_rounded,
                        color: Colors.white),
                    onPressed: () => _skipBy(-1),
                  ),
                  IconButton(
                    iconSize: 40,
                    icon: Icon(
                      isPlaying
                          ? Icons.pause_circle_filled_rounded
                          : Icons.play_circle_filled_rounded,
                      color: const Color(0xFF38BDF8),
                    ),
                    onPressed: _togglePlayback,
                  ),
                  IconButton(
                    icon: const Icon(Icons.skip_next_rounded,
                        color: Colors.white),
                    onPressed: () => _skipBy(1),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPlayerCard(
    DrivingTelemetry telemetry, {
    required bool expandToFill,
  }) {
    final _SampleVideo current = _videos[_selectedIndex];
    final VideoPlayerController? controller = _controller;
    final bool initialized = controller?.value.isInitialized ?? false;
    final bool isPlaying = controller?.value.isPlaying ?? false;

    final Widget visualLayer;
    if (_initializing) {
      visualLayer = const Center(child: CircularProgressIndicator());
    } else if (_videoError != null) {
      visualLayer = Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(Icons.error_outline, color: Colors.amber, size: 32),
              const SizedBox(height: 6),
              Text(_videoError!, textAlign: TextAlign.center, maxLines: 2),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () => _loadVideo(_selectedIndex),
                child: const Text('ลองโหลดใหม่'),
              ),
            ],
          ),
        ),
      );
    } else if (telemetry.shouldShowVideo && initialized && controller != null) {
      visualLayer = Stack(
        fit: StackFit.expand,
        children: <Widget>[
          Container(
            color: Colors.black,
            child: Center(
              child: AspectRatio(
                aspectRatio: controller.value.aspectRatio,
                child: VideoPlayer(controller),
              ),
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
                  icon: const Icon(Icons.fullscreen_rounded,
                      size: 20, color: Colors.white),
                  onPressed: widget.onToggleFullscreen,
                ),
              ),
            ),
        ],
      );
    } else {
      visualLayer = _AudioOnlyCoverSurface(
        title: current.title,
        artist: current.artist,
        isPlaying: isPlaying,
        telemetry: telemetry,
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF0E1627),
          border: Border.all(color: const Color(0xFF1E293B)),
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
                colors: const VideoProgressColors(
                  playedColor: Color(0xFF38BDF8),
                  bufferedColor: Colors.white24,
                  backgroundColor: Colors.white10,
                ),
              ),
            SizedBox(
              height: 54,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  IconButton(
                    iconSize: 28,
                    icon: const Icon(Icons.skip_previous_rounded),
                    onPressed: () => _skipBy(-1),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    iconSize: 44,
                    icon: Icon(
                      isPlaying
                          ? Icons.pause_circle_filled_rounded
                          : Icons.play_circle_filled_rounded,
                      color: const Color(0xFF38BDF8),
                    ),
                    onPressed: _togglePlayback,
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    iconSize: 28,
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

  List<Widget> _buildPlaylistItems(DrivingTelemetry telemetry) {
    return List<Widget>.generate(_videos.length, (int i) {
      final bool selected = i == _selectedIndex;
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _loadVideo(i, autoPlay: true),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: selected
                  ? const Color(0xFF0E2942)
                  : const Color(0xFF11192B),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected
                    ? const Color(0xFF38BDF8)
                    : const Color(0xFF1E293B),
              ),
            ),
            child: Row(
              children: <Widget>[
                Icon(
                  telemetry.shouldShowVideo
                      ? Icons.ondemand_video_rounded
                      : Icons.headphones_rounded,
                  size: 20,
                  color: selected ? const Color(0xFF38BDF8) : Colors.white54,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        _videos[i].title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        _videos[i].artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          color: Colors.white60,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    });
  }
}

class _AudioOnlyCoverSurface extends StatelessWidget {
  const _AudioOnlyCoverSurface({
    required this.title,
    required this.artist,
    required this.isPlaying,
    required this.telemetry,
  });

  final String title;
  final String artist;
  final bool isPlaying;
  final DrivingTelemetry telemetry;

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
          Container(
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
          const SizedBox(height: 12),
          Icon(
            isPlaying ? Icons.graphic_eq_rounded : Icons.music_note_rounded,
            size: 42,
            color: const Color(0xFF38BDF8),
          ),
          const SizedBox(height: 8),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
          ),
          Text(
            artist,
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
    required this.onSpeedChanged,
    this.onTapSettings,
  });

  final DrivingTelemetry telemetry;
  final ValueChanged<double?> onSpeedChanged;
  final VoidCallback? onTapSettings;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF11192B),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF1E293B)),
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
                  onTap: () => onSpeedChanged(0),
                ),
                _SpeedChip(
                  label: 'วิ่ง 25',
                  active: telemetry.speedKmh >= 15 && telemetry.speedKmh < 50,
                  onTap: () => onSpeedChanged(25),
                ),
                _SpeedChip(
                  label: '80 km/h',
                  active: telemetry.speedKmh >= 50,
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
              icon: const Icon(Icons.tune_rounded,
                  size: 18, color: Color(0xFF38BDF8)),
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
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: active ? const Color(0xFF0284C7) : const Color(0xFF1A253D),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w700,
            color: active ? Colors.white : Colors.white70,
          ),
        ),
      ),
    );
  }
}
