import 'dart:convert';
import 'package:http/http.dart' as http;
import '../constants.dart';

class KurirService {
  Future<Map<String, dynamic>> fetchKurirReports({
    required String userId,
    String? dateFrom,
    String? dateTo,
    int? kurirId,
    String? tipeAktivitas,
    String? search,
  }) async {
    final queryParams = <String, String>{
      'user_id': userId,
    };
    if (dateFrom != null && dateFrom.isNotEmpty) queryParams['date_from'] = dateFrom;
    if (dateTo != null && dateTo.isNotEmpty) queryParams['date_to'] = dateTo;
    if (kurirId != null && kurirId > 0) queryParams['kurir_id'] = kurirId.toString();
    if (tipeAktivitas != null && tipeAktivitas.isNotEmpty && tipeAktivitas != 'semua') {
      queryParams['tipe_aktivitas'] = tipeAktivitas;
    }
    if (search != null && search.isNotEmpty) queryParams['search'] = search;

    final uri = Uri.parse('${AppConstants.baseUrl}/get_kurir_reports').replace(
      queryParameters: queryParams,
    );

    try {
      final response = await http.get(uri).timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['status'] == true) {
          return {
            'success': true,
            'data': data['data'] ?? {},
          };
        } else {
          return {
            'success': false,
            'message': data['message'] ?? 'Gagal memuat data laporan kurir',
          };
        }
      } else {
        return {
          'success': false,
          'message': 'HTTP ${response.statusCode}: Gagal menghubungi server',
        };
      }
    } catch (e) {
      return {
        'success': false,
        'message': 'Kesalahan jaringan: $e',
      };
    }
  }

  Future<Map<String, dynamic>> fetchActiveTrip(String userId) async {
    final uri = Uri.parse('${AppConstants.baseUrl}/kurir/active_trip')
        .replace(queryParameters: {'user_id': userId});
    try {
      final res = await http.get(uri).timeout(const Duration(seconds: 12));
      if (res.statusCode == 200) {
        return json.decode(res.body) as Map<String, dynamic>;
      }
    } catch (_) {}
    return {'status': false};
  }

  Future<Map<String, dynamic>> startTrip({
    required String userId,
    int rentalId = 0,
    String tipeAktivitas = 'pengantaran',
    double? lat,
    double? lng,
    double? accuracy,
  }) async {
    final uri = Uri.parse('${AppConstants.baseUrl}/kurir/start_trip');
    try {
      final res = await http.post(uri, body: {
        'user_id': userId,
        'rental_id': rentalId.toString(),
        'tipe_aktivitas': tipeAktivitas,
        if (lat != null) 'lat': lat.toString(),
        if (lng != null) 'lng': lng.toString(),
        if (accuracy != null) 'accuracy': accuracy.toString(),
      }).timeout(const Duration(seconds: 15));
      if (res.statusCode == 200) {
        return json.decode(res.body) as Map<String, dynamic>;
      }
    } catch (_) {}
    return {'status': false, 'message': 'Gagal memulai tracking'};
  }

  Future<bool> pingLocation({
    required String userId,
    required int tripId,
    required double lat,
    required double lng,
    double? accuracy,
    double? speed,
  }) async {
    final uri = Uri.parse('${AppConstants.baseUrl}/kurir/ping_location');
    try {
      final res = await http.post(uri, body: {
        'user_id': userId,
        'trip_id': tripId.toString(),
        'lat': lat.toString(),
        'lng': lng.toString(),
        if (accuracy != null) 'accuracy': accuracy.toString(),
        if (speed != null) 'speed': speed.toString(),
      }).timeout(const Duration(seconds: 10));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<bool> endTrip({
    required String userId,
    int tripId = 0,
    double? lat,
    double? lng,
  }) async {
    final uri = Uri.parse('${AppConstants.baseUrl}/kurir/end_trip');
    try {
      final res = await http.post(uri, body: {
        'user_id': userId,
        'trip_id': tripId.toString(),
        if (lat != null) 'lat': lat.toString(),
        if (lng != null) 'lng': lng.toString(),
      }).timeout(const Duration(seconds: 12));
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }
}
