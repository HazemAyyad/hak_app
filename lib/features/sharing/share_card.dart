import '../../core/localization/app_localization.dart';
import '../../core/localization/ui_text.dart';
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../app_appearance.dart';
import '../../core/branding/haq_logo.dart';
import '../quran/data/quran_repository.dart';
import '../quran/presentation/quran_ornaments.dart';
import 'share_color_picker.dart';

part 'quran_share_card.dart';

enum ShareCardFormat { square, story }

enum ShareCardTheme { ivory, navy, teal }

String _sharingNumber(BuildContext context, int value) =>
    LocalizationScope.maybeOf(context)?.formats.integer(value) ??
    value.toString();

class ShareCardContent {
  const ShareCardContent({
    required this.text,
    required this.source,
    required this.attribution,
    this.verseKeys = const [],
    this.haqBranding = true,
    this.heading,
    this.reference,
    this.explanation,
    this.explanationTitle,
    this.quranAyahs = const [],
    this.surahNumber,
  });
  static String get signature =>
      'تمت المشاركة بواسطة تطبيق حق\nخير أقرب إليك'
      '${publicUrl.isEmpty ? '' : '\n$publicUrl'}';
  // Public app domain approved by the owner on 28 November 2026.
  static const publicUrl = String.fromEnvironment(
    'HAQ_PUBLIC_URL',
    defaultValue: 'https://hak-app.com',
  );

  factory ShareCardContent.message(
    String text, {
    String source = 'تطبيق حق',
    String attribution = 'خير أقرب إليك',
    String? heading,
  }) => ShareCardContent(
    text: text,
    source: source,
    attribution: attribution,
    heading: heading,
  );

  factory ShareCardContent.adhkar(String text, {String? heading}) =>
      ShareCardContent(
        heading: heading,
        text: text,
        source: 'تطبيق حق',
        attribution: 'خير أقرب إليك',
        haqBranding: true,
      );
  factory ShareCardContent.quran(
    QuranRepository repository,
    List<String> keys, {
    String? explanation,
    String? explanationTitle,
  }) {
    if (keys.isEmpty ||
        keys.toSet().length != keys.length ||
        !keys.every(repository.byKey.containsKey)) {
      throw ArgumentError('A valid verse selection is required');
    }
    final verses = keys.map((key) => repository.byKey[key]!).toList();
    final first = verses.first;
    if (verses.any((verse) => verse.surah != first.surah) ||
        List.generate(verses.length, (i) => first.ayah + i).join(',') !=
            verses.map((verse) => verse.ayah).join(',')) {
      throw ArgumentError('Select consecutive verses in one surah');
    }
    return ShareCardContent(
      text: verses.map((verse) => verse.text).join('\n'),
      source:
          'سورة ${repository.surah(first.surah).name} • ${verses.length == 1 ? 'الآية ${first.ayah}' : 'الآيات ${first.ayah}–${verses.last.ayah}'}',
      attribution: 'القرآن الكريم • Tanzil.net • ${repository.sourceUrl}',
      verseKeys: List.unmodifiable(keys),
      surahNumber: first.surah,
      heading: 'سورة ${repository.surah(first.surah).name}',
      reference:
          '[${repository.surah(first.surah).name}: ${_arabicNumber(first.ayah)}${verses.length == 1 ? '' : '–${_arabicNumber(verses.last.ayah)}'}]',
      explanation: explanation,
      explanationTitle: explanationTitle,
      quranAyahs: List.unmodifiable(
        verses.map((verse) => (text: verse.text, number: verse.ayah)),
      ),
    );
  }
  final String text, source, attribution;
  final bool haqBranding;
  final List<String> verseKeys;
  final int? surahNumber;
  final String? heading, reference, explanation, explanationTitle;
  final List<({String text, int number})> quranAyahs;

  static String _arabicNumber(int value) => value
      .toString()
      .split('')
      .map((digit) => '٠١٢٣٤٥٦٧٨٩'[int.parse(digit)])
      .join();

