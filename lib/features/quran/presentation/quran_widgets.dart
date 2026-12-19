import '../../../core/localization/ui_text.dart';
import '../../../core/localization/app_localization.dart';
import '../../../core/localization/locale_formats.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app_appearance.dart';
import '../data/quran_repository.dart' show QuranSurah, juzName;

LocaleFormats quranFormats(BuildContext context) =>
    LocalizationScope.maybeOf(context)?.formats ?? const LocaleFormats('ar');

String quranPageDownloadError(BuildContext context, String message) {
  final failedPage = RegExp(
    r'^تعذّر تنزيل الصفحة ([0-9]+)؛ يمكنك استكمالها$',
  ).firstMatch(message);
  return failedPage == null
      ? context.quranLabel(message)
      : context.tr(
          'quran.downloadPageFailed',
          args: {'page': quranNumber(context, int.parse(failedPage.group(1)!))},
        );
}

String quranNumber(BuildContext context, num value) =>
    quranFormats(context).number(value);

String quranJuzName(BuildContext context, int id) =>
    LocalizationScope.maybeOf(context)?.code == 'ar' ||
        LocalizationScope.maybeOf(context) == null
    ? juzName(id)
    : context.tr('search.juz', args: {'number': quranNumber(context, id)});

String quranVerseTitle(BuildContext context, QuranSurah chapter, int ayah) =>
    context.tr(
      'search.verse',
      fallback: 'سورة ${chapter.name} • الآية $ayah',
      args: {
        'name': chapter.localizedName(context),
        'ayah': quranNumber(context, ayah),
      },
    );

extension QuranSurahInterfaceLabels on QuranSurah {
  String localizedName(BuildContext context) =>
      context.tr('quran.surah.$id', fallback: name);
  String localizedTitle(BuildContext context) => context.tr(
    'search.surah',
    fallback: 'سورة $name',
    args: {'name': localizedName(context)},
  );
  String localizedRevelation(BuildContext context) => context.tr(
    meccan ? 'quran.revelation.meccan' : 'quran.revelation.medinan',
    fallback: revelation,
  );
  String localizedDetails(BuildContext context) => context.tr(
    'quran.chapterDetails',
    fallback: '$revelation • $ayahCount آية',
    args: {'revelation': localizedRevelation(context), 'count': ayahCount},
  );
}

String quranSurahCountLabel(BuildContext context, int count) =>
    LocalizationScope.maybeOf(context)?.pluralText('quran.surahCount', count) ??
    '$count سورة';

const qTeal = Color(0xFF007D85);
const qNavy = Color(0xFF0C2057);
const qGold = Color(0xFFB38C42);
const qCream = Color(0xFFFFFCF7);

Color qAccent(BuildContext context) => appAccent(context, qTeal);
Color qAccentFill(BuildContext context) => appAccentFill(context, qTeal);

Color quranReadingAccent(BuildContext context, Color paper) {
  final selected =
      Theme.of(context).extension<AppAccent>()?.color ?? AppColor.haq;
  final paperLuminance = paper.computeLuminance();
  if (paperLuminance < .2) return AppAccent(selected, Brightness.dark).primary;
  final contrast =
      (paperLuminance + .05) / (selected.seed.computeLuminance() + .05);
  return contrast >= 4.5
      ? selected.seed
      : AppAccent(selected, Brightness.light).strong;
}

enum QuranVerseHighlight { bookmark, favorite, selected, playing }

Color quranSavedVerseAccent(Color paper, {required bool favorite}) =>
    paper.computeLuminance() < .2
    ? (favorite ? const Color(0xFFF08F92) : const Color(0xFFE7BF70))
    : (favorite ? const Color(0xFFB32636) : const Color(0xFF785512));

Color? quranVerseStateColor(
  BuildContext context,
  Color paper, {
  required bool playing,
  required bool selected,
  required bool bookmarked,
  required bool favorite,
  Color? selectionLightTint,
}) {
  final state = playing
      ? QuranVerseHighlight.playing
      : favorite
      ? QuranVerseHighlight.favorite
      : bookmarked
      ? QuranVerseHighlight.bookmark
      : selected
      ? QuranVerseHighlight.selected
      : null;
  return state == null
      ? null
      : quranVerseHighlightColor(
          context,
          paper,
          state,
          lightTint: state == QuranVerseHighlight.selected
              ? selectionLightTint
              : null,
        );
}

