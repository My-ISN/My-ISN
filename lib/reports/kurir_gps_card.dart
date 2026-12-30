import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import '../services/kurir_service.dart';

class KurirGpsCard extends StatefulWidget {
  final String userId;
  const KurirGpsCard({super.key, required this.userId});

  @override
  State<KurirGpsCard> createState() => _KurirGpsCardState();
}

class _KurirGpsCardState extends State<KurirGpsCard> {
  final KurirService _service = KurirService();
  StreamSubscription<Position>? _posSub;

  bool _loading = true;
  bool _busy = false;
  int _activeTripId = 0;
  String? _trackingUrl;
  String _selectedTipe = 'pengantaran';
  int _selectedRentalId = 0;
  List<dynamic> _pendingRentals = [];
  String _statusText = '';
  DateTime? _lastPingSent;

  @override
  void initState() {
    super.initState();
    _loadActiveState();
  }

  @override
  void dispose() {
    _posSub?.cancel();
    super.dispose();
  }

  Future<void> _loadActiveState() async {
    final res = await _service.fetchActiveTrip(widget.userId);
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (res['status'] == true && res['data'] != null) {
        final data = res['data'] as Map<String, dynamic>;
        _pendingRentals = (data['pending_rentals'] as List?) ?? [];
        final active = data['active_trip'] as Map<String, dynamic>?;
        if (active != null) {
          _activeTripId = int.tryParse('${active['id']}') ?? 0;
          _trackingUrl = active['tracking_url']?.toString();
          _selectedRentalId = int.tryParse('${active['rental_id']}') ?? 0;
          _selectedTipe = active['tipe_aktivitas']?.toString() ?? 'pengantaran';
        }
      }
    });
    if (_activeTripId > 0) {
      _startLocationStream();
    }
  }

  Future<Position?> _ensurePermissionAndGetPos() async {
    final enabled = await Geolocator.isLocationServiceEnabled();
    if (!enabled) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Aktifkan GPS / Lokasi HP terlebih dahulu.')),
        );
      }
      return null;
    }
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Izin lokasi ditolak. Aktifkan izin lokasi di Pengaturan.')),
        );
      }
      return null;
    }
    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
    );
  }

  void _startLocationStream() {
    _posSub?.cancel();
    const settings = LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 15,
    );
    _posSub = Geolocator.getPositionStream(locationSettings: settings).listen((pos) {
      final now = DateTime.now();
      if (_lastPingSent != null && now.difference(_lastPingSent!).inSeconds < 10) return;
      _lastPingSent = now;
      if (_activeTripId <= 0) return;
      _service.pingLocation(
        userId: widget.userId,
        tripId: _activeTripId,
        lat: pos.latitude,
        lng: pos.longitude,
        accuracy: pos.accuracy,
        speed: pos.speed,
      );
      if (mounted) {
        setState(() {
          _statusText = 'GPS aktif: ${pos.latitude.toStringAsFixed(5)}, ${pos.longitude.toStringAsFixed(5)}';
        });
      }
    });
  }

  Future<void> _onStartTrip() async {
    setState(() => _busy = true);
    final pos = await _ensurePermissionAndGetPos();
    if (pos == null) {
      if (mounted) setState(() => _busy = false);
      return;
    }
    final res = await _service.startTrip(
      userId: widget.userId,
      rentalId: _selectedRentalId,
      tipeAktivitas: _selectedTipe,
      lat: pos.latitude,
      lng: pos.longitude,
      accuracy: pos.accuracy,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (res['status'] == true && res['data'] != null) {
        final d = res['data'] as Map<String, dynamic>;
        _activeTripId = int.tryParse('${d['trip_id']}') ?? 0;
        _trackingUrl = d['tracking_url']?.toString();
        _statusText = 'Tracking dimulai (${pos.latitude.toStringAsFixed(5)}, ${pos.longitude.toStringAsFixed(5)})';
      }
    });
    if (_activeTripId > 0) _startLocationStream();
  }

  Future<void> _onEndTrip() async {
    setState(() => _busy = true);
    _posSub?.cancel();
    _posSub = null;
    Position? pos;
    try {
      pos = await Geolocator.getLastKnownPosition();
    } catch (_) {}
    await _service.endTrip(
      userId: widget.userId,
      tripId: _activeTripId,
      lat: pos?.latitude,
      lng: pos?.longitude,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _activeTripId = 0;
      _trackingUrl = null;
      _statusText = 'Perjalanan selesai.';
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const SizedBox.shrink();
    final isTracking = _activeTripId > 0;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isTracking ? const Color(0xFFECFDF5) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: isTracking ? const Color(0xFF10B981) : const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isTracking ? Icons.gps_fixed : Icons.location_on_outlined,
                color: isTracking ? const Color(0xFF059669) : const Color(0xFF2563EB),
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isTracking ? 'Live GPS Kurir Aktif (Trip #$_activeTripId)' : 'Tracking GPS Pengantaran',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (!isTracking) ...[
            DropdownButtonFormField<int>(
              initialValue: _pendingRentals.any((r) => int.tryParse('${r['rental_id']}') == _selectedRentalId)
                  ? _selectedRentalId
                  : 0,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Pilih Order Rental',
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              ),
              items: [
                const DropdownMenuItem(value: 0, child: Text('Perjalanan Umum / Tanpa Order')),
                ..._pendingRentals.map((r) {
                  final id = int.tryParse('${r['rental_id']}') ?? 0;
                  final inv = r['invoice_number'] ?? '#$id';
                  final nama = (r['nama_pribadi'] ?? r['nama_perusahaan'] ?? 'Penyewa').toString();
                  return DropdownMenuItem(value: id, child: Text('$inv — $nama', overflow: TextOverflow.ellipsis));
                }),
              ],
              onChanged: (v) => setState(() => _selectedRentalId = v ?? 0),
            ),
            const SizedBox(height: 8),
          ],
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: (_busy || isTracking) ? null : _onStartTrip,
                  icon: const Icon(Icons.play_arrow_rounded, size: 18),
                  label: const Text('Mulai Antar (GPS)'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2563EB),
                    foregroundColor: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: (_busy || !isTracking) ? null : _onEndTrip,
                  icon: const Icon(Icons.stop_rounded, size: 18),
                  label: const Text('Selesai Antar'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFDC2626),
                    foregroundColor: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          if (_trackingUrl != null && isTracking) ...[
            const SizedBox(height: 8),
            InkWell(
              onTap: () {
                Clipboard.setData(ClipboardData(text: _trackingUrl!));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Link tracking penyewa disalin!')),
                );
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFD1FAE5)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.link, size: 16, color: Color(0xFF059669)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _trackingUrl!,
                        style: const TextStyle(fontSize: 12, color: Color(0xFF065F46)),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const Text('Salin', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF059669))),
                  ],
                ),
              ),
            ),
          ],
          if (_statusText.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(_statusText, style: TextStyle(fontSize: 11, color: Colors.grey[700])),
          ],
        ],
      ),
    );
  }
}
