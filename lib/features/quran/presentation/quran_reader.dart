import 'dart:async';

import '../../../core/localization/app_localization.dart';
import '../../../core/localization/ui_text.dart';
import '../../../core/localization/content_presentation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../../app_appearance.dart';
import '../../../app_experience.dart';
import '../../../navigation/settings_header.dart';
import '../data/quran_controller.dart';
import '../data/quran_repository.dart';
import 'quran_widgets.dart';
import 'quran_script.dart';
import 'quran_account.dart';
import 'quran_mushaf.dart';
import 'quran_reader_player.dart';
import 'quran_audio_widgets.dart' show chooseVerseRange;
import 'quran_audio_pages.dart';
import 'quran_tafsir.dart';
import '../../sharing/share_card.dart';

class QuranReader extends StatefulWidget {
  const QuranReader({
    super.key,
    required this.controller,
    required this.verse,
    required this.onFullscreenChanged,
    this.highlight,
    this.onActiveVerseChanged,
    this.accountBuilder,
  });
  final QuranController controller;
  final QuranVerse verse;
  final String? highlight;
  final Widget Function()? accountBuilder;
  final ValueChanged<QuranVerse>? onActiveVerseChanged;
  final ValueChanged<bool> onFullscreenChanged;
  @override
  State<QuranReader> createState() => _QuranReaderState();
}

class _QuranReaderState extends State<QuranReader> with WidgetsBindingObserver {
  final positions = ItemPositionsListener.create();
  ItemScrollController items = ItemScrollController();
  late final ValueNotifier<QuranVerse> active;
  late int surahId;
  QuranVerse? selected;
  bool playerExpanded = false;
  bool controlsVisible = true;
  Timer? _controlsTimer;
  bool fullscreen = false;
  bool playerHidden = true;
  String? audioVerseKey;
  String? _lastAudioTrack;
  double initialAlignment = 0;
  late int fixedPage;
  late QuranReadingMode previousMode;
  double _ayahDrag = 0;
  QuranController get controller => widget.controller;
  QuranRepository get repo => controller.repository!;

