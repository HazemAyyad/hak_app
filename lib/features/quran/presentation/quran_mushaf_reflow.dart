import 'package:flutter/material.dart';

import '../../../core/localization/app_localization.dart';
import '../data/quran_content.dart';
import '../data/quran_divisions.dart';
import '../data/quran_repository.dart';
import 'quran_ornaments.dart';
import 'quran_script.dart';
import 'quran_widgets.dart';

/// Reflow the actual words of this physical page, including partial ayahs at
/// its boundaries. Using whole repository ayahs here would repeat or omit text.
class QuranMushafReflow extends StatefulWidget {
  const QuranMushafReflow({
    super.key,
    required this.data,
    required this.repository,
    required this.fontFamily,
    required this.fontSize,
    required this.paper,
    required this.ink,
    required this.onSelect,
    required this.onOptions,
    this.useUnicode = false,
    this.selected,
    this.playing,
    this.bookmarks = const {},
  });

  final MushafPageData data;
  final QuranRepository repository;
  final String fontFamily;
  final double fontSize;
  final Color paper, ink;
  final bool useUnicode;
  final String? selected, playing;
  final Set<String> bookmarks;
  final ValueChanged<QuranVerse> onSelect, onOptions;

  @override
  State<QuranMushafReflow> createState() => _QuranMushafReflowState();
}

class _QuranMushafReflowState extends State<QuranMushafReflow> {
  final scroll = ScrollController();

  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final first = widget.repository.byKey[widget.data.words.first.key]!;
    final accent = quranReadingAccent(context, widget.paper);
    final blocks = <Widget>[];
    var words = <MushafWord>[];
    void flush() {
      if (words.isEmpty) return;
      blocks.add(
        _ReflowParagraph(
          key: ValueKey(
            'mushaf-reflow-paragraph-${widget.data.page}-${words.first.key}-${words.first.position}',
          ),
          words: words,
          options: widget,
          accent: accent,
        ),
      );
      words = [];
    }

