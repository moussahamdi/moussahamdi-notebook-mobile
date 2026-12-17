import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../services/domain_services.dart';
import 'engineering_sketch_canvas.dart';
import 'location_map_widget.dart';

/// Rich interactive viewer for all 12 specialized / compound note types inside `NoteDetailScreen`.
class ProfileViewerCard extends StatefulWidget {
  final AppI18n i18n;
  final String noteType;
  final Map<String, dynamic> profile;

  const ProfileViewerCard({
    super.key,
    required this.i18n,
    required this.noteType,
    required this.profile,
  });

  @override
  State<ProfileViewerCard> createState() => _ProfileViewerCardState();
}

class _ProfileViewerCardState extends State<ProfileViewerCard> {
  double _procedureMultiplier = 1.0;
  Map<String, double> _rates = CurrencyService.defaultRates;

  @override
  void initState() {
    super.initState();
    if (widget.noteType == 'comparison') {
      CurrencyService().getRates().then((r) {
        if (mounted) setState(() => _rates = r);
      });
    }
  }

  Map<String, dynamic> _decodeMap(Object? raw) {
    if (raw is Map) return Map<String, dynamic>.from(raw);
    if (raw is String && raw.trim().isNotEmpty) {
      try {
        final d = jsonDecode(raw);
        if (d is Map) return Map<String, dynamic>.from(d);
      } catch (_) {}
    }
    return {};
  }

