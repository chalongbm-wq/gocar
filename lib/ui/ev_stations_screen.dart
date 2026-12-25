import 'dart:io';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/ev_station.dart';
import '../services/ev_station_repository.dart';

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
  List<EvStation> _stations = const <EvStation>[];
  bool _loading = true;
  bool _fastChargeOnly = false;
  String _locationLabel = 'กรุงเทพมหานคร (ค่าเริ่มต้น)';

  @override
  void initState() {
    super.initState();
    _loadStations();
  }

  Future<void> _loadStations() async {
    setState(() => _loading = true);

    double lat = PublicEvStationRepository.defaultBangkokLat;
    double lng = PublicEvStationRepository.defaultBangkokLng;
    String label = 'กรุงเทพมหานคร (ค่าเริ่มต้น)';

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
          label =
              'พิกัดปัจจุบัน (${lat.toStringAsFixed(3)}, ${lng.toStringAsFixed(3)})';
        }
      }
    } catch (_) {
      // Fallback gracefully to Bangkok coordinates when running on Emulator or without GPS.
    }

    final List<EvStation> fetched = await widget.repository.fetchNearbyStations(
      latitude: lat,
      longitude: lng,
      radiusKm: 20.0,
    );

    if (!mounted) {
      return;
    }

    setState(() {
      _stations = fetched;
      _locationLabel = label;
      _loading = false;
    });
    widget.onStationsUpdated?.call(fetched);
  }

  Future<void> _openNavigation(EvStation station) async {
    final Uri uri = Platform.isIOS
        ? Uri.parse(
            'https://maps.apple.com/?daddr=${station.latitude},${station.longitude}&dirflg=d',
          )
        : Uri.parse(
            'https://www.google.com/maps/dir/?api=1&destination=${station.latitude},${station.longitude}&travelmode=driving',
          );

    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ไม่พบแอพแผนที่สำหรับนำทางบนอุปกรณ์นี้')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final List<EvStation> visible = _fastChargeOnly
        ? _stations.where((EvStation s) => s.isFastCharger).toList()
        : _stations;

    return Column(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Row(
            children: <Widget>[
              const Icon(Icons.my_location_rounded,
                  size: 18, color: Color(0xFF4ADE80)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _locationLabel,
                  style: const TextStyle(fontSize: 13, color: Colors.white70),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              FilterChip(
                label: const Text('DC Fast ≥50kW'),
                selected: _fastChargeOnly,
                onSelected: (bool v) => setState(() => _fastChargeOnly = v),
              ),
              IconButton(
                tooltip: 'รีเฟรชจุดชาร์จ EV',
                icon: const Icon(Icons.refresh_rounded),
                onPressed: _loading ? null : _loadStations,
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : visible.isEmpty
                  ? const Center(
                      child: Text(
                        'ไม่พบสถานีชาร์จ EV ตามเงื่อนไขที่เลือก',
                        style: TextStyle(color: Colors.white60),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                      itemCount: visible.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (BuildContext context, int index) {
                        final EvStation station = visible[index];
                        return Card(
                          color: const Color(0xFF161E2E),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: BorderSide(
                              color: station.isFastCharger
                                  ? const Color(0xFF4ADE80)
                                      .withValues(alpha: 0.45)
                                  : Colors.white10,
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Row(
                                  children: <Widget>[
                                    CircleAvatar(
                                      backgroundColor: station.isFastCharger
                                          ? const Color(0xFF14532D)
                                          : const Color(0xFF1E293B),
                                      child: Icon(
                                        Icons.ev_station_rounded,
                                        color: station.isFastCharger
                                            ? const Color(0xFF4ADE80)
                                            : const Color(0xFF38BDF8),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: <Widget>[
                                          Text(
                                            station.name,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                              fontSize: 15,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '${station.operatorName} • ${station.address}',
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
                                      Text(
                                        '${station.distanceKm!.toStringAsFixed(1)} กม.',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFF38BDF8),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  children: <Widget>[
                                    Expanded(
                                      child: Wrap(
                                        spacing: 6,
                                        runSpacing: 6,
                                        children: <Widget>[
                                          if (station.maxPowerKw != null)
                                            _TagBadge(
                                              label: '${station.maxPowerKw} kW',
                                              color: const Color(0xFF4ADE80),
                                            ),
                                          for (final String c
                                              in station.connectors)
                                            _TagBadge(
                                              label: c,
                                              color: const Color(0xFF38BDF8),
                                            ),
                                        ],
                                      ),
                                    ),
                                    FilledButton.icon(
                                      onPressed: () =>
                                          _openNavigation(station),
                                      icon: const Icon(
                                          Icons.navigation_rounded,
                                          size: 18),
                                      label: const Text('นำทาง'),
                                    ),
                                  ],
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

class _TagBadge extends StatelessWidget {
  const _TagBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }
}
