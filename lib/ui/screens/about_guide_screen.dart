import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/i18n.dart';

/// About, Program Info & Built-in User Guide screen for MOUSSAHAMDI Notebook Mobile 1.0.0.
/// Prominently credits the author Moussa Hamdi and official website https://www.moussahamdi.com
/// across About, Program Information, and the User Guide.
class AboutGuideScreen extends StatelessWidget {
  final AppI18n i18n;

  const AboutGuideScreen({super.key, required this.i18n});

  static const String appVersion = '1.0.0';
  static const String authorName = 'Moussa Hamdi';
  static const String websiteUrl = 'https://www.moussahamdi.com';
  static const String websiteDisplay = 'www.moussahamdi.com';

  void _copyWebsite(BuildContext context) {
    Clipboard.setData(const ClipboardData(text: websiteUrl));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          i18n.isAr
              ? 'تم نسخ رابط الموقع الشخصي: $websiteUrl'
              : 'Website link copied: $websiteUrl',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final isAr = i18n.isAr;

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text(i18n.t('about_and_guide')),
          bottom: TabBar(
            tabs: [
              Tab(
                icon: const Icon(Icons.info_outline),
                text: i18n.t('about_tab'),
              ),
              Tab(
                icon: const Icon(Icons.menu_book_outlined),
                text: i18n.t('user_guide_tab'),
              ),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            // Tab 1: About & Program Information
            ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  color: cs.primaryContainer.withValues(alpha: 0.55),
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(18),
                          child: Image.asset('assets/images/icon.png', width: 72, height: 72),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'MOUSSAHAMDI Notebook Mobile',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 4),
                        Chip(
                          label: Text(
                            isAr
                                ? 'الإصدار $appVersion — مجاني ومفتوح المصدر (MIT)'
                                : 'Version $appVersion — Free & Open Source (MIT)',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          isAr
                              ? 'هدية مجانية ومفتوحة المصدر للعالم من موسى حمدي — بدون إعلانات، بدون اشتراكات، بدون إنترنت.'
                              : 'A 100% Free & Open-Source gift to the world by Moussa Hamdi — zero ads, zero subscriptions, offline-first.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // Prominent Official Personal Website Card
                Card(
                  elevation: 2,
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: cs.primary,
                      foregroundColor: cs.onPrimary,
                      child: const Icon(Icons.language),
                    ),
                    title: Text(
                      isAr ? 'الموقع الشخصي الرسمي للمطوّر' : 'Official Personal Website',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: const Text(
                      websiteUrl,
                      textDirection: TextDirection.ltr,
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                    trailing: IconButton(
                      tooltip: isAr ? 'نسخ الرابط' : 'Copy URL',
                      onPressed: () => _copyWebsite(context),
                      icon: const Icon(Icons.copy),
                    ),
                    onTap: () => _copyWebsite(context),
                  ),
                ),
                const SizedBox(height: 12),

                // Detailed Program Information Card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          isAr ? 'معلومات عن البرنامج' : 'Program Information',
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const Divider(height: 18),
                        _InfoRow(
                          icon: '👤',
                          label: isAr ? 'المؤلف والمطوّر:' : 'Author:',
                          value: authorName,
                        ),
                        _InfoRow(
                          icon: '🌐',
                          label: isAr ? 'الموقع الرسمي:' : 'Website:',
                          value: websiteDisplay,
                        ),
                        _InfoRow(
                          icon: '🏷️',
                          label: isAr ? 'الإصدار والترخيص:' : 'Version & License:',
                          value: '$appVersion • MIT License (Free & Open Source)',
                        ),
                        _InfoRow(
                          icon: '🌍',
                          label: isAr ? 'اللغات المدعومة:' : 'Languages:',
                          value: isAr
                              ? '10 لغات (العربية، الإنجليزية، الفرنسية، الإسبانية، الألمانية، الإيطالية، الصينية، اليابانية، الروسية، التركية)'
                              : '10 languages (Arabic RTL, English, French, Spanish, German, Italian, Chinese, Japanese, Russian, Turkish)',
                        ),
                        _InfoRow(
                          icon: '🎙️',
                          label: isAr ? 'الملاحظات الصوتية:' : 'Voice-First:',
                          value: isAr
                              ? 'خيار أول بزر تسجيل ضخم + 56 أيقونة مرئية عشوائية لسهولة الوصول لغير القارئين'
                              : 'First landing screen + 56 distinctive random picture icons for non-readers',
                        ),
                        _InfoRow(
                          icon: '📡',
                          label: isAr ? 'التبادل والمزامنة:' : 'Exchange & Sync:',
                          value: isAr
                              ? 'لاسلكياً عبر Wi-Fi / Hotspot (جوال ⇄ جوال ⇄ كمبيوتر) + كابل USB ومجلد مشترك بدون إنترنت'
                              : 'Offline Wi-Fi/Hotspot wireless exchange (Phone ⇄ Phone ⇄ PC) + USB cable & folder sync',
                        ),
                        _InfoRow(
                          icon: '📚',
                          label: isAr ? 'أنواع الملاحظات:' : 'Note Types:',
                          value: isAr
                              ? '13 نوعاً متخصصاً مع تقويم بـ 6 طرق عرض وراديو صوتي ومحول عملات ووحدات وكروكي هندسي 2D/3D'
                              : '13 specialized note types, 6-view calendar, voice radio, currency/unit converters & 2D/3D sketch',
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),

            // Tab 2: Built-in User Guide
            ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _GuideStepCard(
                  icon: '🎙️',
                  title: isAr
                      ? '1. الملاحظات الصوتية كأول خيار (مناسبة لغير القارئين)'
                      : '1. Voice Notes First (Accessible for Non-Readers)',
                  body: isAr
                      ? '• يفتح التطبيق مباشرة على شاشة الصوتيات.\n'
                          '• اضغط الزر الكبير للتسجيل مباشرة دون أي كتابة، واضغط مرة أخرى للإيقاف والحفظ فوراً.\n'
                          '• يحصل كل تسجيل تلقائياً على أيقونة مرئية كبيرة ومميزة عشوائياً (مثل 🚜 🌻 🔑 🐑 ☀️ 💧) لتتعرّف على ملاحظتك من الصورة فوراً؛ اضغط على الأيقونة للاستماع أو على النرد (🎲) لتغييرها.'
                      : '• The app opens directly on the Voice Notes screen.\n'
                          '• Tap the big microphone button to record with zero typing, then tap again to stop and save instantly.\n'
                          '• Each voice note automatically receives a large distinct picture icon (e.g. 🚜 🌻 🔑 🐑 ☀️ 💧). Tap any icon card to play, or tap 🎲 to pick another icon.',
                ),
                _GuideStepCard(
                  icon: '📡',
                  title: isAr
                      ? '2. إرسال واستقبال الملاحظات لاسلكياً (جوال ⇄ جوال ⇄ كمبيوتر)'
                      : '2. Wireless Note Exchange & Sync (Phone ⇄ Phone ⇄ PC)',
                  body: isAr
                      ? '• اربط الجهازين على نفس شبكة Wi-Fi أو نقطة اتصال الهاتف (Hotspot) بدون إنترنت.\n'
                          '• في الجهاز المستقبِل: افتح تبويب «مزامنة ولاسلكي» واضغط «تشغيل الاستقبال اللاسلكي».\n'
                          '• في الجهاز المُرسِل: اضغط زر (📡) على أي ملاحظة صوتية أو نصية — أو افتح تبويب «مزامنة ولاسلكي» لإرسال عدة ملاحظات أو عمل مزامنة شاملة بالاتجاهين.'
                      : '• Connect both devices to the same Wi-Fi or a phone Hotspot (no internet needed).\n'
                          '• On the receiving device: open "Sync & Wi-Fi" and tap "Start Wireless Receiver".\n'
                          '• On the sending device: tap 📡 on any voice card or note — or use "Sync & Wi-Fi" to send multiple notes or run a full two-way wireless sync.',
                ),
                _GuideStepCard(
                  icon: '📚',
                  title: isAr
                      ? '3. الملاحظات الـ 13 والأقسام والتقويم والأدوات'
                      : '3. 13 Note Types, Sections, Calendar & Tools',
                  body: isAr
                      ? '• أنشئ ملاحظات بسيطة أو مركّبة (جهات اتصال، خرائط ومواقع، روابط، اقتباسات، إجراءات، مواعيد، عدادات، منتجات، مقارنات، بيئة وطقس، تجارب حيوية، وكروكي هندسي 2D/3D).\n'
                          '• رتّب ملاحظاتك في أقسام ومفضلة وتابع مواعيدك في التقويم بـ 6 طرق عرض.'
                      : '• Create Simple or specialized notes (Contacts, Maps, Bookmarks, Citations, Procedures, Appointments, Meters, Products, Comparisons, Environment, Bio Trials & 2D/3D Engineering Sketches).\n'
                          '• Organize using Sections, Favorites, 6-view Calendar, Voice Radio, Currency & Unit Converters.',
                ),
                _GuideStepCard(
                  icon: '🌍',
                  title: isAr ? '4. تغيير اللغة (10 لغات) والمظهر (12 سمة)' : '4. 10 Languages & 12 Themes',
                  body: isAr
                      ? '• اضغط أيقونة الترجمة في الشريط العلوي للتبديل فوراً بين 10 لغات عالمية.\n'
                          '• افتح «الأدوات» لاختيار أحد المظاهر الـ 12 أو تبديل الوضع الليلي.'
                      : '• Tap the translate icon in the top bar to switch instantly across 10 languages.\n'
                          '• Open Tools to choose from 12 WCAG themes or toggle Dark Mode.',
                ),
                Card(
                  color: cs.secondaryContainer.withValues(alpha: 0.65),
                  child: ListTile(
                    leading: const Text('🌐', style: TextStyle(fontSize: 28)),
                    title: Text(
                      isAr ? 'الموقع الشخصي الرسمي والدعم والتحديثات' : 'Official Personal Website & Updates',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    subtitle: Text(
                      isAr
                          ? 'للحصول على أحدث إصدارات الموبايل وسطح المكتب والأدلة الشاملة:\n$websiteUrl'
                          : 'Download the latest Desktop & Mobile open-source releases and guides:\n$websiteUrl',
                    ),
                    trailing: const Icon(Icons.copy),
                    onTap: () => _copyWebsite(context),
                  ),
                ),
                const SizedBox(height: 20),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String icon;
  final String label;
  final String value;

  const _InfoRow({required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(icon, style: const TextStyle(fontSize: 18)),
          const SizedBox(width: 8),
          Expanded(
            child: RichText(
              text: TextSpan(
                style: Theme.of(context).textTheme.bodyMedium,
                children: [
                  TextSpan(text: '$label ', style: const TextStyle(fontWeight: FontWeight.w700)),
                  TextSpan(text: value),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _GuideStepCard extends StatelessWidget {
  final String icon;
  final String title;
  final String body;

  const _GuideStepCard({required this.icon, required this.title, required this.body});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(icon, style: const TextStyle(fontSize: 24)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(body, style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.5)),
          ],
        ),
      ),
    );
  }
}
