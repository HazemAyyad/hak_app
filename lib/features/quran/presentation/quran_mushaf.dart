import '../../../core/localization/app_localization.dart';
import '../../../core/localization/ui_text.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../app_loading.dart';
import '../data/quran_content.dart';
import '../data/quran_controller.dart';
import '../data/quran_repository.dart';
import '../data/quran_divisions.dart';
import '../data/quran_font_appearance.dart';
import '../data/quran_page_downloads.dart';
import 'quran_page_viewport.dart';
import 'quran_mushaf_line.dart';
import 'quran_widgets.dart';

/// Page glyphs keep their source line grouping at every zoom/text scale.
class QuranMushaf extends StatefulWidget {
  const QuranMushaf({
    super.key,
    required this.content,
    required this.repository,
    required this.page,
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
    this.direction = QuranPageDirection.horizontal,
  });
  final QuranContent content;
  final QuranRepository repository;
  final int page;
  final String? selected;
  final String? playing;
  final Set<String> bookmarks;
  final QuranPageDirection direction;
  final ValueChanged<int> onPage;
  final ValueChanged<QuranVerse> onSelect, onOptions;
  final Color paper, ink;
  final QuranPageDownloads? downloads;
  final String? fontFamily;
  final bool showTajweed;
  @override
  State<QuranMushaf> createState() => _QuranMushafState();
}

class _QuranMushafState extends State<QuranMushaf> {
  late final PageController pages;
  late int current;
  final views = <(int, bool, QuranPageFont), Future<MushafPageData>>{};
  bool zoomed = false;
  @override
  void initState() {
    super.initState();
    current = widget.page;
    pages = PageController(initialPage: current - 1);
    _preloadNeighbors();
  }

  @override
  void didUpdateWidget(covariant QuranMushaf oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.page != current) {
      current = widget.page;
      zoomed = false;
      _preloadNeighbors();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !pages.hasClients) return;
        pages.jumpToPage(widget.page - 1);
      });
    } else if (oldWidget.paper != widget.paper ||
        oldWidget.showTajweed != widget.showTajweed ||
        oldWidget.fontFamily != widget.fontFamily) {
      _preloadNeighbors();
    }
  }

  QuranPageFont get _appearance =>
      _pageFontAppearance(widget.paper, widget.showTajweed);

  Future<MushafPageData> _page(int number) {
    final originalFont = widget.fontFamily == null;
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
      for (final number in [current - 1, current + 1]) {
        if (number >= 1 && number <= 604) _page(number).ignore();
      }
    });
  }

  @override
  void dispose() {
    pages.dispose();
    super.dispose();
  }

  void move(int delta) {
    final next = current + delta;
    if (next < 1 || next > 604) return;
    if (zoomed) setState(() => zoomed = false);
    pages.animateToPage(
      next - 1,
      duration: const Duration(milliseconds: 170),
      curve: Curves.easeOutCubic,
    );
  }

  Widget _viewport(int page, Widget child) => QuranPageViewport(
    key: ValueKey('mushaf-viewport-$page'),
    page: page,
    onSwipe: move,
    vertical: widget.direction == QuranPageDirection.vertical,
    onZoomChanged: (value) {
      if (mounted && page == current && zoomed != value) {
        setState(() => zoomed = value);
      }
    },
    child: child,
  );

  @override
  Widget build(BuildContext context) => PageView.builder(
    controller: pages,
    key: const ValueKey('quran-mushaf-pages'),
    scrollDirection: widget.direction == QuranPageDirection.vertical
        ? Axis.vertical
        : Axis.horizontal,
    physics: zoomed
        ? const NeverScrollableScrollPhysics()
        : const _MushafPagePhysics(),
    itemCount: 604,
    onPageChanged: (index) {
      // Parent-driven jumps already selected this page and verse.
      if (index + 1 == current) return;
      current = index + 1;
      zoomed = false;
      views.removeWhere((key, _) => (key.$1 - current).abs() > 2);
      widget.onPage(current);
      _preloadNeighbors();
    },
    itemBuilder: (context, index) => FutureBuilder<MushafPageData>(
      key: ValueKey((index, widget.fontFamily == null, _appearance)),
      future: _page(index + 1),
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
                      index + 1,
                      widget.fontFamily == null,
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
        return _viewport(
          index + 1,
          LayoutBuilder(
            builder: (context, constraints) {
              return MushafCanvas(
                size: constraints.biggest,
                data: snapshot.data!,
                repository: widget.repository,
                selected: widget.selected,
                playing: widget.playing,
                bookmarks: widget.bookmarks,
                paper: widget.paper,
                ink: widget.ink,
                fontFamily: widget.fontFamily,
                showTajweed: widget.showTajweed,
                onSelect: widget.onSelect,
                onOptions: widget.onOptions,
              );
            },
          ),
        );
      },
    ),
  );
}

class _MushafPagePhysics extends ScrollPhysics {
  const _MushafPagePhysics({super.parent});

  @override
  _MushafPagePhysics applyTo(ScrollPhysics? ancestor) =>
      _MushafPagePhysics(parent: buildParent(ancestor));

