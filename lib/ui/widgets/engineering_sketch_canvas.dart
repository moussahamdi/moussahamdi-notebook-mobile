import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../services/domain_services.dart';

/// Interactive 2D/3D Engineering Sketch Touch Canvas compatible with Desktop's `sketch_json` format.
class EngineeringSketchCanvas extends StatefulWidget {
  final List<Map<String, dynamic>> shapes;
  final double pixelsPerUnit;
  final String scaleUnit;
  final double depthOrHeight;
  final String shape3d;
  final bool readOnly;
  final ValueChanged<List<Map<String, dynamic>>>? onChanged;

  const EngineeringSketchCanvas({
    super.key,
    required this.shapes,
    this.pixelsPerUnit = 40.0,
    this.scaleUnit = 'm',
    this.depthOrHeight = 0.0,
    this.shape3d = 'prism',
    this.readOnly = false,
    this.onChanged,
  });

  @override
  State<EngineeringSketchCanvas> createState() => _EngineeringSketchCanvasState();
}

class _EngineeringSketchCanvasState extends State<EngineeringSketchCanvas> {
  String _tool = 'rect'; // rect | circle | line | freehand | polygon
  List<List<double>> _activePts = [];
  List<List<double>> _polyPts = [];

  void _emit(List<Map<String, dynamic>> next) {
    widget.onChanged?.call(next);
  }

  void _finishPolygon() {
    if (_polyPts.length >= 3) {
      final next = [
        ...widget.shapes,
        {'type': 'polygon', 'points': _polyPts},
      ];
      setState(() => _polyPts = []);
      _emit(next);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final metrics = DomainCalculators.computeEngineeringMetrics(
      widget.shapes,
      pixelsPerUnit: widget.pixelsPerUnit,
      depthOrHeight: widget.depthOrHeight,
      shape3d: widget.shape3d,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!widget.readOnly) ...[
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final entry in const [
                ('rect', '▭ مستطيل'),
                ('circle', '◯ دائرة'),
                ('line', '╱ خط'),
                ('freehand', '✎ حر'),
                ('polygon', '⬠ مضلع'),
              ])
                ChoiceChip(
                  label: Text(entry.$2, style: const TextStyle(fontSize: 12)),
                  selected: _tool == entry.$1,
                  onSelected: (_) => setState(() {
                    _tool = entry.$1;
                    _polyPts = [];
                  }),
                ),
              if (_tool == 'polygon' && _polyPts.length >= 3)
                FilledButton.tonal(
                  onPressed: _finishPolygon,
                  child: const Text('إغلاق المضلع'),
                ),
              IconButton(
                tooltip: 'تراجع / Undo',
                onPressed: widget.shapes.isEmpty
                    ? null
                    : () => _emit(widget.shapes.sublist(0, widget.shapes.length - 1)),
                icon: const Icon(Icons.undo),
              ),
              IconButton(
                tooltip: 'مسح الكل / Clear',
                onPressed: widget.shapes.isEmpty ? null : () => _emit([]),
                icon: const Icon(Icons.delete_sweep_outlined),
              ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        Container(
          height: widget.readOnly ? 220 : 280,
          width: double.infinity,
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: cs.outline),
          ),
          clipBehavior: Clip.antiAlias,
          child: GestureDetector(
            onTapUp: widget.readOnly || _tool != 'polygon'
                ? null
                : (d) {
                    setState(() {
                      _polyPts = [
                        ..._polyPts,
                        [d.localPosition.dx, d.localPosition.dy],
                      ];
                    });
                  },
            onPanStart: widget.readOnly || _tool == 'polygon'
                ? null
                : (d) {
                    setState(() {
                      _activePts = [
                        [d.localPosition.dx, d.localPosition.dy],
                      ];
                    });
                  },
            onPanUpdate: widget.readOnly || _tool == 'polygon'
                ? null
                : (d) {
                    setState(() {
                      if (_tool == 'freehand') {
                        _activePts = [
                          ..._activePts,
                          [d.localPosition.dx, d.localPosition.dy],
                        ];
                      } else if (_activePts.isNotEmpty) {
                        _activePts = [
                          _activePts.first,
                          [d.localPosition.dx, d.localPosition.dy],
                        ];
                      }
                    });
                  },
            onPanEnd: widget.readOnly || _tool == 'polygon'
                ? null
                : (_) {
                    if (_activePts.length >= 2) {
                      final next = [
                        ...widget.shapes,
                        {'type': _tool, 'points': _activePts},
                      ];
                      setState(() => _activePts = []);
                      _emit(next);
                    }
                  },
            child: CustomPaint(
              painter: _SketchPainter(
                shapes: widget.shapes,
                activeTool: _tool,
                activePts: _activePts,
                polyPts: _polyPts,
                ppu: widget.pixelsPerUnit,
                accent: cs.primary,
                gridColor: cs.outline.withValues(alpha: 0.25),
              ),
              size: Size.infinite,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            Chip(label: Text('المحيط / Perimeter: ${metrics.perimeter} ${widget.scaleUnit}')),
            Chip(label: Text('المساحة / Area: ${metrics.area} ${widget.scaleUnit}²')),
            Chip(label: Text('الحجم / Volume (${widget.shape3d}): ${metrics.volume} ${widget.scaleUnit}³')),
          ],
        ),
      ],
    );
  }
}