Color quranVerseHighlightColor(
  BuildContext context,
  Color paper,
  QuranVerseHighlight state, {
  Color? lightTint,
}) {
  final accent = switch (state) {
    QuranVerseHighlight.favorite => quranSavedVerseAccent(
      paper,
      favorite: true,
    ),
    QuranVerseHighlight.bookmark => quranSavedVerseAccent(
      paper,
      favorite: false,
    ),
    _ => quranReadingAccent(context, paper),
  };
  if (paper.computeLuminance() >= .2) {
    return (lightTint ?? accent).withValues(
      alpha: switch (state) {
        QuranVerseHighlight.playing => .18,
        QuranVerseHighlight.selected => .12,
        QuranVerseHighlight.bookmark || QuranVerseHighlight.favorite => .18,
      },
    );
  }
  final target = switch (state) {
    QuranVerseHighlight.bookmark || QuranVerseHighlight.favorite => 1.8,
    QuranVerseHighlight.selected => 2.25,
    QuranVerseHighlight.playing => 2.7,
  };
  // Use the actual reading paper, including a manually selected night paper.
  // A solid blended color avoids repeatedly weakening the tint in nested spans.
  var background = paper;
  for (var opacity = .18; opacity <= .66; opacity += .02) {
    background = Color.alphaBlend(accent.withValues(alpha: opacity), paper);
    final contrast =
        (background.computeLuminance() + .05) /
        (paper.computeLuminance() + .05);
    if (contrast >= target) break;
  }
  return background;
}

TextStyle qText(
  BuildContext context, {
  double size = 14,
  FontWeight weight = FontWeight.w600,
  Color? color,
}) => TextStyle(
  fontFamily: AppearanceScope.of(context).font.family,
  fontSize: size,
  height: 1.55,
  fontWeight: weight,
  color:
      color ??
      (AppPalette.of(context).dark ? AppPalette.of(context).heading : qNavy),
);

class QuranHeader extends StatelessWidget {
  const QuranHeader({
    super.key,
    required this.title,
    required this.subtitle,
    this.onBack,
    this.actions = const [],
  }) : _illustrated = false;

  const QuranHeader.home({
    super.key,
    required this.title,
    required this.subtitle,
    this.actions = const [],
  }) : onBack = null,
       _illustrated = true;

