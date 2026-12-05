part of 'main.dart';

class _SettingSearchResult {
  const _SettingSearchResult(
    this.id,
    this.title, {
    this.kind,
    this.reminderGroup,
  });

  final String id, title;
  final SettingKind? kind;
  final String? reminderGroup;
}

class _DailyAdhkarSearchResult {
  const _DailyAdhkarSearchResult(this.group, this.title);

  final String group, title;
}

const _settingOptions = <SettingKind, List<String>>{
  SettingKind.account: [
    'تسجيل الدخول',
    'إنشاء حساب جديد',
    'الملف الشخصي',
    'الصورة الشخصية',
    'تغيير كلمة المرور',
    'نسيت كلمة المرور؟',
    'حفظ البيانات والمزامنة',
    'النسخ الاحتياطي',
    'استعادة البيانات',
    'حذف الحساب',
  ],
  SettingKind.appearance: [
    'وضع التطبيق',
    'المظهر حسب الوقت',
    'المظهر الداكن',
    'لون التطبيق',
    'خط التطبيق',
    'حجم الخط',
    'بداية النهار',
    'بداية الليل',
  ],
  SettingKind.quran: [
    'إعدادات القراءة',
    'طريقة العرض',
    'نص متصل',
    'آية بآية',
    'صفحات المصحف',
    'اتجاه تقليب الصفحات',
    'خط المصحف',
    'عرض التجويد',
    'عرض التفسير',
    'القارئ',
    'التلاوة الصوتية',
    'الترجمة',
    'إبقاء الشاشة قيد التشغيل',
  ],
  SettingKind.prayer: [
    'موقع الصلاة',
    'اختيار المدينة',
    'طريقة حساب المواقيت',
    'المذهب',
    'صوت الأذان',
    'مستوى صوت الأذان',
    'تنبيه قبل الأذان',
    'إيقاف الأذان عند قلب الهاتف',
    'أذكار ما بعد الصلاة',
  ],
  SettingKind.reminders: [
    'تفعيل التذكيرات',
    'صوت التذكيرات',
    'تذكيرات الأذكار',
    'تذكير الختمة',
  ],
  SettingKind.notifications: [
    'تفعيل الأذكار المتكررة',
    'محتوى التنبيهات',
    'تكرار ظهور الذكر',
    'مكان التنبيه',
    'عرض الأذكار بالترتيب',
    'مظهر الذكر العائم',
    'الصوت والتفاعل',
    'السماح بالظهور فوق التطبيقات',
    'إعدادات البطارية',
  ],
  SettingKind.hijri: [
    'تصحيح التاريخ الهجري',
    'عرض التاريخ الهجري',
    'إعادة القيمة الافتراضية',
  ],
  SettingKind.storage: [
    'إدارة التلاوات الصوتية',
    'المحتوى الديني المحلي',
    'تنزيلات قيد الانتظار',
    'حذف ما تم تحميله',
  ],
  SettingKind.privacy: [
    'طلب إذن الإشعارات',
    'إذن الموقع',
    'إعدادات البطارية',
    'الظهور فوق التطبيقات',
  ],
  SettingKind.about: [
    'عن جمعية حق',
    'الشروط والأحكام',
    'سياسة الخصوصية',
    'الأسئلة الشائعة',
    'التواصل مع الدعم',
    'إرسال ملاحظة',
  ],
};

class _HomeSearchPage extends StatefulWidget {
  const _HomeSearchPage({
    required this.quran,
    required this.religious,
    this.initialQuery = '',
  });
  final String initialQuery;
  final QuranController quran;
  final ReligiousController religious;
  @override
  State<_HomeSearchPage> createState() => _HomeSearchPageState();
}

