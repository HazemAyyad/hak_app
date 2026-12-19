import 'dart:async';

import '../../../core/localization/app_localization.dart';
import '../../../core/localization/ui_text.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:flutter/services.dart';

import '../../../app_loading.dart';
import '../data/quran_content.dart';
import '../data/quran_controller.dart';
import '../data/quran_repository.dart';
import '../data/quran_divisions.dart';
import '../data/quran_font_appearance.dart';
import '../data/quran_page_downloads.dart';
import '../../../startup/offline_content.dart';
import '../../../startup/offline_downloads_page.dart';
import 'quran_page_viewport.dart';
import 'quran_prepared_surface.dart';
import 'quran_mushaf_line.dart';
import 'quran_mushaf_reflow.dart';
import 'quran_ornaments.dart';
import 'quran_widgets.dart';

/// Page glyphs keep their source line grouping at every zoom/text scale.
class QuranMushaf extends StatefulWidget {
  const QuranMushaf({
    super.key,
    required this.content,
    required this.repository,
    required this.page,
    this.firstPage = 1,
    this.lastPage = 604,
    required this.selected,
    required this.onPage,
    required this.onSelect,
    required this.onOptions,
    required this.paper,
    required this.ink,
    this.downloads,
    this.fontFamily,
    this.showTajweed = true,
    this.playing,
    this.bookmarks = const {},
    this.favorites = const {},
    this.direction = QuranPageDirection.horizontal,
    this.landscape = false,
    this.reflow = false,
    this.reflowFontSize = 30,
  }) : assert(firstPage >= 1 && lastPage <= 604 && firstPage <= lastPage),
       assert(page >= firstPage && page <= lastPage);
  final QuranContent content;
  final QuranRepository repository;
  final int page, firstPage, lastPage;
  final String? selected;
  final String? playing;
  final Set<String> bookmarks, favorites;
  final QuranPageDirection direction;
  final ValueChanged<int> onPage;
  final ValueChanged<QuranVerse> onSelect, onOptions;
  final Color paper, ink;
  final QuranPageDownloads? downloads;
  final String? fontFamily;
  final bool showTajweed;
  final bool landscape, reflow;
  final double reflowFontSize;
  @override
  State<QuranMushaf> createState() => _QuranMushafState();
}

class _QuranMushafState extends State<QuranMushaf> {
  static const _display = MethodChannel(
    'com.haqfoundation.haq_app/mushaf_display',
  );
  static final _visibleReaders = <_QuranMushafState>{};
  late final PageController pages;
  late final QuranSheetRasterQueue rasterQueue;
  final zoomedSheets = <int>{};
  late int current;
  final views = <(int, bool, QuranPageFont), Future<MushafPageData>>{};
  final canvases = <int, MushafCanvas>{};
  int get preparedRadius => widget.landscape || widget.reflow ? 1 : 3;
  final preparedSheets = ValueNotifier<Set<int>>({});
  ValueNotifier<bool>? scrolling;
  bool warming = false;
  bool warmScheduled = false;

  bool _includesPage(int number) =>
      number >= widget.firstPage && number <= widget.lastPage;

  @override
  void initState() {
    super.initState();
    if (widget.content.mushaf.assets == null) {
      OfflineContent.instance.initialize().ignore();
    }
    current = widget.page;
    pages = PageController(initialPage: current - widget.firstPage);
    rasterQueue = QuranSheetRasterQueue(pages, firstPage: widget.firstPage);
    preparedSheets.value = {
      current - 1,
      current,
      current + 1,
    }.where(_includesPage).toSet();
    _preloadNeighbors();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _setDisplayActive(TickerMode.valuesOf(context).enabled);
  }

