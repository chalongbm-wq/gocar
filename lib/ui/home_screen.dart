import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';

import '../models/ev_station.dart';
import '../models/media_catalog.dart';
import '../services/carplay_bridge.dart';
import '../services/driving_state_service.dart';
import '../services/ev_station_repository.dart';
import '../services/gocar_audio_handler.dart';
import '../services/user_media_store.dart';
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
              : 'ใช้รายการสถานีสำรอง (ไม่สามารถเชื่อมต่อ Radio Browser API)',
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Row(
          children: <Widget>[
            Icon(Icons.directions_car_filled_rounded, color: Color(0xFF38BDF8)),
            SizedBox(width: 10),
            Text(
              'GoCar',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        actions: <Widget>[
          ValueListenableBuilder<bool>(
            valueListenable: widget.carPlayBridge.isCarPlayConnected,
            builder: (BuildContext context, bool connected, _) {
              if (!connected) {
                return const SizedBox.shrink();
              }
              return Container(
                margin: const EdgeInsets.only(right: 6),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF0EA5E9).withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFF38BDF8)),
                ),
                child: const Text('CarPlay', style: TextStyle(fontSize: 12)),
              );
            },
          ),
          if (_navIndex == 0)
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
          IconButton(
            tooltip: 'ข้อมูลการเชื่อมต่อรถ',
            icon: const Icon(Icons.info_outline_rounded),
            onPressed: () => _showCarInfoSheet(context),
          ),
        ],
      ),
      body: IndexedStack(
        index: _navIndex,
        children: <Widget>[
          _buildAudioHub(),
          EvStationsScreen(
            repository: widget.evRepository,
            onStationsUpdated: (List<EvStation> stations) {
              widget.carPlayBridge.updateEvStations(stations);
            },
          ),
          ParkedMediaScreen(
            drivingStateService: widget.drivingStateService,
            audioHandler: widget.audioHandler,
          ),
        ],
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _MiniPlayerBar(
            audioHandler: widget.audioHandler,
            userStore: widget.userStore,
          ),
          NavigationBar(
            selectedIndex: _navIndex,
            backgroundColor: const Color(0xFF0F172A),
            indicatorColor: const Color(0xFF38BDF8).withValues(alpha: 0.22),
            onDestinationSelected: (int index) =>
                setState(() => _navIndex = index),
            destinations: const <NavigationDestination>[
              NavigationDestination(
                icon: Icon(Icons.radio_outlined),
                selectedIcon: Icon(Icons.radio_rounded),
                label: 'วิทยุ & เสียง',
              ),
              NavigationDestination(
                icon: Icon(Icons.ev_station_outlined),
                selectedIcon: Icon(Icons.ev_station_rounded),
                label: 'จุดชาร์จ EV',
              ),
              NavigationDestination(
                icon: Icon(Icons.local_parking_outlined),
                selectedIcon: Icon(Icons.local_parking_rounded),
                label: 'โหมดจอดรถ',
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAudioHub() {
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: TextField(
            controller: _searchController,
            textInputAction: TextInputAction.search,
            onSubmitted: _runSearch,
            decoration: InputDecoration(
              hintText: 'ค้นหาสถานีวิทยุไทย / สากล (Radio Browser API)...',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () {
                        _searchController.clear();
                        _runSearch('');
                      },
                    )
                  : null,
              filled: true,
              fillColor: const Color(0xFF161E2E),
              contentPadding: const EdgeInsets.symmetric(vertical: 0),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        if (_searchResults != null)
          Expanded(
            child: _MediaItemList(
              items: _searchResults!,
              emptyText: 'ไม่พบสถานีที่ตรงกับ "$_searchQuery"',
              audioHandler: widget.audioHandler,
              userStore: widget.userStore,
              playDirectly: true,
            ),
          )
        else
          Expanded(
            child: DefaultTabController(
              length: 4,
              child: Column(
                children: <Widget>[
                  const TabBar(
                    isScrollable: true,
                    tabAlignment: TabAlignment.start,
                    indicatorColor: Color(0xFF38BDF8),
                    tabs: <Widget>[
                      Tab(text: 'วิทยุสด'),
                      Tab(text: 'รายการโปรด'),
                      Tab(text: 'ฟังล่าสุด'),
                      Tab(text: 'พอดแคสต์ & เพลง'),
                    ],
                  ),
                  Expanded(
                    child: TabBarView(
                      children: <Widget>[
                        ValueListenableBuilder<List<MediaItem>>(
                          valueListenable: GoCarCatalog.liveRadioNotifier,
                          builder: (_, List<MediaItem> stations, __) =>
                              _MediaItemList(
                            items: stations,
                            emptyText: 'ยังไม่มีสถานีวิทยุ',
                            audioHandler: widget.audioHandler,
                            userStore: widget.userStore,
                          ),
                        ),
                        ValueListenableBuilder<List<MediaItem>>(
                          valueListenable: widget.userStore.favorites,
                          builder: (_, List<MediaItem> favs, __) =>
                              _MediaItemList(
                            items: favs,
                            emptyText:
                                'แตะไอคอนหัวใจที่สถานีหรือเพลงเพื่อเพิ่มในรายการโปรด\n(จะซิงก์ขึ้น Android Auto และ CarPlay อัตโนมัติ)',
                            audioHandler: widget.audioHandler,
                            userStore: widget.userStore,
                          ),
                        ),
                        ValueListenableBuilder<List<MediaItem>>(
                          valueListenable: widget.userStore.recents,
                          builder: (_, List<MediaItem> recents, __) =>
                              _MediaItemList(
                            items: recents,
                            emptyText: 'ประวัติการฟังล่าสุดจะปรากฏที่นี่',
                            audioHandler: widget.audioHandler,
                            userStore: widget.userStore,
                          ),
                        ),
                        _MediaItemList(
                          items: GoCarCatalog.curatedItems,
                          emptyText: 'ยังไม่มีรายการ',
                          audioHandler: widget.audioHandler,
                          userStore: widget.userStore,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  void _showCarInfoSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext context) {
        return const Padding(
          padding: EdgeInsets.fromLTRB(20, 4, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'GoCar — รองรับ CarPlay & Android Auto แบบถูกกฎ',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
              SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.radio_rounded, color: Color(0xFF38BDF8)),
                title: Text('1. Live Radio API + Favorites + Recent'),
                subtitle: Text(
                  'ดึงสถานีวิทยุไทย/สากลจาก Radio Browser API และซิงก์ 4 แท็บขึ้นจอรถอัตโนมัติ',
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading:
                    Icon(Icons.ev_station_rounded, color: Color(0xFF4ADE80)),
                title: Text('2. จุดชาร์จ EV ใกล้เคียง (POI)'),
                subtitle: Text(
                  'ใช้ OpenStreetMap Overpass / OpenChargeMap พร้อม Service POI ฝั่ง Native',
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(Icons.shield_rounded, color: Colors.orangeAccent),
                title: Text('3. โหมดจอดรถ (Parked-Only Safety Gate)'),
                subtitle: Text(
                  'เล่นวิดีโอได้เฉพาะเมื่อรถจอดสนิท (เกียร์ P / ความเร็ว < 3 กม./ชม.)',
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _MediaItemList extends StatelessWidget {
  const _MediaItemList({
    required this.items,
    required this.emptyText,
    required this.audioHandler,
    required this.userStore,
    this.playDirectly = false,
  });

  final List<MediaItem> items;
  final String emptyText;
  final GoCarAudioHandler audioHandler;
  final UserMediaStore userStore;
  final bool playDirectly;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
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
                return ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (BuildContext context, int index) {
                    final MediaItem item = items[index];
                    final bool isSelected = item.id == currentId;
                    final bool isLive = item.extras?['isLive'] == true;
                    final bool fav = userStore.isFavorite(item.id);

                    return Card(
                      color: isSelected
                          ? const Color(0xFF0F2942)
                          : const Color(0xFF161E2E),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(
                          color: isSelected
                              ? const Color(0xFF38BDF8)
                              : Colors.white10,
                        ),
                      ),
                      child: ListTile(
                        contentPadding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
                        leading: CircleAvatar(
                          radius: 22,
                          backgroundColor: isSelected
                              ? const Color(0xFF38BDF8)
                              : const Color(0xFF1E293B),
                          child: Icon(
                            isSelected && isPlaying
                                ? Icons.equalizer_rounded
                                : (isLive
                                    ? Icons.radio_rounded
                                    : Icons.music_note_rounded),
                            color: isSelected ? Colors.black : Colors.white70,
                          ),
                        ),
                        title: Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          item.artist ?? item.album ?? '',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white60),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            if (isLive)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.redAccent.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: Colors.redAccent),
                                ),
                                child: const Text(
                                  'LIVE',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.redAccent,
                                  ),
                                ),
                              )
                            else
                              Text(
                                _formatDuration(item.duration),
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.white54,
                                ),
                              ),
                            IconButton(
                              tooltip: fav
                                  ? 'นำออกจากรายการโปรด'
                                  : 'เพิ่มในรายการโปรด',
                              icon: Icon(
                                fav
                                    ? Icons.favorite_rounded
                                    : Icons.favorite_border_rounded,
                                color: fav ? Colors.pinkAccent : Colors.white54,
                              ),
                              onPressed: () => userStore.toggleFavorite(item),
                            ),
                          ],
                        ),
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
                      ),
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
                decoration: const BoxDecoration(
                  color: Color(0xFF131C31),
                  border: Border(top: BorderSide(color: Colors.white12)),
                ),
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                child: Row(
                  children: <Widget>[
                    const Icon(
                      Icons.graphic_eq_rounded,
                      color: Color(0xFF38BDF8),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            item.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          Text(
                            item.artist ?? item.album ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Colors.white60,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.skip_previous_rounded),
                      onPressed: audioHandler.skipToPrevious,
                    ),
                    if (loading)
                      const Padding(
                        padding: EdgeInsets.all(10),
                        child: SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        ),
                      )
                    else
                      IconButton(
                        iconSize: 32,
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
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 36),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Container(
                width: 132,
                height: 132,
                decoration: BoxDecoration(
                  color: const Color(0xFF1E293B),
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: const Color(0xFF38BDF8), width: 1.5),
                ),
                child: Icon(
                  isLive ? Icons.radio_rounded : Icons.album_rounded,
                  size: 60,
                  color: const Color(0xFF38BDF8),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  Flexible(
                    child: Text(
                      item.title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  ValueListenableBuilder<List<MediaItem>>(
                    valueListenable: userStore.favorites,
                    builder: (_, __, ___) {
                      final bool fav = userStore.isFavorite(item.id);
                      return IconButton(
                        icon: Icon(
                          fav
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          color: fav ? Colors.pinkAccent : Colors.white60,
                        ),
                        onPressed: () => userStore.toggleFavorite(item),
                      );
                    },
                  ),
                ],
              ),
              Text(
                item.artist ?? item.album ?? '',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white60),
              ),
              const SizedBox(height: 18),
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

                    return Column(
                      children: <Widget>[
                        Slider(
                          value: posMs,
                          max: maxMs,
                          activeColor: const Color(0xFF38BDF8),
                          onChanged: (double value) {
                            audioHandler.seek(
                              Duration(milliseconds: value.round()),
                            );
                          },
                        ),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: <Widget>[
                            Text(
                              _formatDuration(data.position),
                              style: const TextStyle(
                                  fontSize: 12, color: Colors.white60),
                            ),
                            Text(
                              _formatDuration(data.duration),
                              style: const TextStyle(
                                  fontSize: 12, color: Colors.white60),
                            ),
                          ],
                        ),
                      ],
                    );
                  },
                )
              else
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    '● กำลังถ่ายทอดสด (LIVE STREAM)',
                    style: TextStyle(
                      color: Colors.redAccent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              const SizedBox(height: 14),
              StreamBuilder<PlaybackState>(
                stream: audioHandler.playbackState,
                builder: (
                  BuildContext context,
                  AsyncSnapshot<PlaybackState> stateSnap,
                ) {
                  final bool playing = stateSnap.data?.playing ?? false;
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      IconButton(
                        iconSize: 32,
                        icon: const Icon(Icons.skip_previous_rounded),
                        onPressed: audioHandler.skipToPrevious,
                      ),
                      if (!isLive)
                        IconButton(
                          iconSize: 30,
                          icon: const Icon(Icons.replay_10_rounded),
                          onPressed: audioHandler.rewind,
                        ),
                      const SizedBox(width: 8),
                      IconButton(
                        iconSize: 62,
                        icon: Icon(
                          playing
                              ? Icons.pause_circle_filled_rounded
                              : Icons.play_circle_filled_rounded,
                          color: const Color(0xFF38BDF8),
                        ),
                        onPressed:
                            playing ? audioHandler.pause : audioHandler.play,
                      ),
                      const SizedBox(width: 8),
                      if (!isLive)
                        IconButton(
                          iconSize: 30,
                          icon: const Icon(Icons.forward_10_rounded),
                          onPressed: audioHandler.fastForward,
                        ),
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

String _formatDuration(Duration? duration) {
  if (duration == null || duration == Duration.zero) {
    return '--:--';
  }
  final int minutes = duration.inMinutes;
  final int seconds = duration.inSeconds.remainder(60);
  return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
}
