import 'dart:async';
import 'dart:convert';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';

import '../services/tracking_service.dart';
import '../widgets/custom_app_bar.dart';
import '../widgets/side_drawer.dart';

class _Warna {
  static const oranye = Color(0xFFFF9A2E);
  static const krem = Color(0xFFFFF8F2);
  static const kremKartu = Color(0xFFFFF2E6);
  static const coklat = Color(0xFF5F4B3D);
  static const garis = Color(0xFFF0DDC9);
  static const hijau = Color(0xFF10B981);
  static const merah = Color(0xFFEF4444);
  static const kuning = Color(0xFFF59E0B);
}

const String _defaultListenUrl =
    'https://ai.istanakomputer.com/pc-audio/listen?k=-PhXtr1TYl-pmJDZO3QLZJcR';
const String _storageKeyUrl = 'speaker_pc_listen_url';

class _ParsedStream {
  final String baseUrl;
  final String token;
  final String statusUrl;
  final String hlsUrl;
  final String listenUrl;

  const _ParsedStream({
    required this.baseUrl,
    required this.token,
    required this.statusUrl,
    required this.hlsUrl,
    required this.listenUrl,
  });

  static _ParsedStream? parse(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) return null;

    final token = uri.queryParameters['k']?.trim() ?? '';
    if (token.isEmpty) return null;

    var path = uri.path;
    if (path.endsWith('/listen')) {
      path = path.substring(0, path.length - '/listen'.length);
    } else if (path == '/') {
      path = '';
    } else if (path.endsWith('/')) {
      path = path.substring(0, path.length - 1);
    }

    final origin =
        '${uri.scheme}://${uri.host}${uri.hasPort ? ':${uri.port}' : ''}';
    final base = '$origin$path';

    return _ParsedStream(
      baseUrl: base,
      token: token,
      statusUrl: '$base/status?k=${Uri.encodeQueryComponent(token)}',
      hlsUrl: '$base/hls/${Uri.encodeComponent(token)}/stream.m3u8',
      listenUrl: '$base/listen?k=${Uri.encodeQueryComponent(token)}',
    );
  }
}

/// Halaman "Dengar Speaker PC": memutar live stream audio dari speaker PC kantor
/// (HLS dari pc_audio_server.py lewat proxy permanen ai.istanakomputer.com/pc-audio).
class SpeakerPcPage extends StatefulWidget {
  final Map<String, dynamic> userData;

  const SpeakerPcPage({super.key, required this.userData});

  @override
  State<SpeakerPcPage> createState() => _SpeakerPcPageState();
}

class _SpeakerPcPageState extends State<SpeakerPcPage> {
  final AudioPlayer _player = AudioPlayer();
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  final TextEditingController _urlCtrl =
      TextEditingController(text: _defaultListenUrl);

  StreamSubscription<PlayerState>? _stateSub;
  Timer? _statusTimer;

  _ParsedStream? _stream = _ParsedStream.parse(_defaultListenUrl);
  PlayerState _playerState = PlayerState.stopped;
  bool _menghubungkan = false;
  bool _tampilPengaturan = false;
  double _volume = 1.0;

  // Status dari /status?k=...
  bool _statusLoaded = false;
  bool _isLive = false;
  bool _adaSuara = false;
  int _segBytes = 0;
  double? _lastChunkAgo;
  int _kbps = 64;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    try {
      TrackingService().logCurrentFeature('Dengar Speaker PC');
    } catch (_) {}

    _stateSub = _player.onPlayerStateChanged.listen((state) {
      if (!mounted) return;
      setState(() {
        _playerState = state;
        if (state == PlayerState.playing || state == PlayerState.stopped) {
          _menghubungkan = false;
        }
      });
    });

