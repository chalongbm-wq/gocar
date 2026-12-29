import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/ev_station.dart';
import '../services/ev_station_repository.dart';
import '../services/place_search_service.dart';
import '../services/route_service.dart';

enum _ChargerFilter { all, dcFast, acPublic }

enum _MapLayerStyle { dark, street, satellite }

/// PlugShare / PugEV-style interactive EV Charging Map with:
/// - Area / Province search anywhere in Thailand (Nominatim + Quick Area chips)
/// - "Search This Area" pill when dragging the map
/// - EV Charging Brand filter (PTT PluZ, PEA VOLTA, EA Anywhere, EleXA, Tesla, RÊVER, EVolt, Altervim)
/// - Built-in Turn-by-Turn road routing HUD (`OsrmRouteService`)
class EvStationsScreen extends StatefulWidget {
  const EvStationsScreen({
    super.key,
    required this.repository,
    this.onStationsUpdated,
  });

  final EvStationDataSource repository;
  final ValueChanged<List<EvStation>>? onStationsUpdated;

  @override
  State<EvStationsScreen> createState() => _EvStationsScreenState();
}

class _EvStationsScreenState extends State<EvStationsScreen> {
  final MapController _mapController = MapController();
  final OsrmRouteService _routeService = OsrmRouteService();
  final NominatimPlaceSearchService _placeSearch =
      NominatimPlaceSearchService();

  List<EvStation> _stations = const <EvStation>[];
  EvStation? _selectedStation;
  EvStation? _navigatingStation;
  DrivingRoute? _activeRoute;
  int _activeStepIndex = 0;

  LatLng _userLocation = const LatLng(
    PublicEvStationRepository.defaultBangkokLat,
    PublicEvStationRepository.defaultBangkokLng,
  );
  LatLng _searchCenter = const LatLng(
    PublicEvStationRepository.defaultBangkokLat,
    PublicEvStationRepository.defaultBangkokLng,
  );

  String _activeAreaLabel = 'กรุงเทพฯ';
  String _selectedBrandKey = 'all';
  bool _mapMovedAway = false;
  bool _loading = true;
  bool _loadingRoute = false;
  bool _showListMode = false;
  _MapLayerStyle _mapStyle = _MapLayerStyle.dark;
  double _currentZoom = 12.2;
  _ChargerFilter _filter = _ChargerFilter.all;

  static const ColorFilter _darkRoadTileFilter = ColorFilter.matrix(<double>[
    -0.82, 0, 0, 0, 232,
    0, -0.84, 0, 0, 240,
    0, 0, -0.78, 0, 255,
    0, 0, 0, 1, 0,
  ]);

  @override
  void initState() {
    super.initState();
    _loadInitialGpsAndStations();
  }

  @override
  void dispose() {
    _routeService.dispose();
    _placeSearch.dispose();
    super.dispose();
  }

  String get _selectedBrandLabel {
    final EvBrandOption? opt = PublicEvStationRepository.brandOptions
        .where((EvBrandOption b) => b.key == _selectedBrandKey)
        .firstOrNull;
    return opt?.label ?? 'ทุกแบรนด์';
  }

  List<EvStation> get _filteredStations {
    return _stations.where((EvStation s) {
      if (!PublicEvStationRepository.matchesBrand(s, _selectedBrandKey)) {
        return false;
      }
      switch (_filter) {
        case _ChargerFilter.all:
          return true;
        case _ChargerFilter.dcFast:
          return s.isFastCharger;
        case _ChargerFilter.acPublic:
          return !s.isFastCharger;
      }
    }).toList(growable: false);
  }

