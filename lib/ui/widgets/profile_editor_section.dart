import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../services/domain_services.dart';
import 'engineering_sketch_canvas.dart';
import 'location_map_widget.dart';

/// Renders full interactive domain editors for all 12 specialized / compound note types
/// inside `NoteEditorScreen`, mutating and emitting a clean `Map<String, dynamic>` payload
/// 100% compatible with Desktop SQLite tables & USB Sync Protocol v2.
class ProfileEditorSection extends StatefulWidget {
  final AppI18n i18n;
  final String noteType;
  final Map<String, dynamic> data;
  final VoidCallback onChanged;

  const ProfileEditorSection({
    super.key,
    required this.i18n,
    required this.noteType,
    required this.data,
    required this.onChanged,
  });

  @override
  State<ProfileEditorSection> createState() => _ProfileEditorSectionState();
}

class _ProfileEditorSectionState extends State<ProfileEditorSection> {
  bool _fetchingWeather = false;

  void _set(String key, dynamic value) {
    widget.data[key] = value;
    widget.onChanged();
    setState(() {});
  }

  List<Map<String, dynamic>> _list(String key) {
    final cur = widget.data[key];
    if (cur is List) {
      final typed = cur.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      widget.data[key] = typed;
      return typed;
    }
    final empty = <Map<String, dynamic>>[];
    widget.data[key] = empty;
    return empty;
  }

  Map<String, dynamic> _map(String key, {String? jsonKey}) {
    var cur = widget.data[key];
    if (cur == null && jsonKey != null && widget.data[jsonKey] is String) {
      try {
        final decoded = jsonDecode(widget.data[jsonKey] as String);
        if (decoded is Map) cur = Map<String, dynamic>.from(decoded);
      } catch (_) {}
    }
    if (cur is Map) {
      final m = Map<String, dynamic>.from(cur);
      widget.data[key] = m;
      return m;
    }
    final empty = <String, dynamic>{};
    widget.data[key] = empty;
    return empty;
  }

  List<Map<String, dynamic>> _jsonList(String key, String jsonKey) {
    var cur = widget.data[key];
    if (cur == null && widget.data[jsonKey] is String) {
      try {
        final decoded = jsonDecode(widget.data[jsonKey] as String);
        if (decoded is List) {
          cur = decoded.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        }
      } catch (_) {}
    }
    if (cur is List) {
      final l = cur.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      widget.data[key] = l;
      return l;
    }
    final empty = <Map<String, dynamic>>[];
    widget.data[key] = empty;
    return empty;
  }

