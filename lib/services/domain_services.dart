import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:sqflite/sqflite.dart';

import '../core/database_helper.dart';

/// Offline unit conversion engine matching Desktop `unit_service.py` (7 categories).
class UnitService {
  static const Map<String, Map<String, double>> unitFactors = {
    'time': {'s': 1.0, 'min': 60.0, 'h': 3600.0, 'd': 86400.0, 'wk': 604800.0, 'mo': 2592000.0, 'yr': 31536000.0},
    'mass': {'mg': 0.001, 'g': 1.0, 'kg': 1000.0, 't': 1000000.0, 'oz': 28.349523125, 'lb': 453.59237},
    'volume': {'ml': 0.001, 'cm3': 0.001, 'L': 1.0, 'm3': 1000.0, 'gal': 3.785411784},
    'area': {'cm2': 0.0001, 'm2': 1.0, 'dunam': 1000.0, 'feddan': 4200.833333, 'ha': 10000.0, 'km2': 1000000.0},
    'length': {'mm': 0.001, 'cm': 0.01, 'm': 1.0, 'km': 1000.0, 'in': 0.0254, 'ft': 0.3048},
    'concentration': {'ppm': 1.0, 'mg/L': 1.0, 'g/L': 1000.0, '%': 10000.0},
  };
  static const List<String> temperatureUnits = ['C', 'F', 'K'];

  static List<String> listCategories() => [...unitFactors.keys, 'temperature'];

  static List<String> listUnits(String category) {
    final c = category.trim().toLowerCase();
    if (c == 'temperature') return temperatureUnits;
    return unitFactors[c]?.keys.toList() ?? const [];
  }

  static double convert(double value, String fromUnit, String toUnit, {String? category}) {
    final fu = fromUnit.trim();
    final tu = toUnit.trim();
    final cat = (category ?? '').trim().toLowerCase();
    if (cat == 'temperature' || temperatureUnits.contains(fu)) {
      if (fu == tu) return double.parse(value.toStringAsFixed(4));
      final c = fu == 'C' ? value : (fu == 'F' ? (value - 32.0) * 5.0 / 9.0 : value - 273.15);
      final out = tu == 'C' ? c : (tu == 'F' ? c * 9.0 / 5.0 + 32.0 : c + 273.15);
      return double.parse(out.toStringAsFixed(4));
    }
    final table = unitFactors[cat];
    if (table == null || !table.containsKey(fu) || !table.containsKey(tu)) return value;
    final raw = (value * table[fu]!) / table[tu]!;
    return raw.abs() >= 1e-4 ? double.parse(raw.toStringAsFixed(6)) : raw;
  }
}

/// Currency exchange rate engine matching Desktop `currency_service.py` (USD base + SQLite persistence).
class CurrencyService {
  static const Map<String, double> defaultRates = {
    'USD': 1.0, 'EGP': 49.50, 'EUR': 0.92, 'SAR': 3.75, 'AED': 3.6725,
    'GBP': 0.79, 'KWD': 0.307, 'QAR': 3.64, 'JOD': 0.709, 'TRY': 34.50,
    'CNY': 7.25, 'JPY': 154.0, 'CHF': 0.88, 'CAD': 1.39, 'AUD': 1.53,
  };

  Future<Map<String, double>> getRates() async {
    final out = Map<String, double>.from(defaultRates);
    final db = await DatabaseHelper.instance.database;
    for (final row in await db.query('currency_rates')) {
      final code = (row['code'] as String).toUpperCase();
      final rate = (row['rate_to_usd'] as num).toDouble();
      if (rate > 0) out[code] = rate;
    }
    out['USD'] = 1.0;
    return out;
  }

