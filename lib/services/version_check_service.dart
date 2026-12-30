import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'log_service.dart';
import '../constants.dart';


class AppUpdateInfo {
  final String version;
  final int? build;
  final String downloadLink;
  final bool isForceUpdate;
  final String? releaseNotes;

  AppUpdateInfo({
    required this.version,
    required this.downloadLink,
    this.build,
    this.isForceUpdate = false,
    this.releaseNotes,
  });

  /// Mendukung dua bentuk JSON:
  ///  - Endpoint baru `/erp/app-version`: {versi, build, wajib, catatan, tautan}
  ///  - Endpoint lama: {version, link, force, notes}
  factory AppUpdateInfo.fromJson(Map<String, dynamic> json) {
    final rawVersion = json['versi'] ?? json['version'] ?? '0.0.0';
    final rawLink = json['tautan'] ?? json['link'] ?? '';
    final rawForce = json['wajib'] ?? json['force'] ?? false;
    final rawNotes = json['catatan'] ?? json['notes'];
    final rawBuild = json['build'] ?? json['build_number'];

    return AppUpdateInfo(
      version: rawVersion.toString(),
      build: rawBuild == null ? null : int.tryParse(rawBuild.toString()),
      downloadLink: rawLink.toString(),
      isForceUpdate: rawForce == true ||
          rawForce.toString().toLowerCase() == 'true' ||
          rawForce.toString() == '1',
      releaseNotes: rawNotes?.toString(),
    );
  }
}

class VersionCheckService {
  // Sumber utama: GitHub Releases API publik (tanpa login, tidak perlu input manual di HRIS).
  static const String _githubLatestReleaseUrl =
      'https://api.github.com/repos/My-ISN/My-ISN/releases/latest';

  // Fallback: endpoint JSON HRIS/ERP bila GitHub API gagal/rate-limit.
  static const String _fallbackHrisUrl = AppConstants.appVersionUrl;

  // Timeout pendek supaya aplikasi tidak menunggu lama bila server lambat/mati.
  static const Duration _timeout = Duration(seconds: 6);

  /// Kunci penyimpanan versi yang sudah ditolak pengguna ("Nanti").
  static const String _dismissedVersionKey = 'dismissed_app_update';

  /// Storage yang sama dengan bagian lain aplikasi (encryptedSharedPreferences).
  static const FlutterSecureStorage _storage = FlutterSecureStorage(
    aOptions: AppConstants.kAndroidOptions,
  );

  /// Mengembalikan [AppUpdateInfo] bila ada versi lebih baru dari aplikasi
  /// yang terpasang, atau `null` bila tidak ada / gagal memeriksa.
  ///
  /// Semua kesalahan (timeout, koneksi, JSON rusak, dll.) diabaikan agar
  /// aplikasi tetap berjalan normal.
  static Future<AppUpdateInfo?> checkForUpdate() async {
    final latestUpdate = await getLatestVersionInfo();
    if (latestUpdate == null) return null;

    PackageInfo packageInfo;
    try {
      packageInfo = await PackageInfo.fromPlatform();
    } catch (e) {
      Log.w('VersionCheckService: gagal membaca PackageInfo: $e');
      return null;
    }

    final int currentBuild = int.tryParse(packageInfo.buildNumber) ?? 0;

    AppUpdateInfo? newer;

    // Bandingkan versionCode (build number) bila server mengirim `build`.
    if (latestUpdate.build != null) {
      if (latestUpdate.build! > currentBuild) newer = latestUpdate;
    } else {
      // Fallback: bandingkan string versi bila `build` tidak tersedia.
      final String currentVersion =
          "${packageInfo.version}+${packageInfo.buildNumber}";
      if (_isVersionNewer(currentVersion, latestUpdate.version)) {
        newer = latestUpdate;
      }
    }

    if (newer == null) return null;

    // Update wajib selalu ditampilkan. Update opsional tidak diulang bila
    // pengguna sudah menekan "Nanti" untuk versi/build yang sama.
    if (!newer.isForceUpdate && await _isDismissed(newer)) {
      return null;
    }
    return newer;
  }

  /// Menandai pembaruan sebagai "sudah ditolak" (tombol "Nanti") supaya dialog
  /// tidak muncul berulang-ulang di setiap pembukaan aplikasi.
  static Future<void> markAsDismissed(AppUpdateInfo info) async {
    try {
      await _storage.write(
        key: _dismissedVersionKey,
        value: _dismissKey(info),
      );
    } catch (e) {
      Log.w('VersionCheckService: gagal menyimpan status "Nanti": $e');
    }
  }

