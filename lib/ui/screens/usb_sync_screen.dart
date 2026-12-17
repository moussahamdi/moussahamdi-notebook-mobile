import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../models/notebook_models.dart';
import '../../services/notebook_repository.dart';
import '../../services/usb_sync_service.dart';
import '../../services/wireless_share_service.dart';

class UsbSyncScreen extends StatefulWidget {
  final AppI18n i18n;
  final VoidCallback onDataChanged;

  const UsbSyncScreen({
    super.key,
    required this.i18n,
    required this.onDataChanged,
  });

  @override
  State<UsbSyncScreen> createState() => _UsbSyncScreenState();
}

class _UsbSyncScreenState extends State<UsbSyncScreen> {
  final _sync = UsbSyncService.instance;
  final _wireless = WirelessShareService.instance;
  final _repo = NotebookRepository();

  final _recvPinCtrl = TextEditingController();
  final _targetIpCtrl = TextEditingController();
  final _targetPinCtrl = TextEditingController();

  final List<String> _logs = [];
  StreamSubscription<String>? _logSub;
  StreamSubscription<String>? _wLogSub;
  StreamSubscription? _doneSub;
  StreamSubscription? _wRecvSub;

  Map<String, int> _stats = {};
  List<Map<String, Object?>> _history = [];
  List<String> _localIps = [];
  List<WirelessPeer> _peers = [];

  bool _folderBusy = false;
  bool _scanningPeers = false;
  bool _wirelessBusy = false;

  @override
  void initState() {
    super.initState();
    _logSub = _sync.logStream.listen(_pushLog);
    _wLogSub = _wireless.logStream.listen(_pushLog);
    _doneSub = _sync.onSyncCompleted.listen((_) {
      widget.onDataChanged();
      _loadStats();
    });
    _wRecvSub = _wireless.onReceived.listen((_) {
      widget.onDataChanged();
      _loadStats();
    });
    _loadStats();
    _refreshLocalIps();
    _scanWirelessPeers();
  }

  void _pushLog(String line) {
    if (!mounted) return;
    setState(() {
      _logs.insert(0, line);
      if (_logs.length > 50) _logs.removeLast();
    });
  }

