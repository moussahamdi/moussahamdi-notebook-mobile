import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import 'package:moussahamdi_notebook_mobile/core/i18n.dart';
import 'package:moussahamdi_notebook_mobile/core/theme.dart';
import 'package:moussahamdi_notebook_mobile/core/voice_icons.dart';
import 'package:moussahamdi_notebook_mobile/models/notebook_models.dart';
import 'package:moussahamdi_notebook_mobile/services/document_scanner_service.dart';
import 'package:moussahamdi_notebook_mobile/services/domain_services.dart';
import 'package:moussahamdi_notebook_mobile/services/reel_rules.dart';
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

  test('Exactly 4 theme palettes (white, warm red, antique brown, black) resolve cleanly', () {
    expect(AppThemePalette.supportedSchemes, ['white', 'red', 'brown', 'black']);
    expect(AppThemePalette.resolve('white').isDark, isFalse);
    expect(AppThemePalette.resolve('red').isDark, isFalse);
    expect(AppThemePalette.resolve('brown').isDark, isFalse);
    expect(AppThemePalette.resolve('black').isDark, isTrue);
    for (final s in AppThemePalette.supportedSchemes) {
      for (final lang in AppI18n.supportedLanguages) {
        expect(AppThemePalette.labelFor(s, lang), isNotEmpty);
      }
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

  test('All 5 super-app navigation tab labels exist across all 10 languages', () {
    for (final lang in AppI18n.supportedLanguages) {
      final i18n = AppI18n(lang);
      for (final key in const [
        'reels_tab',
        'album_tab',
        'written_notes_tab',
        'radio_tab',
        'tools_options_tab',
      ]) {
        final label = i18n.t(key);
        expect(label, isNotEmpty);
        expect(label, isNot(equals(key)));
      }
    }
  });

  test('ReelRules enforce 8s duration, max 1 like/day cumulative, and max 5 counted views/day', () {
    // 8-second reel clamp
    expect(ReelRules.maxReelDurationSeconds, 8);
    expect(ReelRules.clampReelDurationMs(15000), 8000);
    expect(ReelRules.clampReelDurationMs(5500), 5500);
    expect(ReelRules.clampReelDurationMs(0), 8000);

    // Daily Like rule: max 1 like per day, but allowed again on subsequent days
    final likedDates = <String>{};
    int totalLikes = 0;

    final day1First = ReelRules.evaluateDailyLike(
      likedDates: likedDates,
      dateKey: '2026-12-18',
      currentTotalLikes: totalLikes,
    );
    expect(day1First.allowed, isTrue);
    expect(day1First.newTotalLikes, 1);
    likedDates.add('2026-12-18');
    totalLikes = day1First.newTotalLikes;

    // Second like on same day must be blocked
    final day1Second = ReelRules.evaluateDailyLike(
      likedDates: likedDates,
      dateKey: '2026-12-18',
      currentTotalLikes: totalLikes,
    );
    expect(day1Second.allowed, isFalse);
    expect(day1Second.newTotalLikes, 1);

    // Next day: allowed again, total likes increments to 2
    final day2First = ReelRules.evaluateDailyLike(
      likedDates: likedDates,
      dateKey: '2026-12-19',
      currentTotalLikes: totalLikes,
    );
    expect(day2First.allowed, isTrue);
    expect(day2First.newTotalLikes, 2);

    // Daily View rule: first 5 views counted, 6th+ not counted on same day
    int dailyViews = 0;
    int totalViews = 0;
    for (int i = 1; i <= 5; i++) {
      final res = ReelRules.evaluateDailyView(
        currentDailyCount: dailyViews,
        currentTotalViews: totalViews,
      );
      expect(res.counted, isTrue);
      expect(res.newDailyCount, i);
      expect(res.newTotalViews, i);
      dailyViews = res.newDailyCount;
      totalViews = res.newTotalViews;
    }
    for (int extra = 0; extra < 3; extra++) {
      final res = ReelRules.evaluateDailyView(
        currentDailyCount: dailyViews,
        currentTotalViews: totalViews,
      );
      expect(res.counted, isFalse);
      expect(res.newDailyCount, 5);
      expect(res.newTotalViews, 5);
    }
  });

  test('VisualProperty and AudioMarkerModel serialize and format cleanly', () {
    const props = [
      VisualProperty(key: 'لون الزهرة', value: 'أحمر'),
      VisualProperty(key: 'لون السجادة', value: 'أزرق'),
      VisualProperty(key: 'لون الحائط', value: 'أبيض'),
    ];
    final encoded = VisualProperty.encodeList(props);
    final decoded = VisualProperty.parseList(encoded);
    expect(decoded.length, 3);
    expect(decoded.first.key, 'لون الزهرة');
    expect(decoded.first.value, 'أحمر');
    expect(VisualProperty.toSearchableText(decoded), contains('لون السجادة: أزرق'));

    const marker = AudioMarkerModel(
      id: 1,
      syncUuid: 'u1',
      audioId: 10,
      positionMs: 85000,
      comment: 'ملاحظة مهمة عند هذه الثانية',
      createdAt: '2026-12-18T10:00:00Z',
      updatedAt: '2026-12-18T10:00:00Z',
    );
    expect(marker.positionSeconds, 85);
    expect(marker.formattedTimestamp, '01:25');
  });

  test('DocumentScannerService enhances, rotates, crops, and binarizes offline', () {
    // Generate synthetic 120x80 document image with dark text lines on light paper
    final src = img.Image(width: 120, height: 80);
    img.fill(src, color: img.ColorRgb8(235, 232, 220));
    img.fillRect(src, x1: 20, y1: 30, x2: 100, y2: 36, color: img.ColorRgb8(30, 30, 45));
    final rawJpg = Uint8List.fromList(img.encodeJpg(src));

    for (final mode in DocumentFilterMode.values) {
      final outBytes = DocumentScannerService.processSync(
        DocumentScanParams(
          bytes: rawJpg,
          mode: mode,
          rotationQuarterTurns: 1,
          cropLeft: 0.1,
          cropRight: 0.1,
        ),
      );
      final decoded = img.decodeImage(outBytes);
      expect(decoded, isNotNull);
      // After 90° rotation of 120x80 => 80x120, then 20% horizontal crop => 64x120
      expect(decoded!.width, closeTo(64, 2));
      expect(decoded.height, 120);
    }
  });
}