  List<Map<String, dynamic>> _decodeList(Object? raw) {
    if (raw is List) return raw.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    if (raw is String && raw.trim().isNotEmpty) {
      try {
        final d = jsonDecode(raw);
        if (d is List) return d.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      } catch (_) {}
    }
    return [];
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.profile;
    final isAr = widget.i18n.isAr;

    Widget body;
    switch (widget.noteType) {
      case 'contact':
        final phones = _decodeList(p['phones']);
        final sites = _decodeList(p['websites']);
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _kv(isAr ? 'الاسم' : 'Name', p['full_name']),
            _kv(isAr ? 'البريد' : 'Email', p['email']),
            _kv(isAr ? 'السكن' : 'Home', p['home_address']),
            _kv(isAr ? 'العمل' : 'Work', p['work_address']),
            if (p['latitude'] != null && p['longitude'] != null)
              _kv('GPS', '${p['latitude']}, ${p['longitude']}'),
            for (final ph in phones)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.phone_outlined),
                title: SelectableText('${ph['phone_number']}'),
                subtitle: Text('${ph['label'] ?? 'Mobile'}'),
              ),
            for (final ws in sites)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.link),
                title: SelectableText('${ws['url']}'),
                subtitle: Text('${ws['label'] ?? 'Website'}'),
              ),
          ],
        );
        break;

      case 'location':
        final gtype = (p['geometry_type'] ?? 'point').toString();
        final pts = _decodeList(p['points']);
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _kv(isAr ? 'العنوان' : 'Address', p['address_text']),
            const SizedBox(height: 8),
            LocationMapWidget(geometryType: gtype, points: pts),
          ],
        );
        break;

      case 'bookmark':
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _kv(isAr ? 'الموقع' : 'Site', p['site_name']),
            _kv('URL', p['url']),
            _kv(isAr ? 'الملخص' : 'Summary', p['notes_summary']),
          ],
        );
        break;

      case 'citation':
        final details = _decodeList(p['custom_details']);
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if ((p['quote_text'] ?? '').toString().isNotEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: SelectableText('«${p['quote_text']}»', style: const TextStyle(fontStyle: FontStyle.italic)),
              ),
            _kv(isAr ? 'المرجع' : 'Reference', p['reference_name']),
            _kv(isAr ? 'المؤلف' : 'Author', p['author']),
            _kv(isAr ? 'السنة' : 'Year', p['publication_year']),
            _kv(isAr ? 'الصفحة' : 'Page', p['page_or_location']),
            _kv('URL', p['source_url']),
            for (final d in details) _kv('${d['field_name']}', d['field_value']),
          ],
        );
        break;

      case 'procedure':
        final ings = _decodeList(p['ingredients']);
        final steps = _decodeList(p['steps']);
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('${isAr ? 'معامل الكمية:' : 'Scale:'} ×${_procedureMultiplier.toStringAsFixed(1)}'),
                Expanded(
                  child: Slider(
                    min: 0.5,
                    max: 5.0,
                    divisions: 9,
                    value: _procedureMultiplier,
                    onChanged: (v) => setState(() => _procedureMultiplier = v),
                  ),
                ),
              ],
            ),
            if (ings.isNotEmpty) ...[
              Text(isAr ? 'المكونات:' : 'Ingredients:', style: const TextStyle(fontWeight: FontWeight.w700)),
              for (final ing in ings)
                Text('• ${ing['name']}: ${(((ing['quantity'] as num?)?.toDouble() ?? 0) * _procedureMultiplier).toStringAsFixed(2)} ${ing['unit'] ?? ''}'),
            ],
            if (steps.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(isAr ? 'الخطوات:' : 'Steps:', style: const TextStyle(fontWeight: FontWeight.w700)),
              for (int i = 0; i < steps.length; i++)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text('${i + 1}. ${steps[i]['instruction']} (${steps[i]['duration_value']} ${steps[i]['duration_unit']})'),
                ),
            ],
          ],
        );
        break;

      case 'appointment':
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _kv(isAr ? 'البداية' : 'Start', p['start_at']),
            _kv(isAr ? 'النهاية' : 'End', p['end_at']),
            _kv(isAr ? 'المكان' : 'Location', p['location_text']),
            _kv(isAr ? 'الحالة' : 'Status', p['status']),
          ],
        );
        break;

      case 'meter':
        final readings = _decodeList(p['readings']);
        final unitPrice = (p['unit_price'] as num?)?.toDouble() ?? 0.0;
        final m = DomainCalculators.computeMeterMetrics(readings, unitPrice);
        final unit = '${p['unit'] ?? 'kWh'}';
        final cur = '${p['currency'] ?? 'EGP'}';
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _kv(isAr ? 'نوع العداد' : 'Type', p['meter_type']),
            _kv(isAr ? 'رقم العداد' : 'Number', p['meter_number']),
            Wrap(
              spacing: 8,
              children: [
                Chip(label: Text('${isAr ? 'الاستهلاك الكلي' : 'Consumption'}: ${m.totalConsumption} $unit')),
                Chip(label: Text('${isAr ? 'التكلفة التقديرية' : 'Est. Cost'}: ${m.estimatedCost} $cur')),
              ],
            ),
            const SizedBox(height: 6),
            for (int i = 0; i < readings.length; i++)
              Text('• ${readings[i]['reading_date']}: ${readings[i]['value']} $unit (+${m.deltas[i]})'),
          ],
        );
        break;

      case 'product':
        final prices = _decodeList(p['prices']);
        final specs = _decodeList(p['specs']);
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _kv(isAr ? 'الفئة' : 'Category', p['category']),
            _kv(isAr ? 'الماركة' : 'Brand', p['brand']),
            if (prices.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(isAr ? 'تاريخ الأسعار:' : 'Price History:', style: const TextStyle(fontWeight: FontWeight.w700)),
              for (final pr in prices)
                Text('• ${pr['store_name']} (${pr['price_date']}): ${pr['price']} ${pr['currency']}'),
            ],
            if (specs.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(isAr ? 'المواصفات:' : 'Specs:', style: const TextStyle(fontWeight: FontWeight.w700)),
              for (final sp in specs) Text('• ${sp['spec_name']}: ${sp['spec_value']} ${sp['unit'] ?? ''}'),
            ],
          ],
        );
        break;

      case 'comparison':
        final dispCur = '${p['display_currency'] ?? 'USD'}';
        final items = _decodeList(p['items']);
        final svc = CurrencyService();
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _kv(isAr ? 'عملة العرض الموحدة' : 'Display Currency', dispCur),
            for (final it in items)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  (it['is_recommended'] == true || it['is_recommended'] == 1) ? Icons.star : Icons.compare_arrows,
                  color: Colors.amber,
                ),
                title: Text('${it['name']}'),
                subtitle: Text('${it['price']} ${it['currency']}  ≈  ${svc.convertWithRates((it['price'] as num?)?.toDouble() ?? 0, '${it['currency']}', dispCur, _rates)} $dispCur'),
              ),
          ],
        );
        break;

      case 'environment':
        final weather = _decodeMap(p['weather_json']);
        final water = _decodeMap(p['water_json']);
        final soil = _decodeMap(p['soil_json']);
        final suit = WeatherService.assessWaterSuitability(
          ec: double.tryParse('${water['ec_ds_m'] ?? ''}'),
          ph: double.tryParse('${water['ph'] ?? ''}'),
          tds: double.tryParse('${water['tds_ppm'] ?? ''}'),
        );
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _kv(isAr ? 'المحطة / المعمل' : 'Station/Lab', p['station_or_lab']),
            _kv(isAr ? 'التاريخ' : 'Date', p['measured_at']),
            if (weather.isNotEmpty) _kv(isAr ? '🌦️ الطقس' : '🌦️ Weather', weather.entries.map((e) => '${e.key}: ${e.value}').join(' • ')),
            if (water.isNotEmpty) ...[
              _kv(isAr ? '💧 المياه' : '💧 Water', water.entries.map((e) => '${e.key}: ${e.value}').join(' • ')),
              Chip(label: Text('${isAr ? 'صلاحية الري:' : 'Suitability:'} ${suit.label}')),
            ],
            if (soil.isNotEmpty) _kv(isAr ? '🌱 التربة' : '🌱 Soil', soil.entries.map((e) => '${e.key}: ${e.value}').join(' • ')),
          ],
        );
        break;

      case 'bio':
        final ms = _decodeList(p['measurements_json']);
        final stats = DomainCalculators.computeBioStats(ms);
        body = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _kv(isAr ? 'كود التجربة' : 'Experiment', p['experiment_code']),
            _kv(isAr ? 'الصنف' : 'Species', p['species']),
            _kv(isAr ? 'المكرر / المرحلة' : 'Replicate / Stage', '${p['replicate'] ?? ''} ${p['stage'] ?? ''}'.trim()),
            for (final m in ms) Text('• ${m['name']}: ${m['value']} ${m['unit'] ?? ''}'),
            if (stats.isNotEmpty) ...[
              const Divider(),
              for (final st in stats)
                Text('📊 ${st['name']}: Mean=${st['mean']} | SD=${st['sd']} | [${st['min']}..${st['max']}]'),
            ],
          ],
        );
        break;

      case 'engineering':
        final sketch = _decodeMap(p['sketch_json']);
        final shapes = _decodeList(sketch['shapes']);
        body = EngineeringSketchCanvas(
          shapes: shapes,
          pixelsPerUnit: (p['pixels_per_unit'] as num?)?.toDouble() ?? 40.0,
          scaleUnit: '${p['scale_unit'] ?? 'm'}',
          depthOrHeight: (p['depth_or_height'] as num?)?.toDouble() ?? 0.0,
          shape3d: '${p['shape_3d'] ?? 'prism'}',
          readOnly: true,
        );
        break;

      default:
        return const SizedBox.shrink();
    }

    return Card(
      margin: const EdgeInsets.only(top: 14),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${AppI18n.noteTypeIcons[widget.noteType]} ${widget.i18n.t('specialized_data')} (${widget.i18n.noteTypeLabel(widget.noteType)})',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const Divider(),
            body,
          ],
        ),
      ),
    );
  }

  Widget _kv(String k, Object? v) {
    final s = (v ?? '').toString().trim();
    if (s.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$k: ', style: const TextStyle(fontWeight: FontWeight.w700)),
          Expanded(child: SelectableText(s)),
        ],
      ),
    );
  }
}
