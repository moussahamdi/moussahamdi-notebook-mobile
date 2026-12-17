import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';
import '../../services/notebook_repository.dart';
import 'note_detail_screen.dart';
import 'note_editor_screen.dart';

/// Days elapsed since Saturday (Saturday = 0, Sunday = 1, ..., Friday = 6),
/// matching Desktop `CalendarDialog` (`firstweekday = 5`).
int calendarDaysSinceSaturday(DateTime d) => (d.weekday + 1) % 7;

/// Returns the Saturday (00:00 local) starting the week that contains [d].
DateTime calendarStartOfWeek(DateTime d) {
  final dayOnly = DateTime(d.year, d.month, d.day);
  return DateTime(dayOnly.year, dayOnly.month, dayOnly.day - calendarDaysSinceSaturday(dayOnly));
}

/// Returns all Saturday→Friday days covering the calendar grid of [year]/[month],
/// including leading and trailing days from adjacent months (exact multiple of 7).
List<DateTime> calendarMonthGridDays(int year, int month) {
  final first = DateTime(year, month, 1);
  final leading = calendarDaysSinceSaturday(first);
  final daysInMonth = DateTime(year, month + 1, 0).day;
  final totalCells = ((leading + daysInMonth + 6) ~/ 7) * 7;
  final start = DateTime(year, month, 1 - leading);
  return List<DateTime>.generate(
    totalCells,
    (i) => DateTime(start.year, start.month, start.day + i),
  );
}

/// Returns [numDays] consecutive days (7 for Week, 14 for Two Weeks) starting on
/// the Saturday of [focus]'s week.
List<DateTime> calendarMultiDayGridDays(DateTime focus, int numDays) {
  final start = calendarStartOfWeek(focus);
  return List<DateTime>.generate(
    numDays,
    (i) => DateTime(start.year, start.month, start.day + i),
  );
}

/// Weekday names ordered Saturday → Friday for the given language code.
List<String> calendarWeekdayNames(String lang, {bool compact = false}) {
  switch (lang) {
    case 'ar':
      return compact
          ? const ['سبت', 'أحد', 'إثنين', 'ثلاثاء', 'أربعاء', 'خميس', 'جمعة']
          : const ['السبت', 'الأحد', 'الإثنين', 'الثلاثاء', 'الأربعاء', 'الخميس', 'الجمعة'];
    case 'fr':
      return const ['Sam', 'Dim', 'Lun', 'Mar', 'Mer', 'Jeu', 'Ven'];
    case 'es':
      return const ['Sáb', 'Dom', 'Lun', 'Mar', 'Mié', 'Jue', 'Vie'];
    case 'de':
      return const ['Sa', 'So', 'Mo', 'Di', 'Mi', 'Do', 'Fr'];
    case 'it':
      return const ['Sab', 'Dom', 'Lun', 'Mar', 'Mer', 'Gio', 'Ven'];
    case 'zh':
      return const ['六', '日', '一', '二', '三', '四', '五'];
    case 'ja':
      return const ['土', '日', '月', '火', '水', '木', '金'];
    case 'ru':
      return const ['Сб', 'Вс', 'Пн', 'Вт', 'Ср', 'Чт', 'Пт'];
    case 'tr':
      return const ['Cmt', 'Paz', 'Pzt', 'Sal', 'Çar', 'Per', 'Cum'];
    case 'en':
    default:
      return const ['Sat', 'Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri'];
  }
}

