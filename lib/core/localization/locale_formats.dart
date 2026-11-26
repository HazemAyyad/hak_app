import 'dart:async';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:intl/number_symbols.dart';
import 'package:intl/number_symbols_data.dart';

final _westernDigitValues = {
  for (final zero in '٠۰०০૦൦๐၀෦'.codeUnits)
    for (var digit = 0; digit < 10; digit++) zero + digit: digit.toString(),
};
final _localizedDigits = RegExp(
  '[${String.fromCharCodes(_westernDigitValues.keys)}]',
);

String westernDigits(String value) => value.replaceAllMapped(
  _localizedDigits,
  (match) => _westernDigitValues[match[0]!.codeUnitAt(0)]!,
);

/// CLDR formatting for ordinary interface data, never for scripture or identifiers.
class LocaleFormats {
  const LocaleFormats(this.code);
  final String code;
  static Future<void>? _initialization;
  static Future<void> prepare() => _initialization ??= _prepare();

  static Future<void> _prepare() {
    final ready = initializeDateFormatting();
    for (final locale in DateFormat.allLocalesWithSymbols()) {
      DateFormat.useNativeDigitsByDefaultFor(locale, false);
    }
    // Flutter's localized date and time pickers create their own Intl formatters.
    numberFormatSymbols.updateAll((_, symbols) {
      if (symbols.ZERO_DIGIT == '0') return symbols;
      return NumberSymbols(
        NAME: symbols.NAME,
        DECIMAL_SEP: symbols.DECIMAL_SEP,
        GROUP_SEP: symbols.GROUP_SEP,
        PERCENT: symbols.PERCENT,
        ZERO_DIGIT: '0',
        PLUS_SIGN: symbols.PLUS_SIGN,
        MINUS_SIGN: symbols.MINUS_SIGN,
        EXP_SYMBOL: symbols.EXP_SYMBOL,
        PERMILL: symbols.PERMILL,
        INFINITY: symbols.INFINITY,
        NAN: symbols.NAN,
        DECIMAL_PATTERN: symbols.DECIMAL_PATTERN,
        SCIENTIFIC_PATTERN: symbols.SCIENTIFIC_PATTERN,
        PERCENT_PATTERN: symbols.PERCENT_PATTERN,
        CURRENCY_PATTERN: symbols.CURRENCY_PATTERN,
        DEF_CURRENCY_CODE: symbols.DEF_CURRENCY_CODE,
      );
    });
    return ready;
  }

  String _supported(bool Function(String) exists) {
    final canonical = Intl.canonicalizedLocale(code);
    if (exists(canonical)) return canonical;
    final language = canonical.split('_').first;
    return exists(language) ? language : 'en_US';
  }

  String number(num value) => westernDigits(
    NumberFormat.decimalPattern(
      _supported(NumberFormat.localeExists),
    ).format(value),
  );
  String integer(int value) => westernDigits(
    NumberFormat('0', _supported(NumberFormat.localeExists)).format(value),
  );
  String percent(num value) => westernDigits(
    NumberFormat.percentPattern(
      _supported(NumberFormat.localeExists),
    ).format(value),
  );
  String clock12(DateTime value) => (DateFormat(
    'h:mm a',
    _dateLocale,
  )..useNativeDigits = false).format(value);

  // Gregorian dates only. Hijri dates retain the app's separate verified calendar.
  String weekday(DateTime value) => DateFormat.EEEE(_dateLocale).format(value);

  String gregorianDate(DateTime value) =>
      (DateFormat.yMMMd(_dateLocale)..useNativeDigits = false).format(value);

  String get _dateLocale {
    // Bundled Intl symbols are registered synchronously before this Future completes.
    unawaited(prepare());
    return _supported(DateFormat.localeExists);
  }

  String gregorianDateTime(DateTime value) =>
      '${gregorianDate(value)} ${clock12(value)}';

  String pluralCategory(num count) => Intl.pluralLogic(
    count,
    locale: Intl.canonicalizedLocale(code),
    useExplicitNumberCases: false,
    zero: 'zero',
    one: 'one',
    two: 'two',
    few: 'few',
    many: 'many',
    other: 'other',
  );
}