  Future<void> _loadInitialGpsAndStations() async {
    double lat = PublicEvStationRepository.defaultBangkokLat;
    double lng = PublicEvStationRepository.defaultBangkokLng;
    String areaName = 'กรุงเทพฯ';

    try {
      final bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (serviceEnabled) {
        LocationPermission permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
        }
        if (permission == LocationPermission.always ||
            permission == LocationPermission.whileInUse) {
          final Position pos = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.medium,
              timeLimit: Duration(seconds: 5),
            ),
          );
          lat = pos.latitude;
          lng = pos.longitude;
          areaName = 'รอบตัวฉัน';
        }
      }
    } catch (_) {
      // Fallback gracefully to Bangkok center.
    }

    _userLocation = LatLng(lat, lng);
    await _fetchStationsAt(
      target: _userLocation,
      areaLabel: areaName,
      moveMap: false,
    );
  }

  Future<void> _fetchStationsAt({
    required LatLng target,
    required String areaLabel,
    bool moveMap = true,
  }) async {
    setState(() {
      _loading = true;
      _mapMovedAway = false;
      _searchCenter = target;
      _activeAreaLabel = areaLabel;
    });

    if (moveMap && !_showListMode) {
      _currentZoom = 12.2;
      _mapController.move(target, _currentZoom);
    }

    final List<EvStation> fetched = await widget.repository.fetchNearbyStations(
      latitude: target.latitude,
      longitude: target.longitude,
      radiusKm: 25.0,
    );

    if (!mounted) {
      return;
    }

    setState(() {
      _stations = fetched;
      _loading = false;
      final List<EvStation> visible = _filteredStations;
      _selectedStation = visible.isNotEmpty ? visible.first : null;
    });
    widget.onStationsUpdated?.call(fetched);
  }

  void _selectBrand(String brandKey) {
    setState(() {
      _selectedBrandKey = brandKey;
      final List<EvStation> visible = _filteredStations;
      if (_selectedStation != null &&
          !visible.any((EvStation s) => s.id == _selectedStation!.id)) {
        _selectedStation = visible.isNotEmpty ? visible.first : null;
      }
    });
  }

  Future<void> _openSearchAndBrandSheet() async {
    final TextEditingController queryCtrl = TextEditingController();
    List<PlaceSearchResult> results =
        NominatimPlaceSearchService.quickThailandAreas;
    bool searching = false;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0D1526),
      showDragHandle: true,
      builder: (BuildContext sheetContext) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setSheetState) {
            Future<void> runSearch(String text) async {
              final String? brandHit =
                  PublicEvStationRepository.detectBrandKeyFromQuery(text);
              if (brandHit != null) {
                _selectBrand(brandHit);
                if (sheetContext.mounted) {
                  Navigator.of(sheetContext).pop();
                }
                return;
              }
              setSheetState(() => searching = true);
              final List<PlaceSearchResult> found =
                  await _placeSearch.searchPlaces(text);
              if (!sheetContext.mounted) {
                return;
              }
              setSheetState(() {
                results = found;
                searching = false;
              });
            }

            return Padding(
              padding: EdgeInsets.fromLTRB(
                18,
                2,
                18,
                MediaQuery.of(context).viewInsets.bottom + 18,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.82,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      const Text(
                        'ค้นหาพื้นที่ & เลือกแบรนด์จุดชาร์จ EV',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 44,
                        child: TextField(
                          controller: queryCtrl,
                          textInputAction: TextInputAction.search,
                          onSubmitted: runSearch,
                          decoration: InputDecoration(
                            hintText:
                                'พิมพ์ย่าน/จังหวัด หรือชื่อแบรนด์ (เช่น พัทยา, บางนา, PTT, PEA)...',
                            hintStyle: const TextStyle(
                              color: Colors.white38,
                              fontSize: 13,
                            ),
                            prefixIcon: const Icon(
                              Icons.search_rounded,
                              color: Color(0xFF38BDF8),
                            ),
                            suffixIcon: searching
                                ? const Padding(
                                    padding: EdgeInsets.all(12),
                                    child: SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    ),
                                  )
                                : IconButton(
                                    icon: const Icon(Icons.arrow_forward_rounded),
                                    onPressed: () => runSearch(queryCtrl.text),
                                  ),
                            filled: true,
                            fillColor: const Color(0xFF152036),
                            contentPadding:
                                const EdgeInsets.symmetric(horizontal: 12),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(22),
                              borderSide:
                                  const BorderSide(color: Color(0xFF1E293B)),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'เลือกแบรนด์จุดชาร์จ (Operator)',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: Colors.white70,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: PublicEvStationRepository.brandOptions
                            .map((EvBrandOption brand) {
                          final bool selected =
                              brand.key == _selectedBrandKey;
                          final int count = _stations
                              .where(
                                (EvStation s) =>
                                    PublicEvStationRepository.matchesBrand(
                                      s,
                                      brand.key,
                                    ),
                              )
                              .length;
                          return ChoiceChip(
                            label: Text(
                              brand.key == 'all'
                                  ? '${brand.label} ($count)'
                                  : '${brand.label}${count > 0 ? " ($count)" : ""}',
                            ),
                            selected: selected,
                            onSelected: (_) {
                              _selectBrand(brand.key);
                              setSheetState(() {});
                            },
                          );
                        }).toList(growable: false),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        queryCtrl.text.trim().isEmpty
                            ? 'เลือกโซน / จังหวัดยอดนิยม'
                            : 'ผลการค้นหาพื้นที่',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: Colors.white70,
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (results.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: Text(
                            'ไม่พบพื้นที่ที่ค้นหา ลองพิมพ์ชื่อจังหวัดหรืออำเภออื่นครับ',
                            style: TextStyle(color: Colors.white54),
                          ),
                        )
                      else
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: results.map((PlaceSearchResult place) {
                            return ActionChip(
                              avatar: const Icon(
                                Icons.location_on_rounded,
                                size: 16,
                                color: Color(0xFF38BDF8),
                              ),
                              label: Text(
                                place.name,
                                overflow: TextOverflow.ellipsis,
                              ),
                              onPressed: () {
                                Navigator.of(sheetContext).pop();
                                _stopNavigation();
                                _fetchStationsAt(
                                  target: LatLng(
                                    place.latitude,
                                    place.longitude,
                                  ),
                                  areaLabel: place.name,
                                  moveMap: true,
                                );
                              },
                            );
                          }).toList(growable: false),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );

    queryCtrl.dispose();
  }

  void _selectStation(EvStation station, {bool moveMap = true}) {
    setState(() => _selectedStation = station);
    if (moveMap && !_showListMode) {
      _mapController.move(
        LatLng(station.latitude, station.longitude),
        _currentZoom < 13.0 ? 13.2 : _currentZoom,
      );
    }
  }

  void _cycleSelectedStation(int delta) {
    final List<EvStation> list = _filteredStations;
    if (list.isEmpty) {
      return;
    }
    final int currentIndex = _selectedStation == null
        ? -1
        : list.indexWhere((EvStation s) => s.id == _selectedStation!.id);
    final int nextIndex =
        currentIndex < 0 ? 0 : (currentIndex + delta + list.length) % list.length;
    _selectStation(list[nextIndex], moveMap: true);
  }

  Future<void> _startInAppNavigation(EvStation station) async {
    setState(() {
      _showListMode = false;
      _selectedStation = station;
      _navigatingStation = station;
      _loadingRoute = true;
      _activeStepIndex = 0;
    });

    final DrivingRoute route = await _routeService.fetchDrivingRoute(
      origin: _userLocation,
      destination: LatLng(station.latitude, station.longitude),
    );

    if (!mounted) {
      return;
    }

    setState(() {
      _activeRoute = route;
      _loadingRoute = false;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || route.points.length < 2) {
        return;
      }
      final LatLngBounds bounds = LatLngBounds.fromPoints(route.points);
      _mapController.fitCamera(
        CameraFit.bounds(
          bounds: bounds,
          padding: const EdgeInsets.fromLTRB(48, 100, 56, 110),
        ),
      );
    });
  }

  void _stopNavigation() {
    setState(() {
      _activeRoute = null;
      _navigatingStation = null;
      _activeStepIndex = 0;
    });
  }

  Future<void> _openExternalMaps(EvStation station) async {
    if (Platform.isIOS) {
      // Prefer real Google Maps app on iPhone first, then Apple Maps.
      final Uri googleMapsApp = Uri.parse(
        'comgooglemaps://?daddr=${station.latitude},${station.longitude}&directionsmode=driving',
      );
      if (await canLaunchUrl(googleMapsApp)) {
        await launchUrl(googleMapsApp, mode: LaunchMode.externalApplication);
        return;
      }
      final Uri appleMaps = Uri.parse(
        'https://maps.apple.com/?daddr=${station.latitude},${station.longitude}&dirflg=d',
      );
      if (await canLaunchUrl(appleMaps)) {
        await launchUrl(appleMaps, mode: LaunchMode.externalApplication);
        return;
      }
    } else {
      final Uri googleNav = Uri.parse(
        'google.navigation:q=${station.latitude},${station.longitude}',
      );
      if (await canLaunchUrl(googleNav)) {
        await launchUrl(googleNav, mode: LaunchMode.externalApplication);
        return;
      }
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'ไม่พบแอพ Google Maps / Apple Maps — ระบบแสดงเส้นทางนำทางบนแผนที่ GoCar ให้แล้วครับ',
          ),
        ),
      );
    }
  }

  void _zoomBy(double delta) {
    final double next = (_currentZoom + delta).clamp(5.0, 18.0);
    _currentZoom = next;
    _mapController.move(_mapController.camera.center, next);
  }

  void _recenterMap() {
    _currentZoom = 12.6;
    _mapController.move(_userLocation, _currentZoom);
    _fetchStationsAt(
      target: _userLocation,
      areaLabel: 'รอบตัวฉัน',
      moveMap: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<EvStation> visible = _filteredStations;

    if (_showListMode) {
      return _buildListView(visible);
    }

    return Stack(
      children: <Widget>[
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: _searchCenter,
            initialZoom: _currentZoom,
            minZoom: 5.0,
            maxZoom: 18.0,
            backgroundColor: _mapStyle == _MapLayerStyle.street
                ? const Color(0xFFE2E8F0)
                : const Color(0xFF0B1120),
            onPositionChanged: (MapCamera camera, bool hasGesture) {
              _currentZoom = camera.zoom;
              if (hasGesture && _activeRoute == null) {
                final double movedKm = EvStation.distanceKmBetween(
                  _searchCenter.latitude,
                  _searchCenter.longitude,
                  camera.center.latitude,
                  camera.center.longitude,
                );
                if (movedKm > 2.5 && !_mapMovedAway) {
                  setState(() => _mapMovedAway = true);
                }
              }
            },
            onTap: (_, __) {
              if (_activeRoute == null && _selectedStation != null) {
                setState(() => _selectedStation = null);
              }
            },
          ),
          children: <Widget>[
            TileLayer(
              key: ValueKey<_MapLayerStyle>(_mapStyle),
              urlTemplate: _mapStyle == _MapLayerStyle.satellite
                  ? 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}'
                  : 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'com.gocar.app',
              maxNativeZoom: 18,
              tileBuilder: _mapStyle == _MapLayerStyle.dark
                  ? (BuildContext context, Widget tileWidget, TileImage tile) {
                      return ColorFiltered(
                        colorFilter: _darkRoadTileFilter,
                        child: tileWidget,
                      );
                    }
                  : null,
            ),

            if (_activeRoute != null && _activeRoute!.points.length >= 2)
              PolylineLayer(
                polylines: <Polyline>[
                  Polyline(
                    points: _activeRoute!.points,
                    strokeWidth: 9.0,
                    color: const Color(0xFF38BDF8).withValues(alpha: 0.35),
                  ),
                  Polyline(
                    points: _activeRoute!.points,
                    strokeWidth: 4.5,
                    color: const Color(0xFF38BDF8),
                  ),
                ],
              ),

            MarkerLayer(
              markers: <Marker>[
                Marker(
                  point: _userLocation,
                  width: 30,
                  height: 30,
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFF38BDF8),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 3),
                      boxShadow: <BoxShadow>[
                        BoxShadow(
                          color: const Color(0xFF38BDF8).withValues(alpha: 0.7),
                          blurRadius: 14,
                          spreadRadius: 3,
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.navigation_rounded,
                      size: 14,
                      color: Colors.white,
                    ),
                  ),
                ),
                for (final EvStation station in visible)
                  Marker(
                    point: LatLng(station.latitude, station.longitude),
                    width: _selectedStation?.id == station.id ? 84 : 68,
                    height: _selectedStation?.id == station.id ? 46 : 38,
                    alignment: Alignment.topCenter,
                    child: GestureDetector(
                      onTap: () => _selectStation(station, moveMap: true),
                      child: _EvMapPin(
                        station: station,
                        selected: _selectedStation?.id == station.id,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),

        // Top HUD: Active Navigation OR Search + Brand + Power Filters
        if (_activeRoute != null && _navigatingStation != null)
          Positioned(
            top: 10,
            left: 10,
            right: 10,
            child: _ActiveNavigationHud(
              station: _navigatingStation!,
              route: _activeRoute!,
              stepIndex: _activeStepIndex,
              onPrevStep: _activeStepIndex > 0
                  ? () => setState(() => _activeStepIndex--)
                  : null,
              onNextStep: _activeStepIndex < _activeRoute!.steps.length - 1
                  ? () => setState(() => _activeStepIndex++)
                  : null,
              onOpenExternalMaps: () => _openExternalMaps(_navigatingStation!),
              onStop: _stopNavigation,
            ),
          )
        else
          Positioned(
            top: 10,
            left: 10,
            right: 10,
            child: Row(
              children: <Widget>[
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: <Widget>[
                        // Prominent Search Area / Brand button
                        InkWell(
                          borderRadius: BorderRadius.circular(20),
                          onTap: _openSearchAndBrandSheet,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xF00D1526),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: const Color(0xFF38BDF8),
                                width: 1.4,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                const Icon(
                                  Icons.search_rounded,
                                  size: 16,
                                  color: Color(0xFF38BDF8),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '$_activeAreaLabel • $_selectedBrandLabel (${visible.length})',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                const Icon(
                                  Icons.keyboard_arrow_down_rounded,
                                  size: 16,
                                  color: Colors.white70,
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (_selectedBrandKey != 'all') ...<Widget>[
                          const SizedBox(width: 6),
                          InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: () => _selectBrand('all'),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 7,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFF0284C7),
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  Text(
                                    _selectedBrandLabel,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  const Icon(Icons.close_rounded, size: 14),
                                ],
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(width: 6),
                        _MapFilterPill(
                          label: '⚡ DC Fast',
                          selected: _filter == _ChargerFilter.dcFast,
                          color: const Color(0xFFF97316),
                          onTap: () => setState(() {
                            _filter = _filter == _ChargerFilter.dcFast
                                ? _ChargerFilter.all
                                : _ChargerFilter.dcFast;
                          }),
                        ),
                        const SizedBox(width: 6),
                        _MapFilterPill(
                          label: '🔌 AC',
                          selected: _filter == _ChargerFilter.acPublic,
                          color: const Color(0xFF10B981),
                          onTap: () => setState(() {
                            _filter = _filter == _ChargerFilter.acPublic
                                ? _ChargerFilter.all
                                : _ChargerFilter.acPublic;
                          }),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                _FloatingMapIconBtn(
                  tooltip: _mapStyle == _MapLayerStyle.dark
                      ? 'สลับเป็นแผนที่ถนนสว่าง'
                      : (_mapStyle == _MapLayerStyle.street
                          ? 'สลับเป็นภาพดาวเทียม'
                          : 'สลับเป็นแผนที่โหมดมืด'),
                  icon: _mapStyle == _MapLayerStyle.dark
                      ? Icons.dark_mode_rounded
                      : (_mapStyle == _MapLayerStyle.street
                          ? Icons.light_mode_rounded
                          : Icons.satellite_alt_rounded),
                  onTap: () {
                    setState(() {
                      final int next =
                          (_mapStyle.index + 1) % _MapLayerStyle.values.length;
                      _mapStyle = _MapLayerStyle.values[next];
                    });
                  },
                ),
                const SizedBox(width: 6),
                _FloatingMapIconBtn(
                  tooltip: 'ดูแบบรายการ',
                  icon: Icons.view_list_rounded,
                  onTap: () => setState(() => _showListMode = true),
                ),
                const SizedBox(width: 6),
                _FloatingMapIconBtn(
                  tooltip: 'รีเฟรชจุดชาร์จ',
                  icon: Icons.refresh_rounded,
                  loading: _loading,
                  onTap: _loading
                      ? null
                      : () => _fetchStationsAt(
                            target: _searchCenter,
                            areaLabel: _activeAreaLabel,
                            moveMap: false,
                          ),
                ),
              ],
            ),
          ),

        // Floating "Search This Area" button whenever user drags the map away
        if (_mapMovedAway && _activeRoute == null)
          Positioned(
            top: 56,
            left: 0,
            right: 0,
            child: Center(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF0284C7),
                  foregroundColor: Colors.white,
                  elevation: 6,
                ),
                onPressed: () {
                  final LatLng center = _mapController.camera.center;
                  _fetchStationsAt(
                    target: center,
                    areaLabel: 'บริเวณนี้',
                    moveMap: false,
                  );
                },
                icon: const Icon(Icons.radar_rounded, size: 18),
                label: const Text('ค้นหาจุดชาร์จบริเวณนี้'),
              ),
            ),
          ),

        // Right-side Zoom & Recenter buttons
        Positioned(
          right: 10,
          top: _activeRoute != null ? 92 : 60,
          child: Column(
            children: <Widget>[
              _FloatingMapIconBtn(
                tooltip: 'ซูมเข้า',
                icon: Icons.add_rounded,
                onTap: () => _zoomBy(1.0),
              ),
              const SizedBox(height: 6),
              _FloatingMapIconBtn(
                tooltip: 'ซูมออก',
                icon: Icons.remove_rounded,
                onTap: () => _zoomBy(-1.0),
              ),
              const SizedBox(height: 6),
              _FloatingMapIconBtn(
                tooltip: 'กลับตำแหน่งฉัน',
                icon: Icons.my_location_rounded,
                iconColor: const Color(0xFF38BDF8),
                onTap: _recenterMap,
              ),
            ],
          ),
        ),

        // Empty filter notice when selected brand has no chargers in current area
        if (!_loading && visible.isEmpty && _activeRoute == null)
          Positioned(
            left: 16,
            right: 64,
            bottom: 14,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xF20D1526),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.amber.withValues(alpha: 0.6)),
              ),
              child: Row(
                children: <Widget>[
                  const Icon(Icons.info_outline_rounded, color: Colors.amber),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'ไม่พบจุดชาร์จ $_selectedBrandLabel ในย่าน $_activeAreaLabel',
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                  TextButton(
                    onPressed: () {
                      setState(() {
                        _selectedBrandKey = 'all';
                        _filter = _ChargerFilter.all;
                      });
                    },
                    child: const Text('แสดงทั้งหมด'),
                  ),
                ],
              ),
            ),
          ),

        if (_selectedStation != null && _activeRoute == null)
          Positioned(
            left: 12,
            right: 12,
            bottom: 86,
            child: _SelectedStationFloatingCard(
              station: _selectedStation!,
              loadingRoute: _loadingRoute,
              onNavigate: () => _startInAppNavigation(_selectedStation!),
              onOpenGoogleMaps: () => _openExternalMaps(_selectedStation!),
              onPrev: () => _cycleSelectedStation(-1),
              onNext: () => _cycleSelectedStation(1),
              onClose: () => setState(() => _selectedStation = null),
            ),
          ),

        if ((_loading && _stations.isEmpty) || _loadingRoute)
          const Center(child: CircularProgressIndicator()),
      ],
    );
  }

  Widget _buildListView(List<EvStation> visible) {
    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
          child: Row(
            children: <Widget>[
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: _openSearchAndBrandSheet,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF11192B),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: const Color(0xFF38BDF8)),
                    ),
                    child: Row(
                      children: <Widget>[
                        const Icon(
                          Icons.search_rounded,
                          size: 18,
                          color: Color(0xFF38BDF8),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '$_activeAreaLabel • $_selectedBrandLabel (${visible.length})',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonalIcon(
                onPressed: () => setState(() => _showListMode = false),
                icon: const Icon(Icons.map_rounded, size: 18),
                label: const Text('ดูแผนที่'),
              ),
            ],
          ),
        ),
        Expanded(
          child: visible.isEmpty
              ? Center(
                  child: Text(
                    'ไม่พบจุดชาร์จ $_selectedBrandLabel ในย่าน $_activeAreaLabel',
                    style: const TextStyle(color: Colors.white60),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
                  itemCount: visible.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, int i) {
                    final EvStation station = visible[i];
                    final Color pinColor = station.isFastCharger
                        ? const Color(0xFFF97316)
                        : const Color(0xFF10B981);
                    return InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () {
                        setState(() => _showListMode = false);
                        WidgetsBinding.instance.addPostFrameCallback((_) {
                          _selectStation(station, moveMap: true);
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFF11192B),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: pinColor.withValues(alpha: 0.45),
                          ),
                        ),
                        child: Row(
                          children: <Widget>[
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: pinColor.withValues(alpha: 0.18),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                station.isFastCharger
                                    ? Icons.bolt_rounded
                                    : Icons.ev_station_rounded,
                                color: pinColor,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  Text(
                                    station.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14,
                                    ),
                                  ),
                                  Text(
                                    '${station.operatorName} • ${station.connectors.join(", ")}'
                                    '${station.maxPowerKw != null ? " • ${station.maxPowerKw} kW" : ""}',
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
                            if (station.distanceKm != null)
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: Text(
                                  '${station.distanceKm!.toStringAsFixed(1)} กม.',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF38BDF8),
                                  ),
                                ),
                              ),
                            FilledButton.icon(
                              onPressed: () => _startInAppNavigation(station),
                              icon: const Icon(
                                Icons.navigation_rounded,
                                size: 16,
                              ),
                              label: const Text('นำทาง'),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _ActiveNavigationHud extends StatelessWidget {
  const _ActiveNavigationHud({
    required this.station,
    required this.route,
    required this.stepIndex,
    required this.onPrevStep,
    required this.onNextStep,
    required this.onOpenExternalMaps,
    required this.onStop,
  });

  final EvStation station;
  final DrivingRoute route;
  final int stepIndex;
  final VoidCallback? onPrevStep;
  final VoidCallback? onNextStep;
  final VoidCallback onOpenExternalMaps;
  final VoidCallback onStop;

  IconData _turnIcon(RouteStep step) {
    if (step.maneuverType == 'arrive') {
      return Icons.flag_rounded;
    }
    if (step.modifier.contains('uturn')) {
      return Icons.u_turn_left_rounded;
    }
    if (step.modifier.contains('left')) {
      return Icons.turn_left_rounded;
    }
    if (step.modifier.contains('right')) {
      return Icons.turn_right_rounded;
    }
    return Icons.straight_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final RouteStep? step = route.steps.isNotEmpty
        ? route.steps[stepIndex.clamp(0, route.steps.length - 1)]
        : null;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: <Color>[Color(0xF505382B), Color(0xF50B1C2D)],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: const Color(0xFF34D399).withValues(alpha: 0.75),
          width: 1.5,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.5),
            blurRadius: 16,
          ),
        ],
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: const Color(0xFF10B981),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              step != null ? _turnIcon(step) : Icons.navigation_rounded,
              color: Colors.white,
              size: 26,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  step != null
                      ? '${step.instruction} (${step.formattedDistance})'
                      : 'กำลังนำทางไป ${station.name}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${route.durationMinutes} นาที • ${route.distanceKm.toStringAsFixed(1)} กม. • ${station.name}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFFA7F3D0),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          if (route.steps.length > 1) ...<Widget>[
            IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
              tooltip: 'ขั้นตอนก่อนหน้า',
              icon: const Icon(Icons.chevron_left_rounded, size: 20),
              onPressed: onPrevStep,
            ),
            IconButton(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
              tooltip: 'ขั้นตอนถัดไป',
              icon: const Icon(Icons.chevron_right_rounded, size: 20),
              onPressed: onNextStep,
            ),
          ],
          IconButton(
            tooltip: 'เปิดใน Google/Apple Maps',
            icon: const Icon(
              Icons.open_in_new_rounded,
              size: 18,
              color: Colors.white70,
            ),
            onPressed: onOpenExternalMaps,
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
            onPressed: onStop,
            child:
                const Text('จบ', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}

class _EvMapPin extends StatelessWidget {
  const _EvMapPin({
    required this.station,
    required this.selected,
  });

  final EvStation station;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final Color color = station.isFastCharger
        ? const Color(0xFFF97316)
        : const Color(0xFF10B981);

    final String label = station.maxPowerKw != null
        ? '${station.maxPowerKw}kW'
        : (station.isFastCharger ? 'DC' : 'AC');

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: EdgeInsets.symmetric(
            horizontal: selected ? 9 : 7,
            vertical: selected ? 5 : 4,
          ),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: Colors.white,
              width: selected ? 2.5 : 1.5,
            ),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: color.withValues(alpha: selected ? 0.8 : 0.45),
                blurRadius: selected ? 14 : 6,
                spreadRadius: selected ? 2 : 0,
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(
                station.isFastCharger
                    ? Icons.bolt_rounded
                    : Icons.ev_station_rounded,
                size: selected ? 16 : 13,
                color: Colors.white,
              ),
              const SizedBox(width: 2),
              Text(
                label,
                style: TextStyle(
                  fontSize: selected ? 11 : 10,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
        Container(
          width: 3,
          height: 6,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      ],
    );
  }
}