/// Localized month names (index 0 = January .. index 11 = December).
List<String> calendarMonthNames(String lang) {
  switch (lang) {
    case 'ar':
      return const [
        'يناير',
        'فبراير',
        'مارس',
        'أبريل',
        'مايو',
        'يونيو',
        'يوليو',
        'أغسطس',
        'سبتمبر',
        'أكتوبر',
        'نوفمبر',
        'ديسمبر',
      ];
    case 'fr':
      return const [
        'Janvier',
        'Février',
        'Mars',
        'Avril',
        'Mai',
        'Juin',
        'Juillet',
        'Août',
        'Septembre',
        'Octobre',
        'Novembre',
        'Décembre',
      ];
    case 'es':
      return const [
        'Enero',
        'Febrero',
        'Marzo',
        'Abril',
        'Mayo',
        'Junio',
        'Julio',
        'Agosto',
        'Septiembre',
        'Octubre',
        'Noviembre',
        'Diciembre',
      ];
    case 'de':
      return const [
        'Januar',
        'Februar',
        'März',
        'April',
        'Mai',
        'Juni',
        'Juli',
        'August',
        'September',
        'Oktober',
        'November',
        'Dezember',
      ];
    case 'it':
      return const [
        'Gennaio',
        'Febbraio',
        'Marzo',
        'Aprile',
        'Maggio',
        'Giugno',
        'Luglio',
        'Agosto',
        'Settembre',
        'Ottobre',
        'Novembre',
        'Dicembre',
      ];
    case 'zh':
      return const [
        '一月', '二月', '三月', '四月', '五月', '六月',
        '七月', '八月', '九月', '十月', '十一月', '十二月',
      ];
    case 'ja':
      return const [
        '1月', '2月', '3月', '4月', '5月', '6月',
        '7月', '8月', '9月', '10月', '11月', '12月',
      ];
    case 'ru':
      return const [
        'Январь', 'Февраль', 'Март', 'Апрель', 'Май', 'Июнь',
        'Июль', 'Август', 'Сентябрь', 'Октябрь', 'Ноябрь', 'Декабрь',
      ];
    case 'tr':
      return const [
        'Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran',
        'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık',
      ];
    case 'en':
    default:
      return const [
        'January',
        'February',
        'March',
        'April',
        'May',
        'June',
        'July',
        'August',
        'September',
        'October',
        'November',
        'December',
      ];
  }
}

/// 6-View Calendar (Month, Two Weeks, Week, Day, Year, Hours) matching Desktop `CalendarDialog`,
/// with an adaptive smartphone layout (aligned Saturday→Friday weekday grid + live agenda panel)
/// and spacious tablet columns.
class CalendarScreen extends StatefulWidget {
  final AppI18n i18n;
  final int refreshToken;

