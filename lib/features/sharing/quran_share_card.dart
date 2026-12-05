part of 'share_card.dart';

/// Scripture cards share the reader's cartouche and ayah ornament.
/// Other share-card types keep their existing layouts.
class _QuranShareCardRenderer {
  static Future<ShareCardImage> render(
    ShareCardContent content,
    ShareCardStyle style,
  ) async {
    final size = Size(
      1080,
      style.format == ShareCardFormat.square ? 1080 : 1920,
    );
    final paper = style.paper(quran: true);
    final dark = paper.computeLuminance() < .35;
    final ink = style.ink(quran: true);
    final accent = dark
        ? Color.lerp(style.accent, Colors.white, .55)!
        : style.accent;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      ..drawRect(Offset.zero & size, Paint()..color = paper);
    const banner = Rect.fromLTWH(62, 60, 956, 106);
    canvas.save();
    canvas.translate(banner.left, banner.top);
    QuranSurahOrnamentPainter(
      color: accent,
      paper: paper,
    ).paint(canvas, banner.size);
    canvas.restore();
    final title = TextPainter(
      text: TextSpan(
        text: content.heading,
        style: TextStyle(
          fontFamily: 'AmiriQuran',
          fontSize: 54,
          height: 1.9,
          color: ink,
        ),
      ),
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.center,
    )..layout(maxWidth: banner.width * .43);
    title.paint(
      canvas,
      Offset(
        (size.width - title.width) / 2,
        // Keep Amiri's visible letters centered within the cartouche; a larger
        // correction lifts the heading toward the top border.
        banner.center.dy - title.height / 2 - title.preferredLineHeight * .125,
      ),
    );
    title.dispose();

    const top = 214.0;
    final bottom = size.height - 205;
    var fontSize = style.fontSize;
    TextPainter? verses, explanation, explanationTitle;
    double markerSize = 0;
    while (fontSize >= 18) {
      markerSize = quranAyahMarkerSize(fontSize);
      verses =
          TextPainter(
              text: TextSpan(
                style: TextStyle(
                  fontFamily: style.font,
                  fontSize: fontSize,
                  height: 1.85,
                  color: ink,
                ),
                children: [
                  for (final ayah in content.quranAyahs) ...[
                    TextSpan(text: '${ayah.text}\u00a0'),
                    WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: SizedBox(
                        width: markerSize,
                        height: markerSize * 1.13,
                      ),
                    ),
                    const TextSpan(text: ' '),
                  ],
                ],
              ),
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.center,
            )
            ..setPlaceholderDimensions([
              for (final _ in content.quranAyahs)
                PlaceholderDimensions(
                  size: Size(markerSize, markerSize * 1.13),
                  alignment: PlaceholderAlignment.middle,
                ),
            ])
            ..layout(maxWidth: 924);
      if (content.explanation != null) {
        explanation = TextPainter(
          text: TextSpan(
            text: content.explanation,
            style: TextStyle(
              fontFamily: 'AmiriQuran',
              fontSize: fontSize * .65,
              height: 1.65,
              color: ink,
            ),
          ),
          textDirection: contentTextDirection(content.explanation!),
          textAlign: TextAlign.start,
        )..layout(maxWidth: 860);
        explanationTitle = TextPainter(
          text: TextSpan(
            text: content.explanationTitle ?? 'التفسير',
            style: TextStyle(
              fontFamily: 'AmiriQuran',
              fontSize: fontSize * .48,
              height: 1.4,
              color: accent,
            ),
          ),
          textDirection: TextDirection.rtl,
          textAlign: TextAlign.right,
        )..layout(maxWidth: 914);
      }
      final height =
          verses.height +
          (explanation == null
              ? 0
              : 72 + explanationTitle!.height + explanation.height + 42);
      if (height <= bottom - top) break;
      verses.dispose();
      explanation?.dispose();
      explanationTitle?.dispose();
      verses = null;
      explanation = null;
      explanationTitle = null;
      fontSize -= 1;
    }
    if (verses == null) {
      recorder.endRecording().dispose();
      throw StateError('النص طويل لهذه البطاقة؛ اختر آيات أقل أو مقاس القصة');
    }