class _SketchPainter extends CustomPainter {
  final List<Map<String, dynamic>> shapes;
  final String activeTool;
  final List<List<double>> activePts;
  final List<List<double>> polyPts;
  final double ppu;
  final Color accent;
  final Color gridColor;

  _SketchPainter({
    required this.shapes,
    required this.activeTool,
    required this.activePts,
    required this.polyPts,
    required this.ppu,
    required this.accent,
    required this.gridColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final step = ppu.clamp(12.0, 120.0);
    final gridPaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (double x = 0; x <= size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = 0; y <= size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    final stroke = Paint()
      ..color = accent
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;
    final fill = Paint()
      ..color = accent.withValues(alpha: 0.16)
      ..style = PaintingStyle.fill;

    void drawOne(String kind, List<List<double>> pts) {
      if (pts.length < 2) return;
      if (kind == 'rect') {
        final rect = Rect.fromPoints(
          Offset(pts[0][0], pts[0][1]),
          Offset(pts[1][0], pts[1][1]),
        );
        canvas.drawRect(rect, fill);
        canvas.drawRect(rect, stroke);
      } else if (kind == 'circle') {
        final c = Offset(pts[0][0], pts[0][1]);
        final r = math.sqrt(math.pow(pts[1][0] - pts[0][0], 2) + math.pow(pts[1][1] - pts[0][1], 2));
        canvas.drawCircle(c, r, fill);
        canvas.drawCircle(c, r, stroke);
      } else if (kind == 'line' || kind == 'freehand') {
        final path = Path()..moveTo(pts[0][0], pts[0][1]);
        for (int i = 1; i < pts.length; i++) {
          path.lineTo(pts[i][0], pts[i][1]);
        }
        canvas.drawPath(path, stroke);
      } else if (kind == 'polygon' && pts.length >= 3) {
        final path = Path()..moveTo(pts[0][0], pts[0][1]);
        for (int i = 1; i < pts.length; i++) {
          path.lineTo(pts[i][0], pts[i][1]);
        }
        path.close();
        canvas.drawPath(path, fill);
        canvas.drawPath(path, stroke);
      }
    }

    for (final sh in shapes) {
      final kind = (sh['type'] ?? '').toString().toLowerCase();
      final raw = (sh['points'] as List?) ?? const [];
      final pts = raw
          .whereType<List>()
          .where((p) => p.length >= 2)
          .map((p) => [(p[0] as num).toDouble(), (p[1] as num).toDouble()])
          .toList();
      drawOne(kind, pts);
    }

    if (activePts.length >= 2) {
      drawOne(activeTool, activePts);
    }
    if (polyPts.isNotEmpty) {
      final dotPaint = Paint()..color = accent;
      for (final pt in polyPts) {
        canvas.drawCircle(Offset(pt[0], pt[1]), 4.5, dotPaint);
      }
      if (polyPts.length >= 2) {
        drawOne('line', polyPts);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SketchPainter oldDelegate) => true;
}
