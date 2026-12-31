import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/ev_station.dart';
import '../models/launcher_config.dart';
import '../models/media_catalog.dart';
import '../services/carplay_bridge.dart';
import '../services/driving_state_service.dart';
import '../services/ev_station_repository.dart';
import '../services/gocar_audio_handler.dart';
import '../services/unified_media_controller.dart';
import '../services/user_media_store.dart';
import 'car_browser_screen.dart';
import 'car_launcher_screen.dart';
import 'ev_stations_screen.dart';
import 'parked_media_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.audioHandler,
    required this.unifiedMediaController,
    required this.carPlayBridge,
    required this.userStore,
    required this.evRepository,
    required this.drivingStateService,
    required this.launcherConfigStore,
    required this.themeModeNotifier,
  });

  final GoCarAudioHandler audioHandler;
  final UnifiedMediaController unifiedMediaController;
  final CarPlayBridge carPlayBridge;
  final UserMediaStore userStore;
  final EvStationDataSource evRepository;
  final DrivingStateService drivingStateService;
  final LauncherConfigStore launcherConfigStore;
  final ValueNotifier<ThemeMode> themeModeNotifier;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  // GlobalKey preserves IndexedStack + CarBrowserScreen + live WKWebView state
  // seamlessly across Portrait <-> Landscape rotation and Fullscreen toggles!
  final GlobalKey _pagesStackKey = GlobalKey();

  // Default to index 0 (3D Car Launcher) so opening GoCar shows the customizable cockpit!
  int _navIndex = 0;
  int _audioCategoryIndex = 0;
  bool _isFullscreen = false;
  bool _refreshingRadio = false;
  String _searchQuery = '';
  List<MediaItem>? _searchResults;
  final TextEditingController _searchController = TextEditingController();
  final ValueNotifier<String?> _browserUrlRequest = ValueNotifier<String?>(null);

  @override
  void dispose() {
    _searchController.dispose();
    _browserUrlRequest.dispose();
    super.dispose();
  }

  Future<void> _openRadioLibrarySheet(bool isLandscapeCar, bool isDark) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: isDark ? const Color(0xFF0E1627) : Colors.white,
      builder: (BuildContext ctx) {
        return FractionallySizedBox(
          heightFactor: 0.86,
          child: StatefulBuilder(
            builder: (BuildContext context, StateSetter setSheetState) {
              return Column(
                children: <Widget>[
                  Expanded(
                    child: _buildAudioHub(isLandscapeCar, isDark),
                  ),
                  _MiniPlayerBar(
                    audioHandler: widget.audioHandler,
                    userStore: widget.userStore,
                    isDark: isDark,
                  ),
                ],
              );
            },
          ),
        );
      },
    );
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
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? const Color(0xFF0E1627) : Colors.white,
      showDragHandle: true,
      builder: (BuildContext sheetContext) {
        return ValueListenableBuilder<DrivingTelemetry>(
          valueListenable: widget.drivingStateService.telemetry,
          builder: (BuildContext context, DrivingTelemetry telemetry, _) {
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 26),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Image.asset(
                          'assets/images/gocar_logo.png',
                          width: 30,
                          height: 30,
                          fit: BoxFit.cover,
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Text(
                        'ตั้งค่า GoCar',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  // Light / Dark Theme toggle
                  ValueListenableBuilder<ThemeMode>(
                    valueListenable: widget.themeModeNotifier,
                    builder: (_, ThemeMode mode, __) {
                      return Row(
                        children: <Widget>[
                          const Icon(Icons.palette_outlined, size: 20),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'ธีมหน้าจอ',
                              style: TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ),
                          SegmentedButton<ThemeMode>(
                            segments: const <ButtonSegment<ThemeMode>>[
                              ButtonSegment<ThemeMode>(
                                value: ThemeMode.light,
                                icon: Icon(Icons.light_mode_rounded, size: 16),
                                label: Text('สว่าง'),
                              ),
                              ButtonSegment<ThemeMode>(
                                value: ThemeMode.dark,
                                icon: Icon(Icons.dark_mode_rounded, size: 16),
                                label: Text('มืด'),
                              ),
                            ],
                            selected: <ThemeMode>{mode},
                            onSelectionChanged: (Set<ThemeMode> sel) {
                              widget.themeModeNotifier.value = sel.first;
                            },
                          ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'โหมดผู้ขับขี่ / ผู้โดยสาร',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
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
                        const Text('จำลองความเร็วรถ (Debug)'),
                        Text(
                          '${telemetry.speedKmh.toStringAsFixed(0)} กม./ชม.',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0284C7),
                          ),
                        ),
                      ],
                    ),
                    Slider(
                      value: telemetry.speedKmh.clamp(0.0, 100.0),
                      min: 0,
                      max: 100,
                      divisions: 20,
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
                  const SizedBox(height: 16),
                  const Divider(height: 1),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.privacy_tip_outlined, size: 20),
                    title: const Text(
                      'นโยบายความเป็นส่วนตัว (Privacy Policy)',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text(
                      'GoCar v1.6.3 • ไม่เก็บข้อมูลส่วนบุคคล',
                      style: TextStyle(fontSize: 11),
                    ),
                    trailing: const Icon(Icons.open_in_new_rounded, size: 17),
                    onTap: () {
                      launchUrl(
                        Uri.parse(
                          'https://chalongbm-wq.github.io/gocar/privacy-policy.html',
                        ),
                        mode: LaunchMode.externalApplication,
                      );
                    },
                  ),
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
    final bool isDark = Theme.of(context).brightness == Brightness.dark;

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool isLandscapeCar =
            constraints.maxWidth > constraints.maxHeight ||
                constraints.maxWidth >= 600;

        // 0: 3D Car Launcher (with 1-tap Radio sheet), 1: Browser, 2: Video, 3: EV Map
        final Widget pages = IndexedStack(
          key: _pagesStackKey,
          index: _navIndex,
          children: <Widget>[
            CarLauncherScreen(
              configStore: widget.launcherConfigStore,
              drivingStateService: widget.drivingStateService,
              unifiedMediaController: widget.unifiedMediaController,
              themeModeNotifier: widget.themeModeNotifier,
              isActive: _navIndex == 0,
              onOpenRadioSheet: () =>
                  _openRadioLibrarySheet(isLandscapeCar, isDark),
              onOpenBrowserUrl: (String url) {
                setState(() {
                  _isFullscreen = false;
                  _navIndex = 1;
                });
                _browserUrlRequest.value = url;
              },
              onSwitchTab: (int tabIdx) {
                setState(() {
                  _isFullscreen = false;
                  _navIndex = tabIdx;
                });
              },
            ),
            CarBrowserScreen(
              drivingStateService: widget.drivingStateService,
              unifiedMediaController: widget.unifiedMediaController,
              externalUrlRequest: _browserUrlRequest,
              isActive: _navIndex == 1,
              isFullscreen: _isFullscreen,
              onToggleFullscreen: () =>
                  setState(() => _isFullscreen = !_isFullscreen),
              onSwitchToAudio: () {
                setState(() {
                  _isFullscreen = false;
                  _navIndex = 0;
                });
                _openRadioLibrarySheet(isLandscapeCar, isDark);
              },
              onOpenControlSheet: _openDrivingControlSheet,
            ),
            ParkedMediaScreen(
              drivingStateService: widget.drivingStateService,
              audioHandler: widget.audioHandler,
              unifiedMediaController: widget.unifiedMediaController,
              isActive: _navIndex == 2,
              isFullscreen: _isFullscreen,
              onToggleFullscreen: () =>
                  setState(() => _isFullscreen = !_isFullscreen),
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

        if (_isFullscreen && (_navIndex == 1 || _navIndex == 2)) {
          return Scaffold(
            backgroundColor: Colors.black,
            body: SafeArea(child: pages),
          );
        }

        // Landscape Car Dashboard (Left Car Dock)
        if (isLandscapeCar) {
          return Scaffold(
            body: SafeArea(
              child: Row(
                children: <Widget>[
                  _CarLeftDock(
                    selectedIndex: _navIndex,
                    drivingStateService: widget.drivingStateService,
                    isDark: isDark,
                    onSelect: (int i) => setState(() {
                      _isFullscreen = false;
                      _navIndex = i;
                    }),
                    onTapSettings: _openDrivingControlSheet,
                  ),
                  Expanded(child: pages),
                ],
              ),
            ),
          );
        }

        // Portrait Phone Layout with Floating Liquid-Glass Pill Bottom Bar (matching Screenshot 2!)
        return Scaffold(
          body: SafeArea(
            child: Stack(
              children: <Widget>[
                Positioned.fill(child: pages),
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 10,
                  child: _FloatingPillNavBar(
                    selectedIndex: _navIndex,
                    isDark: isDark,
                    onSelect: (int i) {
                      if (i == 4) {
                        _openDrivingControlSheet();
                        return;
                      }
                      setState(() {
                        _isFullscreen = false;
                        _navIndex = i;
                      });
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildAudioHub(bool isLandscape, bool isDark) {
    const List<({String label, IconData icon})> tabs =
        <({String label, IconData icon})>[
      (label: 'วิทยุสด', icon: Icons.radio_rounded),
      (label: 'รายการโปรด', icon: Icons.favorite_rounded),
      (label: 'ฟังล่าสุด', icon: Icons.history_rounded),
      (label: 'พอดแคสต์ & เพลง', icon: Icons.music_note_rounded),
    ];

    final Color fieldFill =
        isDark ? const Color(0xFF11192B) : const Color(0xFFF2F2F7);
    final Color titleColor = isDark ? Colors.white : const Color(0xFF0F172A);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 14, 8),
          child: Row(
            children: <Widget>[
              ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: Image.asset(
                  'assets/images/gocar_logo.png',
                  width: isLandscape ? 28 : 34,
                  height: isLandscape ? 28 : 34,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'GoCar Radio',
                style: TextStyle(
                  fontSize: isLandscape ? 20 : 28,
                  fontWeight: FontWeight.w800,
                  color: titleColor,
                ),
              ),
              const Spacer(),
              IconButton(
                tooltip: 'อัปเดตสถานีวิทยุไทยสด',
                icon: _refreshingRadio
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.sync_rounded),
                onPressed: _refreshingRadio ? null : _refreshRadio,
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: SizedBox(
            height: 44,
            child: TextField(
              controller: _searchController,
              textInputAction: TextInputAction.search,
              onSubmitted: _runSearch,
              decoration: InputDecoration(
                hintText: 'ค้นหาสถานีวิทยุไทย / สากล...',
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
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
                fillColor: fieldFill,
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(22),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
        ),
        if (_searchResults == null)
          SizedBox(
            height: 42,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: tabs.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (BuildContext context, int i) {
                final bool selected = i == _audioCategoryIndex;
                return ChoiceChip(
                  avatar: Icon(tabs[i].icon, size: 15),
                  label: Text(
                    tabs[i].label,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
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
                  isDark: isDark,
                  playDirectly: true,
                )
              : _buildCategoryBody(isLandscape, isDark),
        ),
      ],
    );
  }

  Widget _buildCategoryBody(bool isWide, bool isDark) {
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
            isDark: isDark,
          ),
        );
      case 1:
        return ValueListenableBuilder<List<MediaItem>>(
          valueListenable: widget.userStore.favorites,
          builder: (_, List<MediaItem> favs, __) => _MediaItemGridOrList(
            items: favs,
            emptyText:
                'แตะไอคอนหัวใจที่สถานีหรือเพลงเพื่อเพิ่มในรายการโปรด\n(ซิงก์ขึ้น CarPlay / Android Auto อัตโนมัติ)',
            audioHandler: widget.audioHandler,
            userStore: widget.userStore,
            isWide: isWide,
            isDark: isDark,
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
            isDark: isDark,
          ),
        );
      default:
        return _MediaItemGridOrList(
          items: GoCarCatalog.curatedItems,
          emptyText: 'ยังไม่มีรายการ',
          audioHandler: widget.audioHandler,
          userStore: widget.userStore,
          isWide: isWide,
          isDark: isDark,
        );
    }
  }
}

/// Floating Liquid-Glass Rounded Pill Bottom Navigation Bar matching the iOS reference screenshot.
class _FloatingPillNavBar extends StatelessWidget {
  const _FloatingPillNavBar({
    required this.selectedIndex,
    required this.isDark,
    required this.onSelect,
  });

  final int selectedIndex;
  final bool isDark;
  final ValueChanged<int> onSelect;

  static const List<({String label, IconData icon})> _items =
      <({String label, IconData icon})>[
    (label: 'Home', icon: Icons.home_rounded),
    (label: 'Browser', icon: Icons.public_rounded),
    (label: 'Video', icon: Icons.ondemand_video_rounded),
    (label: 'EV Map', icon: Icons.ev_station_rounded),
    (label: 'Settings', icon: Icons.settings_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final Color barBg =
        isDark ? const Color(0xEB11192B) : const Color(0xFAFFFFFF);
    final Color borderColor =
        isDark ? const Color(0xFF26334D) : const Color(0xFFE5E7EB);
    final Color activePillBg =
        isDark ? const Color(0xFF1F2D45) : const Color(0xFFECEEF2);
    const Color activeAccent = Color(0xFF16A34A);
    final Color inactiveColor =
        isDark ? Colors.white70 : const Color(0xFF111827);

    return Container(
      height: 66,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
      decoration: BoxDecoration(
        color: barBg,
        borderRadius: BorderRadius.circular(34),
        border: Border.all(color: borderColor, width: 1.2),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.12),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: List<Widget>.generate(_items.length, (int i) {
          final bool active = i == selectedIndex;
          return Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(28),
              onTap: () => onSelect(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                decoration: BoxDecoration(
                  color: active ? activePillBg : Colors.transparent,
                  borderRadius: BorderRadius.circular(28),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: <Widget>[
                    Icon(
                      _items[i].icon,
                      size: 23,
                      color: active ? activeAccent : inactiveColor,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _items[i].label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                        color: active ? activeAccent : inactiveColor,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

class _CarLeftDock extends StatelessWidget {
  const _CarLeftDock({
    required this.selectedIndex,
    required this.drivingStateService,
    required this.isDark,
    required this.onSelect,
    required this.onTapSettings,
  });

  final int selectedIndex;
  final DrivingStateService drivingStateService;
  final bool isDark;
  final ValueChanged<int> onSelect;
  final VoidCallback onTapSettings;

  static const List<({String label, IconData icon})> _items =
      <({String label, IconData icon})>[
    (label: 'หน้าหลัก', icon: Icons.dashboard_rounded),
    (label: 'เว็บ', icon: Icons.public_rounded),
    (label: 'วิดีโอ', icon: Icons.ondemand_video_rounded),
    (label: 'ชาร์จ EV', icon: Icons.ev_station_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final Color bg = isDark ? const Color(0xFF0A101F) : const Color(0xFFF8FAFC);
    final Color border =
        isDark ? const Color(0xFF1E293B) : const Color(0xFFE5E7EB);
    final Color inactiveText = isDark ? Colors.white54 : const Color(0xFF475569);

    return Container(
      width: 72,
      decoration: BoxDecoration(
        color: bg,
        border: Border(right: BorderSide(color: border)),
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
                      color: active
                          ? const Color(0xFF16A34A).withValues(alpha: 0.16)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: active
                            ? const Color(0xFF16A34A)
                            : Colors.transparent,
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          _items[i].icon,
                          size: 22,
                          color:
                              active ? const Color(0xFF16A34A) : inactiveText,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _items[i].label,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight:
                                active ? FontWeight.w700 : FontWeight.w500,
                            color: active
                                ? const Color(0xFF16A34A)
                                : inactiveText,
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
                  ? const Color(0xFF16A34A)
                  : Colors.orangeAccent;
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: onTapSettings,
                  child: Container(
                    width: 60,
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    decoration: BoxDecoration(
                      color: c.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: c.withValues(alpha: 0.6)),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(Icons.settings_rounded, size: 16, color: c),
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
    required this.isDark,
    this.playDirectly = false,
  });

  final List<MediaItem> items;
  final String emptyText;
  final GoCarAudioHandler audioHandler;
  final UserMediaStore userStore;
  final bool isWide;
  final bool isDark;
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
            style: TextStyle(
              color: isDark ? Colors.white60 : Colors.black54,
              height: 1.5,
            ),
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
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    itemCount: items.length,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 10,
                      mainAxisSpacing: 10,
                      mainAxisExtent: 74,
                    ),
                    itemBuilder: (_, int i) => _buildTrackTile(
                      items[i],
                      currentId: currentId,
                      isPlaying: isPlaying,
                    ),
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, int i) => _buildTrackTile(
                    items[i],
                    currentId: currentId,
                    isPlaying: isPlaying,
                  ),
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

    final Color cardBg = isSelected
        ? (isDark ? const Color(0xFF0E2942) : const Color(0xFFECFDF5))
        : (isDark ? const Color(0xFF11192B) : Colors.white);
    final Color borderColor = isSelected
        ? const Color(0xFF16A34A)
        : (isDark ? const Color(0xFF1E293B) : const Color(0xFFE5E7EB));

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
          color: cardBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: borderColor, width: isSelected ? 1.5 : 1),
        ),
        child: Row(
          children: <Widget>[
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: isSelected
                    ? const Color(0xFF16A34A)
                    : (isDark
                        ? const Color(0xFF1A253D)
                        : const Color(0xFFF1F5F9)),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                isSelected && isPlaying
                    ? Icons.equalizer_rounded
                    : (isLive ? Icons.radio_rounded : Icons.music_note_rounded),
                size: 20,
                color: isSelected ? Colors.white : const Color(0xFF16A34A),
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
                    style: TextStyle(
                      fontSize: 11,
                      color: isDark ? Colors.white60 : Colors.black54,
                    ),
                  ),
                ],
              ),
            ),
            if (isLive)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.redAccent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: Colors.redAccent.withValues(alpha: 0.7),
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
                color: fav
                    ? Colors.pinkAccent
                    : (isDark ? Colors.white38 : Colors.black38),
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
    required this.isDark,
  });

  final GoCarAudioHandler audioHandler;
  final UserMediaStore userStore;
  final bool isDark;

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

            return Container(
              height: 58,
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF0E1729) : const Color(0xFFF8FAFC),
                border: Border(
                  top: BorderSide(
                    color: isDark
                        ? const Color(0xFF1E293B)
                        : const Color(0xFFE5E7EB),
                  ),
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: <Widget>[
                  const Icon(
                    Icons.graphic_eq_rounded,
                    color: Color(0xFF16A34A),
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
                          style: TextStyle(
                            fontSize: 11,
                            color: isDark ? Colors.white60 : Colors.black54,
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
                        color: const Color(0xFF16A34A),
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
            );
          },
        );
      },
    );
  }
}