  /// `true` bila pengguna sudah menekan "Nanti" untuk versi/build yang sama.
  static Future<bool> _isDismissed(AppUpdateInfo info) async {
    try {
      final String? dismissed = await _storage.read(key: _dismissedVersionKey);
      return dismissed != null && dismissed == _dismissKey(info);
    } catch (e) {
      Log.w('VersionCheckService: gagal membaca status "Nanti": $e');
      return false;
    }
  }

  /// Penanda versi: pakai versionCode (`build`) bila ada, jika tidak pakai
  /// string versi. Versi yang lebih baru menampilkan dialog kembali.
  static String _dismissKey(AppUpdateInfo info) =>
      info.build?.toString() ?? info.version;

  /// Mengambil info rilis terbaru (prioritas GitHub Releases, fallback ke HRIS).
  static Future<AppUpdateInfo?> getLatestVersionInfo() async {
    final ghInfo = await _fetchFromGitHubRelease();
    if (ghInfo != null) return ghInfo;
    return _fetchFromHris();
  }

  static Future<AppUpdateInfo?> _fetchFromGitHubRelease() async {
    try {
      final response = await http.get(
        Uri.parse(_githubLatestReleaseUrl),
        headers: const {
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'My-ISN-App',
        },
      ).timeout(_timeout);

      if (response.statusCode != 200) {
        Log.w('VersionCheckService: GitHub API returned ${response.statusCode}');
        return null;
      }

      final data = json.decode(response.body);
      if (data is! Map<String, dynamic>) return null;

      final tag = (data['tag_name'] ?? '').toString().trim();
      final match = RegExp(r'(\d+\.\d+\.\d+)(?:[-+](\d+))?').firstMatch(tag);
      if (match == null) return null;

      final version = match.group(1)!;
      final build = match.group(2) != null ? int.tryParse(match.group(2)!) : null;

      String apkUrl = '';
      final assets = data['assets'];
      if (assets is List) {
        for (final a in assets) {
          if (a is Map && (a['name'] ?? '').toString().toLowerCase().endsWith('.apk')) {
            apkUrl = (a['browser_download_url'] ?? '').toString();
            break;
          }
        }
      }
      if (apkUrl.isEmpty) return null;

      final body = (data['body'] ?? '').toString();
      final isForce = body.contains('[FORCE_UPDATE]') || body.contains('FORCE_UPDATE');

      return AppUpdateInfo(
        version: version,
        build: build,
        downloadLink: apkUrl,
        isForceUpdate: isForce,
        releaseNotes: body.isNotEmpty ? body : null,
      );
    } catch (e) {
      Log.w('VersionCheckService: gagal ambil GitHub Release: $e');
      return null;
    }
  }

  static Future<AppUpdateInfo?> _fetchFromHris() async {
    try {
      final response = await http
          .get(Uri.parse(_fallbackHrisUrl))
          .timeout(_timeout);

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data is Map<String, dynamic>) {
          if (data['version_info'] != null) {
            return AppUpdateInfo.fromJson(
              Map<String, dynamic>.from(data['version_info']),
            );
          }
          return AppUpdateInfo.fromJson(data);
        }
      } else {
        Log.w('VersionCheckService: HRIS returned ${response.statusCode}');
      }
    } catch (e) {
      Log.w('VersionCheckService: gagal mengambil info versi HRIS: $e');
    }
    return null;
  }

  static bool _isVersionNewer(String current, String latest) {
    try {
      // Normalize versions (remove build number + if present)
      String cleanCurrent = current.split('+')[0];
      String cleanLatest = latest.split('+')[0];

      List<int> currentParts = cleanCurrent
          .split('.')
          .map((s) => int.tryParse(s) ?? 0)
          .toList();
      List<int> latestParts = cleanLatest
          .split('.')
          .map((s) => int.tryParse(s) ?? 0)
          .toList();

      for (int i = 0; i < latestParts.length; i++) {
        int currentPart = i < currentParts.length ? currentParts[i] : 0;
        if (latestParts[i] > currentPart) return true;
        if (latestParts[i] < currentPart) return false;
      }

      // If version parts are equal, check build number if available
      if (current.contains('+') && latest.contains('+')) {
        int currentBuild = int.tryParse(current.split('+')[1]) ?? 0;
        int latestBuild = int.tryParse(latest.split('+')[1]) ?? 0;
        return latestBuild > currentBuild;
      }

      return false;
    } catch (e) {
      return false;
    }
  }
}