    for (final word in widget.data.words) {
      final verse = widget.repository.byKey[word.key]!;
      if (verse.ayah == 1 && word.position == 1) {
        flush();
        blocks.add(
          Padding(
            key: ValueKey('mushaf-reflow-surah-${verse.surah}'),
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: SizedBox(
              height: 48,
              child: QuranSurahOrnament(
                name: widget.repository.surah(verse.surah).name,
                color: accent,
                paper: widget.paper,
                ink: widget.ink,
              ),
            ),
          ),
        );
        if (verse.surah != 1 && verse.surah != 9) {
          blocks.add(
            Text(
              'بِسْمِ اللَّهِ الرَّحْمَٰنِ الرَّحِيمِ',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'AmiriQuran',
                fontSize: widget.fontSize,
                color: accent,
                height: 1.9,
              ),
            ),
          );
        }
      }
      words.add(word);
    }
    flush();

    return ColoredBox(
      color: widget.paper,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 6, 18, 2),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    '${context.tr('search.juz', args: {'number': quranNumber(context, first.juz)})} · '
                    '${context.tr('quran.hizbLabel', args: {'number': quranNumber(context, quranHizb(first))})}',
                    style: TextStyle(
                      fontFamily: 'QuranUI',
                      fontSize: 12,
                      color: accent,
                    ),
                  ),
                ),
                Text(
                  widget.repository.surah(first.surah).localizedName(context),
                  style: TextStyle(
                    fontFamily: 'QuranUI',
                    fontSize: 12,
                    color: widget.ink,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Scrollbar(
              controller: scroll,
              thumbVisibility: true,
              child: SingleChildScrollView(
                key: PageStorageKey('mushaf-reflow-scroll-${widget.data.page}'),
                controller: scroll,
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: blocks,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReflowParagraph extends StatefulWidget {
  const _ReflowParagraph({
    super.key,
    required this.words,
    required this.options,
    required this.accent,
  });
  final List<MushafWord> words;
  final QuranMushafReflow options;
  final Color accent;
  @override
  State<_ReflowParagraph> createState() => _ReflowParagraphState();
}

class _ReflowParagraphState extends State<_ReflowParagraph> {
  final targets = <String, GlobalKey>{};
  static final marker = RegExp(r'^[٠-٩۰-۹0-9]+$');

  void _revealSelected() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final key = widget.options.selected ?? widget.options.playing;
      final target = targets[key]?.currentContext?.findRenderObject();
      if (target != null) {
        Scrollable.of(context).position.ensureVisible(target, alignment: .15);
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _revealSelected();
  }

  @override
  void didUpdateWidget(_ReflowParagraph oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.options.selected != widget.options.selected ||
        oldWidget.options.playing != widget.options.playing) {
      _revealSelected();
    }
  }

  Widget _word(BuildContext context, MushafWord word, Set<String> firstWords) {
    final options = widget.options;
    final isMarker = marker.hasMatch(word.text.trim());
    final background = word.key == options.playing
        ? quranVerseHighlightColor(
            context,
            options.paper,
            QuranVerseHighlight.playing,
          )
        : word.key == options.selected
        ? quranVerseHighlightColor(
            context,
            options.paper,
            QuranVerseHighlight.selected,
          )
        : options.bookmarks.contains(word.key)
        ? quranVerseHighlightColor(
            context,
            options.paper,
            QuranVerseHighlight.saved,
          )
        : Colors.transparent;
    final target = firstWords.add(word.key)
        ? targets.putIfAbsent(word.key, GlobalKey.new)
        : null;
    return KeyedSubtree(
      key: ValueKey('mushaf-reflow-word-${word.key}-${word.position}'),
      child: GestureDetector(
        key: target,
        behavior: HitTestBehavior.opaque,
        onTap: () => options.onSelect(options.repository.byKey[word.key]!),
        onLongPress: () =>
            options.onOptions(options.repository.byKey[word.key]!),
        child: Semantics(
          label: word.text,
          button: true,
          child: ColoredBox(
            color: background,
            child: isMarker
                ? Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: quranAyahMarkerGap(options.fontSize),
                    ),
                    child: QuranAyahOrnament(
                      key: ValueKey('mushaf-reflow-marker-${word.key}'),
                      number: word.text,
                      size: quranAyahMarkerSize(options.fontSize),
                      color: widget.accent,
                      ink: options.ink,
                    ),
                  )
                : ExcludeSemantics(
                    child: Text.rich(
                      options.useUnicode
                          ? quranScriptSpan(
                              word.text,
                              fontFamily: options.fontFamily,
                            )
                          : TextSpan(text: word.glyph),
                      textDirection: TextDirection.rtl,
                      textScaler: TextScaler.noScaling,
                      softWrap: false,
                      style: TextStyle(
                        fontFamily: options.fontFamily,
                        fontFamilyFallback: options.useUnicode
                            ? const ['UthmanicHafs']
                            : null,
                        fontSize: options.fontSize,
                        fontWeight: FontWeight.w600,
                        height: 1.65,
                        color: options.ink,
                        shadows: quranPageInkShadows(
                          options.fontFamily,
                          options.ink,
                          options.fontSize,
                        ),
                      ),
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final firstWords = <String>{};
    final tokens = <Widget>[];
    for (var i = 0; i < widget.words.length; i++) {
      final word = widget.words[i];
      final group = <MushafWord>[word];
      // Keep each boundary in an atomic RTL group: preceding word, number,
      // following word. Equal padding centers the ornament between ayahs.
      while (i + 1 < widget.words.length &&
          marker.hasMatch(widget.words[i + 1].text.trim())) {
        group.add(widget.words[++i]);
        if (i + 1 < widget.words.length &&
            !marker.hasMatch(widget.words[i + 1].text.trim())) {
          group.add(widget.words[++i]);
        }
      }
      final children = [
        for (final member in group) _word(context, member, firstWords),
      ];
      tokens.add(
        group.length == 1
            ? children.single
            : FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  textDirection: TextDirection.rtl,
                  children: children,
                ),
              ),
      );
    }
    return Wrap(
      textDirection: TextDirection.rtl,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: widget.options.fontSize * .12,
      runSpacing: widget.options.fontSize * .18,
      children: tokens,
    );
  }
}
