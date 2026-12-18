import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../services/document_scanner_service.dart';

/// Interactive Offline Document & Handwritten Note Scanner Studio.
/// Lets students & field users turn camera photos into clean, readable documents
/// or enhanced handwritten notes with rotation, margin cropping, and 5 filter modes.
class DocumentScannerScreen extends StatefulWidget {
  final AppI18n i18n;
  final File sourceFile;
  final DocumentFilterMode initialMode;

  const DocumentScannerScreen({
    super.key,
    required this.i18n,
    required this.sourceFile,
    this.initialMode = DocumentFilterMode.documentColor,
  });

  @override
  State<DocumentScannerScreen> createState() => _DocumentScannerScreenState();
}

class _DocumentScannerScreenState extends State<DocumentScannerScreen> {
  Uint8List? _rawBytes;
  Uint8List? _previewBytes;
  late DocumentFilterMode _mode;
  int _rotationTurns = 0;
  double _cropTop = 0.0;
  double _cropBottom = 0.0;
  double _cropLeft = 0.0;
  double _cropRight = 0.0;
  bool _processing = true;
  bool _showCropControls = false;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    _init();
  }

  Future<void> _init() async {
    final raw = await widget.sourceFile.readAsBytes();
    _rawBytes = raw;
    await _reprocess();
  }

  Future<void> _reprocess() async {
    final raw = _rawBytes;
    if (raw == null) return;
    setState(() => _processing = true);
    final out = await DocumentScannerService.processBytes(
      DocumentScanParams(
        bytes: raw,
        mode: _mode,
        rotationQuarterTurns: _rotationTurns,
        cropLeft: _cropLeft,
        cropTop: _cropTop,
        cropRight: _cropRight,
        cropBottom: _cropBottom,
      ),
    );
    if (!mounted) return;
    setState(() {
      _previewBytes = out;
      _processing = false;
    });
  }

  Future<void> _confirmSave() async {
    if (_processing) return;
    setState(() => _processing = true);
    final processedFile = await DocumentScannerService.processFileToTemp(
      widget.sourceFile,
      mode: _mode,
      rotationQuarterTurns: _rotationTurns,
      cropLeft: _cropLeft,
      cropTop: _cropTop,
      cropRight: _cropRight,
      cropBottom: _cropBottom,
    );
    if (!mounted) return;
    Navigator.of(context).pop<File>(processedFile);
  }

  String _modeLabel(DocumentFilterMode m, bool isAr) {
    switch (m) {
      case DocumentFilterMode.documentColor:
        return isAr ? 'مستند ملون' : 'Crisp Doc';
      case DocumentFilterMode.handwrittenBoost:
        return isAr ? 'خط يد واضح' : 'Handwritten';
      case DocumentFilterMode.blackAndWhite:
        return isAr ? 'أبيض وأسود' : 'B&W Scan';
      case DocumentFilterMode.grayscale:
        return isAr ? 'رمادي' : 'Grayscale';
      case DocumentFilterMode.original:
        return isAr ? 'الأصلي' : 'Original';
    }
  }

  IconData _modeIcon(DocumentFilterMode m) {
    switch (m) {
      case DocumentFilterMode.documentColor:
        return Icons.document_scanner_outlined;
      case DocumentFilterMode.handwrittenBoost:
        return Icons.draw_outlined;
      case DocumentFilterMode.blackAndWhite:
        return Icons.contrast;
      case DocumentFilterMode.grayscale:
        return Icons.filter_b_and_w;
      case DocumentFilterMode.original:
        return Icons.photo_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAr = widget.i18n.isAr;
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(isAr ? 'تحويل الصورة لمستند' : 'Document Scanner Studio'),
        actions: [
          IconButton(
            tooltip: isAr ? 'تدوير 90°' : 'Rotate 90°',
            onPressed: _processing
                ? null
                : () {
                    _rotationTurns = (_rotationTurns + 1) % 4;
                    _reprocess();
                  },
            icon: const Icon(Icons.rotate_right),
          ),
          IconButton(
            tooltip: isAr ? 'قص الحواف' : 'Trim Margins',
            onPressed: () => setState(() => _showCropControls = !_showCropControls),
            icon: Icon(
              Icons.crop,
              color: _showCropControls ? cs.primary : Colors.white,
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: FilledButton.icon(
              onPressed: _processing ? null : _confirmSave,
              icon: const Icon(Icons.check, size: 18),
              label: Text(isAr ? 'اعتماد' : 'Use Scan'),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // Live Preview Canvas
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (_previewBytes != null)
                  InteractiveViewer(
                    minScale: 0.8,
                    maxScale: 4.0,
                    child: Center(
                      child: Image.memory(_previewBytes!, fit: BoxFit.contain),
                    ),
                  )
                else
                  const Center(child: CircularProgressIndicator(color: Colors.white)),
                if (_processing)
                  Container(
                    color: Colors.black45,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const CircularProgressIndicator(color: Colors.white),
                          const SizedBox(height: 10),
                          Text(
                            isAr ? 'جارٍ معالجة المستند...' : 'Enhancing document...',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),

          // Optional Margin Trim / Crop Panel
          if (_showCropControls)
            Container(
              color: const Color(0xFF161616),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Text(
                        isAr ? 'قص الحواف (تأطير الورقة)' : 'Trim Margins (Frame Page)',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: () {
                          setState(() {
                            _cropTop = 0;
                            _cropBottom = 0;
                            _cropLeft = 0;
                            _cropRight = 0;
                          });
                          _reprocess();
                        },
                        child: Text(isAr ? 'إعادة ضبط' : 'Reset'),
                      ),
                    ],
                  ),
                  _trimSlider(isAr ? 'أعلى' : 'Top', _cropTop, (v) => setState(() => _cropTop = v)),
                  _trimSlider(isAr ? 'أسفل' : 'Bottom', _cropBottom, (v) => setState(() => _cropBottom = v)),
                  _trimSlider(isAr ? 'يسار' : 'Left', _cropLeft, (v) => setState(() => _cropLeft = v)),
                  _trimSlider(isAr ? 'يمين' : 'Right', _cropRight, (v) => setState(() => _cropRight = v)),
                ],
              ),
            ),

          // Filter Mode Strip
          Container(
            color: const Color(0xFF111111),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final m in const [
                      DocumentFilterMode.documentColor,
                      DocumentFilterMode.handwrittenBoost,
                      DocumentFilterMode.blackAndWhite,
                      DocumentFilterMode.grayscale,
                      DocumentFilterMode.original,
                    ])
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 8),
                        child: ChoiceChip(
                          avatar: Icon(_modeIcon(m), size: 17),
                          label: Text(_modeLabel(m, isAr)),
                          selected: _mode == m,
                          onSelected: _processing
                              ? null
                              : (_) {
                                  _mode = m;
                                  _reprocess();
                                },
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _trimSlider(String label, double value, ValueChanged<double> onChanged) {
    return Row(
      children: [
        SizedBox(
          width: 52,
          child: Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
        ),
        Expanded(
          child: Slider(
            value: value,
            min: 0.0,
            max: 0.35,
            onChanged: onChanged,
            onChangeEnd: (_) => _reprocess(),
          ),
        ),
        SizedBox(
          width: 36,
          child: Text(
            '${(value * 100).round()}%',
            style: const TextStyle(color: Colors.white70, fontSize: 11),
          ),
        ),
      ],
    );
  }
}