  Future<void> setManualRate(String code, double rateToUsd) async {
    final c = code.trim().toUpperCase();
    if (c.isEmpty || rateToUsd <= 0) return;
    final db = await DatabaseHelper.instance.database;
    await db.insert(
      'currency_rates',
      {
        'code': c,
        'rate_to_usd': rateToUsd,
        'is_manual': 1,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<int> refreshOnline() async {
    final resp = await http
        .get(Uri.parse('https://open.er-api.com/v6/latest/USD'))
        .timeout(const Duration(seconds: 8));
    if (resp.statusCode != 200) throw Exception('HTTP ${resp.statusCode}');
    final payload = jsonDecode(resp.body) as Map<String, dynamic>;
    final raw = (payload['rates'] as Map?)?.cast<String, dynamic>() ?? {};
    final db = await DatabaseHelper.instance.database;
    final now = DateTime.now().toUtc().toIso8601String();
    int count = 0;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final e in raw.entries) {
        final c = e.key.trim().toUpperCase();
        final v = (e.value as num?)?.toDouble() ?? 0;
        if (c.isNotEmpty && c.length <= 10 && v > 0) {
          batch.insert(
            'currency_rates',
            {'code': c, 'rate_to_usd': v, 'is_manual': 0, 'updated_at': now},
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
          count++;
        }
      }
      await batch.commit(noResult: true);
    });
    return count;
  }

  double convertWithRates(double amount, String fromCode, String toCode, Map<String, double> rates) {
    final fc = fromCode.trim().toUpperCase();
    final tc = toCode.trim().toUpperCase();
    if (fc == tc) return double.parse(amount.toStringAsFixed(2));
    final rf = rates[fc] ?? 1.0;
    final rt = rates[tc] ?? 1.0;
    return double.parse(((amount / math.max(1e-9, rf)) * rt).toStringAsFixed(2));
  }
}

/// Weather API client (Open-Meteo) & irrigation water suitability evaluator matching Desktop `weather_service.py`.
class WeatherService {
  static Future<Map<String, dynamic>> fetchWeather(double lat, double lng) async {
    final url =
        'https://api.open-meteo.com/v1/forecast?latitude=${lat.toStringAsFixed(5)}&longitude=${lng.toStringAsFixed(5)}'
        '&current=temperature_2m,relative_humidity_2m,wind_speed_10m,wind_direction_10m,surface_pressure,precipitation,weather_code'
        '&daily=temperature_2m_max,temperature_2m_min&timezone=auto';
    final resp = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 8));
    if (resp.statusCode != 200) throw Exception('HTTP ${resp.statusCode}');
    final data = jsonDecode(resp.body) as Map<String, dynamic>;
    final cur = (data['current'] as Map?)?.cast<String, dynamic>() ?? {};
    final daily = (data['daily'] as Map?)?.cast<String, dynamic>() ?? {};
    final tmax = (daily['temperature_2m_max'] as List?) ?? const [];
    final tmin = (daily['temperature_2m_min'] as List?) ?? const [];
    final wcode = (cur['weather_code'] as num?)?.toInt() ?? 0;
    String cond = 'Cloudy';
    if (wcode == 0) {
      cond = 'Clear';
    } else if (wcode <= 3) {
      cond = 'Partly Cloudy';
    } else if (wcode == 45 || wcode == 48) {
      cond = 'Fog';
    } else if (wcode >= 95) {
      cond = 'Thunderstorm';
    } else if (wcode >= 51) {
      cond = 'Rain';
    }
    return {
      'temp_c': cur['temperature_2m'],
      'temp_max': tmax.isNotEmpty ? tmax.first : cur['temperature_2m'],
      'temp_min': tmin.isNotEmpty ? tmin.first : cur['temperature_2m'],
      'humidity_pct': cur['relative_humidity_2m'],
      'wind_kmh': cur['wind_speed_10m'],
      'rain_mm': cur['precipitation'],
      'pressure_hpa': cur['surface_pressure'],
      'condition': cond,
    };
  }

  static ({String level, String label}) assessWaterSuitability({
    double? ec,
    double? ph,
    double? tds,
  }) {
    final effEc = ec ?? (tds != null ? tds / 640.0 : null);
    if (effEc == null && ph == null) return (level: 'ok', label: '—');
    final issues = <String>[];
    String level = 'ok';
    if (effEc != null) {
      if (effEc < 0) {
        level = 'danger';
        issues.add('Invalid EC (${effEc.toStringAsFixed(2)} dS/m)');
      } else if (effEc > 3.0) {
        level = 'danger';
        issues.add('ملوحة عالية / High Salinity (EC > 3.0 dS/m)');
      } else if (effEc > 0.75) {
        level = 'warn';
        issues.add('ملوحة متوسطة / Moderate Salinity (0.75–3.0)');
      } else {
        issues.add('ملوحة منخفضة ممتازة / Low Salinity');
      }
    }
    if (ph != null) {
      if (ph < 6.0 || ph > 8.5) {
        level = 'danger';
        issues.add('pH خارج النطاق ($ph)');
      } else if (ph < 6.5 || ph > 8.0) {
        if (level == 'ok') level = 'warn';
        issues.add('pH حدّي ($ph)');
      }
    }
    return (level: level, label: issues.isEmpty ? 'مناسب / Suitable' : issues.join(' • '));
  }
}