  @override
  SpringDescription get spring =>
      SpringDescription.withDampingRatio(mass: .35, stiffness: 260, ratio: 1);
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
    this.size = const Size(560, 840),
  });
  final Size size;
  final MushafPageData data;
  final QuranRepository repository;
  final String? selected;
  final String? playing;
  final Set<String> bookmarks;
  final Color paper, ink;
  final bool showTajweed;
  final String? fontFamily;
  final ValueChanged<QuranVerse> onSelect, onOptions;

  @override
  Widget build(BuildContext context) {
    final lines = <int, List<MushafWord>>{};
    final headings = <int, QuranSurah>{};
    final basmala = <int>{};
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
        if (headerLine > 0) headings[headerLine] = chapter;
        if (chapter.id != 1 && chapter.id != 9) basmala.add(word.line - 1);
      }
    }
    final opening = data.page <= 2;
    // The opening pages have a centered shorter block in the source layout.
    final lastLine = opening ? lines.keys.reduce((a, b) => a > b ? a : b) : 15;
    final dark = paper.computeLuminance() < .2;
    final textInk = dark ? const Color(0xFFF2EFE3) : const Color(0xFF17150F);
    final accent = quranReadingAccent(context, paper);
    final face =
        fontFamily ??
        MushafPageData.fontFor(
          data.page,
          _pageFontAppearance(paper, showTajweed),
        );
    final decoratedOpening = data.words.any(
      (word) => word.position == 1 && repository.byKey[word.key]!.ayah == 1,
    );
    final firstLine = decoratedOpening && headings[1]?.id == firstChapter.id
        ? 2
        : 1;
    final pageLines = Column(
      children: [
        for (int line = firstLine; line <= lastLine; line++)
          Expanded(
            child: headings.containsKey(line)
                ? _heading(headings[line]!, textInk, accent)
                : basmala.contains(line)
                ? Center(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ',
                        textDirection: TextDirection.rtl,
                        style: TextStyle(
                          fontFamily: 'AmiriQuran',
                          fontSize: opening ? 36 : 29,
                          color: accent,
                        ),
                      ),
                    ),
                  )
                : _line(lines[line] ?? [], opening ? 44 : 35, face, textInk),
          ),
      ],
    );
    return MediaQuery.withNoTextScaling(
      child: SizedBox(
        width: size.width,
        height: size.height,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: paper,
            border: Border.all(color: textInk.withValues(alpha: .14)),
          ),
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
                        textAlign: TextAlign.start,
                        style: TextStyle(
                          fontFamily: 'QuranUI',
                          fontSize: 12,
                          color: accent,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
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
                    const SizedBox(width: 8),
                    Expanded(
                      child:
                          firstVerse.ayah == 1 && data.words.first.position == 1
                          ? const SizedBox.shrink()
                          : Text(
                              firstChapter.localizedName(context),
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
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    if (!decoratedOpening) {
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: pageLines,
                      );
                    }
                    final width = constraints.maxWidth,
                        height = constraints.maxHeight;
                    return Stack(
                      fit: StackFit.expand,
                      children: [
                        _frame(dark, accent),
                        Positioned(
                          top: height * 65 / 840,
                          height: height * 65 / 840,
                          left: width * 130 / 560,
                          right: width * 130 / 560,
                          child: Center(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'سُورَةُ ${firstChapter.name}',
                                key: ValueKey(
                                  'mushaf-surah-heading-${firstChapter.id}',
                                ),
                                textDirection: TextDirection.rtl,
                                style: TextStyle(
                                  fontFamily: 'AmiriQuran',
                                  fontSize: 33,
                                  color: textInk,
                                ),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          top: height * 143 / 840,
                          bottom: height * 61 / 840,
                          left: width * 58 / 560,
                          right: width * 58 / 560,
                          child: pageLines,
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _frame(bool dark, Color accent) {
    final frame = Image.asset(
      'assets/quran/mushaf_frame.png',
      key: ValueKey('mushaf-opening-frame-${data.page}'),
      fit: BoxFit.fill,
      excludeFromSemantics: true,
    );
    if (!dark) return frame;
    final matrix = <double>[];
    // Make the pale paper of the frame match the page, with a visible border.
    for (final (background, ornament) in [
      (paper.r, accent.r),
      (paper.g, accent.g),
      (paper.b, accent.b),
    ]) {
      final range = background - ornament;
      matrix.addAll([
        range * .2126,
        range * .7152,
        range * .0722,
        0,
        ornament * 255,
      ]);
    }
    matrix.addAll([0, 0, 0, 1, 0]);
    return ColorFiltered(colorFilter: ColorFilter.matrix(matrix), child: frame);
  }

  Widget _heading(QuranSurah chapter, Color ink, Color accent) => Container(
    key: ValueKey('mushaf-surah-heading-${chapter.id}'),
    margin: const EdgeInsets.symmetric(vertical: 2),
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: accent.withValues(alpha: .10),
      border: Border.all(color: accent),
    ),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        'سُورَةُ ${chapter.name}',
        textDirection: TextDirection.rtl,
        style: TextStyle(fontFamily: 'AmiriQuran', color: ink, fontSize: 26),
      ),
    ),
  );

  Widget _line(
    List<MushafWord> words,
    double fontSize,
    String face,
    Color ink,
  ) {
    if (words.isEmpty) return const SizedBox();
    return QuranMushafLine(
      key: ValueKey('mushaf-line-${data.page}-${words.first.line}'),
      words: words,
      fontFamily: face,
      ink: ink,
      useUnicode: fontFamily != null,
      fontSize: fontSize,
      centered: data.page <= 2,
      selected: selected,
      playing: playing,
      bookmarks: bookmarks,
      repository: repository,
      onSelect: onSelect,
      onOptions: onOptions,
    );
  }
}
