import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/ev_station.dart';
import '../models/media_catalog.dart';
import '../services/carplay_bridge.dart';
import '../services/driving_state_service.dart';
import '../services/ev_station_repository.dart';
import '../services/gocar_audio_handler.dart';
import '../services/user_media_store.dart';
import 'car_browser_screen.dart';
import 'ev_stations_screen.dart';
import 'parked_media_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.audioHandler,
    required this.carPlayBridge,
    required this.userStore,
    required this.evRepository,
    required this.drivingStateService,
  });

  final GoCarAudioHandler audioHandler;
  final CarPlayBridge carPlayBridge;
  final UserMediaStore userStore;
  final EvStationDataSource evRepository;
  final DrivingStateService drivingStateService;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _navIndex = 0;
  int _audioCategoryIndex = 0;
  bool _isFullscreen = false;
  bool _refreshingRadio = false;
  String _searchQuery = '';
  List<MediaItem>? _searchResults;
  final TextEditingController _searchController = TextEditingController();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refreshRadio() async {
    setState(() => _refreshingRadio = true);
    final int count = await widget.audioHandler.refreshLiveStations();
    widget.carPlayBridge.notifyCatalogUpdated();
    if (!mounted) {
      return;
    }
    setState(() => _refreshingRadio = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          count > 0
              ? 'อัปเดตสถานีวิทยุสด $count สถานีแล้ว'
              : 'ใช้รายการสถานีสำรอง (Radio Browser API ไม่ตอบสนอง)',
        ),
      ),
    );
  }

  Future<void> _runSearch(String query) async {
    final String trimmed = query.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _searchQuery = '';
        _searchResults = null;
      });
      return;
    }
    setState(() => _searchQuery = trimmed);
    final List<MediaItem> matches = await widget.audioHandler.search(trimmed);
    if (!mounted || _searchQuery != trimmed) {
      return;
    }
    setState(() => _searchResults = matches);
  }

  Future<void> _openDrivingControlSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0E1627),
      showDragHandle: true,
      builder: (BuildContext sheetContext) {
        return ValueListenableBuilder<DrivingTelemetry>(
          valueListenable: widget.drivingStateService.telemetry,
          builder: (BuildContext context, DrivingTelemetry telemetry, _) {
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const Text(
                    'โหมดผู้ขับขี่ / ผู้โดยสาร & ความเร็วตัดภาพ',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<UserCarRole>(
                      segments: const <ButtonSegment<UserCarRole>>[
                        ButtonSegment<UserCarRole>(
                          value: UserCarRole.driver,
                          icon: Icon(Icons.directions_car_rounded),
                          label: Text('ผู้ขับขี่'),
                        ),
                        ButtonSegment<UserCarRole>(
                          value: UserCarRole.passenger,
                          icon: Icon(Icons.airline_seat_recline_normal_rounded),
                          label: Text('ผู้โดยสาร'),
                        ),
                      ],
                      selected: <UserCarRole>{telemetry.role},
                      onSelectionChanged: (Set<UserCarRole> selected) async {
                        final UserCarRole next = selected.first;
                        if (next == UserCarRole.passenger) {
                          final bool ok = await _confirmPassengerMode(context);
                          if (!ok) {
                            return;
                          }
                        }
                        await widget.drivingStateService.setRole(next);
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'ตัดภาพเมื่อความเร็วถึง: ${telemetry.speedCutoffKmh.toStringAsFixed(0)} กม./ชม.',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: DrivingStateService.speedCutoffPresets
                        .map((double kmh) {
                      final bool active =
                          (kmh - telemetry.speedCutoffKmh).abs() < 0.5;
                      return ChoiceChip(
                        label: Text('${kmh.toStringAsFixed(0)} กม./ชม.'),
                        selected: active,
                        onSelected: (_) => widget.drivingStateService
                            .setSpeedCutoffKmh(kmh),
                      );
                    }).toList(growable: false),
                  ),
                  if (kDebugMode) ...<Widget>[
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        const Text(
                          'จำลองความเร็วรถ (Debug)',
                          style: TextStyle(color: Colors.white70),
                        ),
                        Text(
                          '${telemetry.speedKmh.toStringAsFixed(0)} กม./ชม.',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF38BDF8),
                          ),
                        ),
                      ],
                    ),
                    Slider(
                      value: telemetry.speedKmh.clamp(0.0, 100.0),
                      min: 0,
                      max: 100,
                      divisions: 20,
                      activeColor: const Color(0xFF38BDF8),
                      onChanged: widget.drivingStateService.setDebugSpeedKmh,
                    ),
                    Wrap(
                      spacing: 8,
                      children: <Widget>[
                        ActionChip(
                          label: const Text('หยุด 0'),
                          onPressed: () =>
                              widget.drivingStateService.setDebugSpeedKmh(0),
                        ),
                        ActionChip(
                          label: const Text('ช้า 5'),
                          onPressed: () =>
                              widget.drivingStateService.setDebugSpeedKmh(5),
                        ),
                        ActionChip(
                          label: const Text('วิ่ง 25'),
                          onPressed: () =>
                              widget.drivingStateService.setDebugSpeedKmh(25),
                        ),
                        ActionChip(
                          label: const Text('ทางด่วน 80'),
                          onPressed: () =>
                              widget.drivingStateService.setDebugSpeedKmh(80),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<bool> _confirmPassengerMode(BuildContext context) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          backgroundColor: const Color(0xFF11192B),
          title: const Row(
            children: <Widget>[
              Icon(Icons.warning_amber_rounded, color: Colors.amber),
              SizedBox(width: 8),
              Text('ยืนยันโหมดผู้โดยสาร'),
            ],
          ),
          content: const Text(
            'คุณยืนยันว่าคุณเป็น "ผู้โดยสาร" ไม่ใช่ผู้ขับขี่ใช่หรือไม่?\n\n'
            'เพื่อความปลอดภัย ห้ามผู้ขับขี่รับชมวิดีโอหรือใช้งานเบราว์เซอร์ขณะรถเคลื่อนที่',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('ยกเลิก'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('ยืนยัน ฉันเป็นผู้โดยสาร'),
            ),
          ],
        );
      },
    );
    return confirmed == true;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        // Use sleek Left Car Dock on ANY landscape screen (e.g., Android Auto / Automotive OS)
        // to maximize vertical height for video & browser!
        final bool isLandscapeCar =
            constraints.maxWidth > constraints.maxHeight ||
                constraints.maxWidth >= 600;

        final Widget pages = IndexedStack(
          index: _navIndex,
          children: <Widget>[
            _buildAudioHub(isLandscapeCar),
            ParkedMediaScreen(
              drivingStateService: widget.drivingStateService,
              audioHandler: widget.audioHandler,
              isFullscreen: _isFullscreen,
              onToggleFullscreen: () =>
                  setState(() => _isFullscreen = !_isFullscreen),
              onOpenControlSheet: _openDrivingControlSheet,
            ),
            CarBrowserScreen(
              drivingStateService: widget.drivingStateService,
              isFullscreen: _isFullscreen,
              onToggleFullscreen: () =>
                  setState(() => _isFullscreen = !_isFullscreen),
              onSwitchToAudio: () => setState(() {
                _isFullscreen = false;
                _navIndex = 0;
              }),
              onOpenControlSheet: _openDrivingControlSheet,
            ),
            EvStationsScreen(
              repository: widget.evRepository,
              onStationsUpdated: (List<EvStation> stations) {
                widget.carPlayBridge.updateEvStations(stations);
              },
            ),
          ],
        );

        // Cinema Fullscreen mode: hide dock and mini-player for edge-to-edge display.
        if (_isFullscreen && (_navIndex == 1 || _navIndex == 2)) {
          return Scaffold(
            backgroundColor: Colors.black,
            body: SafeArea(child: pages),
          );
        }

        // Show Mini-Player only on Audio tab so Video, Browser, and EV Map get 100% screen height.
        final bool showMiniPlayer = _navIndex == 0;

        if (isLandscapeCar) {
          return Scaffold(
            body: SafeArea(
              child: Row(
                children: <Widget>[
                  _CarLeftDock(
                    selectedIndex: _navIndex,
                    drivingStateService: widget.drivingStateService,
                    onSelect: (int i) => setState(() {
                      _isFullscreen = false;
                      _navIndex = i;
                    }),
                    onTapDrivingPill: _openDrivingControlSheet,
                  ),
                  Expanded(
                    child: Column(
                      children: <Widget>[
                        Expanded(child: pages),
                        if (showMiniPlayer)
                          _MiniPlayerBar(
                            audioHandler: widget.audioHandler,
                            userStore: widget.userStore,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        }

        // Portrait phone layout
        return Scaffold(
          body: SafeArea(
            bottom: false,
            child: Column(
              children: <Widget>[
                _buildCompactPhoneTopBar(),
                Expanded(child: pages),
                if (showMiniPlayer)
                  _MiniPlayerBar(
                    audioHandler: widget.audioHandler,
                    userStore: widget.userStore,
                  ),
              ],
            ),
          ),
          bottomNavigationBar: NavigationBar(
            selectedIndex: _navIndex,
            height: 62,
            backgroundColor: const Color(0xFF0A101F),
            indicatorColor: const Color(0xFF38BDF8).withValues(alpha: 0.2),
            onDestinationSelected: (int index) => setState(() {
              _isFullscreen = false;
              _navIndex = index;
            }),
            destinations: const <NavigationDestination>[
              NavigationDestination(
                icon: Icon(Icons.radio_outlined),
                selectedIcon: Icon(Icons.radio_rounded),
                label: 'วิทยุ',
              ),
              NavigationDestination(
                icon: Icon(Icons.ondemand_video_outlined),
                selectedIcon: Icon(Icons.ondemand_video_rounded),
                label: 'วิดีโอ',
              ),
              NavigationDestination(
                icon: Icon(Icons.public_outlined),
                selectedIcon: Icon(Icons.public_rounded),
                label: 'เว็บ',
              ),
              NavigationDestination(
                icon: Icon(Icons.ev_station_outlined),
                selectedIcon: Icon(Icons.ev_station_rounded),
                label: 'ชาร์จ EV',
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildCompactPhoneTopBar() {
    const List<String> titles = <String>[
      'GoCar วิทยุ',
      'GoCar วิดีโอ',
      'GoCar เว็บ',
      'จุดชาร์จ EV',
    ];
    return Container(
      height: 50,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: const BoxDecoration(
        color: Color(0xFF0A101F),
        border: Border(bottom: BorderSide(color: Color(0xFF1E293B))),
      ),
      child: Row(
        children: <Widget>[
          const Icon(
            Icons.directions_car_filled_rounded,
            size: 20,
            color: Color(0xFF38BDF8),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              titles[_navIndex],
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ),
          _DrivingRolePill(
            drivingStateService: widget.drivingStateService,
            onTap: _openDrivingControlSheet,
          ),
        ],
      ),
    );
  }

  Widget _buildAudioHub(bool isLandscape) {
    const List<({String label, IconData icon})> tabs =
        <({String label, IconData icon})>[
      (label: 'วิทยุสด', icon: Icons.radio_rounded),
      (label: 'รายการโปรด', icon: Icons.favorite_rounded),
      (label: 'ฟังล่าสุด', icon: Icons.history_rounded),
      (label: 'พอดแคสต์ & เพลง', icon: Icons.music_note_rounded),
    ];

    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
          child: Row(
            children: <Widget>[
              Expanded(
                child: SizedBox(
                  height: 42,
                  child: TextField(
                    controller: _searchController,
                    textInputAction: TextInputAction.search,
                    onSubmitted: _runSearch,
                    style: const TextStyle(fontSize: 14),
                    decoration: InputDecoration(
                      hintText: 'ค้นหาสถานีวิทยุไทย / สากล...',
                      hintStyle: const TextStyle(color: Colors.white38),
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        size: 20,
                        color: Color(0xFF38BDF8),
                      ),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.close_rounded, size: 18),
                              onPressed: () {
                                _searchController.clear();
                                _runSearch('');
                              },
                            )
                          : null,
                      filled: true,
                      fillColor: const Color(0xFF11192B),
                      contentPadding: const EdgeInsets.symmetric(vertical: 0),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(22),
                        borderSide: const BorderSide(color: Color(0xFF1E293B)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(22),
                        borderSide: const BorderSide(color: Color(0xFF1E293B)),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'อัปเดตสถานีวิทยุไทยสด',
                style: IconButton.styleFrom(
                  backgroundColor: const Color(0xFF11192B),
                  minimumSize: const Size(42, 42),
                ),
                icon: _refreshingRadio
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.sync_rounded, size: 20),
                onPressed: _refreshingRadio ? null : _refreshRadio,
              ),
            ],
          ),
        ),
        if (_searchResults == null)
          SizedBox(
            height: 42,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              scrollDirection: Axis.horizontal,
              itemCount: tabs.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (BuildContext context, int i) {
                final bool selected = i == _audioCategoryIndex;
                return ChoiceChip(
                  avatar: Icon(
                    tabs[i].icon,
                    size: 15,
                    color: selected ? Colors.white : const Color(0xFF38BDF8),
                  ),
                  label: Text(
                    tabs[i].label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: selected ? Colors.white : Colors.white70,
                    ),
                  ),
                  selected: selected,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _audioCategoryIndex = i),
                );
              },
            ),
          ),
        const SizedBox(height: 6),
        Expanded(
          child: _searchResults != null
              ? _MediaItemGridOrList(
                  items: _searchResults!,
                  emptyText: 'ไม่พบสถานีที่ตรงกับ "$_searchQuery"',
                  audioHandler: widget.audioHandler,
                  userStore: widget.userStore,
                  isWide: isLandscape,
                  playDirectly: true,
                )
              : _buildCategoryBody(isLandscape),
        ),
      ],
    );
  }

  Widget _buildCategoryBody(bool isWide) {
    switch (_audioCategoryIndex) {
      case 0:
        return ValueListenableBuilder<List<MediaItem>>(
          valueListenable: GoCarCatalog.liveRadioNotifier,
          builder: (_, List<MediaItem> stations, __) => _MediaItemGridOrList(
            items: stations,
            emptyText: 'ยังไม่มีสถานีวิทยุ',
            audioHandler: widget.audioHandler,
            userStore: widget.userStore,
            isWide: isWide,
          ),
        );
      case 1:
        return ValueListenableBuilder<List<MediaItem>>(
          valueListenable: widget.userStore.favorites,
          builder: (_, List<MediaItem> favs, __) => _MediaItemGridOrList(
            items: favs,
            emptyText:
                'แตะไอคอนหัวใจที่สถานีหรือเพลงเพื่อเพิ่มในรายการโปรด\n(ซิงก์ขึ้นหน้าจอรถยนต์อัตโนมัติ)',
            audioHandler: widget.audioHandler,
            userStore: widget.userStore,
            isWide: isWide,
          ),
        );
      case 2:
        return ValueListenableBuilder<List<MediaItem>>(
          valueListenable: widget.userStore.recents,
          builder: (_, List<MediaItem> recents, __) => _MediaItemGridOrList(
            items: recents,
            emptyText: 'ประวัติการฟังล่าสุดจะปรากฏที่นี่',
            audioHandler: widget.audioHandler,
            userStore: widget.userStore,
            isWide: isWide,
          ),
        );
      default:
        return _MediaItemGridOrList(
          items: GoCarCatalog.curatedItems,
          emptyText: 'ยังไม่มีรายการ',
          audioHandler: widget.audioHandler,
          userStore: widget.userStore,
          isWide: isWide,
        );
    }
  }
}

class _DrivingRolePill extends StatelessWidget {
  const _DrivingRolePill({
    required this.drivingStateService,
    required this.onTap,
  });

  final DrivingStateService drivingStateService;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<DrivingTelemetry>(
      valueListenable: drivingStateService.telemetry,
      builder: (_, DrivingTelemetry telemetry, __) {
        final Color badgeColor = telemetry.shouldShowVideo
            ? const Color(0xFF34D399)
            : Colors.orangeAccent;

        return InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: badgeColor.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: badgeColor.withValues(alpha: 0.65)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  telemetry.role == UserCarRole.passenger
                      ? Icons.airline_seat_recline_normal_rounded
                      : Icons.speed_rounded,
                  size: 14,
                  color: badgeColor,
                ),
                const SizedBox(width: 5),
                Text(
                  telemetry.role == UserCarRole.passenger
                      ? 'ผู้โดยสาร'
                      : '${telemetry.speedKmh.toStringAsFixed(0)} กม./ชม.',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: badgeColor,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _CarLeftDock extends StatelessWidget {
  const _CarLeftDock({
    required this.selectedIndex,
    required this.drivingStateService,
    required this.onSelect,
    required this.onTapDrivingPill,
  });

  final int selectedIndex;
  final DrivingStateService drivingStateService;
  final ValueChanged<int> onSelect;
  final VoidCallback onTapDrivingPill;

  static const List<({String label, IconData icon})> _items =
      <({String label, IconData icon})>[
    (label: 'วิทยุ', icon: Icons.radio_rounded),
    (label: 'วิดีโอ', icon: Icons.ondemand_video_rounded),
    (label: 'เว็บ', icon: Icons.public_rounded),
    (label: 'ชาร์จ EV', icon: Icons.ev_station_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 72,
      decoration: const BoxDecoration(
        color: Color(0xFF0A101F),
        border: Border(right: BorderSide(color: Color(0xFF1E293B))),
      ),
      child: Column(
        children: <Widget>[
          const SizedBox(height: 8),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: List<Widget>.generate(_items.length, (int i) {
                final bool active = i == selectedIndex;
                return InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => onSelect(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: 60,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      gradient: active
                          ? LinearGradient(
                              colors: <Color>[
                                const Color(0xFF0284C7).withValues(alpha: 0.35),
                                const Color(0xFF38BDF8).withValues(alpha: 0.16),
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            )
                          : null,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: active
                            ? const Color(0xFF38BDF8).withValues(alpha: 0.85)
                            : Colors.transparent,
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          _items[i].icon,
                          size: 22,
                          color: active
                              ? const Color(0xFF38BDF8)
                              : Colors.white54,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _items[i].label,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight:
                                active ? FontWeight.w700 : FontWeight.w500,
                            color: active ? Colors.white : Colors.white54,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ),
          ),
          ValueListenableBuilder<DrivingTelemetry>(
            valueListenable: drivingStateService.telemetry,
            builder: (_, DrivingTelemetry telemetry, __) {
              final Color c = telemetry.shouldShowVideo
                  ? const Color(0xFF34D399)
                  : Colors.orangeAccent;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: onTapDrivingPill,
                  child: Container(
                    width: 60,
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    decoration: BoxDecoration(
                      color: c.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: c.withValues(alpha: 0.6)),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          telemetry.role == UserCarRole.passenger
                              ? Icons.airline_seat_recline_normal_rounded
                              : Icons.speed_rounded,
                          size: 16,
                          color: c,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          telemetry.role == UserCarRole.passenger
                              ? 'ผู้โดยสาร'
                              : '${telemetry.speedKmh.toStringAsFixed(0)} km/h',
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            color: c,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _MediaItemGridOrList extends StatelessWidget {
  const _MediaItemGridOrList({
    required this.items,
    required this.emptyText,
    required this.audioHandler,
    required this.userStore,
    required this.isWide,
    this.playDirectly = false,
  });

  final List<MediaItem> items;
  final String emptyText;
  final GoCarAudioHandler audioHandler;
  final UserMediaStore userStore;
  final bool isWide;
  final bool playDirectly;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Text(
            emptyText,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white60, height: 1.5),
          ),
        ),
      );
    }

    return StreamBuilder<MediaItem?>(
      stream: audioHandler.mediaItem,
      builder: (BuildContext context, AsyncSnapshot<MediaItem?> itemSnap) {
        final String? currentId = itemSnap.data?.id;
        return StreamBuilder<PlaybackState>(
          stream: audioHandler.playbackState,
          builder: (BuildContext context, AsyncSnapshot<PlaybackState> stateSnap) {
            final bool isPlaying = stateSnap.data?.playing ?? false;
            return ValueListenableBuilder<List<MediaItem>>(
              valueListenable: userStore.favorites,
              builder: (_, __, ___) {
                if (isWide) {
                  return GridView.builder(
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
                    itemCount: items.length,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                      mainAxisExtent: 74,
                    ),
                    itemBuilder: (BuildContext context, int index) {
                      return _buildTrackTile(
                        items[index],
                        currentId: currentId,
                        isPlaying: isPlaying,
                      );
                    },
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (BuildContext context, int index) {
                    return _buildTrackTile(
                      items[index],
                      currentId: currentId,
                      isPlaying: isPlaying,
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildTrackTile(
    MediaItem item, {
    required String? currentId,
    required bool isPlaying,
  }) {
    final bool isSelected = item.id == currentId;
    final bool isLive = item.extras?['isLive'] == true;
    final bool fav = userStore.isFavorite(item.id);

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () {
        if (isSelected && isPlaying) {
          audioHandler.pause();
        } else if (isSelected) {
          audioHandler.play();
        } else if (playDirectly) {
          audioHandler.playMediaItemDirect(item);
        } else {
          audioHandler.playFromMediaId(item.id);
        }
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? const Color(0xFF0E2942)
              : const Color(0xFF11192B),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected
                ? const Color(0xFF38BDF8)
                : const Color(0xFF1E293B),
            width: isSelected ? 1.5 : 1,
          ),
        ),
        child: Row(
          children: <Widget>[
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                gradient: isSelected
                    ? const LinearGradient(
                        colors: <Color>[Color(0xFF0284C7), Color(0xFF38BDF8)],
                      )
                    : null,
                color: isSelected ? null : const Color(0xFF1A253D),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                isSelected && isPlaying
                    ? Icons.equalizer_rounded
                    : (isLive ? Icons.radio_rounded : Icons.music_note_rounded),
                size: 20,
                color: isSelected ? Colors.white : const Color(0xFF38BDF8),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    item.artist ?? item.album ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: Colors.white60),
                  ),
                ],
              ),
            ),
            if (isLive)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.redAccent.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: Colors.redAccent.withValues(alpha: 0.8),
                  ),
                ),
                child: const Text(
                  'LIVE',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    color: Colors.redAccent,
                  ),
                ),
              ),
            IconButton(
              iconSize: 20,
              icon: Icon(
                fav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                color: fav ? Colors.pinkAccent : Colors.white38,
              ),
              onPressed: () => userStore.toggleFavorite(item),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniPlayerBar extends StatelessWidget {
  const _MiniPlayerBar({
    required this.audioHandler,
    required this.userStore,
  });

  final GoCarAudioHandler audioHandler;
  final UserMediaStore userStore;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<MediaItem?>(
      stream: audioHandler.mediaItem,
      builder: (BuildContext context, AsyncSnapshot<MediaItem?> itemSnap) {
        final MediaItem? item = itemSnap.data;
        if (item == null) {
          return const SizedBox.shrink();
        }

        return StreamBuilder<PlaybackState>(
          stream: audioHandler.playbackState,
          builder: (BuildContext context, AsyncSnapshot<PlaybackState> stateSnap) {
            final PlaybackState? state = stateSnap.data;
            final bool playing = state?.playing ?? false;
            final bool loading =
                state?.processingState == AudioProcessingState.loading ||
                    state?.processingState == AudioProcessingState.buffering;

            return InkWell(
              onTap: () => _openFullPlayer(context),
              child: Container(
                height: 58,
                decoration: const BoxDecoration(
                  color: Color(0xFF0E1729),
                  border: Border(top: BorderSide(color: Color(0xFF1E293B))),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Row(
                  children: <Widget>[
                    const Icon(
                      Icons.graphic_eq_rounded,
                      color: Color(0xFF38BDF8),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            item.artist ?? item.album ?? '',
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
                    IconButton(
                      iconSize: 24,
                      icon: const Icon(Icons.skip_previous_rounded),
                      onPressed: audioHandler.skipToPrevious,
                    ),
                    if (loading)
                      const Padding(
                        padding: EdgeInsets.all(8),
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                      )
                    else
                      IconButton(
                        iconSize: 34,
                        icon: Icon(
                          playing
                              ? Icons.pause_circle_filled_rounded
                              : Icons.play_circle_filled_rounded,
                          color: const Color(0xFF38BDF8),
                        ),
                        onPressed:
                            playing ? audioHandler.pause : audioHandler.play,
                      ),
                    IconButton(
                      iconSize: 24,
                      icon: const Icon(Icons.skip_next_rounded),
                      onPressed: audioHandler.skipToNext,
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _openFullPlayer(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0E1627),
      showDragHandle: true,
      builder: (_) => _FullNowPlayingSheet(
        audioHandler: audioHandler,
        userStore: userStore,
      ),
    );
  }
}

class _FullNowPlayingSheet extends StatelessWidget {
  const _FullNowPlayingSheet({
    required this.audioHandler,
    required this.userStore,
  });

  final GoCarAudioHandler audioHandler;
  final UserMediaStore userStore;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<MediaItem?>(
      stream: audioHandler.mediaItem,
      builder: (BuildContext context, AsyncSnapshot<MediaItem?> itemSnap) {
        final MediaItem? item = itemSnap.data;
        if (item == null) {
          return const SizedBox.shrink();
        }
        final bool isLive = item.extras?['isLive'] == true;

        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 6, 24, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                item.title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                item.artist ?? item.album ?? '',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white60),
              ),
              const SizedBox(height: 14),
              if (!isLive)
                StreamBuilder<PositionData>(
                  stream: audioHandler.positionDataStream,
                  builder: (
                    BuildContext context,
                    AsyncSnapshot<PositionData> snap,
                  ) {
                    final PositionData data = snap.data ??
                        const PositionData(
                          position: Duration.zero,
                          bufferedPosition: Duration.zero,
                          duration: Duration.zero,
                        );
                    final double maxMs = data.duration.inMilliseconds
                        .toDouble()
                        .clamp(1, double.infinity);
                    final double posMs = data.position.inMilliseconds
                        .toDouble()
                        .clamp(0, maxMs);

                    return Slider(
                      value: posMs,
                      max: maxMs,
                      activeColor: const Color(0xFF38BDF8),
                      onChanged: (double value) {
                        audioHandler.seek(
                          Duration(milliseconds: value.round()),
                        );
                      },
                    );
                  },
                ),
              StreamBuilder<PlaybackState>(
                stream: audioHandler.playbackState,
                builder: (_, AsyncSnapshot<PlaybackState> stateSnap) {
                  final bool playing = stateSnap.data?.playing ?? false;
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      IconButton(
                        iconSize: 32,
                        icon: const Icon(Icons.skip_previous_rounded),
                        onPressed: audioHandler.skipToPrevious,
                      ),
                      const SizedBox(width: 10),
                      IconButton(
                        iconSize: 60,
                        icon: Icon(
                          playing
                              ? Icons.pause_circle_filled_rounded
                              : Icons.play_circle_filled_rounded,
                          color: const Color(0xFF38BDF8),
                        ),
                        onPressed:
                            playing ? audioHandler.pause : audioHandler.play,
                      ),
                      const SizedBox(width: 10),
                      IconButton(
                        iconSize: 32,
                        icon: const Icon(Icons.skip_next_rounded),
                        onPressed: audioHandler.skipToNext,
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }
}