  String get shareText => reference == null
      ? '${heading == null ? '' : '$heading\n\n'}$text\n\n$signature'
      : '${heading == null ? '' : '$heading\n\n'}﴿$text﴾ $reference'
            '${explanation == null ? '' : '\n\n${explanationTitle ?? 'التفسير'}\n$explanation'}'
            '\n\n$signature';
}

class ShareCardStyle {
  const ShareCardStyle({
    this.format = ShareCardFormat.square,
    this.theme = ShareCardTheme.ivory,
    this.font = 'AmiriQuran',
    this.fontSize = 64,
    this.accent = const Color(0xFF007D85),
    this.backgroundColor,
    this.textColor,
  });
  final ShareCardFormat format;
  final ShareCardTheme theme;
  final String font;
  final double fontSize;
  final Color accent;
  final Color? backgroundColor, textColor;
  Color paper({bool quran = false}) =>
      backgroundColor ??
      switch (theme) {
        ShareCardTheme.ivory =>
          quran ? const Color(0xFFFFF9EF) : const Color(0xFFFFFCF7),
        ShareCardTheme.navy => const Color(0xFF102A43),
        ShareCardTheme.teal => const Color(0xFF075C57),
      };
  Color ink({bool quran = false}) =>
      textColor ??
      (paper(quran: quran).computeLuminance() < .35
          ? const Color(0xFFF7F7F2)
          : quran
          ? const Color(0xFF141410)
          : const Color(0xFF102A43));
  ShareCardStyle copyWith({
    ShareCardFormat? format,
    ShareCardTheme? theme,
    String? font,
    double? fontSize,
    Color? accent,
    Color? backgroundColor,
    Color? textColor,
    bool resetColors = false,
  }) => ShareCardStyle(
    format: format ?? this.format,
    theme: theme ?? this.theme,
    font: font ?? this.font,
    fontSize: fontSize ?? this.fontSize,
    accent: accent ?? this.accent,
    backgroundColor: resetColors
        ? null
        : backgroundColor ?? this.backgroundColor,
    textColor: resetColors ? null : textColor ?? this.textColor,
  );
}

class ShareCardImage {
  const ShareCardImage(
    this.bytes,
    this.content,
    this.size,
    this.actualFontSize,
  );
  final Uint8List bytes;
  final ShareCardContent content;
  final Size size;
  final double actualFontSize;
}