  const CalendarScreen({
    super.key,
    required this.i18n,
    this.refreshToken = 0,
  });

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  final _repo = NotebookRepository();
  String _view = 'month'; // month | two_weeks | week | day | year | hours
  DateTime _focus = DateTime.now();
  List<Map<String, Object?>> _appointments = [];
  bool _loading = true;
  bool _phoneShowFullPeriod = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant CalendarScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshToken != widget.refreshToken) _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final rows = await _repo.listAppointments();
    if (!mounted) return;
    setState(() {
      _appointments = rows;
      _loading = false;
    });
  }

  DateTime? _parseStart(Map<String, Object?> appt) {
    final s = (appt['start_at'] ?? '').toString();
    return DateTime.tryParse(s)?.toLocal();
  }

  String _formatTime(Map<String, Object?> appt) {
    final dt = _parseStart(appt);
    if (dt == null) return '';
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  String _appointmentTitle(Map<String, Object?> appt) {
    final raw = (appt['note_body'] ?? '').toString().trim();
    if (raw.isEmpty) return widget.i18n.isAr ? 'موعد' : 'Appointment';
    return raw.split('\n').first.trim();
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  List<Map<String, Object?>> _forDay(DateTime d) {
    final items = _appointments.where((a) {
      final dt = _parseStart(a);
      return dt != null && _isSameDay(dt, d);
    }).toList();
    items.sort((a, b) {
      final da = _parseStart(a);
      final db = _parseStart(b);
      if (da == null && db == null) return 0;
      if (da == null) return 1;
      if (db == null) return -1;
      return da.compareTo(db);
    });
    return items;
  }

  String _formatFullDay(DateTime d) {
    final lang = widget.i18n.lang;
    final wd = calendarWeekdayNames(lang)[calendarDaysSinceSaturday(d)];
    final m = calendarMonthNames(lang)[d.month - 1];
    return '$wd، ${d.day} $m ${d.year}';
  }

  String _periodLabel() {
    final lang = widget.i18n.lang;
    final months = calendarMonthNames(lang);

    String fmtShort(DateTime d) => '${d.day} ${months[d.month - 1]}';

    switch (_view) {
      case 'year':
        return '${_focus.year}';
      case 'month':
        return '${months[_focus.month - 1]} ${_focus.year}';
      case 'week':
        final start = calendarStartOfWeek(_focus);
        final end = DateTime(start.year, start.month, start.day + 6);
        final yearSuffix = start.year == end.year ? ' ${end.year}' : ' ${start.year} / ${end.year}';
        return '${fmtShort(start)} – ${fmtShort(end)}$yearSuffix';
      case 'two_weeks':
        final start = calendarStartOfWeek(_focus);
        final end = DateTime(start.year, start.month, start.day + 13);
        final yearSuffix = start.year == end.year ? ' ${end.year}' : ' ${start.year} / ${end.year}';
        return '${fmtShort(start)} – ${fmtShort(end)}$yearSuffix';
      case 'day':
      case 'hours':
      default:
        return _formatFullDay(_focus);
    }
  }

  void _stepDate(int delta) {
    setState(() {
      switch (_view) {
        case 'year':
          _focus = DateTime(_focus.year + delta, _focus.month, 1);
          break;
        case 'month':
          _focus = DateTime(_focus.year, _focus.month + delta, 1);
          break;
        case 'two_weeks':
          _focus = DateTime(_focus.year, _focus.month, _focus.day + 14 * delta);
          break;
        case 'week':
          _focus = DateTime(_focus.year, _focus.month, _focus.day + 7 * delta);
          break;
        default:
          _focus = DateTime(_focus.year, _focus.month, _focus.day + delta);
      }
    });
  }

  Future<void> _openAppointment(Map<String, Object?> ev) async {
    final noteId = (ev['note_id'] as num?)?.toInt();
    if (noteId == null) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => NoteDetailScreen(
          i18n: widget.i18n,
          noteId: noteId,
        ),
      ),
    );
    await _load();
  }

  Future<void> _createAppointment() async {
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _QuickAppointmentEditor(i18n: widget.i18n, initialDate: _focus),
      ),
    );
    if (created == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final i18n = widget.i18n;
    final isPhone = MediaQuery.of(context).size.width < 600;

    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(isPhone ? 6 : 12, isPhone ? 4 : 10, isPhone ? 6 : 12, 4),
            child: Row(
              children: [
                IconButton(
                  visualDensity: isPhone ? VisualDensity.compact : null,
                  onPressed: () => _stepDate(-1),
                  icon: const Icon(Icons.navigate_before),
                  tooltip: i18n.isAr ? 'السابق' : 'Previous',
                ),
                Expanded(
                  child: Text(
                    _periodLabel(),
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          fontSize: isPhone ? 15 : 16,
                        ),
                  ),
                ),
                TextButton(
                  style: isPhone
                      ? TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          minimumSize: const Size(44, 34),
                        )
                      : null,
                  onPressed: () => setState(() => _focus = DateTime.now()),
                  child: Text(i18n.isAr ? 'اليوم' : 'Today'),
                ),
                IconButton(
                  visualDensity: isPhone ? VisualDensity.compact : null,
                  onPressed: () => _stepDate(1),
                  icon: const Icon(Icons.navigate_next),
                  tooltip: i18n.isAr ? 'التالي' : 'Next',
                ),
              ],
            ),
          ),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              children: [
                for (final entry in [
                  ('month', i18n.t('cal_month')),
                  ('two_weeks', i18n.t('cal_two_weeks')),
                  ('week', i18n.t('cal_week')),
                  ('day', i18n.t('cal_day')),
                  ('hours', i18n.t('cal_hours')),
                  ('year', i18n.t('cal_year')),
                ])
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: ChoiceChip(
                      visualDensity: isPhone ? VisualDensity.compact : null,
                      label: Text(entry.$2),
                      selected: _view == entry.$1,
                      onSelected: (_) => setState(() => _view = entry.$1),
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 10),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _buildViewBody(context),
          ),
        ],
      ),
      floatingActionButton: isPhone
          ? FloatingActionButton(
              onPressed: _createAppointment,
              tooltip: i18n.isAr ? 'موعد جديد' : 'New Appointment',
              child: const Icon(Icons.add_alarm),
            )
          : FloatingActionButton.extended(
              onPressed: _createAppointment,
              icon: const Icon(Icons.add_alarm),
              label: Text(i18n.isAr ? 'موعد جديد' : 'New Appointment'),
            ),
    );
  }

  Widget _buildViewBody(BuildContext context) {
    switch (_view) {
      case 'year':
        return _buildYearView(context);
      case 'hours':
        return _buildHoursView(context);
      case 'day':
        return _buildDayList(context, [_focus]);
      case 'week':
        return _buildMultiDayGrid(context, 7);
      case 'two_weeks':
        return _buildMultiDayGrid(context, 14);
      case 'month':
      default:
        return _buildMonthGrid(context);
    }
  }

  /// Sticky 7-column Saturday→Friday weekday header shared by Month, Week, and Two-Weeks views.
  Widget _buildWeekdayHeaderRow(BuildContext context, {required bool compact}) {
    final cs = Theme.of(context).colorScheme;
    final names = calendarWeekdayNames(widget.i18n.lang, compact: compact);
    final todayIdx = calendarDaysSinceSaturday(DateTime.now());
    final gap = compact ? 3.0 : 4.0;

    return Padding(
      padding: EdgeInsets.fromLTRB(compact ? 8 : 10, 2, compact ? 8 : 10, 5),
      child: Row(
        children: [
          for (int i = 0; i < 7; i++) ...[
            if (i > 0) SizedBox(width: gap),
            Expanded(
              child: Container(
                padding: EdgeInsets.symmetric(vertical: compact ? 5 : 7, horizontal: 2),
                decoration: BoxDecoration(
                  color: i == todayIdx
                      ? cs.primaryContainer.withValues(alpha: 0.72)
                      : cs.surfaceContainerHighest.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: i == todayIdx
                        ? cs.primary.withValues(alpha: 0.6)
                        : cs.outline.withValues(alpha: 0.25),
                  ),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    names[i],
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: compact ? 11.5 : 12.5,
                      color: i == todayIdx ? cs.primary : cs.onSurface,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Month view:
  /// - Phone (< 600dp): Compact Saturday→Friday grid on top + live Selected Day Agenda panel below.
  /// - Tablet (>= 600dp): Spacious full-height 7-column calendar cells with appointment previews.
  Widget _buildMonthGrid(BuildContext context) {
    final days = calendarMonthGridDays(_focus.year, _focus.month);
    final numWeeks = days.length ~/ 7;
    final today = DateTime.now();

    return LayoutBuilder(
      builder: (context, constraints) {
        final isPhone = constraints.maxWidth < 600;
        if (isPhone) {
          final cellHeight = numWeeks >= 6 ? 44.0 : 48.0;
          return Column(
            children: [
              _buildWeekdayHeaderRow(context, compact: true),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Column(
                  children: [
                    for (int week = 0; week < numWeeks; week++) ...[
                      if (week > 0) const SizedBox(height: 3),
                      SizedBox(
                        height: cellHeight,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (int col = 0; col < 7; col++) ...[
                              if (col > 0) const SizedBox(width: 3),
                              Expanded(
                                child: _buildPhoneDayTile(
                                  context,
                                  days[week * 7 + col],
                                  today: today,
                                  inCurrentMonth: days[week * 7 + col].month == _focus.month,
                                  showMonthHint: false,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 8),
              const Divider(height: 1),
              Expanded(
                child: _buildPhoneAgendaPanel(context, periodDays: days, allowPeriodToggle: false),
              ),
            ],
          );
        }

        final availHeight = math.max(constraints.maxHeight - 44, 320.0);
        final rowHeight = math.max((availHeight - 16 - (numWeeks - 1) * 4) / numWeeks, 86.0);

        return Column(
          children: [
            _buildWeekdayHeaderRow(context, compact: false),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 88),
                child: Column(
                  children: [
                    for (int week = 0; week < numWeeks; week++) ...[
                      if (week > 0) const SizedBox(height: 4),
                      SizedBox(
                        height: rowHeight,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (int col = 0; col < 7; col++) ...[
                              if (col > 0) const SizedBox(width: 4),
                              Expanded(
                                child: _buildMonthDayCell(
                                  context,
                                  days[week * 7 + col],
                                  today: today,
                                  inCurrentMonth: days[week * 7 + col].month == _focus.month,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// Compact, thumb-friendly phone calendar cell aligned under its Saturday→Friday column.
  Widget _buildPhoneDayTile(
    BuildContext context,
    DateTime d, {
    required DateTime today,
    required bool inCurrentMonth,
    required bool showMonthHint,
  }) {
    final cs = Theme.of(context).colorScheme;
    final evs = _forDay(d);
    final isToday = _isSameDay(d, today);
    final isSelected = _isSameDay(d, _focus);

    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => setState(() => _focus = d),
      child: Container(
        decoration: BoxDecoration(
          color: isSelected
              ? cs.primary
              : isToday
                  ? cs.primaryContainer.withValues(alpha: 0.75)
                  : inCurrentMonth
                      ? cs.surface
                      : cs.surfaceContainerLowest.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            width: isToday || isSelected ? 1.5 : 0.7,
            color: isSelected || isToday
                ? cs.primary
                : cs.outline.withValues(alpha: inCurrentMonth ? 0.3 : 0.16),
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (showMonthHint)
              Text(
                '${d.month}/${d.day}',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: isSelected
                      ? cs.onPrimary
                      : isToday
                          ? cs.primary
                          : cs.onSurface,
                ),
              )
            else
              Text(
                '${d.day}',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: isSelected || isToday ? FontWeight.w800 : FontWeight.w600,
                  color: isSelected
                      ? cs.onPrimary
                      : isToday
                          ? cs.primary
                          : inCurrentMonth
                              ? cs.onSurface
                              : cs.onSurface.withValues(alpha: 0.36),
                ),
              ),
            const SizedBox(height: 2),
            if (evs.isNotEmpty)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (int i = 0; i < math.min(evs.length, 3); i++)
                    Container(
                      width: 5,
                      height: 5,
                      margin: const EdgeInsets.symmetric(horizontal: 1),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isSelected ? cs.onPrimary : cs.primary,
                      ),
                    ),
                  if (evs.length > 3)
                    Text(
                      '+',
                      style: TextStyle(
                        fontSize: 9,
                        height: 0.9,
                        fontWeight: FontWeight.w900,
                        color: isSelected ? cs.onPrimary : cs.primary,
                      ),
                    ),
                ],
              )
            else
              const SizedBox(height: 5),
          ],
        ),
      ),
    );
  }

  /// Live phone agenda list positioned right beneath the Saturday→Friday grid.
  Widget _buildPhoneAgendaPanel(
    BuildContext context, {
    required List<DateTime> periodDays,
    required bool allowPeriodToggle,
  }) {
    final cs = Theme.of(context).colorScheme;
    final i18n = widget.i18n;
    final showPeriod = allowPeriodToggle && _phoneShowFullPeriod;
    final selectedEvents = _forDay(_focus);

    final periodItems = <(DateTime, Map<String, Object?>)>[];
    if (showPeriod) {
      for (final d in periodDays) {
        for (final ev in _forDay(d)) {
          periodItems.add((d, ev));
        }
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  showPeriod
                      ? (i18n.isAr ? 'مواعيد الفترة (${periodItems.length})' : 'Period (${periodItems.length})')
                      : _formatFullDay(_focus),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              if (allowPeriodToggle)
                SegmentedButton<bool>(
                  showSelectedIcon: false,
                  style: ButtonStyle(
                    visualDensity: VisualDensity.compact,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 8)),
                  ),
                  segments: [
                    ButtonSegment<bool>(
                      value: false,
                      label: Text(i18n.isAr ? 'اليوم' : 'Day', style: const TextStyle(fontSize: 11.5)),
                    ),
                    ButtonSegment<bool>(
                      value: true,
                      label: Text(i18n.isAr ? 'الكل' : 'All', style: const TextStyle(fontSize: 11.5)),
                    ),
                  ],
                  selected: {_phoneShowFullPeriod},
                  onSelectionChanged: (s) => setState(() => _phoneShowFullPeriod = s.first),
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: cs.primaryContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${selectedEvents.length} 📅',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: cs.onPrimaryContainer),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: showPeriod
              ? (periodItems.isEmpty
                  ? Center(
                      child: Text(
                        i18n.isAr ? 'لا توجد مواعيد في هذه الفترة' : 'No appointments in this period',
                        style: TextStyle(color: cs.onSurfaceVariant),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(12, 2, 12, 84),
                      itemCount: periodItems.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, idx) {
                        final (day, ev) = periodItems[idx];
                        return _buildAgendaCard(context, ev, dateBadge: _formatFullDay(day));
                      },
                    ))
              : (selectedEvents.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Text(
                          i18n.isAr
                              ? 'لا توجد مواعيد في هذا اليوم — اضغط + لإضافة موعد'
                              : 'No appointments on this day — tap + to add one',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(12, 2, 12, 84),
                      itemCount: selectedEvents.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, idx) => _buildAgendaCard(context, selectedEvents[idx]),
                    )),
        ),
      ],
    );
  }

  Widget _buildAgendaCard(BuildContext context, Map<String, Object?> ev, {String? dateBadge}) {
    final cs = Theme.of(context).colorScheme;
    final time = _formatTime(ev);
    final loc = (ev['location_text'] ?? '').toString().trim();
    final status = (ev['status'] ?? '').toString().trim();

    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _openAppointment(ev),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(
                  color: cs.primaryContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('📅', style: TextStyle(fontSize: 14)),
                    if (time.isNotEmpty)
                      Text(
                        time,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: cs.onPrimaryContainer,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (dateBadge != null)
                      Text(
                        dateBadge,
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: cs.primary),
                      ),
                    Text(
                      _appointmentTitle(ev),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                    ),
                    if (loc.isNotEmpty || status.isNotEmpty)
                      Text(
                        [if (loc.isNotEmpty) '📍 $loc', if (status.isNotEmpty) status].join(' • '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                      ),
                  ],
                ),
              ),
              const Icon(Icons.navigate_next, size: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMonthDayCell(
    BuildContext context,
    DateTime d, {
    required DateTime today,
    required bool inCurrentMonth,
  }) {
    final cs = Theme.of(context).colorScheme;
    final evs = _forDay(d);
    final isToday = _isSameDay(d, today);
    final isSelected = _isSameDay(d, _focus);

    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => setState(() {
        final wasSelected = _isSameDay(_focus, d);
        _focus = d;
        if (evs.isNotEmpty || wasSelected) _view = 'day';
      }),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: !inCurrentMonth
              ? cs.surfaceContainerLowest.withValues(alpha: 0.45)
              : isSelected
                  ? cs.primaryContainer.withValues(alpha: 0.65)
                  : cs.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            width: isToday || isSelected ? 1.5 : 0.8,
            color: isToday
                ? cs.primary
                : isSelected
                    ? cs.primary.withValues(alpha: 0.7)
                    : cs.outline.withValues(alpha: inCurrentMonth ? 0.35 : 0.18),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                  decoration: isToday
                      ? BoxDecoration(
                          color: cs.primary,
                          borderRadius: BorderRadius.circular(10),
                        )
                      : null,
                  child: Text(
                    '${d.day}',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                      color: isToday
                          ? cs.onPrimary
                          : inCurrentMonth
                              ? cs.onSurface
                              : cs.onSurface.withValues(alpha: 0.38),
                    ),
                  ),
                ),
                if (evs.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                    decoration: BoxDecoration(
                      color: cs.primary.withValues(alpha: inCurrentMonth ? 0.16 : 0.08),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '${evs.length}',
                      style: TextStyle(
                        color: cs.primary,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
              ],
            ),
            if (evs.isNotEmpty) ...[
              const SizedBox(height: 3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final ev in evs.take(2))
                      GestureDetector(
                        onTap: () => _openAppointment(ev),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 2),
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: cs.primary.withValues(alpha: inCurrentMonth ? 0.14 : 0.07),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            _appointmentTitle(ev),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: cs.onSurface.withValues(alpha: inCurrentMonth ? 0.92 : 0.45),
                            ),
                          ),
                        ),
                      ),
                    if (evs.length > 2)
                      Text(
                        '+${evs.length - 2}',
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w700,
                          color: cs.primary,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Week (7 days = 1×7) and Two-Weeks (14 days = 2×7) views aligned directly
  /// beneath the Saturday→Friday weekday header bar:
  /// - Phone (< 600dp): 1×7 or 2×7 Saturday→Friday day selector grid on top + full Agenda list below.
  /// - Tablet (>= 600dp): Full 7-column schedule cards matching Desktop `_render_multi_day_grid`.
  Widget _buildMultiDayGrid(BuildContext context, int numDays) {
    final days = calendarMultiDayGridDays(_focus, numDays);
    final numRows = numDays ~/ 7;
    final today = DateTime.now();

    return LayoutBuilder(
      builder: (context, constraints) {
        final isPhone = constraints.maxWidth < 600;
        if (isPhone) {
          final rowHeight = numRows == 1 ? 58.0 : 50.0;
          return Column(
            children: [
              _buildWeekdayHeaderRow(context, compact: true),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Column(
                  children: [
                    for (int row = 0; row < numRows; row++) ...[
                      if (row > 0) const SizedBox(height: 4),
                      SizedBox(
                        height: rowHeight,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (int col = 0; col < 7; col++) ...[
                              if (col > 0) const SizedBox(width: 3),
                              Expanded(
                                child: _buildPhoneDayTile(
                                  context,
                                  days[row * 7 + col],
                                  today: today,
                                  inCurrentMonth: true,
                                  showMonthHint:
                                      (row == 0 && col == 0) || days[row * 7 + col].day == 1,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 8),
              const Divider(height: 1),
              Expanded(
                child: _buildPhoneAgendaPanel(context, periodDays: days, allowPeriodToggle: true),
              ),
            ],
          );
        }

        final availHeight = math.max(constraints.maxHeight - 44, 280.0);
        final minRowHeight = numRows == 1 ? 260.0 : 165.0;
        final rowHeight = math.max(
          (availHeight - 18 - (numRows - 1) * 6) / numRows,
          minRowHeight,
        );

        return Column(
          children: [
            _buildWeekdayHeaderRow(context, compact: false),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(10, 0, 10, 88),
                child: Column(
                  children: [
                    for (int row = 0; row < numRows; row++) ...[
                      if (row > 0) const SizedBox(height: 6),
                      SizedBox(
                        height: rowHeight,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (int col = 0; col < 7; col++) ...[
                              if (col > 0) const SizedBox(width: 4),
                              Expanded(
                                child: _buildMultiDayCell(
                                  context,
                                  days[row * 7 + col],
                                  today: today,
                                  showMonthName:
                                      (row == 0 && col == 0) || days[row * 7 + col].day == 1,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildMultiDayCell(
    BuildContext context,
    DateTime d, {
    required DateTime today,
    required bool showMonthName,
  }) {
    final cs = Theme.of(context).colorScheme;
    final evs = _forDay(d);
    final isToday = _isSameDay(d, today);
    final isSelected = _isSameDay(d, _focus);
    final months = calendarMonthNames(widget.i18n.lang);
    final dateBadge = showMonthName ? '${d.day} ${months[d.month - 1]}' : '${d.day}';

    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => setState(() {
        final wasSelected = _isSameDay(_focus, d);
        _focus = d;
        if (wasSelected) _view = 'day';
      }),
      child: Container(
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: isSelected
              ? cs.primaryContainer.withValues(alpha: 0.48)
              : cs.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            width: isToday || isSelected ? 1.6 : 0.9,
            color: isToday
                ? cs.primary
                : isSelected
                    ? cs.primary.withValues(alpha: 0.7)
                    : cs.outline.withValues(alpha: 0.35),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: isToday
                          ? cs.primary
                          : cs.surfaceContainerHighest.withValues(alpha: 0.8),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      dateBadge,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                        color: isToday ? cs.onPrimary : cs.onSurface,
                      ),
                    ),
                  ),
                ),
                if (evs.isNotEmpty) ...[
                  const SizedBox(width: 3),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                    decoration: BoxDecoration(
                      color: cs.primary,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '${evs.length}',
                      style: TextStyle(
                        color: cs.onPrimary,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 5),
            Expanded(
              child: evs.isEmpty
                  ? Align(
                      alignment: AlignmentDirectional.topStart,
                      child: Text(
                        '—',
                        style: TextStyle(
                          fontSize: 11,
                          color: cs.onSurfaceVariant.withValues(alpha: 0.35),
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: EdgeInsets.zero,
                      itemCount: evs.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 4),
                      itemBuilder: (_, idx) {
                        final ev = evs[idx];
                        final time = _formatTime(ev);
                        return InkWell(
                          borderRadius: BorderRadius.circular(6),
                          onTap: () => _openAppointment(ev),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
                            decoration: BoxDecoration(
                              color: cs.primaryContainer.withValues(alpha: 0.85),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: cs.primary.withValues(alpha: 0.35)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (time.isNotEmpty)
                                  Text(
                                    time,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                      color: cs.primary,
                                    ),
                                  ),
                                Text(
                                  _appointmentTitle(ev),
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: cs.onPrimaryContainer,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDayList(BuildContext context, List<DateTime> days) {
    final weekdays = calendarWeekdayNames(widget.i18n.lang);
    final months = calendarMonthNames(widget.i18n.lang);

    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 90),
      itemCount: days.length,
      itemBuilder: (_, idx) {
        final d = days[idx];
        final evs = _forDay(d);
        final wd = weekdays[calendarDaysSinceSaturday(d)];
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$wd • ${d.day} ${months[d.month - 1]} ${d.year}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                if (evs.isEmpty)
                  Text(
                    widget.i18n.isAr ? 'لا توجد مواعيد' : 'No appointments',
                    style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
                  )
                else
                  for (final ev in evs) ...[
                    _buildAgendaCard(context, ev),
                    const SizedBox(height: 6),
                  ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildHoursView(BuildContext context) {
    final evs = _forDay(_focus);
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 90),
      itemCount: 24,
      itemBuilder: (_, hour) {
        final matching = evs.where((e) => _parseStart(e)?.hour == hour).toList();
        return ListTile(
          dense: true,
          leading: SizedBox(
            width: 52,
            child: Text('${hour.toString().padLeft(2, '0')}:00', style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          title: matching.isEmpty
              ? const Divider()
              : Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final ev in matching)
                      ActionChip(
                        label: Text('📅 ${_appointmentTitle(ev)}'),
                        onPressed: () => _openAppointment(ev),
                      ),
                  ],
                ),
        );
      },
    );
  }

  Widget _buildYearView(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final months = calendarMonthNames(widget.i18n.lang);
    final cols = MediaQuery.of(context).size.width < 420 ? 2 : 3;

    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 90),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: cols,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
        childAspectRatio: cols == 2 ? 1.85 : 1.5,
      ),
      itemCount: 12,
      itemBuilder: (_, idx) {
        final m = idx + 1;
        final cnt = _appointments.where((a) {
          final dt = _parseStart(a);
          return dt != null && dt.year == _focus.year && dt.month == m;
        }).length;
        return Card(
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => setState(() {
              _focus = DateTime(_focus.year, m, 1);
              _view = 'month';
            }),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(months[idx], style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text('${_focus.year} / $m', style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant)),
                  const SizedBox(height: 4),
                  Text('$cnt 📅', style: TextStyle(color: cnt > 0 ? cs.primary : cs.onSurfaceVariant)),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _QuickAppointmentEditor extends StatelessWidget {
  final AppI18n i18n;
  final DateTime initialDate;

  const _QuickAppointmentEditor({required this.i18n, required this.initialDate});

  @override
  Widget build(BuildContext context) {
    final isoStart =
        '${initialDate.year}-${initialDate.month.toString().padLeft(2, '0')}-${initialDate.day.toString().padLeft(2, '0')}T09:00:00';
    return NoteEditorScreen(
      i18n: i18n,
      existing: null,
      initialSectionId: null,
      initialNoteType: 'appointment',
      initialProfileData: {'start_at': isoStart},
    );
  }
}
