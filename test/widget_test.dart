import 'package:flutter_test/flutter_test.dart';

import 'package:moussahamdi_notebook_mobile/core/i18n.dart';
import 'package:moussahamdi_notebook_mobile/core/theme.dart';
import 'package:moussahamdi_notebook_mobile/core/voice_icons.dart';
import 'package:moussahamdi_notebook_mobile/models/notebook_models.dart';
import 'package:moussahamdi_notebook_mobile/services/domain_services.dart';
import 'package:moussahamdi_notebook_mobile/ui/screens/calendar_screen.dart';

void main() {
  test('AppI18n exposes all 13 desktop note types across all 10 languages (+zh, ja, ru, tr)', () {
    expect(AppI18n.noteTypes.length, 13);
    expect(AppI18n.supportedLanguages.length, 10);
    for (final req in const ['ar', 'en', 'fr', 'es', 'de', 'it', 'zh', 'ja', 'ru', 'tr']) {
      expect(AppI18n.supportedLanguages, contains(req));
      expect(AppI18n.languageLabels[req], isNotEmpty);
    }
    for (final lang in AppI18n.supportedLanguages) {
      final i18n = AppI18n(lang);
      expect(i18n.t('voice_tab'), isNotEmpty);
      expect(i18n.t('quick_voice_note'), isNotEmpty);
      expect(i18n.t('usb_sync'), isNotEmpty);
      expect(calendarWeekdayNames(lang).length, 7);
      expect(calendarMonthNames(lang).length, 12);
      expect(DomainCalculators.suggestedTags(lang), isNotEmpty);
      for (final t in AppI18n.noteTypes) {
        expect(AppI18n.noteTypeIcons[t], isNotNull);
        expect(i18n.noteTypeLabel(t), isNotEmpty);
      }
    }
  });

  test('Random voice icons pool is rich, distinct, and avoids recent icons', () {
    expect(voiceNoteIcons.length, greaterThanOrEqualTo(50));
    expect(voiceNoteIcons.toSet().length, voiceNoteIcons.length);
    final first = pickRandomVoiceIcon();
    final second = pickRandomVoiceIcon(avoid: [first]);
    expect(first, isNot(equals(second)));
    expect(fallbackVoiceIcon(42), isNotEmpty);
  });

  test('All 12 theme palettes resolve cleanly', () {
    expect(AppThemePalette.supportedSchemes.length, 6);
    for (final s in AppThemePalette.supportedSchemes) {
      expect(AppThemePalette.resolve(s, false).isDark, isFalse);
      expect(AppThemePalette.resolve(s, true).isDark, isTrue);
    }
  });

  test('UnitService converts feddan, length, and temperature accurately', () {
    expect(UnitService.convert(1, 'feddan', 'm2', category: 'area'), closeTo(4200.833333, 0.01));
    expect(UnitService.convert(100, 'C', 'F', category: 'temperature'), closeTo(212.0, 0.01));
    expect(UnitService.convert(2.5, 'km', 'm', category: 'length'), closeTo(2500.0, 0.01));
  });

  test('DomainCalculators compute meter, bio stats, location area, and engineering 2D/3D', () {
    final meter = DomainCalculators.computeMeterMetrics(
      [
        {'value': 100.0},
        {'value': 145.5},
        {'value': 200.0},
      ],
      2.0,
    );
    expect(meter.totalConsumption, closeTo(100.0, 0.001));
    expect(meter.estimatedCost, closeTo(200.0, 0.01));

    final eng = DomainCalculators.computeEngineeringMetrics(
      [
        {
          'type': 'rect',
          'points': [
            [0.0, 0.0],
            [80.0, 120.0],
          ],
        },
      ],
      pixelsPerUnit: 40.0,
      depthOrHeight: 2.0,
      shape3d: 'prism',
    );
    expect(eng.perimeter, closeTo(10.0, 0.001));
    expect(eng.area, closeTo(6.0, 0.001));
    expect(eng.volume, closeTo(12.0, 0.001));

    final bio = DomainCalculators.computeBioStats([
      {'name': 'Height', 'value': 10.0, 'unit': 'cm'},
      {'name': 'Height', 'value': 20.0, 'unit': 'cm'},
    ]);
    expect(bio.first['mean'], closeTo(15.0, 0.001));

    final water = WeatherService.assessWaterSuitability(ec: 3.5, ph: 7.0);
    expect(water.level, 'danger');
  });

  test('NoteModel parses tags and titleLine cleanly', () {
    const note = NoteModel(
      id: 1,
      syncUuid: 'abc-123',
      body: 'ملاحظة حقلية أولى\nتفاصيل إضافية',
      tags: 'حقل, قياس, عاجل',
      createdAt: '2026-12-16T18:00:00Z',
      updatedAt: '2026-12-16T18:00:00Z',
    );
    expect(note.titleLine, 'ملاحظة حقلية أولى');
    expect(note.tagList, ['حقل', 'قياس', 'عاجل']);
  });

  test('Calendar aligns Month, Week, and Two-Weeks grids on Saturday to Friday', () {
    // 2026-12-19 is Saturday, 2026-12-20 Sunday, 2026-12-17 Thursday, 2026-12-18 Friday
    expect(calendarDaysSinceSaturday(DateTime(2026, 12, 19)), 0);
    expect(calendarDaysSinceSaturday(DateTime(2026, 12, 20)), 1);
    expect(calendarDaysSinceSaturday(DateTime(2026, 12, 17)), 5);
    expect(calendarDaysSinceSaturday(DateTime(2026, 12, 18)), 6);

    final weekDays = calendarMultiDayGridDays(DateTime(2026, 12, 17), 7);
    expect(weekDays.length, 7);
    expect(weekDays.first, DateTime(2026, 12, 12)); // Saturday
    expect(weekDays.last, DateTime(2026, 12, 18)); // Friday

    final twoWeekDays = calendarMultiDayGridDays(DateTime(2026, 12, 17), 14);
    expect(twoWeekDays.length, 14);
    expect(twoWeekDays.first, DateTime(2026, 12, 12)); // Saturday
    expect(twoWeekDays.last, DateTime(2026, 12, 25)); // Friday

    // December 2026 starts on Tuesday (2026-12-01), so leading Sat-Mon = 3 days (Nov 28, 29, 30)
    final dec2026 = calendarMonthGridDays(2026, 12);
    expect(dec2026.length % 7, 0);
    expect(dec2026.length, 35);
    expect(dec2026.first, DateTime(2026, 11, 28)); // Saturday
    expect(dec2026[3], DateTime(2026, 12, 1)); // Tuesday under Tuesday column
    expect(dec2026.last, DateTime(2027, 1, 1)); // Friday

    expect(calendarWeekdayNames('ar').first, 'السبت');
    expect(calendarWeekdayNames('ar').last, 'الجمعة');
  });
}