  void _setDisplayActive(bool active) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    final wasActive = _visibleReaders.isNotEmpty;
    if (active) {
      _visibleReaders.add(this);
    } else {
      _visibleReaders.remove(this);
    }
    final isActive = _visibleReaders.isNotEmpty;
    if (isActive != wasActive) {
      unawaited(
        _display
            .invokeMethod<void>('setActive', isActive)
            .onError<MissingPluginException>((_, _) {}),
      );
    }
  }

  @override
  void didUpdateWidget(covariant QuranMushaf oldWidget) {
    super.didUpdateWidget(oldWidget);
    final rotated = oldWidget.landscape != widget.landscape;
    if (rotated) {
      // Rebuild the visible sheet first. Offscreen sheets can wait for idle
      // frames so Android does not keep showing the resized old buffer.
      canvases.clear();
      zoomedSheets.clear();
      preparedSheets.value = {widget.page};
    }
    if (widget.page != current) {
      current = widget.page;
      _trimPreparedWindow();
      _preloadNeighbors();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !pages.hasClients) return;
        pages.jumpToPage(widget.page - widget.firstPage);
      });
    } else if (rotated ||
        oldWidget.paper != widget.paper ||
        oldWidget.showTajweed != widget.showTajweed ||
        oldWidget.fontFamily != widget.fontFamily) {
      _preloadNeighbors();
    }
  }

  QuranPageFont get _appearance =>
      _pageFontAppearance(widget.paper, widget.showTajweed);

  bool get _needsDownload =>
      widget.content.mushaf.assets == null &&
      !OfflineContent.instance.ready(OfflinePack.mushaf);

  String? get _fontFamily =>
      widget.fontFamily ?? (_needsDownload ? 'UthmanicHafs' : null);

  Future<MushafPageData> _page(int number) {
    final originalFont = _fontFamily == null;
    final appearance = _appearance;
    final key = (number, originalFont, appearance);
    return views.putIfAbsent(key, () {
      final variant = originalFont && appearance != QuranPageFont.original;
      final page = widget.content.page(
        number,
        widget.repository,
        originalFont: originalFont && !variant,
      );
      final ready = variant
          ? (
              page,
              widget.content.pageFont(number, appearance: appearance),
            ).wait.then((result) => result.$1)
          : page;
      late final Future<MushafPageData> request;
      request = ready.then((data) {
        // A prefetched page can paint immediately when it enters the viewport.
        if (views[key] == request) views[key] = SynchronousFuture(data);
        return data;
      });
      return request;
    });
  }

  void _preloadNeighbors() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (pages.hasClients && scrolling == null) {
        scrolling = pages.position.isScrollingNotifier
          ..addListener(_onScrollingChanged);
      }
      for (final number in [
        current - 1,
        current + 1,
        current - 2,
        current + 2,
      ]) {
        if (_includesPage(number)) _page(number).ignore();
      }
      _scheduleWarmSheet();
    });
  }

  void _trimPreparedWindow() {
    bool outside(int number) => (number - current).abs() > preparedRadius;
    views.removeWhere((key, _) => outside(key.$1));
    canvases.removeWhere((number, _) => outside(number));
    zoomedSheets.removeWhere(outside);
    preparedSheets.value = preparedSheets.value
        .where((number) => !outside(number))
        .toSet();
  }

  void _onScrollingChanged() {
    if (scrolling?.value == false) {
      _scheduleWarmSheet();
      rasterQueue.resume();
    }
  }

  void _scheduleWarmSheet() {
    if (!mounted || warming || warmScheduled) return;
    warmScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      warmScheduled = false;
      if (mounted) _warmSheet();
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _warmSheet() async {
    if (!pages.hasClients || scrolling?.value == true) return;
    int? next;
    for (
      var distance = 0;
      distance <= preparedRadius && next == null;
      distance++
    ) {
      for (final number in {current + distance, current - distance}) {
        if (_includesPage(number) && !preparedSheets.value.contains(number)) {
          next = number;
          break;
        }
      }
    }
    if (next == null) return;
    warming = true;
    try {
      await _page(next);
      if (mounted &&
          scrolling?.value != true &&
          (next - current).abs() <= preparedRadius) {
        // Enable one complete offscreen sheet per idle frame. Its paragraphs
        // and layout are retained, rather than only caching downloaded data.
        preparedSheets.value = {...preparedSheets.value, next};
      }
    } catch (_) {
      // The visible page retains its ordinary error/retry UI. Avoid repeatedly
      // retrying a failed offscreen page while this window remains active.
      if (mounted && (next - current).abs() <= preparedRadius) {
        preparedSheets.value = {...preparedSheets.value, next};
      }
    } finally {
      warming = false;
    }
    if (mounted && scrolling?.value != true) _scheduleWarmSheet();
  }

  @override
  void dispose() {
    _setDisplayActive(false);
    rasterQueue.dispose();
    scrolling?.removeListener(_onScrollingChanged);
    preparedSheets.dispose();
    pages.dispose();
    super.dispose();
  }

  Widget _viewport(int page, Widget child) => QuranPageViewport(
    key: ValueKey('mushaf-viewport-$page'),
    page: page,
    pageController: pages,
    vertical: widget.direction == QuranPageDirection.vertical,
    onZoomChanged: (zoomed) {
      if (!mounted) return;
      setState(() {
        if (zoomed) {
          zoomedSheets.add(page);
        } else {
          zoomedSheets.remove(page);
        }
      });
    },
    child: child,
  );

  Widget _preparedSurface(MushafCanvas canvas) => QuranPreparedSurface(
    key: ValueKey('mushaf-raster-${canvas.data.page}'),
    queue: rasterQueue,
    page: canvas.data.page,
    enabled:
        (canvas.data.page - current).abs() <= 2 &&
        !zoomedSheets.contains(canvas.data.page),
    child: canvas,
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: OfflineContent.instance,
    builder: (context, _) => Column(
      children: [
        if (_needsDownload && widget.fontFamily == null)
          TextButton.icon(
            onPressed: () => openOfflineDownloads(context),
            icon: const Icon(Icons.download_outlined),
            label: Text(
              offlineLabel(
                context,
                'تنزيل المصحف المصوّر',
                'Download Mushaf pages',
                'Mushaf sayfalarını indir',
              ),
            ),
          ),
        Expanded(child: _pages(context)),
      ],
    ),
  );

  Widget _pages(BuildContext context) => PageView.builder(
    controller: pages,
    key: const ValueKey('quran-mushaf-pages'),
    // Lay out adjacent sheets before the next drag, in addition to loading
    // their data/fonts. This keeps cold paragraph layout off the first swipe.
    allowImplicitScrolling: true,
    // Keep neighboring sheets ready while bounding work on the larger layout.
    scrollCacheExtent: ScrollCacheExtent.viewport(preparedRadius.toDouble()),
    // Wide pages scroll vertically, leaving horizontal swipes for page turns.
    scrollDirection:
        !widget.landscape &&
            !widget.reflow &&
            widget.direction == QuranPageDirection.vertical
        ? Axis.vertical
        : Axis.horizontal,
    physics: widget.landscape || widget.reflow
        ? const PageScrollPhysics()
        : const _MushafPagePhysics(),
    itemCount: widget.lastPage - widget.firstPage + 1,
    onPageChanged: (index) {
      // Parent-driven jumps already selected this page and verse.
      final number = widget.firstPage + index;
      if (number == current) return;
      current = number;
      _trimPreparedWindow();
      widget.onPage(current);
      _preloadNeighbors();
    },
    itemBuilder: (context, index) {
      final number = widget.firstPage + index;
      return _IdleMushafSheet(
        key: ValueKey((number, widget.landscape)),
        controller: pages,
        index: index,
        page: number,
        prepared: preparedSheets,
        child: Builder(
          builder: (context) => FutureBuilder<MushafPageData>(
            key: ValueKey((number, _fontFamily == null, _appearance)),
            future: _page(number),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        context.quranLabel('تعذّر فتح صفحة المصحف'),
                        style: qText(context, size: 16),
                      ),
                      QPrimaryButton(
                        label: context.quranLabel('إعادة المحاولة'),
                        onTap: () => setState(() {
                          views.remove((
                            number,
                            _fontFamily == null,
                            _appearance,
                          ));
                        }),
                      ),
                    ],
                  ),
                );
              }
              if (!snapshot.hasData) {
                return AppLoadingSkeleton(
                  label: context.quranLabel('جارٍ تحميل صفحة المصحف'),
                  lines: 10,
                );
              }
              if (widget.reflow) {
                return QuranMushafReflow(
                  key: ValueKey('mushaf-reflow-$number'),
                  data: snapshot.data!,
                  repository: widget.repository,
                  fontFamily:
                      _fontFamily ??
                      MushafPageData.fontFor(number, _appearance),
                  fontSize: widget.reflowFontSize,
                  paper: widget.paper,
                  ink: widget.ink,
                  useUnicode: _fontFamily != null,
                  selected: widget.selected,
                  playing: widget.playing,
                  bookmarks: widget.bookmarks,
                  favorites: widget.favorites,
                  onSelect: widget.onSelect,
                  onOptions: widget.onOptions,
                );
              }
              final sheet = LayoutBuilder(
                builder: (context, constraints) {
                  final data = snapshot.data!;
                  final keys = data.words.map((word) => word.key).toSet();
                  final selected = keys.contains(widget.selected)
                      ? widget.selected
                      : null;
                  final playing = keys.contains(widget.playing)
                      ? widget.playing
                      : null;
                  final bookmarks = widget.bookmarks.intersection(keys);
                  final favorites = widget.favorites.intersection(keys);
                  final cached = canvases[number];
                  // Remembering the current position notifies the reader while a
                  // turn can still be settling. Preserve the already-shaped sheet
                  // when those notifications do not change its actual appearance.
                  if (cached != null &&
                      identical(cached.data, data) &&
                      identical(cached.repository, widget.repository) &&
                      cached.size == constraints.biggest &&
                      cached.selected == selected &&
                      cached.playing == playing &&
                      setEquals(cached.bookmarks, bookmarks) &&
                      setEquals(cached.favorites, favorites) &&
                      cached.paper == widget.paper &&
                      cached.ink == widget.ink &&
                      cached.fontFamily == _fontFamily &&
                      cached.showTajweed == widget.showTajweed) {
                    return widget.landscape ? cached : _preparedSurface(cached);
                  }
                  final canvas = canvases[number] = MushafCanvas(
                    size: constraints.biggest,
                    data: data,
                    repository: widget.repository,
                    selected: selected,
                    playing: playing,
                    bookmarks: Set.unmodifiable(bookmarks),
                    favorites: Set.unmodifiable(favorites),
                    paper: widget.paper,
                    ink: widget.ink,
                    fontFamily: _fontFamily,
                    showTajweed: widget.showTajweed,
                    onSelect: (verse) => widget.onSelect(verse),
                    onOptions: (verse) => widget.onOptions(verse),
                  );
                  return widget.landscape ? canvas : _preparedSurface(canvas);
                },
              );
              if (!widget.landscape) return _viewport(number, sheet);
              return LayoutBuilder(
                builder: (context, constraints) {
                  const pageWidth = 400.0;
                  const pageHeight = 760.0;
                  final width = constraints.maxWidth * .90;
                  return SingleChildScrollView(
                    key: PageStorageKey('mushaf-landscape-$number'),
                    child: Center(
                      child: SizedBox(
                        width: width,
                        height: width * pageHeight / pageWidth,
                        child: FittedBox(
                          child: SizedBox(
                            width: pageWidth,
                            height: pageHeight,
                            child: sheet,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      );
    },
  );
}

/// Render the bounded preparation window gradually, while always allowing a
/// visible sheet through even if fast gestures outrun the idle preparation.
class _IdleMushafSheet extends StatefulWidget {
  const _IdleMushafSheet({
    super.key,
    required this.controller,
    required this.index,
    required this.page,
    required this.prepared,
    required this.child,
  });
  final PageController controller;
  final int index, page;
  final ValueListenable<Set<int>> prepared;
  final Widget child;
  @override
  State<_IdleMushafSheet> createState() => _IdleMushafSheetState();
}

class _IdleMushafSheetState extends State<_IdleMushafSheet> {
  bool ready = false;
  bool get canPrepare =>
      !widget.controller.hasClients ||
      widget.prepared.value.contains(widget.page) ||
      (widget.index - (widget.controller.page ?? widget.controller.initialPage))
              .abs() <
          1;

  @override
  void initState() {
    super.initState();
    ready = canPrepare;
    if (!ready) {
      widget.controller.addListener(_check);
      widget.prepared.addListener(_check);
    }
  }

  void _check() {
    if (!ready && canPrepare && mounted) {
      widget.controller.removeListener(_check);
      widget.prepared.removeListener(_check);
      setState(() => ready = true);
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_check);
    widget.prepared.removeListener(_check);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ready ? widget.child : const SizedBox.expand();
}

class _MushafPagePhysics extends ScrollPhysics {
  const _MushafPagePhysics({super.parent});

  @override
  _MushafPagePhysics applyTo(ScrollPhysics? ancestor) =>
      _MushafPagePhysics(parent: buildParent(ancestor));

  // The viewport forwards a single gesture stream to the scroll position;
  // a second PageView recognizer would compete with pinch zoom.
  @override
  bool get allowUserScrolling => false;

  @override
  SpringDescription get spring =>
      // Settle promptly after release, without overshooting the next sheet.
      SpringDescription.withDampingRatio(mass: 1, stiffness: 2500, ratio: 1);
}

QuranPageFont _pageFontAppearance(Color paper, bool showTajweed) => !showTajweed
    ? QuranPageFont.monochrome
    : paper.computeLuminance() < .2
    ? QuranPageFont.dark
    : QuranPageFont.original;

class MushafCanvas extends StatelessWidget {
  const MushafCanvas({
    super.key,
    required this.data,
    required this.repository,
    required this.selected,
    required this.paper,
    required this.ink,
    required this.onSelect,
    required this.onOptions,
    this.showTajweed = true,
    this.fontFamily,
    this.playing,
    this.bookmarks = const {},
    this.favorites = const {},
    this.size = const Size(560, 840),
  });
  final Size size;
  final MushafPageData data;
  final QuranRepository repository;
  final String? selected;
  final String? playing;
  final Set<String> bookmarks, favorites;
  final Color paper, ink;
  final bool showTajweed;
  final String? fontFamily;
  final ValueChanged<QuranVerse> onSelect, onOptions;

  @override
  Widget build(BuildContext context) {
    final lines = <int, List<MushafWord>>{};
    final headings = <int, QuranSurah>{};
    final basmala = <int>{};
    final sharedHeading = <int, QuranSurah>{};
    final firstChapter = repository.surah(
      repository.byKey[data.words.first.key]!.surah,
    );
    final firstVerse = repository.byKey[data.words.first.key]!;
    for (final word in data.words) {
      lines.putIfAbsent(word.line, () => []).add(word);
      final verse = repository.byKey[word.key]!;
      if (verse.ayah == 1 && word.position == 1 && word.line > 1) {
        final chapter = repository.surah(verse.surah);
        final headerLine = chapter.id == 1 || chapter.id == 9
            ? word.line - 1
            : word.line - 2;
        if (headerLine > 0 && !lines.containsKey(headerLine)) {
          headings[headerLine] = chapter;
        } else {
          sharedHeading[word.line - 1] = chapter;
        }
        if (chapter.id != 1 && chapter.id != 9) basmala.add(word.line - 1);
      }
    }
    final opening = data.page <= 2;
    // The opening pages have a centered shorter block in the source layout.
    final lastLine = opening ? lines.keys.reduce((a, b) => a > b ? a : b) : 15;
    final dark = paper.computeLuminance() < .2;
    final textInk = dark ? const Color(0xFFF7F7F2) : Colors.black;
    final accent = quranReadingAccent(context, paper);
    final face =
        fontFamily ??
        MushafPageData.fontFor(
          data.page,
          _pageFontAppearance(paper, showTajweed),
        );
    final pageLines = Column(
      children: [
        for (int line = 1; line <= lastLine; line++)
          if (headings.containsKey(line))
            SizedBox(
              height: (size.height / 16).clamp(27.0, 54.0),
              child: _heading(headings[line]!, textInk, accent),
            )
          else if (basmala.contains(line)) ...[
            if (sharedHeading[line] case final chapter?)
              SizedBox(
                height: (size.height / 18).clamp(24.0, 48.0),
                child: _heading(chapter, textInk, accent),
              ),
            SizedBox(
              height: (size.height / 13).clamp(32.0, 70.0),
              child: Center(
                child: FractionallySizedBox(
                  widthFactor: .57,
                  heightFactor: .72,
                  child: FittedBox(
                    child: Text(
                      'بِسْــــمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيــــمِ',
                      semanticsLabel: 'بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ',
                      textDirection: TextDirection.rtl,
                      style: TextStyle(
                        fontFamily: 'AmiriQuran',
                        fontSize: 36,
                        height: 1.55,
                        color: textInk,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ] else
            Expanded(
              child: _line(
                lines[line] ?? [],
                opening ? 44 : 35,
                face,
                textInk,
                accent,
              ),
            ),
      ],
    );
    return MediaQuery.withNoTextScaling(
      child: SizedBox(
        width: size.width,
        height: size.height,
        child: DecoratedBox(
          decoration: BoxDecoration(color: paper),
          child: Column(
            children: [
              Padding(
                key: ValueKey('mushaf-metadata-${data.page}'),
                padding: const EdgeInsets.fromLTRB(10, 6, 10, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${context.tr('search.juz', args: {'number': quranNumber(context, firstVerse.juz)}, fallback: 'الجزء {number}')} · '
                        '${context.tr('quran.hizbLabel', args: {'number': quranNumber(context, quranHizb(firstVerse))}, fallback: 'الحزب {number}')}',
                        style: TextStyle(
                          fontFamily: 'QuranUI',
                          fontSize: 12,
                          color: accent,
                        ),
                      ),
                    ),
                    Text(
                      context.tr(
                        'quran.pageLabel',
                        args: {'page': quranNumber(context, data.page)},
                      ),
                      style: TextStyle(
                        fontFamily: 'QuranUI',
                        fontSize: 12,
                        color: accent,
                      ),
                    ),
                    Expanded(
                      child: Text(
                        firstVerse.ayah == 1 && data.words.first.position == 1
                            ? ''
                            : firstChapter.localizedName(context),
                        textAlign: TextAlign.end,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'QuranUI',
                          fontSize: 12,
                          color: textInk,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 16),
                  child: RepaintBoundary(child: pageLines),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _heading(QuranSurah chapter, Color ink, Color accent) => Padding(
    key: ValueKey('mushaf-surah-heading-${chapter.id}'),
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: QuranSurahOrnament(
      surah: chapter.id,
      color: accent,
      paper: paper,
      ink: ink,
    ),
  );

  Widget _line(
    List<MushafWord> words,
    double fontSize,
    String face,
    Color ink,
    Color ornamentColor,
  ) {
    if (words.isEmpty) return const SizedBox();
    return QuranMushafLine(
      key: ValueKey('mushaf-line-${data.page}-${words.first.line}'),
      words: words,
      fontFamily: face,
      ink: ink,
      ornamentColor: ornamentColor,
      paper: paper,
      useUnicode: fontFamily != null,
      fontSize: fontSize,
      centered: data.page <= 2,
      selected: selected,
      playing: playing,
      bookmarks: bookmarks,
      favorites: favorites,
      repository: repository,
      onSelect: onSelect,
      onOptions: onOptions,
    );
  }
}
