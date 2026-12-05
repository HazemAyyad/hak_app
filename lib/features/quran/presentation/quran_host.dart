import 'dart:async';

import '../../../core/localization/app_localization.dart';
import '../../../core/localization/ui_text.dart';
import 'package:flutter/material.dart';

import '../../../app_appearance.dart';
import '../../../app_experience.dart';
import '../../../app_loading.dart';
import '../data/quran_controller.dart';
import '../data/quran_repository.dart';
import 'quran_reader.dart';
import 'quran_search.dart';
import 'quran_saved.dart';
import 'quran_widgets.dart';
import 'quran_audio_pages.dart';
import 'quran_audio_widgets.dart';
import 'quran_download_pages.dart';
import 'quran_tafsir.dart';
import 'quran_account.dart';
import 'quran_home_sections.dart';
import 'quran_sources.dart';

class QuranHost extends StatefulWidget {
  const QuranHost({
    super.key,
    required this.controller,
    required this.onFullscreenChanged,
    this.active = true,
    this.onExit,
    this.accountBuilder,
  });
  final QuranController controller;
  final ValueChanged<bool> onFullscreenChanged;
  final bool active;
  final VoidCallback? onExit;
  final Widget Function()? accountBuilder;
  @override
  State<QuranHost> createState() => QuranHostState();
}

