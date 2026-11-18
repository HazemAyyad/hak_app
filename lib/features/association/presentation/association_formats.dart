import 'package:flutter/widgets.dart';
import '../../../core/localization/locale_formats.dart';

String associationDateTime(BuildContext context, dynamic value) {
  if (value == null) return '—';
  final date = DateTime.tryParse('$value');
  return date == null
      ? '$value'
      : LocaleFormats(
          Localizations.localeOf(context).toLanguageTag(),
        ).gregorianDateTime(date.toLocal());
}

String associationClock(BuildContext context, dynamic value) {
  final parts = '$value'.split(':');
  if (parts.length < 2) return '$value';
  final hour = int.tryParse(parts[0]), minute = int.tryParse(parts[1]);
  if (hour == null || minute == null) return '$value';
  return LocaleFormats(
    Localizations.localeOf(context).toLanguageTag(),
  ).clock12(DateTime(2000, 1, 1, hour, minute));
}