class ShareCardRenderer {
  static Future<ShareCardImage> render(
    ShareCardContent content,
    ShareCardStyle style,
  ) async {
    if (content.text.trim().isEmpty ||
        content.text.length > 100000 ||
        !['AmiriQuran', 'QuranUI', 'Tajawal'].contains(style.font) ||
        style.fontSize < 24 ||
        style.fontSize > 100) {
      throw ArgumentError('Invalid share card');
    }
    if (content.quranAyahs.isNotEmpty) {
      return _QuranShareCardRenderer.render(content, style);
    }
    final size = Size(
      1080,
      style.format == ShareCardFormat.square ? 1080 : 1920,
    );
    final recorder = ui.PictureRecorder(), canvas = Canvas(recorder);
    final background = style.paper();
    final ink = style.ink();
    final dark = background.computeLuminance() < .35;
    final accent = dark
        ? Color.lerp(style.accent, Colors.white, .55)!
        : style.accent;
    canvas.drawRect(Offset.zero & size, Paint()..color = background);
    final border = Paint()
      ..color = accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(36, 36, size.width - 72, size.height - 72),
        const Radius.circular(34),
      ),
      border,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(48, 48, size.width - 96, size.height - 96),
        const Radius.circular(26),
      ),
      border..strokeWidth = .7,
    );
    TextPainter painter(String text, TextStyle textStyle) => TextPainter(
      text: TextSpan(text: text, style: textStyle),
      textAlign: TextAlign.center,
      textDirection: contentTextDirection(text),
    );
    final heading = painter(
      content.heading ?? 'حق • خير أقرب إليك',
      TextStyle(fontFamily: 'QuranUI', fontSize: 26, color: accent),
    )..layout(maxWidth: 900);
    if (content.haqBranding) {
      final data = await rootBundle.load(haqLogoAsset(darkBackground: dark));
      final codec = await ui.instantiateImageCodec(
        data.buffer.asUint8List(),
        targetWidth: 180,
      );
      final logo = (await codec.getNextFrame()).image;
      final rect = applyBoxFit(
        BoxFit.contain,
        Size(logo.width.toDouble(), logo.height.toDouble()),
        const Size(104, 104),
      ).destination;
      canvas.drawImageRect(
        logo,
        Rect.fromLTWH(0, 0, logo.width.toDouble(), logo.height.toDouble()),
        Rect.fromCenter(
          center: const Offset(540, 118),
          width: rect.width,
          height: rect.height,
        ),
        Paint()..filterQuality = FilterQuality.high,
      );
      logo.dispose();
      codec.dispose();
    }
    heading.paint(
      canvas,
      Offset((1080 - heading.width) / 2, content.haqBranding ? 186 : 85),
    );
    final footer = painter(
      'تمت المشاركة بواسطة تطبيق حق',
      TextStyle(fontFamily: 'QuranUI', fontSize: 28, color: ink),
    )..layout(maxWidth: 880);
    final attribution = painter(
      ShareCardContent.publicUrl.isEmpty
          ? 'خير أقرب إليك'
          : ShareCardContent.publicUrl,
      TextStyle(
        fontFamily: 'QuranUI',
        fontSize: 16,
        color: ink.withValues(alpha: .78),
      ),
    )..layout(maxWidth: 870);
    final top = math.max(
          content.haqBranding ? 250.0 : 190.0,
          (content.haqBranding ? 186 : 85) + heading.height + 24,
        ),
        bottom = size.height - 155 - footer.height - attribution.height;
    var fontSize = style.fontSize;
    TextPainter? text;
    TextPainter? explanation;
    while (fontSize >= 18) {
      text = painter(
        '${content.text}${content.reference == null ? '' : '\n${content.reference}'}',
        TextStyle(
          fontFamily: style.font,
          fontSize: fontSize,
          color: ink,
          height: 1.9,
        ),
      )..layout(maxWidth: 880);
      if (content.explanation != null) {
        explanation = TextPainter(
          text: TextSpan(
            style: TextStyle(
              fontFamily: 'AmiriQuran',
              fontSize: fontSize * .7,
              height: 1.7,
              color: ink,
            ),
            children: [
              TextSpan(
                text: '${content.explanationTitle ?? 'التفسير'}\n',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              TextSpan(text: content.explanation),
            ],
          ),
          textDirection: contentTextDirection(content.explanation!),
          textAlign: TextAlign.start,
        )..layout(maxWidth: 820);
      }
      if (text.height + (explanation == null ? 0 : explanation.height + 80) <=
          bottom - top) {
        break;
      }
      text.dispose();
      explanation?.dispose();
      explanation = null;
      text = null;
      fontSize -= 1;
    }
    if (text == null) {
      heading.dispose();
      footer.dispose();
      attribution.dispose();
      recorder.endRecording().dispose();
      throw StateError('النص طويل لهذه البطاقة؛ اختر آيات أقل أو مقاس القصة');
    }
    final groupHeight =
        text.height + (explanation == null ? 0 : explanation.height + 80);
    final textTop = top + (bottom - top - groupHeight) / 2;
    text.paint(canvas, Offset((size.width - text.width) / 2, textTop));
    if (explanation != null) {
      final explanationTop = textTop + text.height + 30;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(100, explanationTop, 880, explanation.height + 40),
          const Radius.circular(18),
        ),
        Paint()..color = ink.withValues(alpha: .06),
      );
      explanation.paint(canvas, Offset(130, explanationTop + 20));
      explanation.dispose();
    }
    final ornamentY = size.height - 150 - footer.height - attribution.height;
    canvas.drawLine(
      Offset(350, ornamentY),
      Offset(730, ornamentY),
      border..strokeWidth = 1,
    );
    final diamond = Path()
      ..moveTo(540, ornamentY - 8)
      ..lineTo(548, ornamentY)
      ..lineTo(540, ornamentY + 8)
      ..lineTo(532, ornamentY)
      ..close();
    canvas.drawPath(diamond, Paint()..color = accent);
    footer.paint(
      canvas,
      Offset(
        (size.width - footer.width) / 2,
        size.height - 125 - footer.height - attribution.height,
      ),
    );
    attribution.paint(
      canvas,
      Offset(
        (size.width - attribution.width) / 2,
        size.height - 100 - attribution.height,
      ),
    );
    final picture = recorder.endRecording(),
        image = await picture.toImage(size.width.toInt(), size.height.toInt());
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    picture.dispose();
    heading.dispose();
    footer.dispose();
    attribution.dispose();
    text.dispose();
    return ShareCardImage(bytes!.buffer.asUint8List(), content, size, fontSize);
  }
}

