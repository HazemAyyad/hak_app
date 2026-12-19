import 'dart:async';
import '../../../core/presentation/keep_reading_screen_on.dart';
import '../../../core/presentation/reading_duration_badge.dart';

import '../../../core/localization/app_localization.dart';
import '../../../core/localization/ui_text.dart';
import '../../../core/localization/content_presentation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../../app_appearance.dart';
import '../../../app_experience.dart';
import '../../../navigation/settings_header.dart';
import '../data/quran_controller.dart';
import '../data/quran_repository.dart';
import 'quran_widgets.dart';
import 'quran_script.dart';
import 'quran_mushaf.dart';
import 'quran_ornaments.dart';
import 'quran_reader_player.dart';
import 'quran_audio_widgets.dart' show chooseVerseRange;
import 'quran_audio_pages.dart';
import 'quran_tafsir.dart';
import 'quran_frame_diagnostics.dart';
import 'quran_search.dart';
import '../../sharing/share_card.dart';

class QuranReadingRoute extends MaterialPageRoute<void> {
  QuranReadingRoute({required super.builder, super.settings});

  _QuranReaderState? _reader;

  static Future<bool> leaveCurrent(NavigatorState? navigator) async {
    Route<dynamic>? current;
    navigator?.popUntil((route) {
      current = route;
      return true;
    });
    final route = current;
    if (route is! QuranReadingRoute) return true;
    if (await route._reader?._confirmExit() != true ||
        !route.isCurrent ||
        navigator?.mounted != true) {
      return false;
    }
    navigator!.pop();
    return true;
  }
}

class QuranReader extends StatefulWidget {
  const QuranReader({
    super.key,
    required this.controller,
    required this.verse,
    required this.onFullscreenChanged,
    this.highlight,
    this.onActiveVerseChanged,
    this.onFullscreenModeChanged,
    this.onExitRequested,
    this.onConfirmReading,
    this.confirmReadingLabel,
    this.canConfirmReading = true,
    this.accountBuilder,
  });
  final QuranController controller;
  final QuranVerse verse;
  final String? highlight;
  final ValueChanged<QuranVerse>? onActiveVerseChanged;
  final ValueChanged<bool> onFullscreenChanged;

  /// Explicit fullscreen mode, independent of the page layout's chrome space.
  final ValueChanged<bool>? onFullscreenModeChanged;
  final VoidCallback? onExitRequested, onConfirmReading;
  final String? confirmReadingLabel;
  final bool canConfirmReading;
  final Widget Function()? accountBuilder;
  @override
  State<QuranReader> createState() => _QuranReaderState();
}