    final bodyHeight =
        verses.height +
        (explanation == null
            ? 0
            : 72 + explanationTitle!.height + explanation.height + 42);
    final bodyTop = top + (bottom - top - bodyHeight) * .38;
    final verseOffset = Offset((size.width - verses.width) / 2, bodyTop);
    verses.paint(canvas, verseOffset);
    final boxes = verses.inlinePlaceholderBoxes ?? const <ui.TextBox>[];
    for (var i = 0; i < boxes.length; i++) {
      final box = boxes[i];
      final markerOffset = verseOffset + Offset(box.left, box.top);
      canvas.save();
      canvas.translate(markerOffset.dx, markerOffset.dy);
      QuranAyahOrnamentPainter(
        accent,
      ).paint(canvas, Size(markerSize, markerSize * 1.13));
      final number = TextPainter(
        text: TextSpan(
          text: ShareCardContent._arabicNumber(content.quranAyahs[i].number),
          style: TextStyle(
            fontFamily: 'QuranUI',
            fontSize: markerSize * quranAyahNumberScale,
            fontWeight: FontWeight.w600,
            height: 1,
            color: accent,
          ),
        ),
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.center,
        maxLines: 1,
      )..layout();
      // Fit the complete number inside the ornament without wrapping digits.
      final numberScale = math.min(1.0, markerSize * .63 / number.width);
      canvas.save();
      canvas.translate(
        (markerSize - number.width * numberScale) / 2,
        (markerSize * 1.13 - number.height * numberScale) / 2 +
            markerSize * quranAyahNumberOpticalOffset,
      );
      canvas.scale(numberScale);
      number.paint(canvas, Offset.zero);
      canvas.restore();
      number.dispose();
      canvas.restore();
    }
    if (explanation != null) {
      final labelY = bodyTop + verses.height + 48;
      explanationTitle!.paint(
        canvas,
        Offset(size.width - 78 - explanationTitle.width, labelY),
      );
      final boxTop = labelY + explanationTitle.height + 12;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(70, boxTop, 940, explanation.height + 42),
          const Radius.circular(8),
        ),
        Paint()..color = accent.withValues(alpha: dark ? .12 : .065),
      );
      explanation.paint(
        canvas,
        Offset(size.width - 102 - explanation.width, boxTop + 21),
      );
    }

    if (content.haqBranding) {
      final data = await rootBundle.load(haqLogoAsset(darkBackground: dark));
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(),
        targetWidth: 170,
      );
      final logo = (await codec.getNextFrame()).image;
      final dimensions = applyBoxFit(
        BoxFit.contain,
        Size(logo.width.toDouble(), logo.height.toDouble()),
        const Size(75, 75),
      ).destination;
      canvas.drawImageRect(
        logo,
        Rect.fromLTWH(0, 0, logo.width.toDouble(), logo.height.toDouble()),
        Rect.fromCenter(
          center: Offset(540, size.height - 136),
          width: dimensions.width,
          height: dimensions.height,
        ),
        Paint()..filterQuality = FilterQuality.high,
      );
      logo.dispose();
      codec.dispose();
    }
    final footer = TextPainter(
      text: TextSpan(
        text: 'تمت المشاركة بواسطة تطبيق حق',
        style: TextStyle(fontFamily: 'QuranUI', fontSize: 25, color: accent),
      ),
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.center,
    )..layout(maxWidth: 920);
    footer.paint(
      canvas,
      Offset((size.width - footer.width) / 2, size.height - 84),
    );
    if (ShareCardContent.publicUrl.isNotEmpty) {
      final link = TextPainter(
        text: TextSpan(
          text: ShareCardContent.publicUrl,
          style: TextStyle(fontFamily: 'QuranUI', fontSize: 18, color: accent),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 920);
      link.paint(
        canvas,
        Offset((size.width - link.width) / 2, size.height - 47),
      );
      link.dispose();
    }
    verses.dispose();
    explanation?.dispose();
    explanationTitle?.dispose();
    footer.dispose();
    final picture = recorder.endRecording();
    final result = await picture.toImage(
      size.width.toInt(),
      size.height.toInt(),
    );
    final bytes = await result.toByteData(format: ui.ImageByteFormat.png);
    result.dispose();
    picture.dispose();
    return ShareCardImage(bytes!.buffer.asUint8List(), content, size, fontSize);
  }
}