  @override
  void initState() {
    super.initState();
    _scheduleControlsHide();
    active = ValueNotifier(widget.verse);
    active.addListener(_reportActiveVerse);
    surahId = widget.verse.surah;
    previousMode = controller.mode;
    fixedPage = controller.lastKey == widget.verse.key
        ? controller.lastPage ?? widget.verse.page
        : widget.verse.page;
    initialAlignment = controller.lastKey == widget.verse.key
        ? controller.lastAlignment
        : 0;
    controller.remember(
      widget.verse,
      alignment: initialAlignment,
      page: controller.mode == QuranReadingMode.pages ? fixedPage : null,
    );
    controller.addListener(_onPreferencesChanged);
    controller.audio.addListener(_onAudioChanged);
    positions.itemPositions.addListener(_onVisibleItems);
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _notifyReadingSpace();
      _onAudioChanged();
    });
  }

  void _reportActiveVerse() => widget.onActiveVerseChanged?.call(active.value);

  void _onVisibleItems() {
    if (!mounted || controller.mode != QuranReadingMode.continuous) return;
    final visible =
        positions.itemPositions.value
            .where(
              (p) =>
                  p.index > 0 &&
                  p.itemTrailingEdge > 0 &&
                  p.itemLeadingEdge < 1,
            )
            .toList()
          ..sort((a, b) => a.index.compareTo(b.index));
    if (visible.isEmpty) return;
    final index = visible.first.index;
    final verses = repo.surahVerses(surahId);
    if (index <= verses.length) {
      active.value = verses[index - 1];
      controller.remember(
        active.value,
        alignment: visible.first.itemLeadingEdge.clamp(0, .9),
      );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) controller.persist();
  }

  void _scheduleControlsHide() {
    _controlsTimer?.cancel();
    _controlsTimer = Timer(const Duration(seconds: 4), () {
      if (mounted && !MediaQuery.accessibleNavigationOf(context)) {
        setState(() => controlsVisible = false);
      }
    });
  }

  void _revealControls() {
    if (!controlsVisible) setState(() => controlsVisible = true);
    _scheduleControlsHide();
  }

  void _toggleControls() {
    if (controlsVisible) {
      _controlsTimer?.cancel();
      setState(() => controlsVisible = false);
    } else {
      _revealControls();
    }
  }

  void _setFullscreen(bool value) {
    setState(() => fullscreen = value);
    _revealControls();
    _notifyReadingSpace();
  }

  bool get _usesFullReadingSpace =>
      fullscreen || controller.mode == QuranReadingMode.pages;

  void _notifyReadingSpace() =>
      widget.onFullscreenChanged(_usesFullReadingSpace);

  void _go(QuranVerse verse, {bool fromAudio = false}) {
    if (!fromAudio || verse.surah != surahId) {
      setState(() => selected = null);
    }
    fixedPage = verse.page;
    if (verse.surah != surahId) {
      setState(() {
        surahId = verse.surah;
        items = ItemScrollController();
        initialAlignment = 0;
      });
    }
    active.value = verse;
    controller.remember(verse);
    if (!fromAudio &&
        controller.mode == QuranReadingMode.continuous &&
        items.isAttached) {
      items.jumpTo(index: verse.ayah);
    }
  }

  void _step(int delta) {
    final index = repo.surah(active.value.surah).start + active.value.ayah - 1;
    final next = index + delta;
    if (next >= 0 && next < repo.verses.length) _go(repo.verses[next]);
  }

  void _onPreferencesChanged() {
    if (!mounted || previousMode == controller.mode) return;
    setState(() {
      selected = null;
      if (controller.mode == QuranReadingMode.pages) {
        fixedPage = active.value.page;
      }
      initialAlignment = 0;
      items = ItemScrollController();
      previousMode = controller.mode;
    });
    _notifyReadingSpace();
  }

  void _onAudioChanged() {
    if (!mounted) return;
    final audio = controller.audio;
    if (audio.loading) return;
    final track = audio.current;
    final key =
        track?.ayah != null && track!.recitation.startsWith('everyayah:')
        ? '${track.surah}:${track.ayah}'
        : null;
    if (audioVerseKey == key && _lastAudioTrack == track?.id) return;
    setState(() {
      audioVerseKey = key;
      _lastAudioTrack = track?.id;
    });
    final verse = repo.byKey[key];
    if (verse != null) {
      _go(verse, fromAudio: true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted &&
            audioVerseKey == key &&
            controller.mode == QuranReadingMode.continuous &&
            items.isAttached) {
          items.scrollTo(
            index: verse.ayah,
            duration: const Duration(milliseconds: 280),
            curve: Curves.easeOut,
          );
        }
      });
    }
  }

  bool get _playingHere =>
      controller.audio.playing && controller.audio.current?.surah == surahId;

  Future<void> _toggleReading() async {
    if (playerHidden) {
      setState(() => playerHidden = false);
      if (_playingHere || controller.audio.buffering) return;
    }
    final track = controller.audio.current;
    if (_playingHere ||
        (controller.audio.readingSession &&
            track?.ayah != null &&
            track!.surah == surahId &&
            (selected == null || selected!.ayah == track.ayah))) {
      await controller.audio.toggle();
    } else {
      await _startReading(selected ?? active.value);
    }
  }

  Future<void> _startReading(QuranVerse verse) {
    setState(() {
      selected = null;
      playerHidden = false;
    });
    return controller.audio.playReadingFrom(verse);
  }

  void _turnPage(int page) {
    final verse = repo.verses.firstWhere((v) => v.page == page);
    setState(() {
      fixedPage = page;
      surahId = verse.surah;
      selected = null;
    });
    active.value = verse;
    controller.remember(verse, page: page);
  }

  void _selectPageVerse(QuranVerse verse) {
    _revealControls();
    setState(() {
      selected = selected?.key == verse.key ? null : verse;
      surahId = verse.surah;
    });
    active.value = verse;
    controller.remember(
      verse,
      page: controller.mode == QuranReadingMode.pages ? fixedPage : null,
    );
  }

  @override
  void dispose() {
    _controlsTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    positions.itemPositions.removeListener(_onVisibleItems);
    controller.removeListener(_onPreferencesChanged);
    controller.audio.removeListener(_onAudioChanged);
    controller.flushReading();
    active.removeListener(_reportActiveVerse);
    active.dispose();
    super.dispose();
  }

  Color _paper(BuildContext context) => switch (controller.paper) {
    'ivory' => const Color(0xFFFFF5DA),
    'green' => const Color(0xFFEFF5E6),
    'dark' => const Color(0xFF172833),
    _ => AppPalette.of(context).surface,
  };

  Color _ink(BuildContext context) =>
      controller.paper == 'dark' ||
          (controller.paper == 'light' &&
              Theme.of(context).brightness == Brightness.dark)
      ? const Color(0xFFF2EFE3)
      : const Color(0xFF17222C);

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !fullscreen,
    onPopInvokedWithResult: (didPop, result) {
      if (!didPop && fullscreen) _setFullscreen(false);
    },
    child: ListenableBuilder(
      listenable: Listenable.merge([
        controller,
        AppExperienceScope.maybeOf(context),
      ]),
      builder: (context, _) => ValueListenableBuilder(
        valueListenable: active,
        builder: (context, verse, _) {
          final chapter = repo.surah(surahId);
          return ColoredBox(
            color: _paper(context),
            child: Column(
              children: [
                if (controlsVisible) _toolbar(context, chapter),
                if (controlsVisible && selected != null)
                  _selectionTools(context),
                if (!playerHidden)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
                    child: QuranReaderPlayer(
                      media: controller.audio,
                      repository: repo,
                      surah: surahId,
                      selected: selected,
                      readingStart: verse,
                      expanded: playerExpanded,
                      onToggleExpanded: () =>
                          setState(() => playerExpanded = !playerExpanded),
                      onReciter: () => _reciter(
                        verse:
                            selected != null ||
                            controller.audio.current?.ayah != null ||
                            controller.audio.current == null,
                      ),
                      onHide: (_) => setState(() => playerHidden = true),
                    ),
                  ),
                Expanded(
                  child: GestureDetector(
                    key: const ValueKey('quran-reading-surface'),
                    behavior: HitTestBehavior.opaque,
                    onTap: _toggleControls,
                    child: controller.mode == QuranReadingMode.pages
                        ? QuranMushaf(
                            showTajweed: controller.showTajweed,
                            content: controller.content,
                            repository: repo,
                            page: fixedPage,
                            selected: selected?.key,
                            playing: audioVerseKey,
                            onPage: _turnPage,
                            onSelect: _selectPageVerse,
                            onOptions: _options,
                            bookmarks: controller.bookmarks.keys.toSet(),
                            direction: controller.pageDirection,
                            paper: _paper(context),
                            ink: _ink(context),
                            fontFamily: controller.pageFont?.family,
                          )
                        : controller.mode == QuranReadingMode.continuous
                        ? _continuous(context, chapter)
                        : _single(context, verse),
                  ),
                ),
                if (!_usesFullReadingSpace) const SizedBox(height: 78),
              ],
            ),
          );
        },
      ),
    ),
  );

  Widget _toolbar(BuildContext context, QuranSurah chapter) => Material(
    color: _paper(context),
    child: Row(
      children: [
        IconButton(
          tooltip: fullscreen
              ? context.quranLabel('إغلاق التكبير')
              : widget.highlight != null
              ? context.quranLabel('العودة إلى النتائج')
              : context.quranLabel('رجوع'),
          onPressed: fullscreen
              ? () => _setFullscreen(false)
              : () => Navigator.pop(context),
          icon: Icon(
            fullscreen ? Icons.close : Icons.arrow_back,
            color: _ink(context),
          ),
        ),
        Expanded(
          child: TextButton(
            key: const ValueKey('quran-reader-navigation'),
            style: TextButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 4),
            ),
            onPressed: _navigation,
            child: Text(
              controller.mode == QuranReadingMode.pages
                  ? context.tr(
                      'quran.pageLabel',
                      args: {'page': quranNumber(context, fixedPage)},
                    )
                  : chapter.localizedTitle(context),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: qText(
                context,
                size: 16,
                color: controller.mode == QuranReadingMode.pages
                    ? quranReadingAccent(context, _paper(context))
                    : _ink(context),
                weight: FontWeight.w800,
              ),
            ),
          ),
        ),
        ListenableBuilder(
          listenable: controller.audio,
          builder: (context, _) {
            final playing = _playingHere;
            final buffering = controller.audio.buffering;
            final restoring = playerHidden && (playing || buffering);
            return IconButton(
              key: const ValueKey('quran-reader-follow-play'),
              tooltip: restoring
                  ? context.tr('quran.restorePlayer')
                  : playing
                  ? context.quranLabel('إيقاف مؤقت')
                  : context.tr('quran.followReading'),
              onPressed: buffering && !playerHidden ? null : _toggleReading,
              icon: Icon(
                restoring
                    ? Icons.graphic_eq
                    : playing
                    ? Icons.pause_circle_outline
                    : Icons.play_circle_outline,
                color: qAccent(context),
              ),
            );
          },
        ),
        IconButton(
          tooltip: context.quranLabel('إعدادات القراءة'),
          onPressed: _settings,
          icon: Icon(Icons.settings_outlined, color: _ink(context)),
        ),
        if (!fullscreen)
          IconButton(
            tooltip: context.quranLabel('تكبير السورة'),
            onPressed: () => _setFullscreen(true),
            icon: Icon(Icons.fullscreen, color: _ink(context)),
          ),
      ],
    ),
  );

  Widget _selectionTools(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: Row(
      children: [
        Text(
          context.tr(
            'quran.verseLabel',
            args: {'ayah': quranNumber(context, selected!.ayah)},
          ),
          style: qText(context, size: 12, color: qAccent(context)),
        ),
        const Spacer(),
        TextButton.icon(
          onPressed: () => _explanation(selected!),
          icon: const Icon(Icons.menu_book_outlined, size: 18),
          label: Text(context.quranLabel('التفسير')),
        ),
        if (controller.mode == QuranReadingMode.pages)
          _bookmarkButton(context, selected!),
        IconButton(
          tooltip: context.quranLabel('خيارات الآية'),
          onPressed: () => _options(selected!),
          icon: const Icon(Icons.more_horiz),
        ),
        IconButton(
          tooltip: context.quranLabel('إلغاء التحديد'),
          onPressed: () => setState(() => selected = null),
          icon: const Icon(Icons.close, size: 18),
        ),
      ],
    ),
  );

  Future<void> _navigation() => showModalBottomSheet<void>(
    context: context,
    backgroundColor: AppPalette.of(context).surface,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              context.quranLabel('انتقال'),
              style: qText(context, size: 20, weight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            Text(context.quranLabel('السورة'), style: qText(context, size: 12)),
            _selector<int>(
              context,
              surahId,
              [
                for (final chapter in repo.surahs)
                  DropdownMenuItem(
                    value: chapter.id,
                    child: Text(
                      chapter.localizedTitle(context),
                      style: qText(context, size: 13),
                    ),
                  ),
              ],
              (id) {
                Navigator.pop(sheetContext);
                _go(repo.byKey['$id:1']!);
              },
            ),
            const SizedBox(height: 12),
            Text(
              controller.mode == QuranReadingMode.pages
                  ? context.quranLabel('الصفحة')
                  : context.quranLabel('الآية'),
              style: qText(context, size: 12),
            ),
            _selector<int>(
              context,
              controller.mode == QuranReadingMode.pages
                  ? fixedPage
                  : active.value.ayah,
              List.generate(
                controller.mode == QuranReadingMode.pages
                    ? 604
                    : repo.surah(surahId).ayahCount,
                (i) => DropdownMenuItem(
                  value: i + 1,
                  child: Text(
                    context.tr(
                      'quran.readerLocationOption',
                      args: {
                        'kind': context.quranLabel(
                          controller.mode == QuranReadingMode.pages
                              ? 'الصفحة'
                              : 'الآية',
                        ),
                        'number': quranNumber(context, i + 1),
                      },
                    ),
                    style: qText(context, size: 13),
                  ),
                ),
              ),
              (id) {
                Navigator.pop(sheetContext);
                if (controller.mode == QuranReadingMode.pages) {
                  _turnPage(id);
                } else {
                  _go(repo.byKey['$surahId:$id']!);
                }
              },
            ),
            const SizedBox(height: 12),
            Text(context.quranLabel('الجزء'), style: qText(context, size: 12)),
            _selector<int>(
              context,
              active.value.juz,
              [
                for (final part in repo.juzs)
                  DropdownMenuItem(
                    value: part.id,
                    child: Text(
                      quranJuzName(context, part.id),
                      style: qText(context, size: 13),
                    ),
                  ),
              ],
              (id) {
                Navigator.pop(sheetContext);
                _go(repo.byKey[repo.juzs[id - 1].startKey]!);
              },
            ),
            const SizedBox(height: 12),
            TextButton.icon(
              onPressed: () {
                Navigator.pop(sheetContext);
                _settings();
              },
              icon: const Icon(Icons.settings_outlined),
              label: Text(context.quranLabel('إعدادات القراءة')),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _selector<T>(
    BuildContext context,
    T selected,
    List<DropdownMenuItem<T>> entries,
    ValueChanged<T> onSelect,
  ) => QCard(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 1),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<T>(
        value: selected,
        isExpanded: true,
        iconSize: 18,
        items: entries,
        onChanged: (value) {
          if (value != null) onSelect(value);
        },
      ),
    ),
  );

  Widget _surahBanner(BuildContext context, QuranSurah chapter) =>
      chapter.basmala == null
      ? const SizedBox(height: 4)
      : Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Text.rich(
            quranScriptSpan(
              chapter.basmala!,
              fontFamily: controller.scriptFont.family,
            ),
            textDirection: TextDirection.rtl,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: controller.scriptFont.family,
              fontSize: controller.fontSize,
              color: quranReadingAccent(context, _paper(context)),
              height: 1.8,
            ),
          ),
        );

  Widget _bookmarkButton(BuildContext context, QuranVerse verse) {
    final saved = controller.bookmarks.containsKey(verse.key);
    return IconButton(
      key: ValueKey('quran-bookmark-${verse.key}'),
      tooltip: context.quranLabel(
        saved ? 'إزالة العلامة المرجعية' : 'حفظ علامة مرجعية',
      ),
      onPressed: () => controller.toggleBookmark(verse.key),
      icon: Icon(
        saved ? Icons.bookmark : Icons.bookmark_outline,
        color: saved ? qAccent(context) : _ink(context),
        size: 21,
      ),
    );
  }

  Widget _verseText(
    BuildContext context,
    QuranVerse verse, {
    double fontIncrease = 0,
  }) => Text.rich(
    key: ValueKey('quran-verse-text-${verse.key}'),
    TextSpan(
      children: [
        quranScriptSpan(verse.text, fontFamily: controller.scriptFont.family),
        const TextSpan(text: '\u00a0'),
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: QMedallion(
            number: verse.ayah,
            size: 29 + fontIncrease,
            textColor: _ink(context),
          ),
        ),
      ],
    ),
    textDirection: TextDirection.rtl,
    textAlign: TextAlign.right,
    style: TextStyle(
      fontFamily: controller.scriptFont.family,
      fontSize: controller.fontSize + fontIncrease,
      color: _ink(context),
      height: 1.85,
    ),
  );

  Widget _continuous(BuildContext context, QuranSurah chapter) {
    final verses = repo.surahVerses(surahId);
    return ScrollablePositionedList.builder(
      key: ValueKey('quran-continuous-$surahId'),
      itemScrollController: items,
      itemPositionsListener: positions,
      initialScrollIndex: active.value.ayah == 1 ? 0 : active.value.ayah,
      initialAlignment: initialAlignment,
      itemCount: verses.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) return _surahBanner(context, chapter);
        final verse = verses[index - 1];
        final nextVerseIndex = chapter.start + index;
        final endsPage =
            nextVerseIndex == repo.verses.length ||
            repo.verses[nextVerseIndex].page != verse.page;
        final highlighted =
            verse.key == widget.verse.key && widget.highlight != null;
        final verseRow = Semantics(
          label: context.tr(
            'quran.surahVerseSemantics',
            args: {
              'name': chapter.localizedName(context),
              'ayah': quranNumber(context, verse.ayah),
            },
          ),
          selected: selected?.key == verse.key || audioVerseKey == verse.key,
          child: InkWell(
            key: ValueKey('quran-select-${verse.key}'),
            onLongPress: () => _options(verse),
            onTap: () => _selectPageVerse(verse),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              color: audioVerseKey == verse.key
                  ? qAccent(context).withValues(alpha: .18)
                  : selected?.key == verse.key
                  ? qAccent(context).withValues(alpha: .09)
                  : highlighted
                  ? qGold.withValues(alpha: .13)
                  : null,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _verseText(context, verse),
                        VerseMeaningBody(verseKey: verse.key),
                      ],
                    ),
                  ),
                  _bookmarkButton(context, verse),
                ],
              ),
            ),
          ),
        );
        if (!endsPage) return verseRow;
        return Column(children: [verseRow, _pageDivider(context, verse.page)]);
      },
    );
  }

  Widget _pageDivider(BuildContext context, int page) {
    final accent = quranReadingAccent(context, _paper(context));
    final rule = Expanded(
      child: Divider(color: accent.withValues(alpha: .32), height: 1),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
      child: Row(
        children: [
          rule,
          const SizedBox(width: 10),
          DecoratedBox(
            decoration: BoxDecoration(
              color: accent.withValues(alpha: .08),
              border: Border.all(color: accent.withValues(alpha: .28)),
              borderRadius: BorderRadius.circular(24),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
              child: Text(
                context.tr(
                  'quran.pageLabel',
                  args: {'page': quranNumber(context, page)},
                ),
                style: qText(context, size: 12, color: accent),
              ),
            ),
          ),
          const SizedBox(width: 10),
          rule,
        ],
      ),
    );
  }

  Widget _single(BuildContext context, QuranVerse verse) => GestureDetector(
    key: const ValueKey('quran-ayah-swipe'),
    behavior: HitTestBehavior.opaque,
    onLongPress: () => _options(verse),
    onHorizontalDragStart: (_) => _ayahDrag = 0,
    onHorizontalDragUpdate: (details) => _ayahDrag += details.delta.dx,
    onHorizontalDragEnd: (details) {
      if (_ayahDrag.abs() >= 48 ||
          (_ayahDrag.abs() >= 18 && details.primaryVelocity!.abs() >= 350)) {
        _step(_ayahDrag > 0 ? 1 : -1);
      }
    },
    child: SingleChildScrollView(
      key: ValueKey('quran-ayah-scroll-${verse.key}'),
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          QCard(
            key: ValueKey('quran-ayah-${verse.key}'),
            onTap: () => _selectPageVerse(verse),
            color: audioVerseKey == verse.key
                ? Color.alphaBlend(
                    qAccent(context).withValues(alpha: .18),
                    _paper(context),
                  )
                : selected?.key == verse.key
                ? Color.alphaBlend(
                    qAccent(context).withValues(alpha: .09),
                    _paper(context),
                  )
                : _paper(context),
            child: Column(
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: _verseText(context, verse, fontIncrease: 3),
                    ),
                    _bookmarkButton(context, verse),
                  ],
                ),
                if (!fullscreen) VerseMeaningBody(verseKey: verse.key),
                if (controlsVisible) const SizedBox(height: 16),
                if (controlsVisible)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      QCircleButton(
                        icon: Icons.share_outlined,
                        label: context.quranLabel('مشاركة الآية'),
                        onTap: () => _share(verse),
                      ),
                      QCircleButton(
                        icon: controller.favorites.containsKey(verse.key)
                            ? Icons.favorite
                            : Icons.favorite_border,
                        label: context.quranLabel('المفضلة'),
                        onTap: () => controller.toggleFavorite(verse.key),
                        color: qAccent(context),
                      ),
                      QCircleButton(
                        icon: Icons.more_horiz,
                        label: context.quranLabel('خيارات الآية'),
                        onTap: () => _options(verse),
                      ),
                      QCircleButton(
                        icon: Icons.play_arrow,
                        label: context.quranLabel('تشغيل الآية'),
                        onTap: () => controller.audio.playVerse(verse),
                      ),
                      QCircleButton(
                        icon: Icons.repeat,
                        label: context.quranLabel('تكرار الآية'),
                        onTap: () =>
                            chooseVerseRange(context, controller.audio, verse),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: 15),
          if (!fullscreen) ...[
            QuranVerseInsight(
              key: ValueKey('insight-${verse.key}'),
              controller: controller,
              verse: verse,
              onOpen: (meanings) => _explanation(verse, meanings: meanings),
            ),
            const SizedBox(height: 15),
          ],
          if (controlsVisible)
            QuranVerseNavigation(
              onPrevious: verse.key == repo.verses.first.key
                  ? null
                  : () => _step(-1),
              onNext: verse.key == repo.verses.last.key ? null : () => _step(1),
            ),
        ],
      ),
    ),
  );

  Future<void> _share(QuranVerse verse) async {
    await chooseContentShare(
      context,
      ShareCardContent.quran(repo, [verse.key]),
      repository: repo,
    );
  }

  void _options(QuranVerse verse) {
    _revealControls();
    setState(() {
      selected = verse;
      surahId = verse.surah;
    });
    active.value = verse;
    controller.remember(
      verse,
      page: controller.mode == QuranReadingMode.pages ? fixedPage : null,
    );
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppPalette.of(context).surface,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => ListenableBuilder(
        listenable: controller,
        builder: (context, _) => SafeArea(
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    context.quranLabel('خيارات الآية'),
                    style: qText(context, size: 20, weight: FontWeight.w800),
                  ),
                  Text(
                    quranVerseTitle(
                      context,
                      repo.surah(verse.surah),
                      verse.ayah,
                    ),
                    style: qText(
                      context,
                      size: 12,
                      color: AppPalette.of(context).muted,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ListTile(
                    key: const ValueKey('quran-reading-from-verse'),
                    leading: Icon(Icons.playlist_play, color: qAccent(context)),
                    title: Text(context.tr('quran.startReadingFrom')),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      _startReading(verse);
                    },
                  ),
                  ListTile(
                    leading: Icon(Icons.play_arrow, color: qAccent(context)),
                    title: Text(context.quranLabel('استماع إلى الآية')),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      controller.audio.playVerse(verse);
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.menu_book_outlined, color: qNavy),
                    title: Text(context.quranLabel('تفسير الآية')),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      _explanation(verse);
                    },
                  ),
                  ListTile(
                    leading: const Icon(
                      Icons.description_outlined,
                      color: qNavy,
                    ),
                    title: Text(context.quranLabel('معاني الكلمات')),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      _explanation(verse, meanings: true);
                    },
                  ),
                  ListTile(
                    leading: Icon(Icons.repeat, color: qAccent(context)),
                    title: Text(context.quranLabel('استماع وتكرار نطاق آيات')),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      chooseVerseRange(this.context, controller.audio, verse);
                    },
                  ),
                  ListTile(
                    leading: Icon(Icons.headphones, color: qAccent(context)),
                    title: Text(context.quranLabel('اختيار قارئ الآيات')),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      _reciter(verse: true);
                    },
                  ),
                  ListTile(
                    leading: Icon(
                      Icons.favorite_border,
                      color: qAccent(context),
                    ),
                    title: Text(
                      controller.favorites.containsKey(verse.key)
                          ? context.quranLabel('إزالة من المفضلة')
                          : context.quranLabel('إضافة إلى المفضلة'),
                    ),
                    onTap: () => controller.toggleFavorite(verse.key),
                  ),
                  ListTile(
                    leading: const Icon(Icons.bookmark_outline, color: qGold),
                    title: Text(
                      controller.bookmarks.containsKey(verse.key)
                          ? context.quranLabel('إزالة العلامة المرجعية')
                          : context.quranLabel('حفظ علامة مرجعية'),
                    ),
                    onTap: () => controller.toggleBookmark(verse.key),
                  ),
                  ListTile(
                    leading: const Icon(Icons.copy_outlined, color: qNavy),
                    title: Text(context.quranLabel('نسخ الآية')),
                    onTap: () async {
                      await Clipboard.setData(ClipboardData(text: verse.text));
                      if (sheetContext.mounted) Navigator.pop(sheetContext);
                      if (mounted) {
                        qNotice(
                          this.context,
                          this.context.quranLabel('تم نسخ الآية'),
                        );
                      }
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.share_outlined, color: qNavy),
                    title: Text(context.quranLabel('مشاركة الآية')),
                    onTap: () {
                      Navigator.pop(sheetContext);
                      _share(verse);
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _explanation(QuranVerse verse, {bool meanings = false}) =>
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (context) => Scaffold(
            backgroundColor: AppPalette.of(context).background,
            body: SafeArea(
              bottom: false,
              child: QuranExplanation(
                controller: controller,
                verse: verse,
                meanings: meanings,
                onPlay: controller.audio.playVerse,
                onWordPlay: (word) => controller.audio.playWord(
                  word.key,
                  word.position,
                  word.audio!,
                ),
              ),
            ),
          ),
        ),
      );
  Future<void> _reciter({bool? verse}) async {
    if (!mounted) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute<void>(
        settings: const PlaybackSettingsRoute(),
        builder: (context) => Scaffold(
          backgroundColor: AppPalette.of(context).background,
          body: SafeArea(
            bottom: false,
            child: QuranReciterPicker(
              media: controller.audio,
              verse: verse ?? selected != null,
              onSelected: () {
                if (mounted && playerHidden) {
                  setState(() => playerHidden = false);
                }
              },
            ),
          ),
        ),
      ),
    );
    if (mounted) _revealControls();
  }

  Future<void> _settings() async {
    if (fullscreen) _setFullscreen(false);
    await Navigator.push(
      context,
      MaterialPageRoute<void>(
        builder: (context) => Scaffold(
          backgroundColor: AppPalette.of(context).background,
          body: SafeArea(
            bottom: false,
            child: QuranReadingSettings(
              controller: controller,
              accountBuilder: widget.accountBuilder,
            ),
          ),
        ),
      ),
    );
    if (mounted) _revealControls();
  }
}

