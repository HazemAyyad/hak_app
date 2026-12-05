import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../app_appearance.dart';
import '../../core/localization/app_localization.dart';
import '../../core/localization/locale_formats.dart';
import '../../navigation/feature_routes.dart';
import '../prayer/data/prayer_controller.dart';
import '../prayer/data/prayer_models.dart';
import 'important_days.dart';

class ImportantDaysPage extends StatefulWidget {
  const ImportantDaysPage({super.key, this.prayer});

  final PrayerController? prayer;

  @override
  State<ImportantDaysPage> createState() => _ImportantDaysPageState();
}

class _ImportantDaysPageState extends State<ImportantDaysPage> {
  late ({DateTime date, int offset}) _calendar;
  late List<ImportantDayOccurrence> _upcoming;
  late final Timer _refresh;

  ({DateTime date, int offset}) _readCalendar() {
    final value =
        widget.prayer?.hijriContext ?? (date: DateTime.now(), offset: 0);
    final date = value.date;
    return (
      date: DateTime.utc(date.year, date.month, date.day),
      offset: value.offset,
    );
  }

  void _refreshCalendar() {
    final calendar = _readCalendar();
    if (_calendar == calendar) return;
    setState(() => _setCalendar(calendar));
  }

  void _setCalendar(({DateTime date, int offset}) calendar) {
    _calendar = calendar;
    _upcoming = upcomingImportantDays(
      calendar.date,
      correction: calendar.offset,
    );
  }

  @override
  void initState() {
    super.initState();
    _setCalendar(_readCalendar());
    widget.prayer?.addListener(_refreshCalendar);
    _refresh = Timer.periodic(
      const Duration(minutes: 1),
      (_) => _refreshCalendar(),
    );
  }