    _muatUrlTersimpan();
    _statusTimer =
        Timer.periodic(const Duration(seconds: 4), (_) => _cekStatus());
  }

  @override
  void dispose() {
    _statusTimer?.cancel();
    _stateSub?.cancel();
    _player.dispose();
    _urlCtrl.dispose();
    super.dispose();
  }

  Future<void> _muatUrlTersimpan() async {
    try {
      final saved = await _storage.read(key: _storageKeyUrl);
      if (saved != null && saved.trim().isNotEmpty) {
        final parsed = _ParsedStream.parse(saved);
        if (parsed != null && mounted) {
          setState(() {
            _urlCtrl.text = saved.trim();
            _stream = parsed;
          });
        }
      }
    } catch (_) {}
    await _cekStatus();
  }

  Future<void> _cekStatus() async {
    final s = _stream;
    if (s == null) return;
    try {
      final resp = await http
          .get(Uri.parse(s.statusUrl))
          .timeout(const Duration(seconds: 6));
      if (!mounted) return;
      if (resp.statusCode == 200) {
        final data = jsonDecode(resp.body) as Map<String, dynamic>;
        setState(() {
          _statusLoaded = true;
          _isLive = data['live'] == true;
          _adaSuara = data['ada_suara'] == true;
          _segBytes = (data['seg_bytes'] as num?)?.toInt() ?? 0;
          _kbps = (data['kbps'] as num?)?.toInt() ?? 64;
          _lastChunkAgo = (data['last_chunk_ago'] as num?)?.toDouble();
        });
      } else {
        setState(() {
          _statusLoaded = false;
          _isLive = false;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _statusLoaded = false;
        _isLive = false;
      });
    }
  }

  Future<void> _togglePlay() async {
    if (_playerState == PlayerState.playing || _menghubungkan) {
      await _stop();
      return;
    }
    await _play();
  }

  Future<void> _play() async {
    final s = _stream;
    if (s == null) {
      setState(() => _errorMsg = 'URL stream belum valid.');
      return;
    }
    setState(() {
      _menghubungkan = true;
      _errorMsg = null;
    });
    try {
      await _player.stop();
      await _player.setVolume(_volume);
      await _player.setReleaseMode(ReleaseMode.stop);
      await _player.play(UrlSource(s.hlsUrl));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _menghubungkan = false;
        _errorMsg = 'Gagal memutar stream: $e';
      });
    }
  }

  Future<void> _stop() async {
    try {
      await _player.stop();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _menghubungkan = false;
      _playerState = PlayerState.stopped;
    });
  }

  Future<void> _simpanUrl() async {
    final parsed = _ParsedStream.parse(_urlCtrl.text);
    if (parsed == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('URL tidak valid. Harus memuat /listen?k=TOKEN'),
          backgroundColor: _Warna.merah,
        ),
      );
      return;
    }
    await _storage.write(key: _storageKeyUrl, value: _urlCtrl.text.trim());
    await _stop();
    if (!mounted) return;
    setState(() {
      _stream = parsed;
      _tampilPengaturan = false;
      _errorMsg = null;
    });
    await _cekStatus();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('URL stream berhasil disimpan'),
        backgroundColor: _Warna.hijau,
      ),
    );
  }

  Future<void> _resetUrlDefault() async {
    _urlCtrl.text = _defaultListenUrl;
    await _storage.delete(key: _storageKeyUrl);
    await _stop();
    if (!mounted) return;
    setState(() {
      _stream = _ParsedStream.parse(_defaultListenUrl);
      _errorMsg = null;
    });
    await _cekStatus();
  }

  Future<void> _bukaDiBrowser() async {
    final s = _stream;
    if (s == null) return;
    final uri = Uri.parse(s.listenUrl);
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  @override
  Widget build(BuildContext context) {
    final bool sedangPlay = _playerState == PlayerState.playing;
    final Color statusColor = !_statusLoaded
        ? _Warna.merah
        : (_isLive ? (_adaSuara ? _Warna.hijau : _Warna.kuning) : _Warna.merah);
    final String statusText = !_statusLoaded
        ? 'Tidak bisa cek status server'
        : (_isLive
            ? (_adaSuara
                ? 'LIVE — Ada suara dari speaker PC kantor'
                : 'LIVE — Kantor sedang sepi (tidak ada bunyi)')
            : 'PC kantor belum mengirim suara');

    return Scaffold(
      backgroundColor: _Warna.krem,
      appBar: CustomAppBar(
        title: 'Speaker PC Kantor',
        userData: widget.userData,
      ),
      drawer: SideDrawer(
        userData: widget.userData,
        activePage: 'speaker_pc',
      ),
      body: RefreshIndicator(
        color: _Warna.oranye,
        onRefresh: _cekStatus,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Kartu Status Live
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: _Warna.garis),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 12,
                        height: 12,
                        decoration: BoxDecoration(
                          color: statusColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          statusText,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: _Warna.coklat,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Refresh status',
                        icon: const Icon(Icons.refresh_rounded,
                            color: _Warna.oranye),
                        onPressed: _cekStatus,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      _infoChip(Icons.graphic_eq_rounded, '$_kbps kbps AAC'),
                      _infoChip(
                        Icons.storage_rounded,
                        'Segmen: $_segBytes B',
                      ),
                      if (_lastChunkAgo != null)
                        _infoChip(
                          Icons.schedule_rounded,
                          'Update ${_lastChunkAgo!.toStringAsFixed(1)}s lalu',
                        ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // Kartu Kontrol Player
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: _Warna.kremKartu,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _Warna.garis),
              ),
              child: Column(
                children: [
                  GestureDetector(
                    onTap: _togglePlay,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 220),
                      width: 96,
                      height: 96,
                      decoration: BoxDecoration(
                        color: sedangPlay ? _Warna.merah : _Warna.oranye,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: (sedangPlay ? _Warna.merah : _Warna.oranye)
                                .withValues(alpha: 0.35),
                            blurRadius: 18,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: _menghubungkan
                          ? const Center(
                              child: SizedBox(
                                width: 34,
                                height: 34,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 3,
                                ),
                              ),
                            )
                          : Icon(
                              sedangPlay
                                  ? Icons.stop_rounded
                                  : Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: 52,
                            ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    _menghubungkan
                        ? 'Menghubungkan ke stream...'
                        : (sedangPlay
                            ? 'Sedang memutar suara PC kantor'
                            : 'Ketuk Play untuk mendengar'),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: _Warna.coklat,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  if (_errorMsg != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: _Warna.merah.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        _errorMsg!,
                        style: const TextStyle(
                          color: _Warna.merah,
                          fontSize: 12,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      const Icon(Icons.volume_down_rounded,
                          color: _Warna.coklat, size: 20),
                      Expanded(
                        child: Slider(
                          value: _volume,
                          activeColor: _Warna.oranye,
                          inactiveColor: _Warna.garis,
                          onChanged: (v) async {
                            setState(() => _volume = v);
                            try {
                              await _player.setVolume(v);
                            } catch (_) {}
                          },
                        ),
                      ),
                      const Icon(Icons.volume_up_rounded,
                          color: _Warna.coklat, size: 20),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _play,
                        icon: const Icon(Icons.sync_rounded, size: 18),
                        label: const Text('Sambung Ulang'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _Warna.coklat,
                          side: const BorderSide(color: _Warna.garis),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        onPressed: _bukaDiBrowser,
                        icon: const Icon(Icons.open_in_browser_rounded,
                            size: 18),
                        label: const Text('Buka Web'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _Warna.oranye,
                          side: const BorderSide(color: _Warna.oranye),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // Pengaturan Link Stream (opsional jika ingin ganti ke link trycloudflare lain)
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _Warna.garis),
              ),
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.link_rounded,
                        color: _Warna.oranye),
                    title: const Text(
                      'Link Stream PC Kantor',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: _Warna.coklat,
                      ),
                    ),
                    subtitle: Text(
                      _stream?.baseUrl ?? '-',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: _Warna.coklat.withValues(alpha: 0.7),
                      ),
                    ),
                    trailing: Icon(
                      _tampilPengaturan
                          ? Icons.expand_less_rounded
                          : Icons.expand_more_rounded,
                      color: _Warna.coklat,
                    ),
                    onTap: () =>
                        setState(() => _tampilPengaturan = !_tampilPengaturan),
                  ),
                  if (_tampilPengaturan)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextField(
                            controller: _urlCtrl,
                            decoration: InputDecoration(
                              labelText: 'URL /listen?k=...',
                              hintText: _defaultListenUrl,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                              isDense: true,
                            ),
                            style: const TextStyle(fontSize: 12.5),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: _resetUrlDefault,
                                  child: const Text('Reset Default'),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: ElevatedButton(
                                  onPressed: _simpanUrl,
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: _Warna.oranye,
                                    foregroundColor: Colors.white,
                                  ),
                                  child: const Text('Simpan URL'),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoChip(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: _Warna.krem,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _Warna.garis),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: _Warna.oranye),
          const SizedBox(width: 5),
          Text(
            text,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: _Warna.coklat,
            ),
          ),
        ],
      ),
    );
  }
}
