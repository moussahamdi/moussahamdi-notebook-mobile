import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../services/domain_services.dart';

/// Offline-first Location Geometry Visualizer (Points / Paths / Rectangles / Polygons)
/// with real-time Haversine distance & Shoelace area (m², dunam, feddan, ha) — zero GMS required.
class LocationMapWidget extends StatelessWidget {
  final String geometryType;
  final List<Map<String, dynamic>> points;

  const LocationMapWidget({
    super.key,
    required this.geometryType,
    required this.points,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final m = DomainCalculators.computeLocationMetrics(geometryType, points);
    final feddan = m.areaM2 / 4200.833333;
    final ha = m.areaM2 / 10000.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 190,
          width: double.infinity,
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: cs.outline),
          ),
          child: points.isEmpty
              ? Center(
                  child: Text(
                    '🗺️ أضف نقاط إحداثيات لعرض الرسم وحساب المساحة والمسافة',
                    style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
                  ),
                )
              : CustomPaint(
                  painter: _GeoPainter(
                    geometryType: geometryType,
                    points: points,
                    accent: cs.primary,
                    gridColor: cs.outline.withValues(alpha: 0.25),
                  ),
                  size: Size.infinite,
                ),
        ),
        if (points.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              Chip(label: Text('📍 النقاط: ${points.length}')),
              if (m.centerLat != null && m.centerLng != null)
                Chip(label: Text('المركز: ${m.centerLat}, ${m.centerLng}')),
              if (m.lengthM > 0)
                Chip(
                  label: Text(
                    m.lengthM >= 1000
                        ? 'الطول/المحيط: ${(m.lengthM / 1000).toStringAsFixed(3)} km'
                        : 'الطول/المحيط: ${m.lengthM.toStringAsFixed(1)} m',
                  ),
                ),
              if (m.areaM2 > 0) ...[
                Chip(label: Text('المساحة: ${m.areaM2.toStringAsFixed(1)} m²')),
                Chip(label: Text('${feddan.toStringAsFixed(3)} فدان • ${ha.toStringAsFixed(3)} ha')),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

class _GeoPainter extends CustomPainter {
  final String geometryType;
  final List<Map<String, dynamic>> points;
  final Color accent;
  final Color gridColor;

  _GeoPainter({
    required this.geometryType,
    required this.points,
    required this.accent,
    required this.gridColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final gp = Paint()..color = gridColor..strokeWidth = 1;
    for (int i = 1; i < 6; i++) {
      final x = size.width * i / 6;
      final y = size.height * i / 6;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gp);
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gp);
    }

    final lats = points.map((p) => (p['latitude'] as num).toDouble()).toList();
    final lngs = points.map((p) => (p['longitude'] as num).toDouble()).toList();
    final minLat = lats.reduce(math.min), maxLat = lats.reduce(math.max);
    final minLng = lngs.reduce(math.min), maxLng = lngs.reduce(math.max);
    final spanLat = math.max(1e-5, maxLat - minLat);
    final spanLng = math.max(1e-5, maxLng - minLng);
    const pad = 26.0;

    Offset toCanvas(double lat, double lng) {
      if (points.length == 1) return Offset(size.width / 2, size.height / 2);
      final x = pad + ((lng - minLng) / spanLng) * (size.width - pad * 2);
      final y = size.height - pad - ((lat - minLat) / spanLat) * (size.height - pad * 2);
      return Offset(x, y);
    }

    final offsets = [
      for (int i = 0; i < points.length; i++) toCanvas(lats[i], lngs[i]),
    ];

    final stroke = Paint()
      ..color = accent
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;
    final fill = Paint()
      ..color = accent.withValues(alpha: 0.18)
      ..style = PaintingStyle.fill;

    if (geometryType == 'rectangle' && offsets.length == 2) {
      final r = Rect.fromPoints(offsets[0], offsets[1]);
      canvas.drawRect(r, fill);
      canvas.drawRect(r, stroke);
    } else if ((geometryType == 'polygon' || geometryType == 'rectangle') && offsets.length >= 3) {
      final path = Path()..moveTo(offsets[0].dx, offsets[0].dy);
      for (int i = 1; i < offsets.length; i++) {
        path.lineTo(offsets[i].dx, offsets[i].dy);
      }
      path.close();
      canvas.drawPath(path, fill);
      canvas.drawPath(path, stroke);
    } else if (offsets.length >= 2) {
      final path = Path()..moveTo(offsets[0].dx, offsets[0].dy);
      for (int i = 1; i < offsets.length; i++) {
        path.lineTo(offsets[i].dx, offsets[i].dy);
      }
      canvas.drawPath(path, stroke);
    }

    final dot = Paint()..color = accent;
    for (final o in offsets) {
      canvas.drawCircle(o, 5.5, dot);
    }
  }

  @override
  bool shouldRepaint(covariant _GeoPainter oldDelegate) => true;
}