  final String title, subtitle;
  final bool _illustrated;
  final VoidCallback? onBack;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    if (_illustrated) return _homeHeader(context);
    final palette = AppPalette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        children: [
          if (onBack != null)
            IconButton(
              tooltip: context.quranLabel('رجوع'),
              onPressed: onBack,
              icon: const Icon(Icons.arrow_back),
            ),
          Expanded(
            child: Padding(
              padding: const EdgeInsetsDirectional.only(start: 4, end: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    context.quranLabel(title),
                    style: qText(context, size: 20, weight: FontWeight.w800),
                  ),
                  Text(
                    context.quranLabel(subtitle),
                    style: qText(context, size: 12, color: palette.muted),
                  ),
                ],
              ),
            ),
          ),
          ...actions,
        ],
      ),
    );
  }

  Widget _homeHeader(BuildContext context) => SizedBox(
    height:
        142 + (MediaQuery.textScalerOf(context).scale(1) - 1).clamp(0, 1) * 70,
    child: Stack(
      fit: StackFit.expand,
      children: [
        Image.asset(
          'assets/quran/header_home.webp',
          fit: BoxFit.cover,
          excludeFromSemantics: true,
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0x00FFFFFF), Color(0x66FFFFFF), Color(0x00FFFFFF)],
            ),
          ),
        ),
        Positioned(
          left: 18,
          right: 18,
          top: 12,
          child: Directionality(
            textDirection:
                LocalizationScope.maybeOf(context)?.language.direction ??
                TextDirection.rtl,
            child: Row(
              children: [
                const Spacer(),
                for (final action in actions) ...[
                  action,
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
        ),
        Positioned(
          left: 30,
          right: 30,
          top: 24,
          child: Column(
            children: [
              Text(
                context.quranLabel(title),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: qText(
                  context,
                  size: 22,
                  weight: FontWeight.w800,
                  color: qNavy,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                context.quranLabel(subtitle),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: qText(context, size: 12, color: const Color(0xFF607C91)),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class QCircleButton extends StatelessWidget {
  const QCircleButton({
    super.key,
    required this.icon,
    required this.label,
    this.onTap,
    this.color,
    this.size = 38,
    this.loading = false,
  });
  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color? color;
  final double size;
  final bool loading;
  @override
  Widget build(BuildContext context) => Tooltip(
    message: context.quranLabel(label),
    child: Material(
      color: AppPalette.of(context).surface,
      shape: const CircleBorder(),
      elevation: 1,
      shadowColor: const Color(0x22000000),
      child: InkWell(
        onTap: loading ? null : onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: size,
          height: size,
          child: loading
              ? Padding(
                  padding: EdgeInsets.all(9),
                  child: CircularProgressIndicator(
                    color: qAccent(context),
                    strokeWidth: 2,
                  ),
                )
              : Icon(
                  icon,
                  size: 23,
                  color:
                      color ??
                      (AppPalette.of(context).dark
                          ? AppPalette.of(context).heading
                          : qNavy),
                ),
        ),
      ),
    ),
  );
}

class QCard extends StatelessWidget {
  const QCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(14),
    this.color,
  });
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final Color? color;
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: color ?? AppPalette.of(context).surface,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(
        color: AppPalette.of(context).dark
            ? AppPalette.of(context).border
            : const Color(0xFFE8E9EC),
      ),
      boxShadow: const [
        BoxShadow(
          color: Color(0x07000000),
          blurRadius: 9,
          offset: Offset(0, 2),
        ),
      ],
    ),
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(padding: padding, child: child),
      ),
    ),
  );
}

class QMedallion extends StatelessWidget {
  const QMedallion({
    super.key,
    required this.number,
    this.filled = false,
    this.size = 44,
    this.textColor,
  });
  final int number;
  final bool filled;
  final double size;
  final Color? textColor;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: CustomPaint(
      painter: _MedallionPainter(filled),
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(size * .17),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '$number',
              textDirection: TextDirection.ltr,
              style: qText(
                context,
                size: size * .32,
                weight: FontWeight.w700,
                color:
                    textColor ??
                    (filled ? Colors.white : AppPalette.of(context).heading),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _MedallionPainter extends CustomPainter {
  _MedallionPainter(this.filled);
  final bool filled;
  Path outline(Size size, double inset) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - inset;
    final path = Path();
    for (var i = 0; i <= 192; i++) {
      final angle = i / 192 * math.pi * 2 - math.pi / 2;
      final r = radius * (.91 + .09 * math.cos(8 * angle));
      final point = center + Offset(math.cos(angle) * r, math.sin(angle) * r);
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    return path..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (filled) {
      canvas.drawPath(
        outline(size, 3),
        Paint()
          ..shader = const LinearGradient(
            colors: [Color(0xFFD0A65A), Color(0xFF8B611D)],
          ).createShader(Offset.zero & size),
      );
    }
    final pen = Paint()
      ..color = qGold
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    canvas.drawPath(outline(size, 1), pen);
    canvas.drawPath(outline(size, 3.8), pen..strokeWidth = .7);
    canvas.drawPath(outline(size, 6), pen..strokeWidth = .5);
  }

  @override
  bool shouldRepaint(_MedallionPainter oldDelegate) =>
      oldDelegate.filled != filled;
}

class QSearchField extends StatelessWidget {
  const QSearchField({
    super.key,
    this.controller,
    required this.hint,
    this.onChanged,
    this.onSubmit,
    this.onTap,
    this.readOnly = false,
    this.trailing,
  });
  final TextEditingController? controller;
  final String hint;
  final ValueChanged<String>? onChanged, onSubmit;
  final VoidCallback? onTap;
  final bool readOnly;
  final Widget? trailing;
  @override
  Widget build(BuildContext context) => QCard(
    padding: EdgeInsets.zero,
    child: TextField(
      controller: controller,
      readOnly: readOnly,
      onTap: onTap,
      onChanged: onChanged,
      onSubmitted: onSubmit,
      style: qText(context, size: 13),
      decoration: InputDecoration(
        hintText: context.quranLabel(hint),
        hintStyle: qText(
          context,
          size: 13,
          color: AppPalette.of(context).muted,
        ),
        suffixIcon: const Icon(Icons.search, color: qNavy),
        prefixIcon: trailing,
        border: InputBorder.none,
        isDense: true,
        suffixIconConstraints: const BoxConstraints(
          minWidth: 36,
          minHeight: 36,
        ),
        prefixIconConstraints: const BoxConstraints(
          minWidth: 36,
          minHeight: 36,
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      ),
    ),
  );
}

class QSegments extends StatelessWidget {
  const QSegments({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelect,
  });
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelect;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(2),
    decoration: BoxDecoration(
      color: AppPalette.of(context).neutral,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Row(
      children: List.generate(
        labels.length,
        (index) => Expanded(
          child: Material(
            color: selected == index
                ? qAccentFill(context)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            child: InkWell(
              onTap: () => onSelect(index),
              borderRadius: BorderRadius.circular(9),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                child: Text(
                  context.quranLabel(labels[index]),
                  textAlign: TextAlign.center,
                  style: qText(
                    context,
                    size: 12,
                    color: selected == index ? Colors.white : null,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class QSectionTitle extends StatelessWidget {
  const QSectionTitle(
    this.title, {
    super.key,
    this.action,
    this.onAction,
    this.compact = false,
  });
  final String title;
  final String? action;
  final VoidCallback? onAction;
  final bool compact;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          context.quranLabel(title),
          style: qText(
            context,
            size: compact ? 15 : 17,
            weight: FontWeight.w800,
          ),
        ),
      ),
      if (action != null)
        TextButton(
          onPressed: onAction,
          style: compact
              ? TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  minimumSize: const Size(0, 44),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                )
              : null,
          child: Text(
            context.quranLabel(action!),
            style: qText(context, size: 12, color: qAccent(context)),
          ),
        ),
    ],
  );
}

/// Previous is on the right and next on the left in the Arabic reading flow.
/// Icon direction is explicit: Material chevrons otherwise mirror again in RTL.
class QuranVerseNavigation extends StatelessWidget {
  const QuranVerseNavigation({super.key, this.onPrevious, this.onNext});
  final VoidCallback? onPrevious, onNext;

  Widget _button(
    BuildContext context, {
    required String label,
    required IconData icon,
    VoidCallback? onTap,
  }) => Expanded(
    child: Semantics(
      button: true,
      enabled: onTap != null,
      child: Opacity(
        opacity: onTap == null ? .45 : 1,
        child: QCard(
          onTap: onTap,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                textDirection: TextDirection.ltr,
                color: qAccent(context),
                size: 22,
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  context.quranLabel(label),
                  textAlign: TextAlign.center,
                  style: qText(context, size: 12),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection:
        LocalizationScope.maybeOf(context)?.language.direction ??
        TextDirection.rtl,
    child: Row(
      children: [
        _button(
          context,
          label: 'الآية السابقة',
          icon: Directionality.of(context) == TextDirection.rtl
              ? Icons.chevron_right
              : Icons.chevron_left,
          onTap: onPrevious,
        ),
        const SizedBox(width: 10),
        _button(
          context,
          label: 'الآية التالية',
          icon: Directionality.of(context) == TextDirection.rtl
              ? Icons.chevron_left
              : Icons.chevron_right,
          onTap: onNext,
        ),
      ],
    ),
  );
}

class QPrimaryButton extends StatelessWidget {
  const QPrimaryButton({
    super.key,
    required this.label,
    required this.onTap,
    this.icon = Icons.chevron_left,
    this.compact = false,
  });
  final String label;
  final VoidCallback? onTap;
  final IconData icon;
  final bool compact;
  @override
  Widget build(BuildContext context) => FilledButton.icon(
    style: FilledButton.styleFrom(
      backgroundColor: qAccentFill(context),
      foregroundColor: Colors.white,
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 12 : 18,
        vertical: compact ? 8 : 11,
      ),
      minimumSize: compact ? const Size(0, 44) : null,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
    ),
    onPressed: onTap,
    icon: Icon(icon, size: 20),
    label: Text(
      context.quranLabel(label),
      style: qText(
        context,
        color: Colors.white,
        size: 13,
        weight: FontWeight.w700,
      ),
    ),
  );
}

void qNotice(BuildContext context, String message) =>
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          context.quranLabel(message),
          textDirection:
              LocalizationScope.maybeOf(context)?.language.direction ??
              TextDirection.rtl,
          style: const TextStyle(fontFamily: 'QuranUI'),
        ),
      ),
    );