  @override
  void didUpdateWidget(covariant ImportantDaysPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.prayer == widget.prayer) return;
    oldWidget.prayer?.removeListener(_refreshCalendar);
    widget.prayer?.addListener(_refreshCalendar);
    _setCalendar(_readCalendar());
  }

  @override
  void dispose() {
    _refresh.cancel();
    widget.prayer?.removeListener(_refreshCalendar);
    super.dispose();
  }

  void _open(ImportantDayOccurrence event) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: AppPalette.of(context).surface,
    builder: (_) => _ImportantDayDetails(event: event),
  );

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final text = Theme.of(context).textTheme;
    final today = prayerHijriParts(
      _calendar.date,
      correction: _calendar.offset,
    );
    final next = _upcoming.firstOrNull;
    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        title: Text(AppFeature.importantDays.localizedTitle(context)),
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            _CalendarCard(
              color: palette.paleTeal,
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Row(
                  children: [
                    Icon(
                      Icons.calendar_today_outlined,
                      color: palette.tealHeading,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.tr('importantDays.today'),
                            style: text.labelLarge?.copyWith(
                              color: palette.tealHeading,
                            ),
                          ),
                          if (today != null)
                            Text(
                              _hijri(
                                context,
                                today.day,
                                today.month,
                                today.year,
                              ),
                              style: text.titleLarge?.copyWith(
                                color: palette.heading,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          Text(
                            _fullDate(context, _calendar.date),
                            style: TextStyle(color: palette.muted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (next != null) ...[
              const SizedBox(height: 12),
              _CalendarCard(
                onTap: () => _open(next),
                child: ListTile(
                  leading: Icon(
                    Icons.event_available_outlined,
                    color: palette.tealHeading,
                  ),
                  title: Text(
                    context.tr('importantDays.next'),
                    style: text.labelLarge?.copyWith(
                      color: palette.tealHeading,
                    ),
                  ),
                  subtitle: Text(
                    '${_title(context, next.occasion)}\n${_countdown(context, next.daysAway)}',
                    style: TextStyle(color: palette.heading),
                  ),
                  trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                ),
              ),
            ],
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(4, 20, 4, 12),
              child: Text(
                context.tr('importantDays.calendarEstimate'),
                style: TextStyle(color: palette.muted),
              ),
            ),
            for (final (index, event) in _upcoming.indexed) ...[
              if (index == 0 ||
                  _upcoming[index - 1].hijriYear != event.hijriYear)
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(4, 10, 4, 8),
                  child: Semantics(
                    header: true,
                    child: Text(
                      context.tr(
                        'importantDays.year',
                        args: {
                          'year': _formats(context).integer(event.hijriYear),
                        },
                      ),
                      style: text.titleMedium?.copyWith(
                        color: palette.heading,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _CalendarCard(
                  onTap: () => _open(event),
                  child: ListTile(
                    leading: Icon(
                      Icons.event_outlined,
                      color: palette.tealHeading,
                    ),
                    title: Text(
                      _title(context, event.occasion),
                      style: TextStyle(
                        color: palette.heading,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _hijri(
                            context,
                            event.occasion.day,
                            event.occasion.month,
                            event.hijriYear,
                          ),
                          style: TextStyle(color: palette.muted),
                        ),
                        Text(
                          _formats(context).gregorianDate(event.date),
                          style: TextStyle(color: palette.muted),
                        ),
                        Text(
                          _countdown(context, event.daysAway),
                          style: TextStyle(
                            color: palette.tealHeading,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                  ),
                ),
              ),
            ],
            if (next == null)
              Text(
                context.tr('importantDays.unavailable'),
                style: TextStyle(color: palette.muted),
              ),
          ],
        ),
      ),
    );
  }
}

class _CalendarCard extends StatelessWidget {
  const _CalendarCard({required this.child, this.color, this.onTap});

  final Widget child;
  final Color? color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    return Material(
      color: color ?? palette.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: palette.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: onTap == null ? child : InkWell(onTap: onTap, child: child),
    );
  }
}

class _ImportantDayDetails extends StatelessWidget {
  const _ImportantDayDetails({required this.event});

  static const _calendarChannel = MethodChannel(
    'com.haqfoundation.haq_app/calendar',
  );
  final ImportantDayOccurrence event;

  Future<void> _act(BuildContext context, {required bool calendar}) async {
    final title = _title(context, event.occasion);
    final dates =
        '${_hijri(context, event.occasion.day, event.occasion.month, event.hijriYear)}\n${_fullDate(context, event.date)}';
    final description = context.tr(
      'importantDays.${event.occasion.name}.details',
    );
    final notes = '$description\n\n${context.tr('importantDays.dateNote')}';
    final box = context.findRenderObject() as RenderBox;
    final origin = box.localToGlobal(Offset.zero) & box.size;
    try {
      if (calendar) {
        var opened = false;
        try {
          opened =
              await _calendarChannel.invokeMethod<bool>('add', {
                'title': title,
                'notes': notes,
                'year': event.date.year,
                'month': event.date.month,
                'day': event.date.day,
                'utcStart': event.date.millisecondsSinceEpoch,
              }) ??
              false;
        } on MissingPluginException {
          // Use a portable calendar file on platforms without a native editor.
        }
        if (opened || !context.mounted) return;
        await SharePlus.instance.share(
          ShareParams(
            files: [
              XFile.fromData(
                Uint8List.fromList(
                  utf8.encode(
                    importantDayCalendarFile(event, title: title, notes: notes),
                  ),
                ),
                mimeType: 'text/calendar',
              ),
            ],
            fileNameOverrides: ['${event.occasion.name}.ics'],
            sharePositionOrigin: origin,
          ),
        );
      } else {
        await SharePlus.instance.share(
          ShareParams(
            text: '$title\n$dates\n\n$notes',
            sharePositionOrigin: origin,
          ),
        );
      }
    } on Exception {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.tr(
              calendar
                  ? 'importantDays.calendarFailed'
                  : 'importantDays.shareFailed',
            ),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppPalette.of(context);
    final text = Theme.of(context).textTheme;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _title(context, event.occasion),
              style: text.headlineSmall?.copyWith(
                color: palette.heading,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _hijri(
                context,
                event.occasion.day,
                event.occasion.month,
                event.hijriYear,
              ),
              style: TextStyle(color: palette.muted),
            ),
            Text(
              _fullDate(context, event.date),
              style: TextStyle(color: palette.muted),
            ),
            const SizedBox(height: 8),
            Text(
              _countdown(context, event.daysAway),
              style: TextStyle(
                color: palette.tealHeading,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              context.tr('importantDays.${event.occasion.name}.details'),
              style: text.bodyLarge?.copyWith(
                color: palette.heading,
                height: 1.7,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              context.tr('importantDays.dateNote'),
              style: text.bodySmall?.copyWith(color: palette.muted),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: () => _act(context, calendar: true),
                  icon: const Icon(Icons.event_outlined),
                  label: Text(context.tr('importantDays.calendar')),
                ),
                OutlinedButton.icon(
                  onPressed: () => _act(context, calendar: false),
                  icon: const Icon(Icons.share_outlined),
                  label: Text(context.tr('importantDays.share')),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

LocaleFormats _formats(BuildContext context) =>
    LocalizationScope.maybeOf(context)?.formats ?? const LocaleFormats('ar');

String _title(BuildContext context, ImportantDay day) =>
    context.tr('importantDays.${day.name}');

String _fullDate(BuildContext context, DateTime date) =>
    '${_formats(context).weekday(date)}${_formats(context).code == 'ar' ? '،' : ','} ${_formats(context).gregorianDate(date)}';

String _hijri(BuildContext context, int day, int month, int year) => context.tr(
  'prayer.hijriDate',
  args: {
    'day': _formats(context).integer(day),
    'month': context.tr('prayer.hijriMonth.$month'),
    'year': _formats(context).integer(year),
  },
);

String _countdown(BuildContext context, int days) => switch (days) {
  0 => context.tr('importantDays.today'),
  1 => context.tr('importantDays.tomorrow'),
  2 => context.tr('importantDays.twoDays'),
  _ => context.tr(
    switch (days % 100) {
      >= 3 && <= 10 => 'importantDays.fewDays',
      _ => 'importantDays.inDays',
    },
    args: {'days': _formats(context).integer(days)},
  ),
};