/// Exact geometry, meter, bio statistics, engineering 2D/3D, and suggested tags matching Desktop `validators.py`.
class DomainCalculators {
  static double haversineMeters(double lat1, double lng1, double lat2, double lng2) {
    const r = 6371000.0;
    final p1 = lat1 * math.pi / 180.0;
    final p2 = lat2 * math.pi / 180.0;
    final dp = (lat2 - lat1) * math.pi / 180.0;
    final dl = (lng2 - lng1) * math.pi / 180.0;
    final a = math.pow(math.sin(dp / 2), 2) +
        math.cos(p1) * math.cos(p2) * math.pow(math.sin(dl / 2), 2);
    return 2.0 * r * math.atan2(math.sqrt(a), math.sqrt(math.max(0.0, 1.0 - a)));
  }

  static ({double lengthM, double areaM2, double? centerLat, double? centerLng}) computeLocationMetrics(
    String geometryType,
    List<Map<String, dynamic>> rawPoints,
  ) {
    final gtype = geometryType.trim().toLowerCase();
    List<Map<String, dynamic>> pts = rawPoints;
    if (gtype == 'rectangle' && rawPoints.length == 2) {
      final lat1 = (rawPoints[0]['latitude'] as num).toDouble();
      final lng1 = (rawPoints[0]['longitude'] as num).toDouble();
      final lat2 = (rawPoints[1]['latitude'] as num).toDouble();
      final lng2 = (rawPoints[1]['longitude'] as num).toDouble();
      final minLat = math.min(lat1, lat2), maxLat = math.max(lat1, lat2);
      final minLng = math.min(lng1, lng2), maxLng = math.max(lng1, lng2);
      pts = [
        {'latitude': maxLat, 'longitude': minLng},
        {'latitude': maxLat, 'longitude': maxLng},
        {'latitude': minLat, 'longitude': maxLng},
        {'latitude': minLat, 'longitude': minLng},
      ];
    }
    if (pts.isEmpty) return (lengthM: 0, areaM2: 0, centerLat: null, centerLng: null);
    final clat = pts.fold<double>(0, (s, p) => s + (p['latitude'] as num).toDouble()) / pts.length;
    final clng = pts.fold<double>(0, (s, p) => s + (p['longitude'] as num).toDouble()) / pts.length;

    double lengthM = 0;
    double areaM2 = 0;
    if (gtype == 'path' && pts.length >= 2) {
      for (int i = 0; i < pts.length - 1; i++) {
        lengthM += haversineMeters(
          (pts[i]['latitude'] as num).toDouble(),
          (pts[i]['longitude'] as num).toDouble(),
          (pts[i + 1]['latitude'] as num).toDouble(),
          (pts[i + 1]['longitude'] as num).toDouble(),
        );
      }
    } else if ((gtype == 'rectangle' || gtype == 'polygon') && pts.length >= 3) {
      for (int i = 0; i < pts.length; i++) {
        final j = (i + 1) % pts.length;
        lengthM += haversineMeters(
          (pts[i]['latitude'] as num).toDouble(),
          (pts[i]['longitude'] as num).toDouble(),
          (pts[j]['latitude'] as num).toDouble(),
          (pts[j]['longitude'] as num).toDouble(),
        );
      }
      final cosLat = math.cos(clat * math.pi / 180.0);
      const mPerLat = 111132.92;
      final mPerLng = 111412.84 * cosLat;
      double shoelace = 0;
      for (int i = 0; i < pts.length; i++) {
        final j = (i + 1) % pts.length;
        final xi = (pts[i]['longitude'] as num).toDouble() * mPerLng;
        final yi = (pts[i]['latitude'] as num).toDouble() * mPerLat;
        final xj = (pts[j]['longitude'] as num).toDouble() * mPerLng;
        final yj = (pts[j]['latitude'] as num).toDouble() * mPerLat;
        shoelace += xi * yj - xj * yi;
      }
      areaM2 = shoelace.abs() * 0.5;
    }
    return (
      lengthM: double.parse(lengthM.toStringAsFixed(2)),
      areaM2: double.parse(areaM2.toStringAsFixed(2)),
      centerLat: double.parse(clat.toStringAsFixed(6)),
      centerLng: double.parse(clng.toStringAsFixed(6)),
    );
  }