  @override
  void dispose() {
    _logSub?.cancel();
    _wLogSub?.cancel();
    _doneSub?.cancel();
    _wRecvSub?.cancel();
    _recvPinCtrl.dispose();
    _targetIpCtrl.dispose();
    _targetPinCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadStats() async {
    final s = await _repo.getStats();
    final h = await _repo.listSyncHistory();
    if (!mounted) return;
    setState(() {
      _stats = s;
      _history = h;
    });
  }

  Future<void> _refreshLocalIps() async {
    final ips = await _wireless.getLocalIpAddresses();
    if (!mounted) return;
    setState(() => _localIps = ips);
  }

  Future<void> _toggleWirelessReceiver() async {
    if (_wireless.isRunning) {
      await _wireless.stopReceiver();
    } else {
      await _wireless.startReceiver(pin: _recvPinCtrl.text.trim());
    }
    await _refreshLocalIps();
    if (mounted) setState(() {});
  }

  Future<void> _scanWirelessPeers() async {
    setState(() => _scanningPeers = true);
    final found = await _wireless.discoverPeers(timeout: const Duration(milliseconds: 1600));
    if (!mounted) return;
    setState(() {
      _peers = found;
      _scanningPeers = false;
      if (_targetIpCtrl.text.trim().isEmpty && found.isNotEmpty) {
        _targetIpCtrl.text = '${found.first.host}:${found.first.port}';
      }
    });
  }

  Future<void> _pickAndSendNotesWirelessly() async {
    final target = _targetIpCtrl.text.trim();
    if (target.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.i18n.t('wireless_ip_hint'))),
      );
      return;
    }
    final notes = await _repo.listNotes(limit: 120);
    if (!mounted) return;
    if (notes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.i18n.t('no_notes'))),
      );
      return;
    }

    final selectedIds = <int>{};
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: SizedBox(
            height: MediaQuery.of(ctx).size.height * 0.72,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${widget.i18n.t('wireless_pick_notes')} (${selectedIds.length})',
                          style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: selectedIds.isEmpty ? null : () => Navigator.pop(ctx, true),
                        icon: const Icon(Icons.send_rounded, size: 18),
                        label: Text(widget.i18n.t('send_wirelessly')),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: ListView.builder(
                    itemCount: notes.length,
                    itemBuilder: (_, idx) {
                      final NoteModel n = notes[idx];
                      final checked = selectedIds.contains(n.id);
                      return CheckboxListTile(
                        value: checked,
                        onChanged: (v) {
                          setSheetState(() {
                            if (v == true) {
                              selectedIds.add(n.id);
                            } else {
                              selectedIds.remove(n.id);
                            }
                          });
                        },
                        secondary: Text(n.icon, style: const TextStyle(fontSize: 26)),
                        title: Text(n.titleLine, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(
                          '${widget.i18n.noteTypeLabel(n.noteType)}'
                          '${n.audioCount > 0 ? ' • 🎙️×${n.audioCount}' : ''}'
                          '${n.imageCount > 0 ? ' • 🖼️×${n.imageCount}' : ''}',
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (confirmed != true || selectedIds.isEmpty || !mounted) return;
    setState(() => _wirelessBusy = true);
    try {
      final res = await _wireless.sendNotesToPeer(
        noteIds: selectedIds.toList(),
        hostOrIp: target,
        pin: _targetPinCtrl.text.trim(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.i18n.isAr
                ? '✅ تم إرسال ${res['notes_sent']} ملاحظة و${res['media_sent']} وسائط لاسلكياً'
                : '✅ Sent ${res['notes_sent']} note(s) & ${res['media_sent']} media wirelessly',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('❌ $e')));
    } finally {
      if (mounted) setState(() => _wirelessBusy = false);
    }
  }

  Future<void> _runWirelessFullSync() async {
    final target = _targetIpCtrl.text.trim();
    if (target.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(widget.i18n.t('wireless_ip_hint'))),
      );
      return;
    }
    setState(() => _wirelessBusy = true);
    try {
      final rep = await _wireless.syncWithPeer(
        hostOrIp: target,
        pin: _targetPinCtrl.text.trim(),
      );
      widget.onDataChanged();
      await _loadStats();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.i18n.isAr
                ? '✅ تمت المزامنة اللاسلكية: +${rep.notesAdded} ملاحظة، ~${rep.notesUpdated} محدّثة، وسائط (${rep.mediaPulled}↓ / ${rep.mediaPushed}↑)'
                : '✅ Wireless sync OK: +${rep.notesAdded} notes, ~${rep.notesUpdated} updated, media (${rep.mediaPulled} in / ${rep.mediaPushed} out)',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('❌ $e')));
    } finally {
      if (mounted) setState(() => _wirelessBusy = false);
    }
  }

  Future<void> _toggleUsbServer() async {
    if (_sync.isServerRunning) {
      await _sync.stopUsbServer();
    } else {
      await _sync.startUsbServer();
    }
    if (mounted) setState(() {});
  }

  Future<void> _syncFolder() async {
    // ignore: deprecated_member_use
    final dirPath = await FilePicker.getDirectoryPath(
      dialogTitle: widget.i18n.t('sync_with_folder'),
    );
    if (dirPath == null || !mounted) return;
    setState(() => _folderBusy = true);
    try {
      final report = await _sync.syncWithFolder(dirPath);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.i18n.isAr
                ? 'تمت مزامنة المجلد: +${report.notesAdded} ملاحظة، ~${report.notesUpdated} محدّثة، صور/صوتيات (${report.mediaPulled}↑ / ${report.mediaPushed}↓)'
                : 'Folder sync OK: +${report.notesAdded} notes, ~${report.notesUpdated} updated, media (${report.mediaPulled} in / ${report.mediaPushed} out)',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Sync error: $e')));
    } finally {
      if (mounted) {
        setState(() => _folderBusy = false);
        await _loadStats();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final cs = Theme.of(context).colorScheme;
    final usbRunning = _sync.isServerRunning;
    final wRunning = _wireless.isRunning;
    final ipDisplay = _localIps.isEmpty
        ? 'Wi-Fi / Hotspot :${_wireless.activePort}'
        : _localIps.map((ip) => '$ip:${_wireless.activePort}').join('  |  ');
    const desktopCmd = 'python -m notebook_app.services.usb_sync_service sync-adb';

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        // Stats bar
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  i18n.t('sync_stats'),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    Chip(label: Text('🎙️ ${i18n.t('voice_notes')}: ${_stats['audio'] ?? 0}')),
                    Chip(label: Text('📝 ${i18n.t('notes')}: ${_stats['notes'] ?? 0}')),
                    Chip(label: Text('📁 ${i18n.t('sections')}: ${_stats['sections'] ?? 0}')),
                    Chip(label: Text('🖼️ ${i18n.t('images')}: ${_stats['images'] ?? 0}')),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // TOP FEATURE: Wireless Exchange & Two-Way Wi-Fi / Hotspot Sync (Phone ⇄ Phone ⇄ PC)
        Card(
          elevation: 2,
          color: cs.primaryContainer.withValues(alpha: 0.35),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.wifi_tethering, color: wRunning ? Colors.green : cs.primary, size: 28),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        i18n.t('wireless_title'),
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                      ),
                    ),
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: wRunning ? Colors.green : Colors.grey,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(i18n.t('wireless_desc')),
                const SizedBox(height: 12),

                // Receiver IP & Toggle
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () {
                    if (_localIps.isNotEmpty) {
                      Clipboard.setData(ClipboardData(text: '${_localIps.first}:${_wireless.activePort}'));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(i18n.isAr ? 'تم نسخ عنوان IP' : 'IP copied')),
                      );
                    }
                  },
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: cs.surface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: wRunning ? Colors.green : cs.outlineVariant),
                    ),
                    child: Row(
                      children: [
                        Text(wRunning ? '🟢' : '⚪', style: const TextStyle(fontSize: 16)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            ipDisplay,
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w700, fontSize: 13),
                          ),
                        ),
                        const Icon(Icons.copy, size: 16),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: FilledButton.icon(
                        style: wRunning
                            ? FilledButton.styleFrom(backgroundColor: cs.error, foregroundColor: cs.onError)
                            : null,
                        onPressed: _toggleWirelessReceiver,
                        icon: Icon(wRunning ? Icons.stop_circle : Icons.podcasts),
                        label: Text(wRunning ? i18n.t('wireless_stop') : i18n.t('wireless_start')),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _recvPinCtrl,
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: i18n.t('wireless_pin_hint'),
                        ),
                      ),
                    ),
                  ],
                ),

                const Divider(height: 24),

                // Nearby Devices Radar + Manual IP
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        i18n.isAr ? 'الأجهزة القريبة المتاحة للاستقبال:' : 'Nearby Receivers:',
                        style: Theme.of(context).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: _scanningPeers ? null : _scanWirelessPeers,
                      icon: _scanningPeers
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.radar),
                      label: Text(i18n.t('wireless_scan')),
                    ),
                  ],
                ),
                if (_peers.isNotEmpty)
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      for (final peer in _peers)
                        ActionChip(
                          avatar: Text(peer.platform == 'desktop' ? '💻' : '📱'),
                          label: Text('${peer.deviceName} (${peer.host})'),
                          onPressed: () {
                            setState(() => _targetIpCtrl.text = '${peer.host}:${peer.port}');
                          },
                        ),
                    ],
                  ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: TextField(
                        controller: _targetIpCtrl,
                        keyboardType: TextInputType.url,
                        decoration: InputDecoration(
                          isDense: true,
                          prefixIcon: const Icon(Icons.wifi),
                          labelText: i18n.t('wireless_ip_hint'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _targetPinCtrl,
                        decoration: InputDecoration(
                          isDense: true,
                          labelText: i18n.t('wireless_pin_hint'),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: _wirelessBusy ? null : _pickAndSendNotesWirelessly,
                      icon: _wirelessBusy
                          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.send_rounded),
                      label: Text(i18n.t('wireless_send_notes')),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: _wirelessBusy ? null : _runWirelessFullSync,
                      icon: const Icon(Icons.sync),
                      label: Text(i18n.t('wireless_sync_all')),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Mode 1: Direct USB Sync via ADB cable
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.usb, color: usbRunning ? cs.primary : cs.onSurfaceVariant, size: 28),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        i18n.t('usb_adb_title'),
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: usbRunning ? Colors.green : Colors.grey,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(i18n.t('usb_adb_desc')),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: usbRunning ? cs.primaryContainer.withValues(alpha: 0.6) : cs.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    usbRunning ? i18n.t('usb_server_running') : i18n.t('usb_server_stopped'),
                    style: TextStyle(fontWeight: FontWeight.w600, color: cs.onSurface),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: _toggleUsbServer,
                    icon: Icon(usbRunning ? Icons.stop_circle_outlined : Icons.sync),
                    label: Text(usbRunning ? i18n.t('stop_usb_server') : i18n.t('start_usb_server')),
                  ),
                ),
                const SizedBox(height: 12),
                Text(i18n.t('desktop_cmd_hint'), style: Theme.of(context).textTheme.labelMedium),
                const SizedBox(height: 4),
                InkWell(
                  onTap: () {
                    Clipboard.setData(const ClipboardData(text: desktopCmd));
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(i18n.isAr ? 'تم نسخ الأمر' : 'Command copied')),
                    );
                  },
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      desktopCmd,
                      textDirection: TextDirection.ltr,
                      style: TextStyle(fontFamily: 'monospace', fontSize: 12),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Mode 2: Shared USB / MTP Folder Sync
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.folder_copy_outlined, color: cs.secondary, size: 26),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        i18n.t('usb_folder_title'),
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(i18n.t('usb_folder_desc')),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _folderBusy ? null : _syncFolder,
                    icon: _folderBusy
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.drive_file_move_outlined),
                    label: Text(i18n.t('sync_with_folder')),
                  ),
                ),
              ],
            ),
          ),
        ),

        if (_logs.isNotEmpty) ...[
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Live Sync & Wireless Log',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  for (final line in _logs.take(12))
                    Text(line, textDirection: TextDirection.ltr, style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
                ],
              ),
            ),
          ),
        ],

        if (_history.isNotEmpty) ...[
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(i18n.t('sync_history'),
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                  const Divider(),
                  for (final h in _history)
                    ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.history),
                      title: Text('${h['peer_name']} (${h['peer_id']})'),
                      subtitle: Text('${h['last_sync_at']}'),
                    ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
