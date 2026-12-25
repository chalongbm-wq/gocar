import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../services/driving_state_service.dart';
import '../services/gocar_audio_handler.dart';

class _SampleVideo {
  const _SampleVideo({
    required this.title,
    required this.subtitle,
    required this.url,
  });

  final String title;
  final String subtitle;
  final String url;
}

/// Parked-Only video & rich media hub.
///
/// Enforces the official safety gate: video playback is unlocked ONLY when
/// [DrivingStateService.telemetry] confirms [DrivingSafetyState.parked].
/// The moment the vehicle begins moving, playback pauses and blanks out.
class ParkedMediaScreen extends StatefulWidget {
  const ParkedMediaScreen({
    super.key,
    required this.drivingStateService,
    required this.audioHandler,
  });

  final DrivingStateService drivingStateService;
  final GoCarAudioHandler audioHandler;

  @override
  State<ParkedMediaScreen> createState() => _ParkedMediaScreenState();
}

class _ParkedMediaScreenState extends State<ParkedMediaScreen> {
  static const List<_SampleVideo> _videos = <_SampleVideo>[
    _SampleVideo(
      title: 'Big Buck Bunny (Open Source HD)',
      subtitle: 'วิดีโอทดสอบสตรีม MP4 สำหรับโหมดจอดรถ',
      url:
          'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/BigBuckBunny.mp4',
    ),
    _SampleVideo(
      title: 'For Bigger Blazes (Demo Clip)',
      subtitle: 'คลิปสั้นทดสอบความลื่นไหลขณะจอดชาร์จ EV',
      url:
          'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/ForBiggerBlazes.mp4',
    ),
    _SampleVideo(
      title: 'Tears of Steel (Open Movie)',
      subtitle: 'Blender Foundation Open Source Stream',
      url:
          'https://commondatastorage.googleapis.com/gtv-videos-bucket/sample/TearsOfSteel.mp4',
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
    if (widget.drivingStateService.telemetry.value.isParked) {
      _loadVideo(0);
    }
  }

  @override
  void dispose() {
    widget.drivingStateService.telemetry.removeListener(_onDrivingStateChanged);
    _controller?.dispose();
    super.dispose();
  }

  void _onDrivingStateChanged() {
    final bool isParked = widget.drivingStateService.telemetry.value.isParked;
    if (!isParked) {
      // Immediately pause video whenever vehicle moves or state becomes unknown.
      _controller?.pause();
    } else if (_controller == null && !_initializing) {
      _loadVideo(_selectedIndex);
    }
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _loadVideo(int index) async {
    setState(() {
      _selectedIndex = index;
      _initializing = true;
      _videoError = null;
    });

    final VideoPlayerController? previous = _controller;
    _controller = null;
    await previous?.dispose();

    final VideoPlayerController next = VideoPlayerController.networkUrl(
      Uri.parse(_videos[index].url),
    );

    try {
      await next.initialize();
      if (!mounted) {
        await next.dispose();
        return;
      }
      setState(() {
        _controller = next;
        _initializing = false;
      });
    } catch (e) {
      await next.dispose();
      if (!mounted) {
        return;
      }
      setState(() {
        _initializing = false;
        _videoError = 'ไม่สามารถโหลดวิดีโอได้: $e';
      });
    }
  }

  Future<void> _toggleVideoPlayback() async {
    final VideoPlayerController? controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return;
    }
    if (!widget.drivingStateService.telemetry.value.isParked) {
      return;
    }

    if (controller.value.isPlaying) {
      await controller.pause();
    } else {
      // Pause background radio/music before starting video sound.
      await widget.audioHandler.pause();
      await controller.play();
    }
    if (mounted) {
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<DrivingTelemetry>(
      valueListenable: widget.drivingStateService.telemetry,
      builder: (BuildContext context, DrivingTelemetry telemetry, _) {
        final bool isParked = telemetry.isParked;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            _SafetyStatusCard(telemetry: telemetry),
            if (kDebugMode) ...<Widget>[
              const SizedBox(height: 10),
              _DebugSimulatorCard(
                telemetry: telemetry,
                onSelectParked: (bool parked) => widget.drivingStateService
                    .setDebugParkedOverride(parked),
              ),
            ],
            const SizedBox(height: 16),
            if (!isParked)
              const _SafetyLockoutBanner()
            else ...<Widget>[
              _buildVideoSurface(),
              const SizedBox(height: 16),
              const Text(
                'วิดีโอสำหรับรับชมขณะจอดรถ (Parked Only)',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              for (int i = 0; i < _videos.length; i++)
                Card(
                  color: i == _selectedIndex
                      ? const Color(0xFF0F2942)
                      : const Color(0xFF161E2E),
                  margin: const EdgeInsets.only(bottom: 10),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: i == _selectedIndex
                          ? const Color(0xFF38BDF8)
                          : Colors.white10,
                    ),
                  ),
                  child: ListTile(
                    leading: Icon(
                      Icons.ondemand_video_rounded,
                      color: i == _selectedIndex
                          ? const Color(0xFF38BDF8)
                          : Colors.white60,
                    ),
                    title: Text(_videos[i].title),
                    subtitle: Text(
                      _videos[i].subtitle,
                      style: const TextStyle(color: Colors.white60),
                    ),
                    onTap: () => _loadVideo(i),
                  ),
                ),
            ],
          ],
        );
      },
    );
  }

  Widget _buildVideoSurface() {
    if (_initializing) {
      return Container(
        height: 210,
        decoration: BoxDecoration(
          color: const Color(0xFF0F172A),
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_videoError != null) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: const Color(0xFF1E293B),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          children: <Widget>[
            const Icon(Icons.error_outline, color: Colors.amber, size: 36),
            const SizedBox(height: 8),
            Text(_videoError!, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => _loadVideo(_selectedIndex),
              child: const Text('ลองโหลดใหม่'),
            ),
          ],
        ),
      );
    }

    final VideoPlayerController? controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return const SizedBox.shrink();
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Container(
        color: Colors.black,
        child: Column(
          children: <Widget>[
            AspectRatio(
              aspectRatio: controller.value.aspectRatio,
              child: Stack(
                alignment: Alignment.center,
                children: <Widget>[
                  VideoPlayer(controller),
                  Material(
                    color: Colors.black38,
                    shape: const CircleBorder(),
                    child: IconButton(
                      iconSize: 48,
                      color: Colors.white,
                      icon: Icon(
                        controller.value.isPlaying
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                      ),
                      onPressed: _toggleVideoPlayback,
                    ),
                  ),
                ],
              ),
            ),
            VideoProgressIndicator(
              controller,
              allowScrubbing: true,
              colors: const VideoProgressColors(
                playedColor: Color(0xFF38BDF8),
                bufferedColor: Colors.white24,
                backgroundColor: Colors.white10,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SafetyStatusCard extends StatelessWidget {
  const _SafetyStatusCard({required this.telemetry});

  final DrivingTelemetry telemetry;

  @override
  Widget build(BuildContext context) {
    final bool isParked = telemetry.isParked;
    final Color accent =
        isParked ? const Color(0xFF4ADE80) : Colors.orangeAccent;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent.withValues(alpha: 0.5)),
      ),
      child: Row(
        children: <Widget>[
          Icon(
            isParked ? Icons.local_parking_rounded : Icons.speed_rounded,
            color: accent,
            size: 28,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  isParked
                      ? 'สถานะ: รถจอดสนิท (Parked / Gear P)'
                      : telemetry.state == DrivingSafetyState.moving
                          ? 'สถานะ: รถกำลังเคลื่อนที่ (${telemetry.speedKmh.toStringAsFixed(0)} กม./ชม.)'
                          : 'สถานะ: รอการยืนยันว่าจอดสนิท (Fail-Closed)',
                  style: TextStyle(fontWeight: FontWeight.w700, color: accent),
                ),
                const SizedBox(height: 2),
                Text(
                  'แหล่งสัญญาณ: ${telemetry.source}',
                  style: const TextStyle(fontSize: 12, color: Colors.white60),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DebugSimulatorCard extends StatelessWidget {
  const _DebugSimulatorCard({
    required this.telemetry,
    required this.onSelectParked,
  });

  final DrivingTelemetry telemetry;
  final ValueChanged<bool> onSelectParked;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: const Color(0xFF161E2E),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: <Widget>[
            const Expanded(
              child: Text(
                'จำลองสถานะรถ (Debug Mode เท่านั้น)',
                style: TextStyle(fontSize: 12, color: Colors.white70),
              ),
            ),
            SegmentedButton<bool>(
              segments: const <ButtonSegment<bool>>[
                ButtonSegment<bool>(value: true, label: Text('จอด (P)')),
                ButtonSegment<bool>(value: false, label: Text('ขับ (D)')),
              ],
              selected: <bool>{telemetry.isParked},
              onSelectionChanged: (Set<bool> values) {
                onSelectParked(values.first);
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _SafetyLockoutBanner extends StatelessWidget {
  const _SafetyLockoutBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xFF161E2E),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.orangeAccent.withValues(alpha: 0.45)),
      ),
      child: const Column(
        children: <Widget>[
          Icon(
            Icons.shield_rounded,
            size: 56,
            color: Colors.orangeAccent,
          ),
          SizedBox(height: 14),
          Text(
            'ล็อกโหมดวิดีโออัตโนมัติเพื่อความปลอดภัย',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
          SizedBox(height: 8),
          Text(
            'ตามเกณฑ์ความปลอดภัยของ Apple CarPlay และ Android Auto '
            'หน้าจอวิดีโอจะเปิดใช้งานได้เฉพาะตอนรถจอดสนิท (เกียร์ P) เท่านั้น\n\n'
            'คุณยังสามารถฟังวิทยุสด พอดแคสต์ และเพลงผ่านแท็บ "วิทยุ & เสียง" ได้ตามปกติครับ',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70, height: 1.5),
          ),
        ],
      ),
    );
  }
}