  static ({double totalConsumption, double estimatedCost, List<double> deltas}) computeMeterMetrics(
    List<Map<String, dynamic>> readings,
    double unitPrice,
  ) {
    final deltas = <double>[];
    double total = 0;
    for (int i = 0; i < readings.length; i++) {
      final cur = (readings[i]['value'] as num?)?.toDouble() ?? 0;
      if (i == 0) {
        deltas.add(0);
      } else {
        final prev = (readings[i - 1]['value'] as num?)?.toDouble() ?? 0;
        final d = math.max(0.0, cur - prev);
        deltas.add(double.parse(d.toStringAsFixed(3)));
        total += d;
      }
    }
    return (
      totalConsumption: double.parse(total.toStringAsFixed(3)),
      estimatedCost: double.parse((total * unitPrice).toStringAsFixed(2)),
      deltas: deltas,
    );
  }

  static List<Map<String, dynamic>> computeBioStats(List<Map<String, dynamic>> measurements) {
    final groups = <String, List<double>>{};
    final units = <String, String>{};
    for (final m in measurements) {
      final name = (m['name'] ?? '').toString().trim();
      final unit = (m['unit'] ?? '').toString().trim();
      final v = double.tryParse((m['value'] ?? m['value_text'] ?? '').toString());
      if (name.isEmpty || v == null) continue;
      final key = '$name||$unit';
      groups.putIfAbsent(key, () => []).add(v);
      units[key] = unit;
    }
    final out = <Map<String, dynamic>>[];
    for (final e in groups.entries) {
      final vals = e.value;
      final name = e.key.split('||').first;
      final mean = vals.reduce((a, b) => a + b) / vals.length;
      double sd = 0;
      if (vals.length >= 2) {
        final variance = vals.fold<double>(0, (s, x) => s + math.pow(x - mean, 2)) / (vals.length - 1);
        sd = math.sqrt(variance);
      }
      out.add({
        'name': name,
        'unit': units[e.key] ?? '',
        'count': vals.length,
        'mean': double.parse(mean.toStringAsFixed(4)),
        'min': vals.reduce(math.min),
        'max': vals.reduce(math.max),
        'sd': double.parse(sd.toStringAsFixed(4)),
      });
    }
    return out;
  }