class QuranReadingSettings extends StatelessWidget {
  const QuranReadingSettings({
    super.key,
    required this.controller,
    this.accountBuilder,
  });
  final Widget Function()? accountBuilder;
  final QuranController controller;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => ListView(
      padding: EdgeInsets.zero,
      children: [
        SettingsHeader(
          title: context.quranLabel('إعدادات القراءة'),
          subtitle: context.quranLabel('خصص تجربة القراءة بما يناسبك'),
          icon: Icons.tune,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 12, 105),
          child: Column(
            children: [
              QCard(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    Icons.account_circle_outlined,
                    color: qAccent(context),
                  ),
                  title: Text(
                    context.quranLabel('الحساب والمزامنة'),
                    style: qText(context, size: 16, weight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    context.quranLabel(
                      'حفظ المفضلة والعلامات والتقدم على حسابك',
                    ),
                    style: qText(context, size: 11),
                  ),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => Scaffold(
                        body: SafeArea(
                          child:
                              accountBuilder?.call() ??
                              QuranAccountPage(controller: controller),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              QCard(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.quranLabel('طريقة العرض'),
                      style: qText(context, size: 18, weight: FontWeight.w800),
                    ),
                    Text(
                      context.quranLabel('اختر الطريقة المناسبة لعرض الآيات'),
                      style: qText(
                        context,
                        size: 11,
                        color: AppPalette.of(context).muted,
                      ),
                    ),
                    const SizedBox(height: 14),
                    QSegments(
                      labels: [
                        context.quranLabel('نص متصل'),
                        context.quranLabel('آية بآية'),
                        context.quranLabel('صفحات المصحف'),
                      ],
                      selected: controller.mode.index,
                      onSelect: (value) =>
                          controller.setMode(QuranReadingMode.values[value]),
                    ),
                    if (controller.mode == QuranReadingMode.pages) ...[
                      const SizedBox(height: 14),
                      Text(
                        context.tr(
                          'quran.pageDirection',
                          fallback: 'اتجاه تقليب الصفحات',
                        ),
                        style: qText(
                          context,
                          size: 15,
                          weight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      QSegments(
                        labels: [
                          context.adhkarLabel('أفقي'),
                          context.adhkarLabel('عمودي'),
                        ],
                        selected: controller.pageDirection.index,
                        onSelect: (index) => controller.setPageDirection(
                          QuranPageDirection.values[index],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 6),
              QCard(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.quranLabel('الخط وحجم النص'),
                      style: qText(context, size: 18, weight: FontWeight.w800),
                    ),
                    Text(
                      context.quranLabel('اختر خط نص القرآن'),
                      style: qText(
                        context,
                        size: 12,
                        color: AppPalette.of(context).muted,
                      ),
                    ),
                    if (controller.mode == QuranReadingMode.pages)
                      DropdownButtonFormField<String>(
                        key: ValueKey(
                          'quran-page-font-${controller.pageFont?.name ?? 'original'}',
                        ),
                        initialValue: controller.pageFont?.name ?? 'original',
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: context.tr('quran.pageFont'),
                        ),
                        items: [
                          DropdownMenuItem(
                            value: 'original',
                            child: Text(context.tr('quran.originalMushafFont')),
                          ),
                          for (final font in QuranScriptFont.values)
                            DropdownMenuItem(
                              value: font.name,
                              child: Text(context.quranLabel(font.label)),
                            ),
                        ],
                        onChanged: (name) => controller.setPageFont(
                          QuranScriptFont.values
                              .where((font) => font.name == name)
                              .firstOrNull,
                        ),
                      )
                    else
                      DropdownButtonFormField<QuranScriptFont>(
                        key: ValueKey(
                          'quran-script-font-${controller.scriptFont.name}',
                        ),
                        initialValue: controller.scriptFont,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: context.quranLabel('نوع خط القرآن'),
                        ),
                        items: [
                          for (final font in QuranScriptFont.values)
                            DropdownMenuItem(
                              value: font,
                              child: Text(context.quranLabel(font.label)),
                            ),
                        ],
                        onChanged: controller.mode == QuranReadingMode.pages
                            ? null
                            : (font) {
                                if (font != null) {
                                  controller.setScriptFont(font);
                                }
                              },
                      ),
                    if (controller.mode == QuranReadingMode.pages)
                      Text(
                        context.tr('quran.pageFontHint'),
                        style: qText(context, size: 11),
                      ),
                    Row(
                      children: [
                        Text(
                          '${controller.fontSize.round()}',
                          style: qText(context),
                        ),
                        Expanded(
                          child: Slider(
                            value: controller.fontSize,
                            min: 18,
                            max: 36,
                            divisions: 18,
                            activeColor: qAccent(context),
                            onChanged: controller.mode == QuranReadingMode.pages
                                ? null
                                : controller.setFontSize,
                          ),
                        ),
                        Text('A', style: qText(context, size: 22)),
                      ],
                    ),
                    Center(
                      child: Text(
                        controller.repository!.verses.first.text,
                        style: TextStyle(
                          fontFamily: controller.mode == QuranReadingMode.pages
                              ? (controller.pageFont?.family ?? 'UthmanicHafs')
                              : controller.scriptFont.family,
                          fontSize: controller.fontSize,
                          height: 1.8,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              QCard(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.quranLabel('المظهر والألوان'),
                      style: qText(context, size: 18, weight: FontWeight.w800),
                    ),
                    SwitchListTile(
                      key: const ValueKey('quran-show-tajweed'),
                      contentPadding: EdgeInsets.zero,
                      title: Text(context.quranLabel('إظهار ألوان التجويد')),
                      subtitle: Text(context.tr('quran.tajweedFontHint')),
                      value:
                          controller.mode == QuranReadingMode.pages &&
                              controller.pageFont != null
                          ? false
                          : controller.showTajweed,
                      onChanged:
                          controller.mode == QuranReadingMode.pages &&
                              controller.pageFont != null
                          ? null
                          : controller.setShowTajweed,
                    ),
                    Text(
                      context.quranLabel('اختر نمط القراءة المريح لعينيك'),
                      style: qText(
                        context,
                        size: 11,
                        color: AppPalette.of(context).muted,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        for (final entry in [
                          (
                            'light',
                            context.quranLabel('فاتح'),
                            const Color(0xFFFFFCF7),
                          ),
                          (
                            'ivory',
                            context.quranLabel('ورق أصفر'),
                            const Color(0xFFFFF5DA),
                          ),
                          (
                            'green',
                            context.quranLabel('ورق مريح'),
                            const Color(0xFFEFF5E6),
                          ),
                          (
                            'dark',
                            context.quranLabel('داكن'),
                            const Color(0xFF172833),
                          ),
                        ])
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 3,
                              ),
                              child: InkWell(
                                onTap: () => controller.setPaper(entry.$1),
                                borderRadius: BorderRadius.circular(9),
                                child: Column(
                                  children: [
                                    Container(
                                      height: 66,
                                      width: double.infinity,
                                      decoration: BoxDecoration(
                                        color: entry.$3,
                                        borderRadius: BorderRadius.circular(9),
                                        border: Border.all(
                                          color: controller.paper == entry.$1
                                              ? qAccent(context)
                                              : AppPalette.of(context).border,
                                          width: controller.paper == entry.$1
                                              ? 1.5
                                              : .8,
                                        ),
                                      ),
                                      child: Icon(
                                        controller.paper == entry.$1
                                            ? Icons.check_circle
                                            : Icons.menu_book_outlined,
                                        color: entry.$1 == 'dark'
                                            ? Colors.white
                                            : qGold,
                                        size: 24,
                                      ),
                                    ),
                                    const SizedBox(height: 5),
                                    Text(
                                      entry.$2,
                                      style: qText(context, size: 10),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
