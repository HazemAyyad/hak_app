part of 'main.dart';

class _SettingSearchResult {
  const _SettingSearchResult(
    this.id,
    this.title, {
    this.kind,
    this.reminderGroup,
    this.adhkarDisplay = false,
  });

  final String id, title;
  final SettingKind? kind;
  final String? reminderGroup;
  final bool adhkarDisplay;
}

class _AdhkarSearchResult {
  const _AdhkarSearchResult(this.group, this.title);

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
    'إعدادات الأذان',
    'صوت الأذان',
    'تفعيل تنبيهات الصلاة',
    'شاشة الأذان الكاملة',
    'الإشعار الدائم للصلاة',
    'إظهار العدّ التنازلي',
    'أصوات التذكير قبل الصلاة',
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
  }

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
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
              hintText: context.tr(
                'search.appHint',
                fallback: 'ابحث في التطبيق…',
              ),
              prefixIcon: const Icon(Icons.search),
            ),
            onChanged: (value) => setState(() => query = value),
          ),
        ),
        Expanded(
          child: CustomScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              _AppSearchResults(
                query: query,
                quran: widget.quran,
                religious: widget.religious,
                onSelected: (result) => Navigator.pop(context, result),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _AppSearchResults extends StatefulWidget {
  const _AppSearchResults({
    required this.query,
    required this.quran,
    required this.religious,
    required this.onSelected,
    this.directoryFeatures,
  });

  final String query;
  final QuranController quran;
  final ReligiousController religious;
  final ValueChanged<Object> onSelected;
  final List<AppFeature>? directoryFeatures;

  @override
  State<_AppSearchResults> createState() => _AppSearchResultsState();
}

class _AppSearchResultsState extends State<_AppSearchResults> {
  QuranRepository? _adhkarQuran;
  Future<AdhkarRepository>? _bundledAdhkar;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([widget.quran, widget.religious]),
    builder: (context, _) {
      final provided =
          widget.religious.initialAdhkarCatalog ??
          widget.religious.managedContent?.adhkar;
      final repository = widget.quran.repository;
      if (provided != null ||
          repository == null ||
          widget.query.trim().isEmpty) {
        return SliverList.list(children: _results(context, provided));
      }
      if (!identical(repository, _adhkarQuran)) {
        _adhkarQuran = repository;
        _bundledAdhkar = AdhkarRepository.load(repository);
      }
      return FutureBuilder<AdhkarRepository>(
        future: _bundledAdhkar,
        builder: (context, snapshot) =>
            SliverList.list(children: _results(context, snapshot.data)),
      );
    },
  );

  List<Widget> _results(BuildContext context, AdhkarRepository? adhkar) {
    final query = widget.query;
    final quran = widget.quran;
    final religious = widget.religious;
    final onSelected = widget.onSelected;
    final directoryFeatures = widget.directoryFeatures;
    String normalized(String text) => normalizeQuranSearch(text).toLowerCase();
    final needle = normalized(query);
    if (needle.isEmpty) return const [];
    final words = needle.split(' ');
    bool matches(Iterable<String> labels) {
      final searchable = normalized(labels.join(' '));
      return words.every(
        (word) =>
            searchable.contains(word) ||
            (word.startsWith('ال') &&
                word.length > 4 &&
                searchable.contains(word.substring(2))),
      );
    }

    final settings = <_SettingSearchResult>[];
    final language = context.tr('language.title', fallback: 'لغة التطبيق');
    if (matches(['لغة التطبيق', language, 'language'])) {
      settings.add(_SettingSearchResult('language', language));
    }
    final adhkarTitle = context.tr(
      'requested.display',
      fallback: 'عرض الأذكار وطريقة القراءة',
    );
    for (final (id, title, keywords) in [
      ('display', adhkarTitle, 'إعدادات عرض الأذكار Adhkar display settings'),
      (
        'font',
        context.tr('search.adhkarFont', fallback: 'خط الأذكار وحجمه'),
        'حجم الخط',
      ),
      (
        'layout',
        context.tr('search.adhkarLayout', fallback: 'طريقة عرض الأذكار'),
        'أفقي عمودي',
      ),
      (
        'count',
        context.tr(
          'search.adhkarCount',
          fallback: 'العدّ والاهتزاز في الأذكار',
        ),
        'اهتزاز',
      ),
      ('focus', context.tr('requested.focused'), 'قراءة مركزة'),
      (
        'advance',
        context.tr('requested.autoAdvance'),
        'الانتقال تلقائيا عند اكتمال العدد',
      ),
      (
        'dark',
        context.tr('requested.readingDark'),
        'الوضع الداكن أثناء القراءة',
      ),
      if (defaultTargetPlatform == TargetPlatform.android)
        (
          'volume',
          context.tr(
            'search.adhkarVolume',
            fallback: 'العدّ بأزرار الصوت في الأذكار',
          ),
          'أزرار الصوت',
        ),
    ]) {
      if (matches([
        title,
        keywords,
        'الأذكار',
        context.adhkarLabel('الأذكار'),
      ])) {
        settings.add(
          _SettingSearchResult(
            'adhkar-display-$id',
            title,
            adhkarDisplay: true,
          ),
        );
      }
    }
    for (final kind in SettingKind.values) {
      final sectionTitle = context.settingsLabel(kind.title);
      final sectionLabels = [
        kind.title,
        'إعدادات ${kind.title}',
        sectionTitle,
        kind.subtitle,
        context.settingsLabel(kind.subtitle),
      ];
      if (matches(sectionLabels)) {
        settings.add(_SettingSearchResult(kind.name, sectionTitle, kind: kind));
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
        if (matches([option, localized]) ||
            (!matches(sectionLabels) &&
                matches([option, localized, kind.title, sectionTitle]))) {
          settings.add(
            _SettingSearchResult('${kind.name}-$index', localized, kind: kind),
          );
        }
      }
    }
    final fridayLabel = context.settingsLabel(fridayReminderLabel);
    if (matches([fridayReminderLabel, fridayLabel, 'سورة الكهف'])) {
      settings.add(
        _SettingSearchResult(
          'reminder-friday',
          fridayLabel,
          kind: SettingKind.notifications,
          reminderGroup: 'friday',
        ),
      );
    }
    for (final entry in {
      ...dailyReminderLabels,
      ...readingReminderLabels,
    }.entries) {
      final name = context.settingsLabel(entry.value);
      final time = context.tr('settings.reminderTime', args: {'name': name});
      if (matches([
        entry.value,
        name,
        time,
        'موعد توقيت وقت تذكير تذكيرات تنبيه تنبيهات',
      ])) {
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
    final adhkarGroups = {
      for (final entry in dailyReminderLabels.entries)
        'daily:${entry.key}': entry.value,
      'daily:after-prayer': 'أذكار ما بعد الصلاة',
      if (adhkar != null)
        for (final group in adhkar.groups) group.id: group.title,
    };
    final dailyAdhkar = [
      for (final entry in adhkarGroups.entries)
        if (matches([entry.value, context.adhkarLabel(entry.value)]))
          _AdhkarSearchResult(entry.key, context.adhkarLabel(entry.value)),
    ];
    final settingsIds = {for (final result in settings) result.id};
    final features =
        directoryFeatures ??
        AppFeature.values.where((feature) {
          if (feature == AppFeature.appearance &&
                  settingsIds.contains('appearance') ||
              feature == AppFeature.smartReminders &&
                  settingsIds.contains('notifications')) {
            return false;
          }
          return matches([
            feature.title,
            feature.localizedTitle(context),
            feature.subtitle ?? '',
          ]);
        });
    final featureCategories = {for (final f in features) f.category};
    final categories = [
      if (needle.isNotEmpty)
        for (final category
            in religious.catalog?.categories ?? <ReligiousCategory>[])
          if (!featureCategories.contains(category.id) &&
              matches([category.title, context.religiousLabel(category.title)]))
            category,
    ];
    final verses =
        quran.repository?.search(query).take(20) ?? const <QuranVerse>[];
    final items =
        religious.catalog?.search(query: query).take(20) ??
        const <ReligiousItem>[];
    final articles = religious.articles
        .where(
          (article) => matches([
            article.title,
            article.summary,
            article.category,
            article.author,
            article.body,
          ]),
        )
        .take(20);
    final surahs =
        quran.repository?.surahs.where(
          (surah) => matches([surah.name, surah.localizedName(context)]),
        ) ??
        const <QuranSurah>[];
    return [
      if (settings.isNotEmpty)
        ListTile(title: Text(context.settingsLabel('إعدادات التطبيق'))),
      for (final result in settings)
        ListTile(
          key: ValueKey('search-setting-${result.id}'),
          leading: Icon(
            result.adhkarDisplay
                ? Icons.tune
                : result.kind?.icon ?? Icons.language,
          ),
          title: Text(result.title),
          subtitle: switch (result.kind) {
            final kind? when result.id != kind.name => Text(
              context.settingsLabel(kind.title),
            ),
            _ => null,
          },
          onTap: () => onSelected(result),
        ),
      if (directoryFeatures == null && features.isNotEmpty)
        ListTile(title: Text(context.homeLabel('خدمات حق'))),
      if (directoryFeatures == null)
        for (final f in features)
          ListTile(
            key: ValueKey('search-feature-${f.name}'),
            leading: Icon(f.icon),
            title: Text(f.localizedTitle(context)),
            onTap: () => onSelected(f),
          ),
      for (final group in dailyAdhkar)
        ListTile(
          key: ValueKey(
            'search-adhkar-${group.group.replaceFirst('daily:', '')}',
          ),
          leading: const Icon(Icons.spa_outlined),
          title: Text(group.title),
          onTap: () => onSelected(group),
        ),
      for (final surah in surahs)
        ListTile(
          title: Text(surah.localizedTitle(context)),
          onTap: () {
            final verse = quran.repository?.byKey['${surah.id}:1'];
            if (verse != null) onSelected(verse);
          },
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
            quranVerseTitle(context, quran.repository!.surah(v.surah), v.ayah),
          ),
          onTap: () => onSelected(v),
        ),
      if (categories.isNotEmpty || items.isNotEmpty)
        ListTile(title: Text(context.homeLabel('المحتوى الديني'))),
      for (final category in categories)
        ListTile(
          leading: const Icon(Icons.menu_book_outlined),
          title: Text(context.religiousLabel(category.title)),
          onTap: () => onSelected(category),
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
          onTap: () => onSelected(item),
        ),
      if (articles.isNotEmpty)
        ListTile(title: Text(context.homeLabel('مقالات ومعلومات'))),
      for (final article in articles)
        ListTile(
          leading: const Icon(Icons.article_outlined),
          title: Text(article.title),
          subtitle: Text(article.category),
          onTap: () => onSelected(article),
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
            directoryFeatures == null
                ? context.homeLabel('لا توجد نتائج تطابق بحثك')
                : context.tr(
                    'directory.empty',
                    fallback: 'لا توجد خدمات تطابق بحثك',
                  ),
            textAlign: TextAlign.center,
          ),
        ),
    ];
  }
}

/// Home topics display the bundled Quran text and link to its sourced tafsir.