class QuranHostState extends State<QuranHost> {
  final navigator = GlobalKey<NavigatorState>();
  bool _pendingResume = false;
  Widget? _pendingPage;
  NavigatorObserver? _observer;
  final _openPages = <String>{};
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _observer ??= AppExperienceScope.maybeOf(context)?.observer('quran');
  }

  QuranController get controller => widget.controller;
  Future<void> openReader(QuranVerse verse, {String? highlight}) async {
    final key = '/quran/read/${verse.key}';
    if (!_openPages.add(key)) return;
    await navigator.currentState?.push(
      QuranReadingRoute(
        settings: RouteSettings(name: '/quran/read/${verse.key}'),
        builder: (_) => _frame(
          QuranReader(
            controller: controller,
            verse: verse,
            highlight: highlight,
            accountBuilder: widget.accountBuilder,
            onFullscreenChanged: widget.onFullscreenChanged,
          ),
        ),
      ),
    );
    _openPages.remove(key);
    if (mounted) {
      controller.refreshReading();
      widget.onFullscreenChanged(false);
    }
  }

  void openLastReading() {
    if (controller.loading || navigator.currentState == null) {
      _pendingResume = true;
      return;
    }
    final verse = controller.lastVerse ?? controller.repository?.verses.first;
    if (verse != null) openReader(verse);
  }

  void openIndex({bool juz = false}) => _push(
    QuranIndexPage(
      controller: controller,
      juz: juz,
      onRead: openReader,
      onSearch: openSearch,
      onJuz: (part) => _push(
        QuranJuzPage(controller: controller, part: part, onRead: openReader),
      ),
    ),
  );

  void openSearch({String query = ''}) => _push(
    QuranSearchPage(
      controller: controller,
      initialQuery: query,
      onRead: (verse, search) => openReader(verse, highlight: search),
    ),
  );

  void openSaved({bool bookmarks = false}) => _push(
    QuranSavedPage(
      controller: controller,
      initialBookmarks: bookmarks,
      onRead: openReader,
    ),
  );

  void openSettings() => _push(
    QuranReadingSettings(
      controller: controller,
      accountBuilder: widget.accountBuilder,
    ),
  );
  void openAccount() => _push(
    widget.accountBuilder?.call() ?? QuranAccountPage(controller: controller),
  );
  void openAudio() => _push(QuranAudioPage(controller: controller));
  void openDownloads() => _push(QuranDownloadPage(controller: controller));
  void openExplanation({bool meanings = false, QuranVerse? verse}) => _push(
    QuranExplanation(
      controller: controller,
      verse:
          verse ?? controller.lastVerse ?? controller.repository!.verses.first,
      meanings: meanings,
      onPlay: controller.audio.playVerse,
      onWordPlay: (word) =>
          controller.audio.playWord(word.key, word.position, word.audio!),
    ),
  );

  void _push(Widget page) {
    if (navigator.currentState == null) {
      _pendingPage = page;
      return;
    }
    final name = '/quran/page/${page.runtimeType}';
    if (!_openPages.add(name)) return;
    navigator.currentState!
        .push(
          MaterialPageRoute<void>(
            settings: RouteSettings(name: name),
            builder: (_) => _frame(page),
          ),
        )
        .whenComplete(() => _openPages.remove(name));
  }

  Widget _frame(Widget child) => Builder(
    builder: (context) => Theme(
      data: Theme.of(context).copyWith(
        textTheme: Theme.of(
          context,
        ).textTheme.apply(fontFamily: AppearanceScope.of(context).font.family),
      ),
      child: Directionality(
        textDirection:
            LocalizationScope.maybeOf(context)?.language.direction ??
            TextDirection.rtl,
        child: Scaffold(
          backgroundColor: AppPalette.of(context).dark
              ? AppPalette.of(context).background
              : Colors.white,
          body: SafeArea(
            bottom: false,
            left: child is! QuranReader,
            right: child is! QuranReader,
            child: Column(
              children: [
                Expanded(child: child),
                if (AppExperienceScope.maybeOf(context) == null &&
                    child is! QuranReader &&
                    child is! QuranAudioPage &&
                    child is! QuranExplanation)
                  ListenableBuilder(
                    listenable: controller.audio,
                    builder: (context, _) =>
                        controller.audio.current == null &&
                            !controller.audio.loading &&
                            controller.audio.error == null
                        ? const SizedBox()
                        : Padding(
                            padding: const EdgeInsets.fromLTRB(12, 0, 12, 82),
                            child: QuranPlayerPanel(
                              media: controller.audio,
                              repository: controller.repository!,
                              compact: true,
                              onOpen: openAudio,
                            ),
                          ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      if (controller.loading) {
        return AppLoadingSkeleton(
          label: context.quranLabel('جارٍ تحميل القرآن الكريم'),
        );
      }
      if (controller.loadError != null || controller.repository == null) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                context.quranLabel('تعذّر فتح المصحف'),
                style: qText(context, size: 20),
              ),
              const SizedBox(height: 12),
              QPrimaryButton(
                label: context.quranLabel('إعادة المحاولة'),
                onTap: controller.load,
              ),
            ],
          ),
        );
      }
      if (_pendingResume) {
        _pendingResume = false;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) openLastReading();
        });
      }
      if (_pendingPage != null) {
        final pending = _pendingPage!;
        _pendingPage = null;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _push(pending);
        });
      }
      return NavigatorPopHandler<void>(
        enabled: widget.active,
        onPopWithResult: (_) => navigator.currentState?.maybePop(),
        child: Navigator(
          key: navigator,
          observers: [?_observer],
          onGenerateRoute: (settings) => MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => PopScope<Object?>(
              canPop: widget.onExit == null,
              onPopInvokedWithResult: (didPop, _) {
                if (!didPop && widget.active) widget.onExit?.call();
              },
              child: _frame(
                QuranHomePage(
                  controller: controller,
                  onIndex: openIndex,
                  onResume: openLastReading,
                  onSaved: openSaved,
                  onSearch: openSearch,
                  onAudio: openAudio,
                  onDownloads: openDownloads,
                  onExplain: () => openExplanation(),
                  onVerseExplain: (verse) => openExplanation(verse: verse),
                  onSettings: openSettings,
                ),
              ),
            ),
          ),
        ),
      );
    },
  );
}

