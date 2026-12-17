import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../services/wireless_share_service.dart';

/// Quick 1-tap Wireless Send bottom sheet: discovers nearby phones/tablets/PCs
/// (or accepts a manual IP) and sends the given [noteIds] with all voice audio,
/// random icons, images, comments & specialized data over Wi-Fi / Hotspot.
Future<void> showWirelessSendSheet(
  BuildContext context, {
  required AppI18n i18n,
  required List<int> noteIds,
}) async {
  if (noteIds.isEmpty) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _WirelessSendSheetBody(i18n: i18n, noteIds: noteIds),
  );
}

class _WirelessSendSheetBody extends StatefulWidget {
  final AppI18n i18n;
  final List<int> noteIds;

  const _WirelessSendSheetBody({required this.i18n, required this.noteIds});

  @override
  State<_WirelessSendSheetBody> createState() => _WirelessSendSheetBodyState();
}

class _WirelessSendSheetBodyState extends State<_WirelessSendSheetBody> {
  final _ipCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();
  List<WirelessPeer> _peers = [];
  bool _scanning = true;
  bool _sending = false;
  String? _status;

  @override
  void initState() {
    super.initState();
    _scan();
  }

  @override
  void dispose() {
    _ipCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    setState(() => _scanning = true);
    final found = await WirelessShareService.instance.discoverPeers(
      timeout: const Duration(milliseconds: 1600),
    );
    if (!mounted) return;
    setState(() {
      _peers = found;
      _scanning = false;
      if (_ipCtrl.text.trim().isEmpty && found.isNotEmpty) {
        _ipCtrl.text = '${found.first.host}:${found.first.port}';
      }
    });
  }

  Future<void> _sendTo(String host) async {
    final target = host.trim();
    if (target.isEmpty) return;
    setState(() {
      _sending = true;
      _status = null;
    });
    try {
      final res = await WirelessShareService.instance.sendNotesToPeer(
        noteIds: widget.noteIds,
        hostOrIp: target,
        pin: _pinCtrl.text.trim(),
      );
      if (!mounted) return;
      Navigator.of(context).pop();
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
      setState(() {
        _sending = false;
        _status = '❌ $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final cs = Theme.of(context).colorScheme;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + bottomInset),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '📡 ${i18n.t('send_wirelessly')} (${widget.noteIds.length})',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _scanning ? null : _scan,
                    icon: _scanning
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.radar),
                    label: Text(i18n.t('wireless_scan')),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (_peers.isNotEmpty) ...[
                for (final peer in _peers)
                  Card(
                    color: cs.primaryContainer.withValues(alpha: 0.45),
                    margin: const EdgeInsets.only(bottom: 8),
                    child: ListTile(
                      leading: Text(peer.platform == 'desktop' ? '💻' : '📱', style: const TextStyle(fontSize: 28)),
                      title: Text(peer.deviceName, style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text('${peer.host}:${peer.port}${peer.pinRequired ? ' 🔒' : ''}'),
                      trailing: FilledButton(
                        onPressed: _sending ? null : () => _sendTo('${peer.host}:${peer.port}'),
                        child: Text(i18n.t('send_wirelessly')),
                      ),
                    ),
                  ),
                const SizedBox(height: 6),
              ],
              TextField(
                controller: _ipCtrl,
                keyboardType: TextInputType.url,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.wifi),
                  labelText: i18n.t('wireless_ip_hint'),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _pinCtrl,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.lock_outline),
                  labelText: i18n.t('wireless_pin_hint'),
                ),
              ),
              if (_status != null) ...[
                const SizedBox(height: 8),
                Text(_status!, style: TextStyle(color: cs.error, fontWeight: FontWeight.w600)),
              ],
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton.icon(
                  onPressed: _sending ? null : () => _sendTo(_ipCtrl.text),
                  icon: _sending
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.send_rounded),
                  label: Text(i18n.t('send_wirelessly')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