class _QuranReaderState extends State<QuranReader> with WidgetsBindingObserver {
  final positions = ItemPositionsListener.create();
  final _frameDiagnostics = QuranFrameDiagnostics();
  final _readingTime = Stopwatch();
  ItemScrollController items = ItemScrollController();
  late final ValueNotifier<QuranVerse> active;
  late int surahId;
  QuranVerse? selected;
  bool playerExpanded = false;
  bool controlsVisible = true;
  Timer? _controlsTimer;
  bool fullscreen = false;
  bool _exitDialogOpen = false;
  QuranReadingRoute? _readingRoute;
  bool playerHidden = true;
  String? audioVerseKey;
  String? _lastAudioTrack;
  String? _startingVerseKey;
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
    _frameDiagnostics.start(
      fixedPage,
      reader: widget.onConfirmReading == null ? 'quran' : 'khatma',
    );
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

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route is QuranReadingRoute) {
      _readingRoute = route;
      route._reader = this;
    }
  }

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
        _hideControls();
      }
    });
  }

  void _revealControls() {
    if (!controlsVisible) {
      setState(() => controlsVisible = true);
      _notifyReadingSpace();
    }
    _scheduleControlsHide();
  }

  void _hideControls() {
    _controlsTimer?.cancel();
    if (!controlsVisible) return;
    setState(() => controlsVisible = false);
    _notifyReadingSpace();
  }

  void _toggleControls() {
    if (controlsVisible) {
      _hideControls();
    } else {
      _revealControls();
    }
  }

  void _setFullscreen(bool value) {
    setState(() => fullscreen = value);
    _revealControls();
    _notifyReadingSpace();
  }

  Future<void> _requestExit() async {
    if (fullscreen) {
      _setFullscreen(false);
      return;
    }
    if (!await _confirmExit() || !mounted) return;
    final exit = widget.onExitRequested;
    if (exit != null) {
      exit();
    } else {
      Navigator.pop(context);
    }
  }

  Future<bool> _confirmExit() async {
    if (_exitDialogOpen) return false;
    _exitDialogOpen = true;
    final elapsed = _readingTime.elapsed;
    final leave = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (context) => AlertDialog(
        title: Text(context.tr('session.leaveQuestion')),
        content: Text(sessionDurationMessage(context, elapsed)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('session.keepReading')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('session.leave')),
          ),
        ],
      ),
    );
    _exitDialogOpen = false;
    return mounted && leave == true;
  }

  bool get _usesFullReadingSpace =>
      fullscreen ||
      !controlsVisible ||
      controller.mode == QuranReadingMode.pages;

  void _notifyReadingSpace() {
    widget.onFullscreenChanged(_usesFullReadingSpace);
    widget.onFullscreenModeChanged?.call(fullscreen);
  }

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
      controlsVisible = true;
      if (controller.mode == QuranReadingMode.pages) {
        fixedPage = active.value.page;
      }
      initialAlignment = 0;
      items = ItemScrollController();
      previousMode = controller.mode;
    });
    _scheduleControlsHide();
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

  bool _audioMatchesVerse(QuranVerse verse) {
    final track = controller.audio.current;
    return track?.surah == verse.surah &&
        track?.ayah == verse.ayah &&
        track!.recitation.startsWith('everyayah:');
  }

  Future<void> _toggleVerseAudio(QuranVerse verse) async {
    _revealControls();
    setState(() => playerHidden = false);
    final audio = controller.audio;
    if (_audioMatchesVerse(verse) && audio.error == null) {
      if (!audio.buffering) await audio.toggle();
      return;
    }
    setState(() => _startingVerseKey = verse.key);
    try {
      await audio.playVerse(verse);
    } finally {
      if (mounted && _startingVerseKey == verse.key) {
        setState(() => _startingVerseKey = null);
      }
    }
  }

  Widget _versePlayButton(BuildContext context, QuranVerse verse) =>
      ListenableBuilder(
        listenable: controller.audio,
        builder: (context, _) {
          final matches = _audioMatchesVerse(verse);
          final playing = matches && controller.audio.playing;
          final loading =
              _startingVerseKey == verse.key ||
              (matches && controller.audio.buffering);
          return QCircleButton(
            key: ValueKey('quran-verse-play-${verse.key}'),
            icon: playing ? Icons.pause : Icons.play_arrow,
            label: context.quranLabel(
              loading
                  ? 'جارٍ تحميل التلاوة…'
                  : playing
                  ? 'إيقاف مؤقت'
                  : 'تشغيل الآية',
            ),
            loading: loading,
            onTap: () => _toggleVerseAudio(verse),
          );
        },
      );

  void _turnPage(int page) {
    _frameDiagnostics.page(page);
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
    _readingRoute?._reader = null;
    _frameDiagnostics.stop();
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

  Color _paper(BuildContext context) {
    // Daytime paper preferences must not leave a bright reading surface among
    // dark controls when the application's scheduled/system theme changes.
    if (Theme.of(context).brightness == Brightness.dark) {
      return controller.paper == 'navy'
          ? const Color(0xFF172833)
          : Colors.black;
    }
    return switch (controller.paper) {
      'ivory' => const Color(0xFFFFF9EF),
      'green' => const Color(0xFFEFF5E6),
      'dark' => Colors.black,
      'navy' => const Color(0xFF172833),
      _ =>
        Theme.of(context).brightness == Brightness.dark
            ? Colors.black
            : Colors.white,
    };
  }

  Color _ink(BuildContext context) => _paper(context).computeLuminance() < .2
      ? const Color(0xFFF2EFE3)
      : Colors.black;

  Color? _verseHighlight(
    BuildContext context,
    String key, {
    bool search = false,
  }) => quranVerseStateColor(
    context,
    _paper(context),
    playing: audioVerseKey == key,
    selected: selected?.key == key || search,
    bookmarked: controller.bookmarks.containsKey(key),
    favorite: controller.favorites.containsKey(key),
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: false,
    onPopInvokedWithResult: (didPop, result) {
      if (!didPop) unawaited(_requestExit());
    },
    child: KeepReadingScreenOn(child: _surface()),
  );

  Widget _surface() => ListenableBuilder(
    listenable: Listenable.merge([
      controller,
      AppExperienceScope.maybeOf(context),
    ]),
    builder: (context, _) => ValueListenableBuilder(
      valueListenable: active,
      builder: (context, verse, _) {
        final chapter = repo.surah(surahId);
        final pageMode = controller.mode == QuranReadingMode.pages;
        final ayahMode = controller.mode == QuranReadingMode.ayah;
        final insets = MediaQuery.paddingOf(context);
        final side = insets.left > insets.right ? insets.left : insets.right;
        return ColoredBox(
          color: _paper(context),
          child: SafeArea(
            top: false,
            bottom: false,
            minimum: EdgeInsets.symmetric(horizontal: side),
            child: Padding(
              padding: EdgeInsets.only(bottom: _usesFullReadingSpace ? 0 : 78),
              child: Column(
                children: [
                  if (controlsVisible && ayahMode)
                    Material(
                      color: _paper(context),
                      elevation: 2,
                      child: _toolbar(context, chapter),
                    ),
                  Expanded(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Positioned.fill(
                          child: GestureDetector(
                            key: const ValueKey('quran-reading-surface'),
                            behavior: HitTestBehavior.opaque,
                            onTap: _toggleControls,
                            child: NotificationListener<UserScrollNotification>(
                              onNotification: (notification) {
                                if (notification.metrics.axis !=
                                        Axis.vertical ||
                                    controller.mode == QuranReadingMode.ayah)
                                  return false;
                                if (notification.direction ==
                                        ScrollDirection.reverse &&
                                    controlsVisible) {
                                  _hideControls();
                                } else if (notification.direction ==
                                    ScrollDirection.forward) {
                                  _revealControls();
                                }
                                return false;
                              },
                              child: pageMode
                                  ? QuranMushaf(
                                      showTajweed: controller.showTajweed,
                                      content: controller.content,
                                      repository: repo,
                                      page: fixedPage,
                                      selected:
                                          selected?.key ??
                                          (widget.highlight != null &&
                                                  fixedPage == widget.verse.page
                                              ? widget.verse.key
                                              : null),
                                      playing: audioVerseKey,
                                      onPage: _turnPage,
                                      onSelect: _selectPageVerse,
                                      onOptions: _options,
                                      bookmarks: controller.bookmarks.keys
                                          .toSet(),
                                      favorites: controller.favorites.keys
                                          .toSet(),
                                      direction: controller.pageDirection,
                                      paper: _paper(context),
                                      ink: _ink(context),
                                      fontFamily: controller.pageFont?.family,
                                      landscape:
                                          MediaQuery.orientationOf(context) ==
                                          Orientation.landscape,
                                    )
                                  : controller.mode ==
                                        QuranReadingMode.continuous
                                  ? _continuous(context, chapter)
                                  : _single(context, verse),
                            ),
                          ),
                        ),
                        if (controlsVisible && !ayahMode)
                          Align(
                            alignment: Alignment.topCenter,
                            child: Material(
                              color: _paper(context),
                              elevation: 2,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _toolbar(context, chapter),
                                  if (pageMode && selected != null)
                                    _selectionTools(context),
                                ],
                              ),
                            ),
                          ),
                        if (controlsVisible)
                          Align(
                            key: const ValueKey('quran-reader-bottom-controls'),
                            alignment: Alignment.bottomCenter,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (controlsVisible &&
                                    !pageMode &&
                                    selected != null)
                                  Material(
                                    color: _paper(context),
                                    elevation: 2,
                                    child: _selectionTools(context),
                                  ),
                                if (!playerHidden)
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      12,
                                      0,
                                      12,
                                      6,
                                    ),
                                    child: QuranReaderPlayer(
                                      media: controller.audio,
                                      repository: repo,
                                      surah: surahId,
                                      selected: selected,
                                      readingStart: verse,
                                      expanded: playerExpanded,
                                      onToggleExpanded: () => setState(
                                        () => playerExpanded = !playerExpanded,
                                      ),
                                      onReciter: () => _reciter(
                                        verse:
                                            selected != null ||
                                            controller.audio.current?.ayah !=
                                                null ||
                                            controller.audio.current == null,
                                      ),
                                      onHide: (_) =>
                                          setState(() => playerHidden = true),
                                    ),
                                  ),
                                Align(
                                  alignment: AlignmentDirectional.centerEnd,
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    child: ReadingDurationBadge(
                                      stopwatch: _readingTime,
                                      active: TickerMode.valuesOf(
                                        context,
                                      ).enabled,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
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
          onPressed: _requestExit,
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
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  key: const ValueKey('quran-surah-drawer'),
                  tooltip: context.tr(
                    'requested.surahsSaved',
                    fallback: 'السور والمحفوظات',
                  ),
                  onPressed: _surahDrawer,
                  icon: Icon(Icons.menu, size: 20, color: _ink(context)),
                ),
                const SizedBox(width: 4),
                Flexible(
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
              ],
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
          key: const ValueKey('quran-reader-search'),
          tooltip: context.quranLabel('بحث القرآن'),
          onPressed: () => Navigator.push<void>(
            context,
            MaterialPageRoute<void>(
              builder: (searchContext) => Scaffold(
                body: SafeArea(
                  child: QuranSearchPage(
                    controller: controller,
                    onRead: (verse, query) {
                      Navigator.pop(searchContext);
                      Navigator.push<void>(
                        context,
                        QuranReadingRoute(
                          builder: (_) => Scaffold(
                            body: SafeArea(
                              left: false,
                              right: false,
                              child: QuranReader(
                                controller: controller,
                                verse: verse,
                                highlight: query,
                                accountBuilder: widget.accountBuilder,
                                onFullscreenChanged: widget.onFullscreenChanged,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
          icon: Icon(Icons.search, color: _ink(context)),
        ),
        IconButton(
          tooltip: context.quranLabel('إعدادات القراءة'),
          onPressed: _settings,
          icon: Icon(Icons.settings_outlined, color: _ink(context)),
        ),
        if (widget.onConfirmReading != null)
          PopupMenuButton<String>(
            key: const ValueKey('khatma-reading-actions'),
            tooltip: widget.confirmReadingLabel,
            icon: Icon(Icons.bookmark_add_outlined, color: _ink(context)),
            onSelected: (value) {
              if (value == 'confirm') widget.onConfirmReading?.call();
              if (value == 'fullscreen') _setFullscreen(!fullscreen);
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                value: 'confirm',
                enabled: widget.canConfirmReading,
                child: Text(widget.confirmReadingLabel!),
              ),
              PopupMenuItem(
                value: 'fullscreen',
                child: Text(
                  context.quranLabel(
                    fullscreen ? 'إغلاق التكبير' : 'تكبير السورة',
                  ),
                ),
              ),
            ],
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
          style: qText(
            context,
            size: 12,
            color: quranReadingAccent(context, _paper(context)),
          ),
        ),
        const Spacer(),
        TextButton.icon(
          onPressed: () => _explanation(selected!),
          style: TextButton.styleFrom(
            foregroundColor: quranReadingAccent(context, _paper(context)),
          ),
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

  Future<void> _surahDrawer() => showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'إغلاق قائمة السور',
    transitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (dialogContext, _, _) => Align(
      alignment: AlignmentDirectional.centerStart,
      child: SizedBox(
        width: MediaQuery.sizeOf(dialogContext).width.clamp(0, 360),
        child: Material(
          color: AppPalette.of(context).surface,
          child: SafeArea(
            child: DefaultTabController(
              length: 3,
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.all(16),
                          child: Text(
                            context.tr(
                              'requested.surahsSaved',
                              fallback: 'السور والمحفوظات',
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'إغلاق',
                        onPressed: () => Navigator.pop(dialogContext),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  const TabBar(
                    tabs: [
                      Tab(text: 'السور'),
                      Tab(text: 'العلامات'),
                      Tab(text: 'المفضلة'),
                    ],
                  ),
                  Expanded(
                    child: TabBarView(
                      children: [
                        ListView.builder(
                          itemCount: repo.surahs.length,
                          itemBuilder: (context, index) {
                            final chapter = repo.surahs[index];
                            return ListTile(
                              title: Text(chapter.localizedTitle(context)),
                              onTap: () {
                                Navigator.pop(dialogContext);
                                _go(repo.byKey['${chapter.id}:1']!);
                              },
                            );
                          },
                        ),
                        for (final keys in [
                          controller.bookmarks.keys.toList(),
                          controller.favorites.keys.toList(),
                        ])
                          keys.isEmpty
                              ? Center(
                                  child: Text(
                                    context.tr(
                                      'requested.noSavedVerses',
                                      fallback: 'لا توجد آيات محفوظة',
                                    ),
                                  ),
                                )
                              : ListView(
                                  children: [
                                    for (final key in keys)
                                      if (repo.byKey[key] case final verse?)
                                        ListTile(
                                          title: Text(
                                            '${repo.surah(verse.surah).localizedName(context)} • ${verse.ayah}',
                                          ),
                                          subtitle: Text(
                                            verse.text,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          onTap: () {
                                            Navigator.pop(dialogContext);
                                            _go(verse);
                                          },
                                        ),
                                  ],
                                ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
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
            for (final section in [
              ('العلامات المرجعية', controller.bookmarks.keys.toList()),
              ('المفضلة', controller.favorites.keys.toList()),
            ])
              ExpansionTile(
                title: Text(section.$1),
                children: [
                  if (section.$2.isEmpty)
                    ListTile(
                      title: Text(
                        context.tr(
                          'requested.noSavedVerses',
                          fallback: 'لا توجد آيات محفوظة',
                        ),
                      ),
                    ),
                  for (final key in section.$2)
                    if (repo.byKey[key] case final saved?)
                      ListTile(
                        title: Text(
                          '${repo.surah(saved.surah).localizedName(context)} • ${saved.ayah}',
                        ),
                        subtitle: Text(
                          saved.text,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        onTap: () {
                          Navigator.pop(sheetContext);
                          _go(saved);
                        },
                      ),
                ],
              ),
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
        color: saved
            ? quranSavedVerseAccent(_paper(context), favorite: false)
            : _ink(context),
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
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: quranAyahMarkerGap(
                controller.fontSize + fontIncrease,
              ),
            ),
            child: QuranAyahOrnament(
              number: quranNumber(context, verse.ayah),
              size: quranAyahMarkerSize(controller.fontSize + fontIncrease + 8),
              color: quranReadingAccent(context, _paper(context)),
              ink: _ink(context),
            ),
          ),
        ),
      ],
    ),
    textDirection: TextDirection.rtl,
    textAlign: TextAlign.right,
    style: TextStyle(
      fontFamily: controller.scriptFont.family,
      fontSize: controller.fontSize + fontIncrease,
      fontWeight: FontWeight.w600,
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
              key: ValueKey('quran-verse-highlight-${verse.key}'),
              color: _verseHighlight(context, verse.key, search: highlighted),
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
            color: Color.alphaBlend(
              _verseHighlight(
                    context,
                    verse.key,
                    search:
                        widget.highlight != null &&
                        widget.verse.key == verse.key,
                  ) ??
                  Colors.transparent,
              _paper(context),
            ),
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
                      _versePlayButton(context, verse),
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
        builder: (context, _) {
          final favorite = controller.favorites.containsKey(verse.key);
          final bookmarked = controller.bookmarks.containsKey(verse.key);
          final surface = AppPalette.of(context).surface;
          final muted = AppPalette.of(context).muted;
          return SafeArea(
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
                      leading: Icon(
                        Icons.playlist_play,
                        color: AppPalette.of(context).tealHeading,
                      ),
                      title: Text(context.tr('quran.startReadingFrom')),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        _startReading(verse);
                      },
                    ),
                    ListTile(
                      leading: Icon(
                        Icons.play_arrow,
                        color: AppPalette.of(context).tealHeading,
                      ),
                      title: Text(context.quranLabel('استماع إلى الآية')),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        _toggleVerseAudio(verse);
                      },
                    ),
                    ListTile(
                      leading: Icon(
                        Icons.menu_book_outlined,
                        color: AppPalette.of(context).heading,
                      ),
                      title: Text(context.quranLabel('تفسير الآية')),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        _explanation(verse);
                      },
                    ),
                    ListTile(
                      leading: Icon(
                        Icons.description_outlined,
                        color: AppPalette.of(context).heading,
                      ),
                      title: Text(context.quranLabel('معاني الكلمات')),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        _explanation(verse, meanings: true);
                      },
                    ),
                    ListTile(
                      leading: Icon(
                        Icons.repeat,
                        color: AppPalette.of(context).tealHeading,
                      ),
                      title: Text(
                        context.quranLabel('استماع وتكرار نطاق آيات'),
                      ),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        chooseVerseRange(this.context, controller.audio, verse);
                      },
                    ),
                    ListTile(
                      leading: Icon(
                        Icons.headphones,
                        color: AppPalette.of(context).tealHeading,
                      ),
                      title: Text(context.quranLabel('اختيار قارئ الآيات')),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        _reciter(verse: true);
                      },
                    ),
                    ListTile(
                      key: const ValueKey('quran-option-favorite'),
                      leading: Icon(
                        favorite ? Icons.favorite : Icons.favorite_border,
                        color: favorite
                            ? quranSavedVerseAccent(surface, favorite: true)
                            : muted,
                      ),
                      title: Text(
                        favorite
                            ? context.quranLabel('إزالة من المفضلة')
                            : context.quranLabel('إضافة إلى المفضلة'),
                      ),
                      onTap: () => controller.toggleFavorite(verse.key),
                    ),
                    ListTile(
                      key: const ValueKey('quran-option-bookmark'),
                      leading: Icon(
                        bookmarked ? Icons.bookmark : Icons.bookmark_outline,
                        color: bookmarked
                            ? quranSavedVerseAccent(surface, favorite: false)
                            : muted,
                      ),
                      title: Text(
                        bookmarked
                            ? context.quranLabel('إزالة العلامة المرجعية')
                            : context.quranLabel('حفظ علامة مرجعية'),
                      ),
                      onTap: () => controller.toggleBookmark(verse.key),
                    ),
                    ListTile(
                      leading: Icon(
                        Icons.copy_outlined,
                        color: AppPalette.of(context).heading,
                      ),
                      title: Text(context.quranLabel('نسخ الآية')),
                      onTap: () async {
                        await Clipboard.setData(
                          ClipboardData(
                            text: ShareCardContent.quran(repo, [
                              verse.key,
                            ]).shareText,
                          ),
                        );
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
                      leading: Icon(
                        Icons.share_outlined,
                        color: AppPalette.of(context).heading,
                      ),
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
          );
        },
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
              readingSurah: surahId,
              readingStart: selected ?? active.value,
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
            child: QuranReadingSettings(controller: controller),
          ),
        ),
      ),
    );
    if (mounted) _revealControls();
  }
}

class QuranReadingSettings extends StatelessWidget {
  const QuranReadingSettings({super.key, required this.controller});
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
                            context.quranLabel('عاجي'),
                            const Color(0xFFFFF9EF),
                          ),
                          (
                            'green',
                            context.quranLabel('ورق مريح'),
                            const Color(0xFFEFF5E6),
                          ),
                          ('dark', context.quranLabel('داكن'), Colors.black),
                          (
                            'navy',
                            context.quranLabel('كحلي'),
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
                                        color:
                                            entry.$1 == 'dark' ||
                                                entry.$1 == 'navy'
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