  static ({double perimeter, double area, double volume}) computeEngineeringMetrics(
    List<Map<String, dynamic>> shapes, {
    double pixelsPerUnit = 40.0,
    double depthOrHeight = 0.0,
    String shape3d = 'prism',
  }) {
    final ppu = math.max(1e-6, pixelsPerUnit);
    double totalPerim = 0;
    double totalArea = 0;
    double sphereVolSum = 0;
    bool hasCircle = false;

    for (final sh in shapes) {
      final kind = (sh['type'] ?? '').toString().toLowerCase();
      final rawPts = (sh['points'] as List?) ?? const [];
      final pts = <(double, double)>[];
      for (final pt in rawPts) {
        if (pt is List && pt.length >= 2) {
          pts.add(((pt[0] as num).toDouble(), (pt[1] as num).toDouble()));
        }
      }
      if ((kind == 'line' || kind == 'freehand') && pts.length >= 2) {
        for (int i = 0; i < pts.length - 1; i++) {
          final dx = (pts[i + 1].$1 - pts[i].$1) / ppu;
          final dy = (pts[i + 1].$2 - pts[i].$2) / ppu;
          totalPerim += math.sqrt(dx * dx + dy * dy);
        }
      } else if (kind == 'rect' && pts.length >= 2) {
        final w = (pts[1].$1 - pts[0].$1).abs() / ppu;
        final h = (pts[1].$2 - pts[0].$2).abs() / ppu;
        totalPerim += 2 * (w + h);
        totalArea += w * h;
      } else if (kind == 'circle' && pts.length >= 2) {
        final dx = pts[1].$1 - pts[0].$1;
        final dy = pts[1].$2 - pts[0].$2;
        final r = math.sqrt(dx * dx + dy * dy) / ppu;
        hasCircle = true;
        sphereVolSum += (4.0 / 3.0) * math.pi * math.pow(r, 3);
        totalPerim += 2 * math.pi * r;
        totalArea += math.pi * r * r;
      } else if (kind == 'polygon' && pts.length >= 3) {
        double shoelace = 0;
        for (int i = 0; i < pts.length; i++) {
          final j = (i + 1) % pts.length;
          final xi = pts[i].$1 / ppu, yi = pts[i].$2 / ppu;
          final xj = pts[j].$1 / ppu, yj = pts[j].$2 / ppu;
          totalPerim += math.sqrt(math.pow(xj - xi, 2) + math.pow(yj - yi, 2));
          shoelace += xi * yj - xj * yi;
        }
        totalArea += shoelace.abs() * 0.5;
      }
    }

    final hVal = math.max(0.0, depthOrHeight);
    final s3d = shape3d.trim().toLowerCase();
    double volume;
    if (s3d == 'sphere') {
      if (hasCircle) {
        volume = sphereVolSum;
      } else {
        final rEff = totalArea > 0 ? math.sqrt(totalArea / math.pi) : hVal / 2.0;
        volume = (4.0 / 3.0) * math.pi * math.pow(rEff, 3);
      }
    } else if (s3d == 'cone') {
      volume = (1.0 / 3.0) * totalArea * hVal;
    } else {
      volume = totalArea * hVal;
    }

    return (
      perimeter: double.parse(totalPerim.toStringAsFixed(4)),
      area: double.parse(totalArea.toStringAsFixed(4)),
      volume: double.parse(volume.toStringAsFixed(4)),
    );
  }