class ShareCardExporter {
  static const channel = MethodChannel(
    'com.haqfoundation.haq_app/image_export',
  );
  static Future<bool> save(Uint8List bytes) async =>
      await channel.invokeMethod<bool>('saveImage', {
        'bytes': bytes,
        'name': 'haq-${DateTime.now().millisecondsSinceEpoch}.png',
      }) ??
      false;
}

Future<void> chooseContentShare(
  BuildContext context,
  ShareCardContent content, {
  QuranRepository? repository,
}) async {
  final choice = await showModalBottomSheet<String>(
    context: context,
    useRootNavigator: false,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.text_fields),
            title: Text(context.sharingLabel('مشاركة النص')),
            onTap: () => Navigator.pop(context, 'text'),
          ),
          ListTile(
            leading: const Icon(Icons.image_outlined),
            title: Text(context.sharingLabel('مشاركة كصورة')),
            onTap: () => Navigator.pop(context, 'image'),
          ),
        ],
      ),
    ),
  );
  if (!context.mounted) return;
  if (choice == 'image') {
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: '/share/card'),
        builder: (_) =>
            ShareCardEditor(content: content, repository: repository),
      ),
    );
  } else if (choice == 'text') {
    final box = context.findRenderObject() as RenderBox?;
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: content.shareText,
          sharePositionOrigin: box == null
              ? null
              : box.localToGlobal(Offset.zero) & box.size,
        ),
      );
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.sharingLabel('تعذّرت المشاركة؛ يمكنك نسخ النص'),
            ),
          ),
        );
      }
    }
  }
}

class ShareCardEditor extends StatefulWidget {
  const ShareCardEditor({
    super.key,
    required this.content,
    this.repository,
    this.renderer,
  });
  final ShareCardContent content;
  final QuranRepository? repository;
  final Future<ShareCardImage> Function(ShareCardContent, ShareCardStyle)?
  renderer;
  @override
  State<ShareCardEditor> createState() => _ShareCardEditorState();
}