  Widget _field(String label, String key, {TextInputType? type, int maxLines = 1, String? hint}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextFormField(
        key: ValueKey('${widget.noteType}_$key'),
        initialValue: (widget.data[key] ?? '').toString(),
        keyboardType: type,
        maxLines: maxLines,
        decoration: InputDecoration(labelText: label, hintText: hint),
        onChanged: (v) {
          if (type == const TextInputType.numberWithOptions(decimal: true, signed: true)) {
            widget.data[key] = double.tryParse(v.trim());
          } else if (type == TextInputType.number) {
            widget.data[key] = int.tryParse(v.trim()) ?? 1;
          } else {
            widget.data[key] = v;
          }
          widget.onChanged();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.noteType == 'simple') return const SizedBox.shrink();
    final isAr = widget.i18n.isAr;

    Widget content;
    switch (widget.noteType) {
      case 'contact':
        content = _buildContact(isAr);
        break;
      case 'location':
        content = _buildLocation(isAr);
        break;
      case 'bookmark':
        content = _buildBookmark(isAr);
        break;
      case 'citation':
        content = _buildCitation(isAr);
        break;
      case 'procedure':
        content = _buildProcedure(isAr);
        break;
      case 'appointment':
        content = _buildAppointment(isAr);
        break;
      case 'meter':
        content = _buildMeter(isAr);
        break;
      case 'product':
        content = _buildProduct(isAr);
        break;
      case 'comparison':
        content = _buildComparison(isAr);
        break;
      case 'environment':
        content = _buildEnvironment(isAr);
        break;
      case 'bio':
        content = _buildBio(isAr);
        break;
      case 'engineering':
        content = _buildEngineering(isAr);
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
              '${AppI18n.noteTypeIcons[widget.noteType]} ${widget.i18n.noteTypeLabel(widget.noteType)}',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const Divider(height: 20),
            content,
          ],
        ),
      ),
    );
  }

  // ---------------- 1. Contact ----------------
  Widget _buildContact(bool isAr) {
    final phones = _list('phones');
    final websites = _list('websites');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _field(isAr ? 'الاسم الكامل' : 'Full Name', 'full_name'),
        _field(isAr ? 'البريد الإلكتروني' : 'Email', 'email', type: TextInputType.emailAddress),
        _field(isAr ? 'عنوان السكن' : 'Home Address', 'home_address'),
        _field(isAr ? 'عنوان العمل' : 'Work Address', 'work_address'),
        Row(
          children: [
            Expanded(
              child: _field(isAr ? 'خط العرض (Lat)' : 'Latitude', 'latitude',
                  type: const TextInputType.numberWithOptions(decimal: true, signed: true)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _field(isAr ? 'خط الطول (Lng)' : 'Longitude', 'longitude',
                  type: const TextInputType.numberWithOptions(decimal: true, signed: true)),
            ),
          ],
        ),
        _sectionHeader(isAr ? 'أرقام الهاتف' : 'Phone Numbers', () {
          phones.add({'label': 'Mobile', 'phone_number': ''});
          _set('phones', phones);
        }),
        for (int i = 0; i < phones.length; i++)
          _rowTwoFields(
            val1: (phones[i]['label'] ?? 'Mobile').toString(),
            label1: isAr ? 'التصنيف' : 'Label',
            val2: (phones[i]['phone_number'] ?? '').toString(),
            label2: isAr ? 'رقم الهاتف' : 'Phone',
            type2: TextInputType.phone,
            on1: (v) => phones[i]['label'] = v,
            on2: (v) => phones[i]['phone_number'] = v,
            onDelete: () {
              phones.removeAt(i);
              _set('phones', phones);
            },
          ),
        _sectionHeader(isAr ? 'المواقع والروابط' : 'Websites', () {
          websites.add({'label': 'Website', 'url': ''});
          _set('websites', websites);
        }),
        for (int i = 0; i < websites.length; i++)
          _rowTwoFields(
            val1: (websites[i]['label'] ?? 'Website').toString(),
            label1: isAr ? 'الاسم' : 'Label',
            val2: (websites[i]['url'] ?? '').toString(),
            label2: 'URL',
            type2: TextInputType.url,
            on1: (v) => websites[i]['label'] = v,
            on2: (v) => websites[i]['url'] = v,
            onDelete: () {
              websites.removeAt(i);
              _set('websites', websites);
            },
          ),
      ],
    );
  }

  // ---------------- 2. Location ----------------
  Widget _buildLocation(bool isAr) {
    final gtype = (widget.data['geometry_type'] ?? 'point').toString();
    final points = _list('points');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<String>(
          initialValue: const ['point', 'path', 'rectangle', 'polygon'].contains(gtype) ? gtype : 'point',
          decoration: InputDecoration(labelText: isAr ? 'الشكل الهندسي' : 'Geometry Type'),
          items: [
            DropdownMenuItem(value: 'point', child: Text(isAr ? '📍 نقطة (Point)' : '📍 Point')),
            DropdownMenuItem(value: 'path', child: Text(isAr ? '〰️ مسار (Path)' : '〰️ Path')),
            DropdownMenuItem(value: 'rectangle', child: Text(isAr ? '▭ مستطيل (Rectangle)' : '▭ Rectangle')),
            DropdownMenuItem(value: 'polygon', child: Text(isAr ? '⬠ مضلع (Polygon)' : '⬠ Polygon')),
          ],
          onChanged: (v) {
            if (v != null) _set('geometry_type', v);
          },
        ),
        const SizedBox(height: 10),
        _field(isAr ? 'العنوان الوصفي' : 'Address / Site Name', 'address_text'),
        LocationMapWidget(geometryType: gtype, points: points),
        const SizedBox(height: 10),
        _sectionHeader(isAr ? 'نقاط الإحداثيات (Lat / Lng)' : 'Coordinate Points', () {
          points.add({'latitude': 30.0444, 'longitude': 31.2357, 'label': 'P${points.length + 1}'});
          _set('points', points);
        }),
        for (int i = 0; i < points.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Expanded(
                  child: TextFormField(
                    initialValue: '${points[i]['latitude'] ?? ''}',
                    keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                    decoration: const InputDecoration(labelText: 'Lat'),
                    onChanged: (v) {
                      final d = double.tryParse(v.trim());
                      if (d != null) {
                        points[i]['latitude'] = d;
                        setState(() {});
                      }
                    },
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: TextFormField(
                    initialValue: '${points[i]['longitude'] ?? ''}',
                    keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
                    decoration: const InputDecoration(labelText: 'Lng'),
                    onChanged: (v) {
                      final d = double.tryParse(v.trim());
                      if (d != null) {
                        points[i]['longitude'] = d;
                        setState(() {});
                      }
                    },
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: TextFormField(
                    initialValue: '${points[i]['label'] ?? ''}',
                    decoration: InputDecoration(labelText: isAr ? 'التسمية' : 'Label'),
                    onChanged: (v) => points[i]['label'] = v,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: () {
                    points.removeAt(i);
                    _set('points', points);
                  },
                ),
              ],
            ),
          ),
      ],
    );
  }

  // ---------------- 3. Bookmark ----------------
  Widget _buildBookmark(bool isAr) {
    return Column(
      children: [
        _field(isAr ? 'الرابط (URL)' : 'URL', 'url', type: TextInputType.url, hint: 'https://...'),
        _field(isAr ? 'اسم الموقع' : 'Site Name', 'site_name'),
        _field(isAr ? 'ملخص' : 'Summary Notes', 'notes_summary', maxLines: 3),
      ],
    );
  }

  // ---------------- 4. Citation ----------------
  Widget _buildCitation(bool isAr) {
    final kind = (widget.data['source_kind'] ?? 'printed').toString();
    final details = _list('custom_details');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _field(isAr ? 'نص الاقتباس' : 'Quote Text', 'quote_text', maxLines: 3),
        DropdownButtonFormField<String>(
          initialValue: const ['printed', 'electronic', 'website'].contains(kind) ? kind : 'printed',
          decoration: InputDecoration(labelText: isAr ? 'نوع المصدر' : 'Source Kind'),
          items: [
            DropdownMenuItem(value: 'printed', child: Text(isAr ? 'مطبوع / كتاب' : 'Printed')),
            DropdownMenuItem(value: 'electronic', child: Text(isAr ? 'إلكتروني / PDF' : 'Electronic')),
            DropdownMenuItem(value: 'website', child: Text(isAr ? 'موقع ويب' : 'Website')),
          ],
          onChanged: (v) {
            if (v != null) _set('source_kind', v);
          },
        ),
        const SizedBox(height: 10),
        _field(isAr ? 'اسم المرجع' : 'Reference Name', 'reference_name'),
        Row(
          children: [
            Expanded(child: _field(isAr ? 'المؤلف' : 'Author', 'author')),
            const SizedBox(width: 10),
            Expanded(child: _field(isAr ? 'سنة النشر' : 'Year', 'publication_year')),
          ],
        ),
        Row(
          children: [
            Expanded(child: _field(isAr ? 'الصفحة / الموضع' : 'Page / Location', 'page_or_location')),
            const SizedBox(width: 10),
            Expanded(child: _field(isAr ? 'رابط المصدر' : 'Source URL', 'source_url', type: TextInputType.url)),
          ],
        ),
        _sectionHeader(isAr ? 'تفاصيل مخصصة إضافية' : 'Custom Details', () {
          details.add({'field_name': '', 'field_value': ''});
          _set('custom_details', details);
        }),
        for (int i = 0; i < details.length; i++)
          _rowTwoFields(
            val1: '${details[i]['field_name'] ?? ''}',
            label1: isAr ? 'الحقل' : 'Field',
            val2: '${details[i]['field_value'] ?? ''}',
            label2: isAr ? 'القيمة' : 'Value',
            on1: (v) => details[i]['field_name'] = v,
            on2: (v) => details[i]['field_value'] = v,
            onDelete: () {
              details.removeAt(i);
              _set('custom_details', details);
            },
          ),
      ],
    );
  }

  // ---------------- 5. Procedure ----------------
  Widget _buildProcedure(bool isAr) {
    final domain = (widget.data['domain'] ?? 'general').toString();
    final ings = _list('ingredients');
    final steps = _list('steps');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: const ['general', 'cooking', 'fertilization', 'pest_control'].contains(domain) ? domain : 'general',
                decoration: InputDecoration(labelText: isAr ? 'المجال' : 'Domain'),
                items: [
                  DropdownMenuItem(value: 'general', child: Text(isAr ? 'عام' : 'General', overflow: TextOverflow.ellipsis)),
                  DropdownMenuItem(value: 'fertilization', child: Text(isAr ? 'تسميد' : 'Fertilization', overflow: TextOverflow.ellipsis)),
                  DropdownMenuItem(value: 'pest_control', child: Text(isAr ? 'مكافحة آفات' : 'Pest Control', overflow: TextOverflow.ellipsis)),
                  DropdownMenuItem(value: 'cooking', child: Text(isAr ? 'طبخ / خلطات' : 'Cooking', overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) {
                  if (v != null) _set('domain', v);
                },
              ),
            ),
            const SizedBox(width: 10),
            Expanded(child: _field(isAr ? 'التقسيمات الافتراضية' : 'Default Splits', 'default_splits', type: TextInputType.number)),
          ],
        ),
        _sectionHeader(isAr ? 'المكونات / المقادير' : 'Ingredients / Materials', () {
          ings.add({'name': '', 'quantity': 1.0, 'unit': 'kg', 'split_parts': 1, 'notes': ''});
          _set('ingredients', ings);
        }),
        for (int i = 0; i < ings.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextFormField(
                    initialValue: '${ings[i]['name'] ?? ''}',
                    decoration: InputDecoration(labelText: isAr ? 'المادة' : 'Material'),
                    onChanged: (v) => ings[i]['name'] = v,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: TextFormField(
                    initialValue: '${ings[i]['quantity'] ?? 0}',
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(labelText: isAr ? 'الكمية' : 'Qty'),
                    onChanged: (v) => ings[i]['quantity'] = double.tryParse(v) ?? 0.0,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: TextFormField(
                    initialValue: '${ings[i]['unit'] ?? ''}',
                    decoration: InputDecoration(labelText: isAr ? 'الوحدة' : 'Unit'),
                    onChanged: (v) => ings[i]['unit'] = v,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: () {
                    ings.removeAt(i);
                    _set('ingredients', ings);
                  },
                ),
              ],
            ),
          ),
        _sectionHeader(isAr ? 'الخطوات التنفيذية' : 'Steps', () {
          steps.add({'instruction': '', 'duration_value': 10.0, 'duration_unit': 'minutes'});
          _set('steps', steps);
        }),
        for (int i = 0; i < steps.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: TextFormField(
                    initialValue: '${steps[i]['instruction'] ?? ''}',
                    decoration: InputDecoration(labelText: '${isAr ? 'خطوة' : 'Step'} ${i + 1}'),
                    onChanged: (v) => steps[i]['instruction'] = v,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: TextFormField(
                    initialValue: '${steps[i]['duration_value'] ?? 0}',
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(labelText: isAr ? 'المدة' : 'Min'),
                    onChanged: (v) => steps[i]['duration_value'] = double.tryParse(v) ?? 0.0,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: () {
                    steps.removeAt(i);
                    _set('steps', steps);
                  },
                ),
              ],
            ),
          ),
      ],
    );
  }

  // ---------------- 6. Appointment ----------------
  Widget _buildAppointment(bool isAr) {
    final startStr = (widget.data['start_at'] ?? DateTime.now().toUtc().toIso8601String()).toString();
    final endStr = (widget.data['end_at'] ?? DateTime.now().add(const Duration(hours: 1)).toUtc().toIso8601String()).toString();
    widget.data['start_at'] ??= startStr;
    widget.data['end_at'] ??= endStr;
    final status = (widget.data['status'] ?? 'scheduled').toString();
    final isAllDay = widget.data['is_all_day'] == true || widget.data['is_all_day'] == 1;

    Future<void> pickDateTime(String key, String current) async {
      final base = DateTime.tryParse(current)?.toLocal() ?? DateTime.now();
      final d = await showDatePicker(
        context: context,
        initialDate: base,
        firstDate: DateTime(2000),
        lastDate: DateTime(2100),
      );
      if (d == null || !mounted) return;
      final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(base));
      final combined = DateTime(d.year, d.month, d.day, t?.hour ?? base.hour, t?.minute ?? base.minute);
      _set(key, combined.toUtc().toIso8601String());
    }

    return Column(
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.event),
          title: Text(isAr ? 'بداية الموعد' : 'Start'),
          subtitle: Text(startStr.length >= 16 ? startStr.substring(0, 16).replaceFirst('T', ' ') : startStr),
          trailing: const Icon(Icons.edit_calendar),
          onTap: () => pickDateTime('start_at', startStr),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.event_available),
          title: Text(isAr ? 'نهاية الموعد' : 'End'),
          subtitle: Text(endStr.length >= 16 ? endStr.substring(0, 16).replaceFirst('T', ' ') : endStr),
          trailing: const Icon(Icons.edit_calendar),
          onTap: () => pickDateTime('end_at', endStr),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(isAr ? 'طوال اليوم' : 'All Day'),
          value: isAllDay,
          onChanged: (v) => _set('is_all_day', v),
        ),
        _field(isAr ? 'المكان' : 'Location', 'location_text'),
        DropdownButtonFormField<String>(
          initialValue: const ['scheduled', 'completed', 'cancelled'].contains(status) ? status : 'scheduled',
          decoration: InputDecoration(labelText: isAr ? 'الحالة' : 'Status'),
          items: [
            DropdownMenuItem(value: 'scheduled', child: Text(isAr ? 'مجدول' : 'Scheduled')),
            DropdownMenuItem(value: 'completed', child: Text(isAr ? 'مكتمل' : 'Completed')),
            DropdownMenuItem(value: 'cancelled', child: Text(isAr ? 'ملغى' : 'Cancelled')),
          ],
          onChanged: (v) {
            if (v != null) _set('status', v);
          },
        ),
      ],
    );
  }

  // ---------------- 7. Meter ----------------
  Widget _buildMeter(bool isAr) {
    final mtype = (widget.data['meter_type'] ?? 'electricity').toString();
    final readings = _list('readings');
    final unitPrice = (widget.data['unit_price'] as num?)?.toDouble() ?? 0.0;
    final metrics = DomainCalculators.computeMeterMetrics(readings, unitPrice);
    final unit = (widget.data['unit'] ?? 'kWh').toString();
    final currency = (widget.data['currency'] ?? 'EGP').toString();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<String>(
          initialValue: const ['electricity', 'water', 'gas', 'fuel', 'internet', 'general'].contains(mtype) ? mtype : 'electricity',
          decoration: InputDecoration(labelText: isAr ? 'نوع العداد' : 'Meter Type'),
          items: [
            DropdownMenuItem(value: 'electricity', child: Text(isAr ? '⚡ كهرباء' : '⚡ Electricity')),
            DropdownMenuItem(value: 'water', child: Text(isAr ? '💧 مياه' : '💧 Water')),
            DropdownMenuItem(value: 'gas', child: Text(isAr ? '🔥 غاز' : '🔥 Gas')),
            DropdownMenuItem(value: 'fuel', child: Text(isAr ? '⛽ وقود' : '⛽ Fuel')),
            DropdownMenuItem(value: 'internet', child: Text(isAr ? '🌐 إنترنت' : '🌐 Internet')),
            DropdownMenuItem(value: 'general', child: Text(isAr ? '📊 عام' : '📊 General')),
          ],
          onChanged: (v) {
            if (v != null) _set('meter_type', v);
          },
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: _field(isAr ? 'رقم العداد' : 'Meter #', 'meter_number')),
            const SizedBox(width: 8),
            Expanded(child: _field(isAr ? 'الوحدة' : 'Unit', 'unit', hint: 'kWh')),
          ],
        ),
        Row(
          children: [
            Expanded(
              child: _field(isAr ? 'سعر الوحدة' : 'Unit Price', 'unit_price',
                  type: const TextInputType.numberWithOptions(decimal: true, signed: true)),
            ),
            const SizedBox(width: 8),
            Expanded(child: _field(isAr ? 'العملة' : 'Currency', 'currency', hint: 'EGP')),
          ],
        ),
        Wrap(
          spacing: 8,
          children: [
            Chip(label: Text('${isAr ? 'الاستهلاك' : 'Total'}: ${metrics.totalConsumption} $unit')),
            Chip(label: Text('${isAr ? 'التكلفة' : 'Cost'}: ${metrics.estimatedCost} $currency')),
          ],
        ),
        _sectionHeader(isAr ? 'سجل القراءات' : 'Readings', () {
          readings.add({
            'reading_date': DateTime.now().toIso8601String().substring(0, 10),
            'value': 0.0,
            'note': '',
          });
          _set('readings', readings);
        }),
        for (int i = 0; i < readings.length; i++)
          _rowTwoFields(
            val1: '${readings[i]['reading_date'] ?? ''}',
            label1: isAr ? 'التاريخ' : 'Date',
            val2: '${readings[i]['value'] ?? 0}',
            label2: isAr ? 'القراءة' : 'Value',
            type2: const TextInputType.numberWithOptions(decimal: true),
            on1: (v) => readings[i]['reading_date'] = v,
            on2: (v) {
              readings[i]['value'] = double.tryParse(v) ?? 0.0;
              setState(() {});
            },
            onDelete: () {
              readings.removeAt(i);
              _set('readings', readings);
            },
          ),
      ],
    );
  }

  // ---------------- 8. Product ----------------
  Widget _buildProduct(bool isAr) {
    final prices = _list('prices');
    final specs = _list('specs');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: _field(isAr ? 'الفئة' : 'Category', 'category')),
            const SizedBox(width: 8),
            Expanded(child: _field(isAr ? 'الماركة' : 'Brand', 'brand')),
            const SizedBox(width: 8),
            Expanded(child: _field(isAr ? 'العملة' : 'Currency', 'currency', hint: 'EGP')),
          ],
        ),
        _sectionHeader(isAr ? 'سجل الأسعار والمتاجر' : 'Price History', () {
          prices.add({
            'store_name': '',
            'price': 0.0,
            'currency': widget.data['currency'] ?? 'EGP',
            'price_date': DateTime.now().toIso8601String().substring(0, 10),
          });
          _set('prices', prices);
        }),
        for (int i = 0; i < prices.length; i++)
          _rowTwoFields(
            val1: '${prices[i]['store_name'] ?? ''}',
            label1: isAr ? 'المتجر' : 'Store',
            val2: '${prices[i]['price'] ?? 0}',
            label2: isAr ? 'السعر' : 'Price',
            type2: const TextInputType.numberWithOptions(decimal: true),
            on1: (v) => prices[i]['store_name'] = v,
            on2: (v) => prices[i]['price'] = double.tryParse(v) ?? 0.0,
            onDelete: () {
              prices.removeAt(i);
              _set('prices', prices);
            },
          ),
        _sectionHeader(isAr ? 'المواصفات الفنية' : 'Specifications', () {
          specs.add({'spec_name': '', 'spec_value': '', 'unit': ''});
          _set('specs', specs);
        }),
        for (int i = 0; i < specs.length; i++)
          _rowTwoFields(
            val1: '${specs[i]['spec_name'] ?? ''}',
            label1: isAr ? 'المواصفة' : 'Spec',
            val2: '${specs[i]['spec_value'] ?? ''}',
            label2: isAr ? 'القيمة' : 'Value',
            on1: (v) => specs[i]['spec_name'] = v,
            on2: (v) => specs[i]['spec_value'] = v,
            onDelete: () {
              specs.removeAt(i);
              _set('specs', specs);
            },
          ),
      ],
    );
  }

  // ---------------- 9. Comparison ----------------
  Widget _buildComparison(bool isAr) {
    final items = _list('items');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _field(isAr ? 'عملة العرض الموحدة' : 'Display Currency', 'display_currency', hint: 'USD'),
        _sectionHeader(isAr ? 'عناصر المقارنة' : 'Comparison Items', () {
          items.add({
            'name': '',
            'price': 0.0,
            'currency': widget.data['display_currency'] ?? 'USD',
            'rating': 4.0,
            'is_recommended': false,
          });
          _set('items', items);
        }),
        for (int i = 0; i < items.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextFormField(
                    initialValue: '${items[i]['name'] ?? ''}',
                    decoration: InputDecoration(labelText: isAr ? 'العنصر' : 'Item'),
                    onChanged: (v) => items[i]['name'] = v,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: TextFormField(
                    initialValue: '${items[i]['price'] ?? 0}',
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(labelText: isAr ? 'السعر' : 'Price'),
                    onChanged: (v) => items[i]['price'] = double.tryParse(v) ?? 0.0,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: TextFormField(
                    initialValue: '${items[i]['currency'] ?? 'USD'}',
                    decoration: InputDecoration(labelText: isAr ? 'عملة' : 'Cur'),
                    onChanged: (v) => items[i]['currency'] = v.toUpperCase(),
                  ),
                ),
                IconButton(
                  icon: Icon(
                    items[i]['is_recommended'] == true ? Icons.star : Icons.star_border,
                    color: Colors.amber,
                  ),
                  onPressed: () {
                    items[i]['is_recommended'] = !(items[i]['is_recommended'] == true);
                    _set('items', items);
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: () {
                    items.removeAt(i);
                    _set('items', items);
                  },
                ),
              ],
            ),
          ),
        _field(isAr ? 'ملخص المقارنة' : 'Summary Notes', 'summary_notes', maxLines: 2),
      ],
    );
  }

  // ---------------- 10. Environment ----------------
  Widget _buildEnvironment(bool isAr) {
    final kind = (widget.data['env_kind'] ?? 'combined').toString();
    final weather = _map('weather', jsonKey: 'weather_json');
    final water = _map('water', jsonKey: 'water_json');
    final soil = _map('soil', jsonKey: 'soil_json');

    final ec = double.tryParse('${water['ec_ds_m'] ?? ''}');
    final ph = double.tryParse('${water['ph'] ?? ''}');
    final tds = double.tryParse('${water['tds_ppm'] ?? ''}');
    final suit = WeatherService.assessWaterSuitability(ec: ec, ph: ph, tds: tds);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<String>(
          initialValue: const ['weather', 'water', 'soil', 'combined'].contains(kind) ? kind : 'combined',
          decoration: InputDecoration(labelText: isAr ? 'نوع الرصد البيئي' : 'Environment Kind'),
          items: [
            DropdownMenuItem(value: 'combined', child: Text(isAr ? 'شامل (طقس + مياه + تربة)' : 'Combined')),
            DropdownMenuItem(value: 'weather', child: Text(isAr ? '🌦️ طقس' : '🌦️ Weather')),
            DropdownMenuItem(value: 'water', child: Text(isAr ? '💧 مياه ري' : '💧 Water')),
            DropdownMenuItem(value: 'soil', child: Text(isAr ? '🌱 تربة' : '🌱 Soil')),
          ],
          onChanged: (v) {
            if (v != null) _set('env_kind', v);
          },
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: _field(isAr ? 'تاريخ القياس' : 'Measured At', 'measured_at', hint: '2026-12-17')),
            const SizedBox(width: 8),
            Expanded(child: _field(isAr ? 'المحطة / المعمل' : 'Station / Lab', 'station_or_lab')),
          ],
        ),
        if (kind == 'weather' || kind == 'combined') ...[
          Row(
            children: [
              Text(isAr ? '🌦️ قياسات الطقس' : '🌦️ Weather', style: const TextStyle(fontWeight: FontWeight.w700)),
              const Spacer(),
              TextButton.icon(
                onPressed: _fetchingWeather
                    ? null
                    : () async {
                        setState(() => _fetchingWeather = true);
                        try {
                          final fetched = await WeatherService.fetchWeather(30.0444, 31.2357);
                          weather.addAll(fetched);
                          widget.data['weather'] = weather;
                          widget.data['weather_json'] = jsonEncode(weather);
                          widget.onChanged();
                        } catch (e) {
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
                          }
                        } finally {
                          if (mounted) setState(() => _fetchingWeather = false);
                        }
                      },
                icon: const Icon(Icons.cloud_download_outlined, size: 18),
                label: Text(isAr ? 'جلب طقس حي' : 'Fetch Weather'),
              ),
            ],
          ),
          Row(
            children: [
              Expanded(child: _mapField(weather, 'weather', 'weather_json', 'temp_c', isAr ? 'الحرارة °C' : 'Temp °C')),
              const SizedBox(width: 8),
              Expanded(child: _mapField(weather, 'weather', 'weather_json', 'humidity_pct', isAr ? 'الرطوبة %' : 'Humidity %')),
              const SizedBox(width: 8),
              Expanded(child: _mapField(weather, 'weather', 'weather_json', 'wind_kmh', isAr ? 'الرياح km/h' : 'Wind km/h')),
            ],
          ),
        ],
        if (kind == 'water' || kind == 'combined') ...[
          const SizedBox(height: 8),
          Text(isAr ? '💧 جودة مياه الري' : '💧 Water Quality', style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(child: _mapField(water, 'water', 'water_json', 'ph', 'pH')),
              const SizedBox(width: 8),
              Expanded(child: _mapField(water, 'water', 'water_json', 'ec_ds_m', 'EC (dS/m)')),
              const SizedBox(width: 8),
              Expanded(child: _mapField(water, 'water', 'water_json', 'tds_ppm', 'TDS (ppm)')),
            ],
          ),
          Chip(
            backgroundColor: suit.level == 'danger'
                ? Colors.red.withValues(alpha: 0.18)
                : suit.level == 'warn'
                    ? Colors.amber.withValues(alpha: 0.2)
                    : Colors.green.withValues(alpha: 0.16),
            label: Text('${isAr ? 'تقييم الري:' : 'Irrigation:'} ${suit.label}'),
          ),
        ],
        if (kind == 'soil' || kind == 'combined') ...[
          const SizedBox(height: 8),
          Text(isAr ? '🌱 قياسات التربة' : '🌱 Soil Analysis', style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(child: _mapField(soil, 'soil', 'soil_json', 'ph', 'Soil pH')),
              const SizedBox(width: 8),
              Expanded(child: _mapField(soil, 'soil', 'soil_json', 'ec_ds_m', 'EC')),
              const SizedBox(width: 8),
              Expanded(child: _mapField(soil, 'soil', 'soil_json', 'texture', isAr ? 'القوام' : 'Texture')),
            ],
          ),
        ],
      ],
    );
  }

  Widget _mapField(Map<String, dynamic> map, String key, String jsonKey, String field, String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: TextFormField(
        key: ValueKey('${key}_${field}_${map[field]}'),
        initialValue: '${map[field] ?? ''}',
        decoration: InputDecoration(labelText: label),
        onChanged: (v) {
          map[field] = double.tryParse(v.trim()) ?? v.trim();
          widget.data[key] = map;
          widget.data[jsonKey] = jsonEncode(map);
          widget.onChanged();
          setState(() {});
        },
      ),
    );
  }

  // ---------------- 11. Bio Experiment ----------------
  Widget _buildBio(bool isAr) {
    final measurements = _jsonList('measurements', 'measurements_json');
    final stats = DomainCalculators.computeBioStats(measurements);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: _field(isAr ? 'كود التجربة' : 'Experiment Code', 'experiment_code')),
            const SizedBox(width: 8),
            Expanded(child: _field(isAr ? 'المكرر (Replicate)' : 'Replicate', 'replicate')),
          ],
        ),
        Row(
          children: [
            Expanded(child: _field(isAr ? 'النوع / الصنف' : 'Species', 'species')),
            const SizedBox(width: 8),
            Expanded(child: _field(isAr ? 'المرحلة' : 'Stage', 'stage')),
          ],
        ),
        DropdownButtonFormField<String>(
          initialValue: null,
          decoration: InputDecoration(labelText: isAr ? 'تطبيق قالب قياسات جاهز' : 'Apply Bio Template'),
          items: [
            for (final tpl in DomainCalculators.defaultBioTemplates)
              DropdownMenuItem(value: tpl['name'] as String, child: Text(tpl['name'] as String)),
          ],
          onChanged: (name) {
            if (name == null) return;
            final tpl = DomainCalculators.defaultBioTemplates.firstWhere((t) => t['name'] == name);
            widget.data['template_name'] = name;
            for (final f in (tpl['fields'] as List)) {
              measurements.add({'name': f['name'], 'value': '', 'unit': f['unit'], 'category': f['category']});
            }
            widget.data['measurements'] = measurements;
            widget.data['measurements_json'] = jsonEncode(measurements);
            widget.onChanged();
            setState(() {});
          },
        ),
        const SizedBox(height: 8),
        _sectionHeader(isAr ? 'القياسات الحيوية' : 'Measurements', () {
          measurements.add({'name': '', 'value': '', 'unit': 'cm'});
          widget.data['measurements'] = measurements;
          widget.data['measurements_json'] = jsonEncode(measurements);
          _set('measurements', measurements);
        }),
        for (int i = 0; i < measurements.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                Expanded(
                  flex: 2,
                  child: TextFormField(
                    initialValue: '${measurements[i]['name'] ?? ''}',
                    decoration: InputDecoration(labelText: isAr ? 'المقياس' : 'Metric'),
                    onChanged: (v) {
                      measurements[i]['name'] = v;
                      widget.data['measurements_json'] = jsonEncode(measurements);
                    },
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: TextFormField(
                    initialValue: '${measurements[i]['value'] ?? ''}',
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(labelText: isAr ? 'القيمة' : 'Value'),
                    onChanged: (v) {
                      measurements[i]['value'] = double.tryParse(v) ?? v;
                      widget.data['measurements_json'] = jsonEncode(measurements);
                      setState(() {});
                    },
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: TextFormField(
                    initialValue: '${measurements[i]['unit'] ?? ''}',
                    decoration: InputDecoration(labelText: isAr ? 'الوحدة' : 'Unit'),
                    onChanged: (v) {
                      measurements[i]['unit'] = v;
                      widget.data['measurements_json'] = jsonEncode(measurements);
                    },
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.remove_circle_outline),
                  onPressed: () {
                    measurements.removeAt(i);
                    widget.data['measurements_json'] = jsonEncode(measurements);
                    _set('measurements', measurements);
                  },
                ),
              ],
            ),
          ),
        if (stats.isNotEmpty) ...[
          const Divider(),
          Text(isAr ? '📊 ملخص إحصائي فوري' : '📊 Live Stats', style: const TextStyle(fontWeight: FontWeight.w700)),
          for (final st in stats)
            Text('• ${st['name']} (${st['unit']}): n=${st['count']} | Mean=${st['mean']} | SD=${st['sd']} | [${st['min']}..${st['max']}]'),
        ],
      ],
    );
  }

  // ---------------- 12. Engineering 2D/3D ----------------
  Widget _buildEngineering(bool isAr) {
    final scaleUnit = (widget.data['scale_unit'] ?? 'm').toString();
    final ppu = (widget.data['pixels_per_unit'] as num?)?.toDouble() ?? 40.0;
    final depth = (widget.data['depth_or_height'] as num?)?.toDouble() ?? 0.0;
    final shape3d = (widget.data['shape_3d'] ?? 'prism').toString();

    List<Map<String, dynamic>> shapes = [];
    final rawSketch = widget.data['sketch'] ?? widget.data['sketch_json'];
    if (rawSketch is Map && rawSketch['shapes'] is List) {
      shapes = (rawSketch['shapes'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } else if (rawSketch is String && rawSketch.isNotEmpty) {
      try {
        final dec = jsonDecode(rawSketch);
        if (dec is Map && dec['shapes'] is List) {
          shapes = (dec['shapes'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        }
      } catch (_) {}
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: _field(isAr ? 'وحدة القياس' : 'Unit', 'scale_unit', hint: 'm')),
            const SizedBox(width: 8),
            Expanded(
              child: _field(isAr ? 'الارتفاع/العمق' : 'Depth / Height', 'depth_or_height',
                  type: const TextInputType.numberWithOptions(decimal: true, signed: true)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: const ['prism', 'cylinder', 'cone', 'sphere'].contains(shape3d) ? shape3d : 'prism',
                decoration: InputDecoration(labelText: isAr ? 'مجسم 3D' : '3D Shape'),
                items: const [
                  DropdownMenuItem(value: 'prism', child: Text('Prism', overflow: TextOverflow.ellipsis)),
                  DropdownMenuItem(value: 'cylinder', child: Text('Cylinder', overflow: TextOverflow.ellipsis)),
                  DropdownMenuItem(value: 'cone', child: Text('Cone', overflow: TextOverflow.ellipsis)),
                  DropdownMenuItem(value: 'sphere', child: Text('Sphere', overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) {
                  if (v != null) _set('shape_3d', v);
                },
              ),
            ),
          ],
        ),
        EngineeringSketchCanvas(
          shapes: shapes,
          pixelsPerUnit: ppu,
          scaleUnit: scaleUnit,
          depthOrHeight: depth,
          shape3d: shape3d,
          onChanged: (nextShapes) {
            final m = DomainCalculators.computeEngineeringMetrics(
              nextShapes,
              pixelsPerUnit: ppu,
              depthOrHeight: depth,
              shape3d: shape3d,
            );
            widget.data['sketch'] = {'shapes': nextShapes};
            widget.data['sketch_json'] = jsonEncode({'shapes': nextShapes});
            widget.data['perimeter'] = m.perimeter;
            widget.data['area'] = m.area;
            widget.data['volume'] = m.volume;
            widget.onChanged();
            setState(() {});
          },
        ),
      ],
    );
  }

  Widget _sectionHeader(String title, VoidCallback onAdd) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 6),
      child: Row(
        children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          const Spacer(),
          TextButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.add, size: 18),
            label: Text(widget.i18n.t('add')),
          ),
        ],
      ),
    );
  }

  Widget _rowTwoFields({
    required String val1,
    required String label1,
    required String val2,
    required String label2,
    TextInputType? type2,
    required ValueChanged<String> on1,
    required ValueChanged<String> on2,
    required VoidCallback onDelete,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: TextFormField(
              initialValue: val1,
              decoration: InputDecoration(labelText: label1),
              onChanged: on1,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 2,
            child: TextFormField(
              initialValue: val2,
              keyboardType: type2,
              decoration: InputDecoration(labelText: label2),
              onChanged: on2,
            ),
          ),
          IconButton(icon: const Icon(Icons.remove_circle_outline), onPressed: onDelete),
        ],
      ),
    );
  }
}