  static const List<Map<String, dynamic>> defaultBioTemplates = [
    {
      'name': 'نمو خضري وزهري / Vegetative & Floral',
      'domain': 'botany',
      'fields': [
        {'name': 'عدد الأوراق / Leaf Count', 'unit': 'count', 'category': 'vegetative'},
        {'name': 'مساحة مسطح الورقة / Leaf Area', 'unit': 'cm2', 'category': 'vegetative'},
        {'name': 'عدد الأزهار بالمتر المربع / Flowers per m²', 'unit': 'count/m2', 'category': 'floral'},
        {'name': 'طول النبات / Plant Height', 'unit': 'cm', 'category': 'vegetative'},
      ],
    },
    {
      'name': 'جودة ومحصول / Yield & Quality',
      'domain': 'production',
      'fields': [
        {'name': 'نسبة الرطوبة / Moisture %', 'unit': '%', 'category': 'quality'},
        {'name': 'الوزن الطازج للعينة / Fresh Weight', 'unit': 'g', 'category': 'yield'},
        {'name': 'الوزن الجاف للعينة / Dry Weight', 'unit': 'g', 'category': 'yield'},
        {'name': 'درجة الجودة / Quality Grade', 'unit': 'score', 'category': 'quality'},
      ],
    },
    {
      'name': 'تجربة مخبرية وإنتاج / Lab & Batch QC',
      'domain': 'lab',
      'fields': [
        {'name': 'وزن العينة / Sample Mass', 'unit': 'g', 'category': 'physical'},
        {'name': 'حجم العينة / Sample Volume', 'unit': 'ml', 'category': 'physical'},
        {'name': 'نسبة النقاء / Purity', 'unit': '%', 'category': 'quality'},
        {'name': 'زمن التفاعل / Reaction Time', 'unit': 'min', 'category': 'process'},
      ],
    },
  ];

  static List<String> suggestedTags(String lang) {
    switch (lang) {
      case 'ar':
        return const [
          'حقل', 'سكن', 'عاجل', 'مهم', 'قياس', 'زراعة', 'ري', 'تسميد', 'تربة', 'طقس',
          'مختبر', 'تجربة', 'هندسة', 'مساحة', 'سعر', 'مشتريات', 'صيانة', 'موعد', 'اجتماع',
          'مرجع', 'بحث', 'فكرة', 'مشروع', 'متابعة', 'مراجعة', 'كهرباء', 'مياه', 'خريطة',
        ];
      case 'zh':
        return const [
          '现场', '家庭', '紧急', '重要', '测量', '农业', '灌溉', '施肥', '土壤', '天气',
          '实验室', '实验', '工程', '面积', '价格', '采购', '维护', '日程', '会议',
          '参考', '研究', '想法', '项目', '跟进', '复盘', '电力', '水源', '地图',
        ];
      case 'ja':
        return const [
          '現場', '自宅', '急ぎ', '重要', '測定', '農業', '灌漑', '施肥', '土壌', '天気',
          'ラボ', '実験', '工学', '面積', '価格', '買物', '点検', '予定', '会議',
          '参考', '調査', 'アイデア', '計画', 'フォロー', '確認', '電気', '水', '地図',
        ];
      case 'ru':
        return const [
          'поле', 'дом', 'срочно', 'важно', 'замер', 'сельхоз', 'полив', 'удобрение', 'почва', 'погода',
          'лаборатория', 'опыт', 'инженерия', 'площадь', 'цена', 'покупки', 'ремонт', 'встреча', 'совещание',
          'источник', 'исследование', 'идея', 'проект', 'контроль', 'проверка', 'электричество', 'вода', 'карта',
        ];
      case 'tr':
        return const [
          'saha', 'ev', 'acil', 'önemli', 'ölçüm', 'tarım', 'sulama', 'gübre', 'toprak', 'hava',
          'laboratuvar', 'deney', 'mühendislik', 'alan', 'fiyat', 'alışveriş', 'bakım', 'randevu', 'toplantı',
          'kaynak', 'araştırma', 'fikir', 'proje', 'takip', 'inceleme', 'elektrik', 'su', 'harita',
        ];
      default:
        return const [
          'field', 'home', 'urgent', 'important', 'measurement', 'agriculture', 'irrigation',
          'fertilization', 'soil', 'weather', 'lab', 'experiment', 'engineering', 'area',
          'price', 'shopping', 'maintenance', 'appointment', 'meeting', 'reference',
          'research', 'idea', 'project', 'followup', 'review', 'electricity', 'water', 'map',
        ];
    }
  }
}
