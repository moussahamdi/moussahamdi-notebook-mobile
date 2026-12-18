import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;

import '../core/database_helper.dart';
import '../models/notebook_models.dart';
import 'usb_sync_service.dart';

class WirelessPeer {
  final String deviceId;
  final String deviceName;
  final String platform;
  final String host;
  final int port;
  final bool pinRequired;
  final DateTime lastSeen;

  const WirelessPeer({
    required this.deviceId,
    required this.deviceName,
    required this.platform,
    required this.host,
    this.port = WirelessShareService.httpPort,
    this.pinRequired = false,
    required this.lastSeen,
  });
}

/// Offline Peer-to-Peer Wireless Note Exchange & Full Wi-Fi / Hotspot Sync Service.
/// 100% protocol-compatible with Desktop `wireless_share_service.py`:
///   - Mobile ⇄ Mobile (send 1 note, send selected notes, or full two-way sync)
///   - Mobile ⇄ Desktop (send/receive notes or full two-way sync without USB cable)
class WirelessShareService {
  WirelessShareService._();
  static final WirelessShareService instance = WirelessShareService._();

  static const int httpPort = 18766;
  static const int discoveryPort = 18767;
  static const String appMagic = 'MOUSSAHAMDI_NOTEBOOK';

  HttpServer? _server;
  RawDatagramSocket? _udpSocket;
  Timer? _beaconTimer;
  String _pin = '';
  int _boundPort = httpPort;

  final _logCtrl = StreamController<String>.broadcast();
  final _receivedCtrl = StreamController<Map<String, dynamic>>.broadcast();

  Stream<String> get logStream => _logCtrl.stream;
  Stream<Map<String, dynamic>> get onReceived => _receivedCtrl.stream;

  bool get isRunning => _server != null;
  int get activePort => _boundPort;
  String get currentPin => _pin;

  void _log(String msg) {
    final ts = DateTime.now().toIso8601String().substring(11, 19);
    _logCtrl.add('[$ts] $msg');
  }

