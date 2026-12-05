import 'dart:convert';

import '../prayer/data/prayer_models.dart';

enum ImportantDay {
  hijriNewYear(1, 1),
  ashura(1, 10),
  mawlid(3, 12),
  israMiraj(7, 27),
  midShaban(8, 15),
  ramadan(9, 1),
  lastTenNights(9, 21),
  eidAlFitr(10, 1),
  sacredMonths(11, 1),
  hajj(12, 8),
  arafah(12, 9),
  eidAlAdha(12, 10);

  const ImportantDay(this.month, this.day);

  final int month;
  final int day;
}

typedef ImportantDayOccurrence = ({
  ImportantDay occasion,
  DateTime date,
  int hijriYear,
  int daysAway,
});

List<ImportantDayOccurrence> upcomingImportantDays(
  DateTime date, {
  required int correction,
}) {
  final today = DateTime.utc(date.year, date.month, date.day);
  final remaining = {
    for (final day in ImportantDay.values) (day.month, day.day): day,
  };
  final occurrences = <ImportantDayOccurrence>[];

  // Civil UTC midnights keep day counts stable across daylight-saving changes.
  for (var daysAway = 0; daysAway <= 355 && remaining.isNotEmpty; daysAway++) {
    final date = today.add(Duration(days: daysAway));
    final hijri = prayerHijriParts(date, correction: correction);
    if (hijri == null) continue;
    final occasion = remaining.remove((hijri.month, hijri.day));
    if (occasion == null) continue;
    occurrences.add((
      occasion: occasion,
      date: date,
      hijriYear: hijri.year,
      daysAway: daysAway,
    ));
  }
  return occurrences;
}

String importantDayCalendarFile(
  ImportantDayOccurrence event, {
  required String title,
  required String notes,
}) {
  String escape(String value) => value
      .replaceAll(r'\', r'\\')
      .replaceAll(RegExp(r'\r\n?|\n'), r'\n')
      .replaceAll(',', r'\,')
      .replaceAll(';', r'\;');
  String date(DateTime value) =>
      '${value.year}${value.month.toString().padLeft(2, '0')}${value.day.toString().padLeft(2, '0')}';
  final stamp = DateTime.now()
      .toUtc()
      .toIso8601String()
      .split('.')
      .first
      .replaceAll(RegExp('[:-]'), '');
  final day = date(event.date);
  final lines = [
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//Haq Foundation//Important Days//EN',
    'BEGIN:VEVENT',
    'UID:${event.occasion.name}-$day@haqfoundation.app',
    'DTSTAMP:${stamp}Z',
    'DTSTART;VALUE=DATE:$day',
    'DTEND;VALUE=DATE:${date(event.date.add(const Duration(days: 1)))}',
    'SUMMARY:${escape(title)}',
    'DESCRIPTION:${escape(notes)}',
    'END:VEVENT',
    'END:VCALENDAR',
  ];
  final output = StringBuffer();
  for (final line in lines) {
    var bytes = 0;
    for (final rune in line.runes) {
      final character = String.fromCharCode(rune);
      final length = utf8.encode(character).length;
      if (bytes + length > 75) {
        output.write('\r\n ');
        bytes = 1;
      }
      output.write(character);
      bytes += length;
    }
    output.write('\r\n');
  }
  return output.toString();
}
