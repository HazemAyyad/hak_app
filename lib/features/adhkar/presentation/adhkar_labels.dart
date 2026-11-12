import 'package:flutter/widgets.dart';
import '../../../core/localization/app_localization.dart';
import '../../../core/localization/ui_text.dart';
import '../data/adhkar_repository.dart';
import '../../../core/localization/content_presentation.dart';

String adhkarNumber(BuildContext context, num value) =>
    LocalizationScope.maybeOf(context)?.formats.number(value) ??
    value.toString();
String adhkarPercent(BuildContext context, num value) =>
    LocalizationScope.maybeOf(context)?.formats.percent(value) ??
    '${(value * 100).round()}٪';

String adhkarGroupSize(BuildContext context, int count) =>
    LocalizationScope.maybeOf(context)?.pluralText('adhkar.groupSize', count) ??
    '$count ذكر';
String adhkarRepetitions(BuildContext context, int count) =>
    LocalizationScope.maybeOf(
      context,
    )?.pluralText('adhkar.repetitions', count) ??
    '$count مرة';

TextDirection adhkarTextDirection(String value) => contentTextDirection(value);

const adhkarTilePadding = 12.0;
const adhkarTileIconSize = 20.0;
const adhkarTileGap = 6.0;
const adhkarTileProgressHeight = 4.0;
const adhkarTileTitleStyle = TextStyle(
  fontSize: 14,
  height: 1.35,
  fontWeight: FontWeight.w700,
);
const adhkarTileSummaryStyle = TextStyle(fontSize: 11, height: 1.35);

double adhkarTileExtent(
  BuildContext context,
  List<DhikrGroup> groups,
  double width,
) {
  final scaler = MediaQuery.textScalerOf(context);
  final direction = Directionality.of(context);
  final baseStyle = DefaultTextStyle.of(context).style;
  double heightOf(String text, TextStyle style, double width, {int? maxLines}) {
    final painter = TextPainter(
      text: TextSpan(text: text, style: baseStyle.merge(style)),
      textDirection: direction,
      textScaler: scaler,
      maxLines: maxLines,
    )..layout(maxWidth: width);
    final height = painter.height;
    painter.dispose();
    return height;
  }

  final contentWidth = width - 2 * adhkarTilePadding;
  final summaryHeight = heightOf(
    context.tr(
      'adhkar.progress',
      args: {
        'completed': '100',
        'total': '100',
        'read': '1000',
        'target': '1000',
      },
    ),
    adhkarTileSummaryStyle,
    contentWidth,
    maxLines: 2,
  );
  var headingHeight = adhkarTileIconSize;
  for (final group in groups) {
    final titleHeight = heightOf(
      group.displayTitle(context),
      adhkarTileTitleStyle,
      (contentWidth - adhkarTileIconSize - adhkarTileGap).clamp(
        1.0,
        double.infinity,
      ),
      maxLines: 2,
    );
    if (titleHeight > headingHeight) headingHeight = titleHeight;
  }
  return (2 * adhkarTilePadding +
          headingHeight +
          adhkarTileProgressHeight +
          summaryHeight +
          2 * adhkarTileGap)
      .ceilToDouble();
}

extension DhikrGroupInterface on DhikrGroup {
  String displayTitle(BuildContext context) {
    if (personal != null &&
        (!id.startsWith('daily:') ||
            title !=
                LocalizationScope.maybeOf(
                  context,
                )?.registry['adhkar.group.$id']?['ar'])) {
      return title;
    }
    if (id == 'personal:all') return context.adhkarLabel('كل أذكاري الشخصية');
    if (id == 'group:${AdhkarRepository.savedGroupId}') {
      return context.adhkarLabel('الأذكار المحفوظة');
    }
    return context.tr('adhkar.group.$id', fallback: title);
  }
}

extension DhikrEntryInterface on DhikrEntry {
  PresentedSourceContent? presentation(BuildContext context) => personal
      ? null
      : PresentedSourceContent.forContent(context, id, text, kind: 'dhikr') ??
            (haqContentId == null
                ? null
                : PresentedSourceContent.forContent(
                    context,
                    haqContentId!,
                    text,
                  ));
  String displayTitle(BuildContext context) {
    if (personal) return context.adhkarLabel('ذكر شخصي');
    final translated = presentation(context)?.title ?? '';
    return translated.isEmpty ? title : translated;
  }

  TextDirection get contentDirection =>
      personal ? adhkarTextDirection(text) : TextDirection.rtl;
}
