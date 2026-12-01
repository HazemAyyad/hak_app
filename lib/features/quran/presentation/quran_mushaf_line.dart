import '../../../core/localization/app_localization.dart';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../data/quran_content.dart';
import '../data/quran_repository.dart';
import 'quran_widgets.dart';
import 'quran_script.dart';
import 'quran_ornaments.dart';

/// A complete physical line scales together; words never wrap or get clipped.
/// Glyph measurement is reused when only the selected ayah changes.
class QuranMushafLine extends StatefulWidget {
  const QuranMushafLine({
    super.key,
    required this.words,
    required this.fontFamily,
    required this.fontSize,
    required this.centered,
    required this.selected,
    required this.repository,
    required this.onSelect,
    required this.onOptions,
    this.useUnicode = false,
    this.playing,
    this.bookmarks = const {},
    this.ink = const Color(0xFF17150F),
    this.ornamentColor,
    this.paper = qCream,
  });
  final List<MushafWord> words;
  final String fontFamily;
  final String? selected;
  final String? playing;
  final Set<String> bookmarks;
  final Color ink;
  final Color paper;
  final Color? ornamentColor;
  final double fontSize;
  final bool centered;
  final QuranRepository repository;
  final bool useUnicode;
  final ValueChanged<QuranVerse> onSelect, onOptions;

  @override
  State<QuranMushafLine> createState() => _QuranMushafLineState();
}

class _QuranMushafLineState extends State<QuranMushafLine> {
  List<String>? glyphs;
  String? family;
  double? fontSize;
  double naturalWidth = 0;
  TextStyle? measuredStyle;
  final painters = <TextPainter?>[];
  bool _isAyahMarker(MushafWord word) =>
      RegExp(r'^[٠-٩۰-۹0-9]+$').hasMatch(word.text.trim());

  TextStyle get style => TextStyle(
    inherit: false,
    fontFamily: widget.fontFamily,
    // Amiri lacks the Quranic U+065E mark present in the QPC word source.
    // Keep the source text intact and cover that cluster with the bundled face.
    fontFamilyFallback: widget.useUnicode ? const ['UthmanicHafs'] : null,
    fontSize: widget.fontSize,
    fontWeight: FontWeight.w600,
    letterSpacing: 0,
    height: 1.3,
    color: widget.ink,
    shadows: quranPageInkShadows(
      widget.fontFamily,
      widget.ink,
      widget.fontSize,
    ),
  );

  void _measure() {
    final current = widget.words
        .map((word) => widget.useUnicode ? word.text : word.glyph)
        .toList();
    if (family == widget.fontFamily &&
        fontSize == widget.fontSize &&
        measuredStyle == style &&
        listEquals(glyphs, current)) {
      return;
    }
    glyphs = current;
    family = widget.fontFamily;
    fontSize = widget.fontSize;
    measuredStyle = style;
    for (final painter in painters) {
      painter?.dispose();
    }
    painters.clear();
    naturalWidth = 0;
    for (final (index, glyph) in current.indexed) {
      if (_isAyahMarker(widget.words[index])) {
        naturalWidth +=
            quranAyahMarkerSize(widget.fontSize) +
            2 * quranAyahMarkerGap(widget.fontSize);
        painters.add(null);
        continue;
      }
      final painter = TextPainter(
        text: TextSpan(
          style: style,
          children: [
            widget.useUnicode
                ? quranScriptSpan(glyph, fontFamily: widget.fontFamily)
                : TextSpan(text: glyph),
          ],
        ),
        textDirection: TextDirection.rtl,
        textScaler: TextScaler.noScaling,
      )..layout();
      naturalWidth += painter.width;
      painters.add(painter);
    }
    if (widget.useUnicode && current.length > 1) {
      naturalWidth += (current.length - 1) * widget.fontSize * .16;
    }
  }

  @override
  void dispose() {
    for (final painter in painters) {
      painter?.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _measure();
    return LayoutBuilder(
      builder: (context, constraints) {
        // Font advances quantize at fractional font sizes. Giving the natural
        // row a small margin and scaling that whole row avoids even subpixel
        // RenderFlex overflow, including long lines at enlarged phone sizes.
        final width = math.max(constraints.maxWidth, naturalWidth + 1);
        return FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.center,
          child: SizedBox(
            width: width,
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: Row(
                mainAxisAlignment: widget.centered
                    ? MainAxisAlignment.center
                    : MainAxisAlignment.spaceBetween,
                children: [
                  for (final (index, word) in widget.words.indexed) ...[
                    GestureDetector(
                      key: ValueKey('mushaf-word-${word.key}-${word.position}'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        final verse = widget.repository.byKey[word.key]!;
                        widget.onSelect(verse);
                      },
                      onLongPress: () {
                        final verse = widget.repository.byKey[word.key]!;
                        widget.onOptions(verse);
                      },
                      child: Semantics(
                        label: context.tr(
                          'quran.wordVerseSemantics',
                          args: {
                            'word': word.text,
                            'ayah': quranNumber(
                              context,
                              widget.repository.byKey[word.key]!.ayah,
                            ),
                          },
                        ),
                        button: true,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: word.key == widget.playing
                                ? quranVerseHighlightColor(
                                    context,
                                    widget.paper,
                                    QuranVerseHighlight.playing,
                                  )
                                : word.key == widget.selected
                                ? quranVerseHighlightColor(
                                    context,
                                    widget.paper,
                                    QuranVerseHighlight.selected,
                                    lightTint: const Color(0xFFC7A45A),
                                  )
                                : widget.bookmarks.contains(word.key)
                                ? quranVerseHighlightColor(
                                    context,
                                    widget.paper,
                                    QuranVerseHighlight.saved,
                                  )
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(3),
                          ),
                          child: _isAyahMarker(word)
                              ? Padding(
                                  padding: EdgeInsets.symmetric(
                                    horizontal: quranAyahMarkerGap(
                                      widget.fontSize,
                                    ),
                                  ),
                                  child: QuranAyahOrnament(
                                    key: ValueKey(
                                      'mushaf-ayah-marker-${word.key}',
                                    ),
                                    number: word.text,
                                    size: quranAyahMarkerSize(widget.fontSize),
                                    color: widget.ornamentColor ?? widget.ink,
                                    ink: widget.ornamentColor ?? widget.ink,
                                  ),
                                )
                              : _glyph(index),
                        ),
                      ),
                    ),
                    if (widget.useUnicode && word != widget.words.last)
                      SizedBox(width: widget.fontSize * .16),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _glyph(int index) {
    final painter = painters[index]!;
    // Use the same shaped paragraph for measurement and paint. A second Text
    // per word would repeat layout for every glyph when a new page enters.
    return CustomPaint(
      size: painter.size,
      painter: _MushafGlyphPainter(painter),
      isComplex: true,
    );
  }
}

class _MushafGlyphPainter extends CustomPainter {
  _MushafGlyphPainter(this.text);
  final TextPainter text;
  @override
  void paint(Canvas canvas, Size size) => text.paint(canvas, Offset.zero);
  @override
  bool shouldRepaint(_MushafGlyphPainter oldDelegate) =>
      text != oldDelegate.text;
}