class _SelectedStationFloatingCard extends StatelessWidget {
  const _SelectedStationFloatingCard({
    required this.station,
    required this.loadingRoute,
    required this.onNavigate,
    required this.onOpenGoogleMaps,
    required this.onPrev,
    required this.onNext,
    required this.onClose,
  });

  final EvStation station;
  final bool loadingRoute;
  final VoidCallback onNavigate;
  final VoidCallback onOpenGoogleMaps;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final Color accent = station.isFastCharger
        ? const Color(0xFFF97316)
        : const Color(0xFF10B981);

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
      decoration: BoxDecoration(
        color: const Color(0xF50D1526),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: accent.withValues(alpha: 0.75), width: 1.5),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.45),
            blurRadius: 18,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                icon: const Icon(Icons.chevron_left_rounded, color: Colors.white),
                onPressed: onPrev,
              ),
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  station.isFastCharger
                      ? Icons.bolt_rounded
                      : Icons.ev_station_rounded,
                  color: accent,
                  size: 22,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            station.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        if (station.distanceKm != null)
                          Text(
                            '${station.distanceKm!.toStringAsFixed(1)} กม.',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF38BDF8),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Wrap(
                      spacing: 5,
                      runSpacing: 3,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        if (station.maxPowerKw != null)
                          _MiniTag(
                            label: '${station.maxPowerKw} kW',
                            color: accent,
                          ),
                        for (final String conn in station.connectors)
                          _MiniTag(
                            label: conn,
                            color: const Color(0xFF38BDF8),
                          ),
                        Text(
                          station.operatorName,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.white60,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                icon: const Icon(Icons.chevron_right_rounded, color: Colors.white),
                onPressed: onNext,
              ),
              IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                icon: const Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: Colors.white54,
                ),
                onPressed: onClose,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: <Widget>[
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                  ),
                  onPressed: loadingRoute ? null : onNavigate,
                  icon: const Icon(Icons.alt_route_rounded, size: 16),
                  label: const Text('เส้นทางบนแผนที่'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF2563EB),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                  ),
                  onPressed: onOpenGoogleMaps,
                  icon: const Icon(Icons.navigation_rounded, size: 16),
                  label: const Text('Google Maps'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MapFilterPill extends StatelessWidget {
  const _MapFilterPill({
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? color : const Color(0xE60D1526),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? Colors.white70 : color.withValues(alpha: 0.6),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: selected ? Colors.white : Colors.white.withValues(alpha: 0.9),
          ),
        ),
      ),
    );
  }
}

class _FloatingMapIconBtn extends StatelessWidget {
  const _FloatingMapIconBtn({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.iconColor = Colors.white,
    this.loading = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final Color iconColor;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xE60D1526),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white12),
          ),
          child: Tooltip(
            message: tooltip,
            child: Center(
              child: loading
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Icon(icon, size: 20, color: iconColor),
            ),
          ),
        ),
      ),
    );
  }
}

class _MiniTag extends StatelessWidget {
  const _MiniTag({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