class _ShareCardEditorState extends State<ShareCardEditor> {
  late ShareCardContent content = widget.content;
  ShareCardStyle style = const ShareCardStyle();
  ShareCardImage? _image;
  String? _error;
  bool _working = false;
  int _revision = 0;
  Color? _lastAccent;
  @override
  void initState() {
    super.initState();
    if (content.verseKeys.length > 20 && widget.repository != null) {
      content = ShareCardContent.quran(widget.repository!, [
        content.verseKeys.first,
      ]);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final appearance = Theme.of(context).extension<AppAccent>();
    final accent = appearance == null || appearance.original
        ? const Color(0xFF007D85)
        : appearance.color.seed;
    if (_lastAccent == accent) return;
    _lastAccent = accent;
    style = style.copyWith(accent: accent);
    unawaitedRender();
  }

  void unawaitedRender() {
    unawaited(_render());
  }

  Future<void> _render() async {
    final revision = ++_revision;
    setState(() {
      _image = null;
      _error = null;
    });
    try {
      final result = await (widget.renderer ?? ShareCardRenderer.render)(
        content,
        style,
      );
      if (mounted && revision == _revision) setState(() => _image = result);
    } catch (e) {
      if (mounted && revision == _revision) {
        setState(
          () => _error = e is StateError
              ? e.message
              : 'تعذّرت معاينة الصورة؛ أعد المحاولة',
        );
      }
    }
  }

  void _change(ShareCardStyle next) {
    style = next;
    unawaitedRender();
  }

  Widget _colorButton({required bool background}) {
    final label = context.tr(
      background ? 'sharing.backgroundColor' : 'sharing.textColor',
    );
    final quran = content.quranAyahs.isNotEmpty;
    final color = background
        ? style.paper(quran: quran)
        : style.ink(quran: quran);
    return OutlinedButton.icon(
      key: ValueKey(background ? 'share-background-color' : 'share-text-color'),
      icon: Container(
        width: 20,
        height: 20,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: Theme.of(context).colorScheme.outline),
        ),
      ),
      label: Text(label),
      onPressed: _working
          ? null
          : () async {
              final selected = await chooseShareColor(
                context,
                initial: color,
                title: label,
              );
              if (selected == null || !mounted) return;
              _change(
                background
                    ? style.copyWith(backgroundColor: selected)
                    : style.copyWith(textColor: selected),
              );
            },
    );
  }

  Future<void> _export(bool save) async {
    final image = _image;
    if (image == null || _working) return;
    setState(() => _working = true);
    try {
      if (save) {
        final saved = await ShareCardExporter.save(image.bytes);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                saved
                    ? context.sharingLabel('تم حفظ الصورة')
                    : context.sharingLabel('أُلغي حفظ الصورة'),
              ),
            ),
          );
        }
      } else {
        final directory = await getTemporaryDirectory();
        final file = File(
          '${directory.path}/haq-card-${DateTime.now().microsecondsSinceEpoch}.png',
        );
        await file.writeAsBytes(image.bytes, flush: true);
        if (!mounted) return;
        final box = context.findRenderObject() as RenderBox?;
        await SharePlus.instance.share(
          ShareParams(
            files: [XFile(file.path, mimeType: 'image/png')],
            text: image.content.shareText,
            sharePositionOrigin: box == null
                ? null
                : box.localToGlobal(Offset.zero) & box.size,
          ),
        );
      }
    } on MissingPluginException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.sharingLabel(
                'الحفظ المباشر متاح على Android وiOS؛ يمكنك مشاركة الصورة',
              ),
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.sharingLabel(
                'تعذّر حفظ أو مشاركة الصورة؛ تحقق من الإذن وأعد المحاولة',
              ),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context), repository = widget.repository;
    final first = content.verseKeys.isEmpty
        ? null
        : repository?.byKey[content.verseKeys.first];
    return Directionality(
      textDirection:
          LocalizationScope.maybeOf(context)?.language.direction ??
          TextDirection.rtl,
      child: Scaffold(
        backgroundColor: p.background,
        appBar: AppBar(
          title: Text(context.sharingLabel('صورة الآية والمحتوى')),
        ),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SegmentedButton<ShareCardFormat>(
              segments: [
                ButtonSegment(
                  value: ShareCardFormat.square,
                  label: Text(context.sharingLabel('مربع')),
                ),
                ButtonSegment(
                  value: ShareCardFormat.story,
                  label: Text(context.sharingLabel('قصة')),
                ),
              ],
              selected: {style.format},
              onSelectionChanged: _working
                  ? null
                  : (value) => _change(style.copyWith(format: value.single)),
            ),
            const SizedBox(height: 12),
            if (first != null && content.explanation == null)
              if (widget.content.verseKeys.length > 20)
                Text(
                  context.sharingLabel(
                    'اختر نطاق الآيات للصورة؛ مشاركة النص تحتفظ بالنص الكامل.',
                  ),
                ),
            if (first != null && content.explanation == null)
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: Text(
                      context.tr(
                        'sharing.verseRangeStart',
                        args: {'start': _sharingNumber(context, first.ayah)},
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButton<int>(
                      isExpanded: true,
                      value: repository!.byKey[content.verseKeys.last]!.ayah,
                      items: [
                        for (
                          var i = first.ayah;
                          i <=
                              math.min(
                                first.ayah + 19,
                                repository.surah(first.surah).ayahCount,
                              );
                          i++
                        )
                          DropdownMenuItem(
                            value: i,
                            child: Text(_sharingNumber(context, i)),
                          ),
                      ],
                      onChanged: _working
                          ? null
                          : (end) {
                              if (end != null) {
                                content = ShareCardContent.quran(repository, [
                                  for (var i = first.ayah; i <= end; i++)
                                    '${first.surah}:$i',
                                ]);
                                unawaitedRender();
                              }
                            },
                    ),
                  ),
                ],
              ),
            Wrap(
              spacing: 8,
              children: [
                for (final theme in ShareCardTheme.values)
                  ChoiceChip(
                    label: Text(
                      [
                        context.sharingLabel('عاجي'),
                        context.sharingLabel('كحلي'),
                        context.sharingLabel('فيروزي'),
                      ][theme.index],
                    ),
                    selected: style.theme == theme,
                    onSelected: _working
                        ? null
                        : (_) => _change(
                            style.copyWith(theme: theme, resetColors: true),
                          ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(child: _colorButton(background: true)),
                const SizedBox(width: 10),
                Expanded(child: _colorButton(background: false)),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Text(context.sharingLabel('الخط')),
                const SizedBox(width: 16),
                Expanded(
                  child: DropdownButton<String>(
                    isExpanded: true,
                    value: style.font,
                    items: [
                      DropdownMenuItem(
                        value: 'AmiriQuran',
                        child: Text(context.sharingLabel('أميري القرآن')),
                      ),
                      DropdownMenuItem(
                        value: 'QuranUI',
                        child: Text(context.sharingLabel('القاهرة')),
                      ),
                      DropdownMenuItem(
                        value: 'Tajawal',
                        child: Text(context.sharingLabel('تجوال')),
                      ),
                    ],
                    onChanged: _working
                        ? null
                        : (value) {
                            if (value != null) {
                              _change(style.copyWith(font: value));
                            }
                          },
                  ),
                ),
              ],
            ),
            Text(
              context.tr(
                'sharing.fontSize',
                args: {'size': _sharingNumber(context, style.fontSize.round())},
              ),
            ),
            Slider(
              min: 24,
              max: 100,
              divisions: 38,
              value: style.fontSize,
              onChanged: _working
                  ? null
                  : (size) =>
                        setState(() => style = style.copyWith(fontSize: size)),
              onChangeEnd: _working ? null : (_) => unawaitedRender(),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.all(20),
                child: Text(
                  context.sharingLabel(_error!),
                  style: TextStyle(color: p.heading),
                ),
              )
            else if (_image == null)
              Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: CircularProgressIndicator(),
                ),
              )
            else
              Column(
                children: [
                  Semantics(
                    label: content.haqBranding
                        ? context.sharingLabel('معاينة صورة المحتوى بشعار حق')
                        : context.sharingLabel('معاينة صورة المحتوى'),
                    image: true,
                    child: Image.memory(
                      _image!.bytes,
                      key: const ValueKey('share-card-preview'),
                      fit: BoxFit.contain,
                    ),
                  ),
                  if (_image!.actualFontSize < style.fontSize)
                    Text(
                      context.tr(
                        'sharing.autoFontSize',
                        args: {
                          'size': _sharingNumber(
                            context,
                            _image!.actualFontSize.round(),
                          ),
                        },
                      ),
                      style: TextStyle(fontSize: 12, color: p.muted),
                    ),
                ],
              ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              alignment: WrapAlignment.center,
              children: [
                FilledButton.icon(
                  key: const ValueKey('share-card-save'),
                  onPressed: _working || _image == null
                      ? null
                      : () => _export(true),
                  icon: const Icon(Icons.download_outlined),
                  label: Text(context.sharingLabel('حفظ الصورة')),
                ),
                OutlinedButton.icon(
                  onPressed: _working || _image == null
                      ? null
                      : () => _export(false),
                  icon: const Icon(Icons.share_outlined),
                  label: Text(context.sharingLabel('مشاركة الصورة')),
                ),
              ],
            ),
            if (_working) const LinearProgressIndicator(),
            const SizedBox(height: 16),
            Text(
              content.haqBranding
                  ? context.sharingLabel(
                      'بطاقة المشاركة تحمل شعار حق، ويُحفظ النص كما هو دون إظهار المصدر.',
                    )
                  : context.sharingLabel(
                      'يُحفظ النص كما هو دون إظهار المصدر؛ لا يمكن تعديل نص الآية داخل المصمم.',
                    ),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: p.muted),
            ),
          ],
        ),
      ),
    );
  }
}
