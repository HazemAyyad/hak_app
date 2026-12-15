import '../../../core/localization/app_localization.dart';
import '../../../core/localization/ui_text.dart';
import 'dart:async';
import 'package:flutter/material.dart';

import '../../../app_appearance.dart';
import '../../../app_loading.dart';
import '../data/quran_audio.dart';
import '../data/quran_audio_models.dart';
import '../data/quran_controller.dart';
import '../data/quran_repository.dart';
import 'quran_audio_widgets.dart';
import 'quran_download_pages.dart';
import 'quran_widgets.dart';

class QuranAudioPage extends StatefulWidget {
  const QuranAudioPage({super.key, required this.controller});
  final QuranController controller;
  @override
  State<QuranAudioPage> createState() => _QuranAudioPageState();
}

class _QuranAudioPageState extends State<QuranAudioPage> {
  late final QuranMedia media = widget.controller.audio;
  late Future<void> request;
  final _spotlight = ScrollController();
  @override
  void dispose() {
    _spotlight.dispose();
    super.dispose();
  }

  String? _lastReader;
  String query = '';
  int? juz;
  bool onlyFavorites = false;
  @override
  void initState() {
    super.initState();
    request = media.initialize();
  }

  void _readers() => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        backgroundColor: AppPalette.of(context).background,
        body: SafeArea(bottom: false, child: QuranReciterPicker(media: media)),
      ),
    ),
  );
  void _downloads() => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        backgroundColor: AppPalette.of(context).background,
        body: SafeArea(
          bottom: false,
          child: QuranDownloadPage(controller: widget.controller),
        ),
      ),
    ),
  );
  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: request,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Center(
          child: QPrimaryButton(
            label: context.quranLabel('إعادة تحميل قائمة القراء'),
            onTap: () => setState(() {
              request = media.initialize();
            }),
          ),
        );
      }
      if (snapshot.connectionState != ConnectionState.done) {
        return AppLoadingSkeleton(
          label: context.quranLabel('جارٍ تحميل القراء والتلاوات'),
        );
      }
      return ListenableBuilder(
        listenable: media,
        builder: (context, _) {
          final repo = widget.controller.repository!;
          final recitation = media.selection();
          if (_lastReader != recitation.id) {
            _lastReader = recitation.id;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && _spotlight.hasClients) _spotlight.jumpTo(0);
            });
          }
          final chapters = repo.surahs
              .where(
                (s) =>
                    recitation.chapters.contains(s.id) &&
                    normalizeQuranSearch(
                      '${s.name} ${s.localizedName(context)}'.toLowerCase(),
                    ).contains(normalizeQuranSearch(query.toLowerCase())) &&
                    (juz == null ||
                        repo.surahVerses(s.id).any((v) => v.juz == juz)) &&
                    (!onlyFavorites ||
                        media.favorites.contains(
                          recitation.track(repo, s.id).id,
                        )),
              )
              .toList();
          final byId = {
            for (final entry in media.catalog!.approvedRecitations)
              entry.id: entry,
          };
          final spotlight = [
            recitation,
            for (final id in QuranAudioCatalog.approvedChapterIds)
              if (id != recitation.id) ?byId[id],
          ];
          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: QuranHeader(
                  title: context.quranLabel('القرآن المسموع'),
                  subtitle: context.quranLabel('استمع إلى تلاوات متنوعة وخشوع'),
                  onBack: () => Navigator.pop(context),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    children: [
                      if (media.current == null && !media.loading)
                        if (media.savedPlayback case final saved?)
                          ListTile(
                            leading: const Icon(Icons.play_circle_outline),
                            title: Text(
                              'متابعة الاستماع • ${saved.track.title}',
                            ),
                            subtitle: Text(
                              '${saved.track.reciter} • ${saved.position.inMinutes}:${(saved.position.inSeconds % 60).toString().padLeft(2, "0")}',
                            ),
                            onTap: media.resumeSaved,
                          ),
                      QuranPlayerPanel(
                        media: media,
                        repository: repo,
                        onReciter: _readers,
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          _action(
                            context,
                            context.quranLabel('مؤقت إيقاف'),
                            Icons.timer_outlined,
                            () => chooseAudioTimer(context, media),
                          ),
                          const SizedBox(width: 6),
                          _action(
                            context,
                            context.quranLabel('التنزيلات'),
                            Icons.cloud_download_outlined,
                            _downloads,
                          ),
                          const SizedBox(width: 6),
                          _action(
                            context,
                            context.quranLabel('المفضلة'),
                            Icons.favorite_border,
                            () =>
                                setState(() => onlyFavorites = !onlyFavorites),
                            active: onlyFavorites,
                          ),
                          const SizedBox(width: 6),
                          _action(
                            context,
                            context.quranLabel('مشاركة'),
                            Icons.share_outlined,
                            media.current == null
                                ? null
                                : () => shareAudio(context, media.current!),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      QSectionTitle(
                        context.quranLabel('اختر القارئ'),
                        action: context.quranLabel('عرض الكل'),
                        onAction: _readers,
                      ),
                      SizedBox(
                        height:
                            84 + MediaQuery.textScalerOf(context).scale(11) * 5,
                        child: ListView.separated(
                          key: const ValueKey('quran-reciter-spotlight'),
                          controller: _spotlight,
                          scrollDirection: Axis.horizontal,
                          itemCount: spotlight.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 8),
                          itemBuilder: (context, index) {
                            final entry = spotlight[index];
                            return SizedBox(
                              width: 105,
                              child: QCard(
                                color: entry.id == recitation.id
                                    ? AppPalette.of(context).paleTeal
                                    : null,
                                padding: const EdgeInsets.all(8),
                                onTap: () => media.switchReciter(entry),
                                child: Column(
                                  children: [
                                    Stack(
                                      clipBehavior: Clip.none,
                                      children: [
                                        ReciterAvatar(recitation: entry),
                                        if (entry.id == recitation.id)
                                          Positioned(
                                            top: -4,
                                            right: -8,
                                            child: Icon(
                                              Icons.check_circle,
                                              color: qAccent(context),
                                              size: 16,
                                            ),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      entry.localizedName(context),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center,
                                      style: qText(
                                        context,
                                        size: 11,
                                        weight: FontWeight.w800,
                                      ),
                                    ),
                                    Text(
                                      entry.localizedStyle(context),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: qText(
                                        context,
                                        size: 9,
                                        color: qAccent(context),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: 14),
                      QSectionTitle(context.quranLabel('قائمة السور')),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: QSearchField(
                              hint: context.quranLabel('بحث عن سورة...'),
                              onChanged: (value) =>
                                  setState(() => query = value),
                            ),
                          ),
                          const SizedBox(width: 8),
                          PopupMenuButton<int>(
                            onSelected: (value) =>
                                setState(() => juz = value == 0 ? null : value),
                            itemBuilder: (_) => [
                              PopupMenuItem(
                                value: 0,
                                child: Text(context.quranLabel('كل القرآن')),
                              ),
                              for (final part in repo.juzs)
                                PopupMenuItem(
                                  value: part.id,
                                  child: Text(quranJuzName(context, part.id)),
                                ),
                            ],
                            child: QCard(
                              padding: const EdgeInsets.all(10),
                              child: Row(
                                children: [
                                  Text(
                                    juz == null
                                        ? context.quranLabel('كل القرآن')
                                        : quranJuzName(context, juz!),
                                    style: qText(context, size: 11),
                                  ),
                                  Icon(
                                    Icons.expand_more,
                                    size: 18,
                                    color: qAccent(context),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                    ],
                  ),
                ),
              ),
              if (chapters.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      context.quranLabel('لا توجد سور مطابقة'),
                      textAlign: TextAlign.center,
                      style: qText(context),
                    ),
                  ),
                ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                sliver: SliverList.builder(
                  itemCount: chapters.length,
                  itemBuilder: (context, index) {
                    final chapter = chapters[index];
                    final track = recitation.track(repo, chapter.id);
                    final current = media.current?.id == track.id;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 7),
                      child: QCard(
                        color: current ? AppPalette.of(context).paleTeal : null,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        onTap: () => media.playChapter(chapter.id),
                        child: Row(
                          children: [
                            QCircleButton(
                              icon: current && media.playing
                                  ? Icons.pause
                                  : Icons.play_arrow,
                              label: context.tr(
                                'quran.audioListenSurah',
                                args: {'name': chapter.localizedName(context)},
                              ),
                              loading: current && media.buffering,
                              color: qAccent(context),
                              onTap: () => current
                                  ? media.toggle()
                                  : media.playChapter(chapter.id),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    chapter.localizedTitle(context),
                                    style: qText(
                                      context,
                                      size: 14,
                                      weight: FontWeight.w800,
                                    ),
                                  ),
                                  Text(
                                    context.tr(
                                      'quran.audioChapterDetails',
                                      args: {
                                        'count': quranNumber(
                                          context,
                                          chapter.ayahCount,
                                        ),
                                        'page': quranNumber(
                                          context,
                                          chapter.startPage,
                                        ),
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
                            QMedallion(number: chapter.id, size: 35),
                            PopupMenuButton<String>(
                              tooltip: context.quranLabel('خيارات التلاوة'),
                              onSelected: (value) {
                                if (value == 'download') {
                                  unawaited(media.downloads.enqueue(track));
                                }
                                if (value == 'favorite') {
                                  unawaited(media.toggleFavorite(track.id));
                                }
                                if (value == 'share') {
                                  unawaited(shareAudio(context, track));
                                }
                              },
                              itemBuilder: (_) => [
                                PopupMenuItem(
                                  value: 'download',
                                  child: Text(
                                    context.quranLabel('تنزيل السورة'),
                                  ),
                                ),
                                PopupMenuItem(
                                  value: 'favorite',
                                  child: Text(
                                    media.favorites.contains(track.id)
                                        ? context.quranLabel(
                                            'إزالة من المفضلة الصوتية',
                                          )
                                        : context.quranLabel(
                                            'إضافة للمفضلة الصوتية',
                                          ),
                                  ),
                                ),
                                PopupMenuItem(
                                  value: 'share',
                                  child: Text(
                                    context.quranLabel('مشاركة التلاوة'),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 105),
                  child: Text(
                    context.tr('quran.chapterAudioSources'),
                    textAlign: TextAlign.center,
                    style: qText(
                      context,
                      size: 10,
                      color: AppPalette.of(context).muted,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      );
    },
  );
  Widget _action(
    BuildContext context,
    String text,
    IconData icon,
    VoidCallback? onTap, {
    bool active = false,
  }) => Expanded(
    child: QCard(
      color: active ? AppPalette.of(context).paleTeal : null,
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 12),
      child: Column(
        children: [
          Icon(icon, color: qAccent(context), size: 24),
          const SizedBox(height: 7),
          Text(
            text,
            style: qText(context, size: 10),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    ),
  );
}

class ReciterAvatar extends StatelessWidget {
  const ReciterAvatar({super.key, required this.recitation});
  final QuranRecitation recitation;
  @override
  Widget build(BuildContext context) => CircleAvatar(
    radius: 23,
    backgroundColor: AppPalette.of(context).paleTeal,
    child: reciterPortrait(recitation.name) == null
        ? Icon(Icons.person_outline, color: qAccent(context), size: 28)
        : ClipOval(
            child: Image.network(
              reciterPortrait(recitation.name)!,
              width: 46,
              height: 46,
              fit: BoxFit.cover,
              errorBuilder: (_, error, stack) =>
                  Icon(Icons.person_outline, color: qAccent(context), size: 28),
            ),
          ),
  );
}

class QuranReciterPicker extends StatefulWidget {
  const QuranReciterPicker({
    super.key,
    required this.media,
    this.verse = false,
    this.onSelected,
    this.readingSurah,
    this.readingStart,
  });
  final QuranMedia media;
  final bool verse;
  final VoidCallback? onSelected;
  final int? readingSurah;
  final QuranVerse? readingStart;
  @override
  State<QuranReciterPicker> createState() => _QuranReciterPickerState();
}

class _QuranReciterPickerState extends State<QuranReciterPicker> {
  late Future<void> request;
  String query = '';
  int filter = 0;
  bool switching = false;
  late bool verseMode = widget.verse;
  @override
  void initState() {
    super.initState();
    request = widget.media.initialize();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: request,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return AppLoadingSkeleton(
          label: context.quranLabel('جارٍ تحميل القراء والتلاوات'),
        );
      }
      if (snapshot.hasError || widget.media.catalog == null) {
        return Center(
          child: QPrimaryButton(
            label: context.quranLabel('إعادة تحميل قائمة القراء'),
            onTap: () => setState(() {
              request = widget.media.initialize();
            }),
          ),
        );
      }
      return _content(context);
    },
  );

  Widget _content(BuildContext context) => ListenableBuilder(
    listenable: widget.media,
    builder: (context, _) {
      final catalog = widget.media.catalog;
      if (catalog == null) {
        return AppLoadingSkeleton(
          label: context.quranLabel('جارٍ تحميل القراء والتلاوات'),
        );
      }
      final search = normalizeQuranSearch(
        query.toLowerCase(),
      ).replaceAll('الجهيني', 'الجهني');
      final recitations = catalog.approvedRecitations.where((r) {
        final mujawwad = normalizeQuranSearch(r.style).contains('مجود');
        return r.verseAudio == verseMode &&
            normalizeQuranSearch(
              '${r.name} ${r.localizedName(context)}'.toLowerCase(),
            ).contains(search) &&
            (filter == 0 ||
                filter == 1 && !mujawwad ||
                filter == 2 && mujawwad ||
                filter == 3 && widget.media.favorites.contains(r.id));
      }).toList();
      final selected = widget.media.selection(verse: verseMode).id;
      final chosen = recitations.indexWhere((entry) => entry.id == selected);
      if (chosen > 0) recitations.insert(0, recitations.removeAt(chosen));
      return CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: QuranHeader(
              title: context.quranLabel('اختيار القارئ والتلاوة'),
              subtitle: verseMode
                  ? context.quranLabel('تلاوة الآيات • حفص عن عاصم')
                  : context.quranLabel('تلاوات السور • حفص عن عاصم'),
              onBack: () => Navigator.pop(context),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.all(16),
            sliver: SliverToBoxAdapter(
              child: Column(
                children: [
                  if (widget.media.current != null) ...[
                    QuranPlayerPanel(
                      media: widget.media,
                      repository: widget.media.repository(),
                      compact: true,
                    ),
                    const SizedBox(height: 12),
                  ],
                  QSearchField(
                    hint: context.quranLabel('ابحث عن قارئ...'),
                    onChanged: (value) => setState(() => query = value),
                  ),
                  const SizedBox(height: 12),
                  QSegments(
                    labels: [
                      context.quranLabel('تلاوة آية بآية'),
                      context.quranLabel('تلاوة سورة كاملة'),
                    ],
                    selected: verseMode ? 0 : 1,
                    onSelect: (value) => setState(() => verseMode = value == 0),
                  ),
                  const SizedBox(height: 12),
                  QSegments(
                    labels: [
                      context.quranLabel('الكل'),
                      context.quranLabel('مرتل'),
                      context.quranLabel('مجود'),
                      context.quranLabel('المفضلة'),
                    ],
                    selected: filter,
                    onSelect: (value) => setState(() => filter = value),
                  ),
                ],
              ),
            ),
          ),
          if (recitations.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  context.quranLabel('لا توجد تلاوات مطابقة'),
                  style: qText(context),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 105),
            sliver: SliverList.builder(
              itemCount: recitations.length,
              itemBuilder: (context, index) {
                final entry = recitations[index];
                return Padding(
                  padding: const EdgeInsets.only(bottom: 9),
                  child: QCard(
                    onTap: () async {
                      if (switching) return;
                      switching = true;
                      try {
                        final current = widget.media.current;
                        await widget.media.switchReciter(entry);
                        if (widget.readingSurah != null &&
                            !entry.verseAudio &&
                            widget.verse &&
                            !verseMode) {
                          await widget.media.playChapter(widget.readingSurah!);
                        }
                        if (widget.readingStart != null &&
                            entry.verseAudio &&
                            (!widget.verse ||
                                (current != null && current.ayah == null))) {
                          await widget.media.playReadingFrom(
                            widget.readingStart!,
                          );
                        }
                        if (mounted) {
                          widget.onSelected?.call();
                          if (ModalRoute.of(this.context)?.isCurrent == true) {
                            Navigator.pop(this.context);
                          }
                        }
                      } finally {
                        switching = false;
                      }
                    },
                    child: Row(
                      children: [
                        ReciterAvatar(recitation: entry),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                entry.localizedName(context),
                                style: qText(
                                  context,
                                  size: 15,
                                  weight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                '${entry.localizedStyle(context)}${entry.quality == null ? '' : ' • ${entry.quality}'}',
                                style: qText(
                                  context,
                                  size: 11,
                                  color: AppPalette.of(context).muted,
                                ),
                              ),
                              Text(
                                context.tr(
                                  'quran.audioChaptersAvailable',
                                  args: {
                                    'count': quranNumber(
                                      context,
                                      entry.chapters.length,
                                    ),
                                  },
                                ),
                                style: qText(
                                  context,
                                  size: 10,
                                  color: qAccent(context),
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: context.quranLabel('مفضلة القراء'),
                          onPressed: () =>
                              widget.media.toggleFavorite(entry.id),
                          icon: Icon(
                            widget.media.favorites.contains(entry.id)
                                ? Icons.favorite
                                : Icons.favorite_border,
                            color: qGold,
                          ),
                        ),
                        if (selected == entry.id)
                          Icon(Icons.check_circle, color: qAccent(context)),
                      ],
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