class QuranHomePage extends StatelessWidget {
  const QuranHomePage({
    super.key,
    required this.controller,
    required this.onIndex,
    required this.onResume,
    required this.onSaved,
    required this.onSearch,
    required this.onSettings,
    required this.onAudio,
    required this.onDownloads,
    required this.onExplain,
    required this.onVerseExplain,
  });
  final QuranController controller;
  final void Function({bool juz}) onIndex;
  final void Function({bool bookmarks}) onSaved;
  final void Function({String query}) onSearch;
  final VoidCallback onResume, onSettings, onAudio, onDownloads, onExplain;
  final ValueChanged<QuranVerse> onVerseExplain;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final verse = controller.lastVerse;
      final repo = controller.repository!;
      return CustomScrollView(
        key: const PageStorageKey('quran-home'),
        slivers: [
          SliverToBoxAdapter(
            child: QuranHeader.home(
              title: context.quranLabel('القرآن الكريم'),
              subtitle: context.quranLabel('نور وهداية لكل وقت'),
              actions: [
                QCircleButton(
                  icon: Icons.search,
                  label: context.quranLabel('بحث القرآن'),
                  onTap: () => onSearch(),
                ),
                QCircleButton(
                  icon: Icons.settings_outlined,
                  label: context.quranLabel('إعدادات القراءة'),
                  onTap: onSettings,
                ),
              ],
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                Row(
                  children: [
                    _homeShortcut(
                      context,
                      context.quranLabel('السور'),
                      Icons.menu_book_outlined,
                      () => onIndex(),
                      primary: true,
                    ),
                    const SizedBox(width: 8),
                    _homeShortcut(
                      context,
                      context.quranLabel('الأجزاء'),
                      Icons.layers_outlined,
                      () => onIndex(juz: true),
                      primary: true,
                    ),
                    const SizedBox(width: 8),
                    _homeShortcut(
                      context,
                      context.quranLabel('المفضلة'),
                      Icons.favorite_border,
                      () => onSaved(),
                      primary: true,
                    ),
                    const SizedBox(width: 8),
                    _homeShortcut(
                      context,
                      context.quranLabel('العلامات'),
                      Icons.bookmark_outline,
                      () => onSaved(bookmarks: true),
                      primary: true,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                QCard(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              context.quranLabel('آخر قراءة'),
                              style: qText(
                                context,
                                size: 17,
                                weight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 5),
                            Text(
                              verse == null
                                  ? context.quranLabel('ابدأ رحلتك مع القرآن')
                                  : repo
                                        .surah(verse.surah)
                                        .localizedTitle(context),
                              style: qText(
                                context,
                                size: 15,
                                weight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              verse == null
                                  ? context.quranLabel(
                                      'يُحفظ موضع القراءة على هذا الجهاز',
                                    )
                                  : context.tr(
                                      'quran.lastVerseProgress',
                                      args: {
                                        'ayah': quranNumber(
                                          context,
                                          verse.ayah,
                                        ),
                                        'total': quranNumber(
                                          context,
                                          repo.surah(verse.surah).ayahCount,
                                        ),
                                      },
                                    ),
                              style: qText(
                                context,
                                size: 12,
                                color: AppPalette.of(context).muted,
                              ),
                            ),
                            const SizedBox(height: 6),
                            if (verse != null)
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: LinearProgressIndicator(
                                  value:
                                      verse.ayah /
                                      repo.surah(verse.surah).ayahCount,
                                  minHeight: 4,
                                  color: qAccent(context),
                                  backgroundColor: AppPalette.of(
                                    context,
                                  ).border,
                                ),
                              ),
                            const SizedBox(height: 6),
                            QPrimaryButton(
                              label: verse == null
                                  ? context.quranLabel('بدء القراءة')
                                  : context.quranLabel('متابعة القراءة'),
                              onTap: onResume,
                              compact: true,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Image.asset(
                        'assets/quran/quran_cover.png',
                        width: 60,
                        height: 92,
                        fit: BoxFit.contain,
                        semanticLabel: context.quranLabel('القرآن الكريم'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                QuranAudioBanner(onOpen: onAudio),
                const SizedBox(height: 10),
                QSectionTitle(
                  context.quranLabel('استكشف القرآن'),
                  compact: true,
                  action: context.quranLabel('عرض الكل'),
                  onAction: () => onIndex(),
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    _explore(
                      context,
                      context.quranLabel('السور'),
                      context.quranLabel('تصفح جميع السور\nمرتبة ومقسمة'),
                      Icons.menu_book,
                      () => onIndex(),
                    ),
                    const SizedBox(width: 8),
                    _explore(
                      context,
                      context.quranLabel('الأجزاء'),
                      context.quranLabel('القرآن مقسم إلى\n30 جزءًا'),
                      Icons.layers,
                      () => onIndex(juz: true),
                    ),
                    const SizedBox(width: 8),
                    _explore(
                      context,
                      context.quranLabel('المفضلة'),
                      context.quranLabel('الآيات والمواضع\nالمحفوظة لديك'),
                      Icons.favorite_border,
                      () => onSaved(),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                QSectionTitle(
                  context.quranLabel('أدوات إضافية'),
                  compact: true,
                ),
                const SizedBox(height: 4),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _homeShortcut(
                        context,
                        context.quranLabel('التفسير'),
                        Icons.menu_book_outlined,
                        onExplain,
                      ),
                      const SizedBox(width: 8),
                      _homeShortcut(
                        context,
                        context.quranLabel('المحتوى المحمل'),
                        Icons.cloud_download_outlined,
                        onDownloads,
                      ),
                      const SizedBox(width: 8),
                      _homeShortcut(
                        context,
                        context.quranLabel('العلامات'),
                        Icons.bookmark_outline,
                        () => onSaved(bookmarks: true),
                      ),
                      const SizedBox(width: 8),
                      _homeShortcut(
                        context,
                        context.quranLabel('آخر قراءة'),
                        Icons.history,
                        onResume,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                QuranDailyVerse(repository: repo, onExplain: onVerseExplain),
                const SizedBox(height: 10),
                QCard(
                  onTap: onSettings,
                  padding: const EdgeInsets.all(10),
                  child: Row(
                    children: [
                      Icon(
                        Icons.settings_outlined,
                        color: qAccent(context),
                        size: 22,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              context.quranLabel('إعدادات القراءة'),
                              style: qText(
                                context,
                                size: 13,
                                weight: FontWeight.w800,
                              ),
                            ),
                            Text(
                              context.quranLabel(
                                'حجم الخط وطريقة العرض ومظهر القراءة',
                              ),
                              style: qText(
                                context,
                                size: 10.5,
                                color: AppPalette.of(context).muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_left, color: qNavy),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Center(
                  child: TextButton(
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => QuranSourcesDialog(repository: repo),
                    ),
                    child: Text(
                      context.quranLabel('مصادر القرآن وحقوقه'),
                      style: qText(
                        context,
                        size: 10,
                        color: AppPalette.of(context).muted,
                      ),
                    ),
                  ),
                ),
              ]),
            ),
          ),
        ],
      );
    },
  );

  Widget _homeShortcut(
    BuildContext context,
    String label,
    IconData icon,
    VoidCallback onTap, {
    bool primary = false,
  }) => Expanded(
    child: QCard(
      padding: EdgeInsets.symmetric(horizontal: 3, vertical: primary ? 8 : 6),
      color: primary ? qAccentFill(context) : AppPalette.of(context).neutral,
      onTap: onTap,
      child: Column(
        children: [
          Icon(
            icon,
            size: primary ? 23 : 20,
            color: primary ? Colors.white : qAccent(context),
          ),
          SizedBox(height: primary ? 4 : 3),
          Text(
            label,
            style: qText(
              context,
              size: primary ? 12 : 10.5,
              color: primary ? Colors.white : null,
            ),
          ),
        ],
      ),
    ),
  );

  Widget _explore(
    BuildContext context,
    String title,
    String subtitle,
    IconData icon,
    VoidCallback onTap,
  ) => Expanded(
    child: QCard(
      color: AppPalette.of(context).paleTeal,
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 7),
      child: Column(
        children: [
          Icon(icon, color: qAccent(context), size: 22),
          const SizedBox(height: 3),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Flexible(
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  style: qText(context, size: 13, weight: FontWeight.w800),
                ),
              ),
              const SizedBox(width: 2),
              Icon(
                Directionality.of(context) == TextDirection.rtl
                    ? Icons.chevron_left
                    : Icons.chevron_right,
                textDirection: TextDirection.ltr,
                color: qAccent(context),
                size: 14,
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: qText(
              context,
              size: 10,
              color: AppPalette.of(context).muted,
            ),
          ),
        ],
      ),
    ),
  );
}

class QuranIndexPage extends StatefulWidget {
  const QuranIndexPage({
    super.key,
    required this.controller,
    required this.onRead,
    required this.onSearch,
    required this.onJuz,
    this.juz = false,
  });
  final QuranController controller;
  final bool juz;
  final void Function(QuranVerse) onRead;
  final void Function({String query}) onSearch;
  final ValueChanged<QuranJuz> onJuz;
  @override
  State<QuranIndexPage> createState() => _QuranIndexPageState();
}

class _QuranIndexPageState extends State<QuranIndexPage> {
  String query = '';
  int filter = 0;
  int sort = 0;
  final scroll = ScrollController();

  Future<void> _playSurah(QuranSurah chapter) async {
    final media = widget.controller.audio;
    if (media.loading) return;
    if (media.current?.surah == chapter.id && media.current?.ayah == null) {
      await media.toggle();
      return;
    }

    final started = media.playChapter(chapter.id);
    AppExperienceScope.maybeOf(context)?.minimize(media);
    await started;
    if (!mounted || media.error == null) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(context.quranLabel(media.error!))));
  }

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final repo = widget.controller.repository!;
      final chapters = repo.surahs
          .where(
            (s) =>
                normalizeQuranSearch('${s.name} ${s.localizedName(context)}')
                    .toLowerCase()
                    .contains(normalizeQuranSearch(query).toLowerCase()) &&
                (filter == 0 || s.meccan == (filter == 1)),
          )
          .toList();
      if (sort == 1) {
        chapters.sort((a, b) => b.ayahCount.compareTo(a.ayahCount));
      }
      if (sort == 2) {
        chapters.sort(
          (a, b) => normalizeQuranSearch(
            a.localizedName(context),
          ).compareTo(normalizeQuranSearch(b.localizedName(context))),
        );
      }
      final parts = repo.juzs
          .where(
            (part) =>
                (query.isEmpty ||
                    normalizeQuranSearch(
                      '${juzName(part.id)} ${quranJuzName(context, part.id)}'
                          .toLowerCase(),
                    ).contains(normalizeQuranSearch(query.toLowerCase())) ||
                    part.id.toString() == query) &&
                (filter == 0 ||
                    (filter == 1
                        ? widget.controller.bookmarks.keys.any(
                            (key) => repo.byKey[key]?.juz == part.id,
                          )
                        : widget.controller.readJuzs.contains(part.id))),
          )
          .toList();
      return CustomScrollView(
        controller: scroll,
        slivers: [
          SliverToBoxAdapter(
            child: QuranHeader(
              title: widget.juz
                  ? context.quranLabel('الأجزاء الثلاثون')
                  : context.quranLabel('السور'),
              subtitle: widget.juz
                  ? context.quranLabel('تصفح القرآن الكريم حسب الأجزاء')
                  : context.quranLabel('اختر السورة لبدء القراءة'),
              onBack: () => Navigator.pop(context),
              actions: [
                QCircleButton(
                  icon: Icons.search,
                  label: context.quranLabel('بحث الآيات'),
                  onTap: () => widget.onSearch(),
                ),
              ],
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
            sliver: SliverToBoxAdapter(
              child: Column(
                children: [
                  if (!widget.juz) ...[
                    QSegments(
                      labels: [
                        context.quranLabel('كل السور'),
                        context.quranLabel('السور المكية'),
                        context.quranLabel('السور المدنية'),
                      ],
                      selected: filter,
                      onSelect: (value) => setState(() => filter = value),
                    ),
                    const SizedBox(height: 10),
                  ],
                  QSearchField(
                    hint: widget.juz
                        ? context.quranLabel('ابحث في الأجزاء ...')
                        : context.quranLabel('ابحث في السور ...'),
                    onChanged: (value) => setState(() => query = value),
                  ),
                  const SizedBox(height: 10),
                  if (widget.juz)
                    QSegments(
                      labels: [
                        context.quranLabel('الكل'),
                        context.quranLabel('الأجزاء المحفوظة'),
                        context.quranLabel('الأجزاء التي تمت قراءتها'),
                      ],
                      selected: filter,
                      onSelect: (value) => setState(() => filter = value),
                    ),
                  if (!widget.juz)
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        QCard(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          child: Text(
                            quranSurahCountLabel(context, chapters.length),
                            style: qText(context, size: 11),
                          ),
                        ),
                        PopupMenuButton<int>(
                          onSelected: (value) => setState(() => sort = value),
                          itemBuilder: (_) => [
                            PopupMenuItem(
                              value: 0,
                              child: Text(context.quranLabel('ترتيب المصحف')),
                            ),
                            PopupMenuItem(
                              value: 1,
                              child: Text(context.quranLabel('عدد الآيات')),
                            ),
                            PopupMenuItem(
                              value: 2,
                              child: Text(context.quranLabel('الاسم')),
                            ),
                          ],
                          child: QCard(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.filter_alt_outlined, size: 19),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    context.quranLabel(
                                      [
                                        'ترتيب المصحف',
                                        'عدد الآيات',
                                        'الاسم',
                                      ][sort],
                                    ),
                                    style: qText(context, size: 11),
                                  ),
                                ),
                                const Icon(Icons.expand_more, size: 18),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
          if ((widget.juz ? parts.length : chapters.length) == 0)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Text(
                  context.quranLabel('لا توجد عناصر مطابقة'),
                  textAlign: TextAlign.center,
                  style: qText(context),
                ),
              ),
            ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 105),
            sliver: SliverList.builder(
              itemCount: widget.juz ? parts.length : chapters.length,
              itemBuilder: (context, index) {
                if (widget.juz) {
                  final part = parts[index];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 7),
                    child: QCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 13,
                        vertical: 9,
                      ),
                      onTap: () => widget.onJuz(part),
                      child: Directionality(
                        textDirection: TextDirection.ltr,
                        child: Row(
                          children: [
                            QMedallion(number: part.id, filled: true, size: 44),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Directionality(
                                textDirection:
                                    LocalizationScope.maybeOf(
                                      context,
                                    )?.language.direction ??
                                    TextDirection.rtl,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      quranJuzName(context, part.id),
                                      style: qText(
                                        context,
                                        size: 17,
                                        weight: FontWeight.w800,
                                        color: AppPalette.of(
                                          context,
                                        ).tealHeading,
                                      ),
                                    ),
                                    Text(
                                      context.tr(
                                        'quran.chapterRange',
                                        args: {
                                          'start': repo
                                              .surah(part.startSurah)
                                              .localizedName(context),
                                          'end': repo
                                              .surah(part.endSurah)
                                              .localizedName(context),
                                        },
                                      ),
                                      style: qText(context, size: 11),
                                    ),
                                    Text(
                                      context.tr(
                                        'quran.juzStartsAt',
                                        args: {
                                          'name': repo
                                              .surah(part.startSurah)
                                              .localizedName(context),
                                          'ayah': quranNumber(
                                            context,
                                            part.startAyah,
                                          ),
                                        },
                                      ),
                                      style: qText(
                                        context,
                                        size: 10,
                                        color: AppPalette.of(context).muted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Icon(
                              Icons.chevron_right,
                              color: qAccent(context),
                              size: 24,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }
                final chapter = chapters[index];
                final saved = widget.controller.savedSurahs.contains(
                  chapter.id,
                );
                return Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: QCard(
                    key: ValueKey('quran-open-surah-${chapter.id}'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    onTap: () => widget.onRead(repo.byKey['${chapter.id}:1']!),
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: Row(
                        children: [
                          QMedallion(number: chapter.id, size: 38),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Column(
                              crossAxisAlignment:
                                  LocalizationScope.maybeOf(
                                        context,
                                      )?.language.direction ==
                                      TextDirection.ltr
                                  ? CrossAxisAlignment.start
                                  : CrossAxisAlignment.end,
                              children: [
                                Text(
                                  chapter.localizedTitle(context),
                                  style: qText(
                                    context,
                                    size: 12,
                                    weight: FontWeight.w800,
                                  ),
                                ),
                                Text(
                                  chapter.localizedDetails(context),
                                  style: qText(
                                    context,
                                    size: 10,
                                    color: AppPalette.of(context).muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          ListenableBuilder(
                            listenable: widget.controller.audio,
                            builder: (context, _) {
                              final media = widget.controller.audio;
                              final playing =
                                  media.playing &&
                                  media.current?.surah == chapter.id &&
                                  media.current?.ayah == null;
                              return QCircleButton(
                                key: ValueKey('quran-play-surah-${chapter.id}'),
                                icon: playing ? Icons.pause : Icons.play_arrow,
                                size: 30,
                                label: context.tr(
                                  playing
                                      ? 'quran.pauseSurah'
                                      : 'quran.playSurah',
                                  args: {
                                    'name': chapter.localizedName(context),
                                  },
                                ),
                                onTap: media.loading
                                    ? null
                                    : () => unawaited(_playSurah(chapter)),
                              );
                            },
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            style: IconButton.styleFrom(
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                            tooltip: saved
                                ? context.quranLabel('إزالة السورة المحفوظة')
                                : context.quranLabel('حفظ السورة'),
                            onPressed: () =>
                                widget.controller.toggleSurah(chapter.id),
                            constraints: const BoxConstraints(
                              minWidth: 32,
                              minHeight: 32,
                            ),
                            padding: const EdgeInsets.all(4),
                            icon: Icon(
                              saved ? Icons.bookmark : Icons.bookmark_outline,
                              color: saved ? qGold : qAccent(context),
                              size: 22,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      );
    },
  );
}

class QuranJuzPage extends StatelessWidget {
  const QuranJuzPage({
    super.key,
    required this.controller,
    required this.part,
    required this.onRead,
  });
  final QuranController controller;
  final QuranJuz part;
  final ValueChanged<QuranVerse> onRead;
  @override
  Widget build(BuildContext context) {
    final repo = controller.repository!;
    final chapters = repo.surahs.sublist(part.startSurah - 1, part.endSurah);
    final range = context.tr(
      'quran.chapterRange',
      args: {
        'start': repo.surah(part.startSurah).localizedName(context),
        'end': repo.surah(part.endSurah).localizedName(context),
      },
    );
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        QuranHeader(
          title: quranJuzName(context, part.id),
          subtitle: range,
          onBack: () => Navigator.pop(context),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 105),
          child: Column(
            children: [
              QCard(
                color: AppPalette.of(context).notice,
                child: Row(
                  children: [
                    Icon(
                      Icons.menu_book_outlined,
                      color: qAccent(context),
                      size: 28,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            quranJuzName(context, part.id),
                            style: qText(
                              context,
                              size: 19,
                              weight: FontWeight.w800,
                              color: AppPalette.of(context).tealHeading,
                            ),
                          ),
                          Text(range, style: qText(context, size: 11)),
                          Text(
                            context.tr(
                              'quran.juzCounts',
                              args: {
                                'chapters': quranNumber(
                                  context,
                                  chapters.length,
                                ),
                                'verses': quranNumber(context, part.ayahCount),
                              },
                            ),
                            style: qText(
                              context,
                              size: 11,
                              color: AppPalette.of(context).muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    QMedallion(number: part.id, size: 48, filled: true),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              ...chapters.map((chapter) {
                final start = chapter.id == part.startSurah
                    ? part.startAyah
                    : 1;
                final end = chapter.id == part.endSurah
                    ? part.endAyah
                    : chapter.ayahCount;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: QCard(
                    onTap: () => onRead(repo.byKey['${chapter.id}:$start']!),
                    child: Row(
                      children: [
                        Icon(Icons.chevron_right, color: qAccent(context)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                chapter.localizedTitle(context),
                                style: qText(
                                  context,
                                  size: 18,
                                  weight: FontWeight.w800,
                                  color: AppPalette.of(context).tealHeading,
                                ),
                              ),
                              Text(
                                context.tr(
                                  'quran.verseRangeRevelation',
                                  args: {
                                    'start': quranNumber(context, start),
                                    'end': quranNumber(context, end),
                                    'revelation': chapter.localizedRevelation(
                                      context,
                                    ),
                                  },
                                ),
                                style: qText(
                                  context,
                                  size: 12,
                                  color: AppPalette.of(context).muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        QMedallion(number: chapter.id, size: 48),
                      ],
                    ),
                  ),
                );
              }),
              const SizedBox(height: 5),
              SizedBox(
                width: double.infinity,
                child: QPrimaryButton(
                  label: context.tr(
                    'quran.startJuz',
                    args: {'juz': quranJuzName(context, part.id)},
                  ),
                  icon: Icons.menu_book_outlined,
                  onTap: () => onRead(repo.byKey[part.startKey]!),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