class _HomeSearchPageState extends State<_HomeSearchPage> {
  late String query;
  late TextEditingController text;
  @override
  void initState() {
    super.initState();
    query = widget.initialQuery;
    text = TextEditingController(text: query);
    widget.quran.addListener(_refresh);
    widget.religious.addListener(_refresh);
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.quran.removeListener(_refresh);
    widget.religious.removeListener(_refresh);
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    String normalized(String text) => normalizeQuranSearch(text).toLowerCase();
    final needle = normalized(query);
    final words = needle.split(' ');
    bool matches(Iterable<String> labels) {
      final searchable = normalized(labels.join(' '));
      return words.every(searchable.contains);
    }

    final settings = <_SettingSearchResult>[];
    if (needle.isNotEmpty) {
      final language = context.tr('language.title', fallback: 'لغة التطبيق');
      if (matches(['لغة التطبيق', language, 'language'])) {
        settings.add(_SettingSearchResult('language', language));
      }
      for (final kind in SettingKind.values) {
        final sectionTitle = context.settingsLabel(kind.title);
        final sectionLabels = [
          kind.title,
          sectionTitle,
          kind.subtitle,
          context.settingsLabel(kind.subtitle),
        ];
        if (matches(sectionLabels)) {
          settings.add(
            _SettingSearchResult(kind.name, sectionTitle, kind: kind),
          );
        }
        final options = _settingOptions[kind] ?? const [];
        for (final (index, option) in options.indexed) {
          final localized = switch (kind) {
            SettingKind.account => context.accountLabel(option),
            SettingKind.quran ||
            SettingKind.storage => context.quranLabel(option),
            SettingKind.prayer => context.prayerLabel(option),
            _ => context.settingsLabel(option),
          };
          if (matches([option, localized])) {
            settings.add(
              _SettingSearchResult(
                '${kind.name}-$index',
                localized,
                kind: kind,
              ),
            );
          }
        }
      }
      for (final entry in {
        ...dailyReminderLabels,
        ...readingReminderLabels,
      }.entries) {
        final name = context.settingsLabel(entry.value);
        final time = context.tr('settings.reminderTime', args: {'name': name});
        if (matches([entry.value, name, time, 'موعد توقيت وقت تذكير تنبيه'])) {
          settings.add(
            _SettingSearchResult(
              'reminder-${entry.key}',
              time,
              kind: SettingKind.reminders,
              reminderGroup: entry.key,
            ),
          );
        }
        if (defaultTargetPlatform == TargetPlatform.android &&
            dailyReminderLabels.containsKey(entry.key)) {
          for (final (id, key, label) in [
            ('sound', 'settings.dhikrSound.for', 'صوت'),
            ('reading', 'settings.dhikrReading.for', 'القراءة الصوتية'),
          ]) {
            final title = context.tr(key, args: {'name': name});
            if (matches(['$label ${entry.value}', title]) &&
                !matches([entry.value, name])) {
              settings.add(
                _SettingSearchResult(
                  'reminder-$id-${entry.key}',
                  title,
                  kind: SettingKind.reminders,
                  reminderGroup: entry.key,
                ),
              );
            }
          }
        }
      }
    }
    final dailyAdhkar = [
      if (needle.isNotEmpty)
        for (final entry in {
          ...dailyReminderLabels,
          'after-prayer': 'أذكار ما بعد الصلاة',
        }.entries)
          if (matches([entry.value, context.adhkarLabel(entry.value)]))
            _DailyAdhkarSearchResult(
              entry.key,
              context.adhkarLabel(entry.value),
            ),
    ];
    final settingsIds = {for (final result in settings) result.id};
    final features = AppFeature.values.where((feature) {
      if (feature == AppFeature.appearance &&
              settingsIds.contains('appearance') ||
          feature == AppFeature.smartReminders &&
              settingsIds.contains('notifications')) {
        return false;
      }
      return matches([feature.title, feature.localizedTitle(context)]);
    });
    final featureCategories = {for (final f in features) f.category};
    final categories = [
      if (needle.isNotEmpty)
        for (final category
            in widget.religious.catalog?.categories ?? <ReligiousCategory>[])
          if (!featureCategories.contains(category.id) &&
              matches([category.title, context.religiousLabel(category.title)]))
            category,
    ];
    final verses = needle.isEmpty
        ? <QuranVerse>[]
        : (widget.quran.repository?.search(query).take(20).toList() ??
              <QuranVerse>[]);
    final items = needle.isEmpty
        ? <ReligiousItem>[]
        : (widget.religious.catalog?.search(query: query).take(20).toList() ??
              <ReligiousItem>[]);
    final articles = needle.isEmpty
        ? const <HomeArticle>[]
        : widget.religious.articles
              .where(
                (article) => matches([
                  article.title,
                  article.summary,
                  article.category,
                  article.author,
                  article.body,
                ]),
              )
              .take(20)
              .toList();
    final surahs = needle.isEmpty
        ? <QuranSurah>[]
        : (widget.quran.repository?.surahs
                  .where((s) => matches([s.name, s.localizedName(context)]))
                  .toList() ??
              <QuranSurah>[]);
    return Directionality(
      textDirection: Directionality.of(context),
      child: Scaffold(
        backgroundColor: AppPalette.of(context).background,
        appBar: AppBar(title: Text(context.homeLabel('البحث في حق'))),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                key: const ValueKey('haq-global-search'),
                controller: text,
                textDirection: contentTextDirection(query),
                autofocus: true,
                decoration: InputDecoration(
                  hintText: context.homeLabel('ابحث عن خدمة أو آية أو محتوى…'),
                  prefixIcon: Icon(Icons.search),
                ),
                onChanged: (v) => setState(() => query = v),
              ),
            ),
            Expanded(
              child: ListView(
                children: [
                  if (settings.isNotEmpty)
                    ListTile(
                      title: Text(context.settingsLabel('إعدادات التطبيق')),
                    ),
                  for (final result in settings)
                    ListTile(
                      key: ValueKey('search-setting-${result.id}'),
                      leading: Icon(result.kind?.icon ?? Icons.language),
                      title: Text(result.title),
                      subtitle: switch (result.kind) {
                        final kind? when result.id != kind.name => Text(
                          context.settingsLabel(kind.title),
                        ),
                        _ => null,
                      },
                      onTap: () => Navigator.pop(context, result),
                    ),
                  if (features.isNotEmpty)
                    ListTile(title: Text(context.homeLabel('خدمات حق'))),
                  for (final f in features)
                    ListTile(
                      key: ValueKey('search-feature-${f.name}'),
                      leading: Icon(f.icon),
                      title: Text(f.localizedTitle(context)),
                      onTap: () => Navigator.pop(context, f),
                    ),
                  for (final group in dailyAdhkar)
                    ListTile(
                      key: ValueKey('search-adhkar-${group.group}'),
                      leading: const Icon(Icons.spa_outlined),
                      title: Text(group.title),
                      onTap: () => Navigator.pop(context, group),
                    ),
                  for (final surah in surahs)
                    ListTile(
                      title: Text(surah.localizedTitle(context)),
                      onTap: () => Navigator.pop(
                        context,
                        widget.quran.repository!.byKey['${surah.id}:1'],
                      ),
                    ),
                  if (verses.isNotEmpty)
                    ListTile(title: Text(context.homeLabel('القرآن الكريم'))),
                  for (final v in verses)
                    ListTile(
                      title: Text(
                        v.text,
                        textDirection: TextDirection.rtl,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        quranVerseTitle(
                          context,
                          widget.quran.repository!.surah(v.surah),
                          v.ayah,
                        ),
                      ),
                      onTap: () => Navigator.pop(context, v),
                    ),
                  if (categories.isNotEmpty || items.isNotEmpty)
                    ListTile(title: Text(context.homeLabel('المحتوى الديني'))),
                  for (final category in categories)
                    ListTile(
                      leading: const Icon(Icons.menu_book_outlined),
                      title: Text(context.religiousLabel(category.title)),
                      onTap: () => Navigator.pop(context, category),
                    ),
                  for (final item in items)
                    ListTile(
                      title: Text(
                        item.title,
                        textDirection: contentTextDirection(item.title),
                      ),
                      subtitle: Text(
                        item.text,
                        textDirection: contentTextDirection(item.text),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      onTap: () => Navigator.pop(context, item),
                    ),
                  if (articles.isNotEmpty)
                    ListTile(title: Text(context.homeLabel('مقالات ومعلومات'))),
                  for (final article in articles)
                    ListTile(
                      leading: const Icon(Icons.article_outlined),
                      title: Text(article.title),
                      subtitle: Text(article.category),
                      onTap: () => Navigator.pop(context, article),
                    ),
                  if (features.isEmpty &&
                      settings.isEmpty &&
                      dailyAdhkar.isEmpty &&
                      categories.isEmpty &&
                      articles.isEmpty &&
                      verses.isEmpty &&
                      items.isEmpty &&
                      surahs.isEmpty)
                    Padding(
                      padding: EdgeInsets.all(30),
                      child: Text(
                        context.homeLabel('لا توجد نتائج تطابق بحثك'),
                        textAlign: TextAlign.center,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Home topics display the bundled Quran text and link to its sourced tafsir.