  /// List local Wi-Fi / Hotspot IPv4 addresses of this phone/tablet.
  Future<List<String>> getLocalIpAddresses() async {
    final ips = <String>[];
    try {
      final ifaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
        includeLoopback: false,
      );
      for (final iface in ifaces) {
        for (final addr in iface.addresses) {
          final ip = addr.address;
          if (!ip.startsWith('127.') && !ips.contains(ip)) {
            ips.add(ip);
          }
        }
      }
    } catch (_) {}
    return ips;
  }

  String _deviceName() {
    final host = Platform.localHostname.trim();
    if (host.isNotEmpty && host != 'localhost') {
      return '$host (${Platform.operatingSystem})';
    }
    return 'Mobile (${Platform.operatingSystem})';
  }

  Future<void> startReceiver({int port = httpPort, String pin = ''}) async {
    _pin = pin.trim();
    if (_server != null) return;

    _server = await HttpServer.bind(InternetAddress.anyIPv4, port, shared: true);
    _boundPort = _server!.port;
    _server!.listen(_handleRequest);

    await _startUdpBeacon();
    final ips = await getLocalIpAddresses();
    _log('📡 Wireless Receiver ON: ${ips.isEmpty ? '0.0.0.0' : ips.join(', ')}:$_boundPort');
  }

  Future<void> stopReceiver() async {
    _beaconTimer?.cancel();
    _beaconTimer = null;
    _udpSocket?.close();
    _udpSocket = null;
    await _server?.close(force: true);
    _server = null;
    _log('⏹ Wireless Receiver stopped');
  }

  Future<void> _startUdpBeacon() async {
    try {
      final devId = await DatabaseHelper.instance.getOrCreateDeviceId();
      final sock = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        discoveryPort,
        reuseAddress: true,
      );
      sock.broadcastEnabled = true;
      _udpSocket = sock;

      List<int> buildBeacon() => utf8.encode(jsonEncode({
            'type': 'ANNOUNCE',
            'app': appMagic,
            'proto': 1,
            'device_id': devId,
            'device_name': _deviceName(),
            'platform': 'mobile',
            'port': _boundPort,
            'pin_required': _pin.isNotEmpty,
            'version': '1.2.0',
          }));

      sock.listen((event) {
        if (event == RawSocketEvent.read) {
          final dg = sock.receive();
          if (dg == null) return;
          try {
            final msg = jsonDecode(utf8.decode(dg.data));
            if (msg is Map && msg['app'] == appMagic && msg['type'] == 'DISCOVER') {
              sock.send(buildBeacon(), dg.address, dg.port);
            }
          } catch (_) {}
        }
      });

      void sendBroadcast() {
        try {
          sock.send(buildBeacon(), InternetAddress('255.255.255.255'), discoveryPort);
        } catch (_) {}
      }

      sendBroadcast();
      _beaconTimer = Timer.periodic(const Duration(seconds: 2), (_) => sendBroadcast());
    } catch (e) {
      _log('⚠️ UDP auto-discovery unavailable (manual IP still works): $e');
    }
  }

  bool _checkPin(HttpRequest req) {
    if (_pin.isEmpty) return true;
    final supplied = (req.headers.value('x-pair-pin') ?? '').trim();
    if (supplied != _pin) {
      req.response
        ..statusCode = HttpStatus.forbidden
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({'ok': false, 'error': 'INVALID_PIN'}));
      req.response.close();
      return false;
    }
    return true;
  }

  File _safeMediaFile(Directory dataDir, String relPath) {
    final norm = relPath.replaceAll('\\', '/').replaceFirst(RegExp(r'^/+'), '');
    final parts = norm.split('/').where((e) => e.isNotEmpty).toList();
    if (parts.length != 2 ||
        !DatabaseHelper.mediaFolders.contains(parts[0]) ||
        parts[1].contains('..')) {
      throw ArgumentError('Unsafe media path: $relPath');
    }
    return File(p.join(dataDir.path, parts[0], parts[1]));
  }

  Future<void> _handleRequest(HttpRequest req) async {
    try {
      final path = req.uri.path;
      final dataDir = await DatabaseHelper.instance.dataDir;

      if (req.method == 'GET' && path == '/api/wireless/ping') {
        final devId = await DatabaseHelper.instance.getOrCreateDeviceId();
        req.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.json
          ..write(jsonEncode({
            'ok': true,
            'app': appMagic,
            'device_id': devId,
            'device_name': _deviceName(),
            'platform': 'mobile',
            'port': _boundPort,
            'pin_required': _pin.isNotEmpty,
            'version': '1.2.0',
          }));
        await req.response.close();
        return;
      }

      if (!_checkPin(req)) return;

      if (req.method == 'GET' && path == '/api/wireless/snapshot') {
        final snap = await UsbSyncService.instance.exportSnapshot();
        req.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.json
          ..write(jsonEncode(snap));
        await req.response.close();
        return;
      }

      if (req.method == 'GET' && path == '/api/wireless/media') {
        final rel = req.uri.queryParameters['path'] ?? '';
        final file = _safeMediaFile(dataDir, rel);
        if (!await file.exists()) {
          req.response
            ..statusCode = HttpStatus.notFound
            ..write('Not found');
          await req.response.close();
          return;
        }
        req.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.binary;
        await req.response.addStream(file.openRead());
        await req.response.close();
        return;
      }

      if (req.method == 'POST' && path == '/api/wireless/media') {
        final rel = req.uri.queryParameters['path'] ?? '';
        final dest = _safeMediaFile(dataDir, rel);
        await dest.parent.create(recursive: true);
        final tmp = File('${dest.path}.tmp');
        final sink = tmp.openWrite();
        await sink.addStream(req);
        await sink.close();
        await tmp.rename(dest.path);
        req.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.json
          ..write(jsonEncode({'ok': true, 'path': rel}));
        await req.response.close();
        return;
      }

      if (req.method == 'POST' &&
          (path == '/api/wireless/push-notes' || path == '/api/wireless/merge-snapshot')) {
        final raw = await utf8.decoder.bind(req).join();
        final payload = jsonDecode(raw) as Map<String, dynamic>;
        final report = await UsbSyncService.instance.mergeSnapshot(payload);
        final summary = <String, dynamic>{
          'ok': true,
          'mode': path == '/api/wireless/merge-snapshot' ? 'sync' : 'push',
          'peer_id': report.peerId,
          'peer_name': report.peerName,
          'sections_added': report.sectionsAdded,
          'notes_added': report.notesAdded,
          'notes_updated': report.notesUpdated,
          'comments_added': report.commentsAdded,
          'images_added': report.imagesAdded,
          'audio_added': report.audioAdded,
        };
        _log('📥 Received wirelessly from ${report.peerName}: +${report.notesAdded} notes, +${report.audioAdded} voice');
        _receivedCtrl.add(summary);
        req.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.json
          ..write(jsonEncode(summary));
        await req.response.close();
        return;
      }

      req.response
        ..statusCode = HttpStatus.notFound
        ..headers.contentType = ContentType.json
        ..write(jsonEncode({'ok': false, 'error': 'NOT_FOUND'}));
      await req.response.close();
    } catch (e) {
      _log('❌ Wireless server error: $e');
      try {
        req.response
          ..statusCode = HttpStatus.internalServerError
          ..headers.contentType = ContentType.json
          ..write(jsonEncode({'ok': false, 'error': e.toString()}));
        await req.response.close();
      } catch (_) {}
    }
  }

  /// Discover nearby phones, tablets & PCs running Wireless Receiver on the same Wi-Fi/Hotspot.
  Future<List<WirelessPeer>> discoverPeers({Duration timeout = const Duration(seconds: 2)}) async {
    final ownId = await DatabaseHelper.instance.getOrCreateDeviceId();
    final found = <String, WirelessPeer>{};
    RawDatagramSocket? sock;
    try {
      try {
        sock = await RawDatagramSocket.bind(
          InternetAddress.anyIPv4,
          discoveryPort,
          reuseAddress: true,
        );
      } catch (_) {
        sock = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0, reuseAddress: true);
      }
      sock.broadcastEnabled = true;

      final completer = Completer<void>();
      final sub = sock.listen((event) {
        if (event == RawSocketEvent.read) {
          final dg = sock?.receive();
          if (dg == null) return;
          try {
            final msg = jsonDecode(utf8.decode(dg.data));
            if (msg is! Map || msg['app'] != appMagic || msg['type'] == 'DISCOVER') return;
            final did = (msg['device_id'] ?? '').toString().trim();
            if (did.isEmpty || did == ownId) return;
            found[did] = WirelessPeer(
              deviceId: did,
              deviceName: (msg['device_name'] ?? dg.address.address).toString(),
              platform: (msg['platform'] ?? 'mobile').toString(),
              host: dg.address.address,
              port: (msg['port'] as num?)?.toInt() ?? httpPort,
              pinRequired: msg['pin_required'] == true,
              lastSeen: DateTime.now(),
            );
          } catch (_) {}
        }
      });

      final probe = utf8.encode(jsonEncode({'type': 'DISCOVER', 'app': appMagic}));
      try {
        sock.send(probe, InternetAddress('255.255.255.255'), discoveryPort);
      } catch (_) {}

      Timer(timeout, () {
        if (!completer.isCompleted) completer.complete();
      });
      await completer.future;
      await sub.cancel();
    } catch (_) {
    } finally {
      sock?.close();
    }
    final list = found.values.toList()
      ..sort((a, b) => a.deviceName.toLowerCase().compareTo(b.deviceName.toLowerCase()));
    return list;
  }

  ({String host, int port}) _parseHostPort(String rawInput, {int defaultPort = httpPort}) {
    var raw = rawInput.trim();
    if (raw.startsWith('http://')) raw = raw.substring(7);
    if (raw.startsWith('https://')) raw = raw.substring(8);
    raw = raw.split('/').first.trim();
    if (raw.contains(':')) {
      final parts = raw.split(':');
      final pNum = int.tryParse(parts.last.trim());
      if (pNum != null && pNum > 0) {
        return (host: parts.first.trim(), port: pNum);
      }
    }
    return (host: raw, port: defaultPort);
  }

  Map<String, String> _headers(String pin, {String? contentType}) {
    final h = <String, String>{};
    if (pin.trim().isNotEmpty) h['X-Pair-Pin'] = pin.trim();
    if (contentType != null) h['Content-Type'] = contentType;
    return h;
  }

  /// Send 1 or more selected notes (including voice clips, random icons, images & profiles) wirelessly!
  Future<Map<String, dynamic>> sendNotesToPeer({
    required List<int> noteIds,
    required String hostOrIp,
    int port = httpPort,
    String pin = '',
  }) async {
    final hp = _parseHostPort(hostOrIp, defaultPort: port);
    if (hp.host.isEmpty) throw ArgumentError('Target IP address is required');
    final base = 'http://${hp.host}:${hp.port}';
    final dataDir = await DatabaseHelper.instance.dataDir;

    final exported = await UsbSyncService.instance.exportSelectedNotesBundle(noteIds);
    var sentMedia = 0;

    for (final rel in exported.mediaPaths) {
      final file = _safeMediaFile(dataDir, rel);
      if (!await file.exists()) continue;
      final uri = Uri.parse('$base/api/wireless/media').replace(queryParameters: {'path': rel});
      final resp = await http
          .post(
            uri,
            headers: _headers(pin, contentType: 'application/octet-stream'),
            body: await file.readAsBytes(),
          )
          .timeout(const Duration(seconds: 120));
      if (resp.statusCode != 200) {
        throw HttpException('Media upload failed (${resp.statusCode}): ${resp.body}');
      }
      sentMedia++;
    }

    final pushResp = await http
        .post(
          Uri.parse('$base/api/wireless/push-notes'),
          headers: _headers(pin, contentType: 'application/json; charset=utf-8'),
          body: jsonEncode(exported.bundle),
        )
        .timeout(const Duration(seconds: 60));

    if (pushResp.statusCode == 403) {
      throw const HttpException('Invalid pairing PIN (403)');
    }
    if (pushResp.statusCode != 200) {
      throw HttpException('Send failed (${pushResp.statusCode}): ${pushResp.body}');
    }

    final res = jsonDecode(pushResp.body) as Map<String, dynamic>;
    res['media_sent'] = sentMedia;
    res['notes_sent'] = (exported.bundle['notes'] as List).length;
    _log('📤 Sent ${res['notes_sent']} note(s) & $sentMedia media to ${hp.host}:${hp.port}');
    return res;
  }

  /// Full two-way wireless sync with another Mobile or Desktop device over Wi-Fi / Hotspot!
  Future<SyncReportModel> syncWithPeer({
    required String hostOrIp,
    int port = httpPort,
    String pin = '',
  }) async {
    final hp = _parseHostPort(hostOrIp, defaultPort: port);
    if (hp.host.isEmpty) throw ArgumentError('Target IP address is required');
    final base = 'http://${hp.host}:${hp.port}';
    final dataDir = await DatabaseHelper.instance.dataDir;

    _log('🔄 Starting wireless sync with ${hp.host}:${hp.port}...');
    final snapResp = await http
        .get(Uri.parse('$base/api/wireless/snapshot'), headers: _headers(pin))
        .timeout(const Duration(seconds: 120));
    if (snapResp.statusCode == 403) {
      throw const HttpException('Invalid pairing PIN (403)');
    }
    if (snapResp.statusCode != 200) {
      throw HttpException('Snapshot fetch failed (${snapResp.statusCode})');
    }

    final remoteSnap = jsonDecode(snapResp.body) as Map<String, dynamic>;
    final localManifest = await UsbSyncService.instance.buildMediaManifest(dataDir);
    final remoteManifest = (remoteSnap['media_manifest'] as Map?)?.cast<String, dynamic>() ?? const {};

    var mediaPulled = 0;
    for (final entry in remoteManifest.entries) {
      final rel = entry.key;
      final remSha = (entry.value as Map?)?['sha256'];
      final locSha = localManifest[rel]?['sha256'];
      if (locSha != remSha) {
        final uri = Uri.parse('$base/api/wireless/media').replace(queryParameters: {'path': rel});
        final mResp = await http
            .get(uri, headers: _headers(pin))
            .timeout(const Duration(seconds: 120));
        if (mResp.statusCode == 200) {
          final dest = _safeMediaFile(dataDir, rel);
          await dest.parent.create(recursive: true);
          await dest.writeAsBytes(mResp.bodyBytes, flush: true);
          mediaPulled++;
        }
      }
    }

    final merged = await UsbSyncService.instance.mergeSnapshot(remoteSnap);

    // Push updated local snapshot + missing media back to peer
    final updatedSnap = await UsbSyncService.instance.exportSnapshot();
    final updatedManifest = (updatedSnap['media_manifest'] as Map?)?.cast<String, dynamic>() ?? const {};
    var mediaPushed = 0;
    for (final entry in updatedManifest.entries) {
      final rel = entry.key;
      final locSha = (entry.value as Map?)?['sha256'];
      final remSha = (remoteManifest[rel] as Map?)?['sha256'];
      if (locSha != remSha) {
        final src = _safeMediaFile(dataDir, rel);
        if (await src.exists()) {
          final uri = Uri.parse('$base/api/wireless/media').replace(queryParameters: {'path': rel});
          final upResp = await http
              .post(
                uri,
                headers: _headers(pin, contentType: 'application/octet-stream'),
                body: await src.readAsBytes(),
              )
              .timeout(const Duration(seconds: 120));
          if (upResp.statusCode == 200) mediaPushed++;
        }
      }
    }

    final pushSnapResp = await http
        .post(
          Uri.parse('$base/api/wireless/merge-snapshot'),
          headers: _headers(pin, contentType: 'application/json; charset=utf-8'),
          body: jsonEncode(updatedSnap),
        )
        .timeout(const Duration(seconds: 120));
    if (pushSnapResp.statusCode != 200) {
      throw HttpException('Peer merge failed (${pushSnapResp.statusCode})');
    }

    final finalReport = SyncReportModel(
      peerId: merged.peerId,
      peerName: merged.peerName,
      sectionsAdded: merged.sectionsAdded,
      sectionsUpdated: merged.sectionsUpdated,
      notesAdded: merged.notesAdded,
      notesUpdated: merged.notesUpdated,
      notesDeleted: merged.notesDeleted,
      commentsAdded: merged.commentsAdded,
      imagesAdded: merged.imagesAdded,
      audioAdded: merged.audioAdded,
      mediaPulled: mediaPulled,
      mediaPushed: mediaPushed,
    );
    _log(
      '✅ Wireless sync OK with ${finalReport.peerName}: '
      '+${finalReport.notesAdded} notes, ~${finalReport.notesUpdated} upd, '
      'media ↓$mediaPulled / ↑$mediaPushed',
    );
    return finalReport;
  }
}
